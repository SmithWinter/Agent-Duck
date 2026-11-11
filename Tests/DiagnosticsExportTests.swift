import XCTest
@testable import Vibeduck

/// Covers the diagnostics report the Help menu writes and the mail path attaches:
/// the five sections, the wording for a missing engine and a missing signing team,
/// the per-extension problem line, the whole log, and the redaction that keeps the
/// log's absolute paths and the account name out of the file. `report(_:)` takes
/// its state as an argument, so none of these touch the running app.
final class DiagnosticsExportTests: XCTestCase {
    func testReportCarriesEverySection() {
        let text = DiagnosticsExport.report(input())

        for header in ["App\n", "Engine\n", "Xcode\n", "Extensions (", "Log (1 line)"] {
            XCTAssertTrue(text.contains(header), "missing \(header.debugDescription) in:\n\(text)")
        }
    }

    func testMissingEngineReadsAsNotInstalled() {
        let text = DiagnosticsExport.report(input(engineVersion: nil))

        XCTAssertTrue(text.contains("Version: not installed"), text)
    }

    func testMissingSigningTeamReadsAsNone() {
        let text = DiagnosticsExport.report(input(signingTeam: nil))

        XCTAssertTrue(text.contains("Signing team: none"), text)
    }

    func testHealthyRecordReadsOkAndAProblemRecordNamesIt() {
        let healthy = record("Dark Reader")
        let broken = record("1Password")
        let text = DiagnosticsExport.report(input(records: [healthy, broken],
                                                  issues: [broken.id: .adHoc]))

        let healthyLine = text.components(separatedBy: "\n").first { $0.contains(healthy.name) }
        XCTAssertEqual(healthyLine?.hasSuffix("ok"), true, text)
        XCTAssertTrue(text.contains("adHoc: "), text)
        XCTAssertTrue(text.contains(ExtensionResigner.Health.adHoc.problem), text)
    }

    /// A log that already fits is carried whole: there is nothing to gain by
    /// cutting a report that a form endpoint accepts as it is.
    func testLogCarriesEveryLine() {
        let log = (0..<250).map { "log line \($0)" }
        let text = DiagnosticsExport.report(input(log: log))

        let kept = text.components(separatedBy: "\n").filter { $0.contains("log line ") }
        XCTAssertEqual(kept.count, 250, text)
        XCTAssertTrue(text.contains("log line 0\n"), text)
        XCTAssertTrue(text.contains("log line 249"), text)
    }

    /// The header says how many lines follow, so it has to match what is there.
    func testLogHeaderCountsTheLinesItCarries() {
        let text = DiagnosticsExport.report(input(log: (0..<250).map { "log line \($0)" }))

        XCTAssertTrue(text.contains("Log (250 lines)"), text)
        XCTAssertFalse(text.contains("last 200"), text)
    }

    func testEmptyLogSaysSo() {
        let text = DiagnosticsExport.report(input(log: []))

        XCTAssertTrue(text.contains("Log (0 lines)\n  (empty)"), text)
    }

    /// A cut log says how much it left out, so the reader knows the report is an
    /// excerpt and not the whole run.
    func testCutLogHeaderSaysHowManyLinesWereOmitted() {
        let log = (0..<2_000).map { "log line \($0)" }
        let text = DiagnosticsExport.report(input(log: log))

        let kept = text.components(separatedBy: "\n").filter { $0.contains("log line ") }
        XCTAssertEqual(kept.count, ReportExcerpt.headLines + ReportExcerpt.tailLines, text)
        XCTAssertTrue(text.contains("Log (2000 lines, \(2_000 - kept.count) omitted)"), text)
    }

    func testLogCarriesNoAbsolutePath() {
        let log = ["$ viaduct /Users/someone/Projects/extensions/Dark Reader.crx --install --team ABCDE12345"]
        let text = DiagnosticsExport.report(input(log: log))

        XCTAssertFalse(text.contains("/Users/"), text)
        XCTAssertFalse(text.contains("someone"), text)
        XCTAssertTrue(text.contains("<path>"), text)
        XCTAssertTrue(text.contains("--install"), text)
        XCTAssertTrue(text.contains("--team ABCDE12345"), text)
    }

    func testMenuBarEventsAreListedOldestFirst() {
        let text = DiagnosticsExport.report(input(menuBar: ["0.4s ago  menu began tracking",
                                                            "0.1s ago  menu ended tracking"]))

        XCTAssertTrue(text.contains("Menu bar (last 2 events)"), text)
        let began = text.range(of: "menu began tracking")
        let ended = text.range(of: "menu ended tracking")
        XCTAssertNotNil(began, text)
        XCTAssertNotNil(ended, text)
        if let began, let ended {
            XCTAssertLessThan(began.lowerBound, ended.lowerBound, text)
        }
    }

    func testEmptyMenuBarSaysSo() {
        let text = DiagnosticsExport.report(input(menuBar: []))

        XCTAssertTrue(text.contains("Menu bar (last 0 events)"), text)
        XCTAssertTrue(text.contains("  (empty)"), text)
    }

    // MARK: - Fixtures

    private func input(appVersion: String = "2.0.2",
                       build: String = "2.0.2",
                       macOS: String = "14.5",
                       arch: String = "arm64",
                       engineVersion: String? = "1.4.2",
                       xcodeStatus: String = "ready",
                       signingTeam: String? = "ABCDE12345",
                       records: [ConversionRecord] = [],
                       issues: [ConversionRecord.ID: ExtensionResigner.Health] = [:],
                       log: [String] = ["converting Dark Reader"],
                       menuBar: [String] = []) -> DiagnosticsExport.Input {
        DiagnosticsExport.Input(appVersion: appVersion, build: build, macOS: macOS, arch: arch,
                                engineVersion: engineVersion, xcodeStatus: xcodeStatus,
                                signingTeam: signingTeam, records: records, issues: issues, log: log,
                                menuBar: menuBar)
    }

    private func record(_ name: String) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: nil,
                         installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                         adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
    }
}
