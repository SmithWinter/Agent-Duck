import XCTest
@testable import Vibeduck

/// The defaults glue behind the intro windows, run against a private suite so the
/// test host's real preferences stay untouched.
final class IntroRecordsTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "IntroRecordsTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    private func lineage() -> String? {
        defaults.string(forKey: IntroKeys.lineage)
    }

    private func claim(_ appVersion: String, setupReady: Bool = true) -> IntroPresentation {
        IntroRecords.claimDuePresentation(appVersion: appVersion, setupReady: setupReady, in: defaults)
    }

    func testLaunchWithNoPriorStateRecordsFresh() {
        IntroRecords.recordLineage(setupMarked: false, hasHistory: false, in: defaults)
        XCTAssertEqual(lineage(), InstallLineage.fresh.rawValue)
    }

    func testMarkedSetupRecordsUpgraded() {
        IntroRecords.recordLineage(setupMarked: true, hasHistory: false, in: defaults)
        XCTAssertEqual(lineage(), InstallLineage.upgraded.rawValue)
    }

    func testConversionHistoryRecordsUpgraded() {
        IntroRecords.recordLineage(setupMarked: false, hasHistory: true, in: defaults)
        XCTAssertEqual(lineage(), InstallLineage.upgraded.rawValue)
    }

    func testStoredWelcomeRecordsUpgraded() {
        defaults.set(IntroDecision.welcomeVersion, forKey: IntroKeys.welcomeSeen)
        IntroRecords.recordLineage(setupMarked: false, hasHistory: false, in: defaults)
        XCTAssertEqual(lineage(), InstallLineage.upgraded.rawValue)
    }

    func testLineageIsRecordedOnlyOnce() {
        IntroRecords.recordLineage(setupMarked: false, hasHistory: false, in: defaults)
        IntroRecords.recordLineage(setupMarked: true, hasHistory: true, in: defaults)
        XCTAssertEqual(lineage(), InstallLineage.fresh.rawValue)
    }

    func testFreshInstallSeesTheWelcomeOnceAndRecordsItsMajor() {
        IntroRecords.recordLineage(setupMarked: false, hasHistory: false, in: defaults)

        XCTAssertEqual(claim("2.0.0"), .welcome)
        XCTAssertEqual(defaults.string(forKey: IntroKeys.welcomeSeen), IntroDecision.welcomeVersion)
        XCTAssertEqual(defaults.string(forKey: IntroKeys.whatsNewSeenMajor), "2")

        XCTAssertEqual(claim("2.0.0"), .none)
    }

    func testUpgraderSeesWhatsNewOnceAndRecordsItsMajor() {
        IntroRecords.recordLineage(setupMarked: true, hasHistory: false, in: defaults)

        XCTAssertEqual(claim("2.0.0"), .whatsNew)
        XCTAssertEqual(defaults.string(forKey: IntroKeys.whatsNewSeenMajor), "2")
        XCTAssertNil(defaults.string(forKey: IntroKeys.welcomeSeen))

        XCTAssertEqual(claim("2.0.0"), .none)
    }

    func testUpgraderFromTwoXSeesWhatsNewForThreeZeroOnce() {
        IntroRecords.recordLineage(setupMarked: true, hasHistory: false, in: defaults)
        defaults.set("2", forKey: IntroKeys.whatsNewSeenMajor)

        XCTAssertEqual(claim("2.1.0"), .none)
        XCTAssertEqual(claim("3.0.0"), .whatsNew)
        XCTAssertEqual(defaults.string(forKey: IntroKeys.whatsNewSeenMajor), "3")
        XCTAssertEqual(claim("3.0.0"), .none)
    }

    func testFreshInstallOfTwoZeroSeesWhatsNewAtThreeZeroOnce() {
        IntroRecords.recordLineage(setupMarked: false, hasHistory: false, in: defaults)

        XCTAssertEqual(claim("2.0.0"), .welcome)
        XCTAssertEqual(claim("3.0.0"), .whatsNew)
        XCTAssertEqual(claim("3.0.0"), .none)
    }

    func testNothingIsClaimedWithoutARecordedLineage() {
        XCTAssertEqual(claim("2.0.0"), .none)
        XCTAssertNil(defaults.string(forKey: IntroKeys.welcomeSeen))
        XCTAssertNil(defaults.string(forKey: IntroKeys.whatsNewSeenMajor))
    }

    func testNothingIsClaimedWhileSetupIsIncomplete() {
        IntroRecords.recordLineage(setupMarked: false, hasHistory: false, in: defaults)

        XCTAssertEqual(claim("2.0.0", setupReady: false), .none)
        XCTAssertNil(defaults.string(forKey: IntroKeys.welcomeSeen))
        XCTAssertNil(defaults.string(forKey: IntroKeys.whatsNewSeenMajor))
    }
}
