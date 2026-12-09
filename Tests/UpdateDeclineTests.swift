import XCTest
@testable import Vibeduck

/// Pins the contract behind the menu's update mark: when the user answers
/// "skip" or "later" to a found update, the release it named stops being
/// "ready". Sparkle will not offer a skipped release again, so a mark left on
/// keeps promising something that will not arrive; the wiring is read from the
/// sources because the flag lives behind the updater singleton.
final class UpdateDeclineTests: XCTestCase {
    private func source(_ file: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/\(file)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Both non-install answers must tell the owner of the flag, or the menu
    /// keeps saying "New Version Ready" for a release Sparkle will not offer
    /// again.
    func testEveryDeclinedAnswerClearsTheAvailableMark() throws {
        let driver = try source("UpdaterUserDriver.swift")
        let body = try XCTUnwrap(
            driver.firstRange(of: "switch activateAndRunModal(alert)"),
            "showUpdateFound must present its choice through activateAndRunModal")
        let rest = driver[body.upperBound...]
        let end = try XCTUnwrap(rest.firstRange(of: "\n    }\n"),
                                "showUpdateFound must close at its own indent")
        let choice = rest[..<end.lowerBound]
        for branch in ["reply(.skip)", "reply(.dismiss)"] {
            let reply = try XCTUnwrap(choice.firstRange(of: branch),
                                      "the \(branch) branch must exist")
            let before = choice[..<reply.lowerBound]
            XCTAssertTrue(before.contains("onDeclineFoundUpdate?()"),
                          "the \(branch) branch must tell the owner of the mark first")
        }
        let install = try XCTUnwrap(choice.firstRange(of: "reply(.install)"),
                                    "the install branch must exist")
        XCTAssertFalse(choice[..<install.lowerBound].contains("onDeclineFoundUpdate?()"),
                       "installing the found update must not clear the mark")
    }

    /// The flag's owner wires the driver's hook to the published mark.
    func testTheUpdaterOwnsTheDeclineHook() throws {
        let updater = try source("Updater.swift")
        let wiring = try XCTUnwrap(
            updater.firstRange(of: "userDriver.onDeclineFoundUpdate"),
            "Updater must wire the driver's decline hook to the mark it owns")
        let closure = updater[wiring.upperBound...]
        let end = try XCTUnwrap(closure.firstRange(of: "}\n"),
                                "the wiring must be a closed closure")
        XCTAssertTrue(closure[..<end.lowerBound].contains("updateAvailable = false"),
                      "the hook must clear the published mark")
    }
}
