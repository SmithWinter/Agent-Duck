import XCTest

/// `scripts/check-docs-anchors` is the gate step that keeps docs/ quoting lines
/// that really exist. These tests pin the two mistakes it exists to catch — an
/// anchor that lost its colon, and one past the end of the file it names — and
/// that the checked-in docs pass it, because a lint that never fails proves
/// nothing.
final class DocsAnchorLintTests: XCTestCase {
    /// The repository root, found from this file so the test reads the
    /// checked-in scripts and docs rather than a build copy of them.
    private static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static let script = repo.appendingPathComponent("scripts/check-docs-anchors")

    private struct LintResult {
        let status: Int32
        let output: String
    }

    private func lint(root: URL) throws -> LintResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-I", Self.script.path, "--root", root.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return LintResult(status: process.terminationStatus,
                          output: String(decoding: data, as: UTF8.self))
    }

    /// A throwaway tree with one doc and, when given, one source file of `lines`
    /// lines. `docPath` is relative to the temp root so a test can place the doc
    /// under `docs/adr/` and get the historical-record treatment.
    private func fixture(docPath: String, text: String,
                         source: (path: String, lines: Int)? = nil) throws -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("docs-anchors-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        let doc = root.appendingPathComponent(docPath)
        try FileManager.default.createDirectory(at: doc.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try text.write(to: doc, atomically: true, encoding: .utf8)

        if let source {
            let file = root.appendingPathComponent(source.path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let body = Array(repeating: "let value = 1", count: source.lines)
                .joined(separator: "\n") + "\n"
            try body.write(to: file, atomically: true, encoding: .utf8)
        }
        return root
    }

    func testTheCheckedInDocsPassTheLint() throws {
        let result = try lint(root: Self.repo)
        XCTAssertEqual(result.status, 0, result.output)
        XCTAssertTrue(result.output.contains("ok docs anchors hold"), result.output)
    }

    func testAnAnchorThatLostItsColonIsRejected() throws {
        let root = try fixture(docPath: "docs/features/demo.md",
                               text: "Xem `Sources/Core/Demo.swift42` để biết.\n",
                               source: ("Sources/Core/Demo.swift", 10))
        let result = try lint(root: root)
        XCTAssertEqual(result.status, 1, result.output)
        XCTAssertTrue(result.output.contains("docs/features/demo.md:1"), result.output)
        XCTAssertTrue(result.output.contains("no colon after '.swift'"), result.output)
    }

    func testAnAnchorPastTheEndOfItsFileIsRejected() throws {
        let root = try fixture(docPath: "docs/features/demo.md",
                               text: "Xem `Sources/Core/Demo.swift:12` để biết.\n",
                               source: ("Sources/Core/Demo.swift", 3))
        let result = try lint(root: root)
        XCTAssertEqual(result.status, 1, result.output)
        XCTAssertTrue(result.output.contains("docs/features/demo.md:1"), result.output)
        XCTAssertTrue(result.output.contains("past the end of the file"), result.output)
        XCTAssertTrue(result.output.contains("Sources/Core/Demo.swift has 3"), result.output)
    }

    func testARangeWhoseEndIsOutsideTheFileIsRejected() throws {
        let root = try fixture(docPath: "docs/features/demo.md",
                               text: "Xem `Sources/Core/Demo.swift:2-9` để biết.\n",
                               source: ("Sources/Core/Demo.swift", 5))
        let result = try lint(root: root)
        XCTAssertEqual(result.status, 1, result.output)
        XCTAssertTrue(result.output.contains("Demo.swift:2-9"), result.output)
    }

    func testADeletedSourceInAHistoricalRecordWarnsButPasses() throws {
        let root = try fixture(docPath: "docs/adr/0009-gone.md",
                               text: "Quyết định dựa trên `Sources/Core/Deleted.swift:6`.\n")
        let result = try lint(root: root)
        XCTAssertEqual(result.status, 0, result.output)
        XCTAssertTrue(result.output.contains("warning:"), result.output)
        XCTAssertTrue(result.output.contains("no such file"), result.output)
    }

    func testADeletedSourceInAFeatureDocIsAnError() throws {
        let root = try fixture(docPath: "docs/features/demo.md",
                               text: "Xem `Sources/Core/Deleted.swift:6` để biết.\n")
        let result = try lint(root: root)
        XCTAssertEqual(result.status, 1, result.output)
        XCTAssertTrue(result.output.contains("error:"), result.output)
        XCTAssertTrue(result.output.contains("no such file"), result.output)
    }
}
