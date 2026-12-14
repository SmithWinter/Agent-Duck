import XCTest
@testable import Vibeduck

/// Covers the undo window on removal: the record leaves the list at once, comes
/// back in place when undone, and stays gone when the window closes. A second
/// removal inside the window finishes the first one, and the panel says so. A
/// committed removal also moves the installed .app to the Trash.
/// The tests call `undoRemoval()` / `commitPendingRemoval()` directly, so none of
/// them waits out the real window. Every test works in its own temporary
/// folder and its own UserDefaults suite, so the user's data is never touched.
@MainActor
final class RemovalUndoTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
    private var trash: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var history: ConversionHistory!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-undo-tests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("Vibeduck", isDirectory: true)
        sources = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        trash = base.appendingPathComponent("trash", isDirectory: true)
        suiteName = "vibeduck-undo-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: trash)
        history = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
    }

    override func tearDownWithError() throws {
        // Ends any wait a test left running, so no task wakes up after the folder is gone.
        history?.commitPendingRemoval()
        history = nil
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - The record leaves the list at once

    func testRemoveTakesTheRecordOffTheListImmediately() throws {
        let first = try add("First")
        let second = try add("Second")

        history.remove(first)

        XCTAssertFalse(history.records.contains { $0.id == first.id })
        XCTAssertEqual(history.records.map(\.id), [second.id])
    }

    func testRemoveLeavesTheRecordWaitingForUndo() throws {
        let record = try add("Dark Reader")

        history.remove(record)

        XCTAssertEqual(history.pendingRemoval?.record.id, record.id)
    }

    func testSecondRemovalFinishesTheFirst() throws {
        let first = try add("First")
        let second = try add("Second")
        XCTAssertEqual(try archivedSlotCount(), 2)

        history.remove(first)
        history.remove(second)

        // The first removal's window is over, so its archive is gone and only the
        // second can still be taken back. Leaving the first pending would orphan
        // its app on disk.
        XCTAssertEqual(history.pendingRemoval?.record.id, second.id)
        XCTAssertEqual(try archivedSlotCount(), 1)
    }

    // MARK: - A second removal tells the user the first is final

    func testFirstRemovalReportsNoSupersede() throws {
        let record = try add("Dark Reader")

        let notice = history.remove(record)

        XCTAssertEqual(notice.name, "Dark Reader")
        XCTAssertNil(notice.supersededName)
    }

    func testSecondRemovalReportsTheFirstAsFinal() throws {
        let first = try add("First")
        let second = try add("Second")

        history.remove(first)
        let notice = history.remove(second)

        // The panel is reused, so the notice is the only way it learns that the
        // earlier removal can no longer be taken back.
        XCTAssertEqual(notice.name, "Second")
        XCTAssertEqual(notice.supersededName, "First")
    }

    func testThirdRemovalReportsOnlyTheOneItFinished() throws {
        let first = try add("First")
        let second = try add("Second")
        let third = try add("Third")

        history.remove(first)
        history.remove(second)
        let notice = history.remove(third)

        // Only the second was still waiting, so the line names it, not the first.
        XCTAssertEqual(notice.supersededName, "Second")
    }

    func testUndoAfterASupersedeOnlyTakesBackTheSecond() throws {
        let first = try add("First")
        let second = try add("Second")

        history.remove(first)
        history.remove(second)
        history.undoRemoval()

        // The first removal is final, so undo brings back the second alone.
        XCTAssertEqual(history.records.map(\.id), [second.id])
        XCTAssertNil(history.pendingRemoval)
    }

    func testCommitReportsWhetherItCommitted() throws {
        let record = try add("Dark Reader")

        history.remove(record)

        XCTAssertTrue(history.commitPendingRemoval())
        XCTAssertFalse(history.commitPendingRemoval())
    }

    // MARK: - The window and the copy that states it

    func testTheUndoWindowIsFifteenSeconds() {
        XCTAssertEqual(ConversionHistory.undoWindow, 15)
    }

    func testTheHintStatesTheWindow() {
        for mode in [AppMode.standard, AppMode.agent] {
            let hint = Vibeduck.copy("undo.removal.hint", mode: mode)
            XCTAssertTrue(hint.contains("15"), "the hint does not state the window in \(mode): \(hint)")
        }
    }

    func testTheSupersedeLineNamesTheEarlierRemoval() {
        for mode in [AppMode.standard, AppMode.agent] {
            let text = Vibeduck.copy("undo.removal.superseded", mode: mode,
                                     args: [NSString(string: "Dark Reader")])
            XCTAssertTrue(text.contains("Dark Reader"),
                          "the supersede line does not name the removal in \(mode): \(text)")
        }
    }

    // MARK: - The panel announces itself

    /// The panel never takes focus, so the sentence it speaks is the only notice a
    /// VoiceOver user gets that a removal happened.
    func testTheAnnouncementNamesTheExtensionAndTheWindow() {
        let notice = ConversionHistory.UndoRemovalNotice(name: "Dark Reader", supersededName: nil)
        for mode in [AppMode.standard, AppMode.agent] {
            let text = UndoRemovalWindow.announcement(for: notice, mode: mode)
            XCTAssertTrue(text.contains("Dark Reader"), "\(mode): \(text)")
            XCTAssertTrue(text.contains("15"), "the announcement must state the window: \(text)")
            XCTAssertTrue(text.contains(Vibeduck.copy("undo.removal.hint", mode: mode)),
                          "the announcement must carry the hint the panel draws: \(text)")
        }
    }

    /// The panel is reused, so the second removal has to say that the first one is
    /// now final. The sentence is built, not drawn, so the test needs no panel.
    func testTheAnnouncementNamesTheRemovalThisOneFinished() {
        let notice = ConversionHistory.UndoRemovalNotice(name: "Second", supersededName: "First")
        for mode in [AppMode.standard, AppMode.agent] {
            let expected = Vibeduck.copy("undo.removal.title", mode: mode,
                                         args: [NSString(string: "Second")])
                + ". " + Vibeduck.copy("undo.removal.hint", mode: mode)
                + " " + Vibeduck.copy("undo.removal.superseded", mode: mode,
                                      args: [NSString(string: "First")])
            XCTAssertEqual(UndoRemovalWindow.announcement(for: notice, mode: mode), expected)
        }
    }

    func testUndoReportsTheRecordItBroughtBack() throws {
        let record = try add("Dark Reader")
        history.remove(record)

        XCTAssertEqual(history.undoRemoval(), "Dark Reader")
    }

    /// The 15 seconds can run out between the click and the call, and then there is
    /// no record to confirm coming back.
    func testUndoReportsNothingOnceTheWindowRanOut() throws {
        let record = try add("Dark Reader")
        history.remove(record)
        history.commitPendingRemoval()

        XCTAssertNil(history.undoRemoval())
    }

    func testTheUndoneCopyNamesTheRecordInBothModes() {
        for mode in [AppMode.standard, AppMode.agent] {
            let text = UndoRemovalWindow.undoneAnnouncement(for: "Dark Reader", mode: mode)
            XCTAssertTrue(text.contains("Dark Reader"), "\(mode): \(text)")
            XCTAssertNotEqual(text, "undo.removal.undone", "the key must resolve in \(mode)")
        }
    }

    // MARK: - Undo

    func testUndoPutsTheRecordBackAtItsOldIndex() throws {
        let first = try add("First")
        let middle = try add("Middle")
        let last = try add("Last")
        // add inserts at the top, so the list reads Last, Middle, First.
        XCTAssertEqual(history.records.map(\.id), [last.id, middle.id, first.id])

        history.remove(middle)
        history.undoRemoval()

        XCTAssertEqual(history.records.map(\.id), [last.id, middle.id, first.id])
    }

    func testUndoClearsTheWaitingRemoval() throws {
        let record = try add("Dark Reader")

        history.remove(record)
        history.undoRemoval()

        XCTAssertNil(history.pendingRemoval)
    }

    func testUndoKeepsTheInstalledAppOnDisk() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)

        history.remove(record)
        history.undoRemoval()

        // Changing your mind inside the window puts the record back and never
        // touches the app: it is still installed, and nothing went to the Trash.
        XCTAssertEqual(history.records.first?.id, record.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app),
                      "undoing inside the window leaves the app where it was")
        XCTAssertFalse(try trashContents().contains { $0.hasSuffix(".app") })
    }

    // MARK: - Commit

    func testCommitDropsTheRecordForGood() throws {
        let record = try add("Dark Reader")

        history.remove(record)
        history.commitPendingRemoval()

        XCTAssertNil(history.pendingRemoval)
        XCTAssertFalse(history.records.contains { $0.id == record.id })
    }

    // MARK: - The store page's removal has no undo

    func testStoreRemovalSkipsTheUndoWindow() throws {
        let storeId = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        let record = try add("Dark Reader", storeId: storeId)
        let id = try XCTUnwrap(ChromeExtensionID(storeId))

        XCTAssertTrue(history.removeByStoreId(id))

        XCTAssertNil(history.pendingRemoval)
        XCTAssertFalse(history.records.contains { $0.id == record.id })
    }

    // MARK: - The installed app leaves its folder

    func testCommitMovesTheInstalledAppToTheTrash() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app))

        history.remove(record)
        // The undo window is still open, so the app is still where it was.
        XCTAssertTrue(FileManager.default.fileExists(atPath: app))

        history.commitPendingRemoval()

        XCTAssertFalse(FileManager.default.fileExists(atPath: app),
                       "the app is still in its install folder after the removal was committed")
        XCTAssertTrue(try isInTrash("Dark Reader.app"))
    }

    func testStoreRemovalMovesTheInstalledAppToTheTrash() throws {
        let storeId = "eifflpmocdbdmepbjaopkkhbfmdgijcc"
        let record = try add("Dark Reader", storeId: storeId)
        let app = try XCTUnwrap(record.installedPath)
        let id = try XCTUnwrap(ChromeExtensionID(storeId))

        history.removeByStoreId(id)

        // The store page has no undo window, so the app is gone right away.
        XCTAssertFalse(FileManager.default.fileExists(atPath: app))
        XCTAssertTrue(try isInTrash("Dark Reader.app"))
    }

    func testAnAppAlreadyDeletedByHandLeavesTheRecordRemoved() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        // The user dragged the app to the Trash in Finder first, so the move fails.
        try FileManager.default.removeItem(atPath: app)

        history.remove(record)

        XCTAssertTrue(history.commitPendingRemoval())
        XCTAssertNil(history.pendingRemoval)
        XCTAssertFalse(history.records.contains { $0.id == record.id })
        XCTAssertFalse(try isInTrash("Dark Reader.app"))
    }

    /// A removal waits out its window before it touches the app, and the user can
    /// convert the same extension again inside that window. The fresh install puts
    /// an app back at the same path, so the waiting removal finishes without taking
    /// it: the record the user just created would otherwise read as removed with
    /// its app gone, seconds after the conversion reported success.
    func testCommitLeavesTheAppAFreshInstallPutBack() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)

        history.remove(record)
        // The same extension, converted again before the window closes.
        history.add(name: "Dark Reader", sourcePath: try writeSource("again.crx"),
                    appName: "Dark Reader", installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)
        XCTAssertEqual(history.records.count, 1)

        // The install took the app back with it, so there is nothing left to commit.
        // A commit that arrives anyway must not take the app the row points at.
        history.commitPendingRemoval()

        XCTAssertTrue(FileManager.default.fileExists(atPath: app),
                      "the removal took the app a fresh install owns")
        XCTAssertEqual(history.records.map(\.installedPath), [app])
        XCTAssertTrue(history.untrashedApps.isEmpty,
                      "nothing was left behind, so there is nothing to warn about")
        XCTAssertFalse(try isInTrash("Dark Reader.app"))
    }

    /// The saved removal and the list can disagree: a crash between an install and its
    /// save leaves a removal waiting on a path a record already owns. The launch-time
    /// commit finishes that removal, and it must still leave the app of the record in
    /// the list where it is — the app at that path is not the removal's any more.
    func testALaunchCommitLeavesTheAppALiveRecordOwns() throws {
        let live = try add("Dark Reader")
        let app = try XCTUnwrap(live.installedPath)
        var waiting = live
        waiting.id = UUID()
        defaults.set(try JSONEncoder().encode(ConversionHistory.PendingRemoval(record: waiting, index: 0)),
                     forKey: "history.pendingRemoval")

        let relaunched = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)

        XCTAssertNil(relaunched.pendingRemoval)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app),
                      "the removal took the app of the record that owns it")
        XCTAssertEqual(relaunched.records.map(\.id), [live.id])
        XCTAssertFalse(try isInTrash("Dark Reader.app"))
    }

    /// The other half of the same window: converting again and then taking the
    /// removal back must not list one extension twice. The app is installed and the
    /// list already holds a record for it, so there is nothing for undo to put
    /// back — and two rows for one app would leave whichever the user removed
    /// second pointing at an app the other had taken to the Trash.
    /// A conversion that lands on the app a removal is holding takes the app back,
    /// so the removal ends with it: no window keeps counting down over an app that is
    /// installed again, and no commit moves that app to the Trash seconds later.
    func testAReinstallAtTheRemovedPathEndsTheRemoval() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)

        history.remove(record)
        history.add(name: "Dark Reader", sourcePath: try writeSource("again.crx"),
                    appName: "Dark Reader", installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)

        XCTAssertNil(history.pendingRemoval,
                     "the install owns the app now, so there is nothing left to remove")
        XCTAssertNil(defaults.data(forKey: "history.pendingRemoval"),
                     "a removal saved for the next launch would finish it there instead")
        // Nothing is left to commit, and the install's app stays where it is.
        XCTAssertFalse(history.commitPendingRemoval())
        XCTAssertTrue(FileManager.default.fileExists(atPath: app))
        XCTAssertFalse(try trashContents().contains { $0.hasSuffix(".app") },
                       "the app of the install just made must not be taken")
    }

    /// The install ends the removal, so by the time Undo arrives there is nothing
    /// pending. It must not announce a record coming back either: nothing came back.
    func testUndoDoesNotRestoreARecordAFreshInstallReplaced() throws {
        let record = try add("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)

        history.remove(record)
        history.add(name: "Dark Reader", sourcePath: try writeSource("again.crx"),
                    appName: "Dark Reader", installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)
        let renewed = try XCTUnwrap(history.records.first)

        XCTAssertNil(history.pendingRemoval, "the fresh install already ended the removal")
        XCTAssertNil(history.undoRemoval(),
                     "the app is installed and listed again, so there is nothing to put back")
        XCTAssertEqual(history.records.map(\.id), [renewed.id],
                       "one app is one row")
        XCTAssertNil(history.pendingRemoval)
    }

    /// The panel ends on the cleared removal, not on its own clock. The window is
    /// never built in the test host (`UndoRemovalWindow.show` refuses without one),
    /// so this reads the two halves that make it so: the published removal the panel
    /// watches, and a close that does not commit.
    func testThePanelClosesWhenTheRemovalItShowsIsCleared() throws {
        let text = try sourceText("Sources/Features/ExtensionDetail/UndoRemovalWindow.swift")
        XCTAssertTrue(text.contains("history?.$pendingRemoval"),
                      "the panel must watch the removal it is showing")
        let dismiss = try block(text, from: "private func dismiss()", to: "override func close()")
        XCTAssertTrue(dismiss.contains("history = nil"),
                      "the panel drops the history first, so the close cannot commit a newer removal")
        XCTAssertFalse(dismiss.contains("commitPendingRemoval"),
                       "a removal the history cleared is already over")
    }

    func testRecordWithoutAnInstalledAppStillLeavesTheList() throws {
        let record = try add("Dark Reader", withApp: false)

        history.remove(record)
        XCTAssertTrue(history.commitPendingRemoval())

        XCTAssertFalse(history.records.contains { $0.id == record.id })
        // Only the archived source went to the Trash; there was never an app.
        XCTAssertFalse(try trashContents().contains { $0.hasSuffix(".app") })
    }

    // MARK: - Recovery leaves a removed app alone

    /// The app a removal is holding stays on disk for the whole undo window, so a
    /// refresh inside it must not read the app as an extension the history lost: the
    /// row would come back, and the commit would then leave it pointing at an app it
    /// had just moved to the Trash.
    func testRecoveryDoesNotAdoptTheAppInsideTheUndoWindow() async throws {
        let record = try addConverted("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        let folder = URL(fileURLWithPath: app).deletingLastPathComponent()

        history.remove(record)
        let added = await ExtensionRecovery.run(history: history, folders: [folder])

        XCTAssertEqual(added, 0, "the app inside the window is the removal's, not a lost extension")
        XCTAssertTrue(history.records.isEmpty)
        XCTAssertEqual(history.pendingRemoval?.record.id, record.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: app))
    }

    /// The same rule for the re-point scan: another record whose app is missing is
    /// not pointed at the app a removal is still holding.
    func testRePointingDoesNotClaimTheAppInsideTheUndoWindow() throws {
        let app = try writeConvertedApp("Dark Reader")
        let gonePath = base.appendingPathComponent("Gone/Dark Reader.app").path
        let held = ConversionRecord(name: "Dark Reader", sourcePath: "/archive/held.crx",
                                    appName: "Dark Reader", installedPath: app, date: Date())
        let missing = ConversionRecord(name: "Dark Reader", sourcePath: "/archive/missing.crx",
                                       appName: "Dark Reader", installedPath: gonePath,
                                       date: Date().addingTimeInterval(-60))
        try HistoryStore(root: root).write([held, missing])
        let other = ConversionHistory(store: HistoryStore(root: root), defaults: defaults)
        let heldRecord = try XCTUnwrap(other.records.first { $0.id == held.id })
        let folder = URL(fileURLWithPath: app).deletingLastPathComponent()

        other.remove(heldRecord)
        other.recoverMoved(folders: [folder])

        XCTAssertEqual(other.records.first { $0.id == missing.id }?.installedPath, gonePath,
                       "the app inside the undo window belongs to that removal")
        // Ends the window this test opened, so no task wakes up after the folder is gone.
        XCTAssertTrue(other.commitPendingRemoval())
    }

    /// A removal whose move to the Trash fails leaves the app in its install folder
    /// with no record. The next recovery scan must not adopt it back: that would put
    /// back an extension the user removed.
    func testAnAppLeftBehindByAFailedTrashIsNotAdoptedBack() async throws {
        let record = try addConverted("Dark Reader")
        let app = try XCTUnwrap(record.installedPath)
        let folder = URL(fileURLWithPath: app).deletingLastPathComponent()
        // A volume with no Trash: the app cannot leave the install folder.
        FakeTrash.failure = CocoaError(.fileWriteNoPermission)

        history.remove(record)
        XCTAssertTrue(history.commitPendingRemoval())

        XCTAssertTrue(FileManager.default.fileExists(atPath: app),
                      "the app stays put when the Trash move fails")
        XCTAssertTrue(history.records.isEmpty)
        let added = await ExtensionRecovery.run(history: history, folders: [folder])
        XCTAssertEqual(added, 0, "an app a failed removal left behind is not a lost extension")
        XCTAssertTrue(history.records.isEmpty)
    }

    // MARK: - Helpers

    /// Adds a record through the public path, so its source is archived the way a
    /// real conversion leaves it, and — unless `withApp` is false — a stand-in
    /// .app sits on disk for the removal to move to the Trash. Returns the record
    /// as the history now holds it.
    @discardableResult
    private func add(_ name: String, storeId: String? = nil,
                     withApp: Bool = true) throws -> ConversionRecord {
        let source = try writeSource("\(name).crx")
        let app = withApp ? try writeApp(name) : nil
        history.add(name: name, sourcePath: source, appName: name, installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, storeId: storeId)
        return try XCTUnwrap(history.records.first)
    }

    /// Adds a record whose .app is a bundle the recovery scan can read, so the
    /// adoption tests can run against the same app a conversion would leave.
    @discardableResult
    private func addConverted(_ name: String) throws -> ConversionRecord {
        let source = try writeSource("\(name).crx")
        let app = try writeConvertedApp(name)
        history.add(name: name, sourcePath: source, appName: name, installedPath: app,
                    build: SigningAccount.Build(adHoc: false), iconData: nil)
        return try XCTUnwrap(history.records.first)
    }

    /// A folder standing in for the converted .app, in its own install folder so
    /// nothing is ever written to /Applications.
    private func writeApp(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = folder.appendingPathComponent("\(name).app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try Data("app".utf8).write(to: app.appendingPathComponent("Info.plist"))
        return app.path
    }

    /// A real bundle under this app's own id, with the Safari web-extension appex
    /// the recovery scan looks for, so `ExtensionRecovery` reads it the way it reads
    /// a converted app.
    private func writeConvertedApp(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = folder.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let bundleID = ConversionRequest.bundleID(for: name)
        let info: [String: Any] = ["CFBundleIdentifier": bundleID, "CFBundleDisplayName": name]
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
        return app.path
    }

    private func writeSource(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try Data("body".utf8).write(to: url)
        return url.path
    }

    /// What the fake Trash holds. It prefixes each entry with a UUID, so an item
    /// is named by its suffix.
    private func trashContents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: trash.path)
    }

    private func isInTrash(_ name: String) throws -> Bool {
        try trashContents().contains { $0.hasSuffix(name) }
    }

    /// How many archived sources the history is holding. A committed removal
    /// discards its slot, so the count drops by one.
    private func archivedSlotCount() throws -> Int {
        try FileManager.default
            .contentsOfDirectory(atPath: ExtensionUpdater.archiveDir.path)
            .count
    }

    /// Reads a source file from the repository root, for the placement guards.
    private func sourceText(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The slice of a source file between two markers, so a guard reads one
    /// function instead of the whole file.
    private func block(_ text: String, from start: String, to end: String) throws -> String {
        let lower = try XCTUnwrap(text.range(of: start), "missing marker: \(start)")
        let upper = try XCTUnwrap(text.range(of: end, range: lower.upperBound..<text.endIndex),
                                  "missing marker: \(end)")
        return String(text[lower.lowerBound..<upper.lowerBound])
    }
}
