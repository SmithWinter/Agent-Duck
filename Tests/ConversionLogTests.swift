import XCTest
@testable import Vibeduck

/// The rolling log's attempt scoping: the lines one attempt owns must stay that
/// attempt's even after the ring buffer wraps and drops the marker line itself.
@MainActor
final class ConversionLogTests: XCTestCase {
    func testAttemptLinesFollowTheMarker() {
        let log = ConversionLog()
        log.append("old 1")
        log.beginAttempt()
        log.append("new 1")
        log.append("new 2")

        XCTAssertEqual(log.attemptLines, ["new 1", "new 2"])
    }

    /// The marker is a line in the same ring, so past capacity it is overwritten.
    /// The attempt start is tracked as an index outside the ring for exactly this
    /// case: without it, "this attempt's lines" becomes every line still buffered,
    /// including prior attempts'.
    func testAttemptLinesSurviveTheRingWrappingPastTheMarker() {
        let log = ConversionLog()
        for i in 0..<5_000 { log.append("old \(i)") }
        log.beginAttempt()
        log.append("new 1")
        log.append("new 2")
        for i in 0..<5_000 { log.append("flood \(i)") }

        let expected = ["new 1", "new 2"] + (0..<5_000).map { "flood \($0)" }
        XCTAssertEqual(log.attemptLines, expected)
    }

    /// Before any attempt begins, everything buffered is one attempt's, because no
    /// line has ever been dropped from the front.
    func testLinesBeforeTheFirstMarkerAreOneAttempt() {
        let log = ConversionLog()
        log.append("only")
        log.append("lines")

        XCTAssertEqual(log.attemptLines, ["only", "lines"])
    }
}
