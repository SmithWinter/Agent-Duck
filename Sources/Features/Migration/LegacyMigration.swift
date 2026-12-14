import Foundation

/// One-time carry-over from the build that shipped as Viaduct (bundle id
/// com.magicelk235.viaduct). Every step is best-effort: a failure is logged and
/// skipped, never a crash, and never blocks launch. Each step is idempotent, so
/// it is safe for the relaunched copy to run them again.
///
/// Not main-actor isolated on purpose: `run()` is called from the app's `init`,
/// and only its first two steps are synchronous — they must finish before
/// anything reads defaults or Application Support. The old-app cleanup spawns
/// `pluginkit` per extension and trashes a whole `.app`, so it is dispatched to
/// a thread of its own inside `run()` instead of blocking launch.
enum LegacyMigration {
    static let legacyBundleID = "com.magicelk235.viaduct"
    /// The shipped app. Other builds (the Dev configuration) use their own ids.
    static let releaseBundleID = "com.smithwinter.agentduck"
    private static let flagKey = "migratedFromViaduct"
    private static let historyKey = "conversionHistory"
    private static let legacyFolderMarker = "/Application Support/Viaduct/"
    /// The folder the rewritten paths point at: the running app's own folder.
    private static var newFolderMarker: String { "/Application Support/\(AppPaths.folderName)/" }

    /// Called first thing at launch, before defaults or Application Support are read.
    static func run() {
        // The Dev build has its own defaults and folders and runs beside the
        // installed app. Carrying the pre-rename data over there would move the
        // installed app's folder, so Dev skips every step.
        guard !AppPaths.isDevBuild else { return }
        // Fast and ordering-sensitive: these two must complete before anything
        // else reads defaults or Application Support, so they stay synchronous.
        migrateDefaults()
        migrateApplicationSupport()
        // Only the release app removes the old Viaduct copies. The Dev build
        // runs beside the installed app and must not trash or unregister it.
        if Bundle.main.bundleIdentifier == releaseBundleID {
            // Trashing a whole .app and unregistering each of its extensions can
            // take seconds (one `pluginkit` run per extension, each with its own
            // timeout), so it must not block launch: run it on a thread of its own.
            Task.detached(priority: .utility) {
                _ = try? await ProcessSupervisor.offPool { removeOldAppCopies() }
            }
        }
    }

    // MARK: 1. Preferences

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

    // MARK: 2. Application Support

    /// Moves ~/Library/Application Support/Viaduct to Vibeduck (the installed
    /// engine and the archived sources live there), then points the stored
    /// conversion history at the new folder.
    private static func migrateApplicationSupport() {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let old = support.appendingPathComponent("Viaduct", isDirectory: true)
        let new = AppPaths.supportRoot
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

    // MARK: 3. Old app copies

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
            do {
                // The exit status is not checked: a registration that is already gone is not a failure.
                _ = try ProcessSupervisor.shared.runSync(URL(fileURLWithPath: "/usr/bin/pluginkit"),
                                                         args: ["-r", appex.path],
                                                         timeout: 10)
            } catch {
                NSLog("LegacyMigration: pluginkit -r failed for %@: %@", appex.path, error.localizedDescription)
            }
        }
    }
}
