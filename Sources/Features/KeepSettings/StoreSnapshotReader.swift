import Foundation

/// An extension's chrome.storage contents as a Chromium browser saved them.
struct ExtensionStorageSnapshot: Equatable {
    /// Storage key → the value's JSON text, exactly as the browser stored it.
    var local: [String: String]
    var sync: [String: String]
    /// Keys the reader could not use, and why. Reported so the delivered card can
    /// say what stayed behind instead of quietly carrying less than the browser held.
    var dropped: [Dropped] = []

    /// Which of the extension's two storage areas an entry came from.
    enum Area: String, Equatable, Sendable {
        case local
        case sync
    }

    /// Why a key the browser stored was not carried.
    enum DropReason: String, Equatable, Sendable {
        /// The key's bytes are not UTF-8, so it cannot be named or written to a script.
        case unreadableKey
        /// The value's bytes are not UTF-8.
        case unreadableValue
        /// The value is JSON the seed script could not restore as it stands.
        case notJSON
    }

    /// One key the browser held and the conversion left behind.
    struct Dropped: Equatable, Sendable {
        /// The key, decoded leniently: an unreadable one still gets a readable stand-in.
        var key: String
        var area: Area
        var reason: DropReason
    }

    var isEmpty: Bool { local.isEmpty && sync.isEmpty }

    /// The size of the keys and values, in UTF-8 bytes. This is what the seed
    /// script inlines, so it is what the size cap measures.
    var byteCount: Int {
        // Each area is counted on its own: one key can exist in both.
        [local, sync].reduce(0) { total, area in
            area.reduce(total) { $0 + $1.key.utf8.count + $1.value.utf8.count }
        }
    }
}

/// Reads the `chrome.storage` contents an extension keeps in a Chromium profile.
/// The browser may be running and holding its LevelDB stores open, so the reader
/// works on a copy of them and never writes to the profile.
enum StoreSnapshotReader {
    /// The profile whose storage for `chromeId` changed most recently, among the
    /// profiles of every installed Chromium browser that hold any. Nil when none
    /// does. Reads the stores, so call it off the main thread.
    static func locate(chromeId: String) -> BrowserProfile? {
        guard isExtensionId(chromeId) else { return nil }
        let candidates = BrowserProfiles.all().compactMap { profile -> (profile: BrowserProfile, written: Date)? in
            let dates = [profile.localSettingsDir, profile.syncSettingsDir].compactMap {
                lastDataWrite(in: $0.appendingPathComponent(chromeId, isDirectory: true))
            }
            guard let newest = dates.max() else { return nil }
            return (profile, newest)
        }
        // A store can have files and still read back empty (an extension that
        // cleared its storage), so take the newest one that actually holds data.
        for candidate in candidates.sorted(by: { $0.written > $1.written }) {
            if let found = try? snapshot(chromeId: chromeId, profile: candidate.profile), !found.isEmpty {
                return candidate.profile
            }
        }
        return nil
    }

    /// Both storage areas of `chromeId` in `profile`. The browser may be running
    /// and holding the databases open, so they're read from a temporary copy;
    /// nothing in the profile is ever written. Keys that aren't UTF-8 and values
    /// that aren't valid JSON are left out.
    static func snapshot(chromeId: String, profile: BrowserProfile) throws -> ExtensionStorageSnapshot {
        guard isExtensionId(chromeId) else { throw ExtensionSettingsTransfer.TransferError.invalidExtensionId(chromeId) }
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory
            .appendingPathComponent("vibeduck-settings-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: scratch) }

        let local = try readStore(profile.localSettingsDir.appendingPathComponent(chromeId, isDirectory: true),
                                  via: scratch.appendingPathComponent("local", isDirectory: true),
                                  area: .local)
        let sync = try readStore(profile.syncSettingsDir.appendingPathComponent(chromeId, isDirectory: true),
                                 via: scratch.appendingPathComponent("sync", isDirectory: true),
                                 area: .sync)
        return ExtensionStorageSnapshot(local: local.kept, sync: sync.kept, dropped: local.dropped + sync.dropped)
    }

    private static func isExtensionId(_ id: String) -> Bool {
        id.utf8.count == 32 && id.utf8.allSatisfy { $0 >= UInt8(ascii: "a") && $0 <= UInt8(ascii: "p") }
    }

    /// LevelDB's numbered data files: write-ahead logs and tables.
    private static func isDataFile(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 2
            && !parts[0].isEmpty && parts[0].allSatisfy { ("0"..."9").contains($0) }
            && ["log", "ldb", "sst"].contains(parts[1])
    }

    /// When a store's data last changed, nil when it holds none. Every write
    /// lands in a .log; merely opening the database touches only LOG and LOCK,
    /// which are ignored here.
    private static func lastDataWrite(in store: URL) -> Date? {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: store, includingPropertiesForKeys: keys)
        else { return nil }
        var newest: Date?
        for file in files where isDataFile(file.lastPathComponent) {
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true, (values.fileSize ?? 0) > 0,
                  let date = values.contentModificationDate else { continue }
            newest = max(newest ?? date, date)
        }
        return newest
    }

    /// What one storage area's read kept, and what it could not use.
    private struct ReadResult {
        var kept: [String: String] = [:]
        var dropped: [ExtensionStorageSnapshot.Dropped] = []
    }

    private static func readStore(_ store: URL, via copy: URL,
                                  area: ExtensionStorageSnapshot.Area) throws -> ReadResult {
        guard FileManager.default.fileExists(atPath: store.path) else { return ReadResult() }
        try copyStore(store, to: copy)
        var result = ReadResult()
        for (rawKey, rawValue) in try LevelDBReader.entries(in: copy) {
            // A key that is not UTF-8 still gets a readable stand-in, so the report
            // names something the user can look for in their browser.
            guard let key = String(data: rawKey, encoding: .utf8) else {
                result.dropped.append(.init(key: String(decoding: rawKey, as: UTF8.self),
                                            area: area, reason: .unreadableKey))
                continue
            }
            guard let value = String(data: rawValue, encoding: .utf8) else {
                result.dropped.append(.init(key: key, area: area, reason: .unreadableValue))
                continue
            }
            guard (try? JSONSerialization.jsonObject(with: rawValue, options: .fragmentsAllowed)) != nil else {
                result.dropped.append(.init(key: key, area: area, reason: .notJSON))
                continue
            }
            result.kept[key] = value
        }
        return result
    }

    /// Copies the files LevelDB reads. The browser can be writing while this
    /// runs, and the order makes that safe: logs first, then CURRENT and the
    /// MANIFEST, then the tables. A log only disappears once a table holding its
    /// data is in the MANIFEST, so if a log is gone the later MANIFEST copy names
    /// that table and the table copy, later still, picks it up. A table that's
    /// still being written isn't in the MANIFEST yet, so the reader skips it.
    private static func copyStore(_ store: URL, to copy: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: copy, withIntermediateDirectories: true)
        let phases: [(String) -> Bool] = [
            { isDataFile($0) && $0.hasSuffix(".log") },
            { $0 == "CURRENT" || $0.hasPrefix("MANIFEST-") },
            { isDataFile($0) && !$0.hasSuffix(".log") },
        ]
        for belongs in phases {
            for name in try fm.contentsOfDirectory(atPath: store.path) where belongs(name) {
                let file = store.appendingPathComponent(name)
                do {
                    try fm.copyItem(at: file, to: copy.appendingPathComponent(name))
                } catch where !fm.fileExists(atPath: file.path) {
                    // Deleted by a compaction since the listing; what replaced it
                    // is in the files copied after this.
                    continue
                }
            }
        }
    }
}
