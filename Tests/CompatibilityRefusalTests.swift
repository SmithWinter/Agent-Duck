import XCTest
@testable import Vibeduck

/// Reading the engine's refusal back out of a conversion log, and the analyzer
/// report that feeds the same verdict. A wrong verdict tells a user an extension
/// will not work, so only a real refusal may produce one.
final class CompatibilityRefusalTests: XCTestCase {
    private let refusalLine = "✗ 2 blocking error(s). Refusing to convert."

    func testRefusalListsEachBlockingErrorWithItsCategory() throws {
        let lines = [
            "$ vibeduck-engine /Downloads/Ext.crx --install",
            "ERROR (2):",
            "  • [icons] manifest.json",
            "    Icon 48.png is missing",
            "  • [webrequest] b.js",
            "    chrome.webRequest.onBeforeRequest",
            refusalLine,
        ]
        let refused = try XCTUnwrap(CompatibilityCheck.refusal(inLog: lines))
        XCTAssertEqual(refused, [
            BlockingError(category: "icons", message: "Icon 48.png is missing"),
            BlockingError(category: "webrequest", message: "chrome.webRequest.onBeforeRequest"),
        ])
    }

    func testAutoFixedErrorsDoNotCountAsBlocking() throws {
        let lines = [
            "ERROR (2):",
            "  • [api] a.js:3 [auto-fixed]",
            "    tabs.executeScript rewritten",
            "  • [icons] manifest.json",
            "    Icon missing",
            refusalLine,
        ]
        let refused = try XCTUnwrap(CompatibilityCheck.refusal(inLog: lines))
        XCTAssertEqual(refused.map(\.category), ["icons"])
    }

    func testErrorBlockWithoutTheRefusalLineIsNotARefusal() {
        let lines = [
            "$ vibeduck-engine /Downloads/Ext.crx --install",
            "ERROR (1):",
            "  • [icons] manifest.json",
            "    Icon missing",
            "Installed → /Applications/Ext.app",
        ]
        XCTAssertNil(CompatibilityCheck.refusal(inLog: lines))
    }

    func testOnlyTheLatestRunCounts() throws {
        let lines = [
            "$ vibeduck-engine /old.crx --install",
            "ERROR (1):",
            "  • [api] old.js",
            "    old message",
            refusalLine,
            "$ vibeduck-engine /new.crx --install",
            "ERROR (1):",
            "  • [icons] manifest.json",
            "    new message",
            refusalLine,
        ]
        let refused = try XCTUnwrap(CompatibilityCheck.refusal(inLog: lines))
        XCTAssertEqual(refused, [BlockingError(category: "icons", message: "new message")])
    }

    func testRefusalFromAnEarlierRunDoesNotLeakIntoALaterOne() {
        let lines = [
            "$ vibeduck-engine /old.crx --install",
            "ERROR (1):",
            "  • [icons] manifest.json",
            "    Icon missing",
            refusalLine,
            "$ vibeduck-engine /new.crx --install",
            "Extracting /new.crx",
        ]
        XCTAssertNil(CompatibilityCheck.refusal(inLog: lines))
    }

    func testBulletsOutsideTheErrorSectionAreIgnored() throws {
        let lines = [
            "WARN (1):",
            "  • [style] site.css",
            "    unused selector",
            "ERROR (1):",
            "  • [icons] manifest.json",
            "    Icon missing",
            refusalLine,
        ]
        let refused = try XCTUnwrap(CompatibilityCheck.refusal(inLog: lines))
        XCTAssertEqual(refused.map(\.category), ["icons"])
    }

    func testEmptyLogIsNotARefusal() {
        XCTAssertNil(CompatibilityCheck.refusal(inLog: []))
    }

    func testContentBlockerAloneGivesNoVerdict() throws {
        let lines = [
            "ERROR (1):",
            "  • [content-blocker] rules.json",
            "    webRequest blocking",
            refusalLine,
        ]
        let refused = try XCTUnwrap(CompatibilityCheck.refusal(inLog: lines))
        XCTAssertTrue(refused.allSatisfy(\.isContentBlocker))
        XCTAssertNil(CompatibilityVerdict(blockingErrors: refused))
        XCTAssertNil(CompatibilityCheck.verdict(fromLog: lines))
    }

    func testBrokenExtensionGivesAVerdictWithTheAnalyzersWording() throws {
        let lines = [
            "ERROR (2):",
            "  • [content-blocker] rules.json",
            "    webRequest blocking",
            "  • [icons] manifest.json",
            "    Icon 48.png is missing",
            refusalLine,
        ]
        let verdict = try XCTUnwrap(CompatibilityCheck.verdict(fromLog: lines))
        XCTAssertEqual(verdict.details, ["Icon 48.png is missing"])
    }

}
