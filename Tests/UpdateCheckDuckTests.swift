import AppKit
import SwiftUI
import XCTest
@testable import Vibeduck

/// Pins the duck on the check-update scenes: which pose each scene draws, that
/// none of them moves, and that the driver hangs the stage on the very alerts it
/// already presents. `UpdaterCheckAlertTests` keeps pinning the scene's identity
/// (`checkAlert = alert`, the sheet, the teardown); this file only adds the
/// decoration riding inside them.
final class UpdateCheckDuckTests: XCTestCase {

    // MARK: - Poses

    /// The check reads the feed, a found release is already being hauled in, no
    /// update leaves the duck at rest, and a failure is the folded pose with the
    /// brim down.
    func testEveryScenePicksItsPose() {
        XCTAssertEqual(UpdateCheckDuck.checking.state, .working)
        XCTAssertEqual(UpdateCheckDuck.found.state, .working)
        XCTAssertEqual(UpdateCheckDuck.notFound.state, .idle)
        XCTAssertEqual(UpdateCheckDuck.failed.state, .fail)

        // The prop names the beat the pose is too small to say.
        XCTAssertEqual(UpdateCheckDuck.checking.prop, .radar)
        XCTAssertEqual(UpdateCheckDuck.found.prop, .crate)
        XCTAssertEqual(UpdateCheckDuck.notFound.prop, .none)
        XCTAssertEqual(UpdateCheckDuck.failed.prop, .badgeAlert)
    }

    /// An alert is a still picture: every scene's pose is frozen there. The
    /// `working` pose is a loop everywhere else, so this is the pin that keeps
    /// the checking and found stages from running frames inside the alert.
    func testNoSceneRunsFramesInsideAnAlert() {
        for duck in UpdateCheckDuck.allCases {
            XCTAssertTrue(DuckStageTiming.timelinePaused(state: duck.state,
                                                         visible: true,
                                                         active: false,
                                                         reduceMotion: false,
                                                         progress: nil),
                          "\(duck) must hold its pose still in an alert")
        }
    }

    /// The stage is built inactive, and an inactive stage plays no one-shot
    /// either: the rounds of the result alerts are the only poses with a moment,
    /// and a modal alert has nothing to watch. Both halves of that rule are
    /// source-pinned because neither shows up in a computed value.
    func testTheAlertStageIsBuiltInactiveAndPlaysNoMoment() throws {
        let scene = try source("Sources/Features/Updates/UpdateCheckDuck.swift")
        XCTAssertTrue(scene.contains("isActive: false"),
                      "the alert stage must be built inactive")

        let stage = try source("Sources/Features/AgentMode/DuckStageView.swift")
        let enter = try body(of: "enterState", in: stage)
        XCTAssertTrue(enter.contains("guard isActive"),
                      "an inactive stage must not play a one-shot moment")
    }

    // MARK: - Accessory

    /// The accessory is a fixed square: `NSAlert` lays the alert out from the
    /// view's frame, so a stage left to report its own size would change the
    /// alert's shape with the copy.
    @MainActor
    func testTheAccessoryIsAFixedSquare() {
        for duck in UpdateCheckDuck.allCases {
            let accessory = duck.accessory()
            XCTAssertEqual(accessory.frame.size,
                           NSSize(width: UpdateCheckDuck.accessorySide,
                                  height: UpdateCheckDuck.accessorySide),
                           "\(duck) must be the fixed accessory square")
            XCTAssertEqual(accessory.fittingSize,
                           NSSize(width: UpdateCheckDuck.accessorySide,
                                  height: UpdateCheckDuck.accessorySide),
                           "\(duck) must lay out at the fixed square, not at its copy")
        }
    }

    /// The duck inside the square is the badge size the checking panel already
    /// draws, so the two checking scenes read as one.
    func testTheDuckIsTheCheckingBadgeSize() {
        XCTAssertEqual(UpdateCheckDuck.duckSide, 36)
        XCTAssertGreaterThan(UpdateCheckDuck.accessorySide, UpdateCheckDuck.duckSide)
    }

    // MARK: - Driver

    /// Every scene the driver presents for a check carries its duck, and the
    /// check scene still claims its alert before presenting it.
    func testTheDriverHangsTheDuckInEveryCheckScene() throws {
        let driver = try source("Sources/UpdaterUserDriver.swift")

        let checking = try body(of: "showUserInitiatedUpdateCheck", in: driver)
        XCTAssertTrue(checking.contains("alert.accessoryView = UpdateCheckDuck.checking.accessory()"),
                      "the sheeted check must carry the checking duck")

        let found = try body(of: "showUpdateFound", in: driver)
        XCTAssertTrue(found.contains("alert.accessoryView = UpdateCheckDuck.found.accessory()"),
                      "the found alert must carry the duck hauling the new crate in")

        let notFound = try body(of: "showUpdateNotFoundWithError", in: driver)
        XCTAssertTrue(notFound.contains("alert.accessoryView = UpdateCheckDuck.notFound.accessory()"),
                      "the up-to-date alert must carry the resting duck")

        let failed = try body(of: "showUpdaterError", in: driver)
        XCTAssertTrue(failed.contains("alert.accessoryView = UpdateCheckDuck.failed.accessory()"),
                      "the error alert must carry the folded duck")
    }

    // MARK: - Sources

    private func source(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The body of one function in a source file, by name: from its declaration
    /// to the first brace closing at the function's own indent.
    private func body(of name: String, in source: String) throws -> Substring {
        let start = try XCTUnwrap(source.firstRange(of: "func \(name)"),
                                  "function \(name) must exist in the source")
        let rest = source[start.upperBound...]
        let end = try XCTUnwrap(rest.firstRange(of: "\n    }\n"),
                                "function \(name) must close at its own indent")
        return rest[..<end.lowerBound]
    }
}
