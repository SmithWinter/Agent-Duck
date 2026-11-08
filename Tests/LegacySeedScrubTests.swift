import XCTest
@testable import Vibeduck

/// Covers the one-time scrub of seeded settings copies from the archive. Each test
/// builds the state an older build left behind: a seeded copy archived into its
/// record's slot, and a history file on disk. The archive, history and defaults
/// all live in a temporary folder, and the Web Store is replaced by a stub.
@MainActor
final class LegacySeedScrubTests: XCTestCase {
    private var base: URL!
    private var sources: URL!
    private var historyRoot: URL!
    private var home: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-scrub-tests-\(UUID().uuidString)", isDirectory: true)
        sources = base.appendingPathComponent("Vibeduck/sources", isDirectory: true)
        historyRoot = base.appendingPathComponent("Vibeduck", isDirectory: true)
        home = base.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
        suiteName = "vibeduck-scrub-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDownWithError() throws {
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - Store records

    func testStoreRecordGetsItsCopyDownloadedAgainAndTheSeededCopyIsGone() async throws {
        let id = UUID()
        let seededPath = try archiveSeededCopy(recordID: id, appName: "Store Ext")
        let history = try makeHistory([record(id: id, name: "Store Ext", sourcePath: seededPath,
                                              storeId: Self.storeId)])
        let crx = try cleanCRX()
        var requested: [String] = []

        let report = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { storeId in
            requested.append(storeId)
            return crx
        }

        XCTAssertEqual(requested, [Self.storeId])
        XCTAssertEqual(report, LegacySeedScrub.Report(replaced: 1))
        let replaced = try XCTUnwrap(history.records.first?.sourcePath)
        XCTAssertTrue(replaced.hasSuffix("/Store Ext.crx"), replaced)
        XCTAssertTrue(replaced.hasPrefix(sources.appendingPathComponent(id.uuidString).path + "/"),
                      "the new copy lands in the record's own slot")
        XCTAssertEqual(try String(contentsOfFile: replaced, encoding: .utf8), "clean")
        XCTAssertFalse(FileManager.default.fileExists(atPath: seededPath), "the seeded copy is replaced")
        XCTAssertTrue(defaults.bool(forKey: LegacySeedScrub.completedKey))
    }

    func testStoreRecordThatFailsToDownloadKeepsItsCopyUntilTheNextLaunch() async throws {
        let id = UUID()
        let seededPath = try archiveSeededCopy(recordID: id, appName: "Store Ext")
        let history = try makeHistory([record(id: id, name: "Store Ext", sourcePath: seededPath,
                                              storeId: Self.storeId)])

        let first = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { _ in
            throw URLError(.notConnectedToInternet)
        }

        XCTAssertEqual(first, LegacySeedScrub.Report(failed: 1))
        XCTAssertTrue(FileManager.default.fileExists(atPath: seededPath), "nothing is removed before a replacement exists")
        XCTAssertFalse(defaults.bool(forKey: LegacySeedScrub.completedKey), "the next launch tries again")

        let crx = try cleanCRX()
        let second = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { _ in crx }

        XCTAssertEqual(second, LegacySeedScrub.Report(replaced: 1))
        XCTAssertFalse(FileManager.default.fileExists(atPath: seededPath))
        XCTAssertTrue(defaults.bool(forKey: LegacySeedScrub.completedKey))
    }

    // MARK: - Local records

    func testLocalSeededCopyInsideTheArchiveIsDeletedAndItsRecordKeepsThePath() async throws {
        let id = UUID()
        let seededPath = try archiveSeededCopy(recordID: id, appName: "Local Ext")
        let history = try makeHistory([record(id: id, name: "Local Ext", sourcePath: seededPath)])
        var requested: [String] = []

        let report = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { storeId in
            requested.append(storeId)
            throw URLError(.badURL)
        }

        XCTAssertEqual(report, LegacySeedScrub.Report(deleted: 1))
        XCTAssertEqual(requested, [], "a local record has nothing to download")
        XCTAssertFalse(FileManager.default.fileExists(atPath: seededPath))
        XCTAssertFalse(FileManager.default.fileExists(atPath: sources.appendingPathComponent(id.uuidString).path),
                       "the whole slot goes, so no empty folder is left behind")
        XCTAssertEqual(history.records.first?.sourcePath, seededPath,
                       "the record keeps its path, so reconverting reports that the file moved")
        XCTAssertTrue(defaults.bool(forKey: LegacySeedScrub.completedKey))
    }

    func testSeededCopyOutsideTheArchiveIsLeftAlone() async throws {
        let outside = home.appendingPathComponent("Outside Ext.src", isDirectory: true)
        try FileManager.default.copyItem(at: try seededFolder(appName: "Outside Ext"), to: outside)
        let history = try makeHistory([record(id: UUID(), name: "Outside Ext", sourcePath: outside.path)])

        let report = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { _ in
            XCTFail("a local record is never downloaded")
            throw URLError(.badURL)
        }

        XCTAssertEqual(report, LegacySeedScrub.Report(skipped: 1))
        XCTAssertTrue(ExtensionSettingsTransfer.holdsSeed(outside), "a file outside the archive is the user's")
        XCTAssertEqual(history.records.first?.sourcePath, outside.path)
    }

    // MARK: - Shared 1.x folders

    func testNestedLocalCopyIsDeletedAloneBesideItsSiblings() async throws {
        let id = UUID()
        let seeded = try nestedSeededCopy(name: "Bar.src")
        let sibling = try nestedSibling(name: "Baz.src")
        let history = try makeHistory([record(id: id, name: "Foo/Bar", sourcePath: seeded)])

        let report = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { _ in
            XCTFail("a local record is never downloaded")
            throw URLError(.badURL)
        }

        XCTAssertEqual(report, LegacySeedScrub.Report(deleted: 1))
        XCTAssertFalse(FileManager.default.fileExists(atPath: seeded))
        XCTAssertEqual(try String(contentsOfFile: sibling, encoding: .utf8), "sibling",
                       "another record's copy in the same 1.x folder is not this record's to delete")
        XCTAssertTrue(FileManager.default.fileExists(atPath: sources.appendingPathComponent("Foo").path))
    }

    func testNestedStoreCopyIsReplacedAndItsOldNestedCopyIsRemoved() async throws {
        let id = UUID()
        let seeded = try nestedSeededCopy(name: "Bar.src")
        let sibling = try nestedSibling(name: "Baz.src")
        let history = try makeHistory([record(id: id, name: "Foo/Bar", sourcePath: seeded,
                                              storeId: Self.storeId)])
        let crx = try cleanCRX()

        let report = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { _ in crx }

        XCTAssertEqual(report, LegacySeedScrub.Report(replaced: 1))
        let replaced = try XCTUnwrap(history.records.first?.sourcePath)
        XCTAssertTrue(replaced.hasPrefix(sources.appendingPathComponent(id.uuidString).path + "/"))
        XCTAssertEqual(try String(contentsOfFile: replaced, encoding: .utf8), "clean")
        XCTAssertFalse(FileManager.default.fileExists(atPath: seeded), "the seeded copy is removed, not just unreferenced")
        XCTAssertEqual(try String(contentsOfFile: sibling, encoding: .utf8), "sibling")
    }

    // MARK: - Once only

    func testTheFlagStopsLaterLaunchesFromScrubbingAgain() async throws {
        let first = await LegacySeedScrub.runOnce(history: try makeHistory([]), defaults: defaults) { _ in
            XCTFail("an empty history downloads nothing")
            throw URLError(.badURL)
        }
        XCTAssertEqual(first, LegacySeedScrub.Report())
        XCTAssertTrue(defaults.bool(forKey: LegacySeedScrub.completedKey))

        // A seeded store record appears after the scrub finished. It is not touched.
        let id = UUID()
        let seededPath = try archiveSeededCopy(recordID: id, appName: "Late Ext")
        let history = try makeHistory([record(id: id, name: "Late Ext", sourcePath: seededPath,
                                              storeId: Self.storeId)])

        let second = await LegacySeedScrub.runOnce(history: history, defaults: defaults) { _ in
            XCTFail("the scrub must not run again once the flag is set")
            throw URLError(.badURL)
        }

        XCTAssertNil(second)
        XCTAssertTrue(FileManager.default.fileExists(atPath: seededPath))
    }

    // MARK: - Helpers

    private static let storeId = "eifflpmocdbdmepbjaopkkhbfmdgijcc"

    /// A seeded folder archived into `recordID`'s slot, the way older builds stored it.
    private func archiveSeededCopy(recordID: UUID, appName: String) throws -> String {
        let staged = try seededFolder(appName: appName)
        return try XCTUnwrap(ExtensionUpdater.archiveSource(staged.path, recordID: recordID, appName: appName))
    }

    /// A seeded copy stored the way 1.x stored an app name containing "/": `sources/Foo/<name>`.
    private func nestedSeededCopy(name: String) throws -> String {
        let folder = sources.appendingPathComponent("Foo", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(name)
        try FileManager.default.copyItem(at: try seededFolder(appName: "Bar"), to: destination)
        XCTAssertTrue(ExtensionSettingsTransfer.holdsSeed(destination), "the nested copy carries the seed")
        return destination.path
    }

    /// Another record's file in the same shared 1.x folder.
    private func nestedSibling(name: String) throws -> String {
        let folder = sources.appendingPathComponent("Foo", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try "sibling".write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    /// A staged copy of a minimal extension with a stored token, written the way a conversion writes it.
    private func seededFolder(appName: String) throws -> URL {
        let staged = try ExtensionSettingsTransfer.stageWithSeed(
            source: try makeExtension(),
            snapshot: ExtensionStorageSnapshot(local: ["token": "\"secret\""], sync: [:]),
            name: appName, in: base.appendingPathComponent("seeded", isDirectory: true))
        XCTAssertTrue(ExtensionSettingsTransfer.holdsSeed(staged), "the fixture carries a seed")
        return staged
    }

    private func makeExtension() throws -> URL {
        let ext = base.appendingPathComponent("ext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ext, withIntermediateDirectories: true)
        try #"{"manifest_version": 3, "name": "Ext", "version": "1.0", "background": {"service_worker": "sw.js"}}"#
            .write(to: ext.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try "console.log('ready');".write(to: ext.appendingPathComponent("sw.js"), atomically: true, encoding: .utf8)
        return ext
    }

    /// A clean .crx, standing in for what the Web Store returns.
    private func cleanCRX() throws -> URL {
        let crx = base.appendingPathComponent("clean-\(UUID().uuidString).crx")
        try "clean".write(to: crx, atomically: true, encoding: .utf8)
        return crx
    }

    /// Writes `records` as the history file and loads the history from it.
    private func makeHistory(_ records: [ConversionRecord]) throws -> ConversionHistory {
        try HistoryStore(root: historyRoot).write(records)
        return ConversionHistory(store: HistoryStore(root: historyRoot), defaults: defaults)
    }

    private func record(id: UUID, name: String, sourcePath: String, storeId: String? = nil) -> ConversionRecord {
        var record = ConversionRecord(name: name, sourcePath: sourcePath, appName: name,
                                      installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                                      adHoc: nil, iconData: nil, storeId: storeId, chromeId: storeId)
        record.id = id
        return record
    }
}
