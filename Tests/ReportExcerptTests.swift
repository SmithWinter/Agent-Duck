import XCTest
@testable import Vibeduck

/// The excerpt is what a form endpoint actually receives, so it has to fit, keep
/// the lines that explain a failure, and still read in the order the run wrote.
final class ReportExcerptTests: XCTestCase {
    /// A log that already fits is left alone: cutting it would only lose lines.
    func testShortLogComesBackWhole() {
        let lines = (0..<20).map { "line \($0)" }

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertEqual(excerpt.kept, lines)
        XCTAssertEqual(excerpt.dropped, 0)
    }

    /// A log at exactly the limit still fits, so nothing is dropped.
    func testLogAtTheLimitIsNotCut() {
        let lines = (0..<ReportExcerpt.limit).map { "line \($0)" }

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertEqual(excerpt.kept.count, ReportExcerpt.limit)
        XCTAssertEqual(excerpt.dropped, 0)
    }

    /// The whole point: a long run is cut to something a form endpoint accepts.
    func testLongLogIsCutToTheLimit() {
        let lines = (0..<5_000).map { "line \($0)" }

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertLessThanOrEqual(excerpt.kept.count, ReportExcerpt.limit)
        XCTAssertGreaterThan(excerpt.dropped, 0)
        XCTAssertEqual(excerpt.kept.count + excerpt.dropped, lines.count)
    }

    /// A failure in the middle of a long run is the line the report exists for.
    func testErrorLinesInTheMiddleAreKept() {
        var lines = (0..<2_000).map { "line \($0)" }
        lines[1_000] = "error: signing failed for Dark Reader"
        lines[1_500] = "FAILED: the build stopped"

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertTrue(excerpt.kept.contains("error: signing failed for Dark Reader"), excerpt.kept.debugDescription)
        XCTAssertTrue(excerpt.kept.contains("FAILED: the build stopped"), excerpt.kept.debugDescription)
    }

    /// The head says what was asked for and the tail says how it ended, so both
    /// ends survive a cut.
    func testHeadAndTailAreKept() {
        let lines = (0..<2_000).map { "line \($0)" }

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertEqual(Array(excerpt.kept.prefix(ReportExcerpt.headLines)),
                       Array(lines.prefix(ReportExcerpt.headLines)))
        XCTAssertEqual(Array(excerpt.kept.suffix(ReportExcerpt.tailLines)),
                       Array(lines.suffix(ReportExcerpt.tailLines)))
    }

    /// An excerpt that reordered itself would read as a run that never happened.
    func testOriginalOrderIsPreserved() {
        var lines = (0..<2_000).map { "line \($0)" }
        lines[900] = "warning: deprecated API"
        lines[1_200] = "error: cannot write the output"

        let excerpt = ReportExcerpt.keyLines(from: lines)

        let positions = excerpt.kept.compactMap { lines.firstIndex(of: $0) }
        XCTAssertEqual(positions, positions.sorted(), excerpt.kept.debugDescription)
    }

    /// A line that is both in the head and carries a signal is one line, not two.
    func testNoLineAppearsTwice() {
        var lines = (0..<2_000).map { "line \($0)" }
        lines[0] = "error: the first line already failed"
        lines[1_999] = "error: and so did the last"

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertEqual(excerpt.kept.count, Set(excerpt.kept).count, excerpt.kept.debugDescription)
    }

    /// A run that failed on every line matches more than the limit. The tail is
    /// where the run ends, so the tail is what survives.
    func testAnExcerptThatStillOverflowsKeepsItsTail() {
        let lines = (0..<2_000).map { "error: line \($0) failed" }

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertEqual(excerpt.kept.count, ReportExcerpt.limit)
        XCTAssertEqual(excerpt.kept.last, lines.last)
        XCTAssertEqual(excerpt.dropped, lines.count - ReportExcerpt.limit)
    }

    /// The signals are matched without regard to case, and the marks the tools use
    /// count as signals too.
    func testSignalsMatchRegardlessOfCase() {
        var lines = (0..<2_000).map { "line \($0)" }
        lines[800] = "Fatal: the engine refused to start"
        lines[900] = "✗ the extension could not be read"
        lines[1_000] = "× the signature was denied"

        let excerpt = ReportExcerpt.keyLines(from: lines)

        XCTAssertTrue(excerpt.kept.contains("Fatal: the engine refused to start"), excerpt.kept.debugDescription)
        XCTAssertTrue(excerpt.kept.contains("✗ the extension could not be read"), excerpt.kept.debugDescription)
        XCTAssertTrue(excerpt.kept.contains("× the signature was denied"), excerpt.kept.debugDescription)
    }

    /// The whole report, not just the excerpt, has to fit a form endpoint. A long
    /// run is the case that would break it, so the report built from one is measured
    /// here: the cut keeps it far under the limit, and the header says what was left
    /// out rather than dropping lines silently.
    func testReportStaysSmallForALongRun() {
        var log = (0..<4_990).map { "CompileSwift normal arm64 /build/Sources/File\($0).swift" }
        log.append("error: signing failed for Dark Reader")
        log.append("error: the build stopped")
        log.append("** BUILD FAILED **")
        log.append("exit code 1")
        let input = DiagnosticsExport.Input(appVersion: "2.0.7-beta",
                                            build: "2.0.7",
                                            macOS: "26.1",
                                            arch: "arm64",
                                            engineVersion: "1.18.0",
                                            xcodeStatus: "ready",
                                            signingTeam: nil,
                                            records: [],
                                            issues: [:],
                                            log: log,
                                            menuBar: [])

        let report = DiagnosticsExport.report(input)

        XCTAssertLessThan(report.utf8.count, 16_384, "a form endpoint takes a bounded payload")
        XCTAssertTrue(report.contains("omitted"), report)
    }
}
