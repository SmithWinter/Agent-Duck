import XCTest
@testable import Vibeduck

/// Pins the three first-run faces of the duck — the tour's walk-in and its per-step
/// poses, the empty checklist's wave and hop, and the setup header's pose for each
/// state of the flow. Each is one pure rule read by its view, so a change here
/// changes what the reader sees, and a change that makes a screen disagree with its
/// own state cannot compile past this file.
final class FirstRunStageTests: XCTestCase {

    // MARK: - The tour (D1)

    /// Each step gets the pose that describes its work: the hero and the last page
    /// once it has landed stand, the two working steps are busy.
    func testEachTourPageHasItsOwnPose() {
        XCTAssertEqual(IntroTourDuck.state(page: 0), .idle)
        XCTAssertEqual(IntroTourDuck.state(page: 1), .working)
        XCTAssertEqual(IntroTourDuck.state(page: 2), .working)
        XCTAssertEqual(IntroTourDuck.state(page: 3), .success)
    }

    /// The last page hops once and then rests: the pose under the closing button is
    /// the standing one, not a held one-shot.
    func testTheLastPageRestsAfterItsHop() {
        XCTAssertEqual(IntroTourDuck.state(page: 3, resting: true), .idle)
        XCTAssertTrue(IntroTourDuck.hopsOnArrival(page: 3))
        XCTAssertFalse(IntroTourDuck.hopsOnArrival(page: 0))
        XCTAssertFalse(IntroTourDuck.hopsOnArrival(page: 1))
        XCTAssertFalse(IntroTourDuck.hopsOnArrival(page: 2))
    }

    /// The steps carry their own cargo: the extension on step one (the agent's crate
    /// or the standard mode's puzzle piece), the build's gear on step two, and
    /// nothing on the hero or the landing, where the duck has nothing to haul.
    func testEachTourPageCarriesItsOwnProp() {
        XCTAssertEqual(IntroTourDuck.prop(page: 0, agent: true), .none)
        XCTAssertEqual(IntroTourDuck.prop(page: 1, agent: true), .crate)
        XCTAssertEqual(IntroTourDuck.prop(page: 1, agent: false), .puzzle)
        XCTAssertEqual(IntroTourDuck.prop(page: 2, agent: true), .gear)
        XCTAssertEqual(IntroTourDuck.prop(page: 2, agent: false), .gear)
        XCTAssertEqual(IntroTourDuck.prop(page: 3, agent: true), .none)
    }

    /// The walk-in lasts 0.95 s: four bounces of 0.175 s and the 0.25 s the rail
    /// takes to fade. It starts 90 pt left of centre and its last step lands exactly
    /// at the centre, where the still mark used to stand.
    func testTheWalkOnTakesFourBouncesToTheCentre() {
        XCTAssertEqual(IntroWalkOn.stepCount, 4)
        XCTAssertEqual(IntroWalkOn.stepDuration, 0.175)
        XCTAssertEqual(IntroWalkOn.totalDuration, 0.95, accuracy: 1e-9)
        XCTAssertEqual(IntroWalkOn.startOffsetX, -90)
        XCTAssertEqual(IntroWalkOn.offsetX(step: 0), -90, accuracy: 1e-9)
        XCTAssertEqual(IntroWalkOn.offsetX(step: 4), 0, accuracy: 1e-9)
        // Four even hops, each one closer to the centre than the last.
        let steps = (0...4).map { IntroWalkOn.offsetX(step: $0) }
        XCTAssertEqual(steps, steps.sorted())
        XCTAssertEqual(IntroWalkOn.offsetX(step: 9), 0, accuracy: 1e-9)
        XCTAssertEqual(IntroWalkOn.offsetX(step: -3), -90, accuracy: 1e-9)
    }

    /// The trail grows with the duck: the dashed track ends on its feet, so the trim
    /// is under the first dash while it waits and half the rail once it stands at
    /// the centre. It never leaves 0…1.
    func testTheRailTrailFollowsTheDucksFeet() {
        XCTAssertEqual(IntroWalkOn.railWidth, 200)
        XCTAssertEqual(IntroWalkOn.railTrim(offsetX: IntroWalkOn.startOffsetX), 0.05, accuracy: 1e-9)
        XCTAssertEqual(IntroWalkOn.railTrim(offsetX: 0), 0.5, accuracy: 1e-9)
        XCTAssertEqual(IntroWalkOn.railTrim(offsetX: -400), 0)
        XCTAssertEqual(IntroWalkOn.railTrim(offsetX: 400), 1)
    }

    /// The gait it walks in on is a shipped pose: the agent's crouched sneak, the
    /// standard duck's forward-leaning walk.
    func testTheWalkOnUsesTheShippedPoseForEachMode() {
        XCTAssertEqual(IntroWalkOn.marchingState(agent: true), .sneaking)
        XCTAssertEqual(IntroWalkOn.marchingState(agent: false), .working)
    }

    /// The stage keeps the mark's own 88 pt frame and shrinks to 58% on the steps,
    /// so the page below it does not move when the tour turns.
    func testTheCompanionKeepsTheMarksFrame() {
        XCTAssertEqual(IntroTourDuck.markSize, 88)
        XCTAssertEqual(IntroTourDuck.stepScale, 0.58, accuracy: 1e-9)
        XCTAssertEqual(IntroTourDuck.markSize * IntroTourDuck.stepScale, 51.04, accuracy: 0.01)
    }

    // MARK: - The empty checklist (D2)

    /// Beside the checklist's title the duck is 40 pt, and it waits at the standing
    /// pose rather than anything that loops.
    func testTheChecklistDuckStandsByAtRest() {
        XCTAssertEqual(RecentConversions.FirstRunDuck.size, 40)
        XCTAssertEqual(RecentConversions.FirstRunDuck.rest, .idle)
        XCTAssertEqual(RecentConversions.FirstRunDuck.celebration, .success)
    }

    /// The hop belongs to the moment setup lands, and to that moment only: a
    /// checklist that re-reads a finished setup does not hop again.
    func testTheChecklistDuckHopsOnceForASetupThatLands() {
        XCTAssertTrue(RecentConversions.FirstRunDuck.shouldCelebrate(setupComplete: true,
                                                                    celebrated: false))
        XCTAssertFalse(RecentConversions.FirstRunDuck.shouldCelebrate(setupComplete: true,
                                                                     celebrated: true))
        XCTAssertFalse(RecentConversions.FirstRunDuck.shouldCelebrate(setupComplete: false,
                                                                     celebrated: false))
        XCTAssertFalse(RecentConversions.FirstRunDuck.shouldCelebrate(setupComplete: false,
                                                                     celebrated: true))
    }

    /// The wave is one 0.55 s rock: right, left, upright. It starts and ends at
    /// identity, so the duck never rests tilted.
    func testTheChecklistDuckWavesOnceThenStands() {
        let angles = RecentConversions.FirstRunDuck.waveAngles
        XCTAssertEqual(angles, [-4, 4, 0])
        XCTAssertEqual(RecentConversions.FirstRunDuck.waveDuration, 0.55, accuracy: 1e-9)
        XCTAssertEqual(RecentConversions.FirstRunDuck.waveStep,
                       RecentConversions.FirstRunDuck.waveDuration / 3, accuracy: 1e-9)
    }

    // MARK: - The setup header (D3)

    /// Measuring outranks everything: while setup prepares or a reading is still on
    /// its way the duck works, whatever the last answer said.
    func testTheSetupDuckWorksWhileItMeasures() {
        XCTAssertEqual(SetupDuck.state(preparing: true, checking: false,
                                       engineFailed: true, celebrating: false), .working)
        XCTAssertEqual(SetupDuck.state(preparing: false, checking: true,
                                       engineFailed: true, celebrating: false), .working)
    }

    /// A failed engine folds the duck, and only while that step is the one on
    /// screen: a failure behind a later step must not follow the reader around.
    func testTheSetupDuckFoldsOnAFailedEngine() {
        XCTAssertEqual(SetupDuck.state(preparing: false, checking: false,
                                       engineFailed: true, celebrating: false), .fail)
        XCTAssertEqual(SetupDuck.state(preparing: false, checking: false,
                                       engineFailed: false, celebrating: false), .idle)
    }

    /// A step that just landed hops once, and the pose under it is the standing one.
    func testTheSetupDuckHopsOnceAStepLands() {
        XCTAssertEqual(SetupDuck.state(preparing: false, checking: false,
                                       engineFailed: false, celebrating: true), .success)
        XCTAssertEqual(SetupDuck.state(preparing: false, checking: false,
                                       engineFailed: false, celebrating: false), .idle)
    }

    /// Working sweeps the agent's radar and turns the standard mode's gear; the
    /// settled poses keep the prop they ask for.
    func testTheSetupDuckCarriesTheModeProp() {
        XCTAssertEqual(SetupDuck.prop(.working, agent: true), .radar)
        XCTAssertEqual(SetupDuck.prop(.working, agent: false), .gear)
        XCTAssertEqual(SetupDuck.prop(.idle, agent: true), .none)
        XCTAssertEqual(SetupDuck.prop(.success, agent: true), .none)
        XCTAssertEqual(SetupDuck.prop(.fail, agent: false), .badgeAlert)
    }

    /// The header duck stays inside the 52–56 pt band the 540×600 window leaves the
    /// header, and the welcome screen keeps the 96 pt mark it replaced.
    func testTheSetupDucksStayInsideTheirWindows() {
        XCTAssertGreaterThanOrEqual(SetupDuck.size, 52)
        XCTAssertLessThanOrEqual(SetupDuck.size, 56)
        XCTAssertEqual(SetupDuck.welcomeSize, 96)
    }

    /// The welcome screen lands the setup with one hop, then stands under the ways
    /// out: an arrival pose and a rest pose, never a loop.
    func testTheWelcomeDuckLandsOnceThenStands() {
        XCTAssertEqual(SetupDuck.welcomeArrival, .success)
        XCTAssertEqual(SetupDuck.welcomeRest, .idle)
        XCTAssertEqual(SetupDuck.celebrationLength, 0.65, accuracy: 1e-9)
    }
}
