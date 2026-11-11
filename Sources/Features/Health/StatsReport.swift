import Foundation

/// Builds the report the form sends: the user's own words, then the conversions
/// that go with them.
///
/// Nothing is sent from here. `ReportUploader` posts these fields to the maintainer's
/// form endpoint, and only after the user presses a button. The report travels as
/// separate fields — title, what happened, the diagnostics report, the app and macOS
/// versions, the engine version and the stats — and the log inside the diagnostics
/// report arrives as its key lines, cut by `ReportExcerpt`.
enum StatsReport {
    /// How many entries the stats block carries. The export writes the whole file
    /// for anyone who needs more.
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

    /// The stats block on its own: the block the form sends and the preview shows.
    /// Pretty printed, because a form submission shows one long line as a wall of
    /// text.
    static func statsBlock(_ entries: [ConversionStat]) -> String {
        ConversionStatsPayload.encode(Array(entries.suffix(entryLimit)), pretty: true)
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }
}
