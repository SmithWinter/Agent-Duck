import Foundation
import CryptoKit

/// Installs the pinned viaduct CLI. The version and its npm integrity come from
/// `EnginePin`, and the registry is never asked which version is current. An
/// install downloads that exact tarball, checks its sha512 against the pin,
/// unpacks it beside the installed engine, and swaps it in. The swap is rolled
/// back when the new engine fails its `--version` check.
// Invariant: all stored properties are `let`, and the injected closures are thread-safe.
final class CLIUpdater: @unchecked Sendable {
    static let shared = CLIUpdater(cliDir: CLIRunner.cliDir)

    /// The engine release an install targets. Tests build their own.
    struct EngineRelease: Equatable {
        let version: String
        /// npm SRI string, `sha512-<base64>`.
        let integrity: String

        static let pinned = EngineRelease(version: EnginePin.version,
                                          integrity: EnginePin.integrity)

        /// npm's tarball URL for this version, or nil if the version can't form one.
        var tarballURL: URL? {
            URL(string: "https://registry.npmjs.org/@magicelk235/viaduct/-/viaduct-\(version).tgz")
        }
    }

    /// Fetches `source` into the file at `destination`.
    typealias Downloader = (_ source: URL, _ destination: URL) async throws -> Void

    /// The version `node <script> --version` reports, or nil when it can't run.
    typealias VersionProbe = (_ script: URL) -> String?

    enum UpdateError: LocalizedError {
        case download(String)
        case integrity(String)
        case extract(String)
        case install(String)

        var errorDescription: String? {
            switch self {
            case .download(let m): return String(localized: "Download failed: \(m)")
            case .integrity(let m): return String(localized: "Integrity check failed: \(m)")
            case .extract(let m): return String(localized: "Extract failed: \(m)")
            case .install(let m): return String(localized: "Install failed: \(m)")
            }
        }
    }

    /// A fully unpacked engine waiting beside the installed one. Staging does not
    /// change the installed engine.
    struct StagedEngine {
        let version: String
        let directory: URL
    }

    /// Directory that holds the installed engine, its `cli.previous` copy and
    /// the staging directories. Staging sits here so the final rename stays on
    /// one volume.
    let cliDir: URL
    let release: EngineRelease
    private let downloader: Downloader
    private let versionProbe: VersionProbe

    init(cliDir: URL,
         release: EngineRelease = .pinned,
         downloader: @escaping Downloader = CLIUpdater.networkDownloader,
         versionProbe: @escaping VersionProbe = CLIUpdater.nodeVersionProbe) {
        self.cliDir = cliDir
        self.release = release
        self.downloader = downloader
        self.versionProbe = versionProbe
    }

    private var rootDir: URL { cliDir.deletingLastPathComponent() }
    private var previousDir: URL { rootDir.appendingPathComponent("cli.previous", isDirectory: true) }

    /// Version of the installed engine, or nil when none is installed.
    var installedVersion: String? { Self.installedVersion(in: cliDir) }

    /// Whether an engine script is on disk at all.
    var isInstalled: Bool { CLIRunner.cliScript(in: cliDir) != nil }

    /// Whether the installed engine is exactly the pinned version.
    var isPinnedInstalled: Bool { isInstalled && installedVersion == release.version }

    /// Download, verify and unpack the release into a fresh staging directory.
    /// Returns nil without touching the network when the pinned engine is
    /// already installed, unless `force` asks for a reinstall. The installed
    /// engine is never modified here, so a failure leaves it usable. `log` is
    /// called on the main queue.
    func stagePinnedEngine(force: Bool = false,
                           log rawLog: @escaping @Sendable (String) -> Void) async throws -> StagedEngine? {
        if !force, isPinnedInstalled { return nil }
        guard let source = release.tarballURL else {
            throw UpdateError.download("no tarball URL for viaduct \(release.version)")
        }
        let log: (String) -> Void = { line in DispatchQueue.main.async { rawLog(line) } }

        let fm = FileManager.default
        try fm.createDirectory(at: rootDir, withIntermediateDirectories: true)
        let work = fm.temporaryDirectory
            .appendingPathComponent("vibeduck-engine-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let tarball = work.appendingPathComponent("viaduct.tgz")

        log("Downloading viaduct \(release.version)…")
        do {
            try await downloader(source, tarball)
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.download("viaduct \(release.version): \(error.localizedDescription)")
        }

        // Checked against the pin, never against the registry: the pin is
        // what this app build was tested with.
        try Self.verifyIntegrity(fileAt: tarball, expected: release.integrity, version: release.version)

        let staging = rootDir.appendingPathComponent("cli-staging-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            log("Extracting…")
            // npm tarballs unpack under a top-level `package/` directory.
            try await Self.runTool("/usr/bin/tar",
                                   ["xzf", tarball.path, "-C", staging.path, "--strip-components", "1"])
            guard CLIRunner.cliScript(in: staging) != nil else {
                throw UpdateError.extract("viaduct \(release.version) has no dist/cli.js")
            }
            try release.version.write(to: staging.appendingPathComponent("version.txt"),
                                      atomically: true, encoding: .utf8)
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
        return StagedEngine(version: release.version, directory: staging)
    }

    /// Replace the installed engine with `staged`. This is the only step that
    /// changes the installed engine, so it is the one a CLI lease must wrap.
    ///
    /// When an engine is installed, the staging and `cli` folders are exchanged
    /// with one atomic `renamex_np(RENAME_SWAP)`, so `cli` exists at every
    /// instant. The new engine is then checked with `--version`. Once it passes,
    /// the old engine, which now sits at the staging path, moves to
    /// `cli.previous` as the last known good engine. If the check fails, the
    /// exchange is reversed and the call throws.
    func swapInstalledEngine(_ staged: StagedEngine, log: (String) -> Void) throws {
        let fm = FileManager.default
        // Whatever happens below, the staging path must not outlive the swap. It
        // holds the old engine until that engine is retired, or the rejected
        // engine after a rollback.
        defer { try? fm.removeItem(at: staged.directory) }

        let hadInstalled = fm.fileExists(atPath: cliDir.path)
        if hadInstalled {
            try exchange(staged.directory, cliDir)
        } else {
            do {
                try fm.moveItem(at: staged.directory, to: cliDir)
            } catch {
                throw UpdateError.install("could not move viaduct \(staged.version) into place (\(error.localizedDescription))")
            }
        }

        guard let script = CLIRunner.cliScript(in: cliDir),
              versionProbe(script) == staged.version else {
            try rollback(staged: staged, hadInstalled: hadInstalled,
                         cause: "viaduct \(staged.version) failed its --version check")
        }
        if hadInstalled {
            retirePreviousEngine(from: staged.directory, log: log)
        }
        log("Installed \(staged.version).")
    }

    /// Remove a staging directory that will not be swapped in.
    func discard(_ staged: StagedEngine) {
        try? FileManager.default.removeItem(at: staged.directory)
    }

    /// Repairs what an interrupted install left behind. Call once at launch,
    /// before any install can stage. A leftover staging directory is removed.
    /// When `cli` is missing but `cli.previous` exists, the previous engine is
    /// restored, so the app keeps a working engine until the next install.
    func recoverInterruptedInstall() throws {
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: rootDir.path) {
                let leftovers = try fm.contentsOfDirectory(atPath: rootDir.path)
                    .filter { $0.hasPrefix("cli-staging-") }
                for name in leftovers {
                    try fm.removeItem(at: rootDir.appendingPathComponent(name, isDirectory: true))
                }
            }
            if !fm.fileExists(atPath: cliDir.path), fm.fileExists(atPath: previousDir.path) {
                try fm.moveItem(at: previousDir, to: cliDir)
            }
        } catch {
            throw UpdateError.install("could not repair the engine folder (\(error.localizedDescription))")
        }
    }

    /// Swaps two directories in one step, so neither path is ever missing. A
    /// failure changes nothing.
    private func exchange(_ a: URL, _ b: URL) throws {
        guard renamex_np(a.path, b.path, UInt32(RENAME_SWAP)) == 0 else {
            let reason = String(cString: strerror(errno))
            throw UpdateError.install("could not swap the engine folders (\(reason))")
        }
    }

    /// Keeps the old engine, now at `oldEngine`, as `cli.previous`, replacing an
    /// older copy. The install already passed its check, so a failure here does
    /// not undo it. It is logged, because the fallback engine is then missing.
    private func retirePreviousEngine(from oldEngine: URL, log: (String) -> Void) {
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: previousDir.path) { try fm.removeItem(at: previousDir) }
            try fm.moveItem(at: oldEngine, to: previousDir)
        } catch {
            log("Could not keep the previous engine as a fallback: \(error.localizedDescription)")
        }
    }

    /// Undo a failed swap, then throw. With an installed engine, the exchange is
    /// reversed, which puts the old engine back at `cli`. Without one, the new
    /// engine is removed. Always throws, so the caller never continues past a
    /// failed swap.
    private func rollback(staged: StagedEngine, hadInstalled: Bool, cause: String) throws -> Never {
        let fm = FileManager.default
        do {
            if hadInstalled {
                try exchange(staged.directory, cliDir)
            } else if fm.fileExists(atPath: cliDir.path) {
                try fm.removeItem(at: cliDir)
            }
        } catch {
            throw UpdateError.install("\(cause), and restoring the previous engine failed: \(error.localizedDescription)")
        }
        let note = hadInstalled ? "the previous engine was restored" : "no previous engine existed"
        throw UpdateError.install("\(cause); \(note)")
    }

    // MARK: - Defaults

    /// The version recorded in `version.txt` next to an installed engine.
    static func installedVersion(in cliDir: URL) -> String? {
        guard let s = try? String(contentsOf: cliDir.appendingPathComponent("version.txt"),
                                  encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static let networkDownloader: Downloader = { source, destination in
        var request = URLRequest(url: source)
        request.setValue("VibeduckApp", forHTTPHeaderField: "User-Agent")
        let (fetched, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError.download("HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        try FileManager.default.moveItem(at: fetched, to: destination)
    }

    /// Runs the engine with the same node and environment the app uses for
    /// conversions. A probe that never exits is stopped after 15 seconds, and
    /// returns nil like any other failed probe.
    static let nodeVersionProbe: VersionProbe = { script in
        guard let node = CLIRunner.resolveNode() else { return nil }
        let invocation = CLIRunner.invocation(node: node, cli: script, args: ["--version"])
        guard let result = try? ProcessSupervisor.shared.runSync(
                  invocation.executable,
                  args: invocation.arguments,
                  env: invocation.environment,
                  cwd: invocation.workingDirectory,
                  timeout: 15),
              result.outcome == .exited, result.exitCode == 0 else { return nil }
        return result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Integrity check

    /// Throw unless the SHA-512 of `fileAt` matches the `sha512-<base64>` string.
    static func verifyIntegrity(fileAt url: URL, expected: String, version: String) throws {
        let prefix = "sha512-"
        // A SHA-512 digest is 64 bytes.
        guard expected.hasPrefix(prefix),
              let expectedDigest = Data(base64Encoded: String(expected.dropFirst(prefix.count))),
              expectedDigest.count == 64 else {
            throw UpdateError.integrity("unrecognized pin for viaduct \(version)")
        }
        let data = try Data(contentsOf: url)
        guard Data(SHA512.hash(data: data)) == expectedDigest else {
            throw UpdateError.integrity("viaduct \(version) tarball does not match the pinned sha512, nothing was installed")
        }
    }

    // MARK: - Semver compare (a < b)

    /// Whether `a` sorts before `b` by semver precedence. Build metadata is
    /// ignored, and a prerelease sorts before its release (`1.2.0-beta` < `1.2.0`).
    static func semverLess(_ a: String, _ b: String) -> Bool {
        let va = parseSemver(a), vb = parseSemver(b)
        for i in 0..<max(va.core.count, vb.core.count) {
            let x = i < va.core.count ? va.core[i] : 0
            let y = i < vb.core.count ? vb.core[i] : 0
            if x != y { return x < y }
        }
        switch (va.prerelease.isEmpty, vb.prerelease.isEmpty) {
        case (true, _): return false
        case (false, true): return true
        case (false, false): return comparePrerelease(va.prerelease, vb.prerelease) < 0
        }
    }

    private static func parseSemver(_ v: String) -> (core: [Int], prerelease: [String]) {
        let withoutBuild = v.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? v
        let parts = withoutBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let core = (parts.first.map(String.init) ?? "")
            .split(separator: ".").map { Int($0) ?? 0 }
        let prerelease = parts.count > 1
            ? parts[1].split(separator: ".").map(String.init)
            : []
        return (core, prerelease)
    }

    /// Compare dot-separated prerelease identifiers. Numeric identifiers compare
    /// as numbers, sort below alphanumeric ones, and a longer list wins a tie.
    private static func comparePrerelease(_ a: [String], _ b: [String]) -> Int {
        for (x, y) in zip(a, b) where x != y {
            switch (Int(x), Int(y)) {
            case let (p?, q?): return p < q ? -1 : 1
            case (_?, nil): return -1
            case (nil, _?): return 1
            default: return x < y ? -1 : 1
            }
        }
        if a.count == b.count { return 0 }
        return a.count < b.count ? -1 : 1
    }

    // MARK: - Process helper

    /// Run a tool to completion. A non-zero exit throws with the tool's output.
    private static func runTool(_ path: String, _ args: [String]) async throws {
        let result: ProcessResult
        do {
            result = try await ProcessSupervisor.shared.run(URL(fileURLWithPath: path), args: args)
        } catch {
            throw UpdateError.extract(error.localizedDescription)
        }
        guard result.exitCode == 0 else {
            let text = result.outputText.trimmingCharacters(in: .whitespacesAndNewlines)
            throw UpdateError.extract("`\(path)` exited \(result.exitCode)\(text.isEmpty ? "" : ": \(text)")")
        }
    }
}
