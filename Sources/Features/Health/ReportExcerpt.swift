import Foundation

/// Picks the lines of a run that are worth sending.
///
/// A report is posted to a form endpoint, and a form endpoint takes a bounded
/// payload. One conversion can also produce thousands of lines of `xcodebuild`
/// output, almost all of it the same compile and link chatter. Sending that whole
/// is how a report gets rejected for its size, or arrives as a wall nobody reads.
///
/// So a long log is cut down to the lines that explain a failure: the first few,
/// which say what was asked for, every line that carries an error signal, and the
/// last few, where the failure usually lands. The order is the run's own, so the
/// excerpt still reads top to bottom, and no line appears twice.
enum ReportExcerpt {
    /// How many lines an excerpt may carry.
    static let limit = 300

    /// The lines kept from the top of the run: the command, the input, the version.
    static let headLines = 5

    /// The lines kept from the bottom: where a build stops when it fails.
    static let tailLines = 40

    /// What a line has to say to be kept from the middle. Matched without regard
    /// to case, anywhere in the line, because the tools that write these lines do
    /// not agree on where the word goes.
    private static let signals = [
        "error", "failed", "failure", "fatal", "warning", "not found",
        "denied", "refused", "blocking", "exit code", "cannot", "unable",
        "✗", "×",
    ]

    /// The excerpt, and how many lines it left out.
    ///
    /// A log at or under `limit` comes back untouched: there is nothing to gain by
    /// cutting a report that already fits.
    static func keyLines(from lines: [String]) -> (kept: [String], dropped: Int) {
        guard lines.count > limit else { return (lines, 0) }

        var chosen = Set<Int>()
        chosen.formUnion(0..<headLines)
        chosen.formUnion((lines.count - tailLines)..<lines.count)
        for (index, line) in lines.enumerated() where carriesSignal(line) {
            chosen.insert(index)
        }

        var kept = chosen.sorted().map { lines[$0] }
        // A run that failed everywhere can match more than `limit` lines. The tail
        // is the part that says how it ended, so the tail is what survives.
        if kept.count > limit {
            kept = Array(kept.suffix(limit))
        }
        return (kept, lines.count - kept.count)
    }

    private static func carriesSignal(_ line: String) -> Bool {
        let lowered = line.lowercased()
        return signals.contains { lowered.contains($0) }
    }
}
