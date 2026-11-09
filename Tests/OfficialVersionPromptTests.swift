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
    /// Another row, so a second ask can be told apart.
    private let adBlock = "gighmmpiobklfepjocnamgkkbiglidom"
    /// A syntactically valid Chrome id with no row.
    private let unknownId = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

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

    // MARK: - The local Convert button's gate

    /// A fresh instance per local test: the asked-set is per session, and the
    /// shared singleton's asked-set is the real app's, not a fixture.
    private func localAsk(prompt: OfficialVersionPrompt, chromeId: String?,
                           file: StaticString = #filePath, line: UInt = #line) -> (asked: Bool, converted: Bool) {
        var converted = false
        prompt.checkBeforeLocalConvert(chromeId: chromeId) { converted = true }
        let asked = prompt.question != nil
        if asked {
            XCTAssertFalse(converted, "a question means the conversion is still waiting", file: file, line: line)
        } else {
            XCTAssertTrue(converted, "without a question the conversion runs at once", file: file, line: line)
        }
        return (asked, converted)
    }

    func testLocalUnknownChromeIdConvertsStraightAway() {
        let prompt = OfficialVersionPrompt()
        let result = localAsk(prompt: prompt, chromeId: unknownId)
        XCTAssertFalse(result.asked)
        XCTAssertTrue(result.converted)
        XCTAssertNil(prompt.question)
    }

    func testLocalNilChromeIdConvertsStraightAway() {
        let prompt = OfficialVersionPrompt()
        let result = localAsk(prompt: prompt, chromeId: nil)
        XCTAssertFalse(result.asked)
        XCTAssertTrue(result.converted)
        XCTAssertNil(prompt.question)
    }

    func testLocalKnownChromeIdAsksBeforeConverting() {
        let prompt = OfficialVersionPrompt()
        let first = localAsk(prompt: prompt, chromeId: officialId)
        XCTAssertTrue(first.asked)
        XCTAssertFalse(first.converted)
        // Answering "convert anyway" is what carries the flow forward.
        prompt.question?.convert()
        // The sheet's close drops the question; the conversion already ran.
        prompt.question = nil
    }

    func testLocalAnsweredExtensionConvertsWithoutAskingAgain() {
        let prompt = OfficialVersionPrompt()
        _ = localAsk(prompt: prompt, chromeId: officialId)
        prompt.question?.convert()
        prompt.question = nil
        let second = localAsk(prompt: prompt, chromeId: officialId)
        XCTAssertFalse(second.asked)
        XCTAssertTrue(second.converted)
    }

    func testLocalAnotherExtensionStillAsks() {
        let prompt = OfficialVersionPrompt()
        _ = localAsk(prompt: prompt, chromeId: officialId)
        prompt.question?.convert()
        prompt.question = nil
        let second = localAsk(prompt: prompt, chromeId: adBlock)
        XCTAssertTrue(second.asked)
        XCTAssertFalse(second.converted)
    }

    func testLocalPendingQuestionSwallowsSecondClick() {
        let prompt = OfficialVersionPrompt()
        _ = localAsk(prompt: prompt, chromeId: officialId)
        let before = prompt.question?.id
        // A click while an ask is up neither converts nor replaces it.
        let second = localAsk(prompt: prompt, chromeId: adBlock)
        XCTAssertFalse(second.converted)
        XCTAssertEqual(prompt.question?.id, before)
        // Tidiness: retire the ask so the deadline task has nothing to find.
        prompt.question = nil
    }
}
