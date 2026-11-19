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

    public init(
        stdout: @escaping (String) -> Void = Runner.writeToStandardOutput,
        stderr: @escaping (String) -> Void = Runner.writeToStandardError
    ) {
        self.stdout = stdout
        self.stderr = stderr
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

        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-engine-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workspace) }

        do {
            try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
            try Pipeline(emitter: emitter, workspace: workspace).run(input: input)
            return .ok
        } catch let error as EngineError {
            emitter.emit(.error(error))
            return .engineError
        } catch {
            emitter.emit(.error(EngineError(code: .internalError, message: "\(error)")))
            return .engineError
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
          --team <id>             signing team, or "auto"
          --app-name <name>       name of the app to build
          --bundle-id <id>        bundle id of the app to build
          --help, -h              this text

        Without --contract-version the engine prints prose for a human. With it,
        stdout carries JSONL only — see docs/specs/engine-contract.md.
        """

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
