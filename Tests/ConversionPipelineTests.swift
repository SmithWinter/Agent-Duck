import XCTest
@testable import Vibeduck

/// Drives `ConversionPipeline` with shell fixtures in place of the engine. The
/// phases, the installed path and the failure text are checked against what the
/// engine prints, with no node or viaduct involved.
@MainActor
final class ConversionPipelineTests: XCTestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/fake-cli", isDirectory: true)

    private func fixture(_ name: String) -> URL {
        Self.fixtures.appendingPathComponent(name)
    }

    func testSuccessfulRunReportsEachPhaseTheInstalledPathAndTheExit() async {
        let run = PipelineHarness(engine: ScriptEngine(script: fixture("conversion-ok.sh")))
        await run.run(args: ["--install"])

        XCTAssertEqual(run.phases, [.reading, .staging, .packaging, .building, .installing])
        XCTAssertEqual(run.installedPath, "/tmp/x")
        XCTAssertEqual(run.exit?.code, 0)
        XCTAssertEqual(run.exit?.args, ["--install"])
        XCTAssertNil(run.exit?.failure)
    }

    func testFailedRunKeepsTheEnginesReasonAndItsText() async throws {
        let run = PipelineHarness(engine: ScriptEngine(script: fixture("conversion-fail.sh")))
        await run.run(args: ["--install"])

        XCTAssertEqual(run.phases, [.reading])
        XCTAssertNil(run.installedPath)
        XCTAssertEqual(run.exit?.code, 1)
        let failure = try XCTUnwrap(run.exit?.failure)
        XCTAssertEqual(failure.raw, "Engine refused the bundle identifier.")
        XCTAssertNil(failure.causeKey)
        XCTAssertEqual(ConversionPipeline.failureText(for: failure), "Engine refused the bundle identifier.")
    }

    func testUserConversionRunsUnderADeadline() async {
        let engine = TimedEngine()
        let run = PipelineHarness(engine: engine)
        await run.run(args: ["--install"])

        XCTAssertEqual(engine.recordedTimeout, ConversionPipeline.userRunTimeout,
                       "a user conversion must not be able to hold the engine slot forever")
        XCTAssertEqual(run.exit?.code, 0)
    }

    /// A run stopped by its deadline exits with the killed status (143), the same
    /// number a cancel produces, so the exit event must carry the outcome: without
    /// it the two are indistinguishable and a timeout reports as a generic failure.
    func testATimedOutRunSaysSoInItsExit() async {
        let run = PipelineHarness(engine: TimedOutEngine())
        await run.run(args: ["--install"])

        XCTAssertEqual(run.exit?.code, 143)
        XCTAssertTrue(run.exit?.timedOut == true, "a deadline stop must be marked as one")
    }

    /// An ordinary exit is not a timeout.
    func testAnOrdinaryExitIsNotMarkedAsATimeout() async {
        let run = PipelineHarness(engine: TimedEngine())
        await run.run(args: ["--install"])

        XCTAssertFalse(run.exit?.timedOut == true)
    }

    /// The exit records whether the session spoke the JSONL contract, so the UI
    /// knows a prose-only engine answered (and must not be sent contract flags).
    func testAContractRunIsMarkedAsOneAndAProseRunIsNot() async {
        let contractRun = PipelineHarness(engine: ScriptEngine(script: fixture("contract-ok.sh")))
        await contractRun.run(args: ["--install"])

        XCTAssertEqual(contractRun.exit?.code, 0)
        XCTAssertTrue(contractRun.exit?.contract == true,
                      "a run that emitted JSONL envelopes must be marked as a contract run")
        XCTAssertEqual(contractRun.phases, [.reading, .staging])

        let proseRun = PipelineHarness(engine: ScriptEngine(script: fixture("conversion-ok.sh")))
        await proseRun.run(args: ["--install"])

        XCTAssertEqual(proseRun.exit?.code, 0)
        XCTAssertFalse(proseRun.exit?.contract == true,
                       "a prose-only run must not be marked as a contract run")
    }

    /// A warning the engine emits must land in the run log — "copy the log" is the
    /// failure card's advice — while an error issue stays report-only and does not
    /// duplicate the failure line in the log.
    func testEngineWarningsAreLoggedAndErrorIssuesAreNot() async {
        let run = PipelineHarness(engine: IssueEngine())
        await run.run(args: ["--install"])

        let lines = run.events.compactMap { event -> String? in
            if case let .line(line) = event { return line }
            return nil
        }
        XCTAssertTrue(lines.contains("warning [web_accessible]: bg.js is web-accessible"),
                      "\(lines)")
        XCTAssertFalse(lines.contains(where: { $0.contains("blocked") }),
                       "an error issue belongs to the report, not the log: \(lines)")
    }

    /// A contract error carries `detail`, the engine's specific reason — which
    /// file, which limit. It goes into the log whatever the copy tables know, and
    /// the exit keeps it so the card can name it when the code has no copy.
    func testAContractFailureKeepsAndLogsItsDetail() async throws {
        let run = PipelineHarness(engine: DetailFailureEngine())
        await run.run(args: ["--install"])

        let lines = run.events.compactMap { event -> String? in
            if case let .line(line) = event { return line }
            return nil
        }
        XCTAssertTrue(lines.contains("cannot read the archive"), "\(lines)")
        XCTAssertTrue(lines.contains("/tmp/ext.zip: notAnArchive"),
                      "the engine's detail must reach the log: \(lines)")

        XCTAssertEqual(run.exit?.code, 1)
        XCTAssertTrue(run.exit?.contract == true)
        let failure = try XCTUnwrap(run.exit?.failure)
        XCTAssertEqual(failure.raw, "cannot read the archive")
        XCTAssertEqual(failure.causeKey, "failure.cause.input_unreadable")
        XCTAssertEqual(failure.detail, "/tmp/ext.zip: notAnArchive")
    }

    func testLaunchFailureEndsTheRunAndGivesTheEngineSlotBack() async {
        let run = PipelineHarness(engine: ThrowingEngine())
        await run.run(args: ["--install"])

        XCTAssertEqual(run.events, [.launchFailed(CLIRunner.RunError.cliNotFound.localizedDescription)])
        let owner = await run.lease.currentOwner
        XCTAssertNil(owner)
    }

    func testCancelStopsTheRunSilentlyAndGivesTheEngineSlotBack() async {
        let exited = expectation(description: "engine process exited")
        let engine = ScriptEngine(script: fixture("trap-term-sleep.sh"), exited: exited)
        let run = PipelineHarness(engine: engine)
        run.start(args: ["--install"])
        let sawReady = await run.waitUntil { run.events.contains(.line("ready")) }
        XCTAssertTrue(sawReady, "the fixture never reached its sleep")

        run.pipeline.cancel()
        await fulfillment(of: [exited], timeout: 10)

        XCTAssertNil(run.exit, "a cancelled run must not report an exit")
        let released = await run.waitForOwner(nil)
        XCTAssertTrue(released, "the cancelled run still holds the engine slot")
    }
}

/// Stands in for the engine: runs a fixture script through the same supervisor
/// `CLIRunner` uses, and fulfils `exited` once the pipeline has seen the exit.
// Invariant: `process` is read and written only under `lock`, since cancel() comes from the lease.
private final class ScriptEngine: ConversionEngine, @unchecked Sendable {
    private let script: URL
    private let exited: XCTestExpectation?
    private let lock = NSLock()
    private var process: ProcessRun?

    init(script: URL, exited: XCTestExpectation? = nil) {
        self.script = script
        self.exited = exited
    }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        let started = try ProcessSupervisor.shared.start(
            URL(fileURLWithPath: "/bin/sh"),
            args: [script.path] + args,
            onLine: { _, line in DispatchQueue.main.async { onLine(line) } }
        ) { [exited] result in
            DispatchQueue.main.async {
                onExit(result.exitCode)
                exited?.fulfill()
            }
        }
        lock.lock()
        process = started
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        let current = process
        lock.unlock()
        current?.cancel()
    }
}

/// An engine that records the deadline it was given, then exits at once.
private final class TimedEngine: ConversionEngine, TimedConversionEngine, @unchecked Sendable {
    private(set) var recordedTimeout: TimeInterval?

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        onExit(0)
    }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void,
             timeout: TimeInterval?) throws {
        recordedTimeout = timeout
        onExit(0)
    }

    func cancel() {}
}

/// An engine stopped by its deadline: it reports the killed status and a
/// `.timedOut` outcome, the way `NativeEngine` does when the supervisor's
/// deadline fires.
private final class TimedOutEngine: ConversionEngine {
    var lastOutcome: ProcessOutcome { .timedOut }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        onExit(128 + 15) // SIGTERM, as the supervisor reports it
    }

    func cancel() {}
}

/// An engine that reports one warning and one blocking error, then exits cleanly.
private final class IssueEngine: ConversionEngine {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        onLine(#"{"v":1,"seq":1,"type":"issue","severity":"warning","category":"web_accessible","message":"bg.js is web-accessible","autoFixed":false,"blocking":false}"#)
        onLine(#"{"v":1,"seq":2,"type":"issue","severity":"error","category":"manifest","message":"blocked","autoFixed":false,"blocking":true}"#)
        onExit(0)
    }

    func cancel() {}
}

/// An engine that ends the session on a contract error carrying the engine's own
/// reason for it, the way the native engine reports an unreadable input.
private final class DetailFailureEngine: ConversionEngine {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        onLine(#"{"v":1,"seq":1,"type":"phase","phase":"extracting"}"#)
        onLine(#"{"v":1,"seq":2,"type":"error","phase":"extracting","code":"INPUT_UNREADABLE","message":"cannot read the archive","detail":"/tmp/ext.zip: notAnArchive","blocking":true,"fix":"CHOOSE_INPUT"}"#)
        onExit(1)
    }

    func cancel() {}
}

/// An engine that cannot start, as when node is missing.
private final class ThrowingEngine: ConversionEngine {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        throw CLIRunner.RunError.cliNotFound
    }

    func cancel() {}
}

/// Records what a pipeline emits, the way the view model applies it: the phase on
/// screen follows each `phase` event.
@MainActor
private final class PipelineHarness {
    private(set) var events: [ConversionPipeline.Event] = []
    private(set) var pipeline: ConversionPipeline!
    let lease = CLILease()
    private var screenPhase: ConvertPhase = .extracting
    private var endWaiter: CheckedContinuation<Void, Never>?

    init(engine: ConversionEngine) {
        pipeline = ConversionPipeline(
            engine: engine,
            lease: lease,
            currentPhase: { [unowned self] in self.screenPhase },
            onEvent: { [unowned self] in self.receive($0) })
    }

    var phases: [ConvertPhase] {
        events.compactMap { event in
            if case let .phase(phase) = event { return phase }
            return nil
        }
    }

    var installedPath: String? {
        for event in events {
            if case let .installed(path) = event { return path }
        }
        return nil
    }

    var exit: ConversionPipeline.Exit? {
        for event in events {
            if case let .exited(exit) = event { return exit }
        }
        return nil
    }

    /// Starts an attempt without waiting for it to end.
    func start(args: [String]) {
        let generation = pipeline.beginAttempt()
        Task { await pipeline.start(args: args, generation: generation) }
    }

    /// Runs an attempt and returns once it has ended, by exit or by launch failure.
    func run(args: [String]) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            endWaiter = continuation
            start(args: args)
        }
    }

    /// Polls until `condition` holds or the wait runs out.
    func waitUntil(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<500 {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return condition()
    }

    /// Polls until the engine slot has the given owner, or the wait runs out.
    func waitForOwner(_ owner: CLILease.Owner?) async -> Bool {
        for _ in 0..<500 {
            if await lease.currentOwner == owner { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return await lease.currentOwner == owner
    }

    private func receive(_ event: ConversionPipeline.Event) {
        events.append(event)
        if case let .phase(next) = event { screenPhase = next }
        switch event {
        case .exited, .launchFailed:
            endWaiter?.resume()
            endWaiter = nil
        default:
            break
        }
    }
}
