import Foundation

/// The Chrome settings an install brings along: which extension, and which
/// profile to read them from (nil means whichever profile holds them).
struct SettingsCarry {
    let chromeId: String
    let profile: BrowserProfile?
    /// Names the seeded copy's folder.
    let name: String
}

/// The one call conversion paths make to bring an extension's Chrome settings
/// along: finds them and, if there are any that fit, seeds a copy of the input
/// that restores them on first run. Never fails the conversion over it; the worst
/// case is converting without settings, with a note saying why.
enum SettingsCarryOver {
    /// The largest snapshot that is carried. A larger one is skipped, because the
    /// seed script inlines all of it into the extension's background script.
    static let maxSnapshotBytes = 5 * 1024 * 1024

    /// A seeded copy of an input, made for one run. `finish()` deletes it, and the
    /// run calls it once the run has ended, whatever the outcome.
    final class Staged: Sendable {
        let folder: URL

        init(folder: URL) { self.folder = folder }

        /// Deletes the copy. Safe to call more than once.
        func finish() {
            guard FileManager.default.fileExists(atPath: folder.path) else { return }
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                logStorageError("couldn't delete a settings copy: \(error.localizedDescription)")
            }
        }
    }

    /// What a run converts, and what to say about the settings.
    struct Outcome: Sendable {
        /// What the engine converts: the seeded copy, or the source when nothing was seeded.
        let input: URL
        /// The copy to delete when the run ends. Nil when nothing was seeded.
        let staged: Staged?
        /// A line for the log, or nil when there is nothing to say.
        let note: String?
        /// True when the settings were over the cap, so none were carried.
        let tooLarge: Bool
        /// The per-key account of the carry, when the browser's settings were read.
        /// Nil when nothing was read at all, so the result card has nothing to list.
        var report: SettingsCarryReport?
    }

    /// Reads the settings of `carry` and seeds them into a copy of `source`. Blocking
    /// (reads LevelDB, copies the extension): call it off the main thread.
    static func apply(to source: URL, carry: SettingsCarry,
                      seededRoot: URL = ExtensionSettingsTransfer.seededRoot) -> Outcome {
        let unchanged = Outcome(input: source, staged: nil, note: nil, tooLarge: false)
        guard let from = carry.profile ?? ExtensionSettingsTransfer.locate(chromeId: carry.chromeId) else {
            // Nothing found reads the same as "macOS said no", so say which.
            let blocked = BrowserProfiles.blocked()
            guard !blocked.isEmpty else { return unchanged }
            return Outcome(input: source, staged: nil,
                           note: String(localized: "Settings stay behind: macOS isn't letting Agent Duck read \(blocked[0].name). Allow it under Privacy & Security → Full Disk Access."), tooLarge: false)
        }
        do {
            let snapshot = try ExtensionSettingsTransfer.snapshot(chromeId: carry.chromeId, profile: from)
            guard !snapshot.isEmpty else { return unchanged }
            return seed(source: source, snapshot: snapshot, name: carry.name,
                        browserName: from.browser.name, seededRoot: seededRoot)
        } catch {
            return Outcome(input: source, staged: nil,
                           note: String(localized: "Settings stay behind: \(error.localizedDescription)"), tooLarge: false)
        }
    }

    /// Seeds `snapshot` into a copy of `source`, unless it is over the cap. Over the
    /// cap nothing is written at all, so no copy holding the settings exists.
    static func seed(source: URL, snapshot: ExtensionStorageSnapshot, name: String,
                     browserName: String = "", seededRoot: URL = ExtensionSettingsTransfer.seededRoot) -> Outcome {
        guard snapshot.byteCount <= maxSnapshotBytes else {
            // Nothing was carried, so the report lists no kept keys — the reason the
            // card shows is the whole set being over the limit.
            return Outcome(input: source, staged: nil, note: nil, tooLarge: true,
                           report: SettingsCarryReport(kept: [], dropped: snapshot.dropped, overCap: true))
        }
        do {
            let folder = try ExtensionSettingsTransfer.stageWithSeed(source: source, snapshot: snapshot,
                                                                     name: name, in: seededRoot)
            let count = snapshot.local.count + snapshot.sync.count
            // Separate keys for one and many: Vietnamese has no plural to switch on.
            let note = count == 1
                ? String(localized: "Bringing 1 saved setting over from \(browserName)")
                : String(localized: "Bringing \(count) saved settings over from \(browserName)")
            return Outcome(input: folder, staged: Staged(folder: folder), note: note, tooLarge: false,
                           report: SettingsCarryReport(kept: orderedKeys(of: snapshot),
                                                       dropped: snapshot.dropped))
        } catch {
            return Outcome(input: source, staged: nil,
                           note: String(localized: "Settings stay behind: \(error.localizedDescription)"), tooLarge: false)
        }
    }

    /// The snapshot's keys, local area first, each once: a key the extension keeps in
    /// both areas is one setting to the user, not two.
    static func orderedKeys(of snapshot: ExtensionStorageSnapshot) -> [String] {
        var seen = Set<String>()
        return (Array(snapshot.local.keys).sorted() + Array(snapshot.sync.keys).sorted())
            .filter { seen.insert($0).inserted }
    }
}

/// The per-key account of one carry-over: what the extension will find restored on
/// its first run, and what the reader had to leave behind. The result card lists it,
/// so someone who expected a saved theme can see whether it came along and why not.
struct SettingsCarryReport: Equatable, Sendable {
    /// Keys seeded into the extension, one entry per key.
    var kept: [String] = []
    /// Keys the browser held that could not be carried, with why.
    var dropped: [ExtensionStorageSnapshot.Dropped] = []
    /// True when the whole set was over the size limit, so none of it was carried.
    var overCap = false

    /// Nothing to list: no keys were read, or the run never got that far.
    var isEmpty: Bool { kept.isEmpty && dropped.isEmpty && !overCap }
}
