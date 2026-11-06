import AppKit
import Foundation

/// One-time carry-over from the build that shipped as Viaduct (bundle id
/// com.magicelk235.viaduct). Every step is best-effort: a failure is logged and
/// skipped, never a crash, and never blocks launch. Each step is idempotent, so
/// it is safe for the relaunched copy to run them again.
@MainActor
enum LegacyMigration {
    static let legacyBundleID = "com.magicelk235.viaduct"
    private static let flagKey = "migratedFromViaduct"
    private static let historyKey = "conversionHistory"
    private static let legacyFolderMarker = "/Application Support/Viaduct/"
    private static let newFolderMarker = "/Application Support/Vibeduck/"

    /// Called first thing at launch, before defaults or Application Support are read.
    static func run() {
        relocateBundle()
        migrateDefaults()
        migrateApplicationSupport()
        removeOldAppCopies()
    }

    // MARK: 1. Bundle location

    /// Sparkle installs an update over the old path, so the running app can still
    /// be Viaduct.app. Move it to Vibeduck.app and relaunch from there. The data
    /// steps still run in this process; they are idempotent.
    private static func relocateBundle() {
        let fm = FileManager.default
        let current = Bundle.main.bundleURL
        guard current.lastPathComponent == "Viaduct.app" else { return }
        let target = current.deletingLastPathComponent().appendingPathComponent("Vibeduck.app")
        guard !fm.fileExists(atPath: target.path) else {
            NSLog("LegacyMigration: %@ already exists, keeping %@", target.path, current.path)
            return
        }
        do {
            try fm.moveItem(at: current, to: target)
        } catch {
            NSLog("LegacyMigration: could not move bundle to %@: %@", target.path, error.localizedDescription)
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: target, configuration: config) { _, error in
            DispatchQueue.main.async {
                if let error {
                    NSLog("LegacyMigration: relaunch from %@ failed, continuing: %@", target.path, error.localizedDescription)
                    return
                }
                AppDelegate.allowRealQuit = true
                NSApp.terminate(nil)
            }
        }
    }

    // MARK: 2. Preferences

    /// Copies the old preference domain into the standard defaults. Keys already
    /// set are kept as they are. Apple and NS* keys are system state and skipped,
    /// and SULastCheckTime is skipped so Sparkle checks again soon.
    private static func migrateDefaults() {
        let std = UserDefaults.standard
        guard !std.bool(forKey: flagKey) else { return }
        defer { std.set(true, forKey: flagKey) }

        guard let legacy = UserDefaults(suiteName: legacyBundleID)?
                .persistentDomain(forName: legacyBundleID) else { return }
        var copied = 0
        for (key, value) in legacy {
            guard !key.hasPrefix("Apple"), !key.hasPrefix("NS"), key != "SULastCheckTime", key != "SUFeedURL" else { continue }
            let newKey = key.replacingOccurrences(of: "viaduct", with: "vibeduck", options: .caseInsensitive)
            guard std.object(forKey: newKey) == nil else { continue }
            if let text = value as? String {
                std.set(text.replacingOccurrences(of: legacyFolderMarker, with: newFolderMarker), forKey: newKey)
            } else {
                std.set(value, forKey: newKey)
            }
            copied += 1
        }
        NSLog("LegacyMigration: copied %d preference keys from %@", copied, legacyBundleID)
    }

    // MARK: 3. Application Support

    /// Moves ~/Library/Application Support/Viaduct to Vibeduck (the installed
    /// engine and the archived sources live there), then points the stored
    /// conversion history at the new folder.
    private static func migrateApplicationSupport() {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let old = support.appendingPathComponent("Viaduct", isDirectory: true)
        let new = support.appendingPathComponent("Vibeduck", isDirectory: true)
        if fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) {
            do {
                try fm.moveItem(at: old, to: new)
                NSLog("LegacyMigration: moved Application Support/Viaduct to Vibeduck")
            } catch {
                NSLog("LegacyMigration: could not move Application Support folder: %@", error.localizedDescription)
            }
        }
        rewriteHistoryPaths()
    }

    /// The history is JSON in defaults. JSONEncoder escapes "/", so the paths are
    /// rewritten on the decoded structure rather than on the raw text.
    private static func rewriteHistoryPaths() {
        let std = UserDefaults.standard
        guard let data = std.data(forKey: historyKey),
              let json = try? JSONSerialization.jsonObject(with: data) else { return }
        var changed = false
        let rewritten = rewritingPaths(in: json, changed: &changed)
        guard changed, let out = try? JSONSerialization.data(withJSONObject: rewritten) else { return }
        std.set(out, forKey: historyKey)
    }

    private static func rewritingPaths(in value: Any, changed: inout Bool) -> Any {
        switch value {
        case let text as String:
            guard text.contains(legacyFolderMarker) else { return text }
            changed = true
            return text.replacingOccurrences(of: legacyFolderMarker, with: newFolderMarker)
        case let array as [Any]:
            return array.map { rewritingPaths(in: $0, changed: &changed) }
        case let dict as [String: Any]:
            return dict.mapValues { rewritingPaths(in: $0, changed: &changed) }
        default:
            return value
        }
    }

    // MARK: 4. Old app copies

    /// Removes an installed Viaduct.app (not the running copy) to the Trash and
    /// unregisters its Safari extension, so Safari lists only the new one.
    private static func removeOldAppCopies() {
        let fm = FileManager.default
        let running = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let candidates = [
            URL(fileURLWithPath: "/Applications/Viaduct.app"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Viaduct.app"),
        ]
        for app in candidates {
            guard fm.fileExists(atPath: app.path), app.resolvingSymlinksInPath() != running else { continue }
            let plist = app.appendingPathComponent("Contents/Info.plist")
            guard let info = NSDictionary(contentsOf: plist) as? [String: Any],
                  info["CFBundleIdentifier"] as? String == legacyBundleID else { continue }
            unregisterExtensions(in: app)
            do {
                try fm.trashItem(at: app, resultingItemURL: nil)
                NSLog("LegacyMigration: moved %@ to the Trash", app.path)
            } catch {
                NSLog("LegacyMigration: could not trash %@: %@", app.path, error.localizedDescription)
            }
        }
    }

    private static func unregisterExtensions(in app: URL) {
        let plugins = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let items = (try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil)) ?? []
        for appex in items where appex.pathExtension == "appex" {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
            process.arguments = ["-r", appex.path]
            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                NSLog("LegacyMigration: pluginkit -r failed for %@: %@", appex.path, error.localizedDescription)
            }
        }
    }
}
