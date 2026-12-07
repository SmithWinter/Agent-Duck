import XCTest
@testable import Vibeduck

final class SafeNameTests: XCTestCase {
    func testTraversalCollapsesToAPlainComponent() {
        XCTAssertEqual(SafeName.fileName("../../Desktop/Report"), "DesktopReport")
        XCTAssertEqual(SafeName.fileName("/etc/passwd"), "etcpasswd")
        XCTAssertEqual(SafeName.fileName("..."), SafeName.fallback)
    }

    func testResultNeverContainsASeparatorOrLeadingDot() {
        let inputs = ["../x", "./x", ".hidden", "a/b/c", "..\u{0}/x", " . . y"]
        for input in inputs {
            let name = SafeName.fileName(input)
            XCTAssertFalse(name.contains("/"), "separator left in \(input)")
            XCTAssertFalse(name.hasPrefix("."), "leading dot left in \(input)")
        }
    }

    func testLeadingHyphensAreStrippedSoNamesCannotLookLikeFlags() {
        XCTAssertEqual(SafeName.fileName("--force"), "force")
        XCTAssertEqual(SafeName.fileName("-x Tool"), "x Tool")
        XCTAssertEqual(SafeName.fileName("-.-x"), "x")
        XCTAssertEqual(SafeName.fileName(".-.-x"), "x")
        XCTAssertEqual(SafeName.fileName("- -.name"), "name")
        XCTAssertEqual(SafeName.fileName("---"), SafeName.fallback)
    }

    func testInnerHyphensAreKept() {
        XCTAssertEqual(SafeName.fileName("uBlock-Origin"), "uBlock-Origin")
        XCTAssertEqual(SafeName.fileName("Ad-Block x-ray"), "Ad-Block x-ray")
    }

    func testEmptyAndBlankInputFallBack() {
        for input in ["", "   ", "\t\n", "/", ":", "\u{0}"] {
            XCTAssertEqual(SafeName.fileName(input), SafeName.fallback, "input \(input.debugDescription)")
        }
    }

    func testEmojiAndNonLatinLettersAreKept() {
        XCTAssertEqual(SafeName.fileName("🦆 Duck Finder"), "🦆 Duck Finder")
        XCTAssertEqual(SafeName.fileName("Tiện ích"), "Tiện ích")
    }

    func testWhitespaceCollapsesAndControlCharactersDrop() {
        XCTAssertEqual(SafeName.fileName("  My \t\n  Ext\u{7}ension  "), "My Extension")
        XCTAssertEqual(SafeName.fileName("Foo:Bar"), "FooBar")
    }

    func testLongLatinNameIsCappedAtTheByteLimit() {
        let name = SafeName.fileName(String(repeating: "é", count: 200))
        XCTAssertEqual(name.utf8.count, SafeName.maxBytes)
        XCTAssertEqual(name, String(repeating: "é", count: SafeName.maxBytes / 2))
    }

    func testLongEmojiNameIsCutOnWholeCharacters() {
        let name = SafeName.fileName(String(repeating: "🦆", count: 100))
        XCTAssertLessThanOrEqual(name.utf8.count, SafeName.maxBytes)
        XCTAssertEqual(name, String(repeating: "🦆", count: SafeName.maxBytes / 4))
    }

    func testCapDoesNotLeaveTrailingSpace() {
        let input = String(repeating: "a", count: 119) + " bcdef"
        XCTAssertEqual(SafeName.fileName(input), String(repeating: "a", count: 119))
    }

    func testOrdinaryNameIsUnchanged() {
        XCTAssertEqual(SafeName.fileName("uBlock Origin Lite"), "uBlock Origin Lite")
    }

    /// One spelling out: the same display name saved precomposed (NFC) or
    /// decomposed (NFD) in a Chrome manifest becomes one file name, because the
    /// name feeds file names, bundle-id digests and history keys — all of which
    /// compare strings byte for byte, and NFC/NFD differ byte for byte.
    func testUnicodeSpellingsCollapseToOneName() {
        let nfc = "Mua Th\u{00F4}ng Minh"
        let nfd = "Mua Tho\u{0302}ng Minh"
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfd.utf8))
        XCTAssertEqual(SafeName.fileName(nfd), nfc)
        XCTAssertEqual(SafeName.fileName(nfc), nfc)
    }
}
