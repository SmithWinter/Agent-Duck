import Foundation

/// The app's rolling log. Buffers the lines a run produces (ANSI-stripped),
/// tags the start of each attempt, and debounces when the published view of
/// the log refreshes. Owned by the view model; its buffer and flush state are
/// private to this file, so nothing can desynchronise them.
@MainActor
final class ConversionLog {
    /// The line an attempt writes first. The published log shows only what
    /// follows the last marker, so the log, Copy Log and the failure excerpt
    /// are all one attempt's.
    static let attemptMarker = "$ attempt"

    /// Lines the log keeps. Older lines drop off the front as new ones arrive.
    private static let capacity = 5_000
    /// How long buffered lines wait before they are published.
    private static let flushNanos: UInt64 = 100_000_000

    /// `var` only because the ring buffer's `append` is mutating.
    private var buffer = LogRingBuffer(capacity: ConversionLog.capacity)
    /// Every line ever appended, including ones the ring has since dropped.
    private var totalAppended = 0
    /// The absolute index `beginAttempt` started the current attempt at. Kept
    /// outside the ring because the marker line itself is dropped once the ring
    /// wraps — past that point the marker-based read would return prior attempts'
    /// lines as this attempt's.
    private var attemptStart = 0
    /// The pending debounced publish, when one is scheduled.
    private var flush: Task<Void, Never>?
    /// Called on the main actor whenever the published view should refresh.
    var onPublish: (() -> Void)?

    /// Adds a line to the log (ANSI-stripped) and schedules the debounced publish.
    @discardableResult
    func append(_ line: String) -> String {
        let clean = ConversionOutput.stripANSI(line)
        buffer.append(clean)
        totalAppended += 1
        if flush == nil {
            flush = Task { [weak self] in
                do {
                    try await Task.sleep(nanoseconds: ConversionLog.flushNanos)
                } catch {
                    return
                }
                self?.publishNow()
            }
        }
        return clean
    }

    /// Appends the attempt marker and publishes at once, so the log shows only
    /// this attempt's lines from here on.
    func beginAttempt() {
        buffer.append(Self.attemptMarker)
        totalAppended += 1
        attemptStart = totalAppended
        publishNow()
    }

    /// Publishes every buffered line now, cancelling a pending debounced one.
    /// Code that reads the published log right after writing calls this first.
    func publishNow() {
        flush?.cancel()
        flush = nil
        onPublish?()
    }

    /// The lines that belong to the current attempt. The attempt start is tracked
    /// as an absolute index outside the ring, so the answer stays correct after the
    /// ring wraps and the marker line itself is gone: everything still in the
    /// buffer that came after that index is this attempt's, and nothing else.
    var attemptLines: [String] {
        let lines = buffer.lines
        let dropped = totalAppended - lines.count
        let start = max(0, attemptStart - dropped)
        return Array(lines[min(start, lines.count)...])
    }

    /// The lines of the attempt a log listing belongs to: everything after the
    /// last marker. Without a marker, all lines are one attempt's, because the
    /// only lines that ever leave are dropped from the front.
    static func attemptLines(of lines: [String]) -> [String] {
        guard let marker = lines.lastIndex(of: attemptMarker) else { return lines }
        return Array(lines[(marker + 1)...])
    }
}
