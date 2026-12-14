@testable import EngineCore
@testable import EngineReport
import XCTest

/// The report is the product of a run, so these tests check the document's
/// invariants rather than its wording.
///
/// Spec: `docs/specs/report-format.md` §4.3. Every assertion below is a row of
/// that table — the whole point is that a report which violates one is refused by
/// the app as an invalid success.
final class ReportTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-report-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: - Fixture

    private func degradation(
        id: String = "webrequest-blocking-absent",
        state: ConversionReport.DegradationState = .degraded,
        confidence: ConversionReport.Confidence = .measured
    ) -> ConversionReport.Degradation {
        ConversionReport.Degradation(
            id: id,
            state: state,
            confidence: confidence,
            capability: "chrome.webRequest (blocking)",
            symptom: "Extension cài được nhưng không chặn được request nào.",
            files: ["background.js"],
            detail: "Safari không có webRequest blocking.",
            userImpact: "Quảng cáo mà extension này chặn sẽ hiện lại."
        )
    }

    private func transform(
        id: String = "mv3.service-worker",
        status: ConversionReport.TransformStatus = .applied,
        diffFraction: Double = 0.004,
        budgetFraction: Double = 0.05,
        postConditions: ConversionReport.TransformPostConditions = .init(
            parseCheck: .pass,
            idempotency: .pass,
            diffBudget: .pass
        )
    ) -> ConversionReport.Transform {
        ConversionReport.Transform(
            id: id,
            quirk: "mv2-background-page",
            status: status,
            files: ["manifest.json"],
            changes: status == .applied
                ? [
                    ConversionReport.Span(
                        file: "manifest.json",
                        range: 412..<450,
                        before: "\"page\": \"background.html\"",
                        after: "\"service_worker\": \"background.js\""
                    )
                ]
                : [],
            diffFraction: diffFraction,
            budgetFraction: budgetFraction,
            diffBytes: status == .applied ? 38 : 0,
            postConditions: postConditions
        )
    }

    private func makeReport(
        transforms: [ConversionReport.Transform]? = nil,
        degradations: [ConversionReport.Degradation]? = nil,
        issues: [ConversionReport.Issue] = [],
        permissions: ConversionReport.Permissions = .init()
    ) -> ConversionReport {
        ConversionReport(
            engine: .init(name: "vibeduck-engine", version: "1.0.0"),
            run: .init(
                id: "01JC4Z9K2M7Q8R3T5V6W7X8Y9Z",
                startedAt: "2026-11-19T09:41:02Z",
                durationMs: 38_412,
                input: .init(
                    path: "/Users/example/Downloads/foo-2.4.1.crx",
                    kind: "crx",
                    version: "2.4.1",
                    manifestVersion: 2
                ),
                output: .init(
                    appPath: "/Users/example/Applications/Foo.app",
                    bundleId: "com.agentduck.foo",
                    signed: "adhoc"
                )
            ),
            files: [
                .init(path: "manifest.json", read: true, changed: true, diffBytes: 38),
                .init(path: "content.js", read: true, changed: false, diffBytes: 0),
            ],
            transforms: transforms ?? [transform()],
            issues: issues,
            permissions: permissions,
            degradations: degradations ?? [degradation()],
            postConditions: .init(
                parseCheck: .init(passed: true, checked: 1, unavailable: []),
                idempotency: .init(passed: true, secondRunChanges: 0),
                diffBudget: .init(passed: true, filesOverBudget: [])
            ),
            unparsed: [],
            artifacts: [
                .init(kind: .app, path: "/Users/example/Applications/Foo.app", bundleID: "com.agentduck.foo", signed: true, adhoc: true),
                .init(kind: .report, path: "/tmp/CONVERSION_REPORT.json"),
            ]
        )
    }

    private func parsed(_ report: ConversionReport) throws -> [String: Any] {
        let data = try XCTUnwrap(report.json().serialized().data(using: .utf8))
        return try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any],
            "the report is not valid JSON"
        )
    }

    // MARK: - Invariants (§4.3)

    func testCaveatCountEqualsTheDegradationCount() throws {
        let report = makeReport(degradations: [degradation(), degradation(id: "background-state-loss")])

        XCTAssertEqual(report.verdict.caveatCount, 2)
        XCTAssertEqual(report.verdict.caveatCount, report.degradations.count)
    }

    func testAFailedTransformMakesTheRunNotConvertibleAndAlwaysSaysWhy() throws {
        let failed = transform(
            status: .failed,
            postConditions: .init(parseCheck: .fail, idempotency: .pass, diffBudget: .pass)
        )
        let report = makeReport(transforms: [failed], degradations: [])

        XCTAssertFalse(report.verdict.convertible)
        XCTAssertFalse(report.verdict.reasons.isEmpty, "no failure may exist without a reason")
        XCTAssertTrue(
            report.verdict.reasons.contains { $0.code == "failed.mv3.service-worker" },
            report.verdict.reasons.map(\.code).joined(separator: ", ")
        )
    }

    func testABlockingIssueMakesTheRunNotConvertible() throws {
        let report = makeReport(
            issues: [
                .init(
                    severity: .error,
                    category: "icons",
                    message: "manifest.json: icon 128 not found",
                    file: "manifest.json",
                    autoFixed: false,
                    blocking: true
                )
            ]
        )

        XCTAssertFalse(report.verdict.convertible)
        XCTAssertTrue(report.verdict.reasons.contains { $0.code == "blocking.icons" })
    }

    /// The diff budget is a condition, not a decoration: an applied transform
    /// that changed more than its allowance is a document the app must refuse.
    func testAnAppliedTransformNeverReportsMoreThanItsBudget() throws {
        let report = makeReport()
        let applied = try XCTUnwrap(report.transforms.first)

        XCTAssertLessThanOrEqual(applied.diffFraction, applied.budgetFraction)
    }

    // MARK: - The JSON form (§4.1)

    func testEveryRequiredSectionIsPresentEvenWhenEmpty() throws {
        let report = makeReport(transforms: [], degradations: [], permissions: .init())
        let object = try parsed(report)

        for key in [
            "v", "engine", "run", "verdict", "files", "transforms", "issues",
            "permissions", "degradations", "postConditions", "unparsed", "artifacts",
        ] {
            XCTAssertNotNil(object[key], "the report is missing \(key)")
        }

        // An empty array says "nothing changed". A missing key says "not known",
        // and those are different answers.
        XCTAssertEqual((object["transforms"] as? [Any])?.count, 0)
        XCTAssertEqual((object["degradations"] as? [Any])?.count, 0)
        XCTAssertEqual((object["unparsed"] as? [Any])?.count, 0)
        let permissions = try XCTUnwrap(object["permissions"] as? [String: Any])
        XCTAssertEqual((permissions["widened"] as? [Any])?.count, 0)
        XCTAssertEqual((permissions["dropped"] as? [Any])?.count, 0)
    }

    /// §3.4 and §3.5: `inferred` is marked in words, in both forms.
    func testAnInferredClaimIsMarkedAsAGuessInBothForms() throws {
        let report = makeReport(
            degradations: [degradation(id: "dynamic-rules-unverified", confidence: .inferred)]
        )

        let object = try parsed(report)
        let degradations = try XCTUnwrap(object["degradations"] as? [[String: Any]])
        XCTAssertEqual(degradations.first?["confidence"] as? String, "inferred")
        let reasons = try XCTUnwrap(
            (object["verdict"] as? [String: Any])?["reasons"] as? [[String: Any]]
        )
        XCTAssertEqual(reasons.first?["confidence"] as? String, "inferred")

        let markdown = report.markdown()
        XCTAssertTrue(markdown.contains("**phỏng đoán**"), markdown)
    }

    /// A nil optional field stays absent instead of becoming `null`, the same rule
    /// the event encoder follows.
    func testAnAbsentOptionalFieldIsNotWrittenAsNull() throws {
        let spotless = ConversionReport.Transform(
            id: "manifest.icons",
            status: .skipped,
            files: ["manifest.json"],
            changes: [],
            diffFraction: 0,
            budgetFraction: 0.05,
            diffBytes: 0,
            postConditions: .init(parseCheck: .pass, idempotency: .pass, diffBudget: .pass)
        )
        let report = makeReport(transforms: [spotless])

        let object = try parsed(report)
        let transforms = try XCTUnwrap(object["transforms"] as? [[String: Any]])
        XCTAssertNil(transforms.first?["quirk"])
        XCTAssertFalse(
            report.json().serialized().contains(":null"),
            "a nil field must be omitted, not written as null"
        )
    }

    // MARK: - The Markdown form (§5)

    func testTheConclusionIsTheFirstThingAfterTheTitle() throws {
        let lines = makeReport().markdown().split(separator: "\n", omittingEmptySubsequences: false)

        XCTAssertTrue(lines[0].hasPrefix("# "), String(lines[0]))
        XCTAssertTrue(
            lines[2].contains("**Convert được, kèm 1 caveat.**"),
            String(lines[2])
        )
    }

    func testEveryDegradationStatesWhatTheUserWillSee() throws {
        let markdown = makeReport().markdown()

        XCTAssertTrue(markdown.contains("*Bạn sẽ thấy:*"), markdown)
        XCTAssertTrue(markdown.contains("Quảng cáo mà extension này chặn sẽ hiện lại."), markdown)
    }

    func testTheMarkdownNamesTheArtifactsTheRunProduced() throws {
        let markdown = makeReport().markdown()

        XCTAssertTrue(markdown.contains("## Sản phẩm"), markdown)
        XCTAssertTrue(markdown.contains("/Users/example/Applications/Foo.app"), markdown)
        XCTAssertTrue(markdown.contains("ký ad-hoc"), markdown)
    }

    func testTheMarkdownListsEveryTransformWithItsConfidence() throws {
        let markdown = makeReport().markdown()

        XCTAssertTrue(markdown.contains("| Transform | File | Byte | Trạng thái | Độ tin cậy |"), markdown)
        XCTAssertTrue(markdown.contains("| mv3.service-worker | manifest.json | 412–450 | applied | đã đo |"), markdown)
    }

    // MARK: - Writing (§2)

    func testBothFormsAreWrittenSideBySideWithTheSameStem() throws {
        let report = makeReport()

        let written = try report.write(to: root)

        XCTAssertEqual(written.json.lastPathComponent, "CONVERSION_REPORT.json")
        XCTAssertEqual(written.markdown.lastPathComponent, "CONVERSION_REPORT.md")

        let json = try String(contentsOf: written.json, encoding: .utf8)
        let markdown = try String(contentsOf: written.markdown, encoding: .utf8)
        XCTAssertTrue(json.hasPrefix("{\"v\":1,"), json.prefix(40).description)
        XCTAssertTrue(markdown.hasPrefix("# "), markdown.prefix(40).description)
        XCTAssertEqual(markdown, report.markdown(), "the file is the rendered report, not a copy")
    }

    func testWritingCreatesTheDirectoryItIsGiven() throws {
        let nested = root.appendingPathComponent("reports/2026-11-19", isDirectory: true)

        let written = try makeReport().write(to: nested)

        XCTAssertTrue(FileManager.default.fileExists(atPath: written.json.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: written.markdown.path))
    }
}
