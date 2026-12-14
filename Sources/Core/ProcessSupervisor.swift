import Foundation

/// Which pipe a line or chunk came from.
enum ProcessStream: Sendable {
    case stdout
    case stderr
}

/// Why a supervised child stopped.
enum ProcessOutcome: Sendable, Equatable {
    /// The child ended by itself, and `ProcessResult.exitCode` is its status.
    case exited
    /// The timeout passed, so the group was stopped.
    case timedOut
    /// The run was cancelled, so the group was stopped.
    case cancelled
}

/// What a finished child left behind.
struct ProcessResult: Sendable {
    let outcome: ProcessOutcome
    /// The exit status. A child ended by a signal reports 128 plus the signal
    /// number, the same convention a shell uses.
    let exitCode: Int32
    /// Everything the child wrote to stdout.
    let stdout: Data
    /// Everything the child wrote to stderr.
    let stderr: Data
    /// Both streams in the order their bytes arrived.
    let output: Data
    /// True when the run wrote more than the capture cap holds, so `stdout`,
    /// `stderr` and `output` keep the head and the tail with the middle dropped.
    /// They are then for reading, not for parsing: a caller that reads a tool's
    /// answer out of them must refuse the run instead of acting on a list that
    /// silently lost entries.
    let truncated: Bool

    var stdoutText: String { String(decoding: stdout, as: UTF8.self) }
    var stderrText: String { String(decoding: stderr, as: UTF8.self) }
    var outputText: String { String(decoding: output, as: UTF8.self) }
}

/// Failures the supervisor reports itself. A non-zero exit is a result, not an error.
enum ProcessError: LocalizedError, Equatable {
    /// `posix_spawn` refused to start the tool. `code` is the errno it returned.
    case launchFailed(tool: String, code: Int32)
    /// The run hit its timeout, and its group has been stopped.
    case timedOut(seconds: TimeInterval)

    var errorDescription: String? {
        switch self {
        case let .launchFailed(tool, code):
            let reason = String(cString: strerror(code))
            return String(localized: "Couldn't start \(tool): \(reason)")
        case let .timedOut(seconds):
            return String(localized: "The process didn't finish within \(Int(seconds)) seconds.")
        }
    }
}

/// Starts every child process for the app. Each child leads its own process
/// group, so stopping the group also stops what it spawned (xcodebuild under
/// node, for example). Both pipes are drained on one serial queue, and a run
/// completes only after the child has exited and its pipes have closed, so no
/// line is lost to a race between the two. `terminateAll(wait:)` stops whatever
/// is still running when the app quits.
final class ProcessSupervisor {
    static let shared = ProcessSupervisor()

    /// Seconds a stopped group gets between SIGTERM and SIGKILL.
    static let killGrace: TimeInterval = 5

    /// Seconds a finished child's pipes may stay open. A grandchild that
    /// inherited them can hold them indefinitely, so the run completes once this
    /// has passed.
    static let eofGrace: TimeInterval = 2

    /// Seconds after a stop (timeout or cancel) at which the run is force-finished
    /// even if the child still hasn't exited. SIGKILL cannot reach a process parked
    /// in an uninterruptible syscall, and a run that never finishes parks every
    /// thread waiting on it — `runSync`'s semaphore and the async continuation
    /// alike — which is a bulk fix-all flow frozen on its current step forever.
    /// Internal var so a test can shrink it and exercise the force-finish path.
    static var forceFinishDelay: TimeInterval = killGrace + eofGrace + 1

    /// Owns every run's pipe reads, timers and exit handling.
    private let queue = DispatchQueue(label: "com.smithwinter.agentduck.process-supervisor",
                                      qos: .userInitiated)
    private let registryLock = NSLock()
    /// Runs from spawn until their completion has been delivered, keyed by pid.
    private var live: [pid_t: ProcessRun] = [:]

    private init() {}

    // MARK: - Starting

    /// Starts `exe` in a new process group and returns at once. `onLine` runs on
    /// the supervisor queue, in arrival order across both streams. `completion`
    /// runs there once the child has exited and its pipes have closed, and it is
    /// the last callback the run makes.
    @discardableResult
    func start(_ exe: URL,
               args: [String],
               env: [String: String]? = nil,
               cwd: URL? = nil,
               timeout: TimeInterval? = nil,
               onLine: ((ProcessStream, String) -> Void)? = nil,
               completion: @escaping (ProcessResult) -> Void) throws -> ProcessRun {
        let spawned = try spawn(exe, args: args, env: env, cwd: cwd)
        let serialQueue = queue
        let run = ProcessRun(pid: spawned.pid,
                             queue: serialQueue,
                             stdoutFD: spawned.stdout,
                             stderrFD: spawned.stderr,
                             timeout: timeout,
                             onLine: onLine,
                             retire: { [self] pid in self.retire(pid) },
                             completion: completion)
        register(run)
        serialQueue.async { run.arm() }
        // Waiting blocks, so the wait gets a thread of its own. The arm above is
        // queued first, so the exit can never be handled before the run is armed.
        // The wait leaves the child unreaped: the run reaps it after its last signal.
        let reaper = Thread {
            ProcessSupervisor.awaitExit(spawned.pid)
            serialQueue.async { run.childExited() }
        }
        reaper.start()
        return run
    }

    /// Runs `exe` to completion. Throws `ProcessError.timedOut` after a timeout,
    /// and `CancellationError` when the calling task is cancelled. Either way the
    /// group is stopped before the throw.
    func run(_ exe: URL,
             args: [String],
             env: [String: String]? = nil,
             cwd: URL? = nil,
             timeout: TimeInterval? = nil,
             onLine: ((ProcessStream, String) -> Void)? = nil) async throws -> ProcessResult {
        let handle = RunHandle()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ProcessResult, Error>) in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                do {
                    let run = try start(exe, args: args, env: env, cwd: cwd,
                                        timeout: timeout, onLine: onLine) { result in
                        continuation.resume(with: Self.settle(result, timeout: timeout))
                    }
                    handle.set(run)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            handle.cancel()
        }
    }

    /// Blocking form of `run`, for callers off the main thread that cannot await.
    /// Never call it from the supervisor queue, where the run would wait on itself.
    func runSync(_ exe: URL,
                 args: [String],
                 env: [String: String]? = nil,
                 cwd: URL? = nil,
                 timeout: TimeInterval? = nil,
                 onLine: ((ProcessStream, String) -> Void)? = nil) throws -> ProcessResult {
        let box = ResultBox()
        let done = DispatchSemaphore(value: 0)
        let run = try start(exe, args: args, env: env, cwd: cwd, timeout: timeout, onLine: onLine) { result in
            box.value = result
            done.signal()
        }
        // A stopped run force-finishes by timeout + forceFinishDelay, so with a
        // timeout the wait is bounded. Without one the caller asked to wait
        // indefinitely. If the wait still expires, kill the group and throw
        // rather than park the thread forever; the late completion only signals
        // the semaphore again, which no one reads.
        let deadline: DispatchTime = timeout.map { .now() + $0 + ProcessSupervisor.forceFinishDelay + 1 }
            ?? .distantFuture
        if done.wait(timeout: deadline) == .timedOut {
            run.forceKill()
            throw ProcessError.timedOut(seconds: timeout ?? 0)
        }
        guard let result = box.value else {
            preconditionFailure("a supervised run completes before its semaphore is signalled")
        }
        return try Self.settle(result, timeout: timeout).get()
    }

    /// Runs blocking `work` on a thread of its own and awaits its result.
    ///
    /// `runSync` parks its thread until the child exits, and a cooperative-pool
    /// thread parked there is lost for the whole run: the pool does not grow to
    /// replace it. Enough of them at once therefore leave no thread free to resume
    /// any continuation, and unrelated awaiting work stands still until a child
    /// happens to exit. The extensions list asks every row's bundle that way, and
    /// a re-sign held on its last step is what the user sees as a loader that never
    /// moves. Waiting on a thread we own keeps the pool for tasks that are only
    /// awaiting.
    static func offPool<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        let job = OffPoolJob(work: work)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                job.attach(continuation)
            }
        } onCancel: {
            job.cancel()
        }
    }

    /// `offPool` for callers that want a `Result` instead of a throw, such as a UI
    /// task that reports either outcome. Cancellation arrives as a failure.
    static func offPoolResult<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async -> Result<T, Error> {
        do {
            return .success(try await offPool(work))
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Quitting

    /// Stops every live group with SIGTERM, waits up to `wait` seconds for the
    /// runs to finish, then sends SIGKILL to any group still running. It blocks
    /// the calling thread, so it belongs to app termination.
    func terminateAll(wait: TimeInterval) {
        liveRuns().forEach { $0.cancel() }
        let deadline = Date().addingTimeInterval(wait)
        while !liveRuns().isEmpty, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        liveRuns().forEach { $0.forceKill() }
    }

    // MARK: - Registry

    private func register(_ run: ProcessRun) {
        registryLock.lock()
        defer { registryLock.unlock() }
        live[run.pid] = run
    }

    private func retire(_ pid: pid_t) {
        registryLock.lock()
        defer { registryLock.unlock() }
        live.removeValue(forKey: pid)
    }

    private func liveRuns() -> [ProcessRun] {
        registryLock.lock()
        defer { registryLock.unlock() }
        return Array(live.values)
    }

    // MARK: - Helpers

    private static func settle(_ result: ProcessResult,
                               timeout: TimeInterval?) -> Result<ProcessResult, Error> {
        switch result.outcome {
        case .exited:
            return .success(result)
        case .timedOut:
            return .failure(ProcessError.timedOut(seconds: timeout ?? 0))
        case .cancelled:
            return .failure(CancellationError())
        }
    }

    /// Blocks until `pid` has exited, without reaping it. The zombie keeps the pid,
    /// and with it the process-group id, reserved until `reapExitCode` runs.
    fileprivate static func awaitExit(_ pid: pid_t) {
        var info = siginfo_t()
        while waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) == -1, errno == EINTR {}
    }

    /// Reaps `pid` and returns its exit code, or -1 if the child is still running
    /// or the wait itself failed. WNOHANG, so it never blocks: a force-finished
    /// run can still have a live child (SIGKILL pending in an uninterruptible
    /// syscall), and a blocking waitpid here runs on the supervisor queue — one
    /// wedged child would then stall every other run. The child is left unreaped
    /// in that case; it dies and is reaped when the syscall returns.
    fileprivate static func reapExitCode(_ pid: pid_t) -> Int32 {
        var status: Int32 = 0
        var r = waitpid(pid, &status, WNOHANG)
        while r == -1, errno == EINTR { r = waitpid(pid, &status, WNOHANG) }
        guard r == pid else { return -1 }
        let signal = status & 0x7f
        return signal == 0 ? (status >> 8) & 0xff : 128 + signal
    }

    /// Spawns the child in its own process group with stdin on /dev/null and
    /// both output streams piped back. The parent keeps only the read ends.
    private func spawn(_ exe: URL,
                       args: [String],
                       env: [String: String]?,
                       cwd: URL?) throws -> (pid: pid_t, stdout: Int32, stderr: Int32) {
        var outPipe: [Int32] = [-1, -1]
        var errPipe: [Int32] = [-1, -1]
        guard pipe(&outPipe) == 0 else {
            throw ProcessError.launchFailed(tool: exe.lastPathComponent, code: errno)
        }
        guard pipe(&errPipe) == 0 else {
            let code = errno
            close(outPipe[0]); close(outPipe[1])
            throw ProcessError.launchFailed(tool: exe.lastPathComponent, code: code)
        }
        // Close-on-exec keeps these ends out of unrelated children. The copies
        // dup2'd onto fds 1 and 2 in the child do not inherit the flag.
        let allFDs = outPipe + errPipe
        for fd in allFDs { _ = fcntl(fd, F_SETFD, FD_CLOEXEC) }

        var spawned = false
        defer {
            if !spawned { allFDs.forEach { close($0) } }
        }

        // Darwin declares both spawn types as opaque pointers, so they start as nil.
        var actions: posix_spawn_file_actions_t? = nil
        try checkSpawn(posix_spawn_file_actions_init(&actions), exe)
        defer { posix_spawn_file_actions_destroy(&actions) }
        try checkSpawn(posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0), exe)
        try checkSpawn(posix_spawn_file_actions_adddup2(&actions, outPipe[1], 1), exe)
        try checkSpawn(posix_spawn_file_actions_adddup2(&actions, errPipe[1], 2), exe)
        if let cwd {
            try checkSpawn(posix_spawn_file_actions_addchdir_np(&actions, cwd.path), exe)
        }

        var attributes: posix_spawnattr_t? = nil
        try checkSpawn(posix_spawnattr_init(&attributes), exe)
        defer { posix_spawnattr_destroy(&attributes) }
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        var allSignals = sigset_t()
        sigfillset(&allSignals)
        try checkSpawn(posix_spawnattr_setpgroup(&attributes, 0), exe)
        try checkSpawn(posix_spawnattr_setsigmask(&attributes, &noSignals), exe)
        try checkSpawn(posix_spawnattr_setsigdefault(&attributes, &allSignals), exe)
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
        try checkSpawn(posix_spawnattr_setflags(&attributes, Int16(truncatingIfNeeded: flags)), exe)

        let argv: [UnsafeMutablePointer<CChar>?] = ([exe.path] + args).map { strdup($0) } + [nil]
        let environment = env ?? ProcessInfo.processInfo.environment
        let envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argv.forEach { free($0) }
            envp.forEach { free($0) }
        }

        var pid: pid_t = 0
        try checkSpawn(posix_spawn(&pid, exe.path, &actions, &attributes, argv, envp), exe)
        spawned = true
        // The child holds its own copies of the write ends now. The parent's
        // copies must close, or the read side never sees end of file.
        close(outPipe[1])
        close(errPipe[1])
        return (pid, outPipe[0], errPipe[0])
    }

    private func checkSpawn(_ code: Int32, _ exe: URL) throws {
        guard code == 0 else {
            throw ProcessError.launchFailed(tool: exe.lastPathComponent, code: code)
        }
    }
}

/// A child process from spawn until its completion has been delivered. Everything
/// except `pid` is touched only on the supervisor queue. `cancel()` and
/// `forceKill()` are the only calls safe from other threads.
final class ProcessRun: @unchecked Sendable {
    /// The child's pid, which is also its process-group id.
    let pid: pid_t

    private static let readChunk = 64 * 1024

    private let queue: DispatchQueue
    private let retire: (pid_t) -> Void
    private let timeout: TimeInterval?
    private let onLine: ((ProcessStream, String) -> Void)?
    private let completion: (ProcessResult) -> Void

    /// Three events must all happen before the run can finish: stdout closes,
    /// stderr closes, and the child exits.
    private let pending = DispatchGroup()
    private let stdout: PipeReader
    private let stderr: PipeReader
    private var output = Data()
    /// Set when a capture cap dropped bytes, so the result says it is not whole.
    private var truncated = false
    private var childHasExited = false
    private var outcome: ProcessOutcome = .exited
    private var stopRequested = false
    /// Set when the grace period ran out with a pipe still open, so the run stopped waiting for it.
    private var abandonedPipes = false
    private var finished = false
    private var timeoutTimer: DispatchWorkItem?
    private var killTimer: DispatchWorkItem?
    private var graceTimer: DispatchWorkItem?
    private var forceTimer: DispatchWorkItem?

    init(pid: pid_t,
         queue: DispatchQueue,
         stdoutFD: Int32,
         stderrFD: Int32,
         timeout: TimeInterval?,
         onLine: ((ProcessStream, String) -> Void)?,
         retire: @escaping (pid_t) -> Void,
         completion: @escaping (ProcessResult) -> Void) {
        self.pid = pid
        self.queue = queue
        self.timeout = timeout
        self.onLine = onLine
        self.retire = retire
        self.completion = completion
        stdout = PipeReader(stream: .stdout, fd: stdoutFD)
        stderr = PipeReader(stream: .stderr, fd: stderrFD)
        for _ in 0..<3 { pending.enter() }
    }

    /// Stops the group: SIGTERM now, then SIGKILL after `ProcessSupervisor.killGrace`
    /// if anything is still running. Safe from any thread, and a no-op once the
    /// run has finished.
    func cancel() {
        queue.async { [self] in stop(.cancelled) }
    }

    /// Sends SIGKILL to the group at once. Safe from any thread, but never from the
    /// supervisor queue. Used only when the app is quitting and the grace period has
    /// already passed. The signal runs on the queue, so it cannot land after `finish()`.
    func forceKill() {
        queue.sync { [self] in
            guard !finished else { return }
            _ = killpg(pid, SIGKILL)
        }
    }

    // MARK: - Queue-confined

    /// Starts reading both pipes, arms the timeout, and schedules completion.
    func arm() {
        dispatchPrecondition(condition: .onQueue(queue))
        attach(stdout)
        attach(stderr)
        if let timeout {
            timeoutTimer = schedule(after: timeout) { [self] in stop(.timedOut) }
        }
        pending.notify(queue: queue) { [self] in finish() }
    }

    /// Called by the reaper thread once the child has exited. The child stays a
    /// zombie until `finish()` reaps it, so the group can still be signalled.
    func childExited() {
        dispatchPrecondition(condition: .onQueue(queue))
        guard !childHasExited else { return }
        childHasExited = true
        pending.leave()
        // A grandchild that inherited the pipes can keep them open after the
        // child is gone. Give them the grace period, then stop waiting.
        guard !(stdout.finished && stderr.finished) else { return }
        graceTimer = schedule(after: ProcessSupervisor.eofGrace) { [self] in
            guard !(stdout.finished && stderr.finished) else { return }
            abandonedPipes = true
            finishStream(stdout)
            finishStream(stderr)
        }
    }

    private func stop(_ reason: ProcessOutcome) {
        guard !finished, !stopRequested else { return }
        stopRequested = true
        outcome = reason
        _ = killpg(pid, SIGTERM)
        killTimer = schedule(after: ProcessSupervisor.killGrace) { [self] in
            guard !finished else { return }
            _ = killpg(pid, SIGKILL)
        }
        // Hard deadline: SIGKILL cannot reach a child parked in an uninterruptible
        // syscall, so past this point the run stops waiting — pipes abandoned, exit
        // assumed — and the completion is delivered no matter what the child does.
        forceTimer = schedule(after: ProcessSupervisor.forceFinishDelay) { [self] in forceFinish() }
    }

    /// Delivers the completion even when the child still hasn't exited: the pipes
    /// are abandoned and the exit is assumed, so `pending` drains and the notify
    /// armed in `arm()` runs `finish()`. Queue-confined like everything else here.
    private func forceFinish() {
        guard !finished else { return }
        abandonedPipes = true
        if !stdout.finished { finishStream(stdout) }
        if !stderr.finished { finishStream(stderr) }
        if !childHasExited {
            childHasExited = true
            pending.leave()
        }
    }

    private func attach(_ reader: PipeReader) {
        let source = DispatchSource.makeReadSource(fileDescriptor: reader.fd, queue: queue)
        let fd = reader.fd
        source.setEventHandler { [self] in readAvailable(reader) }
        source.setCancelHandler { close(fd) }
        reader.source = source
        source.resume()
    }

    /// Per-buffer capture cap. A chatty child must not grow app memory for the whole
    /// run: past twice the cap the middle is dropped, keeping head and tail — the
    /// tail is where the useful error usually sits.
    private static let captureCap = 256 * 1024

    /// Appends to a captured buffer, dropping the middle once it passes 2× the cap.
    /// The drop is recorded, since the buffer is then no longer the child's whole
    /// answer.
    private func appendCapped(_ bytes: ArraySlice<UInt8>, to buffer: inout Data) {
        buffer.append(contentsOf: bytes)
        guard buffer.count > Self.captureCap * 2 else { return }
        buffer = Data(buffer.prefix(Self.captureCap)) + Data(buffer.suffix(Self.captureCap))
        truncated = true
    }

    private func readAvailable(_ reader: PipeReader) {
        guard !reader.finished else { return }
        var chunk = [UInt8](repeating: 0, count: Self.readChunk)
        let count = chunk.withUnsafeMutableBytes { buffer in
            read(reader.fd, buffer.baseAddress, buffer.count)
        }
        if count > 0 {
            let bytes = chunk[0..<count]
            appendCapped(bytes, to: &reader.captured)
            appendCapped(bytes, to: &output)
            collectLines(reader, bytes)
        } else if count < 0, errno == EINTR || errno == EAGAIN {
            return
        } else {
            // End of file, or a read error. Either way this stream is finished.
            finishStream(reader)
        }
    }

    private func collectLines(_ reader: PipeReader, _ bytes: ArraySlice<UInt8>) {
        reader.partialLine.append(contentsOf: bytes)
        // A line with no newline must not grow without bound either; only its tail
        // can still matter when the newline finally arrives.
        if reader.partialLine.count > Self.captureCap {
            reader.partialLine.removeFirst(reader.partialLine.count - Self.captureCap)
        }
        var start = 0
        while let newline = reader.partialLine[start...].firstIndex(of: UInt8(ascii: "\n")) {
            emit(reader.stream, reader.partialLine[start..<newline])
            start = newline + 1
        }
        reader.partialLine.removeFirst(start)
    }

    private func finishStream(_ reader: PipeReader) {
        guard !reader.finished else { return }
        reader.finished = true
        if !reader.partialLine.isEmpty {
            emit(reader.stream, reader.partialLine[...])
            reader.partialLine.removeAll()
        }
        // The cancel handler closes the descriptor.
        reader.source?.cancel()
        reader.source = nil
        pending.leave()
    }

    private func emit(_ stream: ProcessStream, _ bytes: ArraySlice<UInt8>) {
        onLine?(stream, String(decoding: bytes, as: UTF8.self))
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        timeoutTimer?.cancel()
        killTimer?.cancel()
        graceTimer?.cancel()
        forceTimer?.cancel()
        // The child is still an unreaped zombie here, so its pid and group id are
        // reserved and this signal reaches only this run's group. A stopped run, or
        // one that stopped waiting for a pipe, must not leave members of its group
        // behind. The reap comes after the last signal, and the registry entry goes first.
        if stopRequested || abandonedPipes {
            _ = killpg(pid, SIGKILL)
        }
        retire(pid)
        let code = ProcessSupervisor.reapExitCode(pid)
        if code == -1 {
            // Force-finished while the child was still alive (the SIGKILL above is
            // already on its way): reap it from a thread of its own once it dies.
            // Until then it is a zombie, so the pid cannot be recycled and this
            // waitpid cannot reap anyone else's process. Without this the zombie
            // keeps the process group alive forever.
            let zombie = pid
            let reaper = Thread { waitpid(zombie, nil, 0) }
            reaper.name = "com.smithwinter.agentduck.process-reaper"
            reaper.start()
        }
        completion(ProcessResult(outcome: outcome,
                                 exitCode: code,
                                 stdout: stdout.captured,
                                 stderr: stderr.captured,
                                 output: output,
                                 truncated: truncated))
    }

    private func schedule(after seconds: TimeInterval, _ action: @escaping () -> Void) -> DispatchWorkItem {
        let item = DispatchWorkItem(block: action)
        queue.asyncAfter(deadline: .now() + seconds, execute: item)
        return item
    }
}

/// One pipe's read end and what it has collected. Queue-confined like its run.
private final class PipeReader {
    let stream: ProcessStream
    let fd: Int32
    var source: DispatchSourceRead?
    var captured = Data()
    var partialLine: [UInt8] = []
    var finished = false

    init(stream: ProcessStream, fd: Int32) {
        self.stream = stream
        self.fd = fd
    }
}

/// Hands a run from its continuation to the cancellation handler, whichever
/// happens first. A cancel that arrives before the run exists is applied as soon
/// as the run is attached.
private final class RunHandle: @unchecked Sendable {
    private let lock = NSLock()
    private var run: ProcessRun?
    private var cancelled = false

    func set(_ run: ProcessRun) {
        lock.lock()
        defer { lock.unlock() }
        if cancelled {
            run.cancel()
        } else {
            self.run = run
        }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let current = run
        lock.unlock()
        current?.cancel()
    }
}

/// One `offPool` call: carries the answer from the thread that blocks to the task
/// that awaits, and resumes exactly once even when a cancel lands before the work
/// has finished.
private final class OffPoolJob<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private let work: @Sendable () throws -> T
    private var continuation: CheckedContinuation<T, Error>?
    /// Set when the cancel arrived before the thread was attached.
    private var cancelledEarly = false

    init(work: @escaping @Sendable () throws -> T) {
        self.work = work
    }

    /// Starts the thread that makes the blocking call.
    func attach(_ continuation: CheckedContinuation<T, Error>) {
        lock.lock()
        if cancelledEarly {
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        lock.unlock()

        let thread = Thread { [self] in run() }
        thread.name = "com.smithwinter.agentduck.off-pool"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// Stops the wait, not the child: the work keeps running under the supervisor's
    /// own timeout, and its answer is dropped.
    func cancel() {
        lock.lock()
        let waiting = continuation
        continuation = nil
        if waiting == nil { cancelledEarly = true }
        lock.unlock()
        waiting?.resume(throwing: CancellationError())
    }

    private func run() {
        let result = Result { try work() }
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(with: result)
    }
}

/// Carries a completed result back from the supervisor queue to a waiting thread.
private final class ResultBox: @unchecked Sendable {
    var value: ProcessResult?
}
