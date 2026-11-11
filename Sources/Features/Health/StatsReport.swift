import Foundation

/// Builds the report the form sends: the user's own words, then the conversions
/// that go with them.
///
/// Nothing is sent from here. `ReportUploader` posts this text to the maintainer's
/// form endpoint, and only after the user presses a button. The full diagnostics
/// report — the one that carries the log — travels with it, so the body stays short
/// enough to read and the log arrives as its key lines.
enum StatsReport {
    /// How many entries the body carries. The export writes the whole file for
    /// anyone who needs more.
    static let entryLimit = 10

    /// A title has no hard limit, but a pasted paragraph makes a useless one.
    static let titleLimit = 200

    /// The subject line. A failure card pre-fills the title with the failure
    /// summary, which can carry an absolute path, and the subject is the most
    /// visible part of the report — so it goes through the same redaction as the
    /// log. Pure, so the cap and the redaction can be checked without a network.
    static func subject(_ title: String) -> String {
        String(LogRedactor.redact(title).prefix(titleLimit))
    }

    /// The body: what the user wrote, then the stats, then a line saying the rest
    /// is attached. Plain text, because it arrives as a form submission — markdown
    /// headings and a code fence would arrive as literal characters, and an HTML
    /// comment would arrive as nothing at all.
    ///
    /// A user who wrote nothing gets no "what happened" section rather than a
    /// placeholder that reads like content.
    static func mailBody(whatHappened: String,
                         stats: String,
                         appVersion: String,
                         macOS: String) -> String {
        let written = whatHappened.trimmingCharacters(in: .whitespacesAndNewlines)
        var sections: [String] = []
        if !written.isEmpty {
            sections.append("What happened:\n\(written)")
        }
        sections.append("Conversion stats:\n\(stats)")
        sections.append("Agent Duck \(appVersion) on macOS \(macOS). The full diagnostics report, including the log, is attached.")
        return sections.joined(separator: "\n\n")
    }

    /// The stats block on its own, for the form's preview. The same text the body
    /// carries, so the preview never promises something different. Pretty printed,
    /// because a form submission shows one long line as a wall of text.
    static func statsBlock(_ entries: [ConversionStat]) -> String {
        ConversionStatsPayload.encode(Array(entries.suffix(entryLimit)), pretty: true)
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }
}
