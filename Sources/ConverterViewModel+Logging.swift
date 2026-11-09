import AppKit

/// Logging surface of the view model. All buffering, attempt tagging and
/// debouncing lives in `ConversionLog`; these methods only forward to it and
/// feed the published `logLines`.
extension ConverterViewModel {
    /// Adds a line to the log. The published `logLines` catches up when the
    /// debounced publish fires, so noisy output does not republish per line.
    @discardableResult
    func appendLog(_ line: String) -> String {
        log.append(line)
    }

    /// Publishes every buffered line now, for the attempt in flight or the
    /// last one. Code that reads `logLines` right after writing to the log
    /// calls this first, so it sees the lines it just wrote.
    func publishLog() {
        log.publishNow()
    }

    /// Starts a log attempt. Lines written from here on are its own, and
    /// `logLines` drops the ones before it. Work that writes to the log before
    /// its attempt starts (a store download) calls this first, so a failure
    /// never shows an older run.
    func beginLogAttempt() {
        log.beginAttempt()
    }

    /// Copies the current attempt's log lines to the system pasteboard.
    func copyLog() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logLines.joined(separator: "\n"), forType: .string)
    }
}
