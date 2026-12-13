import XCTest
@testable import Vibeduck

/// Covers the history file: the 1.x defaults import, icons as files, backups,
/// record identity and the failure paths. Every test works in its own temporary
/// folder and its own UserDefaults suite, so the user's data is never touched, and
/// archive removals go to a folder the test owns.
@MainActor
final class HistoryStoreTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!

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
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
    }

    override func tearDownWithError() throws {
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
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

    func testSameChromeIdForAnotherAppAddsARecordAndKeepsTheFirstInstall() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let chrome = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
        history.add(name: "Dark Reader", sourcePath: try writeSource("one.crx", in: base), appName: "Dark Reader",
                    installedPath: "/Applications/Dark Reader.app", build: SigningAccount.Build(adHoc: false),
                    iconData: nil, chromeId: chrome)
        let firstID = try XCTUnwrap(history.records.first?.id)

        history.add(name: "Dark Reader", sourcePath: try writeSource("two.crx", in: base, body: "two"),
                    appName: "Dark Reader 2", installedPath: "/Applications/Dark Reader 2.app",
                    build: SigningAccount.Build(adHoc: false), iconData: nil, chromeId: chrome)

        XCTAssertEqual(history.records.map(\.resolvedAppName), ["Dark Reader 2", "Dark Reader"])
        XCTAssertEqual(history.records.map(\.installedPath),
                       ["/Applications/Dark Reader 2.app", "/Applications/Dark Reader.app"])
        XCTAssertTrue(history.records.contains { $0.id == firstID }, "the first install stays listed")
    }

    func testSameInstalledPathReplacesTheRecordEvenWhenTheNameChanges() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let store = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        history.add(name: "Old", sourcePath: try writeSource("old.crx", in: base), appName: "Old",
                    installedPath: "/Applications/Shared.app", build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: store)
        let originalID = try XCTUnwrap(history.records.first?.id)

        history.add(name: "New", sourcePath: try writeSource("new.crx", in: base, body: "new"), appName: "New",
                    installedPath: "/Applications/Shared.app", build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: store)

        XCTAssertEqual(history.records.map(\.id), [originalID])
        XCTAssertEqual(history.records.first?.resolvedAppName, "New")
    }

    func testInstallsByStoreIdListsEveryBuildOfTheStore() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let store = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        history.add(name: "Dark Reader", sourcePath: try writeSource("one.crx", in: base), appName: "Dark Reader",
                    installedPath: "/Applications/Dark Reader.app", build: SigningAccount.Build(adHoc: false),
                    iconData: nil, storeId: store)
        history.add(name: "Dark Reader", sourcePath: try writeSource("two.crx", in: base, body: "two"),
                    appName: "Dark Reader 2", installedPath: "/Applications/Dark Reader 2.app",
                    build: SigningAccount.Build(adHoc: false), iconData: nil, storeId: store)

        let id = try XCTUnwrap(ChromeExtensionID(store))

        XCTAssertEqual(history.installs(storeId: id).count, 2, "auto-update and store removal see both builds")
    }

    func testReconvertingAnArchivedSourceOfAnotherRecordCopiesIt() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        history.add(name: "Alpha", sourcePath: try writeSource("alpha.crx", in: base, body: "alpha"),
                    appName: "Alpha", installedPath: nil, build: SigningAccount.Build(adHoc: false),
                    iconData: nil, chromeId: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
        let alpha = try XCTUnwrap(history.records.first)

        history.add(name: "Beta", sourcePath: alpha.sourcePath, appName: "Beta", installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil,
                    chromeId: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb")

        let beta = try XCTUnwrap(history.records.first)
        XCTAssertTrue(beta.sourcePath.hasPrefix(sources.appendingPathComponent(beta.id.uuidString).path + "/"))
        XCTAssertEqual(try String(contentsOfFile: beta.sourcePath, encoding: .utf8), "alpha")
        XCTAssertEqual(try String(contentsOfFile: alpha.sourcePath, encoding: .utf8), "alpha",
                       "removing Beta later must not take Alpha's copy with it")
    }

    // MARK: - Clearing

    func testClearRemovesArchivedSourcesAndIconsButNotFilesOutsideTheArchive() throws {
        let archivedID = UUID()
        let archivedPath = sources.appendingPathComponent(archivedID.uuidString).appendingPathComponent("Archived.crx").path
        try FileManager.default.createDirectory(at: URL(fileURLWithPath: archivedPath).deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try "archived".write(toFile: archivedPath, atomically: true, encoding: .utf8)
        let outside = try writeSource("mine.crx", in: base, body: "mine")
        let store = HistoryStore(root: root)
        try store.write([record(id: archivedID, name: "Archived", sourcePath: archivedPath),
                         record(id: UUID(), name: "Outside", sourcePath: outside)])
        try store.writeIcon(Data([1, 2, 3]), id: archivedID)
        let history = ConversionHistory(store: store, defaults: defaults)
        XCTAssertEqual(history.records.count, 2)

        history.clear()

        XCTAssertTrue(history.records.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sources.appendingPathComponent(archivedID.uuidString).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("icons/\(archivedID.uuidString).png").path))
        XCTAssertEqual(try String(contentsOfFile: outside, encoding: .utf8), "mine")
        XCTAssertTrue(try store.read()?.isEmpty ?? false, "the cleared list is saved")
    }

    // MARK: - Re-pointing records whose app moved

    /// A user who drags a converted app from ~/Applications to /Applications has not
    /// deleted it. The record follows the app, so it keeps its store id, its Chrome
    /// id and its archived source instead of being dropped and adopted again without
    /// any of them.
    func testRecoverMovedFollowsAnAppMovedToAnotherInstallFolder() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        history.add(name: "OneTab", sourcePath: try writeSource("OneTab.crx", in: base),
                    appName: "OneTab",
                    installedPath: base.appendingPathComponent("Applications/OneTab.app").path,
                    build: SigningAccount.Build(adHoc: false), iconData: nil,
                    storeId: "abcdefghijklmnopabcdefghijklmnop", version: "2.24")
        let before = try XCTUnwrap(history.records.first)
        let elsewhere = base.appendingPathComponent("Elsewhere", isDirectory: true)
        let moved = try makeApp(named: "OneTab", in: elsewhere)

        history.recoverMoved(folders: [elsewhere])

        let after = try XCTUnwrap(history.records.first)
        XCTAssertEqual(history.records.count, 1, "a moved app must not cost its record")
        XCTAssertEqual(after.id, before.id)
        XCTAssertEqual(after.installedPath, moved.path)
        XCTAssertEqual(after.storeId, before.storeId, "auto-update must keep working after the move")
        XCTAssertEqual(after.sourcePath, before.sourcePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: after.sourcePath),
                      "the archived source must survive the move")
    }

    /// A folder that can't be read — an unmounted volume, a home folder on a network
    /// share that is not ready at login — says nothing about the app inside it, so the
    /// record and its archived source are left exactly as they are.
    func testRecoverMovedLeavesARecordAloneWhenItsFolderCannotBeRead() throws {
        try XCTSkipIf(getuid() == 0, "A folder with no permissions is still readable for root")
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        history.add(name: "OneTab", sourcePath: try writeSource("OneTab.crx", in: base),
                    appName: "OneTab",
                    installedPath: base.appendingPathComponent("Locked/OneTab.app").path,
                    build: SigningAccount.Build(adHoc: false), iconData: nil,
                    storeId: "abcdefghijklmnopabcdefghijklmnop")
        let before = try XCTUnwrap(history.records.first)
        let locked = base.appendingPathComponent("Locked", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        history.recoverMoved(folders: [base.appendingPathComponent("Nowhere", isDirectory: true)])

        XCTAssertEqual(history.records.count, 1, "an unreadable folder must not cost the record")
        XCTAssertEqual(history.records.first?.installedPath, before.installedPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: before.sourcePath))
    }

    /// An app the user deleted from Finder leaves its record in history, with the
    /// path it was installed at, its archived source and its icon. The user deleted
    /// the app, not the record: the health monitor reports it as removed, and the
    /// user decides whether to convert again or remove the entry.
    func testRecoverMovedKeepsARecordWhoseAppIsGone() throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        history.add(name: "OneTab", sourcePath: try writeSource("OneTab.crx", in: base),
                    appName: "OneTab",
                    installedPath: base.appendingPathComponent("Applications/OneTab.app").path,
                    build: SigningAccount.Build(adHoc: false), iconData: Data([1, 2, 3]),
                    storeId: "abcdefghijklmnopabcdefghijklmnop")
        let before = try XCTUnwrap(history.records.first)
        let empty = base.appendingPathComponent("Empty", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)

        history.recoverMoved(folders: [empty])

        XCTAssertEqual(history.records.count, 1, "a deleted app must not cost its record")
        let after = try XCTUnwrap(history.records.first)
        XCTAssertEqual(after.id, before.id)
        XCTAssertEqual(after.installedPath, before.installedPath,
                       "the path is provenance: it says where the app used to be")
        XCTAssertEqual(after.storeId, before.storeId)
        XCTAssertTrue(FileManager.default.fileExists(atPath: before.sourcePath),
                      "the archived source stays with the record")
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: root.appendingPathComponent("icons/\(before.id.uuidString).png").path),
                      "the icon stays with the record")
        XCTAssertEqual(try HistoryStore(root: root).read()?.count, 1, "the kept list is saved")
    }

    /// The async form a UI refresh calls must behave exactly like the sync one —
    /// same kept record, same saved list — while the folder scan runs off the main
    /// actor.
    func testRecoverMovedAsyncKeepsTheGoneRecordLikeTheSyncForm() async throws {
        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        history.add(name: "OneTab", sourcePath: try writeSource("OneTab.crx", in: base),
                    appName: "OneTab",
                    installedPath: base.appendingPathComponent("Applications/OneTab.app").path,
                    build: SigningAccount.Build(adHoc: false), iconData: nil,
                    storeId: "abcdefghijklmnopabcdefghijklmnop")
        let before = try XCTUnwrap(history.records.first)
        let empty = base.appendingPathComponent("EmptyAsync", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)

        await history.recoverMovedAsync(folders: [empty])

        XCTAssertEqual(history.records.count, 1, "a refresh must not drop a deleted app's record")
        XCTAssertEqual(history.records.first?.installedPath, before.installedPath)
        XCTAssertEqual(try HistoryStore(root: root).read()?.count, 1, "the kept list is saved")
    }

    // MARK: - Files that can't be read or written

    /// A history.json that goes bad while the app runs (a disk error, another process
    /// caught mid-write) is copied into backup/ before the next save replaces it, so
    /// what it held is not lost.
    func testWriteBacksUpAFileItCannotReadBeforeReplacingIt() throws {
        try writeRawHistory("not json")
        let store = HistoryStore(root: root)

        try store.write([record(name: "Mine")])

        let kept = try FileManager.default.contentsOfDirectory(atPath: backupURL.path)
            .filter { $0.hasPrefix("history-unreadable-") }
        XCTAssertEqual(kept.count, 1)
        let copy = try XCTUnwrap(kept.first)
        XCTAssertEqual(try String(contentsOf: backupURL.appendingPathComponent(copy), encoding: .utf8),
                       "not json")
        XCTAssertEqual(try store.read()?.map(\.name), ["Mine"])
    }

    func testUnreadableHistoryFileIsMovedAsideNotOverwritten() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: root.appendingPathComponent("history.json"))

        let loaded = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertTrue(loaded.isEmpty)
        let moved = try movedAside()
        XCTAssertEqual(moved.count, 1)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent(moved[0]), encoding: .utf8), "not json")
    }

    /// When the unreadable history.json cannot be moved aside either, open() opens
    /// read-only and writes nothing — settling the import would replace the
    /// unreadable-but-present file with an empty history.
    func testUnreadableHistoryThatCannotBeMovedAsideIsLeftUntouched() throws {
        try writeRawHistory("not json")
        // Occupy the move-aside target for this instant, so the move itself fails.
        let now = Date()
        let blocker = root.appendingPathComponent("history-unreadable-\(Int(now.timeIntervalSince1970)).json")
        try Data("blocker".utf8).write(to: blocker)

        let store = HistoryStore(root: root)
        let loaded = store.open(defaults: defaults, sourcesDir: sources, now: now)

        XCTAssertTrue(loaded.isEmpty)
        XCTAssertTrue(store.readOnly, "open must mark the store read-only for this launch")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("history.json"), encoding: .utf8),
                       "not json", "the unreadable file must still be there, unoverwritten")

        // Read-only is a mechanism, not a comment: a later write in the same launch
        // must refuse instead of replacing the unreadable bytes with a new file.
        XCTAssertThrowsError(try store.write([record(name: "Mine")])) { error in
            guard case HistoryStore.StoreError.readOnlyThisLaunch = error else {
                return XCTFail("expected readOnlyThisLaunch, got \(error)")
            }
        }
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("history.json"), encoding: .utf8),
                       "not json", "a read-only launch must not write history.json at all")
    }

    func testNewerSchemaIsMovedAsideSoItIsNotDowngradedOver() throws {
        try writeRawHistory(#"{"schemaVersion": 2, "records": []}"#)

        _ = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(try movedAside().count, 1)
    }

    func testWriteNeverReplacesAFileFromANewerSchema() throws {
        let newer = #"{"schemaVersion": 2, "records": []}"#
        try writeRawHistory(newer)

        XCTAssertThrowsError(try HistoryStore(root: root).write([record(name: "Mine")]))

        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("history.json"), encoding: .utf8), newer)
    }

    func testOneMalformedRecordKeepsTheOthersAndTheFileIsNotMovedAside() throws {
        let malformed: [String: Any] = ["id": "not-a-uuid", "name": 42]
        try writeHistoryFile(records: [try jsonObject(record(name: "First")), malformed,
                                       try jsonObject(record(name: "Second"))])
        let raw = try Data(contentsOf: root.appendingPathComponent("history.json"))

        let loaded = HistoryStore(root: root).open(defaults: defaults, sourcesDir: sources)

        XCTAssertEqual(loaded.map(\.name), ["First", "Second"])
        XCTAssertEqual(try movedAside(), [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("history.json").path))
        let kept = try XCTUnwrap(try backedUpSkipped().first)
        XCTAssertEqual(try Data(contentsOf: backupURL.appendingPathComponent(kept)), raw,
                       "the raw file is copied to backup/ byte for byte")
    }

    func testMalformedRecordIsDroppedFromTheFileOnTheNextSaveAndTheBackupKeepsIt() throws {
        let malformed: [String: Any] = ["name": 42]
        try writeHistoryFile(records: [try jsonObject(record(name: "First")), malformed])

        let history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        XCTAssertEqual(history.records.map(\.name), ["First"])
        history.add(name: "Second", sourcePath: try writeSource("second.crx", in: base, body: "second"),
                    appName: "Second", installedPath: nil, build: SigningAccount.Build(adHoc: false), iconData: nil)

        let reopened = try HistoryStore(root: root).read()
        XCTAssertEqual(reopened?.map(\.name), ["Second", "First"])
        XCTAssertEqual(try backedUpSkipped().count, 1, "the backup from the first launch survives the rewrite")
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

    private var backupURL: URL { root.appendingPathComponent("backup", isDirectory: true) }

    private func movedAside() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasPrefix("history-unreadable-") }
    }

    private func backedUpSkipped() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: backupURL.path)
            .filter { $0.hasPrefix("history-skipped-") }
    }

    private func writeRawHistory(_ json: String) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: root.appendingPathComponent("history.json"))
    }

    /// Writes a history.json whose records are `records` as raw JSON objects, so a test can put a malformed entry among good ones.
    private func writeHistoryFile(records: [Any]) throws {
        let object: [String: Any] = ["schemaVersion": 1, "records": records, "legacyImported": true]
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: object)
            .write(to: root.appendingPathComponent("history.json"))
    }

    private func jsonObject(_ record: ConversionRecord) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(record))
    }

    private func record(name: String, storeId: String? = nil, chromeId: String? = nil,
                        version: String? = nil) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: name,
                         installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                         adHoc: nil, iconData: nil, storeId: storeId, chromeId: chromeId,
                         version: version)
    }

    /// A record with a fixed id and source path, for tests that need to find its files.
    private func record(id: UUID, name: String, sourcePath: String) -> ConversionRecord {
        var record = ConversionRecord(name: name, sourcePath: sourcePath, appName: name,
                                      installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                                      adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
        record.id = id
        return record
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

    /// A minimal converted extension app: a bundle carrying one of our ids, with a
    /// Safari web-extension appex inside, which is what `ExtensionRecovery` reads.
    @discardableResult
    private func makeApp(named name: String, in folder: URL) throws -> URL {
        let app = folder.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let bundleID = ConversionRequest.bundleID(for: name)
        let info: [String: Any] = ["CFBundleIdentifier": bundleID,
                                   "CFBundleDisplayName": name,
                                   "CFBundleName": name]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))

        let appex = contents.appendingPathComponent("PlugIns/\(name) Extension.appex/Contents",
                                                    isDirectory: true)
        try FileManager.default.createDirectory(at: appex, withIntermediateDirectories: true)
        let appexInfo: [String: Any] = [
            "CFBundleIdentifier": "\(bundleID).Extension",
            "NSExtension": ["NSExtensionPointIdentifier": "com.apple.Safari.web-extension"],
        ]
        try PropertyListSerialization.data(fromPropertyList: appexInfo, format: .xml, options: 0)
            .write(to: appex.appendingPathComponent("Info.plist"))
        return app
    }
}
