import Foundation

/// One run of an external tool.
public struct ToolResult: Sendable, Equatable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String

    public init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

/// How the engine runs an external tool: `(tool, arguments, working directory,
/// environment, timeout)`. `timeout` is nil for "wait forever" (a build can
/// legitimately take many minutes) or a number of seconds after which the
/// production launcher kills the child — `codesign` and friends can hang on a
/// stuck keychain or timestamp server, and a hung tool must not hang the whole
/// conversion. Injected everywhere so a test can substitute a fake and never
/// spawn a real `xcodebuild` (ADR 0003 keeps the process boundary; the launcher
/// is the seam that makes it testable).
///
/// `@Sendable` because the production launcher is a `static let`: without it the
/// shared closure could capture mutable state, and the compiler refuses the
/// declaration.
public typealias ToolLauncher = @Sendable (String, [String], URL?, [String: String], TimeInterval?) throws -> ToolResult

/// Absolute paths of the Apple tools the emit stage drives. They all live in
/// `/usr/bin`, which is on the safe PATH, so pinning PATH is also what lets
/// their own children (`xcrun` spawning the packager, `xcodebuild` spawning
/// the compiler) resolve correctly.
public enum SystemTool: Sendable {
    public static let xcrun = "/usr/bin/xcrun"
    public static let xcodebuild = "/usr/bin/xcodebuild"
    public static let codesign = "/usr/bin/codesign"
    public static let security = "/usr/bin/security"
    /// Image resizing for the assembled app's `.icns`, and the `.icns` writer
    /// itself. Both ship with macOS, which is what lets the template path run on
    /// a Mac with no Xcode.
    public static let sips = "/usr/bin/sips"
    public static let iconutil = "/usr/bin/iconutil"
}

/// Runs external tools through `Process` with a pinned PATH.
///
/// The engine builds and signs with the user's own certificates by shelling out
/// to Apple's tools, so the environment those tools see is part of the security
/// boundary, not a convenience: `PATH` is always exactly `safePATH`. Nothing
/// from the caller's shell — a login-script-injected directory, a Homebrew
/// shim — can shadow `xcodebuild` or `codesign`. The app already cleans PATH
/// before spawning the engine (`Sources/CLIRunner.swift:469-481`); the engine
/// re-pins it for every child because it cannot trust what it inherited.
/// See `docs/architecture/overview.md` §3.
public enum Subprocess {
    /// The only PATH value the engine ever passes to a child process.
    public static let safePATH = "/usr/bin:/bin:/usr/sbin:/sbin"

    /// The engine's own environment with PATH pinned to `safePATH`. Everything
    /// else (HOME, TMPDIR, …) is inherited so `xcodebuild` still works.
    public static func safeEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = safePATH
        return environment
    }

    /// The production launcher: a real `Process`, killed when `timeout` passes.
    public static let system: ToolLauncher = { tool, arguments, directory, environment, timeout in
        try runProcess(tool, arguments, directory, environment, timeout: timeout)
    }

    private static func runProcess(
        _ tool: String,
        _ arguments: [String],
        _ directory: URL?,
        _ environment: [String: String],
        timeout: TimeInterval?
    ) throws -> ToolResult {
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        // Spawn through posix_spawn with POSIX_SPAWN_SETPGROUP so the child
        // leads its own process group from its first instruction. `Process.run`
        // execs immediately and POSIX only allows setpgid on a child before
        // exec, so setpgid-after-run always fails with EPERM (measured) and a
        // group kill at watchdog time would hit ESRCH. With the group armed at
        // spawn, the watchdog's kill(-pid) reaches grandchildren too.
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        // CLOEXEC_DEFAULT: the child gets only the fds the actions below hand it,
        // not the engine's whole fd table (report, log, workspace, input archive) —
        // a build script inside a converted extension must not be able to write
        // to them. `Process` set this by default; raw posix_spawn does not.
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attr, 0)

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, stdoutPipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, stderrPipe.fileHandleForWriting.fileDescriptor, STDERR_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        if let directory {
            posix_spawn_file_actions_addchdir_np(&actions, directory.path)
        }

        let argv: [UnsafeMutablePointer<CChar>?] = [strdup(tool)] + arguments.map { strdup($0) } + [nil]
        defer { for case let arg? in argv { free(arg) } }
        let envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { for case let env? in envp { free(env) } }

        var pid: pid_t = 0
        let spawnErrno = posix_spawn(&pid, tool, &actions, &attr, argv, envp)
        // The parent must drop its copies of the write ends, or the reads below
        // never see EOF once the child tree exits.
        stdoutPipe.fileHandleForWriting.closeFile()
        stderrPipe.fileHandleForWriting.closeFile()
        guard spawnErrno == 0 else {
            throw NSError(
                domain: "vibeduck-engine",
                code: Int(spawnErrno),
                userInfo: [NSLocalizedDescriptionKey:
                    "could not start \(tool): \(String(cString: strerror(spawnErrno)))"]
            )
        }
        // Immutable copy for the @Sendable watchdog closures below.
        let childPid = pid
        // Set once the child has been reaped: the SIGKILL escalation and the
        // stop-forwarding handler must not signal a pid that macOS has already
        // recycled to a stranger's process group. It is registered with the pid
        // so the handler can consult it — the entry itself stays registered
        // through the drain gap below, because a surviving grandchild keeps the
        // pipes open across the reap and a cancel in that gap should still reach it.
        let finished = FinishFlag()
        registerInFlight(childPid, finished)
        defer { unregisterInFlight(childPid) }

        // Watchdog: after `timeout` seconds a still-running child gets SIGTERM,
        // and SIGKILL five seconds later if it ignored that. Without a timeout
        // (a build) the watchdog is never armed. It is cancelled only after the
        // child has exited — a `defer` here would fire at the end of the `if`
        // scope and disarm it immediately. Liveness is probed with kill(pid, 0):
        // the main thread below owns the only waitpid, a second one here could
        // reap the child first and leave the status undefined.
        let buffer = OutputBuffer()
        var watchdog: DispatchSourceTimer?
        var killEscalation: DispatchWorkItem?
        if let timeout {
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler {
                guard kill(childPid, 0) == 0 else { return }
                buffer.setTimedOut()
                signalGroup(childPid, SIGTERM)
                // A WorkItem, not a bare asyncAfter block, so the cancel below can
                // disarm it: once waitpid has reaped the child the pid is free for
                // reuse and kill(pid, 0) would probe a stranger.
                let work = DispatchWorkItem {
                    guard !finished.isSet else { return }
                    if kill(childPid, 0) == 0 { signalGroup(childPid, SIGKILL) }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: work)
                killEscalation = work
            }
            timer.resume()
            watchdog = timer
        }

        // Drain both pipes on background queues before waiting, in chunks that
        // are appended as they arrive: reading only after the wait would
        // deadlock a chatty `xcodebuild` once the 64 KB pipe buffer fills, and
        // reading only to EOF would throw away every byte when the drain cap
        // below wins — the one moment (a wedged tool at its timeout) where the
        // output matters most.
        let drained = DispatchGroup()
        drained.enter()
        DispatchQueue.global().async {
            Self.drain(stdoutPipe.fileHandleForReading, into: buffer.appendStandard)
            drained.leave()
        }
        drained.enter()
        DispatchQueue.global().async {
            Self.drain(stderrPipe.fileHandleForReading, into: buffer.appendError)
            drained.leave()
        }
        // Retry on EINTR; any other failure must not decode as "exit code 0".
        var rawStatus: Int32 = 0
        var waited: pid_t
        repeat {
            waited = waitpid(pid, &rawStatus, 0)
        } while waited == -1 && errno == EINTR
        finished.set()
        // A grandchild that survived (or one that inherited the pipe write ends
        // before the group kill landed) keeps them open after the direct child
        // is gone, so cap the drain: return what was captured instead of
        // blocking forever on a read that will never see EOF.
        _ = drained.wait(timeout: .now() + 2)
        watchdog?.cancel()
        killEscalation?.cancel()

        var stderr = String(decoding: buffer.error, as: UTF8.self)
        let exitCode: Int32
        if waited == -1 {
            exitCode = -1
            stderr += "\nvibeduck-engine: could not wait for \(tool)"
        } else {
            // Same encoding as Process.terminationStatus: the exit code when the
            // child exited, the signal number when it was killed. The WIF*/W* C
            // macros are not imported into Swift, so decode the wait status by hand.
            let signal = rawStatus & 0x7f
            if signal == 0 {
                exitCode = (rawStatus >> 8) & 0xff
            } else if signal == 0x7f {
                exitCode = -1
            } else {
                exitCode = signal
            }
        }
        if buffer.timedOut, let timeout {
            stderr += "\nvibeduck-engine: \(tool) timed out after \(Int(timeout))s and was killed"
        }
        return ToolResult(
            exitCode: exitCode,
            stdout: String(decoding: buffer.standard, as: UTF8.self),
            stderr: stderr
        )
    }

    /// Reads `handle` in chunks until EOF, handing each chunk to `append` as it
    /// arrives, so a caller that stops waiting early still has what was captured.
    private static func drain(_ handle: FileHandle, into append: (Data) -> Void) {
        while true {
            let chunk = (try? handle.read(upToCount: 64 * 1024)) ?? Data()
            if chunk.isEmpty { return }
            append(chunk)
        }
    }

    /// Signals the child's whole process group, armed at spawn via
    /// `POSIX_SPAWN_SETPGROUP`, so grandchildren that inherited the pipe write
    /// ends die with the direct child. Falls back to the direct pid when the
    /// group is already gone.
    private static func signalGroup(_ pid: pid_t, _ signal: Int32) {
        if kill(-pid, signal) != 0 {
            _ = kill(pid, signal)
        }
    }

    // MARK: - Stop forwarding

    /// Tools currently running, by pid. The app stops a run by signalling the
    /// ENGINE's whole process group (`killpg` in ProcessSupervisor), and since
    /// every tool leads its own group (POSIX_SPAWN_SETPGROUP), that signal
    /// reaches the engine but not the tools — so the engine must forward it.
    private static let inFlight = PidRegistry()

    private static func registerInFlight(_ pid: pid_t, _ finished: FinishFlag) {
        inFlight.add(pid, finished)
    }

    private static func unregisterInFlight(_ pid: pid_t) {
        inFlight.remove(pid)
    }

    /// The registered in-flight runs as (pid, reaped) pairs. Internal so a test
    /// can observe the forwarding guard's inputs; the handler itself is only
    /// installed by the CLI entry point.
    static func inFlightRuns() -> [(pid: pid_t, reaped: Bool)] {
        inFlight.snapshot().map { (pid: $0.pid, reaped: $0.finished.isSet) }
    }

    /// Splits the registered runs into the ones a stop signal may hit with the
    /// full `signalGroup` (child still alive) and the ones it may hit through the
    /// group only (child reaped — the drain gap keeps the entry registered so a
    /// surviving grandchild still gets the grace signal, but the bare pid may
    /// already be recycled to a stranger, so it must never be signalled).
    /// Pure, so a test pins the guard without installing the handler.
    static func forwardingTargets(
        _ runs: [(pid: pid_t, reaped: Bool)]
    ) -> (live: [pid_t], reapedGroups: [pid_t]) {
        var live: [pid_t] = []
        var reapedGroups: [pid_t] = []
        for run in runs {
            if run.reaped { reapedGroups.append(run.pid) } else { live.append(run.pid) }
        }
        return (live, reapedGroups)
    }

    /// Installs SIGTERM/SIGINT forwarding: signal every in-flight tool's process
    /// group, give them a short grace, then exit with the conventional 128+sig.
    /// Called once from the CLI entry point; without it a cancel or quit would
    /// kill the engine but leave `xcodebuild`/`codesign` running into a
    /// workspace whose cleanup never runs.
    public static func installStopForwarding() {
        for sig in [SIGTERM, SIGINT] {
            let source = DispatchSource.makeSignalSource(signal: sig, queue: DispatchQueue.global())
            // The source only fires while the default disposition is ignored.
            signal(sig, SIG_IGN)
            source.setEventHandler {
                let targets = forwardingTargets(inFlightRuns())
                for pid in targets.live { signalGroup(pid, sig) }
                for pid in targets.reapedGroups {
                    // Group only, never the bare-pid fallback: the child was
                    // reaped, so its pid may already be recycled. A surviving
                    // grandchild still holds the group, so the grace signal
                    // reaches it.
                    if kill(-pid, 0) == 0 { _ = kill(-pid, sig) }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                    exit(128 + sig)
                }
            }
            source.resume()
        }
    }

    /// Runs `tool` with `arguments`, pinning PATH to `safePATH` unless a whole
    /// environment is supplied explicitly. `timeout` kills a child that runs
    /// longer than that; nil waits forever.
    public static func run(
        _ tool: String,
        _ arguments: [String],
        in directory: URL? = nil,
        environment: [String: String]? = nil,
        timeout: TimeInterval? = nil,
        launcher: ToolLauncher = system
    ) throws -> ToolResult {
        try launcher(tool, arguments, directory, environment ?? safeEnvironment(), timeout)
    }
}

/// The tools currently running, by pid, each with the run's `FinishFlag` so the
/// signal handler can tell a live child from a reaped one whose pid may already
/// be recycled. Guarded by a lock so the handler can snapshot from any queue.
private final class PidRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [pid_t: FinishFlag] = [:]

    func add(_ pid: pid_t, _ finished: FinishFlag) {
        lock.lock(); entries[pid] = finished; lock.unlock()
    }

    func remove(_ pid: pid_t) {
        lock.lock(); entries.removeValue(forKey: pid); lock.unlock()
    }

    func snapshot() -> [(pid: pid_t, finished: FinishFlag)] {
        lock.lock(); defer { lock.unlock() }
        return entries.map { (pid: $0.key, finished: $0.value) }
    }
}

/// Set once the child has been reaped, so a late SIGKILL escalation does not
/// signal a recycled pid.
private final class FinishFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var isSet: Bool {
        lock.lock(); defer { lock.unlock() }
        return flag
    }
    func set() {
        lock.lock(); flag = true; lock.unlock()
    }
}

/// Accumulates the two channels of one child process as the drain threads read
/// them, plus the watchdog's flag. Appending (rather than replacing at EOF) is
/// what lets a timed-out run return the partial output it captured.
private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var standardData = Data()
    private var errorData = Data()
    private var didTimeOut = false

    func appendStandard(_ data: Data) {
        lock.lock()
        standardData.append(data)
        lock.unlock()
    }

    func appendError(_ data: Data) {
        lock.lock()
        errorData.append(data)
        lock.unlock()
    }

    func setTimedOut() {
        lock.lock()
        didTimeOut = true
        lock.unlock()
    }

    var standard: Data {
        lock.lock()
        defer { lock.unlock() }
        return standardData
    }

    var error: Data {
        lock.lock()
        defer { lock.unlock() }
        return errorData
    }

    var timedOut: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didTimeOut
    }
}
