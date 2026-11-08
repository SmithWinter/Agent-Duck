import XCTest
@testable import Vibeduck

/// The official-version question must never stay set when no sheet shows it: a set
/// question blocks every pick, drop and store install until relaunch. These tests drive
/// the drop decision directly. The host app's own main window may show a question, so a
/// test never waits on the sheet to appear or stay away.
@MainActor
final class OfficialVersionPromptTests: XCTestCase {
    /// A Chrome id with a row in the official-version table.
    private let officialId = "aeblfdkhhhdcdjpifhhbdiojplfjncoa"

    override func tearDown() {
        OfficialVersionPrompt.shared.question = nil
    }

    func testQuestionNeverShownIsDroppedWithoutConverting() throws {
        var converted = false
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: officialId) { converted = true }
        let question = try XCTUnwrap(OfficialVersionPrompt.shared.question)

        XCTAssertTrue(OfficialVersionPrompt.shared.dropIfUnshown(question.id))

        XCTAssertNil(OfficialVersionPrompt.shared.question, "an unshown question kept the window blocked")
        XCTAssertFalse(converted, "an install converted without its question being answered")
    }

    func testQuestionThatIsShownIsKept() throws {
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: officialId) {}
        let question = try XCTUnwrap(OfficialVersionPrompt.shared.question)
        OfficialVersionPrompt.shared.questionPresented(question.id)

        XCTAssertFalse(OfficialVersionPrompt.shared.dropIfUnshown(question.id))
        XCTAssertEqual(OfficialVersionPrompt.shared.question?.id, question.id,
                       "a question that was shown was dropped anyway")
    }

    func testAnOlderQuestionCannotDropTheCurrentOne() throws {
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: officialId) {}
        let current = try XCTUnwrap(OfficialVersionPrompt.shared.question)

        XCTAssertFalse(OfficialVersionPrompt.shared.dropIfUnshown(UUID()))
        XCTAssertEqual(OfficialVersionPrompt.shared.question?.id, current.id)
    }

    func testInstallWithNoOfficialVersionConvertsAtOnce() {
        var converted = false
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: "abcdefghijklmnopabcdefghijklmnop") {
            converted = true
        }
        XCTAssertTrue(converted)
        XCTAssertNil(OfficialVersionPrompt.shared.question)
    }
}
