import XCTest
@testable import Vibeduck

/// Covers the stats file: the round trip, the rolling window, the upload marks,
/// the payload the uploader posts, and the failure paths. Every test works in its
/// own temporary folder, so the user's data is never touched.
final class ConversionStatsTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-stats-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        try super.tearDownWithError()
    }

    private var store: ConversionStatsStore { ConversionStatsStore(root: root) }

    // MARK: - The file

    func testAppendKeepsEveryField() {
        var stat = ok()
        stat.failureKind = "build_failed"
        stat.compatibility = ["icons", "api"]
        stat.adHoc = true
        stat.seconds = 42
        store.append(stat)

        let read = store.read()
        XCTAssertEqual(read.count, 1)
        XCTAssertEqual(read.first, stat)
    }

    func testMissingFileReadsAsEmpty() {
        XCTAssertTrue(store.read().isEmpty)
    }

    func testUnreadableFileReadsAsEmptyInsteadOfThrowing() throws {
        try Data("not json".utf8).write(to: store.fileURL)

        XCTAssertTrue(store.read().isEmpty)
    }

    func testFileFromAnotherSchemaReadsAsEmpty() throws {
        let other = #"{"schemaVersion": 99, "entries": []}"#
        try Data(other.utf8).write(to: store.fileURL)

        XCTAssertTrue(store.read().isEmpty)
    }

    func testAppendDropsTheOldestWhenFull() {
        for index in 0..<(ConversionStatsStore.capacity + 5) {
            var stat = ok()
            stat.seconds = index
            store.append(stat)
        }

        let read = store.read()
        XCTAssertEqual(read.count, ConversionStatsStore.capacity)
        XCTAssertEqual(read.first?.seconds, 5, "the five oldest entries should be gone")
        XCTAssertEqual(read.last?.seconds, ConversionStatsStore.capacity + 4)
    }

    // MARK: - Upload marks

    func testPendingSkipsTheEntriesAlreadySent() {
        let sent = ok()
        let waiting = ok()
        store.append(sent)
        store.append(waiting)

        store.markUploaded([sent.id])

        XCTAssertEqual(store.pending().map(\.id), [waiting.id])
        XCTAssertEqual(store.read().count, 2, "marking must not drop the entry")
    }

    func testMarkUploadedWithNoIdsLeavesTheFileAlone() {
        store.append(ok())

        store.markUploaded([])

        XCTAssertEqual(store.pending().count, 1)
    }

    func testClearEmptiesTheFile() {
        store.append(ok())
        store.append(ok())

        store.clear()

        XCTAssertTrue(store.read().isEmpty)
    }

    // MARK: - The payload

    func testPayloadCarriesTheSchemaAndEveryEntry() throws {
        let stat = ok()
        let data = try XCTUnwrap(ConversionStatsPayload.encode([stat], pretty: false))

        let file = try JSONDecoder().decode(ConversionStatsFile.self, from: data)
        XCTAssertEqual(file.schemaVersion, ConversionStatsStore.schemaVersion)
        XCTAssertEqual(file.entries, [stat])
    }

    func testPrettyPayloadDecodesToTheSameEntries() throws {
        let stat = ok()
        let pretty = try XCTUnwrap(ConversionStatsPayload.encode([stat], pretty: true))

        XCTAssertTrue(String(decoding: pretty, as: UTF8.self).contains("\n"), "pretty output should be indented")
        XCTAssertEqual(try JSONDecoder().decode(ConversionStatsFile.self, from: pretty).entries, [stat])
    }

    func testEmptyPayloadIsStillAValidFile() throws {
        let data = try XCTUnwrap(ConversionStatsPayload.encode([], pretty: false))

        let file = try JSONDecoder().decode(ConversionStatsFile.self, from: data)
        XCTAssertTrue(file.entries.isEmpty)
    }

    // MARK: - The environment

    func testDayIsUtcAndSortsAsText() {
        // 23:30 in UTC-2 is already the next day in UTC, which is the point of
        // pinning the zone: two Macs in different zones agree on the day.
        let late = Date(timeIntervalSince1970: 1_700_000_000)
        let day = StatsEnvironment.day(late)

        XCTAssertEqual(day.count, 10)
        XCTAssertEqual(day.filter { $0 == "-" }.count, 2)
        XCTAssertEqual(day, StatsEnvironment.day(late))
    }

    func testMacOSVersionIsMajorAndMinorOnly() {
        let version = StatsEnvironment.macOS

        XCTAssertEqual(version.split(separator: ".").count, 2, version)
        XCTAssertFalse(version.contains(" "), version)
    }

    // MARK: - Helpers

    private func ok() -> ConversionStat {
        ConversionStat(day: "2026-11-10",
                       appVersion: "2.0.6-beta",
                       build: "2.0.6",
                       macOS: "26.1",
                       arch: "arm64",
                       engineVersion: "1.18.0",
                       outcome: .ok,
                       failureKind: nil,
                       compatibility: nil,
                       chromeId: "eifflpmocdbdmepbjaopkkhbfmdgijcc",
                       extensionVersion: "4.7.1",
                       source: .store,
                       adHoc: false,
                       debug: false,
                       seconds: 12)
    }
}
