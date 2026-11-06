import Foundation

/// The one call conversion paths make to bring an extension's Chrome settings
/// along: finds them, and if there are any, swaps the input for a copy that
/// seeds them on first run. Never fails the conversion over it; the worst case
/// is converting without settings, with a note saying why.
enum SettingsCarryOver {
    /// Blocking (reads LevelDB, copies the extension); call off the main thread.
    static func apply(to source: URL, chromeId: String, profile: BrowserProfile?,
                      name: String) -> (url: URL, note: String?) {
        guard let from = profile ?? ExtensionSettingsTransfer.locate(chromeId: chromeId) else {
            // Nothing found reads the same as "macOS said no", so say which.
            let blocked = BrowserProfiles.blocked()
            guard !blocked.isEmpty else { return (source, nil) }
            return (source, String(localized: "Settings stay behind: macOS isn't letting Vibeduck read \(blocked[0].name). Allow it under Privacy & Security → Full Disk Access."))
        }
        do {
            let snapshot = try ExtensionSettingsTransfer.snapshot(chromeId: chromeId, profile: from)
            guard !snapshot.isEmpty else { return (source, nil) }
            let seeded = try ExtensionSettingsTransfer.stageWithSeed(source: source, snapshot: snapshot, name: name)
            let count = snapshot.local.count + snapshot.sync.count
            // Separate keys for one and many: Vietnamese has no plural to switch on.
            let note = count == 1
                ? String(localized: "Bringing 1 saved setting over from \(from.browser.name)")
                : String(localized: "Bringing \(count) saved settings over from \(from.browser.name)")
            return (seeded, note)
        } catch {
            return (source, String(localized: "Settings stay behind: \(error.localizedDescription)"))
        }
    }
}
