import XCTest
@testable import Vibeduck

/// Pins what a paste into the main window takes. These are pure decisions: no window,
/// no pasteboard and no install.
final class WebStorePasteDecisionTests: XCTestCase {
    private let validId = "cjpalhdlnbpafiamejdnhcphjbkeiagm"

    func testStoreLinkIsInstalled() {
        let text = "https://chromewebstore.google.com/detail/ublock-origin/\(validId)"
        guard case let .install(link) = WebStorePaste.decide(text) else {
            return XCTFail("a store link must start its install")
        }
        XCTAssertEqual(link.id.rawValue, validId)
        XCTAssertEqual(link.nameHint, "ublock-origin")
    }

    func testBareIdAsksBeforeInstalling() {
        XCTAssertEqual(WebStorePaste.decide("  \(validId)\n"), .confirm(ChromeExtensionID(validId)!))
    }

    func testStoreLinkWithAnInvalidIdIsRefused() {
        XCTAssertEqual(WebStorePaste.decide("https://chromewebstore.google.com/detail/ublock-origin/NOTVALID"),
                       .refuseInvalidLink)
    }

    func testBareIdWithUppercaseLettersIsIgnored() {
        XCTAssertEqual(WebStorePaste.decide(validId.uppercased()), .ignore)
    }

    func testOtherWebAddressIsIgnored() {
        XCTAssertEqual(WebStorePaste.decide("https://example.com/extension"), .ignore)
    }

    func testPlainTextIsIgnored() {
        XCTAssertEqual(WebStorePaste.decide("hello world"), .ignore)
        XCTAssertEqual(WebStorePaste.decide("my.extension.name"), .ignore)
        XCTAssertEqual(WebStorePaste.decide("   "), .ignore)
        XCTAssertEqual(WebStorePaste.decide(""), .ignore)
    }
}
