import XCTest
@testable import Vibeduck

/// LevelDBReader against stores built at test time from the on-disk format.
/// Covers the write-ahead log alone, a table alone, both together, the MANIFEST
/// rules for which files are live (including a copy taken mid-compaction), and
/// the damage cases that must be dropped or reported rather than crash.
final class LevelDBReaderTests: XCTestCase {
    private typealias Writer = LevelDBFixtureWriter

    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("leveldb-reader-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes the named files into a fresh store directory and returns it.
    private func makeStore(_ files: [String: [UInt8]]) throws -> URL {
        let dir = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (name, bytes) in files {
            try Data(bytes).write(to: dir.appendingPathComponent(name))
        }
        return dir
    }

    private func strings(_ entries: [Data: Data]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: entries.map {
            (String(decoding: $0.key, as: UTF8.self), String(decoding: $0.value, as: UTF8.self))
        })
    }

    private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    // MARK: - The fixture writer itself

    func testFixtureChecksumMatchesTheStandardCRC32CCheckValue() {
        XCTAssertEqual(Writer.crc32c(bytes("123456789")), 0xE306_9283)
    }

    // MARK: - Write-ahead log

    func testLogOnlyStoreKeepsTheNewestWriteOfEachKey() throws {
        let log = Writer.logFile(records: [
            Writer.writeBatch(sequence: 1, [.put("a", "1"), .put("b", "2")]),
            Writer.writeBatch(sequence: 3, [.delete("a"), .put("c", "3")]),
        ])
        // LOCK and LOG files sit beside the log and must not be read as data.
        let dir = try makeStore(["000003.log": log, "LOCK": [], "LOG": bytes("chatter")])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["b": "2", "c": "3"])
    }

    func testValueLargerThanABlockIsReassembledFromFragments() throws {
        let value = (0..<70_000).map { UInt8($0 % 251) }
        let log = Writer.logFile(records: [Writer.writeBatch(sequence: 1, [.put("big", bytes: value)])])
        let dir = try makeStore(["000003.log": log])

        let entries = try LevelDBReader.entries(in: dir)
        XCTAssertEqual(entries[Data("big".utf8)], Data(value))
    }

    func testCorruptBlockIsDroppedWithoutDamagingTheNextBlock() throws {
        let first = Writer.logFile(records: [Writer.writeBatch(sequence: 1, [.put("a", "1")])])
        var second = Writer.logFile(records: [Writer.writeBatch(sequence: 2, [.put("b", "2")])])
        second[0] ^= 0xff  // break the first fragment's checksum
        let padding = [UInt8](repeating: 0, count: Writer.blockSize - first.count)
        let dir = try makeStore(["000003.log": first + padding + second])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["a": "1"])
    }

    func testTornFinalRecordIsIgnoredAndEarlierRecordsSurvive() throws {
        var log = Writer.logFile(records: [
            Writer.writeBatch(sequence: 1, [.put("a", "1")]),
            Writer.writeBatch(sequence: 2, [.put("b", "2")]),
        ])
        log.removeLast(3)  // the copy caught the second write mid-append
        let dir = try makeStore(["000003.log": log])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["a": "1"])
    }

    // MARK: - Tables

    func testTableOnlyStoreReadsLiveEntriesAndSkipsDeletions() throws {
        let table = Writer.table([
            (2, .put("a", "old")),
            (1, .put("a", "older")),
            (4, .put("b", "2")),
            (5, .delete("gone")),
            (3, .put("gone", "x")),
        ])
        let dir = try makeStore(["000005.ldb": table])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["a": "old", "b": "2"])
    }

    func testLogWritesOverTheTableWhenTheyAreNewer() throws {
        let table = Writer.table([(2, .put("a", "table"))])
        let log = Writer.logFile(records: [Writer.writeBatch(sequence: 9, [.put("a", "log")])])
        let dir = try makeStore(["000005.ldb": table, "000006.log": log])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["a": "log"])
    }

    func testTableWinsWhenItHoldsTheNewerSequence() throws {
        let table = Writer.table([(10, .put("a", "table"))])
        let log = Writer.logFile(records: [Writer.writeBatch(sequence: 4, [.put("a", "log")])])
        let dir = try makeStore(["000005.ldb": table, "000006.log": log])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["a": "table"])
    }

    // MARK: - MANIFEST rules for live files

    func testManifestIgnoresATableItNoLongerLists() throws {
        // 000005 was compacted into 000007 but not yet deleted. Its deletion
        // marker is gone, so reading it would bring back "ghost".
        let obsolete = Writer.table([(1, .put("ghost", "stale"))])
        let live = Writer.table([(2, .put("keep", "yes"))])
        let manifest = Writer.manifest(logNumber: 8,
                                       added: [(number: 7, smallest: "keep", largest: "keep")])
        let dir = try makeStore([
            "000005.ldb": obsolete,
            "000007.ldb": live,
            "MANIFEST-000009": manifest,
            "CURRENT": bytes("MANIFEST-000009\n"),
        ])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["keep": "yes"])
    }

    func testManifestDropsLogsOlderThanItsLogNumber() throws {
        let stale = Writer.logFile(records: [Writer.writeBatch(sequence: 1, [.put("stale", "1")])])
        let fresh = Writer.logFile(records: [Writer.writeBatch(sequence: 5, [.put("fresh", "2")])])
        let dir = try makeStore([
            "000003.log": stale,
            "000004.log": fresh,
            "MANIFEST-000005": Writer.manifest(logNumber: 4),
            "CURRENT": bytes("MANIFEST-000005\n"),
        ])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["fresh": "2"])
    }

    func testCopyTakenMidCompactionReadsEverythingThatIsPresent() throws {
        // The manifest lists table 5 and table 6, but 5 was already removed when
        // the copy was made. The reader falls back to every file present.
        let table = Writer.table([(9, .put("a", "new"))])
        let log = Writer.logFile(records: [
            Writer.writeBatch(sequence: 3, [.put("a", "old"), .put("b", "kept")]),
        ])
        let dir = try makeStore([
            "000006.ldb": table,
            "000004.log": log,
            "MANIFEST-000007": Writer.manifest(logNumber: 4,
                                               added: [(number: 5, smallest: "a", largest: "a"),
                                                       (number: 6, smallest: "a", largest: "a")]),
            "CURRENT": bytes("MANIFEST-000007\n"),
        ])

        XCTAssertEqual(strings(try LevelDBReader.entries(in: dir)), ["a": "new", "b": "kept"])
    }

    // MARK: - Empty and damaged stores

    func testStoreWithOnlyBookkeepingFilesIsEmpty() throws {
        let dir = try makeStore(["LOCK": [], "LOG": bytes("open")])
        XCTAssertEqual(try LevelDBReader.entries(in: dir), [:])
    }

    func testMissingDirectoryIsReportedAsUnreadable() {
        let missing = root.appendingPathComponent("no-such-store", isDirectory: true)
        XCTAssertThrowsError(try LevelDBReader.entries(in: missing)) { error in
            guard case LevelDBReader.ReadError.unreadable? = error as? LevelDBReader.ReadError else {
                return XCTFail("expected unreadable, got \(error)")
            }
        }
    }

    func testTableWithAWrongMagicNumberIsReportedAsDamaged() throws {
        var table = Writer.table([(1, .put("a", "1"))])
        table[table.count - 1] ^= 0xff
        let dir = try makeStore(["000005.ldb": table])

        XCTAssertThrowsError(try LevelDBReader.entries(in: dir)) { error in
            guard case LevelDBReader.ReadError.corrupt(let file, _)? = error as? LevelDBReader.ReadError else {
                return XCTFail("expected corrupt, got \(error)")
            }
            XCTAssertEqual(file, "000005.ldb")
        }
    }

    func testTableBlockWithAChecksumMismatchIsReportedAsDamaged() throws {
        var table = Writer.table([(1, .put("a", "1"))])
        table[0] ^= 0x01  // inside the data block, so its CRC no longer matches
        let dir = try makeStore(["000005.ldb": table])

        XCTAssertThrowsError(try LevelDBReader.entries(in: dir)) { error in
            guard case LevelDBReader.ReadError.corrupt? = error as? LevelDBReader.ReadError else {
                return XCTFail("expected corrupt, got \(error)")
            }
        }
    }

    func testTableShorterThanItsFooterIsReportedAsDamaged() throws {
        let dir = try makeStore(["000005.ldb": [UInt8](repeating: 0, count: 10)])
        XCTAssertThrowsError(try LevelDBReader.entries(in: dir)) { error in
            guard case LevelDBReader.ReadError.corrupt? = error as? LevelDBReader.ReadError else {
                return XCTFail("expected corrupt, got \(error)")
            }
        }
    }
}
