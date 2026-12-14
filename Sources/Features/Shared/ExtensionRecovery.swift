import AppKit
import Foundation

/// What an installed Safari extension host app is, as far as this app is
/// concerned: this app's own extension, one this app converted, one downloaded
/// from the Mac App Store, or someone else's native extension.
///
/// All four are host apps carrying a `com.apple.Safari.web-extension` appex,
/// which is what Safari lists. The bundle id separates this app's own and its
/// converted work (`com.agentduck.<name>`, and `com.vibeduck.<name>` or
/// `com.viaduct.<name>` from before the rename) from everyone else's; the App
/// Store receipt then splits the rest into App Store downloads and plain native
/// hosts. Nothing else separates them: a native app can carry the converter's
/// version key as well, because its developer ran the same Apple tool.
enum ExtensionOrigin: Hashable {
    /// This app's own bundled extension (Agent Duck itself carries a Safari
    /// appex). Listed so the user can tell it apart, never managed.
    case own
    /// Built by this app, so this app can rebuild it, adopt it and re-sign it.
    case converted
    /// Someone else's Safari extension host that came from the Mac App Store:
    /// a native host whose bundle carries a MAS receipt.
    case appStore
    /// Someone else's Safari extension host. Nothing about it is this app's to
    /// manage: it is classified so it can be left alone, and named so the refusal
    /// can say why.
    case native

    /// Display order in the list: this app's own first, then converted work,
    /// then App Store downloads, then everything else.
    var sortRank: Int {
        switch self {
        case .own: return 0
        case .converted: return 1
        case .appStore: return 2
        case .native: return 3
        }
    }

    /// The origin of the app at `path`, or nil when it is not a Safari extension
    /// host at all — no readable Info.plist, or no Safari web-extension appex.
    static func of(appAt path: String) -> ExtensionOrigin? {
        let contents = URL(fileURLWithPath: path, isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        guard let bundleID = ExtensionRecovery.hostBundleID(in: contents), !bundleID.isEmpty,
              ExtensionRecovery.safariAppex(in: contents) != nil else { return nil }
        return classify(bundleID: bundleID,
                        hasMASReceipt: hasMASReceipt(in: contents),
                        ownBundleID: Bundle.main.bundleIdentifier ?? "")
    }

    /// The pure classification: `ownBundleID` wins first (this app's own
    /// extension must never read as someone else's), then the converted
    /// prefixes, then the App Store receipt, and everything else is native.
    static func classify(bundleID: String, hasMASReceipt: Bool, ownBundleID: String) -> ExtensionOrigin {
        if !ownBundleID.isEmpty, bundleID == ownBundleID { return .own }
        if ExtensionRecovery.convertedBundleIDPrefixes.contains(where: bundleID.hasPrefix) { return .converted }
        if hasMASReceipt { return .appStore }
        return .native
    }

    /// Whether the bundle at `contents` carries a Mac App Store receipt. A
    /// receipt can be stripped by cleanup tools, so a missing one just means
    /// the app reads as plain native — never the other way round.
    static func hasMASReceipt(in contents: URL) -> Bool {
        FileManager.default.fileExists(
            atPath: contents.appendingPathComponent("_MASReceipt/receipt").path)
    }

    /// True when `bundleID` carries none of the converted prefixes. An empty id
    /// answers false, so a read that failed leaves the app classified as
    /// converted: a bundle this app cannot name must not become one it refuses to
    /// touch.
    static func isNative(bundleID: String) -> Bool {
        !bundleID.isEmpty
            && !ExtensionRecovery.convertedBundleIDPrefixes.contains(where: bundleID.hasPrefix)
    }

    /// System Settings → Extensions pane (macOS 13+): the one thing worth doing
    /// with a foreign row — enable or disable the extension there.
    ///
    /// The identifier is the pane's own bundle id, which is what System Settings
    /// resolves in this URL scheme. `com.apple.Extensions` is not one of them —
    /// only `com.apple.ExtensionsPreferences` and
    /// `com.apple.LoginItems-Settings.extension` are — so an invented id opens
    /// whatever page was showing last instead of the extensions list.
    static let systemExtensionsURL =
        URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences")!

    /// True when the app at `path` is one this app didn't build. One Info.plist
    /// read and no PlugIns walk, because the per-row and per-target-list checks
    /// run on the main thread.
    static func isNative(appAt path: String) -> Bool {
        let contents = URL(fileURLWithPath: path, isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        return isNative(bundleID: ExtensionRecovery.hostBundleID(in: contents) ?? "")
    }

    /// Whether a row with this origin should carry the health mark. Own and
    /// converted apps always show it — the green check is what "this app built
    /// and signed it" reads as. A foreign app (App Store or another developer's)
    /// that is healthy gets no check: the tick next to an App Store pill reads as
    /// "converted", which is false, and the origin pill already says what the app
    /// is. A MAS-receipt app reads as `.native` health, which is likewise not a
    /// finding — an App Store download is "native" by receipt, not "Bản gốc" — so
    /// it shows no mark either.
    ///
    /// In practice that leaves a foreign row with no mark at all:
    /// `ExtensionResigner.health(appPath:)` answers `.native` for any app this app
    /// didn't build, before it reads a signature, so a foreign origin never pairs
    /// with a problem sample today. The `health != .ok && health != .native`
    /// clause is the rule kept for the day it does: a real problem on a foreign
    /// app is worth flagging wherever it came from, and dropping the clause would
    /// silently hide it.
    static func showsHealthMark(origin: ExtensionOrigin, health: ExtensionResigner.Health) -> Bool {
        switch origin {
        case .own, .converted: return true
        case .appStore, .native: return health != .ok && health != .native
        }
    }

    /// Whether a row's subtitle may claim the app was signed through this app.
    /// Foreign apps are signed by their own developer, so only own and converted
    /// rows get the "signed via" line.
    static func signedByThisApp(origin: ExtensionOrigin) -> Bool {
        switch origin {
        case .own, .converted: return true
        case .appStore, .native: return false
        }
    }

    /// The copy key explaining why this app won't re-sign an app it didn't
    /// build. Same refusal, different reason: an App Store download is not
    /// "Safari's own extension". One place, so the row menu and the dossier
    /// cannot drift apart on which key they show.
    static func resignRefusalKey(origin: ExtensionOrigin) -> String {
        switch origin {
        case .appStore: return "settings.extensions.row.resign_foreign"
        case .own, .converted, .native: return "settings.extensions.row.resign_native"
        }
    }
}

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
        /// The four-way origin, classified once at read time so row views never
        /// re-read the bundle (or the MAS receipt) on the main thread.
        let origin: ExtensionOrigin
    }

    /// The bundle id prefixes a converted app can carry: this app's, and the two
    /// the converter stamped before the rename, which every app converted earlier
    /// still has. A native extension carries none of them.
    static let convertedBundleIDPrefixes = [
        ConversionRequest.bundleIDPrefix, "com.vibeduck.", "com.viaduct.",
    ]

    /// The bundle ids a converted app can carry for `appName`: the one this app
    /// gives it, and one per prefix it used before. Used to recognise an app the
    /// user moved to another install folder, so its record keeps its identity
    /// instead of being dropped and adopted again without a store id.
    static func bundleIDs(forAppName appName: String) -> [String] {
        let name = SafeName.fileName(appName)
        return [ConversionRequest.bundleID(for: appName), "com.vibeduck." + name, "com.viaduct." + name]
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
    ///
    /// The skip list is the history's reserved paths — every record's app plus the
    /// app a removal is still holding through its undo window — so a scan cannot
    /// pick up an app the list already represents.
    @MainActor
    @discardableResult
    static func run(history: ConversionHistory, folders: [URL] = installFolders) async -> Int {
        let known = history.reservedAppPaths
        let found = await Task.detached(priority: .utility) {
            scan(folders: folders, skipping: known)
        }.value
        ConversionRecord.clearOriginCache()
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
        ConversionRecord.clearOriginCache()
        return out.sorted { $0.date > $1.date }
    }

    /// Every Safari extension host in `folders` that this app did NOT build —
    /// the native ones, newest first, leaving out the paths in `skipping` (the
    /// converted apps the history already owns). The extension list shows them
    /// with a native label; nothing adopts, rebuilds or re-signs them.
    static func scanNative(folders: [URL], skipping: Set<String> = []) -> [Found] {
        var out: [Found] = []
        for folder in folders {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in names where name.hasSuffix(".app") {
                let url = folder.appendingPathComponent(name, isDirectory: true)
                guard !skipping.contains(standardized(url.path)),
                      let host = readHost(appAt: url),
                      ExtensionOrigin.isNative(bundleID: host.bundleID) else { continue }
                out.append(host)
            }
        }
        ConversionRecord.clearOriginCache()
        return out.sorted { $0.date > $1.date }
    }

    /// Reads one app bundle, or nil when it is not a converted extension.
    ///
    /// A converted extension is a host app carrying a Safari web-extension
    /// appex, which is what Safari loads, under one of the bundle ids this app
    /// builds. Everything else in the folder is read as `ExtensionOrigin.native`
    /// and left alone: this app can neither rebuild nor re-sign it.
    static func read(appAt url: URL) -> Found? {
        guard let host = readHost(appAt: url),
              !ExtensionOrigin.isNative(bundleID: host.bundleID) else { return nil }
        return host
    }

    /// Reads one app bundle as a Safari extension host of either origin, or nil
    /// when it is not an extension host at all — no readable Info.plist, no
    /// bundle id, or no Safari web-extension appex.
    ///
    /// A bundle with no id at all is not one of this app's either. `isNative`
    /// answers false for an empty id (a bundle this app cannot name must not
    /// become one it refuses to touch), so the id is required here: a record
    /// adopted without one could never be matched to its app again.
    static func readHost(appAt url: URL) -> Found? {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        guard let info = NSDictionary(contentsOf: contents.appendingPathComponent("Info.plist")) else { return nil }
        let bundleID = info["CFBundleIdentifier"] as? String ?? ""
        guard !bundleID.isEmpty, let appex = safariAppex(in: contents) else { return nil }

        let name = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        let origin = ExtensionOrigin.classify(bundleID: bundleID,
                                              hasMASReceipt: ExtensionOrigin.hasMASReceipt(in: contents),
                                              ownBundleID: Bundle.main.bundleIdentifier ?? "")
        return Found(name: name, appName: name, installedPath: url.path, bundleID: bundleID,
                     version: manifestVersion(in: appex), date: date, origin: origin)
    }

    /// The app's own icon as PNG, for the list. Nil when the bundle has none.
    @MainActor
    static func iconPNG(forAppAt path: String) -> Data? {
        iconPNGData(forAppAt: path)
    }

    /// Nonisolated twin of `iconPNG(forAppAt:)`, so a scan running off the main
    /// actor can read icons too.
    static func iconPNGData(forAppAt path: String) -> Data? {
        let resources = URL(fileURLWithPath: path)
            .appendingPathComponent("Contents/Resources", isDirectory: true)
        guard let image = NSImage(contentsOf: resources.appendingPathComponent("AppIcon.icns")),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    /// The host app's own bundle id, or nil when its Info.plist can't be read.
    /// The same `Contents/Info.plist` read `read(appAt:)` does, for the callers
    /// that only need to know whose app this is.
    fileprivate static func hostBundleID(in contents: URL) -> String? {
        let plist = contents.appendingPathComponent("Info.plist")
        return NSDictionary(contentsOf: plist)?["CFBundleIdentifier"] as? String
    }

    /// The first appex under `Contents/PlugIns` that Safari would load.
    fileprivate static func safariAppex(in contents: URL) -> URL? {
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
    /// Symlinks resolve, and Unicode is normalized to the decomposed (NFD) form:
    /// an app whose name carries diacritics can be spelled NFC or NFD depending
    /// on which tool wrote the path, and the bytes differ even though the file
    /// is one.
    static func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
            .decomposedStringWithCanonicalMapping
    }
}

/// A native Safari extension host shown in the extension list, with the icon
/// read off its bundle. Informational only: this app never manages it, so its
/// row carries a label and no actions.
struct NativeExtensionEntry: Identifiable, Equatable {
    var id: String { installedPath }
    let name: String
    let installedPath: String
    let bundleID: String
    let version: String?
    let date: Date
    /// The four-way origin, so the row's label can say App Store or this app's
    /// own instead of lumping every native host together.
    let origin: ExtensionOrigin
    var iconData: Data?

    init(_ found: ExtensionRecovery.Found, iconData: Data? = nil) {
        self.name = found.name
        self.installedPath = found.installedPath
        self.bundleID = found.bundleID
        self.version = found.version
        self.date = found.date
        self.origin = found.origin
        self.iconData = iconData
    }
}

extension ConversionRecord {
    /// The origin of the installed app this record points at, read from disk.
    /// A record is converted unless the app at its path was replaced by another
    /// developer's (same name, foreign bundle id); a missing app keeps the
    /// record's own origin, since the record itself came from a conversion.
    ///
    /// Cached per path to avoid a synchronous Info.plist read per row body on
    /// the main thread. The cache is shared across all records and cleared when
    /// the app scans for new extensions (which may add or remove apps).
    private static var originCache: [String: ExtensionOrigin] = [:]
    private static let originCacheLock = NSLock()

    /// The origin of the installed app this record points at, read from disk.
    /// A record is converted unless the app at its path was replaced by another
    /// developer's (same name, foreign bundle id); a missing app keeps the
    /// record's own origin, since the record itself came from a conversion.
    ///
    /// This runs in row `body`s on the main thread, so it stays cheap: one
    /// Info.plist read plus one receipt existence check, no PlugIns walk — the
    /// record's app is already known to be an extension host. An unreadable
    /// bundle id keeps the record converted, the same answer `isNative` gives.
    var installedOrigin: ExtensionOrigin {
        guard let path = installedPath else { return .converted }
        // Check cache first
        Self.originCacheLock.lock()
        let cached = Self.originCache[path]
        Self.originCacheLock.unlock()
        if let cached { return cached }

        // Compute and cache: the four-way classification (own / converted /
        // appStore / native), falling back to converted when the app is gone.
        let contents = URL(fileURLWithPath: path, isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        let bundleID = ExtensionRecovery.hostBundleID(in: contents) ?? ""
        let origin: ExtensionOrigin = bundleID.isEmpty
            ? .converted
            : ExtensionOrigin.classify(bundleID: bundleID,
                                       hasMASReceipt: ExtensionOrigin.hasMASReceipt(in: contents),
                                       ownBundleID: Bundle.main.bundleIdentifier ?? "")
        Self.originCacheLock.lock()
        Self.originCache[path] = origin
        Self.originCacheLock.unlock()
        return origin
    }

    /// Clears the origin cache. Called after a scan to ensure stale paths are
    /// not served from the cache.
    static func clearOriginCache() {
        originCacheLock.lock()
        originCache.removeAll()
        originCacheLock.unlock()
    }
}
