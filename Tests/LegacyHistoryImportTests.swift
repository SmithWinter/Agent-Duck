import XCTest
@testable import Vibeduck

/// Covers the 1.x defaults import with blobs in the 1.6.3 shape: one malformed
/// entry costs only itself, records that share an identity are all kept, and an
/// unreadable blob imports nothing and is retried on the next launch. Every test
/// works in its own temporary folder and UserDefaults suite.
@MainActor
final class LegacyHistoryImportTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-legacy-tests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("Vibeduck", isDirectory: true)
        sources = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        suiteName = "vibeduck-legacy-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
    }

    override func tearDownWithError() throws {
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - 1.6.3 blob

    func testSixRecordsImportWithNamesIdsStoreIdsPathsAndIcons() throws {
        let entries = (0..<6).map { index in
            makeEntry(name: "Extension \(index)", storeId: "store-\(index)",
                      installedPath: "/Applications/Extension \(index).app",
                      icon: Data([0x89, 0x50, 0x4E, 0x47, UInt8(index)]))
        }
        defaults.set(try JSONEncoder().encode(entries), forKey: HistoryStore.legacyDefaultsKey)

        let imported = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(imported.map(\.id), entries.map(\.id))
        XCTAssertEqual(imported.map(\.name), entries.map(\.name))
        XCTAssertEqual(imported.map(\.storeId), entries.map(\.storeId))
        XCTAssertEqual(imported.map(\.installedPath), entries.map(\.installedPath))
        for entry in entries {
            let file = root.appendingPathComponent("icons/\(entry.id.uuidString).png")
            XCTAssertEqual(try Data(contentsOf: file), entry.iconData)
        }

        let reopened = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(reopened.count, 6)
        XCTAssertEqual(reopened.compactMap(\.iconData), entries.compactMap(\.iconData))
    }

    func testOneMalformedEntryIsSkippedAndTheValidOnesImport() throws {
        let good = [makeEntry(name: "First"), makeEntry(name: "Third")]
        var array = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(good)) as? [Any])
        let malformed: [String: Any] = ["id": "not-a-uuid", "name": 42, "sourcePath": "/x", "date": "yesterday"]
        array.insert(malformed, at: 1)
        let blob = try JSONSerialization.data(withJSONObject: array)

        let parsed = try HistoryStore.parseLegacy(blob)

        XCTAssertEqual(parsed.skipped, 1)
        XCTAssertEqual(parsed.records.map(\.record.name), ["First", "Third"])

        defaults.set(blob, forKey: HistoryStore.legacyDefaultsKey)
        let imported = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)
        XCTAssertEqual(imported.map(\.name), ["First", "Third"])
    }

    func testRecordsSharingAStoreIdAreBothListed() throws {
        let storeId = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        let first = makeEntry(name: "Dark Reader", storeId: storeId, installedPath: "/Applications/Dark Reader.app")
        let second = makeEntry(name: "Dark Reader", storeId: storeId, installedPath: "/Applications/Dark Reader 2.app")
        defaults.set(try JSONEncoder().encode([first, second]), forKey: HistoryStore.legacyDefaultsKey)

        let imported = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(imported.map(\.id), [first.id, second.id])
        XCTAssertEqual(imported.map(\.installedPath), ["/Applications/Dark Reader.app", "/Applications/Dark Reader 2.app"])
    }

    func testAnExactRepeatOfAnIdIsDropped() throws {
        let entry = makeEntry(name: "Once")
        defaults.set(try JSONEncoder().encode([entry, entry]), forKey: HistoryStore.legacyDefaultsKey)

        let imported = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(imported.map(\.id), [entry.id])
    }

    func testUnreadableBlobImportsNothingAndIsRetriedOnTheNextLaunch() throws {
        defaults.set(Data(#"{"conversionHistory": []}"#.utf8), forKey: HistoryStore.legacyDefaultsKey)

        let first = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertTrue(first.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("history.json").path))

        defaults.set(try JSONEncoder().encode([makeEntry(name: "Recovered")]), forKey: HistoryStore.legacyDefaultsKey)
        let second = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(second.map(\.name), ["Recovered"])
    }

    // MARK: - Identity after import

    func testAddOfAnotherAppWithTheSameStoreIdKeepsEveryImportedDuplicate() throws {
        let storeId = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        let first = makeEntry(name: "One", storeId: storeId, installedPath: "/Applications/One.app")
        let second = makeEntry(name: "Two", storeId: storeId, installedPath: "/Applications/Two.app")
        defaults.set(try JSONEncoder().encode([first, second]), forKey: HistoryStore.legacyDefaultsKey)
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let source = base.appendingPathComponent("Three.crx")
        try "three".write(to: source, atomically: true, encoding: .utf8)

        history.add(name: "Three", sourcePath: source.path, appName: "Three",
                    installedPath: "/Applications/Three.app", build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: storeId)

        XCTAssertEqual(history.records.map(\.name), ["Three", "One", "Two"])
        XCTAssertEqual(Array(history.records.map(\.id).dropFirst()), [first.id, second.id])
    }

    func testAddOfTheSameAppReplacesTheFirstOfTwoImportedDuplicates() throws {
        let storeId = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        let first = makeEntry(name: "One", storeId: storeId, installedPath: "/Applications/One.app")
        let second = makeEntry(name: "Two", storeId: storeId, installedPath: "/Applications/Two.app")
        defaults.set(try JSONEncoder().encode([first, second]), forKey: HistoryStore.legacyDefaultsKey)
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let source = base.appendingPathComponent("One.crx")
        try "one again".write(to: source, atomically: true, encoding: .utf8)

        history.add(name: "One", sourcePath: source.path, appName: "One",
                    installedPath: "/Applications/One.app", build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: storeId)

        XCTAssertEqual(history.records.map(\.name), ["One", "Two"])
        XCTAssertEqual(history.records.map(\.id), [first.id, second.id])
    }

    func testCorruptIconKeepsTheRecordWithoutItsIcon() throws {
        let entry = makeEntry(name: "Broken icon", icon: Data([1, 2, 3]))
        var array = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode([entry])) as? [[String: Any]])
        array[0]["iconData"] = "!!! not base64 !!!"
        let blob = try JSONSerialization.data(withJSONObject: array)

        let parsed = try HistoryStore.parseLegacy(blob)

        XCTAssertEqual(parsed.skipped, 0)
        XCTAssertEqual(parsed.iconsDropped, 1)
        XCTAssertEqual(parsed.records.map(\.record.name), ["Broken icon"])

        defaults.set(blob, forKey: HistoryStore.legacyDefaultsKey)
        let imported = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(imported.map(\.name), ["Broken icon"])
        XCTAssertNil(imported.first?.iconData)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("icons/\(entry.id.uuidString).png").path))
    }

    // MARK: - Import state across launches

    func testSecondLaunchDoesNotImportAgain() throws {
        let entries = [makeEntry(name: "A"), makeEntry(name: "B")]
        defaults.set(try JSONEncoder().encode(entries), forKey: HistoryStore.legacyDefaultsKey)

        let first = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)
        let second = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(first.map(\.id), entries.map(\.id))
        XCTAssertEqual(second.map(\.id), entries.map(\.id))
        XCTAssertEqual(try storedObject()["legacyImported"] as? Bool, true)
    }

    func testRecordRemovedAfterTheImportDoesNotComeBack() throws {
        let entries = [makeEntry(name: "A"), makeEntry(name: "B")]
        defaults.set(try JSONEncoder().encode(entries), forKey: HistoryStore.legacyDefaultsKey)
        let store = HistoryStore(root: root)
        let first = store.open(defaults: defaults, sourcesDir: sources)

        try store.write(Array(first.dropFirst()))
        let second = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(second.map(\.id), [entries[1].id])
    }

    func testMissingBlobSettlesTheImportSoALaterBlobIsIgnored() throws {
        let first = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertTrue(first.isEmpty)
        XCTAssertEqual(try storedObject()["legacyImported"] as? Bool, true)

        defaults.set(try JSONEncoder().encode([makeEntry(name: "Late")]), forKey: HistoryStore.legacyDefaultsKey)
        let second = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertTrue(second.isEmpty)
    }

    func testConversionMadeWhileTheBlobWasUnreadableIsMergedOnTheNextLaunch() throws {
        defaults.set(Data(#"{"conversionHistory": []}"#.utf8), forKey: HistoryStore.legacyDefaultsKey)
        let source = base.appendingPathComponent("Converted.crx")
        try "converted".write(to: source, atomically: true, encoding: .utf8)

        let launch = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        XCTAssertTrue(launch.records.isEmpty)
        launch.add(name: "Converted", sourcePath: source.path, appName: "Converted", installedPath: nil,
                   build: SigningAccount.Build(adHoc: false), iconData: nil)
        let converted = try XCTUnwrap(launch.records.first)
        XCTAssertEqual(try storedObject()["legacyImported"] as? Bool, false, "the conversion must not settle the import")

        // The blob now decodes. Its entry for the converted record's id loses to the stored one.
        let fromBlob = [makeEntry(id: converted.id, name: "Old name"), makeEntry(name: "Legacy A"), makeEntry(name: "Legacy B")]
        defaults.set(try JSONEncoder().encode(fromBlob), forKey: HistoryStore.legacyDefaultsKey)
        let nextLaunch = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)

        XCTAssertEqual(nextLaunch.records.map(\.name), ["Converted", "Legacy A", "Legacy B"])
        XCTAssertEqual(nextLaunch.records.map(\.id), [converted.id, fromBlob[1].id, fromBlob[2].id])
        XCTAssertEqual(try storedObject()["legacyImported"] as? Bool, true)
    }

    // MARK: - Helpers

    private func storedObject() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("history.json"))) as? [String: Any])
    }

    /// The 1.6.3 ConversionRecord as its defaults blob stored it, with the icon
    /// inline as base64 (JSONEncoder's default for Data).
    private struct Legacy163Record: Encodable {
        var id: UUID
        var name: String
        var sourcePath: String
        var appName: String?
        var installedPath: String?
        var date: Date
        var adHoc: Bool?
        var iconData: Data?
        var storeId: String?
        var chromeId: String?
        var version: String?
        var lastUpdateCheck: Date?
    }

    private func makeEntry(id: UUID = UUID(), name: String, storeId: String? = nil,
                           installedPath: String? = nil, icon: Data? = nil) -> Legacy163Record {
        Legacy163Record(id: id, name: name, sourcePath: "/archive/\(name).crx", appName: name,
                        installedPath: installedPath, date: Date(timeIntervalSince1970: 1_730_000_000),
                        adHoc: false, iconData: icon, storeId: storeId, chromeId: nil,
                        version: "1.0", lastUpdateCheck: nil)
    }
}
