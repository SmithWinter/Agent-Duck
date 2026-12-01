import Foundation

/// The app's own settings in one file: the choices a user makes in Settings, not
/// what they converted. Exporting writes this JSON, importing applies it back, so a
/// second Mac can be set up the same way without walking every page.
///
/// Deliberately not included: the conversion history and the installed extensions
/// (they travel as the migration archive, because they carry apps and sources), and
/// anything about the signing certificate (it cannot leave the Mac it was made on).
///
/// Every field is optional and every key is written only when this file carries a
/// value for it. A file from an older build therefore never blanks a setting it does
/// not know about, and a file from a newer one is refused outright rather than
/// half-applied.
struct AppSettingsSnapshot: Codable, Equatable {
    /// The format's version. `decode` refuses anything newer than this build writes.
    static let currentVersion = 1

    /// The defaults keys this snapshot owns. The advanced ones are the same keys
    /// `AdvancedConversionSettings` reads, so a change made in Settings and a change
    /// made by an import land in exactly one place.
    enum Key {
        static let appMode = "appMode"
        static let language = "AppleLanguages"
        static let signingSelection = "signingSelection"
        static let autoUpdate = "autoUpdate"
        static let betaChannel = "updates.betaChannel"
        static let adhocAcknowledged = "adhocAcknowledged"
        static let debugBuild = "advanced.debugBuild"
        static let overridePanelQuery = "advanced.overridePanelQuery"
        static let panelQuery = "advanced.panelQuery"
        static let pageScriptPath = "advanced.pageScriptPath"
    }

    var version = AppSettingsSnapshot.currentVersion
    /// `AppMode`'s raw value.
    var appMode: String?
    /// The interface language's code ("en" or "vi"). Applies at the next launch,
    /// because macOS reads it once.
    var language: String?
    /// `SigningSelection`'s raw value.
    var signingSelection: String?
    var autoUpdate: Bool?
    var betaChannel: Bool?
    var adhocAcknowledged: Bool?
    var debugBuild: Bool?
    var overridePanelQuery: Bool?
    var panelQuery: String?
    var pageScriptPath: String?

    /// The keys this file writes, named so `init(from:)` can read the version
    /// leniently. A key this build does not know is ignored on the way in, and a
    /// missing one reads as nil, which leaves the Mac's value alone.
    private enum CodingKeys: String, CodingKey {
        case version, appMode, language, signingSelection, autoUpdate, betaChannel
        case adhocAcknowledged, debugBuild, overridePanelQuery, panelQuery, pageScriptPath
    }

    /// The only language codes the app writes to `AppleLanguages`, so a file it
    /// wrote can be told apart from the macOS-wide list the app domain inherits.
    private static let languageCodes = ["en", "vi"]

    /// The interface language the user actually picked, or nil when they never
    /// picked one. The app's defaults domain also answers with the macOS-wide
    /// `AppleLanguages` list when nothing was saved, and a regional entry from
    /// that list ("en-VN") is not a choice this app made.
    static func savedLanguage(in defaults: UserDefaults = .standard) -> String? {
        guard let first = defaults.stringArray(forKey: Key.language)?.first,
              languageCodes.contains(first) else { return nil }
        return first
    }

    /// The app's settings as they stand right now.
    static func capture(from defaults: UserDefaults = .standard) -> AppSettingsSnapshot {
        AppSettingsSnapshot(
            appMode: defaults.string(forKey: Key.appMode),
            language: savedLanguage(in: defaults),
            signingSelection: defaults.string(forKey: Key.signingSelection),
            autoUpdate: defaults.booleanIfSet(Key.autoUpdate),
            betaChannel: defaults.booleanIfSet(Key.betaChannel),
            adhocAcknowledged: defaults.booleanIfSet(Key.adhocAcknowledged),
            debugBuild: defaults.booleanIfSet(Key.debugBuild),
            overridePanelQuery: defaults.booleanIfSet(Key.overridePanelQuery),
            panelQuery: defaults.string(forKey: Key.panelQuery),
            pageScriptPath: defaults.string(forKey: Key.pageScriptPath))
    }

    /// Writes every value this file carries, and answers the keys it actually
    /// changed. A field it does not carry is left as the Mac has it, and a field
    /// already holding the file's value is not written again, so the confirmation
    /// can say what the import did rather than claim all of it.
    @discardableResult
    func apply(to defaults: UserDefaults = .standard) -> [String] {
        var changed: [String] = []

        func write(_ value: Any, for key: String) {
            defaults.set(value, forKey: key)
            changed.append(key)
        }
        func text(_ key: String, _ value: String?) {
            guard let value, defaults.string(forKey: key) != value else { return }
            write(value, for: key)
        }
        func flag(_ key: String, _ value: Bool?) {
            // An unset key reads as false everywhere else in the app, so a file
            // carrying false over an unset key changes nothing.
            guard let value, (defaults.booleanIfSet(key) ?? false) != value else { return }
            write(value, for: key)
        }

        text(Key.appMode, appMode)
        if let language, Self.languageCodes.contains(language),
           defaults.stringArray(forKey: Key.language)?.first != language {
            write([language], for: Key.language)
        }
        text(Key.signingSelection, signingSelection)
        flag(Key.autoUpdate, autoUpdate)
        flag(Key.betaChannel, betaChannel)
        flag(Key.adhocAcknowledged, adhocAcknowledged)
        flag(Key.debugBuild, debugBuild)
        flag(Key.overridePanelQuery, overridePanelQuery)
        text(Key.panelQuery, panelQuery)
        text(Key.pageScriptPath, pageScriptPath)
        return changed
    }

    /// How many settings the file carries, for the line the import confirmation shows.
    var count: Int {
        [appMode, language, signingSelection, panelQuery, pageScriptPath].compactMap { $0 }.count
            + [autoUpdate, betaChannel, adhocAcknowledged, debugBuild, overridePanelQuery]
                .compactMap { $0 }.count
    }

    /// The file's bytes, formatted so a person who opens it can read it.
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Writes the file. Atomic, so an interrupted save — or a full disk — never
    /// leaves half a file for a later import to read.
    func write(to url: URL) throws {
        try encoded().write(to: url, options: .atomic)
    }

    /// Reads a file the user picked. A path that can't be read and a file that
    /// isn't this shape both come back as `Failure.notASnapshot`, because the
    /// user's next step is the same either way.
    static func read(from url: URL) throws -> AppSettingsSnapshot {
        guard let data = try? Data(contentsOf: url) else { throw Failure.notASnapshot }
        return try decode(data)
    }

    /// Reads a file this app wrote. `Failure.notASnapshot` covers both "not JSON" and
    /// "JSON that isn't this shape", because the user's next step is the same.
    static func decode(_ data: Data) throws -> AppSettingsSnapshot {
        let snapshot: AppSettingsSnapshot
        do {
            snapshot = try JSONDecoder().decode(AppSettingsSnapshot.self, from: data)
        } catch {
            throw Failure.notASnapshot
        }
        guard snapshot.version <= currentVersion else { throw Failure.newerVersion(snapshot.version) }
        return snapshot
    }

    enum Failure: LocalizedError {
        case notASnapshot
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .notASnapshot:
                return String(localized: "That file isn't an Agent Duck settings file.")
            case let .newerVersion(version):
                return String(localized: "That file was written by a newer version of Agent Duck (settings file version \(version)), so it can't be read here.")
            }
        }
    }
}

extension AppSettingsSnapshot {
    /// Reads a file one key at a time, in an extension so the memberwise
    /// initializer `capture` uses still exists. A file that names no version was
    /// written before the field existed and is read at this build's version; a
    /// file that names a newer one is refused in `decode`, after the version is
    /// known. Every other key is optional, so a partial file carries what it has
    /// and leaves the rest of the Mac's settings alone.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decodeIfPresent(Int.self, forKey: .version)
        self.init(version: version ?? Self.currentVersion,
                  appMode: try container.decodeIfPresent(String.self, forKey: .appMode),
                  language: try container.decodeIfPresent(String.self, forKey: .language),
                  signingSelection: try container.decodeIfPresent(String.self, forKey: .signingSelection),
                  autoUpdate: try container.decodeIfPresent(Bool.self, forKey: .autoUpdate),
                  betaChannel: try container.decodeIfPresent(Bool.self, forKey: .betaChannel),
                  adhocAcknowledged: try container.decodeIfPresent(Bool.self, forKey: .adhocAcknowledged),
                  debugBuild: try container.decodeIfPresent(Bool.self, forKey: .debugBuild),
                  overridePanelQuery: try container.decodeIfPresent(Bool.self, forKey: .overridePanelQuery),
                  panelQuery: try container.decodeIfPresent(String.self, forKey: .panelQuery),
                  pageScriptPath: try container.decodeIfPresent(String.self, forKey: .pageScriptPath))
    }
}

private extension UserDefaults {
    /// A stored boolean, or nil when the key was never written. `bool(forKey:)`
    /// answers false for a key that isn't there, which would silently turn a setting
    /// on import that the file never mentioned.
    func booleanIfSet(_ key: String) -> Bool? {
        object(forKey: key) as? Bool
    }
}
