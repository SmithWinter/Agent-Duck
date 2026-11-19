import XCTest
@testable import Vibeduck

/// Stopping a store rebuild that holds the engine slot: a cancel, and the deadline
/// that stops an engine which never exits. The engine is a shell fixture run through
/// the supervisor the app uses, so a stop reaches the same process group it would in
/// the app. The lease and the toolchain answer are fresh fakes, and the archive and
/// history live under a temporary directory. No test touches Xcode, the keychain,
/// Application Support or the user's Trash.
@MainActor
final class ExtensionUpdaterCancelTests: XCTestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/fake-cli", isDirectory: true)

    private var base: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var history: ConversionHistory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("extension-updater-cancel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        ExtensionUpdater.root = base.appendingPathComponent("sources", isDirectory: true)
        suiteName = "extension-updater-cancel-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        history = ConversionHistory(store: HistoryStore(root: base.appendingPathComponent("history", isDirectory: true)),
                                    defaults: defaults)
    }

    override func tearDownWithError() throws {
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    func testCancelStopsALeasedRebuildReleasesTheSlotAndReportsNoFailure() async throws {
        let engine = ShellEngine(script: fixture("trap-term-sleep.sh"))
        defer { engine.cancel() }
        let lease = CLILease()
        let notices = Counter()
        let updater = makeUpdater(engine: engine, lease: lease, notices: notices)
        let record = try makeRecord()
        let fresh = try makePackage(named: "Sample-2.crx")

        let result = Box<ExtensionUpdater.StoreCheck>()
        let job = Task { result.set(await updater.rebuildRecord(record, crxPath: fresh.path, version: "2.0")) }

        let engineReady = await waitFor { engine.sawReady }
        XCTAssertTrue(engineReady, "the fixture never reached its sleep")
        let holder = await lease.currentOwner
        XCTAssertEqual(holder, .autoUpdate, "the rebuild must hold the engine slot while it runs")

        updater.cancelRunningUpdate()
        let ended = await waitFor { result.value != nil }
        XCTAssertTrue(ended, "the cancelled rebuild never ended")
        await job.value

        XCTAssertEqual(result.value, .cancelled)
        XCTAssertEqual(engine.exitCodes, [143], "the engine process must be stopped by the cancel")
        let owner = await lease.currentOwner
        XCTAssertNil(owner, "the cancelled rebuild still holds the engine slot")
        XCTAssertEqual(notices.count, 0, "a cancelled rebuild must not post the failure notice")
        let stored = try XCTUnwrap(history.records.first)
        XCTAssertNil(stored.lastUpdateFailed, "a cancelled rebuild must not mark the record failed")
        XCTAssertNil(stored.lastUpdateCheck, "a cancelled rebuild must leave the poll unstamped, so the next launch retries")
    }

    func testCancelWhileWaitingForTheSlotStartsNoEngine() async throws {
        let engine = ShellEngine(script: fixture("trap-term-sleep.sh"))
        let lease = CLILease()
        let notices = Counter()
        let measured = Counter()
        let updater = makeUpdater(engine: engine, lease: lease, notices: notices,
                                  onMeasure: { measured.add() })
        let record = try makeRecord()
        let fresh = try makePackage(named: "Sample-2.crx")
        // A conversion holds the slot, so the rebuild queues behind it.
        let conversion = try await lease.acquire(owner: .conversion)

        let result = Box<ExtensionUpdater.StoreCheck>()
        let job = Task { result.set(await updater.rebuildRecord(record, crxPath: fresh.path, version: "2.0")) }
        let queued = await waitFor { measured.count > 0 }
        XCTAssertTrue(queued, "the rebuild never reached the engine slot")

        updater.cancelRunningUpdate()
        await lease.release(conversion)
        let ended = await waitFor { result.value != nil }
        XCTAssertTrue(ended, "the rebuild never ended after the slot was released")
        await job.value

        XCTAssertEqual(result.value, .cancelled)
        XCTAssertEqual(engine.runCount, 0, "a rebuild cancelled before it held the slot must not start the engine")
        let owner = await lease.currentOwner
        XCTAssertNil(owner, "the slot must be free once the cancelled rebuild has given it back")
        XCTAssertEqual(notices.count, 0)
        XCTAssertNil(try XCTUnwrap(history.records.first).lastUpdateFailed)
    }

    /// A relaunch that never started its new copy resumes the updates its confirmation
    /// stopped, so the next rebuild runs instead of returning as cancelled.
    func testResumingAfterAFailedRelaunchLetsTheNextRebuildRun() async throws {
        let engine = ShellEngine(script: fixture("conversion-fail.sh"))
        defer { engine.cancel() }
        let notices = Counter()
        let updater = makeUpdater(engine: engine, lease: CLILease(), notices: notices)
        let record = try makeRecord()
        let fresh = try makePackage(named: "Sample-2.crx")

        updater.cancelRunningUpdate()
        let stopped = await updater.rebuildRecord(record, crxPath: fresh.path, version: "2.0")
        XCTAssertEqual(stopped, .cancelled)

        ExtensionUpdater.resumeAllUpdates()
        let resumed = await updater.rebuildRecord(record, crxPath: fresh.path, version: "2.0")
        XCTAssertEqual(resumed, .failed, "the rebuild was still stopped after the resume")
        XCTAssertEqual(engine.runCount, 1)
    }

    /// The quit a confirmed relaunch starts reads its confirmation once, so a second quit asks again.
    func testRelaunchConfirmationIsReadOnce() {
        AppDelegate.relaunchConfirmed = true
        XCTAssertTrue(AppDelegate.takeRelaunchConfirmation())
        XCTAssertFalse(AppDelegate.takeRelaunchConfirmation(), "a later quit skipped its question")
    }

    /// Quit stops updates before any rebuild begins. A rebuild that arrives after that
    /// archives nothing, starts nothing and reports the cancellation, so the next launch
    /// checks the record again.
    func testRebuildAfterQuitStartsNothingAndArchivesNothing() async throws {
        let engine = ShellEngine(script: fixture("trap-term-sleep.sh"))
        let lease = CLILease()
        let notices = Counter()
        let measured = Counter()
        let updater = makeUpdater(engine: engine, lease: lease, notices: notices,
                                  onMeasure: { measured.add() })
        let record = try makeRecord()
        let sourceBefore = record.sourcePath
        let fresh = try makePackage(named: "Sample-2.crx")

        updater.cancelRunningUpdate()
        let result = await updater.rebuildRecord(record, crxPath: fresh.path, version: "2.0")

        XCTAssertEqual(result, .cancelled)
        XCTAssertEqual(engine.runCount, 0, "a rebuild after quit must not start the engine")
        XCTAssertEqual(measured.count, 0, "a rebuild after quit must not read the toolchain")
        let owner = await lease.currentOwner
        XCTAssertNil(owner, "a rebuild after quit must not take the engine slot")
        XCTAssertEqual(notices.count, 0)
        let stored = try XCTUnwrap(history.records.first)
        XCTAssertEqual(stored.sourcePath, sourceBefore, "a rebuild after quit must not archive the new package")
        XCTAssertNil(stored.lastUpdateFailed)
        XCTAssertNil(stored.lastUpdateCheck, "a rebuild after quit must leave the poll unstamped")
    }

    /// A rebuild whose engine never exits is stopped at its deadline, so the engine
    /// slot comes back and the update is recorded as failed instead of holding every
    /// later conversion behind it for the life of the app.
    func testARebuildThatOutlastsItsDeadlineIsStoppedAndRecordedAsFailed() async throws {
        let engine = ShellEngine(script: fixture("trap-term-sleep.sh"))
        defer { engine.cancel() }
        let lease = CLILease()
        let notices = Counter()
        let updater = makeUpdater(engine: engine, lease: lease, notices: notices,
                                  rebuildTimeout: 0.5)
        let record = try makeRecord()
        let fresh = try makePackage(named: "Sample-2.crx")

        let result = await updater.rebuildRecord(record, crxPath: fresh.path, version: "2.0")

        XCTAssertEqual(result, .failed)
        XCTAssertEqual(engine.timeouts, [0.5], "the rebuild must bound its run")
        XCTAssertEqual(engine.exitCodes, [143], "the deadline must stop the engine's process group")
        let owner = await lease.currentOwner
        XCTAssertNil(owner, "a rebuild stopped at its deadline must give the engine slot back")
        XCTAssertEqual(notices.count, 1, "the user is told the update didn't go through")
        let stored = try XCTUnwrap(history.records.first)
        XCTAssertEqual(stored.lastUpdateFailed, true)
        XCTAssertNotNil(stored.lastUpdateCheck, "a failed rebuild stamps the poll so it is not retried at once")
    }

    // MARK: - Helpers

    private func fixture(_ name: String) -> URL {
        Self.fixtures.appendingPathComponent(name)
    }

    private func makeUpdater(engine: ConversionEngine, lease: CLILease, notices: Counter,
                             rebuildTimeout: TimeInterval = 20 * 60,
                             onMeasure: @escaping @Sendable () -> Void = {}) -> ExtensionUpdater {
        let probe = ToolchainProbe(measure: {
            onMeasure()
            return ToolchainProbe.Snapshot(xcode: .ready,
                                           teams: [SigningAccount.Team(id: "TEAMTEST01", account: nil)],
                                           xcodeAccountPresent: true)
        })
        return ExtensionUpdater(history: history, engine: engine, lease: lease, probe: probe,
                                rebuildTimeout: rebuildTimeout,
                                notifyFailure: { _ in notices.add() })
    }

    /// An installed store record whose archived source is the first package.
    private func makeRecord() throws -> ConversionRecord {
        let first = try makePackage(named: "Sample.crx")
        history.add(name: "Sample", sourcePath: first.path, appName: "Sample", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil,
                    storeId: "abcdefghijklmnopabcdefghijklmnop", version: "1.0")
        return try XCTUnwrap(history.records.first)
    }

    private func makePackage(named name: String) throws -> URL {
        let home = base.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let file = home.appendingPathComponent(name)
        try Data("Cr24 fixture".utf8).write(to: file)
        return file
    }

    private func waitFor(timeout: TimeInterval = 10, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }
}

/// Stands in for the engine. It runs a fixture through the same supervisor the app
/// uses, so `cancel()` stops the fixture's process group, as it does in the app, and
/// a deadline reaches the supervisor the same way.
// Invariant: every field is read and written only under `lock`, since cancel() comes from the lease.
private final class ShellEngine: TimedConversionEngine, @unchecked Sendable {
    private let script: URL
    private let lock = NSLock()
    private var process: ProcessRun?
    private var starts = 0
    private var exits: [Int32] = []
    private var deadlines: [TimeInterval?] = []
    private var ready = false

    init(script: URL) {
        self.script = script
    }

    var runCount: Int { locked { starts } }
    var exitCodes: [Int32] { locked { exits } }
    /// The deadline each run was given, in order.
    var timeouts: [TimeInterval?] { locked { deadlines } }
    /// Whether the fixture printed its ready line, which it does once its trap is set.
    var sawReady: Bool { locked { ready } }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        try run(args: args, onLine: onLine, onExit: onExit, timeout: nil)
    }

    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void,
             timeout: TimeInterval?) throws {
        locked {
            starts += 1
            deadlines.append(timeout)
        }
        let started = try ProcessSupervisor.shared.start(
            URL(fileURLWithPath: "/bin/sh"),
            args: [script.path] + args,
            timeout: timeout,
            onLine: { [weak self] _, line in
                if line == "ready" { self?.locked { self?.ready = true } }
                DispatchQueue.main.async { onLine(line) }
            }
        ) { [weak self] result in
            self?.locked { self?.exits.append(result.exitCode) }
            DispatchQueue.main.async { onExit(result.exitCode) }
        }
        locked { process = started }
    }

    func cancel() {
        let current = locked { process }
        current?.cancel()
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

/// A thread-safe count, for callbacks that run off the main actor.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func add() {
        lock.lock()
        defer { lock.unlock() }
        value += 1
    }
}

/// A thread-safe slot for a result that a task fills in.
private final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?

    var value: Value? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ newValue: Value) {
        lock.lock()
        defer { lock.unlock() }
        stored = newValue
    }
}
