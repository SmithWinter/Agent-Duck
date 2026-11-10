import XCTest
@testable import Vibeduck

/// Covers the five-second undo window on removal: the record leaves the list at
/// once, comes back in place when undone, and stays gone when the window closes.
/// The tests call `undoRemoval()` / `commitPendingRemoval()` directly, so none of
/// them waits out the real five seconds. Every test works in its own temporary
/// folder and its own UserDefaults suite, so the user's data is never touched.
@MainActor
final class RemovalUndoTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var sources: URL!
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
        suiteName = "vibeduck-undo-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        ExtensionUpdater.root = sources
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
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

    // MARK: - Helpers

    /// Adds a record through the public path, so its source is archived the way a
    /// real conversion leaves it. Returns the record as the history now holds it.
    @discardableResult
    private func add(_ name: String, storeId: String? = nil) throws -> ConversionRecord {
        let source = try writeSource("\(name).crx")
        history.add(name: name, sourcePath: source, appName: name, installedPath: nil,
                    build: SigningAccount.Build(adHoc: false), iconData: nil, storeId: storeId)
        return try XCTUnwrap(history.records.first)
    }

    private func writeSource(_ name: String) throws -> String {
        let folder = base.appendingPathComponent("incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try Data("body".utf8).write(to: url)
        return url.path
    }

    /// How many archived sources the history is holding. A committed removal
    /// discards its slot, so the count drops by one.
    private func archivedSlotCount() throws -> Int {
        try FileManager.default
            .contentsOfDirectory(atPath: ExtensionUpdater.archiveDir.path)
            .count
    }
}
