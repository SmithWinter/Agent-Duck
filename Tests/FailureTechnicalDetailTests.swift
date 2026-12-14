import XCTest
@testable import Vibeduck

/// The technical half of a failure: what a user pastes into a report, kept apart
/// from the user-facing summary and capped so the card stays readable.
final class FailureTechnicalDetailTests: XCTestCase {
    private let buildFailure = FailureReason(
        raw: "Xcode could not build the extension.",
        causeKey: "failure.cause.build_failed",
        fixKey: "failure.fix.build_failed",
        detail: "error: Signing for \"Foo\" requires a development team.")

    func testTheEngineReasonItsDetailAndStderrAllSurvive() throws {
        let log = [
            "$ vibeduck-engine --install",
            "Building (Foo)",
            "[stderr] error: no signing certificate found",
            "[stderr] note: using legacy build system",
            "✗ Exit 65.",
        ]

        let detail = try XCTUnwrap(FailureTechnicalDetail.make(failure: buildFailure, log: log))

        XCTAssertTrue(detail.contains("Xcode could not build the extension."))
        XCTAssertTrue(detail.contains("error: Signing for \"Foo\" requires a development team."))
        XCTAssertTrue(detail.contains("[stderr] error: no signing certificate found"))
        XCTAssertTrue(detail.contains("[stderr] note: using legacy build system"))
        XCTAssertTrue(detail.contains("✗ Exit 65."))
        // Progress lines are not technical detail; the log keeps them.
        XCTAssertFalse(detail.contains("Building (Foo)"))
        XCTAssertFalse(detail.contains("$ vibeduck-engine"))
    }

    /// The engine's message usually also reached the log. It is shown once.
    func testAReasonAlreadyInTheLogIsNotRepeated() throws {
        let log = ["Xcode could not build the extension.", "error: Signing for \"Foo\" requires a development team."]

        let detail = try XCTUnwrap(FailureTechnicalDetail.make(failure: buildFailure, log: log))
        let lines = detail.components(separatedBy: "\n")

        XCTAssertEqual(lines.filter { $0 == "Xcode could not build the extension." }.count, 1)
        XCTAssertEqual(lines.filter { $0.hasPrefix("error: Signing") }.count, 1)
    }

    func testNoTechnicalTraceMeansNoDetail() {
        XCTAssertNil(FailureTechnicalDetail.make(failure: nil, log: ["Building (Foo)", "Installed → /tmp/x"]))
    }

    /// A long run is capped: at most 20 lines and 1,200 characters, with the cut
    /// marked so a reader knows the log has more.
    func testTheDetailIsCappedAndSaysWhereItStops() throws {
        let log = (1...60).map { "[stderr] error: failure number \($0) with some padding to fill the line" }
        let detail = try XCTUnwrap(FailureTechnicalDetail.make(failure: nil, log: log))

        XCTAssertLessThanOrEqual(detail.components(separatedBy: "\n").count, FailureTechnicalDetail.maxLines)
        XCTAssertLessThanOrEqual(detail.count, FailureTechnicalDetail.maxCharacters)
        XCTAssertTrue(detail.hasSuffix("…"), "a cut detail must end with the marker")
    }

    func testOnlyFailureShapedLinesCount() {
        XCTAssertTrue(FailureTechnicalDetail.isTechnical("[stderr] anything"))
        XCTAssertTrue(FailureTechnicalDetail.isTechnical("✗ Exit 1."))
        XCTAssertTrue(FailureTechnicalDetail.isTechnical("error: bad"))
        XCTAssertTrue(FailureTechnicalDetail.isTechnical("Fatal: gone"))
        XCTAssertFalse(FailureTechnicalDetail.isTechnical("warning: slow"))
        XCTAssertFalse(FailureTechnicalDetail.isTechnical("Building (Foo)"))
    }
}
