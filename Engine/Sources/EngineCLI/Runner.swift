import EngineCore
import Foundation

/// The four exit codes from §6. Nothing else may leave this process.
public enum ExitCode: Int32, Sendable {
    case ok = 0
    case engineError = 1
    case usage = 2
    case cancelled = 130
}

/// Turns argv into events and an exit code.
///
/// Both output channels are injected so tests can assert on the exact bytes
/// without spawning a process.
public struct Runner {
    private let stdout: (String) -> Void
    private let stderr: (String) -> Void
    private let launcher: ToolLauncher
    private let reportDirectoryOverride: URL?
    private let installDirectoryOverride: URL?

    /// `launcher` defaults to the real subprocess runner; tests inject a scripted
    /// one so a full run never spawns `xcodebuild` (ADR 0003's seam, one level up).
    /// `reportDirectory` defaults to the app's reports folder; tests inject a
    /// temporary one so a run never writes into the real Application Support.
    /// `installDirectory` defaults to `/Applications`; tests inject a temporary
    /// one so a `--install` run never touches the real Applications folder.
    public init(
        stdout: @escaping (String) -> Void = Runner.writeToStandardOutput,
        stderr: @escaping (String) -> Void = Runner.writeToStandardError,
        launcher: @escaping ToolLauncher = Subprocess.system,
        reportDirectory: URL? = nil,
        installDirectory: URL? = nil
    ) {
        self.stdout = stdout
        self.stderr = stderr
        self.launcher = launcher
        self.reportDirectoryOverride = reportDirectory
        self.installDirectoryOverride = installDirectory
    }

    public func run(arguments: [String]) -> ExitCode {
        let invocation: Invocation
        do {
            invocation = try Invocation.parse(arguments)
        } catch let error as InvocationError {
            stderr("vibeduck-engine: \(error.message)")
            return .usage
        } catch {
            stderr("vibeduck-engine: \(error)")
            return .usage
        }

        if invocation.help {
            stdout(Runner.usage)
            return .ok
        }

        // No `--contract-version` means a human is driving. §2 keeps that mode
        // prose-only, and stdout must not carry JSONL in it. The prose renderer
        // is not written yet; the stages behind it are.
        guard let requested = invocation.contractVersion else {
            stdout("vibeduck-engine: prose output is not implemented yet.")
            stdout("Pass --contract-version \(Contract.version) for JSONL, or --help.")
            return .engineError
        }

        // §7 rule 1: answer with the highest version we support that is not
        // above what the caller asked for.
        guard let version = Contract.supported.filter({ $0 <= requested }).max() else {
            // §7 rule 2: the one case where the engine writes JSONL before the
            // version is agreed. It uses its own `v`, and the app must still be
            // able to read the line.
            let emitter = Emitter(version: Contract.version, sink: stdout)
            emitter.emit(.error(EngineError(
                code: .contractVersionUnsupported,
                message: "engine speaks contract \(Contract.version), app needs \(requested)"
            )))
            return .usage
        }

        if invocation.probe {
            let emitter = Emitter(version: version, sink: stdout)
            emitter.emit(.phase(.checking, detail: "probe"))
            return .ok
        }

        guard let input = invocation.inputPath else {
            stderr("vibeduck-engine: no input path")
            return .usage
        }

        let emitter = Emitter(version: version, sink: stdout)

        // A missing input is a different problem from a broken one, and the app
        // shows a different fix for each, so it is checked before the pipeline.
        guard FileManager.default.fileExists(atPath: input) else {
            emitter.emit(.error(EngineError(
                code: .inputNotFound,
                message: "input not found: \(input)",
                phase: .extracting
            )))
            return .engineError
        }

        // Workspaces of runs that were killed — a SIGTERM never runs their `defer` —
        // hold a whole DerivedData build each, so sweep the old ones before making
        // a new one. Anything younger than a day is left alone: another engine
        // process may legitimately be running in it.
        Self.removeStaleWorkspaces()

        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-engine-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workspace) }

        do {
            try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
            // The names the app passes come from its own settings, not from the
            // extension: it names the app, it owns its bundle id, and it knows
            // which team to sign with and whether to install.
            let packaging = PackagingOptions(
                appName: invocation.appName,
                bundleID: invocation.bundleID,
                team: invocation.team,
                install: invocation.install,
                installDirectory: installDirectoryOverride ?? URL(fileURLWithPath: "/Applications"),
                packaging: invocation.packaging ?? .template,
                hostTemplate: invocation.hostTemplate.map { URL(fileURLWithPath: $0) }
            )
            // The report outlives the run: it is the product, and the workspace
            // it was built in is deleted by the `defer` above. One directory per
            // run keeps the JSON and its Markdown together.
            let reportDirectory = reportDirectoryOverride ?? Runner.reportDirectory()
            try Pipeline(
                emitter: emitter,
                workspace: workspace,
                launcher: launcher,
                packaging: packaging,
                reportDirectory: reportDirectory
            )
            .run(input: input)
            return .ok
        } catch let error as EngineError {
            emitter.emit(.error(error))
            return .engineError
        } catch {
            emitter.emit(.error(EngineError(code: .internalError, message: "\(error)")))
            return .engineError
        }
    }

    /// Removes `vibeduck-engine-*` workspaces older than `maxAge` from `directory`.
    /// A run that is signalled never reaches its cleanup `defer`, and its workspace
    /// contains a full `-derivedDataPath` build, so abandoned runs otherwise pile up
    /// in the temp directory until the periodic reaper gets them. Injectable
    /// parameters so a test never touches the real temp directory.
    static func removeStaleWorkspaces(
        in directory: URL = FileManager.default.temporaryDirectory,
        now: Date = Date(),
        maxAge: TimeInterval = 24 * 3600,
        fileManager: FileManager = .default
    ) {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for entry in entries where entry.lastPathComponent.hasPrefix("vibeduck-engine-") {
            let modified = (try? entry.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? now
            guard now.timeIntervalSince(modified) > maxAge else { continue }
            try? fileManager.removeItem(at: directory.appendingPathComponent(entry.lastPathComponent))
        }
    }

    static let usage = """
        vibeduck-engine — convert a Chrome extension into a Safari Web Extension

        Usage:
          vibeduck-engine <input> [options]

        Options:
          --contract-version <N>  speak JSONL at contract version N (the app's mode)
          --probe                 emit one event and exit 0, to prove the engine runs
          --install               copy the built app into /Applications
          --team <id>             signing team id, "auto" to detect one, "adhoc" to sign ad-hoc
          --app-name <name>       name of the app to build
          --bundle-id <id>        bundle id of the app to build
          --packaging <mode>      how the app is produced: "template" (default) fills in
                                  the prebuilt host template and needs no Xcode; "xcode"
                                  builds it with xcodebuild instead
          --host-template <path>  the host template to assemble from; default is the one
                                  staged beside the engine in the app bundle
          --help, -h              this text

        Without --contract-version the engine prints prose for a human. With it,
        stdout carries JSONL only — see docs/specs/engine-contract.md.
        """

    /// Where this run's `CONVERSION_REPORT.{json,md}` go.
    ///
    /// The same tree the app keeps its own attachments in
    /// (`Sources/Features/Health/ReportStore.swift`), so a user filing a bug finds
    /// the conversion report and the app report side by side. One directory per
    /// run: two conversions of the same extension must not overwrite each other's
    /// evidence. The timestamp alone does not identify a run — a batch converts
    /// several extensions at once and they all start inside the same second — so
    /// each folder carries a short id of its own.
    static func reportDirectory(
        date: Date = Date(),
        runID: String = UUID().uuidString.prefix(6).lowercased(),
        fileManager: FileManager = .default
    ) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        let base = fileManager
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first
            ?? fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)

        return base
            .appendingPathComponent("Vibeduck", isDirectory: true)
            .appendingPathComponent("reports", isDirectory: true)
            .appendingPathComponent("\(formatter.string(from: date))-\(runID)", isDirectory: true)
    }

    public static func writeToStandardOutput(_ line: String) {
        write(line, to: .standardOutput)
    }

    public static func writeToStandardError(_ line: String) {
        write(line, to: .standardError)
    }

    /// `FileHandle.write` is unbuffered, which is the point: §2 requires each
    /// line to be flushed as it is produced.
    private static func write(_ line: String, to handle: FileHandle) {
        guard let data = (line + "\n").data(using: .utf8) else { return }
        handle.write(data)
    }
}
