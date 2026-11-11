import XCTest
@testable import Vibeduck

/// Covers the log excerpt a report carries: the tail window, and the redaction
/// that keeps the account name out of a file handed to someone else. The flags
/// and the team id have to survive it — they are what the report is read for.
final class LogRedactorTests: XCTestCase {
    // MARK: - Redaction

    /// The engine's own command line starts with the input path, so this is the
    /// line every report carries.
    func testLogLineKeepsTheFlagsAndDropsThePath() {
        let text = LogRedactor.text(from: ["$ viaduct /Users/a/Downloads/x.crx --install --team ABC"])

        XCTAssertTrue(text.contains("<path>"), text)
        XCTAssertFalse(text.contains("/Users/"), text)
        XCTAssertTrue(text.contains("--install"), text)
        XCTAssertTrue(text.contains("--team ABC"), text)
    }

    func testHomeRelativePathIsReplaced() {
        XCTAssertEqual(LogRedactor.text(from: ["~/Downloads/x.crx"]), "<path>")
    }

    /// A path glued to a flag is still a path, and the flag has to stay readable.
    func testPathAfterAnEqualsSignIsReplaced() {
        XCTAssertEqual(LogRedactor.text(from: ["--flag=/some/path"]), "--flag=<path>")
    }

    /// The report links to the releases repository, so its URL must come through
    /// untouched — the slashes in it are not a path.
    func testURLSurvivesUnchanged() {
        let line = "https://github.com/SmithWinter/Vibeduck-releases"

        XCTAssertEqual(LogRedactor.text(from: [line]), line)
    }

    func testTeamIdSurvivesUnchanged() {
        XCTAssertEqual(LogRedactor.text(from: ["--team ABC123"]), "--team ABC123")
    }

    /// A path with a space in it is quoted by the shell, and the quotes go with it.
    func testQuotedPathWithASpaceIsReplaced() {
        XCTAssertEqual(LogRedactor.text(from: [#""/Users/a b/x.crx""#]), "<path>")
    }

    /// The engine's command line is built by joining arguments with spaces, so a
    /// path with a space in it reaches the log unquoted. Stopping at the first
    /// space would leave `Reader.crx` behind.
    func testUnquotedPathWithASpaceIsReplaced() {
        let text = LogRedactor.text(from: ["$ viaduct /Users/a/Dark Reader.crx --install --team ABC"])

        XCTAssertTrue(text.contains("<path>"), text)
        XCTAssertFalse(text.contains("Reader.crx"), text)
        XCTAssertFalse(text.contains("/Users/"), text)
        XCTAssertTrue(text.contains("--install"), text)
        XCTAssertTrue(text.contains("--team ABC"), text)
    }

    /// The price of the rule above: with no flag to stop at, the rest of the line
    /// goes with the path. Losing a word beats leaking the account name.
    func testPathWithNoFlagAfterItTakesTheRestOfTheLine() {
        XCTAssertEqual(LogRedactor.text(from: ["error: /Users/a/b.crx not found"]), "error: <path>")
    }

    func testLineWithoutAPathIsUnchanged() {
        let line = "engine exited with code 1"

        XCTAssertEqual(LogRedactor.text(from: [line]), line)
    }

    // MARK: - The window

    func testLimitKeepsTheNewestLines() {
        let lines = (0..<300).map { "line \($0)" }

        let out = LogRedactor.text(from: lines, limit: 200).components(separatedBy: "\n")

        XCTAssertEqual(out.count, 200)
        XCTAssertEqual(out.first, "line 100", "the oldest hundred should be gone")
        XCTAssertEqual(out.last, "line 299")
    }

    func testDefaultLimitIsTheReportTail() {
        let lines = (0..<300).map { "line \($0)" }

        XCTAssertEqual(LogRedactor.defaultLimit, 200)
        XCTAssertEqual(LogRedactor.text(from: lines).components(separatedBy: "\n").count, 200)
    }

    func testEmptyInputIsEmpty() {
        XCTAssertEqual(LogRedactor.text(from: []), "")
    }
}
