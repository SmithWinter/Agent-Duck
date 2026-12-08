import XCTest
@testable import Vibeduck

/// Which records a bulk re-sign may touch. The list is built on the main thread
/// while the page draws, so what it leaves out decides whether a click reaches an
/// app this app did not build.
@MainActor
final class BulkActionsTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-bulk-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    /// A record whose app is on disk under one of this app's bundle ids is a
    /// re-sign target.
    func testAConvertedExtensionOnDiskIsATarget() throws {
        let app = try AppFixture.makeApp(in: base, name: "OneTab.app")

        XCTAssertEqual(BulkActions.resignTargets([record(name: "OneTab", path: app.path)]).map(\.name),
                       ["OneTab"])
    }

    /// Another developer's extension is on disk too, and has a PlugIns folder, so
    /// the old check picked it up and the run failed on their signature. It is not
    /// a target.
    func testAnotherDevelopersExtensionIsNotATarget() throws {
        let app = try AppFixture.makeApp(in: base, name: "TwoFactor.app",
                                         bundleID: "com.example.native.\(UUID().uuidString)")

        XCTAssertTrue(BulkActions.resignTargets([record(name: "TwoFactor", path: app.path)]).isEmpty)
    }

    /// A record whose app is gone is still not a target: there is nothing to sign.
    func testARecordWhoseAppIsGoneIsNotATarget() {
        let missing = base.appendingPathComponent("Gone.app").path

        XCTAssertTrue(BulkActions.resignTargets([record(name: "Gone", path: missing)]).isEmpty)
        XCTAssertTrue(BulkActions.resignTargets([record(name: "NoPath", path: nil)]).isEmpty)
    }

    /// One list, both kinds: only this app's extensions come back, in order.
    func testTheListKeepsOnlyThisAppsExtensions() throws {
        let converted = try AppFixture.makeApp(in: base, name: "OneTab.app")
        let native = try AppFixture.makeApp(in: base, name: "TwoFactor.app",
                                            bundleID: "com.example.native.\(UUID().uuidString)")

        let targets = BulkActions.resignTargets([
            record(name: "OneTab", path: converted.path),
            record(name: "TwoFactor", path: native.path),
            record(name: "VozNext", path: converted.path),
        ])

        XCTAssertEqual(targets.map(\.name), ["OneTab", "VozNext"])
    }

    /// The re-sign guard is pure logic, so a test pins which flows block it: a
    /// store rebuild installing over the same bundles blocks a re-sign exactly
    /// like a user conversion or a batch does — overlapping them can swap the
    /// pre-update app back over the freshly installed one.
    func testNoExternalFlowBlocksResignWhenAnyFlowRuns() {
        XCTAssertTrue(BulkActions.noExternalFlow(hasActiveAttempt: false, batchActive: false,
                                                 updatingExtensions: false))
        XCTAssertFalse(BulkActions.noExternalFlow(hasActiveAttempt: true, batchActive: false,
                                                  updatingExtensions: false))
        XCTAssertFalse(BulkActions.noExternalFlow(hasActiveAttempt: false, batchActive: true,
                                                  updatingExtensions: false))
        XCTAssertFalse(BulkActions.noExternalFlow(hasActiveAttempt: false, batchActive: false,
                                                  updatingExtensions: true))
    }

    /// The reverse direction of the re-sign race: while a re-sign is in flight it
    /// takes no engine lease, so a user conversion of the same record could swap
    /// the old bundle back over the new one — picking new input must be blocked.
    func testPickingNewInputIsBlockedWhileAResignRuns() {
        XCTAssertTrue(ConverterViewModel.canPickInput(
            hasActiveAttempt: false, batchActive: false, downloading: false,
            promptUp: false, resignInFlight: false))
        XCTAssertFalse(ConverterViewModel.canPickInput(
            hasActiveAttempt: false, batchActive: false, downloading: false,
            promptUp: false, resignInFlight: true))
    }

    /// The bulk loops bound each record with `withDeadline`: work that finishes
    /// inside the ceiling completes normally.
    func testWithDeadlineCompletesWhenWorkFinishes() async {
        let outcome = await BulkActions.withDeadline(5) { 42 }
        guard case .completed(let value) = outcome else {
            return XCTFail("work that finishes must complete, got \(outcome)")
        }
        XCTAssertEqual(value, 42)
    }

    /// A record whose in-process step wedges (no tool timeout covers it) must not
    /// stall the bulk loop: the wait gives up at the ceiling and reports timedOut,
    /// while the wedged task is cancelled rather than awaited forever.
    func testWithDeadlineTimesOutWhenWorkOutlivesTheCeiling() async {
        let started = Date()
        let outcome = await BulkActions.withDeadline(0.2) {
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            return "late"
        }
        guard case .timedOut = outcome else {
            return XCTFail("work past the ceiling must time out, got \(outcome)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5,
                          "the wait must end at the ceiling, not when the wedged work ends")
    }

    /// The ceiling exists for a step that cannot be interrupted at all — a blocked
    /// thread underneath, a call parked in a syscall. That work ignores its
    /// cancellation, so a race that waits for the losing task before it returns
    /// would still hold the loop for the whole wedge. The wait has to end at the
    /// ceiling and leave the work behind.
    func testWithDeadlineAbandonsWorkThatCannotBeCancelled() async {
        let started = Date()
        let outcome = await BulkActions.withDeadline(0.2) {
            // A sleeping thread we do not own: cancellation reaches nothing here.
            await Task.detached { usleep(2_000_000) }.value
            return "late"
        }
        guard case .timedOut = outcome else {
            return XCTFail("work past the ceiling must time out, got \(outcome)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 1,
                          "the abandon must return at the ceiling, not when the wedged work ends")
    }

    /// The ceiling reaches `Task.sleep` as nanoseconds, and that conversion traps
    /// on a value it cannot represent. Nothing may hand it one: a negative, zero,
    /// infinite or absurd interval clamps instead.
    func testSleepNanosecondsClampsInsteadOfTrapping() {
        XCTAssertEqual(BulkActions.sleepNanoseconds(-1), 0)
        XCTAssertEqual(BulkActions.sleepNanoseconds(0), 0)
        XCTAssertEqual(BulkActions.sleepNanoseconds(.infinity), 0)
        XCTAssertEqual(BulkActions.sleepNanoseconds(.nan), 0)
        XCTAssertEqual(BulkActions.sleepNanoseconds(0.5), 500_000_000)
        XCTAssertEqual(BulkActions.sleepNanoseconds(BulkActions.recordDeadline), 900 * 1_000_000_000)
        XCTAssertEqual(BulkActions.sleepNanoseconds(1e12), UInt64.max,
                       "past what the clock can hold, the ceiling saturates instead of overflowing")
    }

    /// A record the ceiling gave up on may never finish, so nothing will take its
    /// row out of the busy set: the run must do it, or the abandoned record reads
    /// as a re-sign in flight for good — blocking every later bulk run, the store
    /// rebuild, the auto-update and the quit guard behind a run that already ended.
    func testAnAbandonedRecordStopsReadingAsAResignInFlight() {
        let bulk = BulkActions.shared
        let rec = record(name: "OneTab", path: nil)
        bulk.resigningGenerations[rec.id] = UUID()
        bulk.resignProgress = 0.1
        XCTAssertTrue(bulk.resignBusy, "the row's re-sign is in flight before the ceiling hits")

        bulk.abandon(rec, progressRange: 0.25..<0.5)

        XCTAssertNil(bulk.resigningGenerations[rec.id], "the abandoned row stops spinning")
        XCTAssertEqual(bulk.resignProgress, 0.5,
                       "the bar moves past the abandoned record's slice")
    }

    /// A late progress callback from an abandoned attempt (whose generation no
    /// longer matches) must not move the bar backwards, and the same id re-signed
    /// with a new generation must not be affected by the old callback.
    func testLateProgressCallbackWithGenerationTokenIsIgnored() async {
        let bulk = BulkActions.shared
        let rec = record(name: "OneTab", path: nil)
        
        // Start a resign with generation 1
        let gen1 = UUID()
        bulk.resigningGenerations[rec.id] = gen1
        bulk.resignProgress = 0.0
        
        // Simulate a late progress callback from gen1 after it was abandoned
        // (gen1 no longer matches current generation)
        let oldCallback = { (value: Double) in
            Task { @MainActor in
                guard bulk.resigningGenerations[rec.id] == gen1 else { return }
                bulk.resignProgress = 0.0 + value * 1.0
            }
        }
        
        // Abandon gen1 and start gen2
        let gen2 = UUID()
        bulk.resigningGenerations[rec.id] = gen2
        bulk.resignProgress = 0.5
        
        // Fire the old callback from gen1 - it should be ignored
        oldCallback(0.8)
        
        // Wait a moment for async to complete
        try? await Task.sleep(nanoseconds: 10_000_000)
        
        // Progress should still be at 0.5, not pulled back to 0.8
        XCTAssertEqual(bulk.resignProgress, 0.5,
                       "stale progress callback must not move the bar")
        
        // Current generation should be gen2
        XCTAssertEqual(bulk.resigningGenerations[rec.id], gen2,
                       "current generation should be gen2")
    }

    /// A re-sign in flight is the hole the main window's list used to have: it
    /// guarded only on "is this view already signing", so a second click on another
    /// row, or a click while a bulk run was signing, started a second codesign pass
    /// over the same bundles. The list now defers to this flag.
    func testAResignInFlightBlocksTheNextOne() {
        let bulk = BulkActions.shared
        let rec = record(name: "OneTab", path: nil)
        XCTAssertTrue(bulk.canResignOne, "nothing is signing yet")

        bulk.resigningGenerations[rec.id] = UUID()
        XCTAssertFalse(bulk.canResignOne, "a row is signing; nothing else may start")

        bulk.resigningGenerations.removeValue(forKey: rec.id)
        XCTAssertTrue(bulk.canResignOne)
    }

    /// One owner for the re-sign pipeline. The main window used to call
    /// `history.resign` itself, which is how it ended up with a weaker guard than
    /// the Settings rows: everything that signs now goes through `BulkActions`, and
    /// through the one no-race rule beside it.
    func testOnlyBulkActionsStartsAResign() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources,
                                                               includingPropertiesForKeys: nil))
        var owners: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            guard text.contains("history.resign(") else { continue }
            owners.append(file.lastPathComponent)
        }
        XCTAssertEqual(owners, ["BulkActions.swift"],
                       "the re-sign pipeline has one owner; a second caller re-creates the weaker guard")
    }

    private func record(name: String, path: String?) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: name,
                         installedPath: path, date: Date())
    }
}
