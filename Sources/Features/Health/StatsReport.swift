import Foundation

/// Builds the report the form sends: the user's own words, then the conversions
/// that go with them.
///
/// Nothing is sent from here. `ReportMailer` hands this text to the user's mail
/// client and the user presses Send. The full diagnostics report — the one that
/// carries the log — travels as an attachment, so the body stays short enough to
/// read and the log arrives whole.
enum StatsReport {
    /// How many entries the body carries. The export writes the whole file for
    /// anyone who needs more.
    static let entryLimit = 10

    /// A mail subject has no hard limit, but a pasted paragraph makes a useless one.
    static let titleLimit = 200

    /// The subject line. Pure, so the cap can be checked without a mail client.
    static func subject(_ title: String) -> String {
        String(title.prefix(titleLimit))
    }

    /// The mail body: what the user wrote, then the stats in a fenced block so the
    /// reader can see exactly what is being sent, then a line saying the rest is
    /// attached. The log is not repeated here — it is in the attachment.
    static func mailBody(whatHappened: String,
                         stats: String,
                         appVersion: String,
                         macOS: String) -> String {
        let written = whatHappened.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            """
            ### What happened
            \(written.isEmpty ? "<!-- What were you doing when it went wrong? -->" : written)
            """,
            """
            ### Conversion stats
            ```json
            \(stats)
            ```
            """,
            "_Agent Duck \(appVersion) on macOS \(macOS). The full diagnostics report, including the log, is attached._",
        ].joined(separator: "\n\n")
    }

    /// The stats block on its own, for the form's preview. The same text the mail
    /// body carries, so the preview never promises something different.
    static func statsBlock(_ entries: [ConversionStat]) -> String {
        ConversionStatsPayload.encode(Array(entries.suffix(entryLimit)), pretty: false)
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }
}
