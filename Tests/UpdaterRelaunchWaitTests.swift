import XCTest
@testable import Vibeduck

/// Covers the wait a postponed update relaunch does while a conversion runs. The
/// wait is bounded, so a run that never ends cannot keep the poll alive for the life
/// of the app, and the update is left to install when the app quits.
final class UpdaterRelaunchWaitTests: XCTestCase {
    /// Nothing is running, so the relaunch goes ahead at once.
    func testAnIdleAppDoesNotWait() {
        let now = Date()

        XCTAssertFalse(Updater.keepsWaiting(busy: false, now: now,
                                            deadline: now.addingTimeInterval(60)))
    }

    /// A conversion is running and the deadline is still ahead, so the relaunch waits.
    func testABusyAppKeepsWaitingBeforeTheDeadline() {
        let now = Date()

        XCTAssertTrue(Updater.keepsWaiting(busy: true, now: now,
                                           deadline: now.addingTimeInterval(60)))
    }

    /// The deadline is what ends the wait, so a conversion that never finishes cannot
    /// keep the poll running forever.
    func testTheWaitStopsAtTheDeadline() {
        let deadline = Date()

        XCTAssertFalse(Updater.keepsWaiting(busy: true, now: deadline, deadline: deadline))
        XCTAssertFalse(Updater.keepsWaiting(busy: true, now: deadline.addingTimeInterval(1),
                                            deadline: deadline))
    }

    /// The wait is long enough for a slow build and short enough to be a wait rather
    /// than a hang.
    func testTheWaitIsBoundedAndPollsEveryTwoSeconds() {
        XCTAssertEqual(Updater.relaunchPollInterval, 2)
        XCTAssertGreaterThan(Updater.relaunchWaitLimit, 0)
        XCTAssertLessThanOrEqual(Updater.relaunchWaitLimit, 60 * 60)
    }
}
