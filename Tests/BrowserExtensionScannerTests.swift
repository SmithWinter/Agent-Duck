import XCTest
@testable import Vibeduck

/// The two pure rules the browser scan applies to Chrome's own records: which
/// version folder is the newest, and whether Chrome left an extension switched on.
final class BrowserExtensionScannerTests: XCTestCase {

    // MARK: - versionKey

    func testVersionFolderNamesCompareNumericallyNotAsText() {
        let older = BrowserExtensionScanner.versionKey("1.9.9_0")
        let newer = BrowserExtensionScanner.versionKey("1.10.0_0")
        XCTAssertTrue(older.lexicographicallyPrecedes(newer))
        XCTAssertFalse(newer.lexicographicallyPrecedes(older))
    }

    func testMissingTrailingComponentsCompareEqualToZeros() {
        XCTAssertEqual(BrowserExtensionScanner.versionKey("1.2"),
                       BrowserExtensionScanner.versionKey("1.2.0"))
        XCTAssertEqual(BrowserExtensionScanner.versionKey("1.2.0_0"),
                       BrowserExtensionScanner.versionKey("1.2"))
    }

    func testInstallCounterOnlyBreaksTies() {
        let first = BrowserExtensionScanner.versionKey("2.0.0_1")
        let second = BrowserExtensionScanner.versionKey("2.0.0_2")
        let nextRelease = BrowserExtensionScanner.versionKey("2.0.1_0")
        XCTAssertTrue(first.lexicographicallyPrecedes(second))
        XCTAssertTrue(second.lexicographicallyPrecedes(nextRelease))
    }

    func testFolderWithoutACounterSuffixUsesZero() {
        XCTAssertEqual(BrowserExtensionScanner.versionKey("3.1.4"), [3, 1, 4, 0, 0])
        XCTAssertEqual(BrowserExtensionScanner.versionKey("3.1.4_7"), [3, 1, 4, 0, 7])
    }

    func testNonNumericPartsReadAsZero() {
        XCTAssertEqual(BrowserExtensionScanner.versionKey("beta_x"), [0, 0, 0, 0, 0])
    }

    func testNewestFolderIsPickedFromASetOfNames() {
        let names = ["1.9.0_0", "1.10.0_2", "1.10.0_10", "1.2.0_0"]
        let newest = names.max { BrowserExtensionScanner.versionKey($0)
            .lexicographicallyPrecedes(BrowserExtensionScanner.versionKey($1)) }
        XCTAssertEqual(newest, "1.10.0_10")
    }

    // MARK: - isEnabled

    func testEntryWithNoStateRecordsIsEnabled() {
        XCTAssertTrue(BrowserExtensionScanner.isEnabled([:]))
    }

    func testLegacyStateFieldDecidesOnItsOwn() {
        XCTAssertTrue(BrowserExtensionScanner.isEnabled(["state": 1]))
        XCTAssertFalse(BrowserExtensionScanner.isEnabled(["state": 0]))
    }

    func testEmptyDisableReasonListIsEnabled() {
        XCTAssertTrue(BrowserExtensionScanner.isEnabled(["disable_reasons": [Any]()]))
    }

    func testAnyDisableReasonInTheListMeansDisabled() {
        XCTAssertFalse(BrowserExtensionScanner.isEnabled(["disable_reasons": [1]]))
        XCTAssertFalse(BrowserExtensionScanner.isEnabled(["disable_reasons": ["user_action"]]))
    }

    func testLegacyBitmaskZeroIsEnabledAndAnyBitIsDisabled() {
        XCTAssertTrue(BrowserExtensionScanner.isEnabled(["disable_reasons": 0]))
        XCTAssertFalse(BrowserExtensionScanner.isEnabled(["disable_reasons": 4]))
    }

    func testDisabledStateWinsEvenWithAnEmptyReasonList() {
        XCTAssertFalse(BrowserExtensionScanner.isEnabled(["state": 0, "disable_reasons": [Any]()]))
    }
}
