import XCTest
@testable import Vibeduck

/// The fallback report: what the form was going to post, written to a file when
/// the request did not go through.
///
/// The sheet tells the user the report is saved. That sentence is only true if the
/// file carries what the user typed — the title and the body are the parts nobody
/// else can supply — so the file and the payload are built from the same fields.
@MainActor
final class ReportStoreTests: XCTestCase {
    // MARK: - The saved text

    func testSavedReportCarriesTheTitleWhatHappenedAndTheStats() {
        let text = ReportStore.text(title: "Conversion failed for Demo",
                                    whatHappened: "It stopped at signing.",
                                    entries: [stat()],
                                    report: "Agent Duck Diagnostics\nGenerated: 2026-12-14")

        XCTAssertTrue(text.contains("Conversion failed for Demo"), text)
        XCTAssertTrue(text.contains("It stopped at signing."), text)
        XCTAssertTrue(text.contains("eifflpmocdbdmepbjaopkkhbfmdgijcc"), text)
        XCTAssertTrue(text.contains("Agent Duck Diagnostics"), text)
    }

    /// A body the user left empty is not an empty heading in the file.
    func testSavedReportOmitsAnEmptyWhatHappened() {
        let text = ReportStore.text(title: "Conversion failed",
                                    whatHappened: "   \n",
                                    entries: [],
                                    report: "Agent Duck Diagnostics")

        XCTAssertFalse(text.contains("What happened"), text)
    }

    /// The point of the fallback: the file is the report the form would have sent.
    /// A field the user filled in and the file lost is the bug this pins.
    func testSavedReportAndPayloadCarryTheSameUserFields() throws {
        let title = "Failed at /Users/duc/Desktop/Ext"
        let whatHappened = "The engine stopped after the transform stage."
        let entries = [stat()]

        let payload = ReportUploader.payload(title: title,
                                            whatHappened: whatHappened,
                                            entries: entries,
                                            report: "Agent Duck Diagnostics")
        let text = ReportStore.text(title: title,
                                    whatHappened: whatHappened,
                                    entries: entries,
                                    report: "Agent Duck Diagnostics")

        // The subject is redacted and capped before it travels either way.
        let subject = try XCTUnwrap(payload["title"])
        XCTAssertEqual(subject, "Failed at <path>")
        XCTAssertTrue(text.contains(subject), text)

        XCTAssertEqual(payload["whatHappened"], whatHappened)
        XCTAssertTrue(text.contains(whatHappened), text)

        let stats = try XCTUnwrap(payload["stats"])
        XCTAssertTrue(text.contains(stats), text)
    }

    // MARK: - Helpers

    private func stat() -> ConversionStat {
        ConversionStat(day: "2026-11-10",
                       appVersion: "2.0.10-beta",
                       build: "2.0.10",
                       macOS: "26.1",
                       arch: "arm64",
                       engineVersion: "1.18.0",
                       outcome: .failed,
                       failureKind: "build_failed",
                       compatibility: nil,
                       chromeId: "eifflpmocdbdmepbjaopkkhbfmdgijcc",
                       extensionVersion: "4.7.1",
                       source: .store,
                       adHoc: false,
                       debug: false,
                       seconds: 12)
    }
}
