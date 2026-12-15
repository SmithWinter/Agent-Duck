import Foundation

/// The native engine, `vibeduck-engine`. It ships inside the app at
/// `Contents/Resources/engine/`, beside where the node engine used to live, and it
/// speaks the JSONL contract in `docs/specs/engine-contract.md` instead of prose.
/// A run asks for a contract version on argv and hands each stdout line to the
/// pipeline untouched, because decoding is `ConversionPipeline`'s job.
///
/// ADR-0003 keeps the engine behind the process boundary: it is a helper binary
/// started through `ProcessSupervisor`, never linked in-process, so a crash inside
/// the engine cannot take the app down and cancel is `killpg` on the engine's own
/// process group — real, not cooperative.
// Invariant: the only mutable state, `activeRun`, is read and written under
// `lock`, because `cancel()` is reached from the lease's executor.
final class NativeEngine: ConversionEngine, @unchecked Sendable {
    /// The highest contract version this build knows, and the one every run asks
    /// for: the engine answers at or below it (contract §7).
    static let contractVersion = 1

    /// The binary this build ships. Nil means the bundle has no engine, which is a
    /// broken install rather than a normal state.
    static var bundledBinary: URL? {
        guard let binary = Bundle.main.resourceURL?
            .appendingPathComponent("engine/vibeduck-engine", isDirectory: false),
            FileManager.default.isExecutableFile(atPath: binary.path) else { return nil }
        return binary
    }

    /// The binary inside a specific bundle, for tests. Nil when that bundle has no
    /// engine or it is not executable.
    static func binary(inBundle bundle: Bundle) -> URL? {
        guard let url = bundle.resourceURL?
            .appendingPathComponent("engine/vibeduck-engine", isDirectory: false),
            FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        return url
    }

    /// The version the engine sits at. It is built from this repository and copied
    /// into the bundle, so it carries the app's own version: a native engine has no
    /// `package.json` to read a separate pin out of, and no reason to differ. Nil
    /// when the bundle has no engine, so the screens that show a version read the
    /// same "no engine here" as they do for a missing binary.
    static var version: String? { version(inBundle: .main) }

    /// The same version read out of a specific bundle, for tests.
    static func version(inBundle bundle: Bundle) -> String? {
        guard binary(inBundle: bundle) != nil,
              let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty else { return nil }
        return version
    }

    enum RunError: LocalizedError {
        /// No executable `vibeduck-engine` in the bundle. `ENGINE_MISSING` in the
        /// contract's error table (§5): the app emits it, the engine cannot.
        case engineMissing
        case alreadyRunning

        var errorDescription: String? {
            switch self {
            case .engineMissing:
                return String(localized: "Engine missing from the app bundle — reinstall Agent Duck.")
            case .alreadyRunning:
                return String(localized: "A task is already running.")
            }
        }
    }

    /// `args` as the engine reads them: the caller's flags plus the contract
    /// version, unless the caller named one itself.
    static func arguments(_ args: [String]) -> [String] {
        guard !args.contains("--contract-version") else { return args }
        return args + ["--contract-version", String(contractVersion)]
    }

    /// How one output line reads in the log. stdout is the engine's own text and
    /// passes through untouched; stderr is a build tool's complaint and carries a
    /// prefix, so a reader can tell it from the engine talking. The prefix also
    /// keeps a stderr line out of the JSONL reader, which claims only lines that
    /// open as an object.
    static func logLine(_ line: String, stream: ProcessStream) -> String {
        stream == .stderr ? "[stderr] " + line : line
    }

    private let lock = NSLock()
    private var activeRun: ProcessRun?
    private var storedOutcome: ProcessOutcome = .exited

    /// How the last completed run ended. Set in the completion handler before
    /// `onExit` fires, so a caller reading it right after `onExit` sees the real
    /// outcome: a deadline stop (`.timedOut`) is not the same as a cancel.
    var lastOutcome: ProcessOutcome {
        lock.lock(); defer { lock.unlock() }
        return storedOutcome
    }

    /// Runs the engine with the given args, streaming its output line by line. The
    /// caller must hold the engine slot (`CLILease`) from before this call until
    /// `onExit` releases it, and must call this on the main thread. `onLine` fires on
    /// the main queue for each output line (stdout is the JSONL data channel, stderr
    /// is log text), and `onExit` fires on the main queue after the last line with
    /// the exit code.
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
        guard let binary = Self.bundledBinary else { throw RunError.engineMissing }

        let run = try ProcessSupervisor.shared.start(
            binary,
            args: Self.arguments(args),
            env: Self.environment,
            // The engine makes its own session folder under the temp directory
            // (contract §8: argv carries the input, stdin is never read).
            cwd: FileManager.default.temporaryDirectory,
            timeout: timeout,
            onLine: { stream, line in
                let text = Self.logLine(line, stream: stream)
                DispatchQueue.main.async { onLine(text) }
            }
        ) { [weak self] result in
            // Both callbacks land on the main queue in the order the supervisor
            // finished them, so the last line always precedes the exit. The
            // outcome is recorded first, so `onExit`'s caller can read it.
            DispatchQueue.main.async {
                self?.setActive(nil)
                self?.setOutcome(result.outcome)
                onExit(result.exitCode)
            }
        }
        setActive(run)
    }

    /// Stops the engine run in flight, if there is one. Thread-safe, because the
    /// lease's cancel action calls it from the lease's executor. The supervisor sends
    /// SIGTERM to the engine's whole process group, so children the engine spawned
    /// (xcodebuild, codesign) die with it, then SIGKILL after the grace.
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

    private func setOutcome(_ outcome: ProcessOutcome) {
        lock.lock()
        storedOutcome = outcome
        lock.unlock()
    }

    /// The engine signs with the user's certificate and passes PATH down to
    /// its children (the `--packaging xcode` fallback resolves its compiler
    /// through it), so it gets a PATH with no user-writable directory on it.
    /// The rest of the environment stays: HOME is how it finds that certificate
    /// and TMPDIR is where it stages.
    private static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        return env
    }
}

extension NativeEngine: TimedConversionEngine {}
