import XCTest
@testable import Vibeduck

final class IntroDecisionTests: XCTestCase {
    /// A launch of `appVersion` by an install with the given lineage, with the
    /// Welcome and What's New recorded as given. Setup is finished and off screen
    /// unless a test says otherwise.
    private func decide(_ lineage: InstallLineage, app: String = "2.0.0",
                        setupReady: Bool = true, welcomeSeen: String? = nil,
                        whatsNewSeen: String? = nil) -> IntroPresentation {
        IntroDecision.decide(lineage: lineage, appVersion: app, setupReady: setupReady,
                             welcomeSeen: welcomeSeen, whatsNewSeen: whatsNewSeen)
    }

    func testFreshInstallSeesTheWelcomeAndNotWhatsNew() {
        XCTAssertEqual(decide(.fresh), .welcome)
    }

    func testUpgradeFromOneSixThreeSeesWhatsNewWithoutTheWelcome() {
        XCTAssertEqual(decide(.upgraded, welcomeSeen: "1.6.0"), .whatsNew)
    }

    func testUpgraderWhoNeverSawTheWelcomeStillGetsOnlyWhatsNew() {
        XCTAssertEqual(decide(.upgraded, welcomeSeen: nil), .whatsNew)
    }

    func testWhatsNewStaysHiddenOnceSeen() {
        XCTAssertEqual(decide(.upgraded, welcomeSeen: "1.6.0", whatsNewSeen: "2.0.0"), .none)
    }

    func testLaterPatchLaunchDoesNotShowWhatsNewAgain() {
        XCTAssertEqual(decide(.upgraded, app: "2.0.1", welcomeSeen: "1.6.0", whatsNewSeen: "2.0.0"), .none)
    }

    func testDirectJumpPastTwoPointZeroStillGetsWhatsNewOnce() {
        XCTAssertEqual(decide(.upgraded, app: "2.1.0", welcomeSeen: "1.6.0"), .whatsNew)
    }

    func testBuildBelowTwoPointZeroShowsNoWhatsNew() {
        XCTAssertEqual(decide(.upgraded, app: "1.6.3", welcomeSeen: "1.6.0"), .none)
    }

    func testMissingVersionReadsAsZeroAndShowsNoWhatsNew() {
        XCTAssertEqual(decide(.upgraded, app: "0.0.0"), .none)
    }

    func testFreshInstallWelcomeStaysHiddenAtTheCurrentVersion() {
        XCTAssertEqual(decide(.fresh, welcomeSeen: "1.6.0"), .none)
    }

    func testFreshInstallSeesTheWelcomeWhenTheStoredVersionIsBehindTheIntro() {
        XCTAssertEqual(decide(.fresh, welcomeSeen: "1.5.0"), .welcome)
    }

    func testNothingShowsWhileSetupIsIncompleteOrOnScreen() {
        XCTAssertEqual(decide(.fresh, setupReady: false), .none)
        XCTAssertEqual(decide(.upgraded, setupReady: false, welcomeSeen: "1.6.0"), .none)
    }

    func testInstallWithSetupMarkedDoneIsAnUpgrade() {
        XCTAssertEqual(IntroDecision.lineage(setupMarked: true, hasHistory: false, welcomeSeen: false), .upgraded)
    }

    func testInstallWithConversionHistoryIsAnUpgrade() {
        XCTAssertEqual(IntroDecision.lineage(setupMarked: false, hasHistory: true, welcomeSeen: false), .upgraded)
    }

    func testInstallThatSawTheWelcomeIsAnUpgrade() {
        XCTAssertEqual(IntroDecision.lineage(setupMarked: false, hasHistory: false, welcomeSeen: true), .upgraded)
    }

    func testInstallWithNoPriorStateIsFresh() {
        XCTAssertEqual(IntroDecision.lineage(setupMarked: false, hasHistory: false, welcomeSeen: false), .fresh)
    }
}
