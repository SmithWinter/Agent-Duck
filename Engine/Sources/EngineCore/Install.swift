import Foundation

/// Copies a finished app where the user's Safari can see it, then registers it
/// with Launch Services and PlugInKit and waits for the daemon to confirm.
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

    /// `/usr/bin/pluginkit`. Safari lists web extensions from the PlugInKit
    /// database, and `lsregister` alone does not reliably put an appex into it,
    /// so registration has to name each appex itself.
    public static let pluginkit = "/usr/bin/pluginkit"

    /// The app extensions inside an app bundle, sorted so registration runs in
    /// a deterministic order. Empty when the app has no `Contents/PlugIns`.
    public static func appexPaths(in app: URL, fileManager: FileManager = .default) -> [URL] {
        let plugIns = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        return ((try? fileManager.contentsOfDirectory(atPath: plugIns.path)) ?? [])
            .filter { $0.hasSuffix(".appex") }
            .sorted()
            .map { plugIns.appendingPathComponent($0, isDirectory: true) }
    }

    public static func install(
        app: URL,
        into destination: Destination,
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment(),
        fileManager: FileManager = .default
    ) throws -> Installed {
        try install(
            app: app,
            into: destination,
            launcher: launcher,
            environment: environment,
            fileManager: fileManager,
            wait: .default
        )
    }

    /// The copy, with the registration window injectable.
    static func install(
        app: URL,
        into destination: Destination,
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment(),
        fileManager: FileManager = .default,
        wait: RegistrationWait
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

        // Copy into a staging folder beside the target, then swap it in.
        // Removing the installed copy first would leave the user with no
        // extension at all when the copy fails — a full disk mid-copy is the
        // realistic case — and the copy is the step most likely to fail. The
        // staging folder is on the same volume, so the swap can be atomic.
        let staging = destination.directory.appendingPathComponent(
            ".vibeduck-install-\(UUID().uuidString)",
            isDirectory: true
        )
        let copy = try run(
            ditto,
            [app.path, staging.path],
            launcher: launcher,
            environment: environment
        )
        guard copy.exitCode == 0 else {
            try? fileManager.removeItem(at: staging)
            throw EngineError(
                code: .installFailed,
                message: "could not install to \(destination.directory.path)",
                detail: "\(copy.exitCode): \(Verifier.tail(copy))",
                phase: .installing
            )
        }

        // Replacing the previous conversion of the same extension is the normal
        // case: converting twice must not fail because the first copy is there.
        do {
            if fileManager.fileExists(atPath: target.path) {
                _ = try fileManager.replaceItemAt(target, withItemAt: staging)
            } else {
                try fileManager.moveItem(at: staging, to: target)
            }
        } catch {
            try? fileManager.removeItem(at: staging)
            throw EngineError(
                code: .installFailed,
                message: "could not replace the installed copy",
                detail: "\(target.path): \(error)",
                phase: .installing
            )
        }

        try register(
            app: target,
            launcher: launcher,
            environment: environment,
            fileManager: fileManager,
            wait: wait
        )

        return Installed(app: target, registered: true)
    }

    /// How long PlugInKit gets to confirm an add, and how that wait is paced.
    ///
    /// `pluginkit -a` only queues an add: the daemon resolves the bundle later,
    /// and it may be rebuilding its database at the time. The read-back
    /// therefore polls, re-queues the add once halfway through, and gives up
    /// after the window. Injectable so a test counts the read-backs instead of
    /// spending the window on the wall clock.
    struct RegistrationWait: Sendable {
        /// Read-backs before the registration counts as unconfirmed.
        var attempts: Int
        /// Seconds between read-backs.
        var interval: TimeInterval
        /// The pause itself, so a caller can run the same sequence with no wait.
        var sleep: @Sendable (TimeInterval) -> Void

        /// Roughly 15s: long enough for a daemon that is mid-rescan, short
        /// enough that a bundle it never picks up fails the run.
        static let `default` = RegistrationWait(
            attempts: 15,
            interval: 1,
            sleep: { Thread.sleep(forTimeInterval: $0) }
        )

        /// The whole window, for the message a failed confirmation reports.
        var window: TimeInterval { Double(attempts) * interval }
    }

    /// Tells Launch Services about a bundle that is already in place, then tells
    /// PlugInKit about each of its extensions, and only reports success once the
    /// daemon lists this run's registration of it.
    ///
    /// Separate from `install` because packaging copies the bundle itself: the
    /// step that is easy to forget is the registration, not the copy, and a
    /// forgotten registration looks like a conversion that worked until the user
    /// opens Safari and finds nothing. Launch Services goes first because the
    /// daemon resolves an appex through the app's own record: announcing the
    /// appex before that record exists queues an add it cannot complete, and the
    /// extension then sits unregistered while every tool exits 0. A record the
    /// previous conversion left at the same path is removed before the add —
    /// `pluginkit -a` is a no-op on a record that already exists — and the
    /// read-back only counts a record whose UUID the run did not see before it
    /// added, so a record the swap just invalidated cannot stand in for this
    /// bundle's registration. An entry for the installed copy is what makes the
    /// extension visible — and what the app's own health check later looks for.
    @discardableResult
    public static func register(
        app: URL,
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment(),
        fileManager: FileManager = .default
    ) throws -> URL {
        try register(
            app: app,
            launcher: launcher,
            environment: environment,
            fileManager: fileManager,
            wait: .default
        )
    }

    /// The registration body, with the confirmation window injectable.
    @discardableResult
    static func register(
        app: URL,
        launcher: @escaping ToolLauncher = Subprocess.system,
        environment: [String: String] = Subprocess.safeEnvironment(),
        fileManager: FileManager = .default,
        wait: RegistrationWait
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

        let appexes = appexPaths(in: app, fileManager: fileManager)
        let verifier = Verifier(launcher: launcher, environment: environment)
        // Each appex is asked about before it is touched. The records the
        // previous conversion left behind sit at the same path — the install
        // swaps the bundle in place — and an add on an existing record is a
        // no-op the daemon answers with exit 0, so they are removed and their
        // UUIDs remembered: the read-back below must prove the daemon picked
        // up this bundle, not that a record with this path exists.
        var staleUUIDs: [URL: Set<String>] = [:]
        for appex in appexes {
            staleUUIDs[appex] = try existingRecordUUIDs(
                at: appex,
                verifier: verifier,
                launcher: launcher,
                environment: environment
            )
            try remove(appex, launcher: launcher, environment: environment)
            try add(appex, launcher: launcher, environment: environment)
        }

        // Every add is queued, not done: the daemon's answer is the only proof,
        // so each appex is read back before the run reports success.
        for appex in appexes {
            try confirm(
                appex,
                stale: staleUUIDs[appex] ?? [],
                verifier: verifier,
                launcher: launcher,
                environment: environment,
                wait: wait
            )
        }
        return app
    }

    /// Asks the daemon to add the appex. Exit 0 means queued, not registered.
    private static func add(
        _ appex: URL,
        launcher: @escaping ToolLauncher,
        environment: [String: String]
    ) throws {
        let added = try run(
            pluginkit,
            ["-a", appex.path],
            launcher: launcher,
            environment: environment
        )
        guard added.exitCode == 0 else {
            throw EngineError(
                code: .installFailed,
                message: "the app was copied but not registered",
                detail: "pluginkit -a \(appex.lastPathComponent) exited \(added.exitCode): \(Verifier.tail(added))",
                phase: .installing
            )
        }
    }

    /// Removes the records already at this appex's path. Best-effort: a fresh
    /// install has nothing to remove, and the refusal that answers is the
    /// normal state, not a problem — the add and the read-back below are what
    /// decide the outcome.
    private static func remove(
        _ appex: URL,
        launcher: @escaping ToolLauncher,
        environment: [String: String]
    ) throws {
        _ = try run(
            pluginkit,
            ["-r", appex.path],
            launcher: launcher,
            environment: environment
        )
    }

    /// The UUIDs of the records already registered at this appex's path, read
    /// once before the run removes and re-adds them. A record at another path,
    /// or one the listing gives no UUID, says nothing about this copy.
    private static func existingRecordUUIDs(
        at appex: URL,
        verifier: Verifier,
        launcher: @escaping ToolLauncher,
        environment: [String: String]
    ) throws -> Set<String> {
        let identifier = try verifier.bundleID(of: appex, kind: "appex")
        let listing = try run(
            pluginkit,
            ["-mAvvv", "-i", identifier],
            launcher: launcher,
            environment: environment
        )
        guard listing.exitCode == 0 else {
            throw EngineError(
                code: .installFailed,
                message: "the app was copied but not registered",
                detail: "pluginkit -mAvvv -i \(identifier) exited \(listing.exitCode): \(Verifier.tail(listing))",
                phase: .installing
            )
        }
        let wanted = normalizedPath(appex.path)
        return Set(
            registeredRecords(in: listing.stdout)
                .filter { normalizedPath($0.path) == wanted }
                .compactMap(\.uuid)
        )
    }

    /// Waits for PlugInKit to list this run's registration of the appex: a
    /// record at the installed path whose UUID the run did not see before it
    /// added. The record the previous conversion left at the same path never
    /// satisfies that, whichever side of the removal the daemon is on. Asks the
    /// daemon to add it once more halfway through, in case the first add was
    /// dropped while the database was being rebuilt. A copy the daemon never
    /// picks up is an extension Safari does not have, so it fails the run.
    private static func confirm(
        _ appex: URL,
        stale: Set<String>,
        verifier: Verifier,
        launcher: @escaping ToolLauncher,
        environment: [String: String],
        wait: RegistrationWait
    ) throws {
        let identifier = try verifier.bundleID(of: appex, kind: "appex")
        let wanted = normalizedPath(appex.path)
        let attempts = max(wait.attempts, 1)
        for attempt in 1...attempts {
            let listing = try run(
                pluginkit,
                ["-mAvvv", "-i", identifier],
                launcher: launcher,
                environment: environment
            )
            guard listing.exitCode == 0 else {
                throw EngineError(
                    code: .installFailed,
                    message: "the app was copied but not registered",
                    detail: "pluginkit -mAvvv -i \(identifier) exited \(listing.exitCode): \(Verifier.tail(listing))",
                    phase: .installing
                )
            }
            let confirmed = registeredRecords(in: listing.stdout)
                .contains { record in
                    guard normalizedPath(record.path) == wanted, let uuid = record.uuid else { return false }
                    return !stale.contains(uuid)
                }
            if confirmed {
                return
            }
            guard attempt < attempts else { break }
            if attempt == attempts / 2 {
                try add(appex, launcher: launcher, environment: environment)
            }
            wait.sleep(wait.interval)
        }
        throw EngineError(
            code: .installFailed,
            message: "the app was copied but not registered",
            detail: "PlugInKit did not confirm the registration of \(appex.lastPathComponent) within \(Int(wait.window)) seconds",
            phase: .installing
        )
    }

    /// One registered copy in a `pluginkit -mAvvv -i` listing: the path it
    /// lives at, and the UUID the daemon assigned that registration. The UUID
    /// is what tells this run's add from a record the previous conversion left
    /// behind at the same path.
    struct RegisteredRecord: Equatable, Sendable {
        let path: String
        var uuid: String?
    }

    /// The records a `pluginkit -mAvvv -i` listing names: one block per
    /// registered copy, the path before the UUID the daemon assigned it. A
    /// block the listing gives no UUID keeps `nil`, which a confirmation never
    /// takes for this run's registration.
    static func registeredRecords(in listing: String) -> [RegisteredRecord] {
        var records: [RegisteredRecord] = []
        for line in listing.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let path = lineValue(trimmed, prefix: "Path = ") {
                records.append(RegisteredRecord(path: path, uuid: nil))
            } else if let uuid = lineValue(trimmed, prefix: "UUID = "),
                      let last = records.indices.last, records[last].uuid == nil {
                records[last].uuid = uuid
            }
        }
        return records
    }

    /// The text after `prefix` on a line that carries it, or nil on any other.
    private static func lineValue(_ line: String, prefix: String) -> String? {
        guard line.hasPrefix(prefix) else { return nil }
        return String(line.dropFirst(prefix.count))
    }

    /// The `Path = …` lines of a `pluginkit -mAvvv -i` listing: one per
    /// registered copy, at the path that copy lives at.
    static func registeredPaths(in listing: String) -> [String] {
        registeredRecords(in: listing).map(\.path)
    }

    /// Symlinks resolved, then decomposed, which is how the app compares the
    /// same path: `/var` and `/private/var` are one folder, and a non-ASCII app
    /// name can reach either side spelled NFC or NFD.
    static func normalizedPath(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            .decomposedStringWithCanonicalMapping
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
