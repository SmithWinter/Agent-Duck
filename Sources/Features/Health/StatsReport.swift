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

    /// The issue form for one report. Pure, so the link can be checked without
    /// opening a browser.
    static func issueURL(entries: [ConversionStat],
                         title: String,
                         whatHappened: String,
                         appVersion: String,
                         macOS: String) -> URL? {
        var kept = Array(entries.suffix(entryLimit))
        while true {
            guard let url = build(kept, title: title, whatHappened: whatHappened,
                                  appVersion: appVersion, macOS: macOS) else { return nil }
            if url.absoluteString.count <= urlLimit || kept.isEmpty { return url }
            kept.removeFirst()
        }
    }

    /// The body the form opens with: what the user wrote, then the stats in a fenced
    /// block so GitHub renders them as code and the user can read what is being sent.
    static func body(whatHappened: String, stats: String, appVersion: String, macOS: String) -> String {
        let written = whatHappened.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        ### What happened
        \(written.isEmpty ? "<!-- What were you doing when it went wrong? -->" : written)

        ### Conversion stats
        ```json
        \(stats)
        ```

        _Agent Duck \(appVersion) on macOS \(macOS). Help → Export Diagnostics… writes the log, if you can attach it._
        """
    }

    /// The stats block on its own, for the form's preview. The same text the issue
    /// body carries, so the preview never promises something different.
    static func statsBlock(_ entries: [ConversionStat]) -> String {
        ConversionStatsPayload.encode(Array(entries.suffix(entryLimit)), pretty: true)
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    private static func build(_ entries: [ConversionStat],
                              title: String,
                              whatHappened: String,
                              appVersion: String,
                              macOS: String) -> URL? {
        var components = URLComponents(string: "https://github.com/\(repository)/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "body", value: body(whatHappened: whatHappened,
                                                   stats: statsBlock(entries),
                                                   appVersion: appVersion,
                                                   macOS: macOS)),
        ]
        return components?.url
    }
}
