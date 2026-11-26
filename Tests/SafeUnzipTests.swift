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

    /// Rewrites the uncompressed-size field of every central-directory entry, so
    /// the archive claims to be far smaller than it unpacks to. `zipinfo -t`
    /// then reports the lie, which is the case the listing check cannot catch:
    /// only the bytes on disk tell the truth.
    static func lieAboutUncompressedSize(in archive: URL, declaring size: UInt32) throws {
        var data = try Data(contentsOf: archive)
        guard let end = lastIndex(of: [0x50, 0x4B, 0x05, 0x06], in: data) else {
            throw fixtureError("no end-of-central-directory record in \(archive.lastPathComponent)")
        }
        let count = Int(uint16(data, at: end + 10))
        var cursor = Int(uint32(data, at: end + 16))
        for _ in 0..<count {
            guard cursor + 46 <= data.count,
                  Array(data[cursor..<cursor + 4]) == [0x50, 0x4B, 0x01, 0x02] else {
                throw fixtureError("central directory is not where the record says")
            }
            // 24 = signature, two version fields, flags, method, time, date, crc.
            data.replaceSubrange(cursor + 24..<cursor + 28, with: littleEndian(size))
            let name = Int(uint16(data, at: cursor + 28))
            let extra = Int(uint16(data, at: cursor + 30))
            let comment = Int(uint16(data, at: cursor + 32))
            cursor += 46 + name + extra + comment
        }
        try data.write(to: archive)
    }

    private static func lastIndex(of needle: [UInt8], in data: Data) -> Int? {
        guard data.count >= needle.count else { return nil }
        var index = data.count - needle.count
        while index >= 0 {
            if Array(data[index..<index + needle.count]) == needle { return index }
            index -= 1
        }
        return nil
    }

    private static func uint16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | UInt16(data[offset + 1]) << 8
    }

    private static func uint32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset]) | UInt32(data[offset + 1]) << 8
            | UInt32(data[offset + 2]) << 16 | UInt32(data[offset + 3]) << 24
    }

    private static func littleEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF),
         UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)]
    }

    private static func fixtureError(_ message: String) -> NSError {
        NSError(domain: "ZipFixture", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}

/// Samples a folder's size on a background thread, so a test can assert how far
/// an extraction actually got before it was stopped.
private final class FolderSizeSampler: @unchecked Sendable {
    private let url: URL
    private let lock = NSLock()
    private var running = true
    private var peak: Int64 = 0

    init(_ url: URL) { self.url = url }

    var peakBytes: Int64 {
        lock.lock(); defer { lock.unlock() }
        return peak
    }

    func start() {
        let thread = Thread { [self] in
            while isRunning {
                sample()
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        thread.stackSize = 1 << 20
        thread.start()
    }

    func stop() {
        lock.lock(); running = false; lock.unlock()
        sample()
    }

    private var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return running
    }

    private func sample() {
        let size = Self.size(of: url)
        lock.lock(); peak = max(peak, size); lock.unlock()
    }

    private static func size(of url: URL) -> Int64 {
        guard let walker = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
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

    /// The declared size is a hint from whoever built the archive. This one
    /// claims 1 KB and unpacks to 400 MB, so the listing check passes and only
    /// the watchdog can stop it.
    func testArchiveThatLiesAboutItsSizeIsRejected() throws {
        let archive = try makeLyingArchive(bytes: 400 * 1024 * 1024)
        let dest = base.appendingPathComponent("out", isDirectory: true)
        let tight = SafeUnzip.Limits(maxEntries: 20_000, maxUncompressedBytes: 1024 * 1024)

        XCTAssertThrowsError(try SafeUnzip.extract(archive, to: dest, limits: tight)) { error in
            XCTAssertEqual(error as? SafeUnzip.Failure, .tooLarge)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: dest.path), "nothing is left behind")
    }

    /// The same archive, watched while it unpacks. The post-check alone would
    /// let it reach 400 MB and then delete it; the peak proves the watchdog
    /// stopped the write instead.
    func testLyingArchiveNeverGrowsPastTheBudget() throws {
        let archive = try makeLyingArchive(bytes: 400 * 1024 * 1024)
        let dest = base.appendingPathComponent("out", isDirectory: true)
        let limit: Int64 = 4 * 1024 * 1024
        let tight = SafeUnzip.Limits(maxEntries: 20_000, maxUncompressedBytes: limit)

        let sampler = FolderSizeSampler(dest)
        sampler.start()
        XCTAssertThrowsError(try SafeUnzip.extract(archive, to: dest, limits: tight))
        sampler.stop()

        // The watchdog measures on a timer, so the peak is the limit plus the
        // slack plus one interval of writing. 96 MB is well inside that and far
        // below the 400 MB the archive actually holds.
        let ceiling = limit + 96 * 1024 * 1024
        XCTAssertLessThanOrEqual(sampler.peakBytes, ceiling,
                                 "the watchdog must stop the growth, not just report it")
    }

    /// A folder of zeros: it compresses to a few hundred KB, so the archive
    /// itself stays small while the bytes it unpacks to do not.
    private func makeLyingArchive(bytes: Int) throws -> URL {
        let src = base.appendingPathComponent("liar", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try Data(count: bytes).write(to: src.appendingPathComponent("bomb.bin"))
        let archive = try makeArchive(from: src)
        try ZipFixture.lieAboutUncompressedSize(in: archive, declaring: 1024)
        return archive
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

    func testACleanListingPassesBothChecks() {
        let entries = ["manifest.json", "popup/index.html", "icons/16.png"].map { Substring($0) }

        XCTAssertNil(SafeUnzip.listingFailure(entries: entries, truncated: false, limits: .standard))
    }

    func testMoreEntriesThanTheLimitIsRefused() {
        let entries = Array(repeating: Substring("a"), count: 21)
        let limits = SafeUnzip.Limits(maxEntries: 20, maxUncompressedBytes: 1_000)

        XCTAssertEqual(SafeUnzip.listingFailure(entries: entries, truncated: false, limits: limits),
                       .tooManyEntries)
    }

    func testANameThatLeavesTheFolderIsRefused() {
        let entries = ["manifest.json", "../../etc/passwd"].map { Substring($0) }

        XCTAssertEqual(SafeUnzip.listingFailure(entries: entries, truncated: false, limits: .standard),
                       .unsafeEntry)
    }

    /// No capture cap keeps a huge listing whole, so a list the supervisor had to
    /// cut short is refused rather than checked: an entry the cap dropped could be
    /// the one over the limit, or the one whose path leaves the folder.
    func testAListingCutShortByTheCaptureCapIsRefused() {
        let entries = ["manifest.json"].map { Substring($0) }

        XCTAssertEqual(SafeUnzip.listingFailure(entries: entries, truncated: true, limits: .standard),
                       .listingTooLong)
    }

    func testExit2WithOnlyToleratedComplaintsIsAccepted() {
        let stderr = "symlink error: Permission denied\nwarning [x.crx]:  16 extra bytes\n  (attempting to process anyway)\n"

        XCTAssertTrue(SafeUnzip.toleratedExit2(stderrText: stderr, truncated: false))
    }

    func testExit2WithAnUntoleratedComplaintIsRefused() {
        let stderr = "symlink error: Permission denied\ncannot create file: No space left on device\n"

        XCTAssertFalse(SafeUnzip.toleratedExit2(stderrText: stderr, truncated: false))
    }

    /// A complaint stream the capture cap cut to head+tail is not a complete
    /// list, so exit 2 must not be read as "only tolerated complaints": a real
    /// error in the dropped middle would wave the extraction through.
    func testExit2WithACutComplaintStreamIsRefused() {
        let stderr = "symlink error: Permission denied\n"

        XCTAssertFalse(SafeUnzip.toleratedExit2(stderrText: stderr, truncated: true))
    }
}
