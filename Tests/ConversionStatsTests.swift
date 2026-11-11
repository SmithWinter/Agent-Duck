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
                                                     macOS: "26.1",
                                                     log: ""))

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
                                    appVersion: "2.0.6-beta", macOS: "26.1", log: "")

        XCTAssertTrue(body.contains("```json\n{\"a\":1}\n```"), body)
        XCTAssertTrue(body.contains("It stopped at signing."), body)
        XCTAssertTrue(body.contains("Agent Duck 2.0.6-beta on macOS 26.1"), body)
    }

    func testEmptyReportKeepsThePromptComment() {
        let body = StatsReport.body(whatHappened: "   ", stats: "[]",
                                    appVersion: "2.0.6-beta", macOS: "26.1", log: "")

        XCTAssertTrue(body.contains("<!-- What were you doing when it went wrong? -->"), body)
    }

    /// The log is what a failure is actually diagnosed from, so it has to reach the
    /// body the user submits, in a block of its own after the stats.
    func testBodyCarriesTheLog() throws {
        let body = try XCTUnwrap(query(try XCTUnwrap(issueURL([ok()], log: "engine exited with 1")))["body"])

        XCTAssertTrue(body.contains("### Log"), body)
        XCTAssertTrue(body.contains("engine exited with 1"), body)
        XCTAssertTrue(body.contains("```json"), body)
    }

    /// A run that failed before it wrote a line leaves no log, and an empty code
    /// block is something the user would have to delete before submitting.
    func testBodyHasNoLogSectionWithoutALog() {
        let body = StatsReport.body(whatHappened: "It stopped at signing.", stats: "[]",
                                    appVersion: "2.0.6-beta", macOS: "26.1", log: "")

        XCTAssertFalse(body.contains("### Log"), body)
    }

    /// The log is capped at 200 lines, and one line can still be long. The link has
    /// to fit anyway, or the browser refuses it and the report is lost.
    func testLongLogStillFitsTheLink() throws {
        let log = (0..<200).map { _ in String(repeating: "a long log line with a path in it ", count: 4) }
            .joined(separator: "\n")
        let url = try XCTUnwrap(issueURL([ok()], log: log))

        XCTAssertLessThanOrEqual(url.absoluteString.count, StatsReport.urlLimit)
        XCTAssertTrue(try XCTUnwrap(query(url)["body"]).contains("### Log"))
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

    private func issueURL(_ entries: [ConversionStat],
                          whatHappened: String = "",
                          log: String = "") -> URL? {
        StatsReport.issueURL(entries: entries, title: "Conversion problem",
                             whatHappened: whatHappened, appVersion: "2.0.6-beta", macOS: "26.1",
                             log: log)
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

    /// The same entry with another outcome, so a test only states what it is about.
    private func makeStat(outcome: ConversionStat.Outcome,
                          failureKind: String? = nil) -> ConversionStat {
        var stat = ok()
        stat.outcome = outcome
        stat.failureKind = failureKind
        return stat
    }
}
