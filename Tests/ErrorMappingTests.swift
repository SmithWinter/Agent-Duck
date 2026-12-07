import XCTest
@testable import Vibeduck

/// The CLI's `✗` lines become a plain cause and next step when the table knows
/// them, and keep the CLI's own words otherwise.
@MainActor
final class ErrorMappingTests: XCTestCase {
    func testKnownFailureMapsToItsCauseAndFix() throws {
        let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: "✗ Build failed. See output above."))
        XCTAssertEqual(reason.raw, "Build failed. See output above.")
        XCTAssertEqual(reason.causeKey, "failure.cause.build_failed")
        XCTAssertEqual(reason.fixKey, "failure.fix.build_failed")
    }

    func testEachKnownPrefixMapsToItsOwnKeys() throws {
        let cases: [(line: String, cause: String, fix: String)] = [
            ("✗ Packager did not produce an Xcode project.", "failure.cause.packager", "failure.fix.packager"),
            ("✗ Bundle identifier mismatch in the built app: Safari would register the wrong extension.",
             "failure.cause.bundle_id", "failure.fix.retry_or_report"),
            ("✗ Input not found: /Users/me/Downloads/a b.zip", "failure.cause.input_missing", "failure.fix.input_missing"),
            ("✗ Conversion did not complete. See messages above.", "failure.cause.incomplete", "failure.fix.retry_or_report"),
        ]
        for testCase in cases {
            let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: testCase.line), testCase.line)
            XCTAssertEqual(reason.causeKey, testCase.cause, testCase.line)
            XCTAssertEqual(reason.fixKey, testCase.fix, testCase.line)
        }
    }

    func testUnknownFailureKeepsTheCLIWordsWithoutKeys() throws {
        let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: "✗ Something new went wrong."))
        XCTAssertEqual(reason.raw, "Something new went wrong.")
        XCTAssertNil(reason.causeKey)
        XCTAssertNil(reason.fixKey)
        XCTAssertEqual(ConverterViewModel.failureText(for: reason), "Something new went wrong.")
    }

    /// A contract error the copy tables don't know still shows the engine's
    /// `detail` on the card, so a generic message stays diagnosable.
    func testUnknownFailureAppendsTheEngineDetail() throws {
        let reason = FailureReason(raw: "cannot read the archive",
                                   causeKey: nil, fixKey: nil,
                                   detail: "/tmp/ext.zip: notAnArchive")
        XCTAssertEqual(
            ConverterViewModel.failureText(for: reason),
            "cannot read the archive — /tmp/ext.zip: notAnArchive"
        )
    }

    func testInputUnreadableHasCopyInBothModes() throws {
        for key in ["failure.cause.input_unreadable", "failure.fix.input_unreadable"] {
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.standard), "standard copy missing: \(key)")
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.agent), "agent copy missing: \(key)")
        }
    }

    func testPrefixMustStartTheReason() {
        // A known phrase inside a longer line is a different message.
        let reason = ConverterViewModel.errorReason(in: "✗ The Build failed earlier")
        XCTAssertNil(reason?.causeKey)
    }

    func testOnlyLinesStartingWithTheMarkAreReasons() {
        XCTAssertNil(ConverterViewModel.errorReason(in: "Build failed. See output above."))
        XCTAssertNil(ConverterViewModel.errorReason(in: "→ Building (ad-hoc signed) …"))
        XCTAssertNil(ConverterViewModel.errorReason(in: "✗"))
        XCTAssertNil(ConverterViewModel.errorReason(in: "✗    "))
        XCTAssertNil(ConverterViewModel.errorReason(in: ""))
    }

    func testLeadingWhitespaceBeforeTheMarkIsIgnored() throws {
        let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: "   ✗ Build failed. See output above."))
        XCTAssertEqual(reason.causeKey, "failure.cause.build_failed")
    }

    func testExitStatusIsNotAKnownReason() throws {
        let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: "✗ Exit 1."))
        XCTAssertNil(reason.causeKey)
    }

    func testKnownFailureTextIsPlainAndComplete() throws {
        let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: "✗ Build failed. See output above."))
        let text = ConverterViewModel.failureText(for: reason)
        XCTAssertNotEqual(text, reason.raw)
        XCTAssertFalse(text.contains("failure."), "a copy key leaked into the card: \(text)")
        XCTAssertFalse(text.isEmpty)
    }

    func testEveryMappedKeyHasCopyInBothModes() throws {
        let lines = [
            "✗ Build failed. See output above.",
            "✗ Packager did not produce an Xcode project.",
            "✗ Bundle identifier mismatch in the built app: x.",
            "✗ Input not found: /x",
            "✗ Conversion did not complete. See messages above.",
        ]
        for line in lines {
            let reason = try XCTUnwrap(ConverterViewModel.errorReason(in: line), line)
            for key in [reason.causeKey, reason.fixKey].compactMap({ $0 }) {
                XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.standard), "standard copy missing: \(key)")
                XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.agent), "agent copy missing: \(key)")
            }
        }
    }
}
