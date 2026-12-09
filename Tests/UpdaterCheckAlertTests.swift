import XCTest
@testable import Vibeduck

/// Pins the no-window update-check path. The menu-bar check runs while the app
/// has no key window, so the checking alert goes through `runModal`, which does
/// not return until it is answered. The alert must be claimed before it is
/// presented (or no terminal callback can dismiss it), a click on an alert a
/// terminal callback already retired must not cancel a finished check, and the
/// dismissal must end the modal session instead of leaving the panel on screen.
final class UpdaterCheckAlertTests: XCTestCase {
    private func driverSource() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/UpdaterUserDriver.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The body of one function in the driver's source, by name: from its
    /// declaration to the first brace closing at the function's own indent.
    private func body(of name: String, in source: String) throws -> Substring {
        let start = try XCTUnwrap(source.firstRange(of: "func \(name)"),
                                  "function \(name) must exist in the driver")
        let rest = source[start.upperBound...]
        let end = try XCTUnwrap(rest.firstRange(of: "\n    }\n"),
                                "function \(name) must close at its own indent")
        return rest[..<end.lowerBound]
    }

    /// The no-window path blocks inside runModal, so a reference taken after
    /// presenting is only assigned once the alert is answered — too late for
    /// every terminal callback, and the alert strands on screen.
    func testTheCheckingAlertIsClaimedBeforeItIsPresented() throws {
        let body = try body(of: "showUserInitiatedUpdateCheck", in: try driverSource())
        let claim = try XCTUnwrap(body.firstRange(of: "checkAlert = alert"),
                                 "the checking alert must be claimed into checkAlert")
        let present = try XCTUnwrap(body.firstRange(of: "presentSheet("),
                                    "the checking alert must be presented")
        XCTAssertLessThan(claim.lowerBound, present.lowerBound,
                          "claim the alert before presenting: the modal path blocks, so a later reference strands the alert")
    }

    /// A terminal callback retires the alert before the user can click it; that
    /// click must not cancel a check that has already finished.
    func testARetiredCheckingAlertCannotCancelTheCheck() throws {
        let body = try body(of: "showUserInitiatedUpdateCheck", in: try driverSource())
        let guardRange = try XCTUnwrap(body.firstRange(of: "self.checkAlert === alert"),
                                       "the completion must identify the alert the check still owns")
        let cancel = try XCTUnwrap(body.firstRange(of: "cancellation()"),
                                   "the completion must still be able to cancel")
        XCTAssertLessThan(guardRange.upperBound, cancel.lowerBound,
                          "cancellation may only run for the alert the check still owns")
    }

    /// A modally-presented checking alert is only taken down by ending its own
    /// modal session; a sheeted one is ended by its parent.
    func testTheCheckAlertDismissalEndsTheModalSessionToo() throws {
        let body = try body(of: "dismissCheckAlert", in: try driverSource())
        XCTAssertTrue(body.contains("NSApp.stopModal"),
                      "a modally-presented checking alert is only dismissed by ending its modal session")
        XCTAssertTrue(body.contains("parent.endSheet(window)"),
                      "a sheeted checking alert is dismissed by its parent, not by itself")
    }
}
