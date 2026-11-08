import XCTest
@testable import Vibeduck

/// Builds the zip fixtures for the input-boundary tests at run time with
/// /usr/bin/zip, so no archive is checked into the repository.
enum ZipFixture {
    static func makeScratchDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-zip-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Zips the contents of `folder` into `archive`. Symlinks are stored as
    /// links (`-y`), not followed, which is what an untrusted archive looks like.
    static func zip(folder: URL, into archive: URL) throws {
        try run("/usr/bin/zip", in: folder, ["-qry", "-y", archive.path, "."])
    }

    @discardableResult
    static func run(_ tool: String, in directory: URL, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.currentDirectoryURL = directory
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "ZipFixture", code: Int(process.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: "\(tool) exited \(process.terminationStatus)"])
        }
        return process.terminationStatus
    }

    /// `true` for a symlink, whether or not its target exists.
    static func isSymlink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    /// `true` for anything at the path, a dangling symlink included.
    static func entryExists(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }
}

final class SafeUnzipTests: XCTestCase {
    private var base: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        base = try ZipFixture.makeScratchDirectory()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: base)
        try super.tearDownWithError()
    }

    /// `src/` with a regular file, a nested file, a link inside the folder and
    /// a link to /etc/hosts, the case the review named.
    private func makeSourceTree() throws -> URL {
        let fm = FileManager.default
        let src = base.appendingPathComponent("src", isDirectory: true)
        try fm.createDirectory(at: src.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try "hello".write(to: src.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try "inner".write(to: src.appendingPathComponent("sub/b.txt"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(atPath: src.appendingPathComponent("alias.txt").path,
                                  withDestinationPath: "a.txt")
        try fm.createSymbolicLink(atPath: src.appendingPathComponent("hosts-link").path,
                                  withDestinationPath: "/etc/hosts")
        return src
    }

    private func makeArchive(from src: URL) throws -> URL {
        let archive = base.appendingPathComponent("fixture.zip")
        try ZipFixture.zip(folder: src, into: archive)
        return archive
    }

    // MARK: - Extraction

    func testExtractsRegularFiles() throws {
        let src = base.appendingPathComponent("plain", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try "hello".write(to: src.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        let archive = try makeArchive(from: src)
        let dest = base.appendingPathComponent("out", isDirectory: true)

        try SafeUnzip.extract(archive, to: dest)

        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("a.txt"), encoding: .utf8), "hello")
    }

    func testSymlinkToHostsFileIsRemoved() throws {
        let archive = try makeArchive(from: try makeSourceTree())
        let dest = base.appendingPathComponent("out", isDirectory: true)

        try SafeUnzip.extract(archive, to: dest)

        let hostsLink = dest.appendingPathComponent("hosts-link")
        XCTAssertFalse(ZipFixture.entryExists(hostsLink), "a link to /etc/hosts must not survive extraction")
        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("a.txt"), encoding: .utf8), "hello",
                       "the rest of the archive still extracts")
    }

    func testSymlinkInsideTheArchiveIsKept() throws {
        let archive = try makeArchive(from: try makeSourceTree())
        let dest = base.appendingPathComponent("out", isDirectory: true)

        try SafeUnzip.extract(archive, to: dest)

        let alias = dest.appendingPathComponent("alias.txt")
        XCTAssertTrue(ZipFixture.isSymlink(alias))
        XCTAssertEqual(try String(contentsOf: alias, encoding: .utf8), "hello")
    }

    func testSweepRemovesOnlyLinksThatLeaveTheFolder() throws {
        let fm = FileManager.default
        let folder = base.appendingPathComponent("swept", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try "hello".write(to: folder.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(atPath: folder.appendingPathComponent("hosts-link").path,
                                  withDestinationPath: "/etc/hosts")
        try fm.createSymbolicLink(atPath: folder.appendingPathComponent("alias.txt").path,
                                  withDestinationPath: "a.txt")

        let removed = try SafeUnzip.removeEscapingSymlinks(in: folder)

        XCTAssertEqual(removed, ["hosts-link"])
        XCTAssertFalse(ZipFixture.entryExists(folder.appendingPathComponent("hosts-link")))
        XCTAssertTrue(ZipFixture.isSymlink(folder.appendingPathComponent("alias.txt")))
    }

    func testCrxStyleHeaderPrefixIsAccepted() throws {
        // A .crx is a zip behind a short header; unzip warns about it, and the
        // extraction still has to go through with the same limits.
        let archive = try makeArchive(from: try makeSourceTree())
        let header = Data("Cr24".utf8) + Data([2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        let crx = base.appendingPathComponent("fixture.crx")
        try (header + Data(contentsOf: archive)).write(to: crx)
        let dest = base.appendingPathComponent("out", isDirectory: true)

        try SafeUnzip.extract(crx, to: dest)

        XCTAssertEqual(try String(contentsOf: dest.appendingPathComponent("a.txt"), encoding: .utf8), "hello")
        XCTAssertFalse(ZipFixture.entryExists(dest.appendingPathComponent("hosts-link")))
    }

    // MARK: - Limits

    func testArchiveWithMoreEntriesThanTheLimitIsRejected() throws {
        let many = base.appendingPathComponent("many", isDirectory: true)
        try FileManager.default.createDirectory(at: many, withIntermediateDirectories: true)
        for index in 0..<6 {
            _ = FileManager.default.createFile(atPath: many.appendingPathComponent("f\(index)").path, contents: nil)
        }
        let archive = base.appendingPathComponent("many.zip")
        try ZipFixture.zip(folder: many, into: archive)
        let dest = base.appendingPathComponent("out", isDirectory: true)
        let tight = SafeUnzip.Limits(maxEntries: 5, maxUncompressedBytes: SafeUnzip.Limits.standard.maxUncompressedBytes)

        XCTAssertThrowsError(try SafeUnzip.extract(archive, to: dest, limits: tight)) { error in
            XCTAssertEqual(error as? SafeUnzip.Failure, .tooManyEntries)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: dest.path), "nothing is written for a refused archive")
    }

    func testArchiveOverTheSizeLimitIsRejected() throws {
        let src = base.appendingPathComponent("big", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try Data(repeating: 0x61, count: 100).write(to: src.appendingPathComponent("big.bin"))
        let archive = try makeArchive(from: src)
        let dest = base.appendingPathComponent("out", isDirectory: true)
        let tight = SafeUnzip.Limits(maxEntries: 20_000, maxUncompressedBytes: 10)

        XCTAssertThrowsError(try SafeUnzip.extract(archive, to: dest, limits: tight)) { error in
            XCTAssertEqual(error as? SafeUnzip.Failure, .tooLarge)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: dest.path))
    }

    func testStandardLimitsMatchTheReviewedNumbers() {
        XCTAssertEqual(SafeUnzip.Limits.standard.maxEntries, 20_000)
        XCTAssertEqual(SafeUnzip.Limits.standard.maxUncompressedBytes, 500 * 1024 * 1024)
    }

    // MARK: - Failures

    func testFileThatIsNotAnArchiveIsRejected() throws {
        let text = base.appendingPathComponent("notes.zip")
        try "not a zip".write(to: text, atomically: true, encoding: .utf8)
        let dest = base.appendingPathComponent("out", isDirectory: true)

        XCTAssertThrowsError(try SafeUnzip.extract(text, to: dest)) { error in
            XCTAssertEqual(error as? SafeUnzip.Failure, .unreadable)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: dest.path))
    }

    func testNonEmptyDestinationIsNeverTouched() throws {
        let archive = try makeArchive(from: try makeSourceTree())
        let dest = base.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let keep = dest.appendingPathComponent("keep.txt")
        try "mine".write(to: keep, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try SafeUnzip.extract(archive, to: dest)) { error in
            XCTAssertEqual(error as? SafeUnzip.Failure, .destinationNotEmpty)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: keep.path))
    }

    // MARK: - Pure helpers

    func testPathsThatLeaveTheArchiveAreUnsafe() {
        for name in ["../x", "a/../b", "/etc/passwd", "..", "a/.."] {
            XCTAssertTrue(SafeUnzip.isUnsafeEntryName(Substring(name)), name)
        }
        for name in ["a/b", "a..b", "folder/file..txt", "..hidden"] {
            XCTAssertFalse(SafeUnzip.isUnsafeEntryName(Substring(name)), name)
        }
    }

    func testDeclaredSizeIsReadFromTheTotalsLine() {
        XCTAssertEqual(SafeUnzip.declaredUncompressedBytes(in: "8 files, 61 bytes uncompressed, 61 bytes compressed:  0.0%"), 61)
        let withWarning = "warning [x.crx]:  16 extra bytes at beginning or within zipfile\n  (attempting to process anyway)\n2 files, 1234 bytes uncompressed, 0 bytes compressed:  0.0%"
        XCTAssertEqual(SafeUnzip.declaredUncompressedBytes(in: withWarning), 1234)
        XCTAssertNil(SafeUnzip.declaredUncompressedBytes(in: "nothing useful"))
    }
}
