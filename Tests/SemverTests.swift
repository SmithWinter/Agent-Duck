import XCTest
@testable import Vibeduck

final class SemverTests: XCTestCase {
    func testOrdersReleasesNumerically() {
        XCTAssertTrue(Semver.isLess("1.9.0", "1.10.0"))
        XCTAssertFalse(Semver.isLess("1.10.0", "1.9.0"))
        XCTAssertTrue(Semver.isLess("1.2", "1.2.1"))
    }

    func testMissingCoreFieldsCountAsZero() {
        XCTAssertFalse(Semver.isLess("1.2", "1.2.0"))
        XCTAssertFalse(Semver.isLess("1.2.0", "1.2"))
    }

    func testEqualVersionsAreNotLess() {
        XCTAssertFalse(Semver.isLess("1.2.3", "1.2.3"))
        XCTAssertFalse(Semver.isLess("1.2.3-rc.1", "1.2.3-rc.1"))
    }

    func testPrereleaseSortsBeforeItsRelease() {
        XCTAssertTrue(Semver.isLess("1.2.0-beta", "1.2.0"))
        XCTAssertFalse(Semver.isLess("1.2.0", "1.2.0-beta"))
        XCTAssertTrue(Semver.isLess("1.11.8-beta", "1.11.8"))
    }

    func testPrereleaseIdentifiersCompareNumerically() {
        XCTAssertTrue(Semver.isLess("1.0.0-rc.2", "1.0.0-rc.10"))
        XCTAssertFalse(Semver.isLess("1.0.0-rc.10", "1.0.0-rc.2"))
        XCTAssertTrue(Semver.isLess("1.2.0-2", "1.2.0-10"))
    }

    func testNumericPrereleaseIdentifiersSortBelowAlphanumeric() {
        XCTAssertTrue(Semver.isLess("1.0.0-1", "1.0.0-alpha"))
        XCTAssertFalse(Semver.isLess("1.0.0-alpha", "1.0.0-1"))
        XCTAssertTrue(Semver.isLess("1.2.0-2", "1.2.0-alpha"))
    }

    func testLongerPrereleaseListWinsATie() {
        XCTAssertTrue(Semver.isLess("1.0.0-alpha", "1.0.0-alpha.1"))
        XCTAssertFalse(Semver.isLess("1.0.0-alpha.1", "1.0.0-alpha"))
    }

    func testBuildMetadataIsIgnored() {
        XCTAssertFalse(Semver.isLess("1.2.0+a", "1.2.0+b"))
        XCTAssertFalse(Semver.isLess("1.2.0+b", "1.2.0+a"))
        XCTAssertFalse(Semver.isLess("1.2.0+build", "1.2.0"))
    }
}
