import XCTest
@testable import Vibeduck

/// The buffer behind the update terminal panel: the in-place progress line has to
/// name a percentage, lines have to survive the capacity trim, and finishing has to
/// leave the run stopped so the panel's done button comes back.
@MainActor
final class UpdateTerminalLogTests: XCTestCase {
    func testProgressLineNamesThePercentInEveryMode() {
        // The line goes through String(format:), so a brace placeholder would come
        // out on screen literally — "$ Downloaded {0}%" — and never name a percent.
        for mode in [AppMode.standard, AppMode.agent] {
            let text = Vibeduck.copy("updates.log.progress", mode: mode, args: [NSString(string: "42")])
            XCTAssertTrue(text.contains("42%"), "no percent in \(mode): \(text)")
            XCTAssertFalse(text.contains("{"), "brace placeholder in \(mode): \(text)")
        }
    }

    func testSetProgressWritesThePercentIntoTheRenderedLine() {
        let log = UpdateTerminalLog()
        log.reset()
        log.setProgress(0.42)
        XCTAssertEqual(log.displayLines.last?.contains("42%"), true,
                       "the progress line does not name the percent: \(log.displayLines.last ?? "nil")")
    }

    func testSetProgressRewritesOnlyWhenThePercentChanges() {
        let log = UpdateTerminalLog()
        log.reset()
        log.setProgress(0.421)
        let first = log.displayLines.last
        log.setProgress(0.424)
        XCTAssertEqual(log.displayLines.last, first, "a fraction that rounds to the same percent rewrote the line")
        log.setProgress(0.44)
        XCTAssertNotEqual(log.displayLines.last, first)
        XCTAssertEqual(log.displayLines.last?.contains("44%"), true)
    }

    func testDisplayLinesPutsTheProgressLineAfterTheBufferedLines() {
        let log = UpdateTerminalLog()
        log.reset()
        log.append("$ a")
        log.append("$ b")
        XCTAssertEqual(log.displayLines, ["$ a", "$ b"])

        log.setProgress(0.5)
        XCTAssertEqual(log.displayLines.count, 3)
        XCTAssertEqual(Array(log.displayLines.prefix(2)), ["$ a", "$ b"])
        XCTAssertEqual(log.displayLines.last?.contains("50%"), true)

        log.clearProgress()
        XCTAssertEqual(log.displayLines, ["$ a", "$ b"])
    }

    func testAppendKeepsTheTailWhenTheBufferIsFull() {
        let log = UpdateTerminalLog()
        log.reset()
        for i in 0..<450 { log.append("line \(i)") }
        XCTAssertEqual(log.lines.count, 400)
        XCTAssertEqual(log.lines.first, "line 50")
        XCTAssertEqual(log.lines.last, "line 449")
    }

    func testFinishAppendsTheLastLineAndStopsTheRun() {
        let log = UpdateTerminalLog()
        log.reset()
        log.append("$ installing")
        log.setProgress(0.8)
        log.finish("$ done")

        XCTAssertFalse(log.isRunning)
        XCTAssertEqual(log.lines.last, "$ done")
        XCTAssertEqual(log.displayLines.last, "$ done", "a finished run still renders a progress line")
    }

    /// The panel's cancel button must only exist while the download can still be
    /// cancelled: `reset` re-arms it, past-download phases drop it, and a finished
    /// run never brings it back.
    func testCanCancelSpansOnlyTheDownloadPhase() {
        let log = UpdateTerminalLog()
        log.reset()
        XCTAssertTrue(log.canCancel)

        log.setCanCancel(false)
        XCTAssertFalse(log.canCancel)

        log.finish()
        XCTAssertFalse(log.canCancel)

        log.reset()
        XCTAssertTrue(log.canCancel)
    }

    /// The panel's cancel offer is a rule of the log, not of the view: it needs a
    /// running log *and* a live download phase. Past extraction the Sparkle
    /// cancellation closure is spent, and a finished run never offers cancel.
    func testCanOfferCancelOnlyWhileADownloadRuns() {
        let log = UpdateTerminalLog()
        log.reset()
        XCTAssertTrue(log.canOfferCancel)

        log.setCanCancel(false)   // extraction/install: the closure is spent
        XCTAssertFalse(log.canOfferCancel)

        log.finish()              // run over: no cancel even if the flag were left on
        XCTAssertFalse(log.canOfferCancel)

        log.reset()
        log.finish()
        XCTAssertFalse(log.canOfferCancel)
    }

    func testResetStartsARunWithAnEmptyLog() {
        let log = UpdateTerminalLog()
        log.reset()
        log.append("$ a")
        log.setProgress(0.3)
        log.finish()

        log.reset()
        XCTAssertTrue(log.isRunning)
        XCTAssertEqual(log.lines, [])
        XCTAssertEqual(log.displayLines, [])
        // A new run must not inherit the previous run's percent, or 42% twice in a
        // row would leave the line off screen.
        log.setProgress(0.42)
        XCTAssertEqual(log.displayLines.last?.contains("42%"), true)
    }

    // MARK: - Copy tables

    func testTheDeferredInstallLineHasCopyInBothTables() {
        for key in ["updates.log.installs_on_quit", "updates.log.progress", "updates.log.waiting"] {
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.standard), "no standard copy for \(key)")
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.agent), "no agent copy for \(key)")
        }
    }

    /// `copy(_:mode:args:)` applies printf formatting. A `{0}`-style placeholder is
    /// not a format specifier, so it reaches the screen verbatim and the argument is
    /// silently dropped. Nothing in the copy tables may use that style.
    func testNoCopyTableUsesBracePlaceholders() {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization", isDirectory: true)
        for table in ["Copy", "CopyAgent"] {
            for language in ["en", "vi"] {
                let url = folder.appendingPathComponent("\(language).lproj", isDirectory: true)
                    .appendingPathComponent("\(table).strings")
                guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                    XCTFail("cannot read \(url.path)")
                    continue
                }
                for line in text.split(separator: "\n") {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard trimmed.hasPrefix("\"") else { continue }
                    XCTAssertNil(trimmed.range(of: #"\{\d+\}"#, options: .regularExpression),
                                 "\(language)/\(table) uses a brace placeholder: \(trimmed)")
                }
            }
        }
    }
}
