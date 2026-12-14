import XCTest
@testable import Vibeduck

/// Pins the batch supervisor: which duck stands at the top of the queue for each
/// state the batch can be in, and which prop it carries in each app mode. The two
/// batch surfaces — the running grid and the finished panel — read this one rule,
/// so a change here changes both, and a change that makes them disagree cannot
/// compile past this file.
final class QueueSupervisorStageTests: XCTestCase {

    // MARK: - Working

    /// While the batch runs the supervisor hauls, and neither a delivered item nor
    /// a failed one moves it: the queue carries on either way.
    func testARunningBatchPutsTheSupervisorToWork() {
        XCTAssertEqual(QueueSupervisor.state(isRunning: true, itemCount: 3,
                                             doneCount: 0, failedCount: 0), .working)
        XCTAssertEqual(QueueSupervisor.state(isRunning: true, itemCount: 3,
                                             doneCount: 1, failedCount: 0), .working)
        XCTAssertEqual(QueueSupervisor.state(isRunning: true, itemCount: 3,
                                             doneCount: 1, failedCount: 1), .working)
    }

    // MARK: - Landed

    /// Every item delivered is the one case that celebrates, and it is the only
    /// case the panel shows a hop for.
    func testABatchThatDeliveredEverythingCelebrates() {
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 2,
                                             doneCount: 2, failedCount: 0), .success)
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 1,
                                             doneCount: 1, failedCount: 0), .success)
    }

    // MARK: - Failed

    /// A batch that ended holding at least one failure folds, whatever else it
    /// delivered or skipped.
    func testAStoppedBatchHoldingAFailureFolds() {
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 3,
                                             doneCount: 2, failedCount: 1), .fail)
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 3,
                                             doneCount: 1, failedCount: 1), .fail)
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 2,
                                             doneCount: 0, failedCount: 2), .fail)
    }

    // MARK: - Standing by

    /// A batch that ended without a verdict — cancelled mid-run, or still waiting
    /// on the signing answer — has the supervisor watching the room.
    func testABatchThatEndedWithoutAVerdictStandsBy() {
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 3,
                                             doneCount: 1, failedCount: 0), .idle)
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 3,
                                             doneCount: 0, failedCount: 0), .idle)
    }

    // MARK: - Empty

    /// No items left is a dismissed batch: the depot is empty and the supervisor
    /// sleeps. An empty list never celebrates, because there is nothing to deliver.
    func testAnEmptiedBatchPutsTheSupervisorToSleep() {
        XCTAssertEqual(QueueSupervisor.state(isRunning: false, itemCount: 0,
                                             doneCount: 0, failedCount: 0), .sleeping)
    }

    /// The order of the rules: a live batch outranks an empty list, because the
    /// list can only empty once the batch is dismissed and no longer running.
    func testALiveBatchOutranksAnEmptyList() {
        XCTAssertEqual(QueueSupervisor.state(isRunning: true, itemCount: 0,
                                             doneCount: 0, failedCount: 0), .working)
    }

    // MARK: - Prop

    /// Working hauls the mode's own cargo: the agent's crate, the standard mode's
    /// turning gear. Every settled pose keeps the prop its state asks for.
    func testTheWorkingSupervisorCarriesTheModeCargo() {
        XCTAssertEqual(QueueSupervisor.prop(.working, agent: true), .crate)
        XCTAssertEqual(QueueSupervisor.prop(.working, agent: false), .gear)

        XCTAssertEqual(QueueSupervisor.prop(.idle, agent: true), .none)
        XCTAssertEqual(QueueSupervisor.prop(.success, agent: true), .none)
        XCTAssertEqual(QueueSupervisor.prop(.fail, agent: false), .badgeAlert)
        XCTAssertEqual(QueueSupervisor.prop(.sleeping, agent: false), .zzz)
    }

    // MARK: - Scale

    /// The supervisor is the same size at the top of both surfaces.
    func testTheSupervisorKeepsOneSizeOnBothSurfaces() {
        XCTAssertEqual(QueueSupervisor.size, 40)
    }

    /// A busy row's duck is the crouched pose, held still: the batch shows one of
    /// these at a time and the row already moves on its own.
    func testABusyRowShowsTheCrouchedDuckAtRowScale() {
        XCTAssertEqual(BusyMark.state, .sneaking)
        XCTAssertEqual(BusyMark.size, 18)
    }
}
