import AppKit

/// Builds the GitHub issue form a report opens, with the user's own words and the
/// collected stats already in it.
///
/// Nothing is sent from here: the app opens the issue form in the browser, and the
/// user reads it and presses Submit. The source repository is private, so the form
/// lives on the public releases repository.
enum StatsReport {
    /// The public repository that takes reports.
    static let repository = "SmithWinter/Vibeduck-releases"

    /// How many entries the body carries. The export writes the whole file for
    /// anyone who needs more.
    static let entryLimit = 10

    /// A URL longer than this is refused by some browsers. Entries are dropped from
    /// the oldest end until the link fits, so a long history still produces one.
    static let urlLimit = 7000

    /// GitHub's own title limit is 256; this keeps a pasted paragraph from eating the
    /// budget the stats need.
    static let titleLimit = 200

    /// How much of what the user wrote the link carries. A pasted log can be longer
    /// than the whole budget on its own, and the stats are worth more than the tail
    /// of a log the user can still attach to the issue afterwards.
    static let whatHappenedLimit = 1200

    /// How much of the log the link carries. `LogRedactor` already keeps it to 200
    /// lines, but one line can be long, and a URL past `urlLimit` is refused by some
    /// browsers — so the text is capped here as well, before the link is built.
    static let logLimit = 2000

    /// The issue form for one report. Pure, so the link can be checked without
    /// opening a browser.
    ///
    /// The title, the written text and the log are capped first, then entries are
    /// dropped from the oldest end, because the newest ones describe the run that
    /// just failed. Returns nil only when the fixed part alone would not fit, which
    /// the form reports instead of opening a broken link.
    static func issueURL(entries: [ConversionStat],
                         title: String,
                         whatHappened: String,
                         appVersion: String,
                         macOS: String,
                         log: String) -> URL? {
        let heading = String(title.prefix(titleLimit))
        let written = String(whatHappened.prefix(whatHappenedLimit))
        let tail = String(log.prefix(logLimit))
        var kept = Array(entries.suffix(entryLimit))
        while true {
            guard let url = build(kept, title: heading, whatHappened: written, log: tail,
                                  appVersion: appVersion, macOS: macOS) else { return nil }
            if url.absoluteString.count <= urlLimit { return url }
            guard !kept.isEmpty else { return nil }
            kept.removeFirst()
        }
    }

    /// The body the form opens with: what the user wrote, then the stats in a fenced
    /// block so GitHub renders them as code and the user can read what is being sent,
    /// then the log when there is one. The log arrives already redacted, so it is
    /// pasted as it is — redacting again here would only hide what the caller chose
    /// to keep.
    static func body(whatHappened: String,
                     stats: String,
                     appVersion: String,
                     macOS: String,
                     log: String) -> String {
        let written = whatHappened.trimmingCharacters(in: .whitespacesAndNewlines)
        var sections = [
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
        ]
        // A run that left no log behind would otherwise open an empty code block the
        // user has to delete before submitting.
        if !log.isEmpty {
            sections.append("""
            ### Log
            ```
            \(log)
            ```
            """)
        }
        sections.append("_Agent Duck \(appVersion) on macOS \(macOS). Help → Export Diagnostics… writes the log, if you can attach it._")
        return sections.joined(separator: "\n\n")
    }

    /// The stats block on its own, for the form's preview. The same text the issue
    /// body carries, so the preview never promises something different — including
    /// how many entries survive the length guard.
    static func statsBlock(_ entries: [ConversionStat]) -> String {
        ConversionStatsPayload.encode(Array(entries.suffix(entryLimit)), pretty: false)
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    private static func build(_ entries: [ConversionStat],
                              title: String,
                              whatHappened: String,
                              log: String,
                              appVersion: String,
                              macOS: String) -> URL? {
        var components = URLComponents(string: "https://github.com/\(repository)/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "body", value: body(whatHappened: whatHappened,
                                                   stats: statsBlock(entries),
                                                   appVersion: appVersion,
                                                   macOS: macOS,
                                                   log: log)),
        ]
        return components?.url
    }
}
