import Foundation

/// Logs a storage failure. The user can't act on these in the moment, so they go
/// to the system log rather than an alert.
func logStorageError(_ message: String) {
    NSLog("Vibeduck storage: %@", message)
}

/// The history file as written: `{schemaVersion, records}`. Icons are not in it.
struct HistoryFile: Codable {
    var schemaVersion: Int
    var records: [ConversionRecord]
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

        var errorDescription: String? {
            switch self {
            case let .unsupportedVersion(version):
                return "history.json has schema version \(version), which this build doesn't read."
            case .verificationFailed:
                return "history.json did not read back the records it was written with."
            }
        }
    }

    /// The live store. Under the test host it is a throwaway folder, so a test run
    /// never reads or writes the user's data.
    static var application: HistoryStore {
        HistoryStore(root: applicationRoot)
    }

    /// The app-support folder for the history, icons, backups and the archive.
    static var applicationRoot: URL {
        if TestHost.isRunning {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("vibeduck-test-host", isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vibeduck", isDirectory: true)
    }

    /// The defaults the 1.x history was stored in. The test host gets its own
    /// suite, so it never reads the app's real preferences.
    static var legacyDefaults: UserDefaults {
        if TestHost.isRunning {
            guard let suite = UserDefaults(suiteName: "com.smithwinter.vibeduck.test-host") else {
                preconditionFailure("the test-host defaults suite must exist")
            }
            return suite
        }
        return .standard
    }

    var fileURL: URL { root.appendingPathComponent("history.json") }
    var iconsURL: URL { root.appendingPathComponent("icons", isDirectory: true) }
    var backupURL: URL { root.appendingPathComponent("backup", isDirectory: true) }

    // MARK: - history.json

    /// The records in history.json, or nil when the file doesn't exist yet. Throws
    /// when the file can't be decoded or is from a schema this build doesn't read.
    func read() throws -> [ConversionRecord]? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let file = try JSONDecoder().decode(HistoryFile.self, from: Data(contentsOf: fileURL))
        guard file.schemaVersion == Self.schemaVersion else {
            throw StoreError.unsupportedVersion(file.schemaVersion)
        }
        return file.records
    }

    /// Writes history.json atomically. Throws on an encode or write failure, so
    /// the caller can report it instead of losing the change silently.
    func write(_ records: [ConversionRecord]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Self.encode(records).write(to: fileURL, options: .atomic)
    }

    /// The bytes history.json holds for `records`. Sorted keys keep the output stable.
    static func encode(_ records: [ConversionRecord]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(HistoryFile(schemaVersion: schemaVersion, records: records))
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

    /// The history to show at launch. A readable history.json is loaded as it is.
    /// Otherwise this is the first launch with this store: the 1.x defaults blob
    /// and the archive listing are backed up first, then the blob is imported,
    /// written and read back. A file that can't be read is moved aside, never
    /// overwritten.
    func open(defaults: UserDefaults, sourcesDir: URL, now: Date = Date()) -> [ConversionRecord] {
        do {
            if let stored = try read() {
                return withIcons(stored)
            }
        } catch {
            moveAside(reason: error)
        }
        backUp(defaults: defaults, sourcesDir: sourcesDir, now: now)
        return importLegacy(defaults: defaults)
    }

    /// Imports the 1.x blob into history.json and reads the file back to confirm it.
    /// Records that share an identity keep only the newest, as the list does.
    private func importLegacy(defaults: UserDefaults) -> [ConversionRecord] {
        guard let blob = defaults.data(forKey: Self.legacyDefaultsKey) else {
            // Nothing to import: an empty history marks this store as opened.
            persistEmpty()
            return []
        }
        let legacy: [LegacyRecord]
        do {
            legacy = try JSONDecoder().decode([LegacyRecord].self, from: blob)
        } catch {
            logStorageError("the 1.x history couldn't be decoded and was not imported: \(error.localizedDescription)")
            return []
        }

        var records: [ConversionRecord] = []
        var identities = Set<String>()
        for item in legacy where identities.insert(item.record.identityKey).inserted {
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

        do {
            try write(records)
        } catch {
            logStorageError("couldn't write history.json during the 1.x import: \(error.localizedDescription)")
            return records
        }
        if !readBackMatches(records) {
            logStorageError("history.json did not read back the 1.x records; the import will run again on the next launch.")
            try? FileManager.default.removeItem(at: fileURL)
        }
        return records
    }

    /// True when history.json reads back to exactly `records`, compared in their
    /// stored form (icons are files, so they are not part of it).
    private func readBackMatches(_ records: [ConversionRecord]) -> Bool {
        guard let readBack = try? read(),
              let stored = try? Self.encode(readBack),
              let expected = try? Self.encode(records) else { return false }
        return stored == expected
    }

    private func persistEmpty() {
        do {
            try write([])
        } catch {
            logStorageError("couldn't create history.json: \(error.localizedDescription)")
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
    /// name, so nothing in it is lost.
    private func moveAside(reason: Error) {
        let target = root.appendingPathComponent("history-unreadable-\(Int(Date().timeIntervalSince1970)).json")
        logStorageError("history.json couldn't be read (\(reason.localizedDescription)); moving it to \(target.lastPathComponent).")
        do {
            try FileManager.default.moveItem(at: fileURL, to: target)
        } catch {
            logStorageError("history.json couldn't be moved aside: \(error.localizedDescription)")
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
private struct LegacyRecord: Decodable {
    let record: ConversionRecord
    let iconData: Data?

    private enum IconKey: String, CodingKey { case iconData }

    init(from decoder: Decoder) throws {
        record = try ConversionRecord(from: decoder)
        iconData = try decoder.container(keyedBy: IconKey.self).decodeIfPresent(Data.self, forKey: .iconData)
    }
}
