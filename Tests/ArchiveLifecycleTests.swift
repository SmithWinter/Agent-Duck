import XCTest
@testable import Vibeduck

/// Covers the archive slots that back reconvert, auto-update and history
/// removal. Each test gets a fresh temporary tree: `sources/` is the archive
/// and `home/` stands in for the user's folders outside it.
@MainActor
final class ArchiveLifecycleTests: XCTestCase {
    private var base: URL!
    private var archive: URL!
    private var home: URL!
    /// Trash entries created by these tests, removed again in tearDown.
    private var trashed: [URL] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-archive-tests-\(UUID().uuidString)", isDirectory: true)
        archive = base.appendingPathComponent("Application Support/Vibeduck/sources", isDirectory: true)
        home = base.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        ExtensionUpdater.root = archive
    }

    override func tearDownWithError() throws {
        ExtensionUpdater.root = nil
        for url in trashed { try? FileManager.default.removeItem(at: url) }
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    // MARK: - archiveSource

    func testArchivingTheSlotItselfReturnsItAndKeepsTheFile() throws {
        let source = try write("Sample.crx", "v1", in: archive)

        let returned = ExtensionUpdater.archiveSource(source, recordID: UUID(), appName: "Sample")

        XCTAssertEqual(returned, source)
        XCTAssertEqual(try contents(source), "v1")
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
        trashed.append(trashedURL)

        XCTAssertFalse(FileManager.default.fileExists(atPath: slot))
        XCTAssertEqual(try contents(trashedURL.path), "archived")
    }

    // MARK: - Helpers

    @discardableResult
    private func write(_ name: String, _ body: String, in folder: URL) throws -> String {
        let url = folder.appendingPathComponent(name)
        try body.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func contents(_ path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8)
    }

    private func slotFolder(_ id: UUID) -> URL {
        archive.appendingPathComponent(id.uuidString, isDirectory: true)
    }
}
