import Foundation

/// The technical half of a failed run, kept apart from the user-facing summary.
///
/// The failure card says *what* went wrong in the app's own words. The engine's
/// sentence, its `detail` and the stderr trail are what a user pastes into a
/// report, so they are gathered here instead of being folded into the summary —
/// and capped, because the card shows them in a fold, while the whole log stays
/// behind Copy Log.
enum FailureTechnicalDetail {
    /// Lines the detail keeps, so the folded box stays readable on a 13-inch card.
    static let maxLines = 20
    /// Characters the detail keeps, for the same reason. The log has the rest.
    static let maxCharacters = 1_200

    /// The detail for a failure, or nil when the run left no technical trace.
    ///
    /// The engine's own reason leads, then its detail, then the log's technical
    /// lines in the order they arrived — a stderr line, a `✗` verdict, or a line
    /// that opens with `error:` / `fatal:`. Duplicates are dropped, because the
    /// engine's message usually also reached the log.
    static func make(failure: FailureReason?, log: [String]) -> String? {
        var lines: [String] = []
        var seen: Set<String> = []

        func add(_ text: String) {
            let line = text.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, seen.insert(line).inserted else { return }
            lines.append(line)
        }

        if let failure {
            add(failure.raw)
            if let detail = failure.detail { add(detail) }
        }
        for line in log where isTechnical(line) { add(line) }
        guard !lines.isEmpty else { return nil }

        var kept: [String] = []
        var used = 0
        for line in lines.prefix(maxLines) {
            let separator = kept.isEmpty ? 0 : 1
            if used + separator + line.count > maxCharacters {
                let room = maxCharacters - used - separator
                if room > 1 { kept.append(String(line.prefix(room - 1)) + "…") }
                break
            }
            kept.append(line)
            used += separator + line.count
        }
        guard !kept.isEmpty else { return nil }
        return kept.joined(separator: "\n")
    }

    /// Whether a log line belongs in the technical detail: a stderr line, the
    /// engine's `✗` verdict, or a compiler's error line.
    static func isTechnical(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        if trimmed.hasPrefix("[stderr]") || trimmed.hasPrefix("✗") { return true }
        let lower = trimmed.lowercased()
        return lower.hasPrefix("error:") || lower.hasPrefix("fatal:")
    }
}
