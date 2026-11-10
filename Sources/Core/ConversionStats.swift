import Foundation

/// One conversion attempt, as the stats file records it.
///
/// Nothing here identifies the Mac or the person using it: no paths, no extension
/// display names, no host name, no account. The extension is named by its public
/// Chrome id, which is what a compatibility table needs and what the store already
/// publishes. The day is the finest time resolution kept, because a full timestamp
/// is a fingerprint and a day is enough to see a regression land.
struct ConversionStat: Codable, Identifiable, Equatable {
    /// How the attempt ended. A run the user cancelled is not recorded at all: it
    /// says nothing about whether the extension converts.
    enum Outcome: String, Codable {
        case ok
        case failed
        /// The engine never started, so the run says nothing about the extension.
        case launchFailed
    }

    /// Where the source came from. A store install can be re-fetched and compared
    /// against the store's current version; a file cannot.
    enum Source: String, Codable {
        case store
        case file
    }

    var id = UUID()
    /// `yyyy-MM-dd` in UTC, the one form that reads the same in every locale.
    var day: String
    var appVersion: String
    var build: String
    /// Major and minor only, e.g. `26.1`. The patch level adds nothing a
    /// compatibility table can use.
    var macOS: String
    var arch: String
    var engineVersion: String?
    var outcome: Outcome
    /// The known-failure key without its `failure.cause.` prefix, e.g.
    /// `build_failed`. Nil when the run succeeded, or when the reason was one the
    /// failure table doesn't know. The CLI's raw text is never kept: it can carry
    /// a path.
    var failureKind: String?
    /// The analyzer's categories for a run it refused, e.g. `["icons", "api"]`.
    /// The messages are left out because they name files inside the extension.
    var compatibility: [String]?
    /// The extension's public Chrome id, when the run knew it.
    var chromeId: String?
    /// The upstream extension version at build time.
    var extensionVersion: String?
    var source: Source
    /// True when the build came out ad-hoc signed, which makes Safari disable the
    /// extension every time it quits. Nil when the run never produced a build.
    var adHoc: Bool?
    var debug: Bool
    /// How long the engine ran, in whole seconds.
    var seconds: Int?
    /// True once the uploader has delivered this entry. Nil reads as not sent.
    var uploaded: Bool?
}

/// The machine facts every entry carries, read once per run.
enum StatsEnvironment {
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
    }

    /// `major.minor`, from the running system rather than a string that carries
    /// the build number.
    static var macOS: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion)"
    }

    /// The slice this process is running, which is what a build failure depends on.
    static var arch: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }

    /// `yyyy-MM-dd` in UTC.
    static func day(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: now)
    }
}

/// The stats file as written: `{schemaVersion, entries}`.
struct ConversionStatsFile: Codable {
    var schemaVersion: Int
    var entries: [ConversionStat]
}

/// Where the stats live: `stats.json` beside `history.json`. The root is injected,
/// so tests point it at a temporary folder and never touch the user's data.
///
/// Every method here is best-effort and returns nothing: a stats write that fails
/// must never fail a conversion, so a storage error goes to the system log the way
/// the history's do. The file is a rolling window — the oldest entries go first —
/// so a long-lived install doesn't grow without bound.
struct ConversionStatsStore {
    static let schemaVersion = 1
    /// How many entries are kept.
    static let capacity = 500

    let root: URL

    /// The live store. Under the test host it is a throwaway folder, because it
    /// shares the history's root.
    static var application: ConversionStatsStore {
        ConversionStatsStore(root: HistoryStore.applicationRoot)
    }

    var fileURL: URL { root.appendingPathComponent("stats.json") }

    /// The entries on disk, oldest first. A missing or unreadable file reads as
    /// empty: losing stats is not worth an alert.
    func read() -> [ConversionStat] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        guard let file = try? JSONDecoder().decode(ConversionStatsFile.self, from: data),
              file.schemaVersion == Self.schemaVersion else {
            logStorageError("stats.json is unreadable or from another schema; starting a new file")
            return []
        }
        return file.entries
    }

    /// Adds one entry, dropping the oldest when the file is full.
    func append(_ stat: ConversionStat) {
        var entries = read()
        entries.append(stat)
        if entries.count > Self.capacity {
            entries.removeFirst(entries.count - Self.capacity)
        }
        write(entries)
    }

    /// Marks the entries the uploader delivered, so the next flush skips them.
    func markUploaded(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        var entries = read()
        var changed = false
        for index in entries.indices where ids.contains(entries[index].id) {
            entries[index].uploaded = true
            changed = true
        }
        guard changed else { return }
        write(entries)
    }

    /// The entries the uploader has not delivered yet, oldest first.
    func pending() -> [ConversionStat] {
        read().filter { $0.uploaded != true }
    }

    /// Empties the file. Used by the Settings switch when the user turns sharing
    /// off, so nothing collected under the old choice is sent later.
    func clear() {
        write([])
    }

    private func write(_ entries: [ConversionStat]) {
        let file = ConversionStatsFile(schemaVersion: Self.schemaVersion, entries: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try encoder.encode(file).write(to: fileURL, options: .atomic)
        } catch {
            logStorageError("could not write stats.json: \(error.localizedDescription)")
        }
    }
}

/// The JSON the uploader posts and the export writes.
enum ConversionStatsPayload {
    /// `pretty` is for the file the user reads; the upload sends the compact form.
    static func encode(_ entries: [ConversionStat], pretty: Bool) -> Data? {
        let file = ConversionStatsFile(schemaVersion: ConversionStatsStore.schemaVersion, entries: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted] : [.sortedKeys]
        return try? encoder.encode(file)
    }
}
