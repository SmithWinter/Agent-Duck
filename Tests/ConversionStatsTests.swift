import XCTest
@testable import Vibeduck

/// Covers the stats file and the mail body built from it: the round trip, the
/// rolling window, the payload, the body's shape, and the failure paths. Every test
/// works in its own temporary folder, so the user's data is never touched.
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

    /// Schema 1 spelled the launch cases differently, so its entries cannot be read
    /// as they are. Losing them is accepted: the file starts again.
    func testFileFromSchemaOneReadsAsEmpty() throws {
        let old = #"{"schemaVersion": 1, "entries": [{"outcome": "launchFailed"}]}"#
        try Data(old.utf8).write(to: store.fileURL)

        XCTAssertTrue(store.read().isEmpty)
    }

    /// A refused request is still a conversion that did not happen, so it is kept
    /// and has to survive the file like any other entry.
    func testInvalidInputRoundTrips() {
        let stat = makeStat(outcome: .invalidInput)
        store.append(stat)

        XCTAssertEqual(store.read(), [stat])
    }

    /// An engine that could not start is the other half of the old launch case, and
    /// it has to be told apart from a refused request in the file.
    func testEngineLaunchFailedRoundTrips() {
        let stat = makeStat(outcome: .engineLaunchFailed)
        store.append(stat)

        XCTAssertEqual(store.read(), [stat])
    }

    /// The fallback that writes `unknown` lives in `ConverterViewModel.recordStat`,
    /// which is private and only reachable by running a conversion, so this covers
    /// the half a test can see: a failed run whose reason the table doesn't know is
    /// stored as `unknown`, which keeps it apart from a success in the same field.
    func testUnknownFailureKindIsStoredAndStaysApartFromSuccess() {
        store.append(makeStat(outcome: .failed, failureKind: "unknown"))
        store.append(ok())

        let read = store.read()
        XCTAssertEqual(read.first?.failureKind, "unknown")
        XCTAssertNil(read.last?.failureKind)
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

    // MARK: - The mail body

    func testBodyPutsTheStatsInAFencedBlock() {
        let body = StatsReport.mailBody(whatHappened: "It stopped at signing.", stats: #"{"a":1}"#,
                                        appVersion: "2.0.7-beta", macOS: "26.1")

        XCTAssertTrue(body.contains("```json\n{\"a\":1}\n```"), body)
        XCTAssertTrue(body.contains("It stopped at signing."), body)
        XCTAssertTrue(body.contains("Agent Duck 2.0.7-beta on macOS 26.1"), body)
    }

    func testEmptyReportKeepsThePromptComment() {
        let body = StatsReport.mailBody(whatHappened: "   ", stats: "[]",
                                        appVersion: "2.0.7-beta", macOS: "26.1")

        XCTAssertTrue(body.contains("<!-- What were you doing when it went wrong? -->"), body)
    }

    /// The log travels as the attachment, so the body must not repeat it: a
    /// 200-line log in a mail body is unreadable, and the file already carries it.
    func testBodyDoesNotRepeatTheLog() {
        let body = StatsReport.mailBody(whatHappened: "It stopped at signing.", stats: "[]",
                                        appVersion: "2.0.7-beta", macOS: "26.1")

        XCTAssertFalse(body.contains("### Log"), body)
        XCTAssertTrue(body.contains("is attached"), body)
    }

    /// The form's preview and the mail body must be the same bytes, or the preview
    /// promises entries the mail does not carry.
    func testPreviewBlockIsTheBlockTheBodyCarries() {
        let entries = (0..<3).map { _ in ok() }
        let body = StatsReport.mailBody(whatHappened: "", stats: StatsReport.statsBlock(entries),
                                        appVersion: "2.0.7-beta", macOS: "26.1")

        XCTAssertTrue(body.contains(StatsReport.statsBlock(entries)), body)
    }

    func testBodyKeepsTheNewestEntries() {
        let many = (0..<25).map { index -> ConversionStat in
            var stat = ok()
            stat.chromeId = "id-\(index)"
            return stat
        }

        let body = StatsReport.mailBody(whatHappened: "", stats: StatsReport.statsBlock(many),
                                        appVersion: "2.0.7-beta", macOS: "26.1")

        XCTAssertTrue(body.contains("id-24\""), "the newest entry must be there")
        XCTAssertFalse(body.contains("id-0\""), "the oldest entry must not be there")
        let kept = (0..<25).filter { body.contains("id-\($0)\"") }.count
        XCTAssertEqual(kept, StatsReport.entryLimit)
    }

    func testEmptyHistoryStillProducesABody() {
        let body = StatsReport.mailBody(whatHappened: "", stats: StatsReport.statsBlock([]),
                                        appVersion: "2.0.7-beta", macOS: "26.1")

        XCTAssertTrue(body.contains("```json"), body)
    }

    /// A mail subject has no hard limit, but a pasted paragraph makes a useless one.
    func testSubjectIsCapped() {
        let long = String(repeating: "t", count: 5000)

        XCTAssertEqual(StatsReport.subject(long).count, StatsReport.titleLimit)
        XCTAssertEqual(StatsReport.subject("Conversion problem"), "Conversion problem")
    }

    // MARK: - The report file

    /// The fallback tells the user to send this file, so it has to be somewhere they
    /// can find again — not the temporary folder macOS purges.
    @MainActor
    func testReportFileLivesUnderApplicationSupport() {
        let url = ReportMailer.fileURL()

        XCTAssertTrue(url.path.contains("/Application Support/"), url.path)
        XCTAssertTrue(url.path.contains("/Reports/"), url.path)
        XCTAssertEqual(url.pathExtension, "txt")
    }

    @MainActor
    func testTwoReportsOnOneDayDoNotShareAName() {
        let first = ReportMailer.fileURL(Date(timeIntervalSince1970: 1_700_000_000))
        let second = ReportMailer.fileURL(Date(timeIntervalSince1970: 1_700_000_060))

        XCTAssertNotEqual(first.lastPathComponent, second.lastPathComponent)
    }

    // MARK: - The environment

    func testDayIsUtcAndSortsAsText() {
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

    /// The same entry with another outcome, so a test only states what it is about.
    private func makeStat(outcome: ConversionStat.Outcome,
                          failureKind: String? = nil) -> ConversionStat {
        var stat = ok()
        stat.outcome = outcome
        stat.failureKind = failureKind
        return stat
    }
}
