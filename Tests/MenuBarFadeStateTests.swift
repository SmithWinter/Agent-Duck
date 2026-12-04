import XCTest
@testable import Vibeduck

/// The status button's cross-fade bookkeeping. A fade dips the button's opacity and
/// is the thing that puts it back, so the dip is a debt that moves to whichever look
/// takes the button over. The rule is pure so an interrupted fade is pinned without a
/// status item: the icon must never be left at the dip.
final class MenuBarFadeStateTests: XCTestCase {
    /// The first fade of a session claims the button and owes the opacity back.
    func testAFadeOwesTheButtonItsOpacityBack() {
        var state = MenuBarFadeState()
        XCTAssertFalse(state.dipOwed, "nothing is dipped before a fade runs")

        _ = state.claimForFade()

        XCTAssertTrue(state.dipOwed)
    }

    /// Its own completion pays the debt and writes the image: one fade, one restore.
    func testACompletedFadeOwesNothingMore() {
        var state = MenuBarFadeState()
        let generation = state.claimForFade()

        XCTAssertTrue(state.complete(generation), "a fade owns the button until a look takes it over")
        XCTAssertFalse(state.dipOwed, "the fade put the opacity back itself")
    }

    /// A swap landing mid-fade inherits the dip, because the fade it interrupted has
    /// already started driving the opacity down and its completion no longer writes.
    /// The swap is then what puts the opacity back, and only once.
    func testASwapThatInterruptsAFadeInheritsTheDip() {
        var state = MenuBarFadeState()
        _ = state.claimForFade()

        XCTAssertTrue(state.claimForSwap(), "the interrupted fade's dip is the swap's to pay back")
        XCTAssertFalse(state.dipOwed, "paying it once settles the debt")
        XCTAssertFalse(state.claimForSwap(), "a swap with no fade behind it has nothing to restore")
    }

    /// The fade the swap superseded must not write its image at the trough, and must
    /// not try to pay the debt the swap already paid — that restore would fight the
    /// next fade's dip.
    func testASupersededFadeWritesNothingAndPaysNothing() {
        var state = MenuBarFadeState()
        let interrupted = state.claimForFade()
        XCTAssertTrue(state.claimForSwap())

        XCTAssertFalse(state.complete(interrupted), "a superseded fade must not overwrite the newer mark")
        XCTAssertFalse(state.dipOwed, "the swap already restored the opacity")
    }

    /// A swap that lands after its own fade finished has nothing to restore, so a
    /// pulse tick between two whole fades does not touch the opacity.
    func testASwapAfterAFinishedFadeInheritsNothing() {
        var state = MenuBarFadeState()
        let generation = state.claimForFade()
        XCTAssertTrue(state.complete(generation))

        XCTAssertFalse(state.claimForSwap())
    }

    /// Two fades in a row: the first is superseded by the second, and only the second
    /// pays the debt. A generation per claim is what tells them apart.
    func testOnlyTheNewestFadeOwnsTheButton() {
        var state = MenuBarFadeState()
        let first = state.claimForFade()
        let second = state.claimForFade()

        XCTAssertNotEqual(first, second)
        XCTAssertFalse(state.complete(first), "the older fade no longer owns the button")
        XCTAssertTrue(state.dipOwed, "the debt is still the newest fade's until it completes")
        XCTAssertTrue(state.complete(second))
        XCTAssertFalse(state.dipOwed)
    }
}
