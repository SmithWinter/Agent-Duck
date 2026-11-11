import AppKit
import Foundation

/// Rebuilds the history from the extensions already installed on disk.
///
/// The history lives in Application Support, which a user who deletes the app
/// and reinstalls may clear — with a cleaner, or by hand. The converted
/// extensions themselves stay in `~/Applications` and stay enabled in Safari,
/// so the list came back empty while Safari still had every extension. This
/// scan reads those apps back.
///
/// A recovered record has no archived source and no store id, so nothing tries
/// to rebuild it: the app on disk is the only copy, and it is the one Safari is
/// running. The record restores the list, which is what was lost.
enum ExtensionRecovery {
    /// What one installed app says about itself.
    struct Found: Equatable {
        let name: String
        let appName: String
        let installedPath: String
        /// The app's own bundle id. It is what tells two apps with the same display
        /// name apart, and what a record matches on when its app has moved.
        let bundleID: String
        let version: String?
        let date: Date
    }

    /// The bundle id prefixes a converted app can carry: this app's, and the
    /// engine's own, which is what every app converted before the prefix changed
    /// still has. A native extension has neither.
    static let convertedBundleIDPrefixes = [ConversionRequest.bundleIDPrefix, "com.viaduct."]

    /// The bundle ids a converted app can carry for `appName`: the one this app
    /// gives it, and the engine's own. Used to recognise an app the user moved to
    /// another install folder, so its record keeps its identity instead of being
    /// dropped and adopted again without a store id.
    static func bundleIDs(forAppName appName: String) -> [String] {
        [ConversionRequest.bundleID(for: appName), "com.viaduct." + SafeName.fileName(appName)]
    }

    /// The folders a converted extension is installed into: the engine's own
    /// `~/Applications`, and `/Applications` for one the user moved there.
    static var installFolders: [URL] {
        [FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true),
         URL(fileURLWithPath: "/Applications", isDirectory: true)]
    }

    /// Scans, then adds a record for every extension the history doesn't know.
    /// Returns how many were added. The disk work runs off the main actor.
    @MainActor
    @discardableResult
    static func run(history: ConversionHistory, folders: [URL] = installFolders) async -> Int {
        let known = Set(history.records.compactMap(\.installedPath).map(standardized))
        let found = await Task.detached(priority: .utility) {
            scan(folders: folders, skipping: known)
        }.value
        return history.adopt(found)
    }

    /// Every converted extension app in `folders`, newest first, leaving out the
    /// paths in `skipping`.
    static func scan(folders: [URL], skipping: Set<String> = []) -> [Found] {
        var out: [Found] = []
        for folder in folders {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in names where name.hasSuffix(".app") {
                let url = folder.appendingPathComponent(name, isDirectory: true)
                guard !skipping.contains(standardized(url.path)) else { continue }
                if let found = read(appAt: url) { out.append(found) }
            }
        }
        return out.sorted { $0.date > $1.date }
    }

    /// Reads one app bundle, or nil when it is not a converted extension.
    ///
    /// A converted extension is a host app carrying a Safari web-extension
    /// appex, which is what Safari loads. The bundle id is what separates it
    /// from a native extension: this app names every app it builds
    /// `com.vibeduck.<name>`, and builds before that used the engine's
    /// `com.viaduct.<name>`. An App Store extension carries its own developer's
    /// id instead — and may carry the converter's version key too, because its
    /// developer ran the same Apple tool, so that key proves nothing.
    static func read(appAt url: URL) -> Found? {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        guard let info = NSDictionary(contentsOf: contents.appendingPathComponent("Info.plist")) else { return nil }
        let bundleID = info["CFBundleIdentifier"] as? String ?? ""
        guard convertedBundleIDPrefixes.contains(where: bundleID.hasPrefix),
              let appex = safariAppex(in: contents) else { return nil }

        let name = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        return Found(name: name, appName: name, installedPath: url.path, bundleID: bundleID,
                     version: manifestVersion(in: appex), date: date)
    }

    /// The app's own icon as PNG, for the list. Nil when the bundle has none.
    @MainActor
    static func iconPNG(forAppAt path: String) -> Data? {
        let resources = URL(fileURLWithPath: path)
            .appendingPathComponent("Contents/Resources", isDirectory: true)
        guard let image = NSImage(contentsOf: resources.appendingPathComponent("AppIcon.icns")),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    /// The first appex under `Contents/PlugIns` that Safari would load.
    private static func safariAppex(in contents: URL) -> URL? {
        let plugins = contents.appendingPathComponent("PlugIns", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: plugins.path)) ?? []
        for name in names where name.hasSuffix(".appex") {
            let appex = plugins.appendingPathComponent(name, isDirectory: true)
            let plist = appex.appendingPathComponent("Contents/Info.plist")
            guard let info = NSDictionary(contentsOf: plist),
                  let extensionInfo = info["NSExtension"] as? [String: Any],
                  extensionInfo["NSExtensionPointIdentifier"] as? String
                    == "com.apple.Safari.web-extension" else { continue }
            return appex
        }
        return nil
    }

    /// The upstream extension version, from the manifest the appex carries.
    private static func manifestVersion(in appex: URL) -> String? {
        let manifest = appex.appendingPathComponent("Contents/Resources/manifest.json")
        guard let data = try? Data(contentsOf: manifest),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["version"] as? String
    }

    /// One spelling of a path, so two spellings of one file compare equal.
    private static func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }
}
