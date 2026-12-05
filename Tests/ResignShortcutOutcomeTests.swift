import XCTest
@testable import Vibeduck

/// The spoken result of the re-sign shortcut: it must lead with the fixed count and
/// then name each record that failed with its error, so the intent path surfaces
/// per-record failures instead of only a number. `ResignShortcut.summary` is pure,
/// so these pin the wording without a running app.
final class ResignShortcutOutcomeTests: XCTestCase {
    private struct StubError: LocalizedError {
        let errorDescription: String?
    }

    func testSummaryLeadsWithTheFixedCount() {
        let text = ResignShortcut.summary(fixed: 3, failures: [])
        XCTAssertTrue(text.contains("3"), "the fixed count is missing: \(text)")
        XCTAssertFalse(text.contains("failed"), "no failures, no failure clause: \(text)")
    }

    func testSummaryNamesEachFailureWithItsError() {
        let failures: [(name: String, error: Error)] = [
            ("OneTab", StubError(errorDescription: "not registered")),
            ("ZaDark Pro", StubError(errorDescription: "disk full")),
        ]
        let text = ResignShortcut.summary(fixed: 1, failures: failures)
        XCTAssertTrue(text.contains("OneTab"), text)
        XCTAssertTrue(text.contains("not registered"), text)
        XCTAssertTrue(text.contains("ZaDark Pro"), text)
        XCTAssertTrue(text.contains("disk full"), text)
        XCTAssertTrue(text.contains("1"), "the fixed count still comes first: \(text)")
    }

    func testSummarySaysSoWhenNothingNeededFixing() {
        let text = ResignShortcut.summary(fixed: 0, failures: [])
        XCTAssertFalse(text.contains("Fixed"), "a zero fixed count is not a claim: \(text)")
        XCTAssertFalse(text.isEmpty)
    }

    func testOutcomeBuildsItsSummaryFromItsParts() {
        let outcome = ResignShortcut.Outcome(fixed: 2, failures: [("OneTab", StubError(errorDescription: "nope"))])
        XCTAssertEqual(outcome.summary,
                       ResignShortcut.summary(fixed: 2, failures: [("OneTab", StubError(errorDescription: "nope"))]))
        XCTAssertTrue(outcome.summary.contains("OneTab"))
    }
}
