import XCTest
@testable import Vibeduck

/// Covers the copy contract of `ExtensionResigner.Health.problem`: the sentence the
/// Settings rows, the banner and the notification all show for a problem.
///
/// The scan loop itself is not covered here. `ExtensionHealthMonitor` is a
/// `@MainActor` singleton with a private initialiser, a `Timer` and
/// `UserDefaults.standard`, so it has no seam to inject a history or a health
/// provider. Testing it needs those seams added to the production file first.
final class ExtensionHealthMonitorTests: XCTestCase {
    private let allCases: [ExtensionResigner.Health] = [
        .ok, .adHoc, .missingSandbox, .invalidSignature, .unsigned, .notRegistered, .native,
    ]

    func testAHealthyExtensionHasNoProblem() {
        XCTAssertEqual(ExtensionResigner.Health.ok.problem, "")
    }

    /// A native host is not a problem: it is Safari's own extension, so it never
    /// earns a banner, a badge or a notification. Its sentence exists because the
    /// row can still show what it is.
    func testANativeHostIsNotAnIssue() {
        XCTAssertFalse(ExtensionResigner.Health.native.isIssue)
        XCTAssertTrue(ExtensionResigner.Health.ok.isIssue == false)
        for health in allCases where health != .ok && health != .native {
            XCTAssertTrue(health.isIssue, "\(health) is a problem Safari hides or disables")
        }
    }

    func testEveryProblemHasItsOwnNonEmptySentence() {
        let problems = allCases.filter { $0 != .ok }.map(\.problem)

        XCTAssertEqual(problems.count, 6)
        for problem in problems {
            XCTAssertFalse(problem.isEmpty, "a problem with no sentence shows as a blank row")
        }
        XCTAssertEqual(Set(problems).count, problems.count, "two problems share one sentence")
    }

    /// The sentence is what the user acts on, so it has to be a sentence, not a
    /// placeholder. Asserted on length rather than on words: `String(localized:)`
    /// resolves against the language the app runs in, so an English substring would
    /// pass on one machine and fail on the next.
    func testEveryProblemSentenceIsLongEnoughToActOn() {
        for health in allCases where health != .ok {
            XCTAssertGreaterThan(health.problem.count, 20,
                                 "\(health) shows a sentence too short to say what to do")
        }
    }
}

/// The scan/apply/announce flow: a `notRegistered` finding is held back on the
/// first pass and confirmed by a second scan, and that confirmation must not
/// break the announce-once contract or flap the pill on every scan.
@MainActor
final class ExtensionHealthMonitorFlowTests: XCTestCase {
    private var base: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-monitor-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        suiteName = "vibeduck-monitor-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    private func makeHistoryWithOneApp() throws -> (ConversionHistory, ConversionRecord) {
        let app = base.appendingPathComponent("Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let rec = ConversionRecord(name: "Demo", sourcePath: "/archive/Demo.crx", appName: "Demo",
                                   installedPath: app.path, date: Date())
        let historyRoot = base.appendingPathComponent("history", isDirectory: true)
        try HistoryStore(root: historyRoot).write([rec])
        let history = ConversionHistory(store: HistoryStore(root: historyRoot), defaults: defaults)
        return (history, try XCTUnwrap(history.records.first))
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return true
    }

    /// The confirm contract, driven through `apply` so it is deterministic: a new
    /// notRegistered finding is hidden and not announced on the first pass, shown
    /// and announced once when the confirming pass lands, and on later scans it
    /// neither flaps out of the pill nor notifies again.
    func testAConfirmableFindingIsAnnouncedOnceAndDoesNotFlap() throws {
        let (history, rec) = try makeHistoryWithOneApp()
        let posted = Box(0)
        let monitor = ExtensionHealthMonitor(
            history: history, defaults: defaults,
            sweep: { _ in [rec.id: .notRegistered] },
            post: { _, _, _ in posted.value += 1 })

        // First pass: held back — hidden and not announced.
        monitor.apply([rec.id: .notRegistered], heldBack: [rec.id: .notRegistered])
        XCTAssertNil(monitor.issues[rec.id])
        XCTAssertEqual(monitor.pendingConfirmation, [rec.id])
        XCTAssertEqual(posted.value, 0)

        // Confirming pass: applied and announced exactly once.
        monitor.apply([rec.id: .notRegistered])
        XCTAssertEqual(monitor.issues[rec.id], .notRegistered)
        XCTAssertTrue(monitor.pendingConfirmation.isEmpty)
        XCTAssertEqual(posted.value, 1)

        // A later scan's first pass keeps the announced finding visible (no flap)…
        monitor.apply([rec.id: .notRegistered], heldBack: [rec.id: .notRegistered])
        XCTAssertEqual(monitor.issues[rec.id], .notRegistered,
                       "an already-announced finding must not flap out of the pill")
        // …and its confirming pass does not announce it again.
        monitor.apply([rec.id: .notRegistered])
        XCTAssertEqual(posted.value, 1, "a problem that stays put is not announced again")
    }

    /// A false positive (PlugInKit mid-rescan) is held back and never announced;
    /// when the confirming scan clears it, no pill and no stored announcement remain.
    func testTheScanCycleConfirmsOnceAndAClearedFindingIsForgotten() async throws {
        let (history, rec) = try makeHistoryWithOneApp()
        let posted = Box(0)
        let answers = Box([[rec.id: .notRegistered], [:] as [ConversionRecord.ID: ExtensionResigner.Health]])
        let monitor = ExtensionHealthMonitor(
            history: history, defaults: defaults,
            sweep: { _ in answers.value.removeFirst() },
            post: { _, _, _ in posted.value += 1 })
        monitor.confirmDelay = 20_000_000 // 20 ms

        monitor.scan()
        // The first pass holds the finding back: nothing shown, nothing announced.
        let held = await waitUntil { !monitor.pendingConfirmation.isEmpty || monitor.issues[rec.id] != nil }
        XCTAssertTrue(held)
        XCTAssertNil(monitor.issues[rec.id])
        XCTAssertEqual(posted.value, 0, "an unconfirmed finding must not notify")
        // The confirming pass finds nothing wrong: the pill never appears.
        let cleared = await waitUntil { monitor.scanTask == nil && monitor.pendingConfirmation.isEmpty }
        XCTAssertTrue(cleared)
        XCTAssertNil(monitor.issues[rec.id])
        XCTAssertEqual(posted.value, 0)
    }

    /// A brand-new `notRegistered` that appears during another record's confirming
    /// window is held back for a confirmation of its own — it must not land on the
    /// confirming pass's single-sweep evidence. Findings already pending
    /// confirmation are the ones that pass exists to confirm, so they apply.
    func testConfirmingPassHoldsBackOnlyBrandNewFindings() {
        let id1 = ConversionRecord.ID()
        let id2 = ConversionRecord.ID()

        var split = ExtensionHealthMonitor.splitForConfirmation(
            [id1: .notRegistered], confirming: false, pendingConfirmation: [], visible: [:])
        XCTAssertTrue(split.toApply.isEmpty)
        XCTAssertEqual(split.heldBack, [id1: .notRegistered])

        split = ExtensionHealthMonitor.splitForConfirmation(
            [id1: .notRegistered, id2: .notRegistered],
            confirming: true, pendingConfirmation: [id1], visible: [:])
        XCTAssertEqual(split.toApply, [id1: .notRegistered],
                       "the pending finding is what the confirming pass confirms")
        XCTAssertEqual(split.heldBack, [id2: .notRegistered],
                       "a new finding inside the confirm window needs its own confirmation")

        // A persistent finding already on screen applies on the confirming pass:
        // holding it back again would reschedule a confirming scan forever.
        split = ExtensionHealthMonitor.splitForConfirmation(
            [id1: .notRegistered], confirming: true, pendingConfirmation: [],
            visible: [id1: .notRegistered])
        XCTAssertEqual(split.toApply, [id1: .notRegistered])
        XCTAssertTrue(split.heldBack.isEmpty,
                      "an already-visible finding must not be held back on a confirming pass")
    }

    /// A real persistent finding: announced exactly once across a full scan cycle
    /// and the next, and the pill stays up the whole time.
    func testAPersistentFindingIsAnnouncedOnceAcrossScanCycles() async throws {
        let (history, rec) = try makeHistoryWithOneApp()
        let posted = Box(0)
        let monitor = ExtensionHealthMonitor(
            history: history, defaults: defaults,
            sweep: { _ in [rec.id: .notRegistered] },
            post: { _, _, _ in posted.value += 1 })
        monitor.confirmDelay = 20_000_000

        monitor.scan()
        let confirmed = await waitUntil { monitor.issues[rec.id] == .notRegistered }
        XCTAssertTrue(confirmed, "the confirming scan must apply the finding")
        XCTAssertEqual(posted.value, 1)

        monitor.scan()
        try await Task.sleep(nanoseconds: 300_000_000) // let the whole cycle run
        XCTAssertEqual(monitor.issues[rec.id], .notRegistered, "the pill must not flap")
        XCTAssertEqual(posted.value, 1, "a persistent finding must not re-notify every scan")
    }

    /// A request that arrives while a scan is running runs once more afterwards. A
    /// sweep that comes back empty-handed is no exception: dropping that replay
    /// left the request marked as queued with nothing to drain it, so it fired on
    /// some later scan instead of this one and carried its confirming flag with it.
    func testAScanQueuedBehindAFailingSweepStillRuns() async throws {
        let (history, _) = try makeHistoryWithOneApp()
        let sweeps = Box(0)
        let monitor = ExtensionHealthMonitor(
            history: history, defaults: defaults,
            sweep: { _ in
                let thisSweep = sweeps.value
                sweeps.value += 1
                if thisSweep == 0 { throw SweepFailure() }
                return [:]
            },
            post: { _, _, _ in })

        monitor.scan()
        monitor.scan()      // arrives mid-scan, so it is owed a scan of its own
        let replayed = await waitUntil(timeout: 2) { sweeps.value == 2 }

        XCTAssertTrue(replayed, "the queued scan never ran after the sweep failed")
        XCTAssertNil(monitor.scanTask)
    }
}

/// A sweep that comes back without its findings, as an interrupted or failed
/// `pluginkit` run does.
private struct SweepFailure: Error {}

/// A mutable box for values a `@Sendable` closure captures in these tests. The
/// monitor is a main-actor object and the tests are `@MainActor`, so the value is
/// only ever touched on the main thread.
private final class Box<T>: @unchecked Sendable {
    var value: T
    init(_ value: T) { self.value = value }
}
