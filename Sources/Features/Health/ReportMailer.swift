import AppKit

/// Sends a report to the maintainer's inbox through the user's own mail client.
///
/// Nothing is uploaded and no server is involved: the app writes the diagnostics
/// report to a file, hands it to Mail as an attachment, and the user presses Send.
/// The log travels whole — a mail body has no length limit, unlike the issue link
/// this replaced, which had to drop entries and cut the log to fit inside a URL.
@MainActor
enum ReportMailer {
    /// Where reports go. The only destination: nothing is posted publicly.
    static let address = "hovuminhduc@gmail.com"

    enum Outcome: Equatable {
        /// Mail opened with the report attached; the user presses Send there.
        case composed
        /// No mail account is set up, so the report was written here instead.
        case saved(URL)
        /// The report could not be written.
        case failed
    }

    /// Writes the report, then opens the mail client with it attached.
    static func send(title: String, whatHappened: String, entries: [ConversionStat]) -> Outcome {
        guard let file = write(report()) else { return .failed }

        let body = StatsReport.mailBody(whatHappened: whatHappened,
                                        stats: StatsReport.statsBlock(entries),
                                        appVersion: StatsEnvironment.appVersion,
                                        macOS: StatsEnvironment.macOS)

        guard let service = NSSharingService(named: .composeEmail) else { return .saved(file) }
        service.recipients = [address]
        service.subject = StatsReport.subject(title)
        guard service.canPerform(withItems: [body, file]) else { return .saved(file) }
        service.perform(withItems: [body, file])
        return .composed
    }

    /// The report text, gathered from the live app. Separate from `send` so a test
    /// can check what the file holds without a mail client.
    static func report() -> String {
        DiagnosticsExport.report(DiagnosticsExport.liveInput())
    }

    /// `~/Library/Application Support/<folder>/Reports/Agent Duck Report-<date>.txt`.
    ///
    /// Not the temporary folder: the fallback tells the user to send this file, and
    /// macOS may purge the temporary one before they get to it. The time is in the
    /// name so two reports on one day do not overwrite each other.
    static func fileURL(_ now: Date = Date()) -> URL {
        AppPaths.supportRoot
            .appendingPathComponent("Reports", isDirectory: true)
            .appendingPathComponent("Agent Duck Report-\(stamp(now)).txt")
    }

    private static func write(_ text: String) -> URL? {
        let url = fileURL()
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    /// `yyyy-MM-dd HH.mm.ss`, the one form that sorts by name in every locale.
    private static func stamp(_ now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter.string(from: now)
    }
}
