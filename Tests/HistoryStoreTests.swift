import XCTest
@testable import Vibeduck

/// Covers the history file: the 1.x defaults import, icons as files, backups,
/// record identity and the failure paths. Every test works in its own temporary
/// folder and its own UserDefaults suite, so the user's data is never touched.
@MainActor
final class HistoryStoreTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    /// Trash entries created by these tests, removed again in tearDown.
    private var trashed: [URL] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-history-tests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("Vibeduck", isDirectory: true)
        sources = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        suiteName = "vibeduck-history-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        ExtensionUpdater.root = sources
    }

    override func tearDownWithError() throws {
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        for url in trashed { try? FileManager.default.removeItem(at: url) }
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - Import from the 1.x defaults

    func testDefaultsImportKeepsEveryFieldAndTheIcon() throws {
        let icon = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        var full = record(name: "Dark Reader", storeId: "eifflpmocdbdmepbjaopkkhbfmdgijcc",
                          chromeId: "eifflpmocdbdmepbjaopkkhbfmdgijcc", version: "4.7.1")
        full.installedPath = "/Applications/Dark Reader.app"
        full.adHoc = false
        full.lastUpdateFailed = true
        full.lastUpdateCheck = Date(timeIntervalSince1970: 1_731_000_000)
        full.debug = true
        full.iconData = icon
        let plain = record(name: "Unpacked", chromeId: nil)
        defaults.set(try legacyBlob([full, plain], icons: [full.id: icon]), forKey: HistoryStore.legacyDefaultsKey)

        let loaded = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(loaded.count, 2)
        assertSame(loaded[0], full)
        assertSame(loaded[1], plain)
        XCTAssertEqual(loaded[0].iconData, icon)
        XCTAssertNil(loaded[1].iconData)
    }

    func testImportWritesJSONWithoutIconBytesAndIconsAsFiles() throws {
        let icon = Data([9, 8, 7])
        var item = record(name: "Dark Reader")
        item.iconData = icon
        defaults.set(try legacyBlob([item], icons: [item.id: icon]), forKey: HistoryStore.legacyDefaultsKey)

        _ = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        let json = try String(contentsOf: root.appendingPathComponent("history.json"), encoding: .utf8)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(object["schemaVersion"] as? Int, 1)
        let stored = try XCTUnwrap(object["records"] as? [[String: Any]])
        XCTAssertNil(stored.first?["iconData"], "icon bytes belong in icons/, not in history.json")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("icons/\(item.id.uuidString).png")), icon)
    }

    func testLaterLaunchesReadTheFileNotTheDefaults() throws {
        defaults.set(try legacyBlob([record(name: "First")], icons: [:]), forKey: HistoryStore.legacyDefaultsKey)
        let store = HistoryStore(root: root)
        let first = store.open(defaults: defaults, sourcesDir: sources)

        defaults.set(try legacyBlob([record(name: "Changed")], icons: [:]), forKey: HistoryStore.legacyDefaultsKey)
        let second = store.open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(second.map(\.id), first.map(\.id))
        XCTAssertEqual(second.map(\.name), ["First"])
    }

    func testLegacyDefaultsKeyIsKeptAfterTheImport() throws {
        defaults.set(try legacyBlob([record(name: "Kept")], icons: [:]), forKey: HistoryStore.legacyDefaultsKey)

        _ = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertNotNil(defaults.data(forKey: HistoryStore.legacyDefaultsKey))
    }

    // MARK: - Backups

    func testFirstLaunchBacksUpTheBlobAndTheArchiveListing() throws {
        let blob = try legacyBlob([record(name: "Backed up")], icons: [:])
        defaults.set(blob, forKey: HistoryStore.legacyDefaultsKey)
        try "old".write(to: sources.appendingPathComponent("Sample.crx"), atomically: true, encoding: .utf8)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-06T18:30:00Z"))

        _ = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources, now: now)

        let plist = root.appendingPathComponent("backup/history-2026-11-07.plist")
        let backedUp = try PropertyListDecoder().decode(Data.self, from: Data(contentsOf: plist))
        XCTAssertEqual(backedUp, blob)
        let listing = root.appendingPathComponent("backup/sources-2026-11-07.txt")
        XCTAssertEqual(try String(contentsOf: listing, encoding: .utf8), "Sample.crx\n")
    }

    func testBackupDayUsesAsiaSaigonTime() throws {
        // 18:30 UTC on the 6th is 01:30 on the 7th in Ho Chi Minh City (UTC+7).
        let late = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-06T18:30:00Z"))
        XCTAssertEqual(HistoryStore.dayStamp(late), "2026-11-07")
    }

    // MARK: - Identity

    func testIdentityPrefersStoreIdThenChromeIdThenName() {
        XCTAssertEqual(ConversionRecord.identityKey(storeId: "store", chromeId: "chrome", appName: "Name"), "store")
        XCTAssertEqual(ConversionRecord.identityKey(storeId: nil, chromeId: "chrome", appName: "Name"), "chrome")
        XCTAssertEqual(ConversionRecord.identityKey(storeId: nil, chromeId: nil, appName: "Dark  Reader"), "Dark Reader",
                       "a name without ids is keyed by its sanitized form")
    }

    func testSameNameWithDifferentChromeIdsStaysSeparate() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let first = try writeSource("one.crx", in: base)
        let second = try writeSource("two.crx", in: base)

        history.add(name: "Dark Reader", sourcePath: first, appName: "Dark Reader", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, chromeId: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
        history.add(name: "Dark Reader", sourcePath: second, appName: "Dark Reader", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, chromeId: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb")

        XCTAssertEqual(history.records.count, 2)
        XCTAssertNotEqual(history.records[0].sourcePath, history.records[1].sourcePath)
    }

    func testSameStoreIdReplacesTheRecordAndKeepsItsSlot() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let store = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        let first = try writeSource("old.crx", in: base, body: "old")
        history.add(name: "Dark Reader", sourcePath: first, appName: "Dark Reader", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, storeId: store)
        let originalID = try XCTUnwrap(history.records.first?.id)

        let second = try writeSource("new.crx", in: base, body: "new")
        history.add(name: "Dark Reader", sourcePath: second, appName: "Dark Reader", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, storeId: store)

        XCTAssertEqual(history.records.count, 1)
        let kept = try XCTUnwrap(history.records.first)
        XCTAssertEqual(kept.id, originalID)
        XCTAssertEqual(try String(contentsOfFile: kept.sourcePath, encoding: .utf8), "new")
        XCTAssertTrue(kept.sourcePath.hasPrefix(sources.appendingPathComponent(originalID.uuidString).path + "/"))
    }

    // MARK: - Files that can't be read or written

    func testUnreadableHistoryFileIsMovedAsideNotOverwritten() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: root.appendingPathComponent("history.json"))

        let loaded = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertTrue(loaded.isEmpty)
        let moved = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasPrefix("history-unreadable-") }
        XCTAssertEqual(moved.count, 1)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent(moved[0]), encoding: .utf8), "not json")
    }

    func testNewerSchemaIsMovedAsideSoItIsNotDowngradedOver() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(#"{"schemaVersion": 2, "records": []}"#.utf8)
            .write(to: root.appendingPathComponent("history.json"))

        _ = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        let moved = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasPrefix("history-unreadable-") }
        XCTAssertEqual(moved.count, 1)
    }

    func testFailedSaveKeepsTheChangeInMemoryAndLeavesTheFileAlone() throws {
        try XCTSkipIf(getuid() == 0, "A read-only folder is still writable for root")
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let before = try Data(contentsOf: root.appendingPathComponent("history.json"))
        let source = try writeSource("kept.crx", in: base)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path) }

        history.add(name: "Kept", sourcePath: source, appName: "Kept", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)

        XCTAssertEqual(history.records.map(\.name), ["Kept"])
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("history.json")), before)
    }

    func testWriteToAFileInsteadOfAFolderThrows() throws {
        let notAFolder = base.appendingPathComponent("plain-file")
        try Data().write(to: notAFolder)

        XCTAssertThrowsError(try HistoryStore(root: notAFolder).write([]))
    }

    func testRemovingAnIconDeletesItsFile() throws {
        let store = HistoryStore(root: root)
        let id = UUID()
        try store.writeIcon(Data([1, 2]), id: id)
        let icon = root.appendingPathComponent("icons/\(id.uuidString).png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: icon.path))

        store.removeIcon(id: id)

        XCTAssertFalse(FileManager.default.fileExists(atPath: icon.path))
    }

    // MARK: - Helpers

    private func record(name: String, storeId: String? = nil, chromeId: String? = nil,
                        version: String? = nil) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: name,
                         installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                         adHoc: nil, iconData: nil, storeId: storeId, chromeId: chromeId,
                         version: version)
    }

    /// The 1.x defaults blob for `records`: the stored JSON plus each icon as base64,
    /// which is how the 1.x build wrote it.
    private func legacyBlob(_ records: [ConversionRecord], icons: [UUID: Data]) throws -> Data {
        let encoded = try JSONEncoder().encode(records)
        var array = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [[String: Any]])
        for index in array.indices {
            guard let raw = array[index]["id"] as? String, let id = UUID(uuidString: raw),
                  let png = icons[id] else { continue }
            array[index]["iconData"] = png.base64EncodedString()
        }
        return try JSONSerialization.data(withJSONObject: array)
    }

    /// Asserts every stored field matches. The icon is compared separately.
    private func assertSame(_ actual: ConversionRecord, _ expected: ConversionRecord,
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual.id, expected.id, file: file, line: line)
        XCTAssertEqual(actual.name, expected.name, file: file, line: line)
        XCTAssertEqual(actual.sourcePath, expected.sourcePath, file: file, line: line)
        XCTAssertEqual(actual.appName, expected.appName, file: file, line: line)
        XCTAssertEqual(actual.installedPath, expected.installedPath, file: file, line: line)
        XCTAssertEqual(actual.date, expected.date, file: file, line: line)
        XCTAssertEqual(actual.adHoc, expected.adHoc, file: file, line: line)
        XCTAssertEqual(actual.lastUpdateFailed, expected.lastUpdateFailed, file: file, line: line)
        XCTAssertEqual(actual.storeId, expected.storeId, file: file, line: line)
        XCTAssertEqual(actual.chromeId, expected.chromeId, file: file, line: line)
        XCTAssertEqual(actual.version, expected.version, file: file, line: line)
        XCTAssertEqual(actual.lastUpdateCheck, expected.lastUpdateCheck, file: file, line: line)
        XCTAssertEqual(actual.debug, expected.debug, file: file, line: line)
    }

    private func writeSource(_ name: String, in folder: URL, body: String = "body") throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try body.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }
}
