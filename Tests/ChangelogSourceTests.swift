import XCTest
@testable import Vibeduck

/// Pins which bundled changelog file each app mode and language reads, and the
/// order of fallbacks when a more specific file is missing.
final class ChangelogSourceTests: XCTestCase {
    func testAgentVietnameseReadsAgentThenStandardNotes() {
        XCTAssertEqual(ChangelogSource.resourceName(mode: .agent, vietnamese: true),
                       ["CHANGELOG.agent.vi", "CHANGELOG.vi", "CHANGELOG"])
    }

    func testAgentEnglishReadsAgentThenEnglishStandard() {
        XCTAssertEqual(ChangelogSource.resourceName(mode: .agent, vietnamese: false),
                       ["CHANGELOG.agent", "CHANGELOG"])
    }

    func testStandardVietnameseReadsStandardVietnameseThenEnglish() {
        XCTAssertEqual(ChangelogSource.resourceName(mode: .standard, vietnamese: true),
                       ["CHANGELOG.vi", "CHANGELOG"])
    }

    func testStandardEnglishReadsOnlyEnglishStandard() {
        XCTAssertEqual(ChangelogSource.resourceName(mode: .standard, vietnamese: false),
                       ["CHANGELOG"])
    }

    func testEveryCandidateListEndsWithEnglishStandardNotes() {
        for mode in [AppMode.standard, .agent] {
            for vietnamese in [false, true] {
                XCTAssertEqual(
                    ChangelogSource.resourceName(mode: mode, vietnamese: vietnamese).last,
                    "CHANGELOG",
                    "mode \(mode) vietnamese \(vietnamese) must fall back to the English standard notes")
            }
        }
    }
}
