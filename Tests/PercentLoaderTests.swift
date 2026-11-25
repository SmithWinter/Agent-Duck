import XCTest
@testable import Vibeduck

/// The one number the percent loader draws and prints. Every producer is a
/// division — a step's place in a run, a record's slice of a bulk run — and the
/// loader used to trust it, so a division by an empty list reached
/// `Int(progress * 100)` as NaN and trapped on the way to the screen.
final class PercentLoaderTests: XCTestCase {
    func testProgressInsideTheRangeIsLeftAlone() {
        XCTAssertEqual(PercentLoader.clamped(0), 0, accuracy: 0.0001)
        XCTAssertEqual(PercentLoader.clamped(0.15), 0.15, accuracy: 0.0001)
        XCTAssertEqual(PercentLoader.clamped(0.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(PercentLoader.clamped(1), 1, accuracy: 0.0001)
    }

    /// 0 / 0 is what a bulk run computes for a list it did not check. It has to read
    /// as "nothing done", not crash the window.
    func testANotANumberReadsAsNothingDone() {
        XCTAssertEqual(PercentLoader.clamped(0.0 / 0.0), 0)
        XCTAssertEqual(PercentLoader.clamped(Double.infinity), 0)
        XCTAssertEqual(PercentLoader.clamped(-Double.infinity), 0)
    }

    /// A strung-together interpolation can overshoot. Above 1 the fill drew past the
    /// end of its track and the label printed more than 100%.
    func testProgressPastTheEndIsHeldAtTheEnd() {
        XCTAssertEqual(PercentLoader.clamped(1.2), 1, accuracy: 0.0001)
        XCTAssertEqual(PercentLoader.clamped(3), 1, accuracy: 0.0001)
    }

    func testProgressBelowTheStartIsHeldAtTheStart() {
        XCTAssertEqual(PercentLoader.clamped(-0.4), 0, accuracy: 0.0001)
    }
}
