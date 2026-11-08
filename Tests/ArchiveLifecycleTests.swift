import XCTest
@testable import Vibeduck

/// Covers the archive slots that back reconvert, auto-update and history
/// removal. Each test gets a fresh temporary tree: `sources/` is the archive
/// and `home/` stands in for the user's folders outside it. Removals go to a
/// folder the test owns, never the user's Trash.
@MainActor
final class ArchiveLifecycleTests: XCTestCase {
    private var base: URL!
    private var archive: URL!
    private var home: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-archive-tests-\(UUID().uuidString)", isDirectory: true)
        archive = base.appendingPathComponent("Application Support/Vibeduck/sources", isDirectory: true)
        home = base.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        ExtensionUpdater.root = archive
        try FakeTrash.install(in: base.appendingPathComponent("trash", isDirectory: true))
    }

    override func tearDownWithError() throws {
        FakeTrash.restore()
        ExtensionUpdater.root = nil
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - archiveSource

    func testArchivingIntoTheRecordsOwnSlotReusesIt() throws {
        let id = UUID()
        let original = try write("Sample.crx", "v1", in: home)
        let slot = try XCTUnwrap(ExtensionUpdater.archiveSource(original, recordID: id, appName: "Sample"))

        let again = ExtensionUpdater.archiveSource(slot, recordID: id, appName: "Sample")

        XCTAssertEqual(again, slot)
        XCTAssertEqual(try contents(slot), "v1")
    }

    func testSourceInAnotherRecordsSlotIsCopiedIntoThisRecordsSlot() throws {
        let firstID = UUID()
        let secondID = UUID()
        let original = try write("Sample.crx", "v1", in: home)
        let firstSlot = try XCTUnwrap(ExtensionUpdater.archiveSource(original, recordID: firstID, appName: "Sample"))

        let secondSlot = try XCTUnwrap(ExtensionUpdater.archiveSource(firstSlot, recordID: secondID, appName: "Sample"))

        XCTAssertNotEqual(secondSlot, firstSlot)
        XCTAssertTrue(isInSlot(secondSlot, secondID))
        XCTAssertEqual(try contents(secondSlot), "v1")
        XCTAssertEqual(try contents(firstSlot), "v1", "the first record keeps its own copy")
    }

    func testFlatArchiveFileIsCopiedIntoTheRecordsSlot() throws {
        let id = UUID()
        let flat = try write("Sample.crx", "flat", in: archive)

        let returned = try XCTUnwrap(ExtensionUpdater.archiveSource(flat, recordID: id, appName: "Sample"))

        XCTAssertTrue(isInSlot(returned, id))
        XCTAssertEqual(try contents(returned), "flat")
        XCTAssertEqual(try contents(flat), "flat", "the flat file stays until the migration removes it")
    }

    func testArchivingAnExistingSourceReplacesTheSlot() throws {
        let id = UUID()
        let original = try write("Sample.crx", "old", in: home)
        let slot = try XCTUnwrap(ExtensionUpdater.archiveSource(original, recordID: id, appName: "Sample"))
        try write("Sample.crx", "new", in: home)

        let again = try XCTUnwrap(ExtensionUpdater.archiveSource(original, recordID: id, appName: "Sample"))

        XCTAssertEqual(again, slot)
        XCTAssertEqual(try contents(slot), "new")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: archive.path), [id.uuidString])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: slotFolder(id).path), ["Sample.crx"])
    }

    func testFailedCopyKeepsThePreviousSlot() throws {
        try XCTSkipIf(getuid() == 0, "An unreadable file is still readable for root")
        let id = UUID()
        let source = try write("Sample.crx", "old", in: home)
        let slot = try XCTUnwrap(ExtensionUpdater.archiveSource(source, recordID: id, appName: "Sample"))
        try write("Sample.crx", "unreadable update", in: home)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: source)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: source) }

        XCTAssertNil(ExtensionUpdater.archiveSource(source, recordID: id, appName: "Sample"))

        XCTAssertEqual(try contents(slot), "old")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: archive.path), [id.uuidString])
    }

    func testMissingSourceReturnsNilWithoutTouchingTheArchive() throws {
        let slot = try write("Sample.crx", "kept", in: archive)

        XCTAssertNil(ExtensionUpdater.archiveSource(home.appendingPathComponent("gone.crx").path,
                                                    recordID: UUID(), appName: "Sample"))

        XCTAssertEqual(try contents(slot), "kept")
    }

    func testAppNameIsSanitizedIntoTheArchive() throws {
        let id = UUID()
        let source = try write("Report.crx", "body", in: home)

        let returned = try XCTUnwrap(ExtensionUpdater.archiveSource(source, recordID: id,
                                                                    appName: "../../Desktop/Report"))

        XCTAssertEqual(URL(fileURLWithPath: returned).deletingLastPathComponent().resolvingSymlinksInPath().path,
                       slotFolder(id).resolvingSymlinksInPath().path)
        XCTAssertEqual(URL(fileURLWithPath: returned).lastPathComponent, "DesktopReport.crx")
    }

    // MARK: - archivedSlot

    func testRecordFileBelongsToItsFolderSlot() throws {
        let id = UUID()
        let source = try write("Sample.crx", "body", in: home)
        let archived = try XCTUnwrap(ExtensionUpdater.archiveSource(source, recordID: id, appName: "Sample"))

        let slot = try XCTUnwrap(ExtensionUpdater.archivedSlot(containing: archived))

        XCTAssertEqual(slot.resolvingSymlinksInPath().path, slotFolder(id).resolvingSymlinksInPath().path)
    }

    func testNestedLegacyNameIsItsOwnSlotAndNeverItsParent() throws {
        let bar = try write("Bar.src", "bar", in: try folder("Foo"))
        try write("Baz.src", "baz", in: try folder("Foo"))

        let slot = try XCTUnwrap(ExtensionUpdater.archivedSlot(containing: bar))

        XCTAssertEqual(slot.resolvingSymlinksInPath().path, URL(fileURLWithPath: bar).resolvingSymlinksInPath().path)
    }

    // MARK: - discardArchivedSource

    func testDiscardOutsideTheArchiveLeavesTheFile() throws {
        let file = try write("keep.txt", "mine", in: home)

        XCTAssertNil(ExtensionUpdater.discardArchivedSource(file))

        XCTAssertEqual(try contents(file), "mine")
    }

    func testDiscardRejectsTraversalOutOfTheArchive() throws {
        let file = try write("keep.txt", "mine", in: home)
        let traversal = archive.path + "/../../../home/keep.txt"

        XCTAssertNil(ExtensionUpdater.discardArchivedSource(traversal))

        XCTAssertEqual(try contents(file), "mine")
    }

    func testDiscardRejectsSiblingFolderWithSharedPrefix() throws {
        let sibling = base.appendingPathComponent("Application Support/Vibeduck/sources-evil", isDirectory: true)
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        let file = try write("keep.txt", "mine", in: sibling)

        XCTAssertNil(ExtensionUpdater.discardArchivedSource(file))

        XCTAssertEqual(try contents(file), "mine")
    }

    func testDiscardFollowsSymlinkOutOfTheArchiveAndLeavesTheTarget() throws {
        let target = try write("keep.txt", "mine", in: home)
        let link = archive.appendingPathComponent("link.crx").path
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)

        XCTAssertNil(ExtensionUpdater.discardArchivedSource(link))

        XCTAssertEqual(try contents(target), "mine")
    }

    func testDiscardInsideTheArchiveMovesTheFileToTheTrash() throws {
        let slot = try write("Sample.crx", "archived", in: archive)

        let trashedURL = try XCTUnwrap(ExtensionUpdater.discardArchivedSource(slot))

        XCTAssertFalse(FileManager.default.fileExists(atPath: slot))
        XCTAssertEqual(try contents(trashedURL.path), "archived")
    }

    func testDiscardOfANestedLegacyItemLeavesItsSiblingsInTheSharedFolder() throws {
        let bar = try write("Bar.src", "bar", in: try folder("Foo"))
        let baz = try write("Baz.src", "baz", in: try folder("Foo"))

        XCTAssertNotNil(ExtensionUpdater.discardArchivedSource(bar))

        XCTAssertFalse(FileManager.default.fileExists(atPath: bar))
        XCTAssertEqual(try contents(baz), "baz", "a sibling record's copy in the same folder is not the record's to remove")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.appendingPathComponent("Foo").path))
    }

    // MARK: - Helpers

    @discardableResult
    private func write(_ name: String, _ body: String, in folder: URL) throws -> String {
        let url = folder.appendingPathComponent(name)
        try body.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    /// A folder inside the archive, created if needed.
    private func folder(_ name: String) throws -> URL {
        let url = archive.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func contents(_ path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8)
    }

    private func slotFolder(_ id: UUID) -> URL {
        archive.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    /// True when `path` (as archiving returned it) lies directly inside the record's folder.
    private func isInSlot(_ path: String, _ id: UUID) -> Bool {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().deletingLastPathComponent().path
            == slotFolder(id).resolvingSymlinksInPath().path
    }
}
