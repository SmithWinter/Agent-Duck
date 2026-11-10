import XCTest
@testable import Vibeduck

/// Covers the diagnostics report the Help menu writes: the five sections, the
/// wording for a missing engine and a missing signing team, the per-extension
/// problem line, and the 200-line log tail. `report(_:)` takes its state as an
/// argument, so none of these touch the running app.
final class DiagnosticsExportTests: XCTestCase {
    func testReportCarriesEverySection() {
        let text = DiagnosticsExport.report(input())

        for header in ["App\n", "Engine\n", "Xcode\n", "Extensions (", "Recent log (last 200 lines)"] {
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

    func testLogKeepsOnlyTheLastTwoHundredLines() {
        let log = (0..<250).map { "log line \($0)" }
        let text = DiagnosticsExport.report(input(log: log))

        let kept = text.components(separatedBy: "\n").filter { $0.contains("log line ") }
        XCTAssertEqual(kept.count, 200, text)
        XCTAssertFalse(text.contains("log line 49\n"), text)
        XCTAssertTrue(text.contains("log line 50\n"), text)
        XCTAssertTrue(text.contains("log line 249"), text)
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
                       log: [String] = ["converting Dark Reader"]) -> DiagnosticsExport.Input {
        DiagnosticsExport.Input(appVersion: appVersion, build: build, macOS: macOS, arch: arch,
                                engineVersion: engineVersion, xcodeStatus: xcodeStatus,
                                signingTeam: signingTeam, records: records, issues: issues, log: log)
    }

    private func record(_ name: String) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: nil,
                         installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                         adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
    }
}
