import XCTest
@testable import Vibeduck

/// Pins the main convert flow's poses: which mark the track strip puts the duck
/// on, how the empty drop card answers a hover and a drop, and which duck each
/// result card shows.
final class MainConvertStageTests: XCTestCase {

    // MARK: - Track strip

    /// The duck's place on the rail is the leg in progress over the six legs, and
    /// it never leaves the rail, even for an index a run should not produce.
    func testTheDuckSitsOnTheLegInProgress() {
        XCTAssertEqual(DuckTrackStrip.duckFraction(stepIndex: 0, totalSteps: 6), 0)
        XCTAssertEqual(DuckTrackStrip.duckFraction(stepIndex: 3, totalSteps: 6), 0.5, accuracy: 1e-9)
        XCTAssertEqual(DuckTrackStrip.duckFraction(stepIndex: 6, totalSteps: 6), 1)
        XCTAssertEqual(DuckTrackStrip.duckFraction(stepIndex: 9, totalSteps: 6), 1)
        XCTAssertEqual(DuckTrackStrip.duckFraction(stepIndex: -2, totalSteps: 6), 0)
        XCTAssertEqual(DuckTrackStrip.duckFraction(stepIndex: 2, totalSteps: 0), 0)
    }

    /// Every finished leg leaves exactly one mark, on the point that leg ran to.
    func testEachFinishedLegLeavesOneMarkAtItsEnd() {
        XCTAssertEqual(DuckTrackStrip.checkFractions(stepIndex: 0, totalSteps: 6), [])

        let two = DuckTrackStrip.checkFractions(stepIndex: 2, totalSteps: 6)
        XCTAssertEqual(two.count, 2)
        XCTAssertEqual(two[0], 1.0 / 6.0, accuracy: 1e-9)
        XCTAssertEqual(two[1], 2.0 / 6.0, accuracy: 1e-9)

        let finished = DuckTrackStrip.checkFractions(stepIndex: 6, totalSteps: 6)
        XCTAssertEqual(finished.count, 6)
        XCTAssertEqual(finished.last ?? 0, 1, accuracy: 1e-9)

        // Clamped both ways, and no marks without legs to run.
        XCTAssertEqual(DuckTrackStrip.checkFractions(stepIndex: 12, totalSteps: 6).count, 6)
        XCTAssertEqual(DuckTrackStrip.checkFractions(stepIndex: -3, totalSteps: 6), [])
        XCTAssertEqual(DuckTrackStrip.checkFractions(stepIndex: 1, totalSteps: 0), [])
    }

    // MARK: - Empty drop card

    /// The card watches, leans in to take a hovered file, greets once, and
    /// shoulders the cargo as a drop lands.
    func testTheDropCardLeansInOnAHoverAndShouldersTheCargoOnADrop() {
        XCTAssertEqual(EmptyDropCard.stageState(hovering: false, carrying: false, greeting: false), .idle)
        XCTAssertEqual(EmptyDropCard.stageState(hovering: true, carrying: false, greeting: false), .working)
        XCTAssertEqual(EmptyDropCard.stageState(hovering: false, carrying: false, greeting: true), .working)
        // The drop beat wins over both: the cargo is picked up before anything else.
        XCTAssertEqual(EmptyDropCard.stageState(hovering: true, carrying: true, greeting: true), .sneaking)
    }

    /// The mode's own cargo rides along only while a file actually hovers: an
    /// empty card is an invitation, and the greeting leans with empty hands.
    func testTheDropCardCarriesTheModePropOnlyWhileHovering() {
        XCTAssertEqual(EmptyDropCard.stageProp(hovering: true, carrying: false, agent: true), .crate)
        XCTAssertEqual(EmptyDropCard.stageProp(hovering: true, carrying: false, agent: false), .puzzle)
        XCTAssertEqual(EmptyDropCard.stageProp(hovering: false, carrying: false, agent: true), .none)
        XCTAssertEqual(EmptyDropCard.stageProp(hovering: false, carrying: false, agent: false), .none)
        // A landed drop shoulders the crate in either mode, which is the cargo itself.
        XCTAssertEqual(EmptyDropCard.stageProp(hovering: false, carrying: true, agent: false), .crate)
        XCTAssertEqual(EmptyDropCard.stageProp(hovering: true, carrying: true, agent: false), .crate)
    }

    // MARK: - Result cards

    func testTheDeliveredCardShowsTheSuccessPose() {
        XCTAssertEqual(DeliveredCard.stageState, .success)
    }

    /// A failed run folds the duck; the Xcode guidance shows it standing by the
    /// gear, because that card is a setup step rather than a verdict.
    func testTheFailedCardFoldsTheDuckAndShowsTheGearForGuidance() {
        XCTAssertEqual(FailedCard.stageState(needsXcode: false), .fail)
        XCTAssertEqual(FailedCard.stageProp(needsXcode: false), .none)
        XCTAssertEqual(FailedCard.stageSize(needsXcode: false), 56)

        XCTAssertEqual(FailedCard.stageState(needsXcode: true), .idle)
        XCTAssertEqual(FailedCard.stageProp(needsXcode: true), .gear)
        XCTAssertEqual(FailedCard.stageSize(needsXcode: true), 52)
    }
}
