import XCTest
@testable import Vibeduck

/// What the Dock icon reports for a running batch. The rule is pure so the icon
/// and the window can never tell different stories: the badge counts what the
/// panel counts, and nothing shows once the batch is over.
final class DockProgressTests: XCTestCase {
    func testNothingShowsBeforeABatchStarts() {
        XCTAssertNil(DockTileState.state(isRunning: false, finished: 0, total: 0))
        XCTAssertNil(DockTileState.state(isRunning: false, finished: 2, total: 3))
    }

    /// A batch with no rows is a batch that has not started; a zero total would
    /// divide by zero on the way to the bar.
    func testNothingShowsForAnEmptyBatch() {
        XCTAssertNil(DockTileState.state(isRunning: true, finished: 0, total: 0))
    }

    func testTheFractionIsTheBatchsProgress() {
        let state = DockTileState.state(isRunning: true, finished: 1, total: 4)
        XCTAssertEqual(state?.fraction ?? -1, 0.25, accuracy: 0.0001)
        XCTAssertEqual(state?.badge, "1/4")
    }

    func testAFinishedBatchFillsTheBar() {
        let state = DockTileState.state(isRunning: true, finished: 3, total: 3)
        XCTAssertEqual(state?.fraction ?? -1, 1, accuracy: 0.0001)
        XCTAssertEqual(state?.badge, "3/3")
    }

    /// The queue can report a finished item before the list it counts is updated,
    /// so the count is held inside the batch rather than drawn past the end.
    func testACountPastTheEndIsHeldAtTheEnd() {
        let state = DockTileState.state(isRunning: true, finished: 5, total: 3)
        XCTAssertEqual(state?.fraction ?? -1, 1, accuracy: 0.0001)
        XCTAssertEqual(state?.badge, "3/3")
    }

    func testANegativeCountIsHeldAtTheStart() {
        let state = DockTileState.state(isRunning: true, finished: -2, total: 3)
        XCTAssertEqual(state?.fraction ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(state?.badge, "0/3")
    }
}
