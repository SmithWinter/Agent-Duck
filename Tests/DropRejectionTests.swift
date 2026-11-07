import XCTest
@testable import Vibeduck

final class DropRejectionTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("drop-rejection-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    func testWebAddressIsRefusedAsAWebAddress() {
        let link = URL(string: "https://chromewebstore.google.com/detail/example/abcdefghijklmnop")!
        XCTAssertEqual(DropRejection.check(link), .webAddress)
    }

    func testFolderWithManifestVersionIsAccepted() throws {
        let folder = try makeExtensionFolder(manifest: #"{"name": "Demo", "version": "1.2"}"#)
        XCTAssertNil(DropRejection.check(folder))
    }

    func testFolderWithoutManifestIsRefusedAsNotAnExtension() throws {
        let folder = scratch.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertEqual(DropRejection.check(folder), .notExtension)
    }

    func testManifestWithoutVersionIsRefusedAsNotAnExtension() throws {
        let folder = try makeExtensionFolder(manifest: #"{"name": "No version"}"#)
        XCTAssertEqual(DropRejection.check(folder), .notExtension)
    }

    func testPlainFileIsRefusedAsNotAnExtension() throws {
        let file = scratch.appendingPathComponent("notes.txt")
        try "hello".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertEqual(DropRejection.check(file), .notExtension)
    }

    func testMissingPathIsRefusedAsNotAnExtension() {
        let missing = scratch.appendingPathComponent("gone.crx")
        XCTAssertEqual(DropRejection.check(missing), .notExtension)
    }

    @MainActor
    func testEveryRefusalHasItsMessageInTheCopyTables() {
        for rejection in DropRejection.allCases {
            XCTAssertNotNil(CopyTables.lookup(rejection.messageKey, table: CopyTables.standard),
                            "no standard copy for \(rejection.messageKey)")
            XCTAssertNotNil(CopyTables.lookup(rejection.messageKey, table: CopyTables.agent),
                            "no agent copy for \(rejection.messageKey)")
        }
    }

    func testRefusedQueueItemFailsWithTheGivenMessage() async throws {
        let link = URL(string: "https://example.com/extension")!
        let items = DropRejection.queueItems(for: [link], messages: [.webAddress: "Use Add to Safari."])
        XCTAssertEqual(items.count, 1)
        do {
            _ = try await items[0].prepare()
            XCTFail("a refused item must not produce a file to convert")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Use Add to Safari.")
        }
    }

    private func makeExtensionFolder(manifest: String) throws -> URL {
        let folder = scratch.appendingPathComponent("ext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try manifest.write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return folder
    }
}
