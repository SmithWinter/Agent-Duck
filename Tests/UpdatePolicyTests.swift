import Foundation
import XCTest
@testable import Vibeduck

/// Covers the two scheduling decisions behind Chrome Web Store auto-update. Both
/// are pure, so these tests are the whole contract: dates and versions in,
/// booleans out.
final class UpdatePolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - versionChanged

    func testANewerStoreVersionCountsAsChanged() {
        XCTAssertTrue(UpdatePolicy.versionChanged(stored: "2.0.9", latest: "2.0.10"))
    }

    func testTheSameVersionDoesNotCountAsChanged() {
        XCTAssertFalse(UpdatePolicy.versionChanged(stored: "2.0.10", latest: "2.0.10"))
    }

    /// A record written before the store version was kept has no stored value, so
    /// whatever is live now is adopted rather than treated as unchanged.
    func testAMissingStoredVersionCountsAsChanged() {
        XCTAssertTrue(UpdatePolicy.versionChanged(stored: nil, latest: "2.0.10"))
    }

    /// The comparison is string inequality, not semver: a publisher's scheme may not
    /// parse, and store versions only move forward.
    func testTheComparisonIsExactStringInequality() {
        XCTAssertTrue(UpdatePolicy.versionChanged(stored: "1.0", latest: "1.0.0"))
        XCTAssertTrue(UpdatePolicy.versionChanged(stored: "2.0.10-beta", latest: "2.0.10"))
    }

    // MARK: - dueForUpdateCheck

    func testARecordThatWasNeverCheckedIsDue() {
        XCTAssertTrue(UpdatePolicy.dueForUpdateCheck(lastCheck: nil, now: now))
    }

    func testARecordCheckedJustNowIsNotDue() {
        XCTAssertFalse(UpdatePolicy.dueForUpdateCheck(lastCheck: now, now: now))
    }

    func testARecordCheckedAYearAgoIsDue() {
        let lastYear = now.addingTimeInterval(-365 * 24 * 3600)
        XCTAssertTrue(UpdatePolicy.dueForUpdateCheck(lastCheck: lastYear, now: now))
    }

    /// The boundary is inclusive: exactly one gap old is due, one second short is not.
    func testTheGapBoundaryIsInclusive() {
        let exactly = now.addingTimeInterval(-UpdatePolicy.weeklyGap)
        let justShort = now.addingTimeInterval(-UpdatePolicy.weeklyGap + 1)

        XCTAssertTrue(UpdatePolicy.dueForUpdateCheck(lastCheck: exactly, now: now))
        XCTAssertFalse(UpdatePolicy.dueForUpdateCheck(lastCheck: justShort, now: now))
    }

    func testTheGapIsAWeek() {
        XCTAssertEqual(UpdatePolicy.weeklyGap, 7 * 24 * 3600)
    }

    /// A clock that moved backwards must not make a record due; the interval is
    /// negative, which is below the gap.
    func testACheckStampedInTheFutureIsNotDue() {
        let future = now.addingTimeInterval(3600)
        XCTAssertFalse(UpdatePolicy.dueForUpdateCheck(lastCheck: future, now: now))
    }
}
