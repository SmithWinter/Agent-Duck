import XCTest
@testable import Vibeduck

/// Which surface the main window gives the action column to while a batch is around.
/// A running batch shows the grid of cards, so the whole batch is readable while it
/// works; a finished batch keeps the row panel, where the results and the closing
/// actions are. Both rules are pure, so they are pinned without a batch here;
/// `ConversionQueueFlowTests` covers them across a real one.
@MainActor
final class WorkspaceGridTests: XCTestCase {
    func testGridIsHiddenBeforeAnyBatch() {
        let queue = ConversionQueue()

        XCTAssertTrue(queue.items.isEmpty)
        XCTAssertFalse(queue.isRunning)
        XCTAssertFalse(queue.showsWorkspaceGrid)
    }

    func testGridShowsWhileTheBatchRuns() {
        // The batch fills its rows as it runs, but the running flag alone has to keep
        // the cards up.
        XCTAssertTrue(ConversionQueue.workspaceGridVisible(isRunning: true, itemCount: 1))
        XCTAssertTrue(ConversionQueue.workspaceGridVisible(isRunning: true, itemCount: 4))
    }

    func testGridGivesWayToThePanelWhenTheBatchEnds() {
        // The results and the closing actions live in the panel, so a finished batch
        // never keeps the grid up.
        XCTAssertFalse(ConversionQueue.workspaceGridVisible(isRunning: false, itemCount: 1))
        XCTAssertFalse(ConversionQueue.workspaceGridVisible(isRunning: false, itemCount: 3))
    }

    /// A batch that is on its way but holds no rows yet has nothing to draw as a card,
    /// so the grid never takes the column on the strength of the running flag alone.
    func testGridNeverTakesAnEmptyBatch() {
        XCTAssertFalse(ConversionQueue.workspaceGridVisible(isRunning: true, itemCount: 0))
    }

    /// The two rules say different things, and that is the point: the panel's says a
    /// batch is on screen at all, the grid's says it is still running. While the batch
    /// runs both hold and the window draws the cards; once it is over only the panel's
    /// holds, and its rows come back.
    func testTheGridIsTheRunningBatchAndThePanelIsTheFinishedOne() {
        XCTAssertTrue(ConversionQueue.panelVisible(isRunning: true, itemCount: 2))
        XCTAssertTrue(ConversionQueue.workspaceGridVisible(isRunning: true, itemCount: 2))

        XCTAssertTrue(ConversionQueue.panelVisible(isRunning: false, itemCount: 2))
        XCTAssertFalse(ConversionQueue.workspaceGridVisible(isRunning: false, itemCount: 2))

        XCTAssertFalse(ConversionQueue.panelVisible(isRunning: false, itemCount: 0))
        XCTAssertFalse(ConversionQueue.workspaceGridVisible(isRunning: false, itemCount: 0))
    }

    func testQueueGridStateFollowsTheRule() {
        let queue = ConversionQueue()

        XCTAssertEqual(queue.showsWorkspaceGrid,
                       ConversionQueue.workspaceGridVisible(isRunning: queue.isRunning,
                                                            itemCount: queue.items.count))
    }
}
