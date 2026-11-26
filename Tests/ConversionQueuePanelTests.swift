import XCTest
@testable import Vibeduck

/// The inline batch panel's visibility. The panel is not a sheet anyone opens: it is
/// derived from the batch's own state, so it shows while a batch runs and stays with
/// the batch's rows once it ends, until it is dismissed. `ConversionQueueFlowTests`
/// covers the same rule across a real batch; this file pins the rule itself.
@MainActor
final class ConversionQueuePanelTests: XCTestCase {
    func testPanelIsHiddenBeforeAnyBatch() {
        let queue = ConversionQueue()

        XCTAssertTrue(queue.items.isEmpty)
        XCTAssertFalse(queue.isRunning)
        XCTAssertFalse(queue.isPanelVisible)
    }

    func testPanelShowsWhileTheBatchRuns() {
        // The rows are filled in as the batch runs, so the running flag alone has to
        // keep the panel up.
        XCTAssertTrue(ConversionQueue.panelVisible(isRunning: true, itemCount: 0))
        XCTAssertTrue(ConversionQueue.panelVisible(isRunning: true, itemCount: 2))
    }

    func testPanelKeepsTheRowsOfAFinishedBatch() {
        // Dismissing is the user's decision, not the end of the batch: the results
        // stay readable afterwards.
        XCTAssertTrue(ConversionQueue.panelVisible(isRunning: false, itemCount: 1))
        XCTAssertTrue(ConversionQueue.panelVisible(isRunning: false, itemCount: 3))
    }

    func testPanelIsHiddenOnceTheBatchIsDismissed() {
        let queue = ConversionQueue()

        queue.dismiss()

        XCTAssertTrue(queue.items.isEmpty)
        XCTAssertFalse(queue.isPanelVisible)
        XCTAssertFalse(ConversionQueue.panelVisible(isRunning: false, itemCount: 0))
    }

    /// The view reads `isPanelVisible`, which must stay the rule and not a second
    /// source of truth about whether a batch is on screen.
    func testQueuePanelStateFollowsTheRule() {
        let queue = ConversionQueue()

        XCTAssertEqual(queue.isPanelVisible,
                       ConversionQueue.panelVisible(isRunning: queue.isRunning,
                                                    itemCount: queue.items.count))
    }
}
