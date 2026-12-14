import SwiftUI
import XCTest
@testable import Vibeduck

/// Pins the upgrade scene's contract: which callback moves the run to which step,
/// what each step is called, and the two state rules the sheet reads — a clamped
/// fraction, and a target version that belongs to the release the user chose.
@MainActor
final class UpdateUpgradePhaseTests: XCTestCase {

    // MARK: - Copy

    /// Every step names its badge (except the checking panel's own), its heading,
    /// its sentence and its stamp — in both tables, with the agent table saying
    /// exactly what the standard one says. The upgrade flow is one friendly voice
    /// in either mode, so a divergent agent string would be a copy bug.
    ///
    /// The checking panel keeps the agent wording it had before this wave
    /// ("Checking the feed…"): it is the one update surface this flow does not
    /// own, so only its presence is pinned here.
    func testEveryPhaseResolvesItsCopyInBothTables() {
        for phase in UpdateUpgradePhase.allCases {
            let keys = [phase.titleKey] + [phase.badgeKey, phase.bodyKey, phase.stampKey].compactMap { $0 }
            for key in keys {
                let standard = CopyTables.lookup(key, table: CopyTables.standard)
                let agent = CopyTables.lookup(key, table: CopyTables.agent)
                XCTAssertNotNil(standard, "no standard copy for \(key)")
                XCTAssertNotNil(agent, "no agent copy for \(key)")
                if phase != .checking {
                    XCTAssertEqual(agent, standard, "the agent table diverges for \(key)")
                }
            }
        }
        XCTAssertNil(UpdateUpgradePhase.checking.badgeKey,
                     "the checking panel has its own copy, not a phase pill")
    }

    /// The sheet's title, its progress label and its details fold. These are the
    /// strings the view looks up through its own keys rather than literals, so
    /// nothing else checks they exist.
    func testTheSheetChromeHasCopyInBothTables() {
        for key in ["updates.upgrade.title", "updates.upgrade.version",
                    "updates.progress.preparing", "updates.progress.accessibility_label",
                    "updates.details.toggle"] {
            let standard = CopyTables.lookup(key, table: CopyTables.standard)
            XCTAssertNotNil(standard, "no standard copy for \(key)")
            XCTAssertEqual(CopyTables.lookup(key, table: CopyTables.agent), standard,
                           "the agent table diverges for \(key)")
        }
        // The version stamp is a format, not a literal: it must take the number.
        let stamp = CopyTables.lookup("updates.upgrade.version", table: CopyTables.standard) ?? ""
        XCTAssertTrue(stamp.contains("%@"), "the version stamp must format the version: \(stamp)")
    }

    // MARK: - Metadata

    func testOnlyTheSettledPhasesEndTheRun() {
        XCTAssertTrue(UpdateUpgradePhase.installsOnQuit.isSettled)
        XCTAssertTrue(UpdateUpgradePhase.done.isSettled)
        for phase in UpdateUpgradePhase.allCases where phase != .installsOnQuit && phase != .done {
            XCTAssertFalse(phase.isSettled, "\(phase) must keep running")
        }
    }

    /// The duck is bare until the kit lands on it: the extraction still has the
    /// pieces floating, so only `.installing` and later wear them.
    func testTheDuckWearsItsGearFromTheInstallOn() {
        XCTAssertFalse(UpdateUpgradePhase.checking.wearsGear)
        XCTAssertFalse(UpdateUpgradePhase.downloading.wearsGear)
        XCTAssertFalse(UpdateUpgradePhase.extracting.wearsGear)
        for phase in [UpdateUpgradePhase.installing, .retryingQuit, .waitingForWork,
                      .installsOnQuit, .done] {
            XCTAssertTrue(phase.wearsGear, "\(phase) must wear the kit")
        }
    }

    func testEachPhaseCarriesItsSymbolAndTint() {
        XCTAssertEqual(UpdateUpgradePhase.downloading.symbol, "arrow.down.circle.fill")
        XCTAssertEqual(UpdateUpgradePhase.extracting.symbol, "shippingbox.fill")
        XCTAssertEqual(UpdateUpgradePhase.installing.symbol, "sparkles")
        XCTAssertEqual(UpdateUpgradePhase.retryingQuit.symbol, "clock.fill")
        XCTAssertEqual(UpdateUpgradePhase.waitingForWork.symbol, "clock.fill")
        XCTAssertEqual(UpdateUpgradePhase.installsOnQuit.symbol, "checkmark.circle.fill")
        XCTAssertEqual(UpdateUpgradePhase.done.symbol, "checkmark.circle.fill")

        XCTAssertEqual(UpdateUpgradePhase.downloading.accent, .primary)
        XCTAssertEqual(UpdateUpgradePhase.extracting.accent, .primary)
        XCTAssertEqual(UpdateUpgradePhase.installing.accent, .primary)
        XCTAssertEqual(UpdateUpgradePhase.retryingQuit.accent, .warning)
        XCTAssertEqual(UpdateUpgradePhase.waitingForWork.accent, .warning)
        XCTAssertEqual(UpdateUpgradePhase.installsOnQuit.accent, .success)
        XCTAssertEqual(UpdateUpgradePhase.done.accent, .success)
    }

    /// The warning pill must paint the text token as its tint: `accentYellow` at
    /// 15% is too pale to read as a pill, and `testLowContrastTokensAreNotUsedAs
    /// Foreground` bans it as a foreground besides. The rest of the palette pairs
    /// are pinned numerically by `ContrastTests`.
    func testTheUpdatePillUsesTheTextTokenForItsWarnings() throws {
        let source = try phaseSource()
        XCTAssertTrue(source.contains("case .warning: return Theme.Colors.accentYellowText"),
                      "the warning accent must be accentYellowText")
        XCTAssertFalse(source.contains("Theme.Colors.accentYellow\n"),
                       "accentYellow is a fill token, not a pill accent")
    }

    // MARK: - Progress

    func testTheFractionIsClampedToTheBar() {
        let log = UpdateTerminalLog()
        log.reset()
        log.setProgress(0.42)
        XCTAssertEqual(log.progressFraction ?? -1, 0.42, accuracy: 0.0001)

        log.setProgress(1.7)
        XCTAssertEqual(log.progressFraction ?? -1, 1, accuracy: 0.0001,
                       "a fraction above 1 would draw the fill past its track")

        log.setProgress(-0.3)
        XCTAssertEqual(log.progressFraction ?? -1, 0, accuracy: 0.0001)

        log.setProgress(.nan)
        XCTAssertEqual(log.progressFraction ?? -1, 0,
                       "NaN reaching Int(fraction * 100) traps")
    }

    /// A step that is not measuring anything must not inherit the previous step's
    /// fraction: a bar frozen at the download's last percent would claim the
    /// extraction is nearly done the moment it starts.
    func testAStepStartClearsTheMeasuredFraction() {
        let log = UpdateTerminalLog()
        log.reset()
        log.setProgress(0.88)
        log.setPhase(.extracting)
        XCTAssertEqual(log.phase, .extracting)
        XCTAssertNil(log.progressFraction)

        log.setProgress(0.12)
        log.setPhase(.installing)
        XCTAssertNil(log.progressFraction)
        XCTAssertEqual(log.phase, .installing)
    }

    /// Re-reporting the step already showing is not a change: the retry badge taps
    /// once per report that opens a chain, not on every repeated report.
    func testRepeatingAPhaseIsNotAChange() {
        let log = UpdateTerminalLog()
        log.reset()
        log.setProgress(0.5)
        log.setPhase(.downloading)
        XCTAssertEqual(log.progressFraction ?? -1, 0.5, accuracy: 0.0001,
                       "a repeat of the current phase must not clear the bar")
    }

    func testResetStartsADownloadWithNothingMeasured() {
        let log = UpdateTerminalLog()
        log.reset()
        log.setProgress(0.6)
        log.setPhase(.extracting)
        log.reset()

        XCTAssertEqual(log.phase, .downloading)
        XCTAssertNil(log.progressFraction)
        XCTAssertTrue(log.isRunning)
        XCTAssertTrue(log.canCancel)
    }

    // MARK: - Target version

    func testTheTargetVersionOutlivesTheLogItWasSetFor() {
        let log = UpdateTerminalLog()
        log.setTargetVersion("3.0.19")
        log.reset()
        XCTAssertEqual(log.targetVersion, "3.0.19",
                       "a new download still installs the release the check found")
        log.setPhase(.downloading)
        XCTAssertEqual(log.targetVersion, "3.0.19")
    }

    func testClearingTheTargetVersionDropsTheStamp() {
        let log = UpdateTerminalLog()
        log.setTargetVersion("3.0.19")
        log.setTargetVersion(nil)
        XCTAssertNil(log.targetVersion)
    }

    // MARK: - Driver

    /// Each Sparkle callback moves the scene to its own step. Read from the
    /// driver's source because the callbacks need a live Sparkle session to fire,
    /// and a mapping that drifts silently is exactly what this catches.
    func testEveryCallbackMovesTheSceneToItsStep() throws {
        let source = try driverSource()
        let expected: [(String, [String])] = [
            ("showDownloadInitiated", ["updateLog.setPhase(.downloading)"]),
            ("showDownloadDidStartExtractingUpdate", ["updateLog.setPhase(.extracting)"]),
            ("showInstallingUpdate", ["updateLog.setPhase(.installing)",
                                      "updateLog.setPhase(.retryingQuit)"]),
            ("showRelaunchPostponed", ["updateLog.setPhase(.waitingForWork)"]),
            ("showRelaunchDeferredToQuit", ["updateLog.setPhase(.installsOnQuit)"]),
            ("showUpdateInstalledAndRelaunched", ["updateLog.setPhase(.done)"]),
            ("scheduleTerminationRetry", ["updateLog.setPhase(.installsOnQuit)"]),
        ]
        for (name, calls) in expected {
            let body = try body(of: name, in: source)
            for call in calls {
                XCTAssertTrue(body.contains(call), "\(name) must contain \(call)")
            }
        }
    }

    /// The release is named only when the user chose to install it, and dropped
    /// when the session ends: a stamp left behind would promise a version the app
    /// never installed.
    func testTheTargetVersionFollowsTheChoiceAndTheTeardown() throws {
        let source = try driverSource()
        let found = try body(of: "showUpdateFound", in: source)
        let set = try XCTUnwrap(found.range(of: "updateLog.setTargetVersion(version)"),
                                "install must name the release")
        let firstReply = try XCTUnwrap(found.range(of: "reply(.install)"),
                                       "the install reply must still follow")
        XCTAssertLessThan(set.lowerBound, firstReply.lowerBound,
                          "the version is set before Sparkle is told to install")
        XCTAssertTrue(found.contains("updateLog.setTargetVersion(nil)"),
                      "skip and later must drop the release")

        let teardown = try body(of: "dismissUpdateInstallation", in: source)
        XCTAssertTrue(teardown.contains("updateLog.setTargetVersion(nil)"),
                      "the teardown must drop the release")
    }

    /// The panel is the gear-bay sheet, titled for the upgrade, and still sized by
    /// the same width rule the termination tests pin.
    func testThePanelPresentsTheUpgradeSheet() throws {
        let source = try driverSource()
        let panel = try body(of: "presentLogPanel", in: source)
        XCTAssertTrue(panel.contains("UpdateUpgradeSheet(log: updateLog"),
                      "the panel draws the upgrade sheet")
        XCTAssertTrue(panel.contains("T(\"updates.upgrade.title\")"),
                      "the titlebar names the upgrade")
        XCTAssertTrue(panel.contains("Self.logPanelWidth(content: fitting.width"),
                      "the width rule is unchanged")
        XCTAssertFalse(source.contains("UpdateLogSheet"),
                       "the terminal log sheet is gone from the driver")
        XCTAssertFalse(source.contains("ProgressView()"),
                       "the checking panel draws the scene, not a spinner")
    }

    // MARK: - Sheet rules

    /// Cancel only while the download can be stopped; Done only once the run is
    /// over. Esc is the cancel shortcut, Return is Done's.
    func testTheSheetButtonsFollowTheRunState() throws {
        let source = try sheetSource()
        XCTAssertTrue(source.contains("if log.canOfferCancel {"),
                      "Cancel must be conditional on the download")
        XCTAssertTrue(source.contains(".disabled(log.isRunning)"),
                      "Done must stay disabled while anything runs")
        XCTAssertTrue(source.contains(".keyboardShortcut(.cancelAction)"),
                      "Cancel answers Esc")
        XCTAssertTrue(source.contains("KeyboardShortcut.defaultAction"),
                      "Done answers Return once enabled")
    }

    /// The log is folded away: closed by default, in a 96 pt mono box.
    func testTheTechnicalDetailsStartClosed() throws {
        let source = try sheetSource()
        XCTAssertTrue(source.contains("@State private var showsDetails = false"),
                      "the details fold must start closed")
        XCTAssertTrue(source.contains(".frame(height: 96)"),
                      "the details box keeps the brief's height")
        XCTAssertTrue(source.contains("Theme.Font.mono()"),
                      "the log renders in the mono face")
    }

    /// Reduce Motion turns every loop off. The scene's two colliders — the supply
    /// capsules and the assembly ring — are gated on it here, so a later edit
    /// cannot start them by accident.
    func testReduceMotionStopsTheLoops() throws {
        let source = try sceneSource()
        XCTAssertTrue(source.contains("paused: reduceMotion"),
                      "the scene pauses its timeline under Reduce Motion")
        XCTAssertTrue(source.contains("if phase == .downloading, !reduceMotion {"),
                      "no supply capsules under Reduce Motion")
        XCTAssertTrue(source.contains("let spin = reduceMotion ? 0"),
                      "the assembly ring stands still under Reduce Motion")
        XCTAssertTrue(source.contains("TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion))"),
                      "the checking radar pauses under Reduce Motion")
    }

    /// The whole scene is decoration: the sheet's text block is what VoiceOver
    /// reads, and the progress bar carries its own label.
    func testTheSceneIsHiddenFromVoiceOver() throws {
        let scene = try sceneSource()
        XCTAssertTrue(scene.contains(".accessibilityHidden(true)"),
                      "the scene must be hidden from VoiceOver")
        let sheet = try sheetSource()
        XCTAssertTrue(sheet.contains(".accessibilityLabel(Text(copy(\"updates.progress.accessibility_label\"")
                          || sheet.contains("updates.progress.accessibility_label"),
                      "the progress bar must name itself for VoiceOver")
        XCTAssertTrue(sheet.contains("Announcer.say(copy(phase.titleKey"),
                      "phase changes are announced once, from their own key")
    }

    // MARK: - Layout

    /// The sheet must lay out in every phase without a trap and with a usable
    /// height: a NaN frame or a nil width would only show up here, not in a source
    /// scan. The scene is measured through the same hosting view the panel uses.
    func testTheSheetLaysOutInEveryPhase() {
        for phase in UpdateUpgradePhase.allCases {
            let log = UpdateTerminalLog()
            log.reset()
            log.setPhase(phase)
            if phase.isSettled {
                log.finish()
            }
            let hosting = NSHostingView(rootView: UpdateUpgradeSheet(log: log,
                                                                     onCancel: {},
                                                                     onDone: {}))
            let size = hosting.fittingSize
            XCTAssertGreaterThan(size.width, 0, "\(phase) laid out with no width")
            // The stage alone is 168 pt, plus the phase block, the bar, the fold
            // and the buttons: under 300 means something collapsed.
            XCTAssertGreaterThanOrEqual(size.height, 300,
                                        "\(phase) laid out at \(size.height) pt, under the panel floor")
        }
    }

    // MARK: - Sources

    private func driverSource() throws -> String {
        try source("Sources/UpdaterUserDriver.swift")
    }

    private func phaseSource() throws -> String {
        try source("Sources/Features/Updates/UpdateUpgradePhase.swift")
    }

    private func sheetSource() throws -> String {
        try source("Sources/Features/Updates/UpdateUpgradeSheet.swift")
    }

    private func sceneSource() throws -> String {
        try source("Sources/Features/Updates/UpdateUpgradeScene.swift")
    }

    private func source(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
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
}
