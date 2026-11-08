import XCTest
@testable import Vibeduck

final class IntroDecisionTests: XCTestCase {
    /// A launch of `app` by an install with the given lineage, with the Welcome and
    /// the seen What's New major recorded as given. Setup is finished and off screen
    /// unless a test says otherwise.
    private func decide(_ lineage: InstallLineage, app: String = "2.0.0",
                        setupReady: Bool = true, welcomeSeen: String? = nil,
                        whatsNewSeenMajor: String? = nil) -> IntroPresentation {
        IntroDecision.decide(lineage: lineage, appVersion: app, setupReady: setupReady,
                             welcomeSeen: welcomeSeen, whatsNewSeenMajor: whatsNewSeenMajor)
    }

    func testFreshInstallOfTwoZeroSeesTheWelcomeAndNotWhatsNew() {
        XCTAssertEqual(decide(.fresh), .welcome)
    }

    func testFreshInstallOfTwoZeroStaysQuietOnceItsMajorIsRecorded() {
        XCTAssertEqual(decide(.fresh, welcomeSeen: "1.6.0", whatsNewSeenMajor: "2"), .none)
    }

    func testUpgradeFromOneSixThreeSeesWhatsNewOnceWithoutTheWelcome() {
        XCTAssertEqual(decide(.upgraded, welcomeSeen: "1.6.0"), .whatsNew)
        XCTAssertEqual(decide(.upgraded, welcomeSeen: "1.6.0", whatsNewSeenMajor: "2"), .none)
    }

    func testUpgraderWhoNeverSawTheWelcomeStillGetsOnlyWhatsNew() {
        XCTAssertEqual(decide(.upgraded, welcomeSeen: nil), .whatsNew)
    }

    func testTwoZeroToTwoOneShowsNothing() {
        XCTAssertEqual(decide(.upgraded, app: "2.1.0", welcomeSeen: "1.6.0", whatsNewSeenMajor: "2"), .none)
    }

    func testLaterPatchLaunchDoesNotShowWhatsNewAgain() {
        XCTAssertEqual(decide(.upgraded, app: "2.0.1", welcomeSeen: "1.6.0", whatsNewSeenMajor: "2"), .none)
    }

    func testTwoXToThreeZeroShowsWhatsNewOnce() {
        XCTAssertEqual(decide(.upgraded, app: "3.0.0", welcomeSeen: "1.6.0", whatsNewSeenMajor: "2"), .whatsNew)
        XCTAssertEqual(decide(.upgraded, app: "3.0.0", welcomeSeen: "1.6.0", whatsNewSeenMajor: "3"), .none)
    }

    func testFreshInstallOfTwoZeroStillSeesWhatsNewAtThreeZero() {
        // A fresh install keeps the fresh lineage. The recorded major is what brings the 3.0 notes.
        XCTAssertEqual(decide(.fresh, app: "3.0.0", welcomeSeen: "1.6.0", whatsNewSeenMajor: "2"), .whatsNew)
    }

    func testFreshInstallOfThreeZeroSeesTheWelcomeOnly() {
        XCTAssertEqual(decide(.fresh, app: "3.0.0"), .welcome)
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

    func testStoredFullVersionStillCountsAsItsMajor() {
        XCTAssertEqual(decide(.upgraded, app: "2.0.1", welcomeSeen: "1.6.0", whatsNewSeenMajor: "2.0.0"), .none)
        XCTAssertEqual(decide(.upgraded, app: "3.0.0", welcomeSeen: "1.6.0", whatsNewSeenMajor: "2.0.0"), .whatsNew)
    }

    func testUnreadableSeenValueCountsAsUnseen() {
        XCTAssertEqual(decide(.upgraded, welcomeSeen: "1.6.0", whatsNewSeenMajor: "soon"), .whatsNew)
    }

    func testNothingShowsWhileSetupIsIncompleteOrOnScreen() {
        XCTAssertEqual(decide(.fresh, setupReady: false), .none)
        XCTAssertEqual(decide(.upgraded, setupReady: false, welcomeSeen: "1.6.0"), .none)
    }

    func testMajorIsTheLeadingNumberOfTheVersion() {
        XCTAssertEqual(IntroDecision.major(of: "2.0.0"), 2)
        XCTAssertEqual(IntroDecision.major(of: "3"), 3)
        XCTAssertNil(IntroDecision.major(of: ""))
        XCTAssertNil(IntroDecision.major(of: "beta"))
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
