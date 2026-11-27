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

    /// A prior attempt's lines must never come back as this attempt's once the ring
    /// has rotated past the marker. A 5,000-line ring can only hold this state when
    /// the attempt fills it: one line over and the attempt's own first line drops
    /// off with the marker.
    func testAttemptLinesNeverLeakAPriorAttemptsLines() {
        let log = ConversionLog()
        for i in 0..<100 { log.append("old \(i)") }
        log.beginAttempt()
        for i in 0..<5_000 { log.append("new \(i)") }

        // 5,101 lines into a 5,000-line ring: the marker and every prior line have
        // rotated out, and what is left is exactly this attempt.
        XCTAssertEqual(log.attemptLines, (0..<5_000).map { "new \($0)" })
    }

    /// The attempt start is an index, not a search for the marker line, so a tool
    /// that prints the marker text itself cannot cut the attempt's lines in half:
    /// that text is ordinary output and stays in the log with its neighbours.
    func testALineThatLooksLikeTheMarkerDoesNotStartANewAttempt() {
        let log = ConversionLog()
        log.beginAttempt()
        log.append("real 1")
        log.append(ConversionLog.attemptMarker)
        log.append("real 2")

        XCTAssertEqual(log.attemptLines, ["real 1", ConversionLog.attemptMarker, "real 2"])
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
