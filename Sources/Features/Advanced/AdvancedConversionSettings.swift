import SwiftUI
import AppKit

/// Advanced flags a conversion can pass to the engine. Stored in UserDefaults
/// under `advanced.*` so the Settings page and `ConvertOptions` read the same
/// values.
struct AdvancedConversionSettings: Equatable {
    enum Key {
        static let debugBuild = "advanced.debugBuild"
        static let overridePanelQuery = "advanced.overridePanelQuery"
        static let panelQuery = "advanced.panelQuery"
        static let pageScriptPath = "advanced.pageScriptPath"
    }

    var debugBuild = false
    var overridePanelQuery = false
    var panelQuery = ""
    var pageScriptPath = ""

    /// The values as saved right now. Read when a conversion starts, so a change
    /// in Settings applies to the next run.
    static var current: AdvancedConversionSettings {
        let d = UserDefaults.standard
        return AdvancedConversionSettings(
            debugBuild: d.bool(forKey: Key.debugBuild),
            overridePanelQuery: d.bool(forKey: Key.overridePanelQuery),
            panelQuery: d.string(forKey: Key.panelQuery) ?? "",
            pageScriptPath: d.string(forKey: Key.pageScriptPath) ?? "")
    }

    /// Where the engine looks for `<chrome-id>.js` page scripts (CLI 1.18.0+).
    static var pageScriptsDirectory: URL {
        resolvedPageScriptsDirectory(home: FileManager.default.homeDirectoryForCurrentUser)
    }

    /// The folder a user actually has. An install from before the folder was
    /// renamed keeps its scripts in the old folder; opening the empty new one
    /// instead would hide every script already sitting there, so the old one
    /// stays in use until the new one exists. The old folder's name must not
    /// surface in UI copy, so callers detect it through
    /// `isLegacyPageScriptsDirectory` instead of printing the path.
    ///
    /// `home` is a parameter so a test can build both folders in a temporary one.
    static func resolvedPageScriptsDirectory(home: URL) -> URL {
        let current = home.appendingPathComponent(".vibeduck/page-scripts", isDirectory: true)
        if FileManager.default.fileExists(atPath: current.path) { return current }
        let legacy = legacyPageScriptsDirectory(home: home)
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : current
    }

    /// The folder that installs from before the rename keep their page scripts in.
    static func legacyPageScriptsDirectory(home: URL) -> URL {
        home.appendingPathComponent(".viaduct/page-scripts", isDirectory: true)
    }

    /// Whether `url` is the pre-rename folder for `home`, so the UI can describe
    /// it generically instead of printing the old path.
    static func isLegacyPageScriptsDirectory(_ url: URL, home: URL) -> Bool {
        url == legacyPageScriptsDirectory(home: home)
    }
}

// MARK: - Debug log viewer

/// Dumps the persisted debug log of an installed --debug build to a file in
/// the caches folder and opens it. Failures go to an alert with whatever the
/// engine printed, since that is usually the reason.
///
/// The read goes through the legacy node runner (`--logs`) and `isAvailable` is
/// false, so no live path reaches it: both menus that offer the item ask first.
@MainActor
enum DebugLog {
    /// Off. A debug log is written by a `--debug` build of the node engine, and
    /// `--debug` and `--logs` are both gone with it: the native engine takes
    /// neither flag, so no build writes a log and nothing can read one back. One
    /// switch for the two menus that offer the item, so they cannot disagree, and
    /// one line to turn it on if the engine grows the flag.
    static let isAvailable = false

    static func open(_ record: ConversionRecord) async {
        let name = record.resolvedAppName
        let outcome = await CLIRunner.runOnce(args: ["--logs", name])
        guard let outcome, outcome.0 == 0 else {
            showFailure(outcome?.1)
            return
        }
        do {
            let file = try write(outcome.1, appName: name)
            NSWorkspace.shared.open(file)
        } catch {
            showFailure(error.localizedDescription)
        }
    }

    private static func write(_ text: String, appName: String) throws -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let bundleID = Bundle.main.bundleIdentifier ?? "Vibeduck"
        let dir = caches
            .appendingPathComponent(bundleID, isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        // A name is a user-chosen string; keep it out of path separators.
        let safe = String(appName.map { c in
            c.isLetter || c.isNumber || c == "-" || c == "_" || c == "." ? c : "_"
        })
        let file = dir.appendingPathComponent("\(safe)-\(stamp.string(from: Date())).txt")
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private static func showFailure(_ output: String?) {
        let trimmed = (output ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = T("settings.advanced.debug.read_failed")
        if !trimmed.isEmpty {
            // The end of the output is where the engine says what went wrong.
            alert.informativeText = String(trimmed.suffix(2000))
        }
        alert.runModal()
    }
}

/// A button that reads a record's debug log, disabled while the read runs so a
/// second click can't open a second read.
struct DebugLogAction<Label: View>: View {
    let record: ConversionRecord
    @ViewBuilder var label: () -> Label
    @State private var reading = false

    var body: some View {
        Button {
            reading = true
            Task {
                await DebugLog.open(record)
                reading = false
            }
        } label: {
            label()
        }
        .disabled(reading)
    }
}
