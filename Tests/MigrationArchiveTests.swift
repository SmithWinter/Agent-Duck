import XCTest
@testable import Vibeduck

/// Export writes the archive beside the destination and moves it into place once it
/// is whole, so a zip that fails partway leaves the export already on disk alone.
/// Every path here is under a temporary directory: nothing reads the user's history,
/// caches or Application Support.
final class MigrationArchiveTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("migration-archive-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        // A test that made the folder read-only has to make it writable to remove it.
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
        try? FileManager.default.removeItem(at: root)
    }

    /// A zip that fails must not take the export already on disk with it.
    func testFailedExportKeepsTheArchiveAlreadyOnDisk() throws {
        let destination = root.appendingPathComponent("Agent Duck extensions.zip")
        let previous = Data("previous export".utf8)
        try previous.write(to: destination)
        let records = [try record(named: "Alpha")]

        XCTAssertThrowsError(try MigrationArchive.export(records, to: destination) { _ in
            throw MigrationArchive.Failure.zip("the archiver failed")
        })
        XCTAssertEqual(try Data(contentsOf: destination), previous,
                       "a failed export replaced the archive already on disk")
    }

    /// A successful export lands on the destination, replacing an earlier archive
    /// there, and leaves no staged file behind.
    func testExportWritesTheArchiveAndReplacesAnEarlierOne() throws {
        let destination = root.appendingPathComponent("Agent Duck extensions.zip")
        let records = [try record(named: "Alpha")]

        XCTAssertEqual(try MigrationArchive.export(records, to: destination), 1)
        XCTAssertEqual(Array(try Data(contentsOf: destination).prefix(2)), Array("PK".utf8),
                       "the export is not a zip")

        try Data("previous export".utf8).write(to: destination)
        XCTAssertEqual(try MigrationArchive.export(records, to: destination), 1)
        XCTAssertEqual(Array(try Data(contentsOf: destination).prefix(2)), Array("PK".utf8),
                       "the earlier archive was not replaced by the new one")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertFalse(leftovers.contains { $0.hasPrefix(".") }, "a staged archive was left behind")
    }

    /// A record whose source is a real folder, so the export has something to pack.
    private func record(named name: String) throws -> ConversionRecord {
        let source = root.appendingPathComponent("\(name).crx", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try #"{"manifest_version":3,"name":"\#(name)","version":"1.0"}"#
            .write(to: source.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return ConversionRecord(name: name, sourcePath: source.path, appName: name,
                                installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                                adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
    }
}
