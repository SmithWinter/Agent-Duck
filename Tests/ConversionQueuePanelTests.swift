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

    // MARK: - Whether the batch takes the window's action column

    /// A running batch keeps the column whatever the single-run card is doing: its
    /// surfaces are how the batch shows at all.
    func testColumnGoesToTheBatchWhileItRuns() {
        XCTAssertTrue(ConversionQueue.panelTakesColumn(isPanelVisible: true, isRunning: true,
                                                       needsXcode: false, phase: .checking,
                                                       inputPicked: true, storeDownloading: true))
    }

    /// The Xcode gate a batch stopped at stays: its rows carry Retry Failed.
    func testColumnGoesToTheBatchAtTheXcodeGate() {
        XCTAssertTrue(ConversionQueue.panelTakesColumn(isPanelVisible: true, isRunning: false,
                                                       needsXcode: true, phase: .failed,
                                                       inputPicked: true, storeDownloading: false))
    }

    /// A finished batch keeps the column once the run is over and nothing else is on
    /// the card.
    func testColumnStaysWithAFinishedBatch() {
        XCTAssertTrue(ConversionQueue.panelTakesColumn(isPanelVisible: true, isRunning: false,
                                                       needsXcode: false, phase: .idle,
                                                       inputPicked: false, storeDownloading: false))
    }

    /// A single run of the user's own takes the column back: a picked input, a run
    /// under way, or a store download must never be hidden behind the finished rows.
    func testColumnGivesWayToASingleRun() {
        for (phase, picked, downloading) in [(ConvertPhase.idle, true, false),
                                             (.checking, false, false),
                                             (.extracting, false, false),
                                             (.done, false, false),
                                             (.failed, false, false),
                                             (.idle, false, true)] {
            XCTAssertFalse(ConversionQueue.panelTakesColumn(isPanelVisible: true, isRunning: false,
                                                            needsXcode: false, phase: phase,
                                                            inputPicked: picked,
                                                            storeDownloading: downloading),
                           "phase \(phase), picked \(picked), downloading \(downloading) must not keep the column")
        }
    }

    /// The rule only ever hands out a column the queue says holds a batch.
    func testColumnIsNeverTakenWithoutABatch() {
        for running in [false, true] {
            for phase in ConvertPhase.allCases {
                XCTAssertFalse(ConversionQueue.panelTakesColumn(isPanelVisible: false, isRunning: running,
                                                                needsXcode: false, phase: phase,
                                                                inputPicked: false,
                                                                storeDownloading: false))
            }
        }
    }

    /// The celebration burst is for a fully delivered batch: every item done, none
    /// failed, and the run over. A partial batch, a running batch, or no batch at
    /// all must not fire it.
    func testCelebrationNeedsEveryItemDelivered() {
        XCTAssertTrue(ConversionQueue.celebrates(isRunning: false, itemCount: 3, doneCount: 3))
        XCTAssertFalse(ConversionQueue.celebrates(isRunning: false, itemCount: 3, doneCount: 2),
                       "one failure or skip means no burst")
        XCTAssertFalse(ConversionQueue.celebrates(isRunning: true, itemCount: 3, doneCount: 3),
                       "a running batch has not finished yet")
        XCTAssertFalse(ConversionQueue.celebrates(isRunning: false, itemCount: 0, doneCount: 0),
                       "an empty queue is not a delivered batch")
    }
}
