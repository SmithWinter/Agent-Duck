import AppKit

/// Sends a report to the maintainer's inbox through the user's own mail client.
///
/// This is the fallback path. The app writes the diagnostics report to a file,
/// hands it to Mail as an attachment, and the user presses Send there. The
/// one-click path posts the same report to the maintainer's form endpoint instead
/// (see `ReportUploader`). Either way nothing leaves the Mac until the user
/// presses a button, and the app runs no server of its own.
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
        reportsFolder.appendingPathComponent("Agent Duck Report-\(stamp(now)).txt")
    }

    /// How many report files are kept. The newest is the one Mail is composing
    /// with; the rest are there so a report the user meant to send again is still
    /// on disk. Without a cap the folder grows by one file per report, forever.
    static let keptReports = 5

    private static var reportsFolder: URL {
        AppPaths.supportRoot.appendingPathComponent("Reports", isDirectory: true)
    }

    private static func write(_ text: String) -> URL? {
        let url = fileURL()
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
            pruneReports(in: url.deletingLastPathComponent(), keeping: url)
            return url
        } catch {
            return nil
        }
    }

    /// Removes the oldest reports, keeping the newest `keptReports`. The file just
    /// written is never removed: Mail may still be reading it while it composes, so
    /// deleting it right after `perform` would attach nothing.
    static func pruneReports(in folder: URL, keeping current: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        // The name carries `yyyy-MM-dd HH.mm.ss`, so sorting by name sorts by time.
        let reports = names
            .filter { $0.hasPrefix("Agent Duck Report-") && $0.hasSuffix(".txt") }
            .sorted()
        for name in reports.dropLast(keptReports) {
            let url = folder.appendingPathComponent(name)
            guard url != current else { continue }
            try? FileManager.default.removeItem(at: url)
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
