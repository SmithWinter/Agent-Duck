import XCTest
@testable import Vibeduck

@MainActor
final class MenuBarDiagnosticsTests: XCTestCase {
    func testKeepsOnlyTheMostRecentEvents() {
        let diagnostics = MenuBarDiagnostics()
        for index in 0..<60 {
            diagnostics.record("event \(index)")
        }
        XCTAssertEqual(diagnostics.events.count, 40)
        XCTAssertEqual(diagnostics.events.first?.text, "event 20")
        XCTAssertEqual(diagnostics.events.last?.text, "event 59")
    }

    func testLinesAreOldestFirstAndCarryTheAge() {
        let diagnostics = MenuBarDiagnostics()
        diagnostics.record("first")
        diagnostics.record("second")

        let lines = diagnostics.lines(now: Date())

        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("0.0s ago"), lines[0])
        XCTAssertTrue(lines[0].hasSuffix("first"), lines[0])
        XCTAssertTrue(lines[1].hasSuffix("second"), lines[1])
    }
}
