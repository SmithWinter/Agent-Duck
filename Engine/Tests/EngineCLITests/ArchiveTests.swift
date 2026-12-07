import XCTest
@testable import EngineArchive

final class ArchiveTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-archive-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func write(_ bytes: [UInt8], as name: String) throws -> String {
        let url = scratch.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url.path
    }

    // MARK: - Reading

    func testStoredEntryRoundTrips() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3}"#)
        let archive = try ZipArchive(bytes: builder.build())

        XCTAssertEqual(archive.entries.count, 1)
        let entry = try XCTUnwrap(archive.entries.first)
        XCTAssertEqual(entry.path, "manifest.json")
        XCTAssertEqual(entry.method, 0)
        XCTAssertEqual(
            String(decoding: try archive.contents(of: entry), as: UTF8.self),
            #"{"manifest_version":3}"#
        )
    }

    /// The deflate path is the one that matters: every real extension zip uses it.
    func testDeflatedEntryRoundTrips() throws {
        let text = String(repeating: "background service worker ", count: 200)
        var builder = ZipBuilder()
        builder.add("background.js", text, deflate: true)
        let archive = try ZipArchive(bytes: builder.build())

        let entry = try XCTUnwrap(archive.entries.first)
        XCTAssertEqual(entry.method, 8)
        XCTAssertLessThan(entry.compressedSize, entry.uncompressedSize)
        XCTAssertEqual(String(decoding: try archive.contents(of: entry), as: UTF8.self), text)
    }

    /// Real Chrome Web Store CRX files contain zero-length entries stored
    /// deflated: a 2-byte stream that inflates to nothing. Reading them must
    /// yield empty contents, not `corrupt("deflate stream for an empty entry")`.
    func testEmptyDeflatedEntryRoundTrips() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3}"#)
        builder.addEmptyDeflated("empty.js")
        let archive = try ZipArchive(bytes: builder.build())

        XCTAssertEqual(archive.entries.count, 2)
        let empty = try XCTUnwrap(archive.entries.first { $0.path == "empty.js" })
        XCTAssertEqual(empty.method, 8)
        XCTAssertEqual(empty.uncompressedSize, 0)
        XCTAssertGreaterThan(empty.compressedSize, 0)
        XCTAssertEqual(try archive.contents(of: empty), [])
    }

    /// A deflated entry whose stream holds more than the directory claims must
    /// still be refused.
    func testDeflatedEntryProducingTooManyBytesIsRefused() throws {
        var builder = ZipBuilder()
        builder.add("small.txt", "hello", deflate: true)
        var archive = try ZipArchive(bytes: builder.build())
        // Rebuild by hand is overkill: patch the central directory's
        // uncompressed size down to 1 so the decode produces 5 of 1 bytes.
        var bytes = builder.build()
        // Find the central directory entry (signature 0x02014b50) and set the
        // uncompressed size field (offset +24) to 1.
        var offset = 0
        while offset + 4 <= bytes.count {
            let sig = UInt32(bytes[offset]) | UInt32(bytes[offset+1]) << 8
                | UInt32(bytes[offset+2]) << 16 | UInt32(bytes[offset+3]) << 24
            if sig == 0x0201_4b50 {
                bytes[offset+24] = 1
                bytes[offset+25] = 0
                bytes[offset+26] = 0
                bytes[offset+27] = 0
                break
            }
            offset += 1
        }
        archive = try ZipArchive(bytes: bytes)
        let entry = try XCTUnwrap(archive.entries.first)
        XCTAssertThrowsError(try archive.contents(of: entry)) { error in
            XCTAssertEqual(error as? ArchiveError, .corrupt("inflate produced 5 of 1 bytes"))
        }
    }

    /// The overrun guard must hold for declared sizes at or above the 64-byte
    /// scratch floor too: with a destination capacity of declared+1, a stream
    /// that inflates past the declared size fills the buffer and reports
    /// capacity bytes, which no longer equals the declared size. (Declared 100,
    /// stream holds 5000.)
    func testDeflatedEntryOverrunningALargeDeclaredSizeIsRefused() throws {
        var builder = ZipBuilder()
        builder.add("big.txt", String(repeating: "a", count: 5000), deflate: true)
        var bytes = builder.build()
        // Patch the central directory's uncompressed size (offset +24) to 100.
        var offset = 0
        while offset + 4 <= bytes.count {
            let sig = UInt32(bytes[offset]) | UInt32(bytes[offset+1]) << 8
                | UInt32(bytes[offset+2]) << 16 | UInt32(bytes[offset+3]) << 24
            if sig == 0x0201_4b50 {
                bytes[offset+24] = 100
                bytes[offset+25] = 0
                bytes[offset+26] = 0
                bytes[offset+27] = 0
                break
            }
            offset += 1
        }
        let archive = try ZipArchive(bytes: bytes)
        let entry = try XCTUnwrap(archive.entries.first)
        XCTAssertEqual(entry.uncompressedSize, 100)
        XCTAssertThrowsError(try archive.contents(of: entry)) { error in
            XCTAssertEqual(error as? ArchiveError, .corrupt("inflate produced 101 of 100 bytes"))
        }
    }

    func testNestedPathsAndDirectories() throws {
        var builder = ZipBuilder()
        builder.add("_locales/en/messages.json", "{}")
        builder.add("icons/", "")
        let archive = try ZipArchive(bytes: builder.build())

        XCTAssertEqual(archive.entries.map(\.path), ["_locales/en/messages.json", "icons"])
        XCTAssertEqual(archive.entries.map(\.isDirectory), [false, true])
    }

    /// A checksum mismatch means the bytes on disk are not the bytes that were
    /// archived. Silently extracting them would put corrupt code in the app.
    func testChecksumMismatchIsDetected() throws {
        var builder = ZipBuilder()
        builder.add("a.js", "console.log(1)", crcOverride: 0xDEAD_BEEF)
        let archive = try ZipArchive(bytes: builder.build())
        let entry = try XCTUnwrap(archive.entries.first)

        XCTAssertThrowsError(try archive.contents(of: entry)) { error in
            guard case ArchiveError.checksumMismatch(let path, _, _) = error else {
                return XCTFail("expected checksumMismatch, got \(error)")
            }
            XCTAssertEqual(path, "a.js")
        }
    }

    func testNotAnArchive() {
        XCTAssertThrowsError(try ZipArchive(bytes: Array("not a zip at all".utf8))) { error in
            XCTAssertEqual(error as? ArchiveError, .notAnArchive)
        }
    }

    // MARK: - Path safety

    /// Zip-slip. The old engine relied on `ditto` sanitising this and then walked
    /// the result; rejecting the name while reading the directory does not depend
    /// on a tool, and happens before anything is written.
    func testParentTraversalIsRejected() {
        var builder = ZipBuilder()
        builder.add("../../evil.sh", "rm -rf /")
        XCTAssertThrowsError(try ZipArchive(bytes: builder.build())) { error in
            XCTAssertEqual(error as? ArchiveError, .unsafePath("../../evil.sh"))
        }
    }

    func testAbsolutePathIsRejected() {
        var builder = ZipBuilder()
        builder.add("/etc/passwd", "x")
        XCTAssertThrowsError(try ZipArchive(bytes: builder.build())) { error in
            XCTAssertEqual(error as? ArchiveError, .unsafePath("/etc/passwd"))
        }
    }

    func testWindowsDriveLetterIsRejected() {
        var builder = ZipBuilder()
        builder.add(#"C:\Windows\system32\evil.dll"#, "x")
        XCTAssertThrowsError(try ZipArchive(bytes: builder.build())) { error in
            XCTAssertEqual(error as? ArchiveError, .unsafePath(#"C:\Windows\system32\evil.dll"#))
        }
    }

    /// A symlink whose target is inside the tree passes a naive location check
    /// yet still lets a later copy follow it out of the package.
    func testSymlinkIsRejected() throws {
        var builder = ZipBuilder()
        builder.addSymlink("link", target: "/etc/passwd")
        let archive = try ZipArchive(bytes: builder.build())
        XCTAssertThrowsError(try Archive.validate(archive.entries, limits: .standard)) { error in
            XCTAssertEqual(error as? ArchiveError, .symlink("link"))
        }
    }

    func testNormaliseAcceptsOrdinaryPaths() throws {
        XCTAssertEqual(try ZipArchive.normalise("./icons/16.png"), "icons/16.png")
        XCTAssertEqual(try ZipArchive.normalise("icons/"), "icons")
        XCTAssertEqual(try ZipArchive.normalise(#"icons\16.png"#), "icons/16.png")
    }

    // MARK: - Limits

    func testTooManyEntriesIsRejectedBeforeExtracting() throws {
        var builder = ZipBuilder()
        for index in 0..<3 { builder.add("f\(index).js", "x") }
        let archive = try ZipArchive(bytes: builder.build())

        XCTAssertThrowsError(
            try Archive.validate(archive.entries, limits: .init(maxEntries: 2, maxUncompressedBytes: 1_000))
        ) { error in
            XCTAssertEqual(error as? ArchiveError, .tooManyEntries(limit: 2, found: 3))
        }
    }

    func testTooLargeIsRejectedBeforeExtracting() throws {
        var builder = ZipBuilder()
        builder.add("big.js", String(repeating: "a", count: 100))
        let archive = try ZipArchive(bytes: builder.build())

        XCTAssertThrowsError(
            try Archive.validate(archive.entries, limits: .init(maxEntries: 10, maxUncompressedBytes: 50))
        ) { error in
            guard case ArchiveError.tooLarge(let limit, let found) = error else {
                return XCTFail("expected tooLarge, got \(error)")
            }
            XCTAssertEqual(limit, 50)
            XCTAssertEqual(found, 100)
        }
    }

    /// The limit is on the sum, not on any single entry: many small files are the
    /// shape a zip bomb actually takes.
    func testLimitIsOnTheTotalNotOneEntry() throws {
        var builder = ZipBuilder()
        for index in 0..<5 { builder.add("f\(index).js", String(repeating: "a", count: 30)) }
        let archive = try ZipArchive(bytes: builder.build())

        XCTAssertThrowsError(
            try Archive.validate(archive.entries, limits: .init(maxEntries: 100, maxUncompressedBytes: 100))
        ) { error in
            guard case ArchiveError.tooLarge = error else {
                return XCTFail("expected tooLarge, got \(error)")
            }
        }
    }

    // MARK: - CRX

    func testCrx3HeaderIsSkipped() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", "{}")
        let path = try write(ZipBuilder.crx3(builder.build()), as: "ext.crx")

        let archive = try Archive.inspect(at: path)
        XCTAssertEqual(archive.entries.map(\.path), ["manifest.json"])
    }

    func testCrx2HeaderIsSkipped() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", "{}")
        let path = try write(ZipBuilder.crx2(builder.build()), as: "ext.crx")

        let archive = try Archive.inspect(at: path)
        XCTAssertEqual(archive.entries.map(\.path), ["manifest.json"])
    }

    func testUnsupportedCrxVersion() throws {
        var bytes = Array("Cr24".utf8)
        bytes += [9, 0, 0, 0]
        bytes += [UInt8](repeating: 0, count: 32)
        let path = try write(bytes, as: "bad.crx")

        XCTAssertThrowsError(try Archive.inspect(at: path)) { error in
            XCTAssertEqual(error as? ArchiveError, .unsupportedCrxVersion(9))
        }
    }

    // MARK: - Extraction

    func testExtractWritesTheTree() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3}"#)
        builder.add("_locales/en/messages.json", "{}", deflate: true)
        let path = try write(builder.build(), as: "ext.zip")

        let destination = scratch.appendingPathComponent("out").path
        let entries = try Archive.extract(at: path, to: destination)

        XCTAssertEqual(entries.count, 2)
        let manifest = URL(fileURLWithPath: destination).appendingPathComponent("manifest.json")
        XCTAssertEqual(
            try String(contentsOf: manifest, encoding: .utf8),
            #"{"manifest_version":3}"#
        )
        let messages = URL(fileURLWithPath: destination)
            .appendingPathComponent("_locales/en/messages.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: messages.path))
    }

    /// A rejected archive must leave nothing behind: a half-extracted tree is
    /// worse than none, because the next stage would happily read it.
    func testRejectedArchiveWritesNothing() throws {
        var builder = ZipBuilder()
        builder.add("ok.js", "x")
        builder.add("../escape.js", "y")
        let path = try write(builder.build(), as: "evil.zip")

        let destination = scratch.appendingPathComponent("out").path
        XCTAssertThrowsError(try Archive.extract(at: path, to: destination))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination))
    }

    // MARK: - Directory input

    private func makeFolder(_ name: String, files: [String: String]) throws -> String {
        let fm = FileManager.default
        let source = scratch.appendingPathComponent(name, isDirectory: true)
        for (relative, contents) in files {
            let url = source.appendingPathComponent(relative)
            try fm.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
        return source.path
    }

    /// An unpacked extension folder — what the app stages for browser imports —
    /// extracts to the same tree a zip of it would.
    func testExtractDirectoryCopiesTheTree() throws {
        let source = try makeFolder("src", files: [
            "manifest.json": #"{"manifest_version":3}"#,
            "_locales/en/messages.json": "{}",
        ])

        let destination = scratch.appendingPathComponent("out").path
        let entries = try Archive.extract(at: source, to: destination)

        XCTAssertEqual(entries, [])
        let root = URL(fileURLWithPath: destination)
        XCTAssertEqual(
            try String(contentsOf: root.appendingPathComponent("manifest.json"), encoding: .utf8),
            #"{"manifest_version":3}"#
        )
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: root.appendingPathComponent("_locales/en/messages.json").path
        ))
    }

    func testExtractDirectoryEnforcesEntryLimitBeforeWriting() throws {
        let files = Dictionary(uniqueKeysWithValues: (0..<5).map { ("f\($0).js", "x") })
        let source = try makeFolder("src", files: files)

        let destination = scratch.appendingPathComponent("out").path
        XCTAssertThrowsError(
            try Archive.extract(
                at: source, to: destination,
                limits: .init(maxEntries: 3, maxUncompressedBytes: 1_000)
            )
        ) { error in
            guard case ArchiveError.tooManyEntries(let limit, let found) = error else {
                return XCTFail("expected tooManyEntries, got \(error)")
            }
            XCTAssertEqual(limit, 3)
            XCTAssertEqual(found, 4)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination))
    }

    /// A folder that cannot be listed is unreadable, not empty: the error must
    /// say "cannot read", not fall through to a missing-manifest verdict.
    func testExtractDirectoryUnreadableFolderIsCorruptNotEmpty() throws {
        let source = try makeFolder("src", files: ["manifest.json": "{}"])
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: source)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: source) }

        let destination = scratch.appendingPathComponent("out").path
        XCTAssertThrowsError(try Archive.extract(at: source, to: destination)) { error in
            guard case ArchiveError.corrupt(let message) = error else {
                return XCTFail("expected corrupt, got \(error)")
            }
            XCTAssertTrue(message.contains("cannot read"), message)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination))
    }

    func testExtractDirectoryEnforcesSizeLimitBeforeWriting() throws {
        let files = Dictionary(uniqueKeysWithValues: (0..<5).map { ("f\($0).js", "x") })
        let source = try makeFolder("src", files: files)

        let destination = scratch.appendingPathComponent("out").path
        XCTAssertThrowsError(
            try Archive.extract(
                at: source, to: destination,
                limits: .init(maxEntries: 100, maxUncompressedBytes: 3)
            )
        ) { error in
            guard case ArchiveError.tooLarge(let limit, let found) = error else {
                return XCTFail("expected tooLarge, got \(error)")
            }
            XCTAssertEqual(limit, 3)
            XCTAssertEqual(found, 4)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination))
    }

    /// The limits are counted as the walk goes, so a folder over the limit is
    /// refused at the limit instead of after listing the whole tree — and a
    /// subfolder that cannot be listed later in that tree never replaces the real
    /// reason with "cannot read". Only the root's own entries can decide this, so
    /// the listing order does not matter.
    func testExtractDirectoryDecidesTheLimitBeforeItVisitsASubfolder() throws {
        let files = Dictionary(uniqueKeysWithValues: (0..<5).map { ("f\($0).js", "x") })
        let source = try makeFolder("src", files: files)
        let fm = FileManager.default
        let unreadable = URL(fileURLWithPath: source).appendingPathComponent("sub")
        try fm.createDirectory(at: unreadable, withIntermediateDirectories: true)
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unreadable.path)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: unreadable.path)
        }

        let destination = scratch.appendingPathComponent("out").path
        XCTAssertThrowsError(
            try Archive.extract(
                at: source, to: destination,
                limits: .init(maxEntries: 3, maxUncompressedBytes: 1_000)
            )
        ) { error in
            guard case ArchiveError.tooManyEntries = error else {
                return XCTFail("expected tooManyEntries, got \(error)")
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination))
    }

    /// A FIFO in a folder input must not block the copy on `Data(contentsOf:)`:
    /// the read-time check refuses non-regular files instead of reading them.
    func testExtractDirectoryRefusesANonRegularFile() throws {
        let source = try makeFolder("fifo-src", files: ["manifest.json": "{}"])
        let fifo = URL(fileURLWithPath: source).appendingPathComponent("pipe")
        XCTAssertEqual(mkfifo(fifo.path, 0o600), 0)
        defer { unlink(fifo.path) }

        let destination = scratch.appendingPathComponent("fifo-out").path
        XCTAssertThrowsError(try Archive.extract(at: source, to: destination)) { error in
            XCTAssertEqual(error as? ArchiveError, .corrupt("not a regular file: pipe"))
        }
    }
}
