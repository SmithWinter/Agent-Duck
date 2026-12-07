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

    /// The budget must survive repeated reports of the same install: Sparkle
    /// 2.10.1 fires `showInstallingUpdate` once per install, but a count kept
    /// per callback would restart itself if a future Sparkle re-resolve
    /// reported again per re-sent quit. Drive the budget through ten reports
    /// to pin that it belongs to the install, not the callback.
    func testReportAfterEachResentQuitKeepsTheBudgetBounded() {
        var budget = UpdaterUserDriver.TerminationRetryBudget(maxAttempts: 3)
        var announces = 0
        var resends = 0
        var gaveUpLines = 0
        // Ten reports of the same install; the driver spends one attempt per report.
        for _ in 0..<10 {
            if budget.isFirstReport { announces += 1 }
            switch budget.takeAttempt() {
            case .resend: resends += 1
            case .spentNow: gaveUpLines += 1
            case .alreadySpent: break
            }
        }
        XCTAssertEqual(announces, 1, "only the first report may announce the retry")
        XCTAssertEqual(resends, 3, "no more quit re-sends than the budget allows")
        XCTAssertEqual(gaveUpLines, 1, "the installs-on-quit line is logged once")
    }

    /// The report that opens a chain is the only one that may announce why the
    /// quit is being re-sent: any later report of the same install stays quiet.
    func testOnlyTheFirstReportAnnouncesTheRetry() {
        var budget = UpdaterUserDriver.TerminationRetryBudget(maxAttempts: 3)
        XCTAssertTrue(budget.isFirstReport)
        XCTAssertEqual(budget.takeAttempt(), .resend)
        XCTAssertFalse(budget.isFirstReport)
    }

    /// A new install starts its own budget: the previous install's spent one must
    /// not leave the retry disabled for the next update in the same session.
    func testANewInstallGetsItsOwnBudget() {
        var budget = UpdaterUserDriver.TerminationRetryBudget(maxAttempts: 1)
        XCTAssertEqual(budget.takeAttempt(), .resend)
        XCTAssertEqual(budget.takeAttempt(), .spentNow)
        XCTAssertEqual(budget.takeAttempt(), .alreadySpent)

        budget.reset()
        XCTAssertTrue(budget.isFirstReport)
        XCTAssertEqual(budget.takeAttempt(), .resend)
        XCTAssertEqual(budget.attempts, 1)
    }
}
