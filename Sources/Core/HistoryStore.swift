import Foundation

/// Logs a storage failure. The user can't act on these in the moment, so they go
/// to the system log rather than an alert.
func logStorageError(_ message: String) {
    NSLog("Vibeduck storage: %@", message)
}

/// The history file as written: `{schemaVersion, records, legacyImported}`. Icons
/// are not in it. `legacyImported` is true once the 1.x blob is settled, either
/// imported or found missing. Files written before it existed read as false.
struct HistoryFile: Codable {
    var schemaVersion: Int
    var records: [ConversionRecord]
    var legacyImported: Bool?
}

/// Where the history lives: `history.json`, one `icons/<uuid>.png` per record,
/// and `backup/` for copies taken before a migration. The root is injected, so
/// tests point it at a temporary folder and never touch the user's data.
struct HistoryStore {
    static let schemaVersion = 1
    /// The UserDefaults key the 1.x history used. It is kept after the migration,
    /// so rolling back to 1.x still finds the history.
    static let legacyDefaultsKey = "conversionHistory"

    let root: URL

    enum StoreError: LocalizedError {
        case unsupportedVersion(Int)
        case verificationFailed
        case readOnlyThisLaunch

        var errorDescription: String? {
            switch self {
            case let .unsupportedVersion(version):
                return "history.json has schema version \(version), which this build doesn't read."
            case .verificationFailed:
                return "history.json did not read back the records it was written with."
            case .readOnlyThisLaunch:
                return "history.json is unreadable and could not be moved aside, so this launch is read-only."
            }
        }
    }

    /// Set by `open` when an unreadable history.json can't even be moved aside:
    /// this launch must not write the file, or it would replace the unreadable
    /// bytes with an empty history. A rename in the same folder usually fails for
    /// the same reason the write would, but the guarantee holds by this flag, not
    /// by that coincidence. A reference box because callers hold the store as a
    /// `let` (so `open` cannot be `mutating`) and the flag must survive to later
    /// writes on the same instance.
    private let readOnlyFlag = ReadOnlyFlag()
    /// True after `open` had to leave an unreadable history.json in place.
    var readOnly: Bool { readOnlyFlag.value }

    private final class ReadOnlyFlag {
        var value = false
    }

    /// The live store. Under the test host it is a throwaway folder, so a test run
    /// never reads or writes the user's data.
    static var application: HistoryStore {
        HistoryStore(root: applicationRoot)
    }

    /// The app-support folder for the history, icons, backups and the archive.
    static var applicationRoot: URL {
        if TestHost.isRunning {
            return testHostState.root
        }
        return AppPaths.supportRoot
    }

    /// The defaults the 1.x history was stored in. The test host gets its own
    /// suite, so it never reads the app's real preferences.
    static var legacyDefaults: UserDefaults {
        if TestHost.isRunning {
            return testHostState.defaults
        }
        return .standard
    }

    /// The test host's folder and defaults suite. The first use in a process empties
    /// both, so a run never starts from what an earlier run left behind.
    private static let testHostState: (root: URL, defaults: UserDefaults) = {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("vibeduck-test-host", isDirectory: true)
        // A folder that cannot be removed is reported by the first test that writes into it.
        try? fileManager.removeItem(at: root)
        guard let suite = UserDefaults(suiteName: "com.smithwinter.agentduck.test-host") else {
            preconditionFailure("the test-host defaults suite must exist")
        }
        for key in suite.dictionaryRepresentation().keys {
            suite.removeObject(forKey: key)
        }
        return (root, suite)
    }()

    var fileURL: URL { root.appendingPathComponent("history.json") }
    var iconsURL: URL { root.appendingPathComponent("icons", isDirectory: true) }
    var backupURL: URL { root.appendingPathComponent("backup", isDirectory: true) }

    // MARK: - history.json

    /// The records in history.json, or nil when the file doesn't exist yet. Throws
    /// when the file can't be decoded or is from a schema this build doesn't read.
    func read() throws -> [ConversionRecord]? {
        try readFile()?.file.records
    }

    /// A history.json as read. `skipped` counts the record entries that didn't decode;
    /// they are left out of `file.records`.
    private struct StoredFile {
        let file: HistoryFile
        let skipped: Int
    }

    /// The file as stored, or nil when it doesn't exist yet. Each record decodes on its
    /// own, so one malformed entry is counted in `skipped` instead of failing the file.
    /// Throws when the top level can't be decoded or the schema is one this build doesn't read.
    private func readFile() throws -> StoredFile? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let lossy = try JSONDecoder().decode(LossyHistoryFile.self, from: Data(contentsOf: fileURL))
        guard lossy.schemaVersion == Self.schemaVersion else {
            throw StoreError.unsupportedVersion(lossy.schemaVersion)
        }
        let file = HistoryFile(schemaVersion: lossy.schemaVersion, records: lossy.records,
                               legacyImported: lossy.legacyImported)
        return StoredFile(file: file, skipped: lossy.skipped)
    }

    /// Writes `records` to history.json atomically. The 1.x import state already on
    /// disk is kept: a missing or unreadable file counts as not settled, so a change
    /// made before the import runs doesn't settle it. A file from a newer schema is
    /// never written over; the error is thrown and the file is left as it is. Throws on
    /// an encode or write failure, so the caller can report it instead of losing the change silently.
    func write(_ records: [ConversionRecord]) throws {
        let settled: Bool
        do {
            settled = try readFile()?.file.legacyImported ?? false
        } catch let error as StoreError {
            throw error
        } catch {
            // The file is there but can't be read: a disk error, or another process
            // caught mid-write. The write below replaces it, so the copy is the only
            // way back to what it held.
            keepUnreadableCopy()
            settled = false
        }
        try writeFile(HistoryFile(schemaVersion: Self.schemaVersion, records: records, legacyImported: settled))
    }

    private func writeFile(_ file: HistoryFile) throws {
        guard !readOnlyFlag.value else { throw StoreError.readOnlyThisLaunch }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Self.encode(file).write(to: fileURL, options: .atomic)
    }

    /// The bytes history.json holds for `file`. Sorted keys keep the output stable.
    static func encode(_ file: HistoryFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    // MARK: - Icons

    func writeIcon(_ png: Data, id: UUID) throws {
        try FileManager.default.createDirectory(at: iconsURL, withIntermediateDirectories: true)
        try png.write(to: iconURL(for: id), options: .atomic)
    }

    func readIcon(id: UUID) -> Data? {
        try? Data(contentsOf: iconURL(for: id))
    }

    func removeIcon(id: UUID) {
        let url = iconURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            logStorageError("couldn't remove an icon: \(error.localizedDescription)")
        }
    }

    private func iconURL(for id: UUID) -> URL {
        iconsURL.appendingPathComponent("\(id.uuidString).png")
    }

    // MARK: - Opening

    /// The history to show at launch. A history.json whose 1.x import is settled is
    /// loaded as it is. Otherwise the 1.x defaults blob and the archive listing are
    /// backed up, and the blob is merged in: a record already stored wins over the
    /// blob's record with the same id. A file whose top level can't be read, or that
    /// is from a newer schema, is moved aside, never overwritten. A single malformed
    /// record costs only itself: the rest load, and the file is copied into backup/
    /// before anything can rewrite it without that entry.
    func open(defaults: UserDefaults, sourcesDir: URL, now: Date = Date()) -> [ConversionRecord] {
        var stored: StoredFile? = nil
        do {
            stored = try readFile()
        } catch {
            // A file that can't even be moved aside stays where it is, and this
            // launch opens read-only: settling the import would write an empty
            // history over the unreadable-but-present file.
            if !moveAside(reason: error, now: now) {
                readOnlyFlag.value = true
                logStorageError("opening history read-only; nothing will be written this launch.")
                return []
            }
        }
        if let stored, stored.skipped > 0 {
            keepRawCopy(now: now, skipped: stored.skipped)
        }
        if let stored, stored.file.legacyImported == true {
            return withIcons(stored.file.records)
        }
        backUp(defaults: defaults, sourcesDir: sourcesDir, now: now)
        return importLegacy(defaults: defaults, existing: withIcons(stored?.file.records ?? []))
    }

    /// Merges the 1.x blob into `existing`, the records already in history.json, and
    /// writes the file with the import settled. A record already stored wins over
    /// the blob's record with the same id. Stored records keep their order, and the
    /// imported ones follow in blob order. Records that share an identity are all
    /// kept, since 1.x could install two bundles under one store id.
    private func importLegacy(defaults: UserDefaults, existing: [ConversionRecord]) -> [ConversionRecord] {
        guard let blob = defaults.data(forKey: Self.legacyDefaultsKey) else {
            // Nothing to import, so the import is settled and the stored records stand.
            settle(existing)
            return existing
        }
        let parsed: LegacyBlob
        do {
            parsed = try Self.parseLegacy(blob)
        } catch {
            // Not settled and the file is left alone, so the next launch runs the import again.
            logStorageError("the 1.x history couldn't be decoded and was not imported: \(error.localizedDescription)")
            return existing
        }
        if parsed.skipped > 0 {
            logStorageError("\(parsed.skipped) 1.x history entries couldn't be read and were not imported.")
        }
        if parsed.iconsDropped > 0 {
            logStorageError("\(parsed.iconsDropped) 1.x history icons couldn't be read; those records were imported without one.")
        }

        var records = existing
        var seenIDs = Set(existing.map(\.id))
        for item in parsed.records where seenIDs.insert(item.record.id).inserted {
            var record = item.record
            record.iconData = item.iconData
            if let png = item.iconData {
                do {
                    try writeIcon(png, id: record.id)
                } catch {
                    logStorageError("couldn't write the icon for \(record.resolvedAppName): \(error.localizedDescription)")
                }
            }
            records.append(record)
        }

        let file = HistoryFile(schemaVersion: Self.schemaVersion, records: records, legacyImported: true)
        let original = try? Data(contentsOf: fileURL)
        do {
            try writeFile(file)
        } catch {
            logStorageError("couldn't write history.json during the 1.x import: \(error.localizedDescription)")
            return records
        }
        if !readBackMatches(file) {
            logStorageError("history.json did not read back the 1.x records; the import will run again on the next launch.")
            restore(original)
        }
        return records
    }

    /// Decodes a 1.x blob. An element that doesn't decode is dropped and counted in
    /// `skipped`, so one bad entry doesn't cost the rest. A record whose icon doesn't
    /// decode is kept without it and counted in `iconsDropped`. A blob that isn't an
    /// array throws.
    static func parseLegacy(_ blob: Data) throws -> LegacyBlob {
        let elements = try JSONDecoder().decode([LossyLegacyElement].self, from: blob)
        let records = elements.compactMap(\.record)
        return LegacyBlob(records: records,
                          skipped: elements.count - records.count,
                          iconsDropped: records.filter(\.iconUnreadable).count)
    }

    /// True when history.json reads back to exactly `file`, compared in its stored
    /// form (icons are files, so they are not part of it).
    private func readBackMatches(_ file: HistoryFile) -> Bool {
        guard let readBack = try? readFile()?.file,
              let stored = try? Self.encode(readBack),
              let expected = try? Self.encode(file) else { return false }
        return stored == expected
    }

    /// Writes `records` with the 1.x import marked settled, so later launches don't
    /// look at the blob again.
    private func settle(_ records: [ConversionRecord]) {
        do {
            try writeFile(HistoryFile(schemaVersion: Self.schemaVersion, records: records, legacyImported: true))
        } catch {
            logStorageError("couldn't create history.json: \(error.localizedDescription)")
        }
    }

    /// Puts history.json back as it was before a write that didn't read back.
    private func restore(_ original: Data?) {
        do {
            if let original {
                try original.write(to: fileURL, options: .atomic)
            } else {
                try FileManager.default.removeItem(at: fileURL)
            }
        } catch {
            logStorageError("couldn't restore history.json: \(error.localizedDescription)")
        }
    }

    private func withIcons(_ records: [ConversionRecord]) -> [ConversionRecord] {
        records.map { record in
            var loaded = record
            loaded.iconData = readIcon(id: record.id)
            return loaded
        }
    }

    /// Moves an unreadable history.json out of the way. It is kept under a new
    /// name, so nothing in it is lost. Returns false when the move itself failed,
    /// in which case the unreadable file is still in place.
    @discardableResult
    private func moveAside(reason: Error, now: Date = Date()) -> Bool {
        let target = root.appendingPathComponent("history-unreadable-\(Int(now.timeIntervalSince1970)).json")
        logStorageError("history.json couldn't be read (\(reason.localizedDescription)); moving it to \(target.lastPathComponent).")
        do {
            try FileManager.default.moveItem(at: fileURL, to: target)
            return true
        } catch {
            logStorageError("history.json couldn't be moved aside: \(error.localizedDescription)")
            return false
        }
    }

    /// Copies history.json, as it was read, into backup/ when some of its entries
    /// didn't decode. The copy is kept because the next write drops those entries.
    /// The file itself stays where it is.
    private func keepRawCopy(now: Date, skipped: Int) {
        let target = backupURL.appendingPathComponent(
            "history-skipped-\(Self.dayStamp(now))-\(UUID().uuidString.prefix(8)).json")
        do {
            try FileManager.default.createDirectory(at: backupURL, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: fileURL, to: target)
            logStorageError("\(skipped) history entries couldn't be read and are left out of history.json; the file was copied to backup/\(target.lastPathComponent).")
        } catch {
            logStorageError("\(skipped) history entries couldn't be read, and history.json couldn't be copied to backup/: \(error.localizedDescription)")
        }
    }

    /// Copies a history.json that couldn't be read at all into backup/, so the write
    /// that replaces it does not destroy what it held. The file itself stays where it
    /// is until the write swaps it out, so a write that then fails loses nothing.
    private func keepUnreadableCopy(now: Date = Date()) {
        let target = backupURL.appendingPathComponent(
            "history-unreadable-\(Self.dayStamp(now))-\(UUID().uuidString.prefix(8)).json")
        do {
            try FileManager.default.createDirectory(at: backupURL, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: fileURL, to: target)
            logStorageError("history.json couldn't be read; it was copied to backup/\(target.lastPathComponent) before being replaced.")
        } catch {
            logStorageError("history.json couldn't be read, and it couldn't be copied to backup/: \(error.localizedDescription)")
        }
    }

    /// Copies the 1.x defaults blob and the archive listing into backup/, dated.
    /// Nothing is moved or deleted.
    private func backUp(defaults: UserDefaults, sourcesDir: URL, now: Date) {
        let stamp = Self.dayStamp(now)
        do {
            try FileManager.default.createDirectory(at: backupURL, withIntermediateDirectories: true)
        } catch {
            logStorageError("couldn't create the backup folder: \(error.localizedDescription)")
            return
        }
        if let blob = defaults.data(forKey: Self.legacyDefaultsKey) {
            do {
                let plist = try PropertyListEncoder().encode(blob)
                try plist.write(to: backupURL.appendingPathComponent("history-\(stamp).plist"), options: .atomic)
            } catch {
                logStorageError("couldn't back up the 1.x history: \(error.localizedDescription)")
            }
        }
        let listing = ((try? FileManager.default.subpathsOfDirectory(atPath: sourcesDir.path)) ?? []).sorted()
        do {
            try (listing.joined(separator: "\n") + "\n")
                .write(to: backupURL.appendingPathComponent("sources-\(stamp).txt"),
                       atomically: true, encoding: .utf8)
        } catch {
            logStorageError("couldn't back up the archive listing: \(error.localizedDescription)")
        }
    }

    /// The local calendar day as `yyyy-MM-dd`, in Asia/Saigon, which names the backups.
    static func dayStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Saigon")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

/// A record as the 1.x defaults blob stored it: the record plus the PNG that the
/// current format keeps as a file beside history.json.
struct LegacyRecord: Decodable {
    let record: ConversionRecord
    let iconData: Data?
    /// True when the record's icon was present but couldn't be decoded. The record
    /// is still kept, without its icon.
    let iconUnreadable: Bool

    private enum IconKey: String, CodingKey { case iconData }

    init(from decoder: Decoder) throws {
        record = try ConversionRecord(from: decoder)
        let icon = try decoder.container(keyedBy: IconKey.self)
        do {
            iconData = try icon.decodeIfPresent(Data.self, forKey: .iconData)
            iconUnreadable = false
        } catch {
            iconData = nil
            iconUnreadable = true
        }
    }
}

/// A 1.x blob as far as it could be read: the records, the entries that were
/// dropped, and how many records lost an unreadable icon.
struct LegacyBlob {
    let records: [LegacyRecord]
    let skipped: Int
    let iconsDropped: Int
}

/// One element of the 1.x array. The element itself always decodes, so a malformed
/// entry becomes nil and the array keeps going past it.
private struct LossyLegacyElement: Decodable {
    let record: LegacyRecord?

    init(from decoder: Decoder) throws {
        record = try? LegacyRecord(from: decoder)
    }
}

/// history.json as read. Every record entry decodes on its own, so a malformed one is
/// counted in `skipped` and left out, and the rest of the file still loads.
private struct LossyHistoryFile: Decodable {
    let schemaVersion: Int
    let records: [ConversionRecord]
    let skipped: Int
    let legacyImported: Bool?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, records, legacyImported
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        legacyImported = try container.decodeIfPresent(Bool.self, forKey: .legacyImported)
        let elements = try container.decode([LossyHistoryElement].self, forKey: .records)
        records = elements.compactMap(\.record)
        skipped = elements.count - records.count
    }
}

/// One element of the history's record array. It never throws, so a malformed record
/// becomes nil instead of failing the whole array.
private struct LossyHistoryElement: Decodable {
    let record: ConversionRecord?

    init(from decoder: Decoder) throws {
        record = try? ConversionRecord(from: decoder)
    }
}
