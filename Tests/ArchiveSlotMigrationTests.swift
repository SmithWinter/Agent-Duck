import XCTest
@testable import Vibeduck

/// Covers the archive slots (one folder per record), their migration from the flat
/// layout, the settings copies that carry Chrome settings, the export format and
/// the one argument builder shared by conversions and rebuilds. Each test works in
/// its own temporary folder, and removals go to a folder the test owns.
@MainActor
final class ArchiveSlotMigrationTests: XCTestCase {
    private var base: URL!
    private var sources: URL!
    private var historyRoot: URL!
    private var home: URL!
    private var seeded: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-slot-tests-\(UUID().uuidString)", isDirectory: true)
        sources = base.appendingPathComponent("Vibeduck/sources", isDirectory: true)
        historyRoot = base.appendingPathComponent("Vibeduck", isDirectory: true)
        home = base.appendingPathComponent("home", isDirectory: true)
        seeded = base.appendingPathComponent("Caches/Vibeduck/seeded", isDirectory: true)
        for folder in [sources!, home!] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
        suiteName = "vibeduck-slot-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDownWithError() throws {
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - Flat slots migrate into record folders

    func testFlatSlotIsCopiedIntoTheRecordFolderAndRemovedOnceSaved() throws {
        let id = UUID()
        let flat = try writeFile("Sample.crx", "body", in: sources)
        var records = [record(id: id, sourcePath: flat, appName: "Sample")]

        let copied = ExtensionUpdater.migrateFlatSlots(&records)

        XCTAssertEqual(copied, [URL(fileURLWithPath: flat).standardizedFileURL])
        let expected = sources.appendingPathComponent(id.uuidString).appendingPathComponent("Sample.crx")
        XCTAssertEqual(records[0].sourcePath, expected.path)
        XCTAssertEqual(try contents(records[0].sourcePath), "body")
        XCTAssertTrue(FileManager.default.fileExists(atPath: flat), "the flat file waits until the records are saved")

        ExtensionUpdater.removeFlatFiles(copied)

        XCTAssertFalse(FileManager.default.fileExists(atPath: flat))
        XCTAssertEqual(try contents(records[0].sourcePath), "body")
    }

    func testLaunchMovesFlatSlotsIntoRecordFoldersAndSavesThePaths() throws {
        let id = UUID()
        let flat = try writeFile("Sample.crx", "body", in: sources)
        try HistoryStore(root: historyRoot).write([record(id: id, sourcePath: flat, appName: "Sample")])

        let history = openHistory()

        let expected = sources.appendingPathComponent(id.uuidString).appendingPathComponent("Sample.crx").path
        XCTAssertEqual(history.records.first?.sourcePath, expected)
        XCTAssertEqual(try contents(expected), "body")
        XCTAssertFalse(FileManager.default.fileExists(atPath: flat))
        let saved = try XCTUnwrap(HistoryStore(root: historyRoot).read()).first
        XCTAssertEqual(saved?.sourcePath, expected, "the saved history points at the copy")
    }

    /// The launch copies the slot and dies before the records are saved. The next
    /// launch still finds the flat file, because nothing was removed.
    func testCrashBeforeTheRecordsAreSavedLeavesEveryRecordReachable() throws {
        let id = UUID()
        let flat = try writeFile("Sample.crx", "body", in: sources)
        try HistoryStore(root: historyRoot).write([record(id: id, sourcePath: flat, appName: "Sample")])
        var inMemory = try XCTUnwrap(HistoryStore(root: historyRoot).read())
        _ = ExtensionUpdater.migrateFlatSlots(&inMemory)

        let history = openHistory()

        let path = try XCTUnwrap(history.records.first?.sourcePath)
        XCTAssertEqual(try contents(path), "body")
        XCTAssertFalse(FileManager.default.fileExists(atPath: flat))
    }

    /// The launch saves the new paths and dies before removing the flat file. The saved
    /// record points at the copy, so nothing is lost and the copy is what is listed.
    func testCrashAfterTheRecordsAreSavedLeavesTheRecordOnTheCopy() throws {
        let id = UUID()
        let flat = try writeFile("Sample.crx", "body", in: sources)
        try HistoryStore(root: historyRoot).write([record(id: id, sourcePath: flat, appName: "Sample")])
        var inMemory = try XCTUnwrap(HistoryStore(root: historyRoot).read())
        _ = ExtensionUpdater.migrateFlatSlots(&inMemory)
        try HistoryStore(root: historyRoot).write(inMemory)

        let history = openHistory()

        let path = try XCTUnwrap(history.records.first?.sourcePath)
        XCTAssertTrue(path.hasPrefix(sources.appendingPathComponent(id.uuidString).path + "/"))
        XCTAssertEqual(try contents(path), "body")
    }

    func testFailedCopyKeepsTheRecordValidAndStillArchiveOwned() throws {
        let id = UUID()
        let flat = try writeFile("Blocked.crx", "keep", in: sources)
        // A plain file sits where the record's folder must go, so nothing can be copied.
        try writeFile(id.uuidString, "in the way", in: sources)
        var records = [record(id: id, sourcePath: flat, appName: "Blocked")]

        XCTAssertTrue(ExtensionUpdater.migrateFlatSlots(&records).isEmpty)

        XCTAssertEqual(records[0].sourcePath, flat)
        XCTAssertEqual(try contents(flat), "keep")
        // Still archive-owned: discarding it trashes it instead of refusing it.
        XCTAssertNotNil(ExtensionUpdater.discardArchivedSource(records[0].sourcePath))
        XCTAssertFalse(FileManager.default.fileExists(atPath: flat))
    }

    func testRecordsThatNamedTheSameFlatFileEachGetTheirOwnCopy() throws {
        let flat = try writeFile("Shared.crx", "one", in: sources)
        let first = UUID()
        let second = UUID()
        var records = [record(id: first, sourcePath: flat, appName: "Shared"),
                       record(id: second, sourcePath: flat, appName: "Shared")]

        let copied = ExtensionUpdater.migrateFlatSlots(&records)

        XCTAssertEqual(copied.count, 1, "the flat file is listed once for removal")
        XCTAssertNotEqual(records[0].sourcePath, records[1].sourcePath)
        XCTAssertEqual(try contents(records[0].sourcePath), "one")
        XCTAssertEqual(try contents(records[1].sourcePath), "one")
    }

    /// One record copies the shared flat file and the other can't, so it still names the
    /// file. The file must not come back as removable, or that record would point at nothing.
    func testFlatFileStaysListedAsInUseWhileARecordStillNamesIt() throws {
        let flat = try writeFile("Shared.crx", "one", in: sources)
        let copied = UUID()
        let blocked = UUID()
        // A plain file sits where the second record's folder must go, so its copy fails.
        try writeFile(blocked.uuidString, "in the way", in: sources)
        var records = [record(id: copied, sourcePath: flat, appName: "Shared"),
                       record(id: blocked, sourcePath: flat, appName: "Shared")]

        let removable = ExtensionUpdater.migrateFlatSlots(&records)

        XCTAssertEqual(removable, [])
        XCTAssertEqual(records[1].sourcePath, flat)
        XCTAssertEqual(try contents(flat), "one")
    }

    /// The saved history names the shared flat file from a record whose copy failed. Opening
    /// the history migrates the other record, and that must not delete the file.
    func testOpeningHistoryKeepsTheFlatFileAFailedRecordNames() throws {
        let flat = try writeFile("Shared.crx", "one", in: sources)
        let copied = UUID()
        let blocked = UUID()
        try writeFile(blocked.uuidString, "in the way", in: sources)
        try HistoryStore(root: historyRoot).write([record(id: copied, sourcePath: flat, appName: "Shared"),
                                                   record(id: blocked, sourcePath: flat, appName: "Shared")])

        let history = openHistory()

        XCTAssertTrue(FileManager.default.fileExists(atPath: flat), "the flat file is still named by a record")
        let stillNamed = try XCTUnwrap(history.records.first { $0.id == blocked }?.sourcePath)
        XCTAssertEqual(try contents(stillNamed), "one")
    }

    func testStagingLeftoversAreRemovedWhenSlotsMigrate() throws {
        let leftover = sources.appendingPathComponent(".incoming-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        var records: [ConversionRecord] = []

        XCTAssertTrue(ExtensionUpdater.migrateFlatSlots(&records).isEmpty)

        XCTAssertFalse(FileManager.default.fileExists(atPath: leftover.path))
    }

    func testSameNameWithDifferentRecordsKeepsSeparateSlots() throws {
        let first = try writeFile("one.crx", "first", in: home)
        let second = try writeFile("two.crx", "second", in: home)

        let a = try XCTUnwrap(ExtensionUpdater.archiveSource(first, recordID: UUID(), appName: "Dark Reader"))
        let b = try XCTUnwrap(ExtensionUpdater.archiveSource(second, recordID: UUID(), appName: "Dark Reader"))

        XCTAssertNotEqual(a, b)
        XCTAssertEqual(try contents(a), "first")
        XCTAssertEqual(try contents(b), "second")
    }

    func testDiscardTrashesTheWholeRecordFolder() throws {
        let id = UUID()
        let source = try writeFile("Sample.crx", "archived", in: home)
        let archived = try XCTUnwrap(ExtensionUpdater.archiveSource(source, recordID: id, appName: "Sample"))

        let trashedURL = try XCTUnwrap(ExtensionUpdater.discardArchivedSource(archived))

        XCTAssertFalse(FileManager.default.fileExists(atPath: sources.appendingPathComponent(id.uuidString).path))
        XCTAssertEqual(try contents(trashedURL.appendingPathComponent("Sample.crx").path), "archived")
    }

    // MARK: - Settings copies

    func testSnapshotOverTheCapIsSkippedWithoutWritingACopy() throws {
        let ext = try makeExtension()
        let big = ExtensionStorageSnapshot(local: ["blob": String(repeating: "x", count: 6 * 1024 * 1024)],
                                           sync: [:])

        let outcome = SettingsCarryOver.seed(source: ext, snapshot: big, name: "Big", seededRoot: seeded)

        XCTAssertTrue(outcome.tooLarge)
        XCTAssertNil(outcome.staged)
        XCTAssertNil(outcome.note)
        XCTAssertEqual(outcome.input, ext)
        XCTAssertFalse(FileManager.default.fileExists(atPath: seeded.path))
    }

    func testSeededCopyCarriesTheSettingsAndIsRemovedAfterASuccessfulRun() throws {
        let ext = try makeExtension()
        let outcome = SettingsCarryOver.seed(source: ext, snapshot: smallSnapshot, name: "Seeded",
                                             browserName: "Chrome", seededRoot: seeded)
        let staged = try XCTUnwrap(outcome.staged)
        XCTAssertEqual(outcome.input, staged.folder)
        XCTAssertTrue(ExtensionSettingsTransfer.holdsSeed(staged.folder))
        XCTAssertFalse(outcome.tooLarge)

        // The run ends with a converted extension.
        staged.finish()

        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.folder.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: ext.path).sorted(),
                       ["manifest.json", "sw.js"], "the source itself is never touched")
    }

    func testSeededCopyIsRemovedAfterAFailedRun() throws {
        let ext = try makeExtension()
        let outcome = SettingsCarryOver.seed(source: ext, snapshot: smallSnapshot, name: "Seeded",
                                             browserName: "Chrome", seededRoot: seeded)
        let staged = try XCTUnwrap(outcome.staged)
        XCTAssertTrue(FileManager.default.fileExists(atPath: staged.folder.path))

        // The run failed. The run's end deletes the copy just as it does on success.
        staged.finish()
        staged.finish()

        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.folder.path))
    }

    func testLeftoverCopiesAreRemovedAtLaunch() throws {
        let ext = try makeExtension()
        let outcome = SettingsCarryOver.seed(source: ext, snapshot: smallSnapshot, name: "Left",
                                             browserName: "Chrome", seededRoot: seeded)
        XCTAssertNotNil(outcome.staged)

        ExtensionSettingsTransfer.removeLeftoverSeeds(in: seeded)

        XCTAssertFalse(FileManager.default.fileExists(atPath: seeded.path))
    }

    func testExportLeavesSeededCopiesOut() throws {
        let ext = try makeExtension()
        let seededCopy = try XCTUnwrap(SettingsCarryOver.seed(source: ext, snapshot: smallSnapshot, name: "Seeded",
                                                              browserName: "Chrome", seededRoot: seeded).staged).folder
        // Without a store id there is nothing to rebuild from, so nothing is exported.
        let plain = record(id: UUID(), sourcePath: seededCopy.path, appName: "Seeded")
        let destination = base.appendingPathComponent("plain.zip")
        XCTAssertThrowsError(try MigrationArchive.export([plain], to: destination))

        // With a store id the extension goes out as a store id only.
        let stored = record(id: UUID(), sourcePath: seededCopy.path, appName: "Seeded",
                            storeId: "eifflpmocdbdmepbjaopkkhbfmdgijcc")
        let zip = base.appendingPathComponent("stored.zip")
        XCTAssertEqual(try MigrationArchive.export([stored], to: zip), 1)

        let unpacked = base.appendingPathComponent("unpacked-export", isDirectory: true)
        try SafeUnzip.extract(zip, to: unpacked)
        let files = FileManager.default.enumerator(at: unpacked, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []
        for file in files where (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
            let bytes = try Data(contentsOf: file)
            XCTAssertNil(bytes.range(of: Data("carried over from Chrome".utf8)),
                         "\(file.lastPathComponent) holds the seeded settings")
        }
    }

    // MARK: - Export format

    func testExportWritesFormatVersionTwo() throws {
        let source = try writeFile("Sample.crx", "body", in: home)
        let zip = base.appendingPathComponent("export.zip")
        try MigrationArchive.export([record(id: UUID(), sourcePath: source, appName: "Sample")], to: zip)

        let manifest = try manifestJSON(in: zip)

        XCTAssertEqual(manifest["formatVersion"] as? Int, 2)
    }

    func testImportAcceptsTheOriginalFormat() throws {
        let zip = try makeZip(manifest: [
            "format": 1,
            "exported": "2026-01-01T00:00:00Z",
            "extensions": [["name": "Dark Reader", "appName": "Dark Reader",
                            "storeId": "eifflpmocdbdmepbjaopkkhbfmdgijcc"]],
        ])
        let folder = base.appendingPathComponent("import-old", isDirectory: true)

        let unpacked = try MigrationArchive.unpack(zip, into: folder)

        XCTAssertEqual(unpacked.items.count, 1)
    }

    func testImportAcceptsTheCurrentFormat() throws {
        let zip = try makeZip(manifest: [
            "formatVersion": 2,
            "exported": "2026-01-01T00:00:00Z",
            "extensions": [["name": "Dark Reader", "appName": "Dark Reader",
                            "storeId": "eifflpmocdbdmepbjaopkkhbfmdgijcc"]],
        ])
        let folder = base.appendingPathComponent("import-new", isDirectory: true)

        let unpacked = try MigrationArchive.unpack(zip, into: folder)

        XCTAssertEqual(unpacked.items.count, 1)
    }

    func testImportRefusesAFormatNewerThanThisBuild() throws {
        let zip = try makeZip(manifest: [
            "formatVersion": 3,
            "exported": "2026-01-01T00:00:00Z",
            "extensions": [],
        ])
        let folder = base.appendingPathComponent("import-newer", isDirectory: true)

        XCTAssertThrowsError(try MigrationArchive.unpack(zip, into: folder)) { error in
            guard case MigrationArchive.Failure.newerFormat(3)? = error as? MigrationArchive.Failure else {
                return XCTFail("expected newerFormat(3), got \(error)")
            }
        }
    }

    // MARK: - One argument builder

    func testRebuildArgumentsIncludeTheAdvancedSettingsAndBackgroundLaunch() {
        let advanced = AdvancedConversionSettings(debugBuild: true, overridePanelQuery: true,
                                                  panelQuery: "", pageScriptPath: "")
        let request = ConversionRequest.rebuild(sourcePath: "/archive/Dark Reader.crx",
                                                appName: "Dark Reader", teamID: "TEAM1",
                                                advanced: advanced)

        XCTAssertEqual(request.arguments(cliVersion: "1.18.0"), [
            "/archive/Dark Reader.crx", "--install", "--team", "TEAM1",
            "--app-name", "Dark Reader", "--bundle-id", "com.agentduck.DarkReaderef0fb140",
            "--force", "--debug", "--panel-query", "", "--background-launch",
        ])
    }

    func testRebuildLeavesOutFlagsAnOlderEngineWouldReject() {
        let advanced = AdvancedConversionSettings(debugBuild: true, overridePanelQuery: true,
                                                  panelQuery: "q", pageScriptPath: "")
        let request = ConversionRequest.rebuild(sourcePath: "/archive/A.crx", appName: "A",
                                                teamID: nil, advanced: advanced)

        XCTAssertEqual(request.arguments(cliVersion: "1.11.0"), [
            "/archive/A.crx", "--install", "--team", "auto", "--app-name", "A", "--force",
        ])
        XCTAssertEqual(request.arguments(cliVersion: nil), [
            "/archive/A.crx", "--install", "--team", "auto", "--app-name", "A", "--force",
        ])
    }

    func testConversionAndRebuildShareTheArgumentBuilder() {
        var options = ConvertOptions()
        options.inputPath = "/source/Ext.crx"
        options.appName = "Ext"
        options.useTeam("TEAM1")
        options.advanced = AdvancedConversionSettings(debugBuild: true, overridePanelQuery: false,
                                                      panelQuery: "", pageScriptPath: "")

        let conversion = options.request(inputPath: "/seeded/Ext", backgroundLaunch: true)
            .arguments(cliVersion: "1.18.0")

        XCTAssertEqual(conversion.first, "/seeded/Ext", "a seeded copy stands in for the input")
        XCTAssertTrue(conversion.contains("--debug"))
        XCTAssertTrue(conversion.contains("--background-launch"))
        XCTAssertEqual(conversion.dropFirst().first, "--install")
    }

    // MARK: - Helpers

    private var smallSnapshot: ExtensionStorageSnapshot {
        ExtensionStorageSnapshot(local: ["theme": "\"dark\""], sync: ["size": "3"])
    }

    private func record(id: UUID, sourcePath: String, appName: String,
                        storeId: String? = nil) -> ConversionRecord {
        var record = ConversionRecord(name: appName, sourcePath: sourcePath, appName: appName,
                                      installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                                      adHoc: nil, iconData: nil, storeId: storeId, chromeId: storeId)
        record.id = id
        return record
    }

    /// A minimal unpacked extension, the kind a Chrome store download unpacks to.
    private func makeExtension() throws -> URL {
        let ext = base.appendingPathComponent("ext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ext, withIntermediateDirectories: true)
        try #"{"manifest_version": 3, "name": "Ext", "version": "1.0", "background": {"service_worker": "sw.js"}}"#
            .write(to: ext.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try "console.log('ready');".write(to: ext.appendingPathComponent("sw.js"), atomically: true, encoding: .utf8)
        return ext
    }

    /// A zip whose manifest is `manifest`, in the layout an export uses.
    private func makeZip(manifest: [String: Any]) throws -> URL {
        let folder = base.appendingPathComponent("zip-\(UUID().uuidString)", isDirectory: true)
        let root = folder.appendingPathComponent("Vibeduck extensions", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: manifest)
            .write(to: root.appendingPathComponent("vibeduck-extensions.json"))
        let zip = base.appendingPathComponent("archive-\(UUID().uuidString).zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--keepParent", root.path, zip.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return zip
    }

    private func manifestJSON(in zip: URL) throws -> [String: Any] {
        let unpacked = base.appendingPathComponent("manifest-\(UUID().uuidString)", isDirectory: true)
        try SafeUnzip.extract(zip, to: unpacked)
        let manifest = try XCTUnwrap(FileManager.default.enumerator(at: unpacked, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }
            .first { $0.lastPathComponent == "vibeduck-extensions.json" })
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any])
    }

    @discardableResult
    private func writeFile(_ name: String, _ body: String, in folder: URL) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try body.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func contents(_ path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8)
    }

    /// The history as the app opens it: the records on disk, migrated and saved.
    private func openHistory() -> ConversionHistory {
        ConversionHistory(store: HistoryStore(root: historyRoot), defaults: defaults)
    }
}
