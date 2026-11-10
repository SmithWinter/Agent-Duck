import XCTest
@testable import Vibeduck

/// The alternatives table is curated by hand, so its integrity is a test, not
/// an accident of construction: every id is a well-formed Chrome Web Store id,
/// every row points somewhere a user can act on, and the lookup the app relies
/// on answers predictably. What the test cannot check — that each row names the
/// same vendor's real Safari build — stays the upkeep process in the header.
final class SafariAlternativesTests: XCTestCase {
    /// Chrome Web Store ids: 32 characters of the a–p extension-alphabet.
    private let chromeIdPattern = "^[a-p]{32}$"

    func testEveryChromeIdIsWellFormed() {
        for id in SafariAlternatives.table.keys {
            XCTAssertNotNil(id.range(of: chromeIdPattern, options: .regularExpression),
                            "\(id) is not a well-formed Chrome Web Store id")
        }
    }

    func testEveryRowNamesAProduct() {
        for (id, alt) in SafariAlternatives.table {
            XCTAssertFalse(alt.name.trimmingCharacters(in: .whitespaces).isEmpty,
                           "\(id) has no product name")
        }
    }

    func testAppStoreRowsPointAtApple() throws {
        for (id, alt) in SafariAlternatives.table {
            guard alt.url.host == "apps.apple.com" else { continue }
            let last = try XCTUnwrap(alt.url.pathComponents.last,
                                     "\(id): an App Store row without an id (\(alt.url))")
            XCTAssertTrue(last.hasPrefix("id"), "\(id): App Store path is not an app id (\(alt.url))")
            XCTAssertNotNil(Int(last.dropFirst(2)), "\(id): App Store id is not numeric (\(alt.url))")
        }
    }

    func testWebRowsUseHTTPS() {
        for (id, alt) in SafariAlternatives.table {
            XCTAssertEqual(alt.url.scheme, "https", "\(id): a vendor row must be https (\(alt.url))")
        }
    }

    func testLookupAnswersById() {
        // Dark Reader, one row of the curated table.
        XCTAssertEqual(SafariAlternatives.lookup(chromeId: "eimadpbcbfnmbkopoojfekhnkhdbieeh")?.name,
                       "Dark Reader")
        // A well-formed id with no row stays silent.
        XCTAssertNil(SafariAlternatives.lookup(chromeId: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"))
        // Junk never matches either.
        XCTAssertNil(SafariAlternatives.lookup(chromeId: ""))
        XCTAssertNil(SafariAlternatives.lookup(chromeId: "dark reader"))
    }
}
