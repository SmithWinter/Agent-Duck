import XCTest
@testable import Vibeduck

/// Covers the retry Sparkle's installer needs when the app does not quit for an
/// install. Sparkle waits for the process to end before installing, so a quit that
/// was declined must be re-sent — but bounded, so a quit the user keeps declining
/// cannot loop forever, and the log must then say the update installs on quit.
final class UpdaterTerminationRetryTests: XCTestCase {
    /// Every attempt below the budget may re-send the quit.
    func testAttemptsBelowTheBudgetRetry() {
        XCTAssertTrue(UpdaterUserDriver.shouldRetryTermination(attempt: 0, maxAttempts: 3))
        XCTAssertTrue(UpdaterUserDriver.shouldRetryTermination(attempt: 1, maxAttempts: 3))
        XCTAssertTrue(UpdaterUserDriver.shouldRetryTermination(attempt: 2, maxAttempts: 3))
    }

    /// The budget is what stops the loop: at and past it, no more re-sends.
    func testTheBudgetStopsTheRetries() {
        XCTAssertFalse(UpdaterUserDriver.shouldRetryTermination(attempt: 3, maxAttempts: 3))
        XCTAssertFalse(UpdaterUserDriver.shouldRetryTermination(attempt: 4, maxAttempts: 3))
        XCTAssertFalse(UpdaterUserDriver.shouldRetryTermination(attempt: 1, maxAttempts: 0))
    }

    /// The retry budget is small enough that a declined quit surfaces as
    /// "installs on quit" within a minute, not as a silent hang.
    func testTheBudgetIsBoundedAndTheDelayIsShort() {
        XCTAssertGreaterThan(UpdaterUserDriver.maxTerminationRetries, 0)
        XCTAssertLessThanOrEqual(UpdaterUserDriver.maxTerminationRetries, 5)
        XCTAssertGreaterThan(UpdaterUserDriver.terminationRetryDelay, 0)
        XCTAssertLessThanOrEqual(UpdaterUserDriver.terminationRetryDelay * Double(UpdaterUserDriver.maxTerminationRetries), 60)
    }
}
