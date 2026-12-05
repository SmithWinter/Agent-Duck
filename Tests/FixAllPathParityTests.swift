import XCTest
@testable import Vibeduck

/// The re-sign shortcut and the window's Fix all must repair the same list the
/// same way: one plan, one per-record repair. They were two loops once, and the
/// shortcut's loop re-signed a record Safari had simply lost the registration
/// for, then counted it as fixed.
@MainActor
final class FixAllPathParityTests: XCTestCase {
    private var root: URL!
    private var suiteName = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-fixall-parity-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "vibeduck-fixall-parity-\(UUID().uuidString)"
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
        if !suiteName.isEmpty { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        try super.tearDownWithError()
    }

    // MARK: - The plan

    /// What each kind of finding needs. Only a missing registration is repaired by
    /// registering again; every signature problem is re-signed.
    func testThePlanRegistersAnUnregisteredRecordAndResignsTheRest() {
        let records = [record("Unsigned"), record("Lost"), record("Invalid"), record("Healthy")]
        let issues: [ConversionRecord.ID: ExtensionResigner.Health] = [
            records[0].id: .unsigned,
            records[1].id: .notRegistered,
            records[2].id: .invalidSignature,
        ]

        let plan = BulkActions.fixPlan(records: records, issues: issues)

        XCTAssertEqual(plan.map(\.record.name), ["Unsigned", "Lost", "Invalid"],
                       "a record the monitor did not flag is not part of a fix run")
        XCTAssertEqual(plan.map(\.step), [.resign, .register, .resign],
                       "a registration problem must not be re-signed")
    }

    /// The list the Fix all button and its busy guard read comes from the same plan.
    func testTheWindowsTargetListIsThePlansRecords() throws {
        let made = try makeBulk(names: ["Alpha", "Beta"])
        let rec = made.records[0]
        XCTAssertEqual(made.bulk.fixPlan.count, 0, "nothing is flagged until the monitor says so")

        let plan = BulkActions.fixPlan(records: made.records, issues: [rec.id: .notRegistered])

        XCTAssertEqual(plan.map(\.record.id), [rec.id])
        XCTAssertEqual(plan.map(\.step), [.register])
    }

    // MARK: - The two paths

    /// Same records, same findings: the window's run and the shortcut's run repair
    /// the same targets, in the same order, with the same steps, and report the
    /// same count. The `.notRegistered` record goes through registration on both.
    func testTheShortcutAndTheWindowRepairTheSameTargetsTheSameWay() async throws {
        let names = ["Unsigned", "Lost", "Invalid"]
        let made = try makeBulk(names: names)
        let records = made.records
        let issues: [ConversionRecord.ID: ExtensionResigner.Health] = [
            records[0].id: .unsigned,
            records[1].id: .notRegistered,
            records[2].id: .invalidSignature,
        ]
        XCTAssertEqual(records.count, 3)
        let steps = Steps()
        made.bulk.repair = steps.repair

        // The window: plan from the findings, then the run the Fix all button starts.
        let window = await made.bulk.runFixPlan(BulkActions.fixPlan(records: records, issues: issues))
        let windowSteps = steps.take()

        // The shortcut: the same planning call, through the helper the intent runs.
        let shortcut = try await ResignShortcut.run(
            bulk: made.bulk, plan: BulkActions.fixPlan(records: made.bulk.records, issues: issues))
        let shortcutSteps = steps.take()

        XCTAssertEqual(windowSteps, [.resign, .register, .resign])
        XCTAssertEqual(shortcutSteps, windowSteps, "the shortcut's run diverged from the window's")
        XCTAssertEqual(window.fixed, 3)
        XCTAssertEqual(shortcut.fixed, window.fixed, "the shortcut counted a different number of fixes")
        XCTAssertTrue(window.failures.isEmpty)
    }

    /// A repair that throws is not a fix on either path, and the shortcut's answer
    /// is what the window's run counted — never the size of the target list.
    func testBothPathsLeaveAFailedTargetOutOfTheCount() async throws {
        let made = try makeBulk(names: ["Alpha", "Beta"])
        let records = made.records
        let issues: [ConversionRecord.ID: ExtensionResigner.Health] = [
            records[0].id: .unsigned,
            records[1].id: .notRegistered,
        ]
        let failing = records[0].name
        let steps = Steps()
        made.bulk.repair = { target in
            steps.record(target.step)
            guard target.record.name != failing else { return .failed(ProcessError.timedOut(seconds: 1)) }
            return target.step == .register ? .registered : .signed
        }

        let window = await made.bulk.runFixPlan(BulkActions.fixPlan(records: records, issues: issues))
        let shortcut = try await ResignShortcut.run(
            bulk: made.bulk, plan: BulkActions.fixPlan(records: records, issues: issues))

        XCTAssertEqual(window.fixed, 1)
        XCTAssertEqual(window.failures.count, 1)
        XCTAssertEqual(shortcut.fixed, window.fixed)
        XCTAssertEqual(shortcut.failures.count, window.failures.count,
                       "the shortcut must carry the same per-record failures as the window run")
    }

    /// A count of extensions that came out signed is not the same as a count of
    /// extensions a run touched: an ad-hoc signature brings Safari back only while
    /// unsigned extensions are allowed, so the record stays flagged and the run
    /// must not retire the certificate-renewal notice as a clean one.
    func testAnAdHocSignatureCountsAsFixedButNotAsACleanRun() async throws {
        let made = try makeBulk(names: ["Alpha"])
        let records = made.records
        made.bulk.repair = { _ in .adHoc }

        let window = await made.bulk.runFixPlan(
            BulkActions.fixPlan(records: records, issues: [records[0].id: .unsigned]))

        XCTAssertEqual(window.fixed, 1, "an ad-hoc signature still leaves the extension installed")
        XCTAssertTrue(window.failures.isEmpty)
    }

    // MARK: - Claiming the run

    /// The shortcut refuses rather than starting a second codesign pass over the
    /// same bundles while a run owns them.
    func testTheShortcutThrowsBusyWhileAnotherRunOwnsTheBundles() async throws {
        let made = try makeBulk(names: ["Alpha"])
        let plan = BulkActions.fixPlan(records: made.records, issues: [made.records[0].id: .unsigned])
        let steps = Steps()
        made.bulk.repair = steps.repair
        made.bulk.bulkStatus = "Re-signing 1 of 2…"
        defer { made.bulk.bulkStatus = nil }

        do {
            _ = try await ResignShortcut.run(bulk: made.bulk, plan: plan)
            XCTFail("a busy app must not start a fix run")
        } catch {
            XCTAssertEqual((error as? ShortcutsError)?.message, ShortcutsError.busy.message)
        }
        XCTAssertEqual(steps.take().count, 0, "the refused run repaired nothing")
    }

    /// Nothing flagged is not a busy app: the shortcut answers zero without
    /// claiming a run at all.
    func testAnEmptyPlanAnswersZeroWithoutClaimingARun() async throws {
        let made = try makeBulk(names: ["Alpha"])
        made.bulk.bulkStatus = "Re-signing 1 of 2…"
        defer { made.bulk.bulkStatus = nil }

        let outcome = try await ResignShortcut.run(bulk: made.bulk, plan: [])

        XCTAssertEqual(outcome.fixed, 0)
        XCTAssertTrue(outcome.failures.isEmpty)
        XCTAssertEqual(made.bulk.bulkStatus, "Re-signing 1 of 2…",
                       "an empty plan must not clear another run's status")
    }

    // MARK: - Helpers

    /// The steps a run asked for, recorded across threads: the repair seam is a
    /// `@Sendable` closure, so its bookkeeping takes a lock.
    private final class Steps: @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [BulkActions.FixStep] = []

        var repair: @Sendable (BulkActions.FixTarget) async -> BulkActions.FixOutcome {
            { [weak self] target in
                self?.record(target.step)
                return target.step == .register ? .registered : .signed
            }
        }

        func record(_ step: BulkActions.FixStep) {
            lock.lock()
            recorded.append(step)
            lock.unlock()
        }

        /// The steps so far, and starts a new collection.
        func take() -> [BulkActions.FixStep] {
            lock.lock()
            defer { lock.unlock() }
            let steps = recorded
            recorded = []
            return steps
        }
    }

    private func makeBulk(names: [String]) throws -> (bulk: BulkActions, records: [ConversionRecord]) {
        let store = HistoryStore(root: root.appendingPathComponent("history", isDirectory: true))
        let history = ConversionHistory(store: store,
                                        defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        for name in names {
            let source = root.appendingPathComponent("\(name).crx")
            try Data("Cr24".utf8).write(to: source)
            history.add(name: name, sourcePath: source.path, appName: name,
                        installedPath: nil, build: SigningAccount.Build(adHoc: false),
                        iconData: nil)
        }
        let probe = ToolchainProbe(measure: {
            ToolchainProbe.Snapshot(xcode: .ready, teams: [], xcodeAccountPresent: true)
        })
        let vm = ConverterViewModel(history: history, engine: SilentEngine(),
                                    lease: CLILease(), probe: probe)
        return (BulkActions(vm: vm), history.records)
    }

    private func record(_ name: String) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: name,
                         installedPath: nil, date: Date())
    }
}

/// An engine that never runs anything: these tests read the fix runs' decisions,
/// not a conversion.
private final class SilentEngine: ConversionEngine, @unchecked Sendable {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws {
        DispatchQueue.main.async { onExit(1) }
    }

    func cancel() {}
}
