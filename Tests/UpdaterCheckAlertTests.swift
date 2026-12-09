import XCTest
@testable import Vibeduck

/// Pins the scene that says a user-initiated check is running. Sparkle starts the
/// appcast fetch only after `showUserInitiatedUpdateCheck` returns, so that scene
/// may not wait for the user: with a key window it is a sheet, without one it is a
/// floating panel, and both return at once. The scene is claimed before it is
/// presented (or no terminal callback can dismiss it), a click landing after a
/// terminal callback retired it must not cancel a finished check, and the dismissal
/// closes whichever scene is up without spending the check's cancellation.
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

    /// The check starts on the line after this returns, so a presentation that
    /// waits for the user would queue the fetch behind the very UI waiting for it:
    /// the scene would sit there and nothing would ever dismiss it.
    func testTheCheckingSceneDoesNotBlockTheMainThread() throws {
        let source = try driverSource()
        for name in ["showUserInitiatedUpdateCheck", "presentCheckProgress"] {
            let body = try body(of: name, in: source)
            XCTAssertFalse(body.contains("runModal"),
                           "\(name) must return at once: the check starts after it returns")
        }
        let panel = try body(of: "presentCheckProgress", in: source)
        XCTAssertTrue(panel.contains("makeKeyAndOrderFront(nil)"),
                      "the panel is shown without taking a modal session")
        XCTAssertFalse(source.contains("presentSheet"),
                       "the modal fallback is gone: it is what held the check behind its own alert")
    }

    /// The panel is the checking scene for a menu-bar-only app: borderless, so no
    /// titlebar copy to keep in step and no close button competing with Cancel;
    /// key-capable, so Cancel answers Esc.
    func testTheCheckingPanelIsBorderlessAndKeyCapable() throws {
        let source = try driverSource()
        XCTAssertTrue(source.contains("styleMask: [.borderless]"),
                      "the checking panel draws its own surface, not a titlebar")
        XCTAssertTrue(source.contains("override var canBecomeKey: Bool { true }"),
                      "the panel must take key so Esc reaches its Cancel button")
        XCTAssertTrue(source.contains("level = .floating"),
                      "the panel floats above the app it reports on")
    }

    /// A terminal callback may land while the scene is still coming up: the
    /// reference is claimed first on both paths, or that callback finds nothing to
    /// dismiss and the scene outlives the check.
    func testTheCheckingSceneIsClaimedBeforeItIsPresented() throws {
        let source = try driverSource()

        let panel = try body(of: "presentCheckProgress", in: source)
        let panelClaim = try XCTUnwrap(panel.firstRange(of: "checkPanel = panel"),
                                       "the checking panel must be claimed into checkPanel")
        let panelPresent = try XCTUnwrap(panel.firstRange(of: "makeKeyAndOrderFront(nil)"),
                                         "the checking panel must be presented")
        XCTAssertLessThan(panelClaim.lowerBound, panelPresent.lowerBound,
                          "claim the panel before presenting it")

        let sheet = try body(of: "showUserInitiatedUpdateCheck", in: source)
        let sheetClaim = try XCTUnwrap(sheet.firstRange(of: "checkAlert = alert"),
                                       "the checking alert must be claimed into checkAlert")
        let sheetPresent = try XCTUnwrap(sheet.firstRange(of: "beginSheetModal("),
                                         "the checking alert must be presented as a sheet")
        XCTAssertLessThan(sheetClaim.lowerBound, sheetPresent.lowerBound,
                          "claim the alert before presenting it")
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

    /// Cancel, Esc and a late click all arrive at the same place. The cancellation
    /// is emptied before it runs, so it fires at most once, and only for a check
    /// that is still running.
    func testTheCheckingCancellationIsSpentOnce() throws {
        let source = try driverSource()
        let cancel = try body(of: "cancelCheckProgress", in: source)
        let claim = try XCTUnwrap(cancel.firstRange(of: "guard let cancellation = checkCancellation"),
                                  "the cancellation may only run while the check still owes it")
        let drop = try XCTUnwrap(cancel.firstRange(of: "checkCancellation = nil"),
                                 "the cancellation must be spent before it runs")
        let run = try XCTUnwrap(cancel.firstRange(of: "cancellation()"),
                                "the panel's Cancel must still cancel the check")
        XCTAssertLessThan(claim.lowerBound, drop.lowerBound,
                          "claim the cancellation before spending it")
        XCTAssertLessThan(drop.lowerBound, run.lowerBound,
                          "spend the cancellation first: a second click must find nothing to run")

        let panel = try body(of: "presentCheckProgress", in: source)
        XCTAssertTrue(panel.contains("checkCancellation = cancellation"),
                      "the panel's Cancel runs through the driver's single-shot path")
        XCTAssertTrue(panel.contains("cancelCheckProgress()"),
                      "the panel's Cancel is the driver's own, not the raw callback")
    }

    /// Both scenes come down when the check ends, and neither dismissal spends the
    /// cancellation: the check finished, so it was not declined.
    func testTheCheckDismissalClosesThePanelAndTheSheet() throws {
        let body = try body(of: "dismissCheckAlert", in: try driverSource())
        XCTAssertTrue(body.contains("panel.orderOut(nil)"),
                      "the floating checking panel is taken down")
        XCTAssertTrue(body.contains("parent.endSheet(alert.window)"),
                      "a sheeted checking alert is ended by its parent, not by itself")
        XCTAssertTrue(body.contains("checkCancellation = nil"),
                      "the cancellation is dropped along with the scene")
        XCTAssertFalse(body.contains("cancellation()"),
                       "a check that reached its own end must not be cancelled by its dismissal")
    }
}
