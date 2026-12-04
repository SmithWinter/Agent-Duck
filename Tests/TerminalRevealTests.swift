import XCTest
@testable import Vibeduck

/// The terminal log's reveal arithmetic: a running log is revealed a few lines per
/// tick and never past the end, and the rendered window is the log's tail.
final class TerminalRevealTests: XCTestCase {
    func testAdvanceStepsByLinesPerTick() {
        XCTAssertEqual(TerminalReveal.advance(visible: 0, total: 100), TerminalReveal.linesPerTick)
        XCTAssertEqual(TerminalReveal.advance(visible: 10, total: 100), 10 + TerminalReveal.linesPerTick)
    }

    func testAdvanceNeverGoesPastTheEnd() {
        XCTAssertEqual(TerminalReveal.advance(visible: 98, total: 100), 100)
        XCTAssertEqual(TerminalReveal.advance(visible: 100, total: 100), 100)
        XCTAssertEqual(TerminalReveal.advance(visible: 0, total: 0), 0)
    }

    func testWindowKeepsTheTailOfALongLog() {
        let lines = (0..<1_000).map { "line \($0)" }
        let window = TerminalReveal.window(of: lines)
        XCTAssertEqual(window.count, TerminalReveal.window)
        XCTAssertEqual(window.first, "line 700")
        XCTAssertEqual(window.last, "line 999")
    }

    func testWindowOfAShortLogIsTheWholeLog() {
        let lines = ["a", "b"]
        XCTAssertEqual(TerminalReveal.window(of: lines), lines)
        XCTAssertEqual(TerminalReveal.window(of: []), [])
    }
}
