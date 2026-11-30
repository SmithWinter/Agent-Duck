import AppKit
import Foundation

/// Legacy: the retired node engine. It located `node` plus a bundled converter
/// CLI and ran it, streaming combined stdout/stderr line-by-line.
///
/// The app no longer ships that engine (`C2`: no bundled runtime, `C3`: no
/// third-party converter code), so the script, version and node it looks for are
/// all absent from a real bundle and nothing live calls into the runner.
/// `NativeEngine` is what runs a conversion now.
///
/// What is left is kept on purpose, in one place, for two reasons:
/// - `ConversionPipeline` still reads a prose line for the shell fixtures that
///   drive its tests (`Tests/ConversionPipelineTests.swift`, ADR-0003), and
///   `RunError.cliNotFound` is the launch failure those fixtures throw.
/// - the Xcode half of this file never belonged to the engine at all — probing,
///   selecting and first-launching Xcode is live, shared with the native engine,
///   and simply has not moved to `Sources/Core/` yet.
///
/// Do not add a caller. A feature that reads the old engine's version or spawns
/// it is a feature the shipped app cannot run.
// Invariant: the only mutable state, `activeRun`, is read and written under `lock`.
final class CLIRunner: @unchecked Sendable {
    /// Runs that `CLILease` callers start take the engine slot, so at most one is
    /// live. The lock exists because `cancel()` is reached from the lease's executor.
    private let lock = NSLock()
    private var activeRun: ProcessRun?

    /// Upper bound for the one-off queries (`runOnce`), so a hung engine cannot
    /// hold the engine slot forever.
    static let runOnceTimeout: TimeInterval = 300

    // MARK: - Legacy engine: the node package

    /// Where the node engine's package used to sit, `Contents/Resources/engine`:
    /// `package.json`, `dist/cli.js` and the package's LICENSE. The folder is still
    /// in the bundle, but it holds `vibeduck-engine` now — the native binary — so
    /// nothing the readers below look for is there.
    static var bundledEngineDir: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("engine", isDirectory: true)
    }

    /// The version of the bundled engine, from its package.json. Nil when the app
    /// has no readable engine.
    static let cliVersion: String? = bundledEngineDir.flatMap(engineVersion(inEngineDir:))

    /// The first engine release that accepts each flag. Older engines reject
    /// unknown flags outright, so a flag is only passed once the engine version
    /// is at least this.
    enum Feature {
        static let backgroundLaunch = "1.11.8"
        static let debugBuild = "1.12.0"
        static let panelQuery = "1.15.0"
        static let uninstall = "1.16.0"
        static let pageScript = "1.18.0"
        static let bundleID = "1.18.0"
    }

    /// Whether the engine `version` is at least `minimum`. An unknown version
    /// (no engine) counts as too old.
    static func cliAtLeast(_ minimum: String, version: String?) -> Bool {
        guard let version else { return false }
        return !Semver.isLess(version, minimum)
    }

    /// The `version` field of the package.json inside an engine package folder,
    /// or nil when it is missing or unreadable.
    static func engineVersion(inEngineDir engineDir: URL) -> String? {
        guard let data = try? Data(contentsOf: engineDir.appendingPathComponent("package.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = json["version"] as? String, !version.isEmpty else { return nil }
        return version
    }

    /// The entry script `dist/cli.js` inside an engine package folder, or nil when
    /// the folder has none.
    static func cliScript(inEngineDir engineDir: URL) -> URL? {
        let script = engineDir.appendingPathComponent("dist/cli.js")
        return FileManager.default.fileExists(atPath: script.path) ? script : nil
    }

    /// The bundled cli.js, or nil when the app is missing its engine.
    static func resolveCLIScript() -> URL? { bundledEngineDir.flatMap(cliScript(inEngineDir:)) }

    /// The self-contained node the app used to ship at `Resources/bin/node`. It is
    /// gone from the bundle, so this answers nil in a shipped build and only finds
    /// anything in a checkout that still has the old fetch output.
    static var bundledNode: URL? {
        guard let url = Bundle.main.resourceURL?
            .appendingPathComponent("bin/node", isDirectory: false) else { return nil }
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    /// Find a node binary for a hand run of the old engine. Prefers the node the
    /// app used to bundle, then a system node. Nothing in the app calls this: the
    /// shipped engine is `NativeEngine`, and no feature may depend on a runtime the
    /// user has to install.
    static func resolveNode() -> URL? {
        if let bundled = bundledNode { return bundled }
        let candidates = [
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
            "/usr/bin/node",
        ]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
            return URL(fileURLWithPath: c)
        }
        // Fall back to `which node` via a login shell (picks up nvm/fnm).
        if let path = whichViaShell("node") { return URL(fileURLWithPath: path) }
        return nil
    }

    // MARK: - Xcode availability

    /// Minimum Xcode version required to build Safari extensions. 16.0 is a
    /// support floor, not a capability boundary — `safari-web-extension-packager`
    /// has shipped since Xcode 12/13. It is the oldest release line the team still
    /// tests against, so anything older gets a clear message instead of a broken
    /// build.
    static let minimumXcodeVersion = (16, 0)

    /// Whether the build/sign pipeline can run. Two things have to hold, and they
    /// break in completely different ways:
    ///   1. a FULL Xcode is selected, so `safari-web-extension-packager` and the
    ///      xcodebuild signing of an App-Sandbox .appex resolve at all — the
    ///      Command Line Tools ship neither and Apple offers no lighter path;
    ///   2. Xcode has finished its own first launch, or the components the build
    ///      needs were never installed.
    static func xcodeReady() -> Bool {
        packagerResolvable() && firstLaunchComplete()
    }

    /// Whether the active Xcode passes every gate — full install, first launch
    /// complete, and at least the minimum version. This, not `xcodeReady()`
    /// alone, is the state a fix path must leave behind: a too-old Xcode is
    /// "ready" but still refuses to convert.
    static func xcodeUsable() -> Bool {
        xcodeStatus() == .ready
    }

    /// Reads the active Xcode's marketing version. Returns nil if Xcode is not
    /// installed or the version cannot be parsed. Uses `xcodebuild -version` via
    /// the existing `runCapturing` seam so tests can inject fake output.
    static func xcodeVersion() -> (Int, Int)? {
        guard let output = runCapturing("/usr/bin/xcodebuild", ["-version"]) else {
            return nil
        }
        return parseXcodeVersion(output)
    }

    /// Pure parser for `xcodebuild -version` output, e.g. "Xcode 16.2\nBuild
    /// version 16C5029f" or "Xcode 26.0 beta 1". Returns nil on any garbage.
    /// Exported for tests.
    static func parseXcodeVersion(_ output: String) -> (Int, Int)? {
        // Only the first line carries the marketing version; the second is the
        // build number, and without this split "16.2\nBuild" fails Int parsing.
        // `isNewline` also covers \r\n, so a trailing \r never reaches Int parsing.
        guard let firstLine = output.split(whereSeparator: \.isNewline).first.map(String.init) else { return nil }
        // First line is "Xcode M.m ..." or "Xcode M.m" — strip "Xcode " prefix
        let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("Xcode ") else { return nil }
        let versionPart = String(trimmed.dropFirst("Xcode ".count))
        // Split on space to drop beta suffix, then split on dots
        let tokens = versionPart.split(separator: " ", maxSplits: 1).first?.split(separator: ".")
        guard let tokens, tokens.count >= 2 else { return nil }
        guard let major = Int(tokens[0]), let minor = Int(tokens[1]) else { return nil }
        return (major, minor)
    }

    /// Can `xcrun` resolve the Safari packager against the active developer dir?
    /// Note this is NOT a pure path lookup: `xcrun` runs `xcodebuild -license
    /// check` first and passes its status straight through, so an unaccepted
    /// license fails here (69) with exactly the same silence as a packager that
    /// genuinely isn't in the bundle (72). Telling those two apart is what
    /// `xcodeStatus()` is for.
    static func packagerResolvable() -> Bool {
        exitStatus("/usr/bin/xcrun", ["--find", "safari-web-extension-packager"]) == 0
    }

    /// Xcode's own first-launch gate: license agreed AND the bundled packages
    /// installed. `xcodebuild` answers it directly, and it covers the package
    /// half that `xcrun`'s license check does not.
    static func firstLaunchComplete() -> Bool {
        exitStatus("/usr/bin/xcodebuild", ["-checkFirstLaunchStatus"]) == 0
    }

    /// Why the build/sign pipeline can — or can't — run. This splits apart the
    /// failure modes `xcodeReady()` collapses into one, so the card we show
    /// always offers a fix that can actually change the answer: no Xcode at all;
    /// an Xcode that IS installed but macOS isn't pointed at (the notorious "I
    /// installed Xcode and it STILL says install Xcode" trap, since an App Store
    /// install can leave `xcode-select` on the Command Line Tools); an Xcode
    /// waiting on its first launch; an Xcode that is set up yet still doesn't
    /// contain the packager; and an Xcode that is ready but too old.
    enum XcodeStatus: Equatable {
        case ready
        case notInstalled                            // no Xcode.app anywhere on disk
        case notSelected(developerDir: String)       // Xcode on disk, CLT/none active
        case setupIncomplete(developerDir: String)   // selected, first launch pending
        case installIncomplete(developerDir: String) // set up, packager still not there
        case tooOld(version: String, minimum: String) // ready but below minimum version
    }

    static func xcodeStatus() -> XcodeStatus {
        // Check if xcodebuild is ready first (packager resolvable + first launch complete)
        guard xcodeReady() else {
            let installed = installedXcodeDeveloperDirs()
            guard let best = installed.first else { return .notInstalled }
            // If the active developer dir already IS a full Xcode, the fault is with
            // that copy — telling the user to "point macOS at Xcode" would switch
            // them off the very Xcode they picked (an Xcode beta, typically the only
            // one that runs on a macOS beta) and fix nothing.
            if let active = activeDeveloperDir(), installed.contains(active) {
                // Order matters. A pending first launch makes the packager lookup
                // fail too, so it has to be ruled out before blaming the install:
                // telling someone to reinstall Xcode when they only need to accept
                // the license is the kind of advice that costs them an afternoon.
                if !firstLaunchComplete() { return .setupIncomplete(developerDir: active) }
                return .installIncomplete(developerDir: active)
            }
            return .notSelected(developerDir: best)
        }
        
        // Xcode is ready; now check if it's at least the minimum version
        guard let version = xcodeVersion() else {
            // Can't read version but xcodeReady passed — assume it's fine
            return .ready
        }
        
        let minVersion = minimumXcodeVersion
        if version.0 < minVersion.0 || (version.0 == minVersion.0 && version.1 < minVersion.1) {
            let versionString = "\(version.0).\(version.1)"
            let minimumString = "\(minVersion.0).\(minVersion.1)"
            return .tooOld(version: versionString, minimum: minimumString)
        }
        
        return .ready
    }

    /// Active developer dir (`xcode-select -p`), or nil if unset.
    static func activeDeveloperDir() -> String? {
        let out = runCapturing("/usr/bin/xcode-select", ["-p"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (out?.isEmpty ?? true) ? nil : out
    }

    /// Developer dir of the Xcode we'd point macOS at, or nil if there is none.
    static func installedXcodeDeveloperDir() -> String? {
        installedXcodeDeveloperDirs().first
    }

    /// The `.app` bundle behind the best Xcode on disk — for "Open Xcode"
    /// buttons, which must not assume /Applications/Xcode.app.
    static func installedXcodeApp() -> URL? {
        guard let dev = installedXcodeDeveloperDir() else { return nil }
        return URL(fileURLWithPath: dev)      // …/Xcode.app/Contents/Developer
            .deletingLastPathComponent()      // …/Xcode.app/Contents
            .deletingLastPathComponent()      // …/Xcode.app
    }

    /// Developer dirs of every full Xcode on disk (never the Command Line
    /// Tools), best candidate first: one that actually contains the Safari
    /// packager beats one that doesn't, then the newest version wins. Newest
    /// first matters on a prerelease macOS, where the released Xcode refuses to
    /// launch and the Xcode beta beside it is the only one that can build.
    static func installedXcodeDeveloperDirs() -> [String] {
        var seen = Set<String>()
        var found: [(dev: String, packager: Bool, version: [Int])] = []
        for app in candidateXcodeApps() {
            let dev = app.appendingPathComponent("Contents/Developer").path
            guard FileManager.default.fileExists(atPath: dev),
                  seen.insert(dev).inserted else { continue }
            found.append((dev, hasPackager(developerDir: dev), bundleVersion(app: app)))
        }
        return found.sorted { a, b in
            if a.packager != b.packager { return a.packager }
            if a.version != b.version { return isNewer(a.version, b.version) }
            return a.dev < b.dev
        }.map(\.dev)
    }

    /// Every place an Xcode may be, in cheapest-first order. Four sources
    /// because each one alone has a hole: the hardcoded paths miss an Xcode the
    /// user moved or renamed, /Applications misses one kept elsewhere,
    /// LaunchServices misses a copy that has never been launched, and Spotlight
    /// misses everything on a volume with indexing off or an .xip expanded
    /// seconds ago. Xcode betas install as Xcode-beta.app and share the release
    /// bundle id, so all four have to be free of an "Xcode.app" assumption.
    private static func candidateXcodeApps() -> [URL] {
        var urls: [URL] = []
        if let active = activeDeveloperDir() {
            let app = URL(fileURLWithPath: active)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            if app.pathExtension == "app" { urls.append(app) }
        }
        urls += [URL(fileURLWithPath: "/Applications/Xcode.app"),
                 URL(fileURLWithPath: "/Applications/Xcode-beta.app")]
        let appDirs = [URL(fileURLWithPath: "/Applications"),
                       FileManager.default.homeDirectoryForCurrentUser
                           .appendingPathComponent("Applications")]
        for dir in appDirs {
            let entries = (try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil)) ?? []
            urls += entries.filter {
                $0.pathExtension == "app" && $0.lastPathComponent.hasPrefix("Xcode")
            }
        }
        urls += NSWorkspace.shared.urlsForApplications(withBundleIdentifier: "com.apple.dt.Xcode")
        if let dump = runCapturing("/usr/bin/mdfind",
                                   ["kMDItemCFBundleIdentifier == 'com.apple.dt.Xcode'"]) {
            urls += dump.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
        }
        return urls
    }

    /// Does this developer dir carry the Safari packager? Straight file check, so
    /// it says nothing about the license or first launch — that's what keeps a
    /// set-up-but-unlicensed Xcode from being ranked below a broken one.
    private static func hasPackager(developerDir: String) -> Bool {
        FileManager.default.fileExists(
            atPath: developerDir + "/usr/bin/safari-web-extension-packager")
    }

    /// Xcode's marketing version as numbers ("27.0 beta 5" → [27, 0]), or empty
    /// when the plist can't be read — an unreadable version sorts last rather
    /// than throwing the candidate away.
    private static func bundleVersion(app: URL) -> [Int] {
        guard let plist = NSDictionary(contentsOf:
                app.appendingPathComponent("Contents/Info.plist")),
              let short = plist["CFBundleShortVersionString"] as? String else { return [] }
        return short.split(whereSeparator: { !$0.isNumber })
            .prefix(3).compactMap { Int($0) }
    }

    private static func isNewer(_ a: [Int], _ b: [Int]) -> Bool {
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// What a one-click privileged fix did. `cancelled` stays apart from `failed`
    /// so dismissing the password prompt is never reported as a broken Xcode, and
    /// `failed` carries what the command printed — without it a fix that can't
    /// work is indistinguishable from one the user backed out of.
    enum FixOutcome: Equatable {
        case fixed
        case cancelled
        case failed(String)
    }

    /// Point the active developer dir at `developerDir` via `xcode-select -s`,
    /// shown to the user as the standard macOS admin-auth prompt.
    @discardableResult
    static func selectXcode(developerDir: String) -> FixOutcome {
        outcome(of: runAdmin("/usr/bin/xcode-select -s \(shellQuote(developerDir)) 2>&1"))
    }

    /// Accept the Xcode license and run its first-launch component install — both
    /// need admin rights and otherwise block every xcodebuild. On a fresh Xcode
    /// this installs packages and runs for minutes, so never call it on the main
    /// thread.
    @discardableResult
    static func finishXcodeFirstLaunch() -> FixOutcome {
        outcome(of: runAdmin("/usr/bin/xcodebuild -license accept 2>&1; /usr/bin/xcodebuild -runFirstLaunch 2>&1"))
    }

    /// Judge a fix by the state it left behind, not by the script's exit status —
    /// a command can complain and still have done the job.
    private static func outcome(of result: AdminResult) -> FixOutcome {
        if xcodeUsable() { return .fixed }
        if result.cancelled { return .cancelled }
        return .failed(result.message)
    }

    private struct AdminResult {
        let cancelled: Bool
        /// Combined output, or the AppleScript error text — whatever there is to
        /// show the user when the fix didn't take.
        let message: String
    }

    /// Run a shell command as root behind the standard macOS auth prompt, keeping
    /// what it printed. The timeout is raised well past AppleScript's two-minute
    /// default because `-runFirstLaunch` routinely runs longer than that.
    private static func runAdmin(_ command: String) -> AdminResult {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        with timeout of 3600 seconds
            do shell script "\(escaped)" with administrator privileges
        end timeout
        """
        var err: NSDictionary?
        let result = NSAppleScript(source: script)?.executeAndReturnError(&err)
        if let err {
            let code = err[NSAppleScript.errorNumber] as? Int ?? 0
            let text = err[NSAppleScript.errorMessage] as? String ?? String(localized: "Unknown error \(code).")
            // -128 is the user dismissing the auth prompt.
            return AdminResult(cancelled: code == -128, message: text)
        }
        return AdminResult(cancelled: false, message: result?.stringValue ?? "")
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Seconds a toolchain probe may take. These are local commands that answer in
    /// milliseconds; one still running after this is stuck, and without a bound it
    /// would park the thread waiting on it for as long as the tool hangs.
    private static let probeTimeout: TimeInterval = 30

    /// Run a tool with its output discarded and report the exit status, or nil if
    /// it couldn't be launched at all.
    private static func exitStatus(_ path: String, _ args: [String]) -> Int32? {
        (try? ProcessSupervisor.shared.runSync(URL(fileURLWithPath: path), args: args,
                                                timeout: probeTimeout))?.exitCode
    }

    /// Run a tool and capture stdout, or nil if it can't be launched.
    private static func runCapturing(_ path: String, _ args: [String]) -> String? {
        (try? ProcessSupervisor.shared.runSync(URL(fileURLWithPath: path), args: args,
                                                timeout: probeTimeout))?.stdoutText
    }

    /// Resolve `tool` through a login shell, so nvm and fnm shims count. Gives up
    /// after 5 seconds, because a slow dotfile must not hang node resolution.
    static func whichViaShell(_ tool: String) -> String? {
        let result = try? ProcessSupervisor.shared.runSync(
            URL(fileURLWithPath: "/bin/zsh"),
            args: ["-lc", "command -v \(tool)"],
            timeout: 5)
        guard let result, result.outcome == .exited else { return nil }
        let out = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? nil : out
    }

    // MARK: - Legacy engine: the run

    /// What a run of the old engine can fail on. `.cliNotFound` outlives the
    /// engine: it is the launch failure `ConversionPipelineTests` throws to prove
    /// the pipeline reports a launch failure and gives the engine slot back.
    enum RunError: LocalizedError {
        case nodeNotFound
        case cliNotFound
        case alreadyRunning

        var errorDescription: String? {
            switch self {
            case .nodeNotFound:
                return String(localized: "Node.js not found. Install Node 18+ (e.g. `brew install node`).")
            case .cliNotFound:
                return String(localized: "Engine missing from the app bundle — reinstall Agent Duck.")
            case .alreadyRunning:
                return String(localized: "A task is already running.")
            }
        }
    }

    /// Run the CLI with the given args, streaming its output. The caller must hold
    /// the engine slot (`CLILease`) from before this call until `onExit` releases
    /// it, and must call this on the main thread. `onLine` fires on the main queue
    /// for each output line, and `onExit` fires on the main queue after the last
    /// line with the exit code.
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        try run(args: args, onLine: onLine, onExit: onExit, timeout: nil)
    }

    /// The same run with a deadline. A run that passes `timeout` has its process
    /// group stopped, and `onExit` still fires with the status it ended with, so the
    /// caller gives the engine slot back instead of holding it forever.
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void,
             timeout: TimeInterval?) throws {
        lock.lock()
        let busy = activeRun != nil
        lock.unlock()
        guard !busy else { throw RunError.alreadyRunning }
        guard let node = Self.resolveNode() else { throw RunError.nodeNotFound }
        guard let cli = Self.resolveCLIScript() else { throw RunError.cliNotFound }

        let invocation = Self.invocation(node: node, cli: cli, args: args)
        let run = try ProcessSupervisor.shared.start(
            invocation.executable,
            args: invocation.arguments,
            env: invocation.environment,
            cwd: invocation.workingDirectory,
            timeout: timeout,
            onLine: { _, line in DispatchQueue.main.async { onLine(line) } }
        ) { result in
            // Both callbacks land on the main queue in the order the supervisor
            // finished them, so the last line always precedes the exit.
            DispatchQueue.main.async {
                self.setActive(nil)
                onExit(result.exitCode)
            }
        }
        setActive(run)
    }

    /// Run the CLI to completion off the main thread and return the exit status and
    /// combined output, or nil when node or the engine isn't available. It takes
    /// the engine slot like any other run, so it waits behind a conversion instead
    /// of overlapping one, and it gives up after `runOnceTimeout`.
    static func runOnce(args: [String]) async -> (Int32, String)? {
        // Resolving node shells out to `which` through a login shell, which blocks
        // the thread it waits on, so it runs on a thread of its own rather than a
        // cooperative-pool thread.
        let paths = await (try? ProcessSupervisor.offPool { () -> (node: URL, cli: URL)? in
            guard let node = CLIRunner.resolveNode(),
                  let cli = CLIRunner.resolveCLIScript() else { return nil }
            return (node, cli)
        }) ?? nil
        guard let paths else { return nil }

        let invocation = invocation(node: paths.node, cli: paths.cli, args: args)
        let lease = CLILease.shared
        let token: CLILease.Token
        do {
            token = try await lease.acquire(owner: .query)
        } catch {
            // Another copy of the app owns the engine, so this query reports why
            // instead of running beside it.
            return (-1, error.localizedDescription)
        }
        let outcome: (Int32, String)
        do {
            let result = try await ProcessSupervisor.shared.run(
                invocation.executable,
                args: invocation.arguments,
                env: invocation.environment,
                cwd: invocation.workingDirectory,
                timeout: runOnceTimeout)
            outcome = (result.exitCode, result.outputText)
        } catch {
            outcome = (-1, error.localizedDescription)
        }
        await lease.release(token)
        return outcome
    }

    /// What it takes to run `cli` under `node`: the argv after node, the working
    /// directory (the engine root, so relative template paths resolve) and the
    /// environment, with a PATH the engine can trust.
    struct Invocation {
        let executable: URL
        let arguments: [String]
        let workingDirectory: URL
        let environment: [String: String]
    }

    static func invocation(node: URL, cli: URL, args: [String]) -> Invocation {
        var env = ProcessInfo.processInfo.environment
        // The engine resolves xcrun and xcodebuild by bare name, and it signs the
        // .appex with the user's certificate. /opt/homebrew/bin is user-writable,
        // so putting it on PATH would let a shim intercept the signing step. node
        // is passed by absolute path, so nothing here needs a package manager
        // directory, and the inherited PATH is dropped for the same reason.
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        return Invocation(executable: node,
                          arguments: [cli.path] + args,
                          workingDirectory: cli.deletingLastPathComponent().deletingLastPathComponent(),
                          environment: env)
    }

    /// Stops the CLI run in flight, if there is one. Thread-safe, because the
    /// lease's cancel action calls it from the lease's executor.
    func cancel() {
        lock.lock()
        let run = activeRun
        lock.unlock()
        run?.cancel()
    }

    private func setActive(_ run: ProcessRun?) {
        lock.lock()
        activeRun = run
        lock.unlock()
    }
}
