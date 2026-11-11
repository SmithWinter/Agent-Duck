import Foundation

/// Keeps a report on disk when sending it failed.
///
/// There is one way to send a report: the button posts it to the maintainer's form
/// endpoint (see `ReportUploader`). Nothing leaves the Mac until the user presses
/// that button, and the app runs no server of its own.
///
/// This is the fallback for the one case that path cannot cover — the request did
/// not go through. The report is written here instead, and the form tells the user
/// where it is so they can send it themselves. No mail client is opened: a machine
/// with no mail account would have nowhere to go, and the file is the same report
/// either way.
@MainActor
enum ReportStore {
    enum Outcome: Equatable {
        /// The report was written here.
        case saved(URL)
        /// The report could not be written.
        case failed
    }

    /// Writes the report and says where it went.
    static func write(_ text: String) -> Outcome {
        guard let url = writeReport(text) else { return .failed }
        return .saved(url)
    }

    /// `~/Library/Application Support/<folder>/Reports/Agent Duck Report-<date>.txt`.
    ///
    /// Not the temporary folder: the form tells the user to send this file, and
    /// macOS may purge the temporary one before they get to it. The time is in the
    /// name so two reports on one day do not overwrite each other.
    static func fileURL(_ now: Date = Date()) -> URL {
        reportsFolder.appendingPathComponent("Agent Duck Report-\(stamp(now)).txt")
    }

    /// How many report files are kept. The newest is the one the user was just told
    /// about; the rest are there so a report they meant to send again is still on
    /// disk. Without a cap the folder grows by one file per report, forever.
    static let keptReports = 5

    private static var reportsFolder: URL {
        AppPaths.supportRoot.appendingPathComponent("Reports", isDirectory: true)
    }

    private static func writeReport(_ text: String) -> URL? {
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
    /// written is never removed: the user is being told to open it, so deleting it
    /// right after writing would leave them with a path to nothing.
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
