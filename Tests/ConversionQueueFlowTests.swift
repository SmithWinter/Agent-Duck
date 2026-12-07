import XCTest
@testable import Vibeduck

/// Runs the batch queue against a view model whose engine, toolchain answer, history
/// and engine folder are all fakes under a temporary directory. No run reaches the
/// real engine, Xcode, the keychain or Application Support.
@MainActor
final class ConversionQueueFlowTests: XCTestCase {
    private var root: URL!
    private var suiteName: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("conversion-queue-flow-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "conversion-queue-flow-\(UUID().uuidString)"
    }

    override func tearDownWithError() throws {
        // The guard-pin tests drive the shared queue; leave it idle for the next test.
        if ConversionQueue.shared.isAwaitingSigningAnswer {
            ConversionQueue.shared.discardParkedBatch()
        }
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Batches

    func testBatchOfThreeRunsEachItemOnceInOrder() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let names = ["Alpha", "Beta", "Gamma"]
        let folders = try names.map(makeExtension)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }

        XCTAssertTrue(finished, "the batch never finished")
        XCTAssertEqual(harness.engine.runs.count, 3, "each item must run exactly once")
        for (run, folder) in zip(harness.engine.runs, folders) {
            XCTAssertTrue(run.contains(folder.path), "a run converted the wrong input")
        }
        XCTAssertEqual(harness.queue.items.map(\.status), [.done, .done, .done])
        XCTAssertNil(harness.queue.stopReason)
        XCTAssertEqual(harness.queue.closingTitle, T("queue.finish.delivered"))
        // History lists the newest record first, so the batch's order reads back reversed.
        XCTAssertEqual(harness.history.records.map(\.name), ["Gamma", "Beta", "Alpha"])
    }

    func testItemThatStopsAtTheXcodeGateEndsTheBatchOnce() async throws {
        let harness = try makeHarness(engine: FakeEngine(), xcode: .notInstalled)
        let folders = try ["Alpha", "Beta", "Gamma"].map(makeExtension)

        harness.queue.start(zip(folders, ["Alpha", "Beta", "Gamma"]).map { item($0.0, named: $0.1) },
                            vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }

        XCTAssertTrue(finished)
        XCTAssertTrue(harness.engine.runs.isEmpty, "no item may run past the Xcode gate")
        XCTAssertEqual(harness.queue.stopReason, .needsXcode)
        XCTAssertTrue(harness.vm.needsXcode)
        XCTAssertTrue(harness.queue.items[0].status.isFailed)
        XCTAssertEqual(harness.queue.items[1].status, .skipped(T("queue.reason.needs_xcode")))
        XCTAssertEqual(harness.queue.items[2].status, .skipped(T("queue.reason.needs_xcode")))
    }

    func testItemWithMissingInputFailsAndTheBatchMovesOn() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let alpha = try makeExtension("Alpha")
        let gamma = try makeExtension("Gamma")
        let missing = root.appendingPathComponent("Moved", isDirectory: true)

        harness.queue.start([item(alpha, named: "Alpha"),
                             item(missing, named: "Moved"),
                             item(gamma, named: "Gamma")],
                            vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }

        XCTAssertTrue(finished)
        XCTAssertEqual(harness.engine.runs.count, 2)
        XCTAssertEqual(harness.queue.items[0].status, .done)
        XCTAssertTrue(harness.queue.items[1].status.isFailed)
        XCTAssertEqual(harness.queue.items[2].status, .done)
        XCTAssertNil(harness.queue.stopReason)
    }

    /// The attempt is still in its Xcode check when it is cancelled. The check resumes
    /// afterwards, and it must not start a run or report the attempt a second time.
    func testCancelDuringTheXcodeCheckStartsNoRunAndEndsOnce() async throws {
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let measured = Latch()
        let harness = try makeHarness(engine: FakeEngine(), gate: release, measured: measured)
        let folder = try makeExtension("Alpha")
        var ends: [ConverterViewModel.RunEnd] = []
        harness.vm.userRunEnded = { ends.append($0) }
        harness.vm.selectInput(path: folder.path)

        harness.vm.userConvert()
        XCTAssertEqual(harness.vm.phase, .checking)
        XCTAssertTrue(harness.vm.hasActiveAttempt, "a check in flight must count as busy")

        harness.vm.cancel()
        release.signal()
        let returned = await waitUntil { measured.isOpen }
        XCTAssertTrue(returned, "the toolchain measurement never returned")
        // The cancelled check resumes on the main actor once the measurement has returned.
        // Yielding lets that resume run before the assertions below.
        for _ in 0..<50 { await Task.yield() }

        XCTAssertTrue(harness.engine.runs.isEmpty, "a cancelled check started a run")
        XCTAssertEqual(ends, [.cancelled])
        XCTAssertFalse(harness.vm.hasActiveAttempt)
        XCTAssertEqual(harness.vm.phase, .idle)
    }

    /// A batch with no signing team asks its question once, before it starts. Retry
    /// Failed runs under that answer, so the question does not come back under the sheet.
    func testRetryFailedKeepsTheBatchSigningAnswer() async throws {
        let engine = FakeEngine(exits: [1, 0, 0])
        let harness = try makeHarness(engine: engine, signedIn: false)
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)
        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)

        let parked = await waitUntil { harness.queue.isAwaitingSigningAnswer }
        XCTAssertTrue(parked, "the batch never asked the signing question")
        harness.queue.confirmParkedBatch()
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertTrue(harness.queue.items[0].status.isFailed)
        XCTAssertEqual(harness.queue.items[1].status, .done)

        harness.queue.retryFailed()
        let retried = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(retried)
        XCTAssertEqual(harness.queue.items.map(\.status), [.done, .done])
        XCTAssertFalse(harness.queue.isAwaitingSigningAnswer, "Retry Failed asked the question again")
        XCTAssertFalse(harness.vm.showAdhocWarning)
        XCTAssertEqual(engine.runs.count, 3)
    }

    // MARK: - Waiting on a batch

    /// A batch parked on the signing question has not read its items' sources yet,
    /// so a caller waiting for the batch to be over keeps waiting. Waiting on
    /// `isRunning` instead returned at once, because a parked batch is not running,
    /// and the caller then deleted sources the batch still needed.
    func testParkedBatchKeepsTheWaitOpenUntilItIsDiscarded() async throws {
        let harness = try makeHarness(engine: FakeEngine(), signedIn: false)
        let folder = try makeExtension("Alpha")
        harness.queue.start([item(folder, named: "Alpha")], vm: harness.vm)

        let parked = await waitUntil { harness.queue.isAwaitingSigningAnswer }
        XCTAssertTrue(parked, "the batch never asked the signing question")
        XCTAssertFalse(harness.queue.isRunning, "a parked batch is not running")
        XCTAssertTrue(harness.queue.isBatchPendingOrRunning)

        let ended = Latch()
        let waiter = Task { @MainActor in
            await harness.queue.awaitBatchEnd()
            ended.open()
        }
        let returnedEarly = await waitUntil(timeout: 1) { ended.isOpen }
        XCTAssertFalse(returnedEarly, "the wait ended while the batch was still parked")

        harness.queue.discardParkedBatch()
        await waiter.value
        XCTAssertTrue(ended.isOpen, "discarding the parked batch left the wait open")
        XCTAssertFalse(harness.queue.isBatchPendingOrRunning)
    }

    /// A batch that runs to its end wakes the caller waiting on it.
    func testRunningBatchWakesTheWaitWhenItFinishes() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let folder = try makeExtension("Alpha")
        harness.queue.start([item(folder, named: "Alpha")], vm: harness.vm)
        XCTAssertTrue(harness.queue.isBatchPendingOrRunning)

        await harness.queue.awaitBatchEnd()

        XCTAssertTrue(harness.queue.isFinished, "the wait ended before the batch did")
        XCTAssertFalse(harness.queue.isBatchPendingOrRunning)
    }

    /// A queue holding no batch returns at once, so a caller that started nothing
    /// never waits.
    func testWaitReturnsAtOnceWithNoBatch() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        XCTAssertFalse(harness.queue.isBatchPendingOrRunning)

        let ended = Latch()
        let waiter = Task { @MainActor in
            await harness.queue.awaitBatchEnd()
            ended.open()
        }
        let returned = await waitUntil { ended.isOpen }
        XCTAssertTrue(returned, "the wait did not return with no batch pending")
        await waiter.value
    }

    // MARK: - Try Again

    func testTryAgainRerunsTheCurrentInputAfterAnEngineFailure() async throws {
        let engine = FakeEngine(exits: [1, 0])
        let harness = try makeHarness(engine: engine)
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()

        let failed = await waitUntil { harness.vm.phase == .failed }
        XCTAssertTrue(failed)
        XCTAssertEqual(harness.vm.retryAction, .rerun)

        harness.vm.retry()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        XCTAssertEqual(engine.runs.count, 2)
        XCTAssertTrue(engine.runs.allSatisfy { $0.contains(folder.path) })
    }

    func testTryAgainAsksForAFileWhenTheInputIsGone() throws {
        let harness = try makeHarness(engine: FakeEngine())
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        try FileManager.default.removeItem(at: folder)

        harness.vm.userConvert()

        XCTAssertEqual(harness.vm.phase, .failed)
        XCTAssertEqual(harness.vm.retryAction, .chooseFile)
        XCTAssertTrue(harness.engine.runs.isEmpty)
    }

    func testTryAgainReconvertsTheSameRecordAfterAFailedReconvert() async throws {
        let engine = FakeEngine(exits: [0, 1, 0])
        let harness = try makeHarness(engine: engine)
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        let installed = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(installed)
        let record = try XCTUnwrap(harness.history.records.first)

        harness.vm.reconvert(record)
        let failed = await waitUntil { harness.vm.phase == .failed }
        XCTAssertTrue(failed)
        XCTAssertEqual(harness.vm.retryAction, .reconvert(record.id))

        harness.vm.retry()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        XCTAssertEqual(engine.runs.count, 3)
        XCTAssertEqual(harness.history.records.count, 1, "the reconvert replaces its own record")
    }

    // MARK: - Busy gates

    /// A batch or a second conversion can't replace an attempt that is still checking.
    /// The refused batch leaves the attempt and its run alone.
    func testStartIsRefusedWhileAnAttemptIsActive() async throws {
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let harness = try makeHarness(engine: FakeEngine(), gate: release)
        let folder = try makeExtension("Alpha")
        let other = try makeExtension("Beta")
        var ends: [ConverterViewModel.RunEnd] = []
        harness.vm.userRunEnded = { ends.append($0) }
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        XCTAssertTrue(harness.vm.hasActiveAttempt)
        XCTAssertFalse(harness.vm.canStartNewFlow)

        let started = harness.queue.start([item(other, named: "Beta")], vm: harness.vm)

        XCTAssertFalse(started)
        XCTAssertFalse(harness.queue.isRunning)
        XCTAssertTrue(harness.queue.items.isEmpty)
        XCTAssertTrue(ends.isEmpty, "a refused batch ended the attempt in flight")
        XCTAssertTrue(harness.vm.hasActiveAttempt)

        release.signal()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        XCTAssertEqual(ends, [.installed])
        XCTAssertEqual(harness.engine.runs.count, 1, "the refused batch ran a conversion")
    }

    /// A one-off engine query holds the engine slot. The input stays open for the user,
    /// while the updater-and-Sparkle busy check still reports the engine as busy.
    func testEngineQueryKeepsTheInputOpen() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let query = try await harness.lease.acquire(owner: .query)
        defer { Task { await harness.lease.release(query) } }

        let held = await waitUntil { harness.vm.isBusy }

        XCTAssertTrue(held)
        XCTAssertTrue(harness.vm.canPickInput)
        XCTAssertTrue(harness.vm.canStartNewFlow)
    }

    // MARK: - Retry Failed

    /// A refused drop can never succeed, so Retry Failed runs only the failure that can.
    func testRetryFailedSkipsRefusedItems() async throws {
        let engine = FakeEngine(exits: [1, 0])
        let harness = try makeHarness(engine: engine)
        let good = try makeExtension("Alpha")
        let notes = root.appendingPathComponent("Notes", isDirectory: true)
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let refused = DropRejection.queueItems(for: [notes], messages: [.notExtension: "Not an extension"])

        harness.queue.start(refused + [item(good, named: "Alpha")], vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertTrue(harness.queue.items[0].status.isFailed)
        XCTAssertFalse(harness.queue.items[0].retryable)
        XCTAssertEqual(harness.queue.retryableFailedCount, 1)

        harness.queue.retryFailed()
        let retried = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(retried)
        XCTAssertTrue(harness.queue.items[0].status.isFailed, "a refused item was run again")
        XCTAssertEqual(harness.queue.items[1].status, .done)
        XCTAssertEqual(engine.runs.count, 2, "only the failed conversion runs again")
    }

    // MARK: - Cancel while recording

    /// A delivered run is installed before its record is written. Cancel must not report
    /// that attempt as cancelled while the record is pending.
    func testCancelIsRefusedWhileADeliveredRunIsRecorded() async throws {
        let gate = RecordingGate()
        let harness = try makeHarness(engine: FakeEngine(), measure: gate.measure)
        let folder = try makeExtension("Alpha")
        var ends: [ConverterViewModel.RunEnd] = []
        harness.vm.userRunEnded = { ends.append($0) }
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()

        let recording = await waitUntil { harness.vm.isRecordingRun }
        XCTAssertTrue(recording)
        harness.vm.cancel()
        harness.vm.cancelKeepingSelection()
        XCTAssertTrue(harness.vm.isRecordingRun, "cancel stopped a run that was already installed")
        XCTAssertEqual(ends, [])

        await gate.open()
        let recorded = await waitUntil { ends == [.installed] }
        XCTAssertTrue(recorded)
        XCTAssertEqual(harness.history.records.count, 1)
        XCTAssertFalse(harness.vm.isRecordingRun)
    }

    /// The batch's cancel waits for the same recording, and the batch finishes as delivered.
    func testBatchCancelWaitsForARecordedRun() async throws {
        let gate = RecordingGate()
        let harness = try makeHarness(engine: FakeEngine(), measure: gate.measure)
        let folder = try makeExtension("Alpha")
        harness.queue.start([item(folder, named: "Alpha")], vm: harness.vm)

        let recording = await waitUntil { harness.vm.isRecordingRun }
        XCTAssertTrue(recording)
        harness.queue.cancel()
        XCTAssertTrue(harness.queue.isRunning, "the batch was cancelled while its run was being recorded")

        await gate.open()
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertEqual(harness.queue.items.map(\.status), [.done])
        XCTAssertNil(harness.queue.stopReason)
    }

    // MARK: - Relaunch log

    /// A refused run is run again with the forced flag. That is the same attempt, so the
    /// log never reports a wait for a background update.
    func testForcedRerunDoesNotReportAWaitForItsOwnRun() async throws {
        let refusal = [
            "ERROR (1):",
            "  • [content-blocker] a.js",
            "    chrome.webRequest.onBeforeRequest",
            "✗ 1 blocking error(s). Refusing to convert.",
        ]
        let engine = FakeEngine(exits: [1, 0], output: [refusal, []])
        let harness = try makeHarness(engine: engine)
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)

        harness.vm.userConvert()
        let done = await waitUntil { harness.vm.phase == .done }

        XCTAssertTrue(done)
        XCTAssertEqual(engine.runs.count, 2)
        XCTAssertTrue(engine.runs[1].contains("--force"))
        XCTAssertFalse(harness.vm.logLines.contains { $0.contains("Waiting for a background update") })
    }

    /// A contract run is never rerun with the prose engine's forced flag. The
    /// native engine rejects a flag it does not know, so a second run would report
    /// a usage error and hide the reason the first one failed.
    func testAContractRunIsNotRerunWithTheForcedFlag() async throws {
        let refusal = [
            #"{"v":1,"seq":1,"type":"phase","phase":"reading"}"#,
            "ERROR (1):",
            "  • [content-blocker] a.js",
            "    chrome.webRequest.onBeforeRequest",
            "✗ 1 blocking error(s). Refusing to convert.",
        ]
        let engine = FakeEngine(exits: [1], output: [refusal])
        let harness = try makeHarness(engine: engine)
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)

        harness.vm.userConvert()
        let failed = await waitUntil { harness.vm.phase == .failed }

        XCTAssertTrue(failed)
        XCTAssertEqual(engine.runs.count, 1,
                       "a contract run must not be rerun with --force")
    }

    // MARK: - Signing label

    /// The account warning sets the "no certificate yet" label for the question it
    /// asks. Once an attempt gets past that question, the label is cleared, so the
    /// converting card does not describe the wrong signing state.
    func testAdhocLabelClearsOnceAttemptPassesTheSigningGate() async throws {
        let harness = try makeHarness(engine: FakeEngine(), signedIn: false)
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        let parked = await waitUntil { harness.vm.showAdhocWarning }
        XCTAssertTrue(parked)
        XCTAssertTrue(harness.vm.adhocDespiteAccount)

        harness.vm.convertIgnoringSigning()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        XCTAssertFalse(harness.vm.adhocDespiteAccount)
    }

    // MARK: - Logs

    /// A failed attempt's log holds its own lines and none of the attempt before it.
    func testFailedAttemptLogShowsOnlyItsOwnLines() async throws {
        let engine = FakeEngine(exits: [0, 1], output: [["first run line"], ["second run line"]])
        let harness = try makeHarness(engine: engine)
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)

        harness.vm.resetUserFlow()
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        let failed = await waitUntil { harness.vm.phase == .failed }
        XCTAssertTrue(failed)
        XCTAssertTrue(harness.vm.logLines.contains("second run line"))
        XCTAssertFalse(harness.vm.logLines.contains("first run line"))
        XCTAssertFalse(harness.vm.logLines.contains("✓ Done."))
        XCTAssertFalse(harness.vm.logLines.contains("$ attempt"))
    }

    /// An attempt that stops before any run has no log, so there is nothing to show.
    func testAttemptThatNeverRunsHasNoLog() throws {
        let harness = try makeHarness(engine: FakeEngine())
        harness.vm.userConvert()
        XCTAssertEqual(harness.vm.phase, .failed)
        XCTAssertEqual(harness.vm.logLines, [])
    }

    /// A batch that ran to the end with a failure says how many were delivered and failed.
    func testBatchEndCountsDeliveredAndFailed() async throws {
        let harness = try makeHarness(engine: FakeEngine(exits: [1, 0]))
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)
        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)

        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertEqual(harness.queue.closingTitle, T("queue.finish.partial", 1, 1))
    }

    /// The batch panel's state across a real batch: it comes up once the batch starts,
    /// keeps its rows after the batch ends so the results can be read, and only goes
    /// away when it is dismissed.
    func testBatchPanelHoldsTheRowsUntilItIsDismissed() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)
        XCTAssertFalse(harness.queue.isPanelVisible)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let shown = await waitUntil { harness.queue.isPanelVisible }
        XCTAssertTrue(shown, "the panel must come up once the batch starts")

        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertTrue(harness.queue.isPanelVisible, "a finished batch keeps its rows on screen")
        XCTAssertEqual(harness.queue.items.count, 2)

        harness.queue.dismiss()
        XCTAssertFalse(harness.queue.isPanelVisible)
        XCTAssertTrue(harness.queue.items.isEmpty)
        XCTAssertNil(harness.queue.stopReason)
    }

    /// The celebration is played by the panel, and the panel is only built once the
    /// batch is over: while a batch runs, the grid holds the column. So the burst
    /// cannot be a change the panel observes — it has to be waiting in the queue when
    /// the panel arrives, and be taken exactly once so a re-opened panel stays quiet.
    func testAFullyDeliveredBatchLeavesOneCelebrationToTake() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)

        XCTAssertTrue(harness.queue.isCelebrationPending,
                      "a batch that delivered every item owes the burst")
        XCTAssertTrue(harness.queue.takeCelebration(), "the panel that shows it plays it")
        XCTAssertFalse(harness.queue.takeCelebration(), "the burst is one per batch")
        XCTAssertFalse(harness.queue.isCelebrationPending)
    }

    /// One failure means the batch did not land clean, so nothing is owed.
    func testAPartialBatchLeavesNoCelebrationToTake() async throws {
        let harness = try makeHarness(engine: FakeEngine(exits: [1, 0]))
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)

        XCTAssertFalse(harness.queue.isCelebrationPending)
        XCTAssertFalse(harness.queue.takeCelebration(), "a partial batch must not celebrate")
    }

    /// Taking the celebration must not retire it for good: a batch that failed one
    /// item and then delivered it on Retry Failed lands fully delivered, and that is
    /// where the burst belongs — not on the partial end it passed through.
    func testARetryThatDeliversTheRestEarnsTheCelebration() async throws {
        let engine = FakeEngine(exits: [1, 0, 0])
        let harness = try makeHarness(engine: engine, signedIn: false)
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let parked = await waitUntil { harness.queue.isAwaitingSigningAnswer }
        XCTAssertTrue(parked, "the batch never asked the signing question")
        harness.queue.confirmParkedBatch()

        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertTrue(harness.queue.items[0].status.isFailed)
        XCTAssertEqual(harness.queue.items[1].status, .done)
        XCTAssertFalse(harness.queue.takeCelebration(), "a batch that lost an item does not celebrate")

        harness.queue.retryFailed()
        let retried = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(retried)
        XCTAssertEqual(harness.queue.items.map(\.status), [.done, .done])
        XCTAssertTrue(harness.queue.takeCelebration(), "the retry delivered the last item")
        XCTAssertFalse(harness.queue.takeCelebration())
    }

    /// Dismissing drops the rows, so an owed burst has nothing left to celebrate.
    func testDismissingABatchDropsItsCelebration() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let folder = try makeExtension("Alpha")

        harness.queue.start([item(folder, named: "Alpha")], vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertTrue(harness.queue.isCelebrationPending)

        harness.queue.dismiss()
        XCTAssertFalse(harness.queue.isCelebrationPending)
        XCTAssertFalse(harness.queue.takeCelebration())
    }

    /// The window's column rule, read off a real finished batch. The panel keeps the
    /// column afterwards only because `finish()` resets the view model: a leftover
    /// `.done` phase hides the rows behind a single-run card, and no queue-level
    /// assertion notices. This pins that contract where the window reads it.
    func testFinishedBatchKeepsTheColumnOnlyWhileTheFlowIsReset() async throws {
        let harness = try makeHarness(engine: FakeEngine())
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)

        XCTAssertEqual(harness.vm.phase, .idle, "finish() has to leave the flow reset")
        XCTAssertTrue(columnTakesBatch(harness), "the finished batch's rows stay in the column")

        // The same rule on the phase the run ended on drops the rows, which is the
        // regression this test exists for.
        XCTAssertFalse(ConversionQueue.panelTakesColumn(isPanelVisible: true, isRunning: false,
                                                        needsXcode: false, phase: .done,
                                                        inputPicked: false, storeDownloading: false))

        harness.queue.dismiss()
        XCTAssertFalse(columnTakesBatch(harness))
    }

    // MARK: - Grid while running

    /// The window's two batch surfaces across a real batch. The grid of cards takes the
    /// column while the batch runs, so the whole batch reads at once; once it ends the
    /// row panel takes over, because that is where the results and the closing actions
    /// are. The batch's running lines name its position and the item it is on.
    ///
    /// The signing question holds the batch before it launches, so answering it starts
    /// the batch on this turn: the running state is read without racing a fast run.
    func testGridShowsWhileTheBatchRunsAndThePanelTakesOverAfter() async throws {
        let harness = try makeHarness(engine: FakeEngine(), signedIn: false)
        let names = ["Alpha", "Beta"]
        let folders = try names.map(makeExtension)

        harness.queue.start(zip(folders, names).map { item($0.0, named: $0.1) }, vm: harness.vm)
        let parked = await waitUntil { harness.queue.isAwaitingSigningAnswer }
        XCTAssertTrue(parked, "the batch never asked the signing question")

        harness.queue.confirmParkedBatch()
        XCTAssertTrue(harness.queue.isRunning, "answering the question starts the batch")
        XCTAssertEqual(harness.queue.items.count, 2)
        XCTAssertTrue(harness.queue.showsWorkspaceGrid, "a running batch shows its cards")
        XCTAssertEqual(harness.queue.runningTitle,
                       T("queue.header.title") + " " + T("queue.progress.count", 1, 2))
        XCTAssertEqual(harness.queue.runningSubtitle, T("queue.subtitle.converting", "Alpha"))

        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertFalse(harness.queue.showsWorkspaceGrid, "a finished batch keeps the row panel")
        XCTAssertTrue(harness.queue.isPanelVisible)
        XCTAssertEqual(harness.queue.items.count, 2, "the grid's cards must survive into the panel")
    }

    // MARK: - Flow guards against a pending batch
    //
    // `canPickInput`, `retryFailed` and the bulk re-sign guards read the shared
    // queue, so these pins drive `ConversionQueue.shared` itself and leave it
    // idle again before returning. No other test in the suite touches it.

    /// While a batch is parked on the signing question, picking new input and
    /// starting a bulk re-sign are both refused; once the batch is over both
    /// are allowed again.
    func testParkedSharedBatchBlocksCanPickInputAndBulkResign() async throws {
        let shared = ConversionQueue.shared
        let idle = await waitUntil { !shared.isBatchPendingOrRunning }
        XCTAssertTrue(idle, "the shared queue must start idle in the test host")

        let harness = try makeHarness(engine: FakeEngine(), signedIn: false)
        let folder = try makeExtension("Alpha")
        XCTAssertTrue(shared.start([item(folder, named: "Alpha")], vm: harness.vm))
        let parked = await waitUntil { shared.isAwaitingSigningAnswer }
        XCTAssertTrue(parked, "the batch never asked the signing question")
        XCTAssertTrue(shared.isBatchPendingOrRunning)
        XCTAssertFalse(shared.isRunning, "a parked batch is not running")

        XCTAssertFalse(harness.vm.canPickInput, "a parked batch must block picking new input")
        let bulk = BulkActions(vm: harness.vm)
        XCTAssertFalse(bulk.canResignOne, "a parked batch must block a re-sign")

        shared.discardParkedBatch()
        let over = await waitUntil { !shared.isBatchPendingOrRunning }
        XCTAssertTrue(over)
        XCTAssertTrue(harness.vm.canPickInput, "input is allowed again once the batch is over")
        XCTAssertTrue(bulk.canResignOne, "a re-sign is allowed again once the batch is over")
        shared.dismiss()
    }

    /// Retry Failed is refused while a batch is still pending on the shared
    /// queue, and reruns the failed item once the queue is free again.
    func testRetryFailedRefusedWhileSharedBatchPending() async throws {
        let shared = ConversionQueue.shared
        let idle = await waitUntil { !shared.isBatchPendingOrRunning }
        XCTAssertTrue(idle, "the shared queue must start idle in the test host")

        // Phase 1: a batch whose only item fails, leaving a retryable failure.
        let failing = FakeEngine(exits: [1])
        let harnessA = try makeHarness(engine: failing)
        let folderA = try makeExtension("Alpha")
        XCTAssertTrue(shared.start([item(folderA, named: "Alpha")], vm: harnessA.vm))
        let finishedA = await waitUntil { shared.isFinished }
        XCTAssertTrue(finishedA)
        XCTAssertEqual(shared.retryableFailedCount, 1)

        // Phase 2: a second batch parks on the signing question (unsigned probe).
        let harnessB = try makeHarness(engine: FakeEngine(), signedIn: false)
        let folderB = try makeExtension("Beta")
        XCTAssertTrue(shared.start([item(folderB, named: "Beta")], vm: harnessB.vm))
        let parked = await waitUntil { shared.isAwaitingSigningAnswer }
        XCTAssertTrue(parked)

        shared.retryFailed()
        try? await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(failing.runs.count, 1, "Retry Failed ran while a batch was still pending")

        shared.discardParkedBatch()
        let over = await waitUntil { !shared.isBatchPendingOrRunning }
        XCTAssertTrue(over)

        shared.retryFailed()
        let retried = await waitUntil { shared.isFinished && failing.runs.count == 2 }
        XCTAssertTrue(retried, "Retry Failed did not rerun the failed item once the queue was free")
        shared.dismiss()
    }

    // MARK: - BatchConvert.accept

    /// A batch the queue refuses must not touch the on-screen flow: the result of a
    /// finished run stays on the card instead of being cleared into an empty window
    /// with nothing running.
    func testAcceptRefusedByTheQueueKeepsTheFinishedFlow() async throws {
        let harness = try makeHarness(engine: FakeEngine(exits: [0]))
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)
        let picked = harness.vm.options.inputPath
        XCTAssertFalse(picked.isEmpty)

        // An empty drop passes the flow check and is refused by the queue itself.
        let accepted = await BatchConvert.accept([], vm: harness.vm, queue: harness.queue, messages: [:])
        XCTAssertFalse(accepted)
        XCTAssertEqual(harness.vm.phase, .done, "a refused batch must not reset the finished flow")
        XCTAssertEqual(harness.vm.options.inputPath, picked, "a refused batch must not clear the picked input")
    }

    /// An accepted batch resets the flow and runs: the previous result gives way to
    /// the batch, and the batch's own finish leaves the window idle again.
    func testAcceptResetsTheFlowOnceTheBatchIsAccepted() async throws {
        let harness = try makeHarness(engine: FakeEngine(exits: [0, 0]))
        let folder = try makeExtension("Alpha")
        harness.vm.selectInput(path: folder.path)
        harness.vm.userConvert()
        let done = await waitUntil { harness.vm.phase == .done }
        XCTAssertTrue(done)

        let beta = try makeExtension("Beta")
        let accepted = await BatchConvert.accept([beta], vm: harness.vm, queue: harness.queue, messages: [:])
        XCTAssertTrue(accepted)
        let finished = await waitUntil { harness.queue.isFinished }
        XCTAssertTrue(finished)
        XCTAssertEqual(harness.queue.items.map(\.status), [.done])
        XCTAssertEqual(harness.vm.phase, .idle, "the batch's finish reset the single run's flow")
        XCTAssertTrue(harness.vm.options.inputPath.isEmpty)
    }

    // MARK: - Helpers

    /// `UserModeView.showsQueuePanel` as the window computes it, read off a harness.
    private func columnTakesBatch(_ harness: Harness) -> Bool {
        ConversionQueue.panelTakesColumn(isPanelVisible: harness.queue.isPanelVisible,
                                         isRunning: harness.queue.isRunning,
                                         needsXcode: harness.vm.needsXcode,
                                         phase: harness.vm.phase,
                                         inputPicked: !harness.vm.options.inputPath.isEmpty,
                                         storeDownloading: WebStoreDownloadState.shared.isDownloading)
    }

    private struct Harness {
        let vm: ConverterViewModel
        let queue: ConversionQueue
        let engine: FakeEngine
        let history: ConversionHistory
        let lease: CLILease
    }

    /// A view model wired to fakes. The toolchain answer is `xcode`, with one signing
    /// team unless `signedIn` is false. `gate` holds the measurement until it is signalled.
    /// `measured` opens once the measurement has returned.
    private func makeHarness(engine: FakeEngine,
                             xcode: CLIRunner.XcodeStatus = .ready,
                             signedIn: Bool = true,
                             gate: DispatchSemaphore? = nil,
                             measure: @escaping (FinishedRun) async -> RunRecording.Facts = RunRecording.measure,
                             measured: Latch? = nil) throws -> Harness {
        let store = HistoryStore(root: root.appendingPathComponent("history", isDirectory: true))
        let history = ConversionHistory(store: store, defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        let teams = signedIn ? [SigningAccount.Team(id: "TEAMTEST01", account: nil)] : []
        let probe = ToolchainProbe(measure: {
            gate?.wait()
            let snapshot = ToolchainProbe.Snapshot(xcode: xcode, teams: teams, xcodeAccountPresent: true)
            measured?.open()
            return snapshot
        })
        let lease = CLILease()
        let vm = ConverterViewModel(history: history,
                                    engine: engine,
                                    lease: lease,
                                    probe: probe,
                                    measure: measure)
        return Harness(vm: vm, queue: ConversionQueue(), engine: engine, history: history, lease: lease)
    }

    /// An unpacked extension folder with a manifest the inspector can read.
    private func makeExtension(_ name: String) throws -> URL {
        let dir = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version":3,"name":"\#(name)","version":"1.0"}"#
        try manifest.write(to: dir.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return dir
    }

    private func item(_ folder: URL, named name: String) -> QueueItem {
        QueueItem(name: name) { folder }
    }

    /// Polls on the main actor until `condition` holds or the timeout passes.
    private func waitUntil(timeout: TimeInterval = 15, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }
}

/// Counts calls made from any thread.
// Invariant: `count` is read and written only under `lock`.
private final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }
}

/// Holds a delivered run in its recording step until the test opens it. It is the
/// recorder a test passes in, and once open it reads the run as the app does.
private actor RecordingGate {
    private var waiting: CheckedContinuation<Void, Never>?
    private var opened = false

    nonisolated func measure(_ run: FinishedRun) async -> RunRecording.Facts {
        await wait()
        return await RunRecording.measure(run)
    }

    func open() {
        opened = true
        waiting?.resume()
        waiting = nil
    }

    private func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { waiting = $0 }
    }
}

/// Opens once, from any thread, so a test can wait for work that runs off the main actor.
private final class Latch: @unchecked Sendable {
    private let lock = NSLock()
    private var opened = false

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return opened
    }

    func open() {
        lock.lock()
        defer { lock.unlock() }
        opened = true
    }
}

/// Stands in for the engine. It records the arguments of every run, prints the
/// output scripted for that run, and exits with the next scripted code. A run with
/// no script prints nothing and exits 0.
// Invariant: `recorded` and `exits` are read and written only under `lock`.
private final class FakeEngine: ConversionEngine, @unchecked Sendable {
    private let lock = NSLock()
    private var exits: [Int32]
    private let output: [[String]]
    private var recorded: [[String]] = []

    init(exits: [Int32] = [], output: [[String]] = []) {
        self.exits = exits
        self.output = output
    }

    var runs: [[String]] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        lock.lock()
        let index = recorded.count
        recorded.append(args)
        let code: Int32 = exits.isEmpty ? 0 : exits.removeFirst()
        let lines = index < output.count ? output[index] : []
        lock.unlock()
        for line in lines { onLine(line) }
        DispatchQueue.main.async { onExit(code) }
    }

    func cancel() {}
}
