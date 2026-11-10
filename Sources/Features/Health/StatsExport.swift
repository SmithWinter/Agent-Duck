import AppKit
import UniformTypeIdentifiers

/// Writes the stats the app collected to a file the user picks, so they can read
/// what is in there or send it by hand. It sends nothing anywhere: the upload is
/// the switch in Settings, and it is off until the user turns it on.
enum StatsExport {
    /// Asks where to save, writes the file. Called from the Help menu.
    @MainActor
    static func save() {
        let entries = ConversionStatsStore.application.read()
        guard let data = ConversionStatsPayload.encode(entries, pretty: true) else {
            show(title: T("stats.export.failed.title"), body: T("stats.export.failed.body"))
            return
        }

        // The app lives in the menu bar, so the panel needs the regular policy and
        // the front position before it opens, or it comes up behind another window.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Agent Duck-Stats-\(fileStamp()).json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try data.write(to: url, options: .atomic)
        } catch {
            show(title: T("stats.export.failed.title"), body: T("stats.export.failed.body"))
            return
        }
        show(title: T("stats.export.saved.title"),
             body: T("stats.export.saved.body", url.path, entries.count))
    }

    /// `yyyy-MM-dd`, so a folder of exports sorts by day.
    private static func fileStamp(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: now)
    }

    /// One-button notice. AppKit supplies the OK button, as the app's other alerts do.
    @MainActor
    private static func show(title: String, body: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body
        alert.runModal()
    }
}
