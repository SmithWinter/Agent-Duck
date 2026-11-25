import Foundation

/// Copies a finished app where the user's Safari can see it, then tells
/// Launch Services about it.
///
/// Spec: `docs/specs/engine-contract.md` §5 (`INSTALL_FAILED`) and §3.4 — the
/// `app` artifact's path is what the app writes into history, so it has to be the
/// path the user will actually open, not the one inside the build workspace.
///
/// `~/Applications` rather than `/Applications`: writing to `/Applications`
/// needs the user to authenticate, and the engine has no way to ask. A per-user
/// install is what the app can do unattended, and Safari registers per-user
/// extensions from either.
public enum Installer {
    /// Where the bundles go. Injected so a test never touches the real one.
    public struct Destination: Sendable, Equatable {
        public let directory: URL

        public init(directory: URL) {
            self.directory = directory
        }

        public static func userApplications(
            home: URL = FileManager.default.homeDirectoryForCurrentUser
        ) -> Destination {
            Destination(directory: home.appendingPathComponent("Applications", isDirectory: true))
        }
    }

    public struct Installed: Sendable, Equatable {
        /// The copy the user will open.
        public let app: URL
        /// Launch Services accepted the bundle. Without this Safari does not list
        /// the extension even though the files are on disk.
        public let registered: Bool
    }

    /// `/System/Library/.../lsregister`. Not on the safe `PATH` — it is a deep
    /// bundle helper, not a user-facing tool — so it is named absolutely.
    public static let lsregister =
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/"
        + "LaunchServices.framework/Support/lsregister"

    /// `/usr/bin/ditto`. The copy for a bundle: `FileManager.copyItem` drops
    /// extended attributes on some paths, and `ditto` is what every macOS
    /// installer uses for exactly this.
    public static let ditto = "/usr/bin/ditto"

    public static func install(
        app: URL,
        into destination: Destination,
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment(),
        fileManager: FileManager = .default
    ) throws -> Installed {
        do {
            try fileManager.createDirectory(
                at: destination.directory,
                withIntermediateDirectories: true
            )
        } catch {
            throw EngineError(
                code: .installFailed,
                message: "could not install to \(destination.directory.path)",
                detail: "\(error)",
                phase: .installing
            )
        }

        let target = destination.directory.appendingPathComponent(
            app.lastPathComponent,
            isDirectory: true
        )

        // Replacing the previous conversion of the same extension is the normal
        // case: converting twice must not fail because the first copy is there.
        if fileManager.fileExists(atPath: target.path) {
            do {
                try fileManager.removeItem(at: target)
            } catch {
                throw EngineError(
                    code: .installFailed,
                    message: "could not replace the installed copy",
                    detail: "\(target.path): \(error)",
                    phase: .installing
                )
            }
        }

        let copy = try run(
            ditto,
            [app.path, target.path],
            launcher: launcher,
            environment: environment
        )
        guard copy.exitCode == 0 else {
            throw EngineError(
                code: .installFailed,
                message: "could not install to \(destination.directory.path)",
                detail: "\(copy.exitCode): \(Verifier.tail(copy))",
                phase: .installing
            )
        }

        try register(app: target, launcher: launcher, environment: environment)

        return Installed(app: target, registered: true)
    }

    /// Tells Launch Services about a bundle that is already in place.
    ///
    /// Separate from `install` because packaging copies the bundle itself: the
    /// step that is easy to forget is the registration, not the copy, and a
    /// forgotten registration looks like a conversion that worked until the user
    /// opens Safari and finds nothing.
    @discardableResult
    public static func register(
        app: URL,
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment()
    ) throws -> URL {
        let result = try run(
            lsregister,
            ["-f", app.path],
            launcher: launcher,
            environment: environment
        )
        guard result.exitCode == 0 else {
            throw EngineError(
                code: .installFailed,
                message: "the app was copied but not registered",
                detail: "lsregister exited \(result.exitCode): \(Verifier.tail(result))",
                phase: .installing
            )
        }
        return app
    }

    private static func run(
        _ tool: String,
        _ arguments: [String],
        launcher: @escaping ToolLauncher,
        environment: [String: String]
    ) throws -> ToolResult {
        do {
            return try launcher(tool, arguments, nil, environment, 120)
        } catch {
            throw EngineError(
                code: .installFailed,
                message: "could not run \((tool as NSString).lastPathComponent)",
                detail: "\(tool): \(error)",
                phase: .installing
            )
        }
    }
}
