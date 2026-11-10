import XCTest
@testable import Vibeduck

/// Covers the stats file and the issue form built from it: the round trip, the
/// rolling window, the payload, the link's shape and its length guard, and the
/// failure paths. Every test works in its own temporary folder, so the user's data
/// is never touched.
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

    // MARK: - The issue form

    func testIssueURLPointsAtThePublicRepository() throws {
        let url = try XCTUnwrap(issueURL([ok()]))

        XCTAssertEqual(url.host, "github.com")
        XCTAssertEqual(url.path, "/SmithWinter/Vibeduck-releases/issues/new")
    }

    func testIssueURLCarriesTheStatsAndTheTitle() throws {
        let url = try XCTUnwrap(issueURL([ok()]))
        let query = self.query(url)

        XCTAssertEqual(query["title"], "Conversion problem")
        let body = try XCTUnwrap(query["body"])
        XCTAssertTrue(body.contains("eifflpmocdbdmepbjaopkkhbfmdgijcc"), body)
        XCTAssertTrue(body.contains("```json"), body)
    }

    func testIssueURLKeepsTheNewestEntries() throws {
        let many = (0..<25).map { index -> ConversionStat in
            var stat = ok()
            stat.chromeId = "id-\(index)"
            return stat
        }

        let body = try XCTUnwrap(query(try XCTUnwrap(issueURL(many)))["body"])

        XCTAssertTrue(body.contains("id-24\""), "the newest entry must be there")
        XCTAssertFalse(body.contains("id-0\""), "the oldest entry must not be there")
        // The length guard may trim further, so the count is a ceiling, not a promise.
        let kept = (0..<25).filter { body.contains("id-\($0)\"") }.count
        XCTAssertLessThanOrEqual(kept, StatsReport.entryLimit)
        XCTAssertGreaterThan(kept, 0)
    }

    func testIssueURLDropsEntriesUntilTheLinkFits() throws {
        let long = String(repeating: "a", count: 2000)
        let entries = (0..<10).map { index -> ConversionStat in
            var stat = ok()
            stat.chromeId = "\(index)-\(long)"
            return stat
        }

        let url = try XCTUnwrap(issueURL(entries))

        XCTAssertLessThanOrEqual(url.absoluteString.count, StatsReport.urlLimit)
        XCTAssertTrue(try XCTUnwrap(query(url)["body"]).contains("9-"), "the newest entry must survive the trim")
    }

    /// A pasted log can be longer than the whole budget on its own. The link must
    /// still fit, and the stats must survive it — they are worth more than the tail
    /// of a log the user can attach afterwards.
    func testIssueURLCapsTheWrittenTextSoTheStatsSurvive() throws {
        let pasted = String(repeating: "log line with a path in it\n", count: 400)
        let url = try XCTUnwrap(issueURL([ok()], whatHappened: pasted))

        XCTAssertLessThanOrEqual(url.absoluteString.count, StatsReport.urlLimit)
        XCTAssertTrue(try XCTUnwrap(query(url)["body"]).contains("eifflpmocdbdmepbjaopkkhbfmdgijcc"))
    }

    /// A title is user text too, and GitHub refuses one past 256 characters.
    func testIssueURLCapsTheTitle() throws {
        let url = try XCTUnwrap(StatsReport.issueURL(entries: [ok()],
                                                     title: String(repeating: "t", count: 5000),
                                                     whatHappened: "",
                                                     appVersion: "2.0.6-beta",
                                                     macOS: "26.1"))

        XCTAssertLessThanOrEqual(url.absoluteString.count, StatsReport.urlLimit)
        XCTAssertEqual(try XCTUnwrap(query(url)["title"]).count, StatsReport.titleLimit)
    }

    /// The form's preview and the issue body must be the same bytes, or the preview
    /// promises entries the link does not carry.
    func testPreviewBlockIsTheBlockTheBodyCarries() throws {
        let entries = (0..<3).map { _ in ok() }
        let body = try XCTUnwrap(query(try XCTUnwrap(issueURL(entries)))["body"])

        XCTAssertTrue(body.contains(StatsReport.statsBlock(entries)), body)
    }

    /// Ten full entries have to fit, or the preview shows a count the link cannot
    /// carry.
    func testTenEntriesFitTheLink() throws {
        let entries = (0..<StatsReport.entryLimit).map { _ in ok() }
        let url = try XCTUnwrap(issueURL(entries))
        let body = try XCTUnwrap(query(url)["body"])

        XCTAssertLessThanOrEqual(url.absoluteString.count, StatsReport.urlLimit)
        XCTAssertEqual(body.components(separatedBy: "eifflpmocdbdmepbjaopkkhbfmdgijcc").count - 1,
                       StatsReport.entryLimit)
    }

    func testEmptyHistoryStillProducesAForm() throws {
        let body = try XCTUnwrap(query(try XCTUnwrap(issueURL([])))["body"])

        XCTAssertTrue(body.contains("```json"), body)
    }

    func testBodyPutsTheStatsInAFencedBlock() {
        let body = StatsReport.body(whatHappened: "It stopped at signing.", stats: #"{"a":1}"#,
                                    appVersion: "2.0.6-beta", macOS: "26.1")

        XCTAssertTrue(body.contains("```json\n{\"a\":1}\n```"), body)
        XCTAssertTrue(body.contains("It stopped at signing."), body)
        XCTAssertTrue(body.contains("Agent Duck 2.0.6-beta on macOS 26.1"), body)
    }

    func testEmptyReportKeepsThePromptComment() {
        let body = StatsReport.body(whatHappened: "   ", stats: "[]",
                                    appVersion: "2.0.6-beta", macOS: "26.1")

        XCTAssertTrue(body.contains("<!-- What were you doing when it went wrong? -->"), body)
    }

    func testIssueURLCarriesWhatTheUserWrote() throws {
        let url = try XCTUnwrap(issueURL([ok()], whatHappened: "It stopped at signing."))
        let body = try XCTUnwrap(query(url)["body"])

        XCTAssertTrue(body.contains("It stopped at signing."), body)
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

    private func issueURL(_ entries: [ConversionStat], whatHappened: String = "") -> URL? {
        StatsReport.issueURL(entries: entries, title: "Conversion problem",
                             whatHappened: whatHappened, appVersion: "2.0.6-beta", macOS: "26.1")
    }

    private func query(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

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
