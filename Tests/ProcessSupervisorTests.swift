import Darwin
import XCTest
@testable import Vibeduck

/// Process supervision against shell fixtures: complete output, whole-group
/// teardown, pipe back-pressure, timeouts and launch failures.
final class ProcessSupervisorTests: XCTestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/fake-cli", isDirectory: true)

    private let shell = URL(fileURLWithPath: "/bin/sh")
    private let sleeper = URL(fileURLWithPath: "/bin/sleep")

    private func fixture(_ name: String) -> String {
        Self.fixtures.appendingPathComponent(name).path
    }

    func testBurstKeepsEveryLineIncludingTheLastOneBeforeExit() async throws {
        let recorder = RunRecorder()
        let result = try await ProcessSupervisor.shared.run(
            shell, args: [fixture("burst.sh")], onLine: recorder.handleLine)

        XCTAssertEqual(result.outcome, .exited)
        XCTAssertEqual(result.exitCode, 0)
        let lines = result.stdoutText.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 10_001)
        XCTAssertEqual(lines.first, "line 1")
        XCTAssertEqual(lines.last, "Installed → /tmp/x")
        // The streaming callback saw the same final line before completion.
        XCTAssertEqual(recorder.stdoutLines.last, "Installed → /tmp/x")
    }

    func testCancelStopsEveryProcessInTheGroup() throws {
        let recorder = RunRecorder(readyLine: "ready")
        let run = try ProcessSupervisor.shared.start(
            shell, args: [fixture("trap-term-sleep.sh")],
            onLine: recorder.handleLine, completion: recorder.handleResult)
        XCTAssertTrue(recorder.waitForReady(timeout: 5), "fixture never reached its sleep")
        // "ready" comes straight after the background fork. The signal must reach the
        // sleep once it has exec'd, or the test measures a shell detail, not a cancel.
        XCTAssertTrue(Self.waitForGroupMember(run.pid, running: "sleep", within: 5),
                      "the fixture's sleep never started")

        let cancelledAt = Date()
        run.cancel()

        let result = try XCTUnwrap(recorder.waitForResult(timeout: 6))
        let elapsed = Date().timeIntervalSince(cancelledAt)
        XCTAssertEqual(result.outcome, .cancelled)
        // The shell's trap exits 143 only when SIGTERM reached it. A SIGKILL from the
        // escalation reports 137 instead.
        XCTAssertEqual(result.exitCode, 128 + SIGTERM)
        // The run must not wait for the pipe grace: SIGTERM alone ends the group.
        XCTAssertLessThan(elapsed, ProcessSupervisor.eofGrace, "the cancel waited for the pipe grace period")
        XCTAssertTrue(Self.waitForGroupToEmpty(run.pid, within: 6),
                      "a process from the cancelled group is still running")
    }

    func testRunCompletesWhenAGrandchildKeepsItsPipesOpenAndTheGroupIsStopped() throws {
        let recorder = RunRecorder()
        let run = try ProcessSupervisor.shared.start(
            shell, args: [fixture("leave-grandchild.sh")],
            onLine: recorder.handleLine, completion: recorder.handleResult)

        let result = try XCTUnwrap(recorder.waitForResult(timeout: 10))
        XCTAssertEqual(result.outcome, .exited)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdoutText, "done\n")
        XCTAssertTrue(Self.waitForGroupToEmpty(run.pid, within: 6),
                      "a grandchild that held the pipes survived the run")
    }

    func testCancelEscalatesToSigkillWhenSigtermIsIgnored() throws {
        let recorder = RunRecorder(readyLine: "ready")
        let run = try ProcessSupervisor.shared.start(
            shell, args: [fixture("ignore-term-sleep.sh")],
            onLine: recorder.handleLine, completion: recorder.handleResult)
        XCTAssertTrue(recorder.waitForReady(timeout: 5), "fixture never reached its sleep")
        XCTAssertTrue(Self.waitForGroupMember(run.pid, running: "sleep", within: 5),
                      "the fixture's sleep never started")

        run.cancel()

        let result = try XCTUnwrap(recorder.waitForResult(timeout: 12))
        XCTAssertEqual(result.outcome, .cancelled)
        XCTAssertEqual(result.exitCode, 128 + SIGKILL)
        XCTAssertTrue(Self.waitForGroupToEmpty(run.pid, within: 6))
    }

    func testStderrFillingBeforeStdoutDoesNotDeadlock() async throws {
        let result = try await ProcessSupervisor.shared.run(
            shell, args: [fixture("stderr-first.sh")], timeout: 20)

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stderr.count, 65_536)
        XCTAssertEqual(result.stdoutText, "ok\n")
        XCTAssertFalse(result.truncated, "a run this small keeps its whole output")
    }

    /// A child that floods one stream must not grow app memory for the whole run:
    /// past the capture cap the middle is dropped, keeping head and tail.
    func testCapturedOutputIsCappedKeepingHeadAndTail() async throws {
        let result = try await ProcessSupervisor.shared.run(
            shell, args: ["-c", "head -c 3000000 /dev/zero | tr '\\0' 'a'"], timeout: 30)

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertLessThan(result.stdout.count, 1_000_000,
                          "3 MB of flood must be capped well below the flood size")
        XCTAssertTrue(result.stdoutText.hasPrefix("aaaa"))
        XCTAssertTrue(result.stdoutText.hasSuffix("aaaa"))
        XCTAssertLessThan(result.output.count, 1_000_000)
        XCTAssertTrue(result.truncated,
                      "a capped capture is not the child's whole answer, and a caller that parses it must be able to tell")
    }

    /// Cancelling an offPool wait after the work attached drops the answer (the
    /// await throws) but does not stop the work itself — the thread runs to its end.
    func testOffPoolCancelDropsTheAnswerButLetsTheWorkFinish() async throws {
        let workStarted = DispatchSemaphore(value: 0)
        let workDone = DispatchSemaphore(value: 0)
        let task = Task {
            try await ProcessSupervisor.offPool {
                workStarted.signal()
                Thread.sleep(forTimeInterval: 1)
                workDone.signal()
            }
        }
        // Wait until the job's thread is attached, so the cancel lands on the
        // after-attach path rather than the cancel-before-attach one.
        XCTAssertEqual(workStarted.wait(timeout: .now() + 5), .success)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("a cancelled offPool wait must throw")
        } catch is CancellationError {
            // expected: the continuation was resumed with CancellationError
        }
        XCTAssertEqual(workDone.wait(timeout: .now() + 5), .success,
                       "the work itself keeps running after its wait is cancelled")
    }

    func testTimeoutStopsTheGroupAndReportsTimedOut() throws {
        let recorder = RunRecorder()
        let run = try ProcessSupervisor.shared.start(
            sleeper, args: ["600"], timeout: 0.5,
            onLine: recorder.handleLine, completion: recorder.handleResult)

        let result = try XCTUnwrap(recorder.waitForResult(timeout: 10))
        XCTAssertEqual(result.outcome, .timedOut)
        XCTAssertTrue(Self.waitForGroupToEmpty(run.pid, within: 6))
    }

    func testRunThrowsTimedOutErrorWhenTheTimeoutPasses() async {
        do {
            _ = try await ProcessSupervisor.shared.run(sleeper, args: ["600"], timeout: 0.5)
            XCTFail("a run that outlives its timeout must throw")
        } catch let error as ProcessError {
            XCTAssertEqual(error, .timedOut(seconds: 0.5))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    /// A stopped run must force-finish on a hard deadline even when the child
    /// never exits — SIGKILL cannot reach a process parked in an uninterruptible
    /// syscall. With the force-finish delay shrunk below the kill grace, a
    /// SIGTERM-ignoring child is still alive when the completion arrives: the run
    /// finished without waiting for the exit, and the reap did not block the queue.
    func testAStoppedRunForceFinishesEvenWhileTheChildIsStillAlive() throws {
        let previous = ProcessSupervisor.forceFinishDelay
        ProcessSupervisor.forceFinishDelay = 0.5
        defer { ProcessSupervisor.forceFinishDelay = previous }

        let recorder = RunRecorder(readyLine: "ready")
        let run = try ProcessSupervisor.shared.start(
            shell, args: [fixture("ignore-term-sleep.sh")], timeout: 0.2,
            onLine: recorder.handleLine, completion: recorder.handleResult)
        XCTAssertTrue(recorder.waitForReady(timeout: 5), "fixture never reached its sleep")

        // The force-finish lands at timeout + 0.5 s, long before the SIGKILL
        // escalation at timeout + killGrace (5 s), so the child is still running.
        let result = try XCTUnwrap(recorder.waitForResult(timeout: 5))
        XCTAssertEqual(result.outcome, .timedOut)
        XCTAssertEqual(result.exitCode, -1, "the non-blocking reap reports a live child as -1")
        // The escalation timer still kills the group afterwards.
        XCTAssertTrue(Self.waitForGroupToEmpty(run.pid, within: 8),
                      "the force-finished run's group was never killed")
    }

    /// The blocking form must not park its thread forever either: with the same
    /// wedged child, `runSync` answers within the force-finish deadline instead
    /// of waiting for an exit that may never come.
    func testRunSyncThrowsTimedOutInsteadOfParkingOnAWedgedRun() throws {
        let previous = ProcessSupervisor.forceFinishDelay
        ProcessSupervisor.forceFinishDelay = 0.5
        defer { ProcessSupervisor.forceFinishDelay = previous }

        let started = Date()
        do {
            _ = try ProcessSupervisor.shared.runSync(shell, args: [fixture("ignore-term-sleep.sh")],
                                                      timeout: 0.2)
            XCTFail("a wedged run must not park runSync forever")
        } catch let error as ProcessError {
            XCTAssertEqual(error, .timedOut(seconds: 0.2))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 4,
                          "runSync answered near timeout + forceFinishDelay, not after the kill grace")
    }

    func testCancellingTheCallingTaskStopsTheProcess() async throws {
        // `exec` keeps the shell's pid, so the pid the child prints is also its process group.
        let report = PIDReport()
        let task = Task {
            try await ProcessSupervisor.shared.run(shell, args: ["-c", "echo $$; exec sleep 600"]) { stream, line in
                report.receive(stream, line)
            }
        }
        let deadline = Date().addingTimeInterval(5)
        while report.pid == nil, Date() < deadline {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        let pgid = try XCTUnwrap(report.pid, "the child never printed its pid")

        let cancelledAt = Date()
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("a cancelled run must throw")
        } catch is CancellationError {
            XCTAssertLessThan(Date().timeIntervalSince(cancelledAt), ProcessSupervisor.eofGrace,
                              "the cancel waited for the pipe grace period")
        }
        XCTAssertTrue(Self.waitForGroupToEmpty(pgid, within: 6),
                      "the process of the cancelled run is still running")
    }

    func testMissingExecutableThrowsLaunchFailed() async {
        let missing = URL(fileURLWithPath: "/nonexistent/vibeduck-tool")
        do {
            _ = try await ProcessSupervisor.shared.run(missing, args: [])
            XCTFail("launching a missing tool must throw")
        } catch let error as ProcessError {
            guard case .launchFailed = error else {
                return XCTFail("expected launchFailed, got \(error)")
            }
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    /// `runSync` parks its thread until its child exits. Tasks must not be the ones
    /// parking: a cooperative-pool thread lost that way is never replaced, so more
    /// callers than the pool is wide queue up in waves instead of overlapping. This
    /// is the shape of the extensions list checking every row while a bulk re-sign
    /// runs, and the reason those callers wait on a thread of their own.
    func testBlockingCallsOffThePoolOverlapInsteadOfQueueingInWaves() async throws {
        let width = ProcessInfo.processInfo.activeProcessorCount
        let callers = width + 6
        let seconds = 2.0
        let sleeper = self.sleeper

        let started = Date()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<callers {
                group.addTask {
                    _ = try? await ProcessSupervisor.offPool {
                        try ProcessSupervisor.shared.runSync(sleeper, args: ["2"])
                    }
                }
            }
        }
        let elapsed = Date().timeIntervalSince(started)

        // Every caller's child runs for the same two seconds, so callers that
        // overlap finish in one wave. One wave per pool width would be two.
        XCTAssertLessThan(elapsed, seconds * 1.5,
                          "\(callers) blocking calls of \(seconds)s took \(elapsed)s: they did not overlap")
    }

    /// Polls until no process is left in `pgid`, or the time runs out.
    private static func waitForGroupToEmpty(_ pgid: pid_t, within seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            if killpg(pgid, 0) == -1, errno == ESRCH { return true }
            Thread.sleep(forTimeInterval: 0.05)
        } while Date() < deadline
        return killpg(pgid, 0) == -1 && errno == ESRCH
    }

    /// Polls until a member of `pgid` runs the program `name`, or the time runs out.
    private static func waitForGroupMember(_ pgid: pid_t, running name: String, within seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            if groupPrograms(pgid).contains(name) { return true }
            Thread.sleep(forTimeInterval: 0.01)
        } while Date() < deadline
        return false
    }

    /// The program names of the processes in `pgid`, as `ps` reports them.
    private static func groupPrograms(_ pgid: pid_t) -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-o", "comm=", "-g", String(pgid)]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
            .split(separator: "\n")
            .map { URL(fileURLWithPath: String($0.trimmingCharacters(in: .whitespaces))).lastPathComponent }
    }
}

/// Carries the first line a child prints, as a pid, to a waiting test. Its callback
/// runs on the supervisor queue, so the value is guarded by a lock.
private final class PIDReport: @unchecked Sendable {
    private let lock = NSLock()
    private var first: pid_t?

    var pid: pid_t? {
        lock.lock()
        defer { lock.unlock() }
        return first
    }

    func receive(_ stream: ProcessStream, _ line: String) {
        guard stream == .stdout, let value = pid_t(line) else { return }
        lock.lock()
        defer { lock.unlock() }
        if first == nil { first = value }
    }
}

/// Collects one run's output and completion for tests. Its callbacks run on the
/// supervisor queue, so every field is guarded by a lock.
private final class RunRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let readyLine: String?
    private let ready = DispatchSemaphore(value: 0)
    private let finished = DispatchSemaphore(value: 0)
    private var lines: [String] = []
    private var result: ProcessResult?
    private var readySignalled = false

    init(readyLine: String? = nil) {
        self.readyLine = readyLine
    }

    var stdoutLines: [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }

    func handleLine(_ stream: ProcessStream, _ line: String) {
        lock.lock()
        defer { lock.unlock() }
        guard stream == .stdout else { return }
        lines.append(line)
        if line == readyLine, !readySignalled {
            readySignalled = true
            ready.signal()
        }
    }

    func handleResult(_ value: ProcessResult) {
        lock.lock()
        result = value
        lock.unlock()
        finished.signal()
    }

    func waitForReady(timeout: TimeInterval) -> Bool {
        ready.wait(timeout: .now() + timeout) == .success
    }

    func waitForResult(timeout: TimeInterval) -> ProcessResult? {
        guard finished.wait(timeout: .now() + timeout) == .success else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return result
    }
}

/// Records what happened, in order, for assertions across async boundaries.
private final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []

    func record(_ entry: String) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(entry)
    }

    var entries: [String] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func occurrences(of entry: String) -> Int {
        entries.filter { $0 == entry }.count
    }
}

/// Holds a probe that a test's own measurement needs to reach.
private final class ProbeBox: @unchecked Sendable {
    var probe: ToolchainProbe?
}

// MARK: - Engine lease

final class CLILeaseTests: XCTestCase {
    func testCancellingOneOwnerLeavesTheOtherRunning() async throws {
        let lease = CLILease()
        let events = EventLog()

        let first = try await lease.acquire(owner: .conversion)
        let attachedFirst = await lease.attach(first) { events.record("first") }
        XCTAssertTrue(attachedFirst)

        // The second owner queues behind the first holder.
        let waiting = Task { try await lease.acquire(owner: .autoUpdate) }

        await lease.cancel(first)
        XCTAssertEqual(events.occurrences(of: "first"), 1)
        // Cancelling stops the job but does not hand over the slot.
        let holder = await lease.currentOwner
        XCTAssertEqual(holder, CLILease.Owner.conversion)

        await lease.release(first)
        let second = try await waiting.value
        XCTAssertEqual(second.owner, .autoUpdate)
        let attachedSecond = await lease.attach(second) { events.record("second") }
        XCTAssertTrue(attachedSecond)

        // A stale token from the first owner must not reach the second owner's job.
        await lease.cancel(first)
        XCTAssertEqual(events.occurrences(of: "second"), 0)

        await lease.cancel(second)
        XCTAssertEqual(events.occurrences(of: "second"), 1)
    }

    func testAttachRefusesATokenThatNoLongerHoldsTheSlot() async throws {
        let lease = CLILease()
        let stale = try await lease.acquire(owner: .query)
        await lease.release(stale)

        let attached = await lease.attach(stale) {}
        XCTAssertFalse(attached)
    }

    /// A second copy of the app must not run a job while the first one holds the
    /// engine: two instances lose each other's history records and install over
    /// the same `.app`. Two leases on one lock file stand in for two processes,
    /// because `flock` conflicts between descriptors, not between processes.
    func testSecondInstanceCannotAcquireTheSlot() async throws {
        let lock = Self.temporaryLock()
        defer { try? FileManager.default.removeItem(at: lock.deletingLastPathComponent()) }
        let first = CLILease(lockURL: lock)
        let second = CLILease(lockURL: lock)

        let held = try await first.acquire(owner: .conversion)
        do {
            _ = try await second.acquire(owner: .conversion)
            XCTFail("the second instance took a slot the first one holds")
        } catch let error as CLILease.LeaseError {
            guard case .anotherInstanceIsRunning = error else {
                return XCTFail("expected anotherInstanceIsRunning, got \(error)")
            }
            XCTAssertEqual(error.errorDescription, "Agent Duck is already running in another window.")
        }
        await first.release(held)
    }

    /// The lock must not outlive the lease that took it, or the next launch would
    /// find the slot taken by an app that is no longer running.
    func testLockIsReleasedWhenTheLeaseIsReleased() async throws {
        let lock = Self.temporaryLock()
        defer { try? FileManager.default.removeItem(at: lock.deletingLastPathComponent()) }
        let first = CLILease(lockURL: lock)
        let second = CLILease(lockURL: lock)

        let held = try await first.acquire(owner: .query)
        await first.release(held)

        let taken = try await second.acquire(owner: .query)
        await second.release(taken)
    }

    /// A queued waiter keeps the lock: the slot never goes free between the holder
    /// that just released and the waiter that takes over.
    func testAQueuedWaiterKeepsTheLock() async throws {
        let lock = Self.temporaryLock()
        defer { try? FileManager.default.removeItem(at: lock.deletingLastPathComponent()) }
        let first = CLILease(lockURL: lock)
        let second = CLILease(lockURL: lock)

        let held = try await first.acquire(owner: .conversion)
        let waiting = Task { try await first.acquire(owner: .autoUpdate) }
        // Let the waiter reach the queue before the holder lets go.
        try await Task.sleep(nanoseconds: 50_000_000)
        await first.release(held)

        // While the waiter holds the slot, another instance still cannot take it.
        let handedOver = try await waiting.value
        do {
            _ = try await second.acquire(owner: .query)
            XCTFail("the lock was dropped between the holder and its waiter")
        } catch let error as CLILease.LeaseError {
            guard case .anotherInstanceIsRunning = error else { return }
        }
        await first.release(handedOver)
    }

    private static func temporaryLock() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("cli-lease-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("engine.lock")
    }
}

// MARK: - Toolchain probe

final class ToolchainProbeTests: XCTestCase {
    private static let sample = ToolchainProbe.Snapshot(
        xcode: .notInstalled, teams: [], xcodeAccountPresent: false)

    func testSnapshotIsMeasuredOnceUntilInvalidated() async {
        let events = EventLog()
        let probe = ToolchainProbe(measure: {
            events.record("measure")
            return ToolchainProbeTests.sample
        })

        _ = await probe.snapshot()
        _ = await probe.snapshot()
        XCTAssertEqual(events.occurrences(of: "measure"), 1)

        probe.invalidate()
        let answer = await probe.snapshot()
        XCTAssertEqual(answer, ToolchainProbeTests.sample)
        XCTAssertEqual(events.occurrences(of: "measure"), 2)
    }

    func testInvalidationDuringAMeasurementIsNotCached() async {
        let events = EventLog()
        let box = ProbeBox()
        let probe = ToolchainProbe(measure: {
            events.record("measure")
            // A focus change lands while the measurement is still running.
            box.probe?.invalidate()
            return ToolchainProbeTests.sample
        })
        box.probe = probe

        _ = await probe.snapshot()
        _ = await probe.snapshot()

        XCTAssertEqual(events.occurrences(of: "measure"), 2,
                       "a measurement that raced an invalidation must not be cached")
    }

    /// The caller is the main actor, so the hop off it is what this checks.
    @MainActor
    func testMeasureOffMainRunsTheWorkOffTheMainThread() async {
        let onMain = await ToolchainProbe.measureOffMain { Thread.isMainThread }
        XCTAssertFalse(onMain)
    }

    func testMeasureOffMainReturnsTheWorkResult() async {
        let value = await ToolchainProbe.measureOffMain { 42 }
        XCTAssertEqual(value, 42)
    }

    /// The measurement launches tools and scans the keychain, each of which blocks
    /// the thread it waits on; a cooperative-pool thread parked there is lost for
    /// the whole measurement. The snapshot must therefore measure on a thread of
    /// its own, which is what the off-pool thread name proves.
    func testSnapshotMeasuresOnAnOffPoolThread() async {
        let events = EventLog()
        let probe = ToolchainProbe(measure: {
            events.record(Thread.current.name ?? "")
            return ToolchainProbeTests.sample
        })

        _ = await probe.snapshot()
        XCTAssertEqual(events.entries, ["com.smithwinter.agentduck.off-pool"])
    }

    func testMeasureOffMainRunsTheWorkOnAnOffPoolThread() async {
        let name = await ToolchainProbe.measureOffMain { Thread.current.name }
        XCTAssertEqual(name, "com.smithwinter.agentduck.off-pool")
    }
}

// MARK: - Log buffer

final class LogRingBufferTests: XCTestCase {
    func testKeepsTheNewestLinesInOrderOnceFull() {
        var ring = LogRingBuffer(capacity: 3)
        for line in ["1", "2", "3", "4", "5"] {
            ring.append(line)
        }
        XCTAssertEqual(ring.lines, ["3", "4", "5"])
        XCTAssertEqual(ring.count, 3)
    }

    func testKeepsEveryLineBelowCapacity() {
        var ring = LogRingBuffer(capacity: 5)
        ring.append("a")
        ring.append("b")
        XCTAssertEqual(ring.lines, ["a", "b"])
    }

    func testRemoveAllResetsTheBuffer() {
        var ring = LogRingBuffer(capacity: 2)
        ring.append("a")
        ring.append("b")
        ring.append("c")
        ring.removeAll()
        ring.append("x")
        XCTAssertEqual(ring.lines, ["x"])
        XCTAssertEqual(ring.count, 1)
    }
}
