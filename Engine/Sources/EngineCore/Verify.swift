import Foundation

/// Checks the bundles the packaging stage built, without trusting that it built
/// them correctly.
///
/// Spec: `docs/architecture/pipeline.md` §Stage 7 — "kiểm lại trên thư mục
/// staging, không tin kết quả của stage 6". Two of the four checks live here:
/// the bundle identity the app will register, and the signature macOS will
/// accept. The other two (manifest paths on disk, no build paths left in the
/// bundle) belong to emit, where the staged tree is still in hand.
///
/// Nothing here reads a plist with a parser of its own. `plutil` is the same
/// answer the system gives, so "CFBundleIdentifier is X" means X to Safari too.
public struct Verifier: Sendable {
    /// What a verified bundle is.
    public struct Verification: Sendable, Equatable {
        /// The app's `CFBundleIdentifier`, read from the built bundle.
        public var bundleID: String
        public var appexBundleID: String?
        /// `codesign --verify --deep --strict` passed.
        public var signed: Bool
        /// Signed ad-hoc: no team, no certificate. Valid for macOS, not for
        /// Gatekeeper, and the report has to say which one it is.
        public var adhoc: Bool
        public var authorities: [String]

        public init(
            bundleID: String,
            appexBundleID: String? = nil,
            signed: Bool,
            adhoc: Bool,
            authorities: [String] = []
        ) {
            self.bundleID = bundleID
            self.appexBundleID = appexBundleID
            self.signed = signed
            self.adhoc = adhoc
            self.authorities = authorities
        }
    }

    /// `/usr/bin/plutil`. On the safe PATH (`Subprocess.safePATH`), so it is
    /// named absolutely for the same reason the Apple tools are.
    public static let plutil = "/usr/bin/plutil"

    private let launcher: ToolLauncher
    private let environment: [String: String]

    public init(
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment()
    ) {
        self.launcher = launcher
        self.environment = environment
    }

    /// Runs every check and throws the first failure with the code that names it.
    ///
    /// Order matters for cost, not for correctness: identity first, signature
    /// second, because reading two plists is cheaper than a deep verification
    /// walk and a wrong bundle id fails the install regardless of the signature.
    public func verify(
        app: URL,
        appex: URL? = nil,
        expectedBundleID: String? = nil
    ) throws -> Verification {
        let appBundleID = try bundleID(of: app, kind: "app")

        if let expectedBundleID, expectedBundleID != appBundleID {
            throw EngineError(
                code: .bundleIDMismatch,
                message: "app bundle id \(appBundleID) does not match \(expectedBundleID)",
                detail: app.path,
                phase: .installing
            )
        }

        var appexBundleID: String?
        if let appex {
            let id = try bundleID(of: appex, kind: "appex")
            // Safari only loads an app extension whose bundle id is nested under
            // the containing app's, which is why the packager derives it rather
            // than taking it. A flat id here means the project was patched wrong.
            guard XcodeProject.extensionSuffixes.contains(where: { id == appBundleID + $0 }) else {
                throw EngineError(
                    code: .bundleIDMismatch,
                    message: "appex bundle id does not match the app",
                    detail: "\(id) is not \(appBundleID) + one of \(XcodeProject.extensionSuffixes)",
                    phase: .installing
                )
            }
            appexBundleID = id
        }

        let signature = try signature(of: app)

        return Verification(
            bundleID: appBundleID,
            appexBundleID: appexBundleID,
            signed: true,
            adhoc: signature.adhoc,
            authorities: signature.authorities
        )
    }

    // MARK: - Bundle identity

    /// `CFBundleIdentifier`, read by `plutil`.
    ///
    /// A bundle without one is not a bundle: macOS will refuse to launch it, and
    /// no `BUNDLE_ID_MISMATCH` comparison could be true or false about a missing
    /// value. That is `PACKAGER_NO_OUTPUT` — the packager produced something, but
    /// not an app.
    func bundleID(of bundle: URL, kind: String) throws -> String {
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        guard FileManager.default.fileExists(atPath: plist.path) else {
            throw EngineError(
                code: .packagerNoOutput,
                message: "the \(kind) has no Info.plist",
                detail: plist.path,
                phase: .installing
            )
        }

        let result: ToolResult
        do {
            result = try launcher(
                Verifier.plutil,
                ["-extract", "CFBundleIdentifier", "raw", "-o", "-", plist.path],
                nil,
                environment,
                30
            )
        } catch {
            throw EngineError(
                code: .packagerNoOutput,
                message: "cannot read the \(kind)'s Info.plist",
                detail: "\(plist.path): \(error)",
                phase: .installing
            )
        }

        let value = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.exitCode == 0, !value.isEmpty, value != "null" else {
            throw EngineError(
                code: .packagerNoOutput,
                message: "the \(kind) has no CFBundleIdentifier",
                detail: "\(plist.path): \(Verifier.tail(result))",
                phase: .installing
            )
        }
        return value
    }

    // MARK: - Signature

    struct Signature: Sendable, Equatable {
        var adhoc: Bool
        var authorities: [String]
    }

    /// Verifies the signature, then asks `codesign -dvv` what kind it is.
    ///
    /// Two calls on purpose: `--verify` answers "will macOS load this" and `-dvv`
    /// answers "with what". Only the second can tell an ad-hoc signature from a
    /// team one, and the report has to say which — `signed: true, adhoc: true` is
    /// a different situation for the user than a Developer ID signature.
    func signature(of app: URL) throws -> Signature {
        let verify: ToolResult
        do {
            verify = try launcher(
                SystemTool.codesign,
                ["--verify", "--deep", "--strict", app.path],
                nil,
                environment,
                300
            )
        } catch {
            throw EngineError(
                code: .signingFailed,
                message: "codesign could not run",
                detail: "\(app.path): \(error)",
                phase: .installing
            )
        }

        guard verify.exitCode == 0 else {
            throw EngineError(
                code: .signingFailed,
                message: "codesign exited \(verify.exitCode)",
                detail: "\(app.path): \(Verifier.tail(verify))",
                phase: .installing
            )
        }

        let display = try? launcher(
            SystemTool.codesign,
            ["-dvv", app.path],
            nil,
            environment,
            60
        )
        let description = display.map { $0.stderr + "\n" + $0.stdout } ?? ""

        return Signature(
            adhoc: description.contains("Signature=adhoc"),
            authorities: Verifier.authorities(in: description)
        )
    }

    /// `Authority=Developer ID Application: …` lines, in the order codesign
    /// printed them. The first is the leaf and is what the report shows.
    static func authorities(in description: String) -> [String] {
        description
            .split(separator: "\n")
            .compactMap { line -> String? in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("Authority=") else { return nil }
                return String(trimmed.dropFirst("Authority=".count))
            }
    }

    /// The last few lines of a failed tool, for a `detail` that says why without
    /// reproducing a whole build log.
    static func tail(_ result: ToolResult, lines: Int = 8) -> String {
        let text = (result.stderr.isEmpty ? result.stdout : result.stderr)
            .split(separator: "\n", omittingEmptySubsequences: true)
        return text.suffix(lines).joined(separator: "\n")
    }
}
