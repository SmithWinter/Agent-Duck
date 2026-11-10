import Foundation

/// Brings an extension's saved settings (`chrome.storage.local` and `.sync`)
/// over from a Chromium profile into its converted Safari version.
///
/// Safari keeps extension storage in its own container, which nothing outside
/// Safari can write to, so the settings travel inside the extension instead: a
/// small script carrying the data runs first in the background and writes it
/// into Safari's storage the first time the extension starts.
enum ExtensionSettingsTransfer {
    enum TransferError: LocalizedError {
        case invalidExtensionId(String)
        case unpackFailed(String)
        case unreadableManifest
        case noBackground
        case missingBackgroundFile(String)

        var errorDescription: String? {
            switch self {
            case .invalidExtensionId(let id):
                return String(localized: "“\(id)” isn't a Chrome extension ID.")
            case .unpackFailed(let file):
                return String(localized: "Agent Duck couldn't unpack \(file).")
            case .unreadableManifest:
                return String(localized: "The extension's manifest.json is missing or can't be read.")
            case .noBackground:
                return String(localized: "This extension has no background script, so there's nothing to load its Chrome settings into.")
            case .missingBackgroundFile(let path):
                return String(localized: "The extension's background script (\(path)) is missing, so its Chrome settings can't be brought over.")
            }
        }
    }

    /// Where seeded copies are staged. See `Stager.seededRoot`.
    static var seededRoot: URL { Stager.seededRoot }

    /// True when `folder` is a staged copy that carries settings. Those must never
    /// leave the Mac, so export leaves their source out.
    static func holdsSeed(_ folder: URL) -> Bool { Stager.holdsSeed(folder) }

    /// Deletes every seeded copy. Called at launch, when no run can be using one.
    static func removeLeftoverSeeds(in root: URL = seededRoot) { Stager.removeLeftoverSeeds(in: root) }

    /// The profile whose storage for `chromeId` changed most recently. See `StoreSnapshotReader.locate`.
    static func locate(chromeId: String) -> BrowserProfile? { StoreSnapshotReader.locate(chromeId: chromeId) }

    /// Both storage areas of `chromeId` in `profile`. See `StoreSnapshotReader.snapshot`.
    static func snapshot(chromeId: String, profile: BrowserProfile) throws -> ExtensionStorageSnapshot {
        try StoreSnapshotReader.snapshot(chromeId: chromeId, profile: profile)
    }

    /// Stages `source` with `snapshot` seeded into its background. See `Stager.stage`.
    static func stageWithSeed(source: URL, snapshot: ExtensionStorageSnapshot, name: String,
                              in seededDir: URL = seededRoot) throws -> URL {
        try Stager.stage(source: source, snapshot: snapshot, name: name, in: seededDir)
    }
}
