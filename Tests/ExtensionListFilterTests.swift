import XCTest
@testable import Vibeduck

/// Covers the pure search and health filter behind both extension lists: the
/// query matches the name or the app name, case and diacritics are ignored, the
/// "needs attention" switch keeps only flagged records, and the input order is
/// preserved because sorting belongs to the caller.
final class ExtensionListFilterTests: XCTestCase {
    func testEmptyQueryKeepsEveryRecordInOrder() {
        let records = [record("Dark Reader"), record("uBlock Origin"), record("Tampermonkey")]

        let kept = ExtensionListFilter.apply(records, query: "", onlyProblems: false, issues: [:])

        XCTAssertEqual(kept.map(\.id), records.map(\.id))
    }

    func testQueryMatchesNameIgnoringCase() {
        let records = [record("Dark Reader"), record("uBlock Origin")]

        let kept = ExtensionListFilter.apply(records, query: "dark", onlyProblems: false, issues: [:])

        XCTAssertEqual(kept.map(\.name), ["Dark Reader"])
    }

    func testQueryMatchesResolvedAppName() {
        var renamed = record("Dark Reader")
        renamed.appName = "Dark Reader for Safari"
        let records = [renamed, record("uBlock Origin")]

        let kept = ExtensionListFilter.apply(records, query: "for safari", onlyProblems: false, issues: [:])

        XCTAssertEqual(kept.map(\.id), [renamed.id])
    }

    func testQueryIgnoresDiacriticsBothWays() {
        let accented = record("Đọc Báo")
        let plain = record("doc tools")

        let fromAccented = ExtensionListFilter.apply([accented], query: "doc", onlyProblems: false, issues: [:])
        let fromPlain = ExtensionListFilter.apply([plain], query: "Đọc", onlyProblems: false, issues: [:])

        XCTAssertEqual(fromAccented.map(\.id), [accented.id])
        XCTAssertEqual(fromPlain.map(\.id), [plain.id])
    }

    func testOnlyProblemsKeepsFlaggedRecords() {
        let healthy = record("Dark Reader")
        let broken = record("uBlock Origin")
        let records = [healthy, broken]

        let kept = ExtensionListFilter.apply(records, query: "", onlyProblems: true,
                                             issues: [broken.id: .missingSandbox])

        XCTAssertEqual(kept.map(\.id), [broken.id])
    }

    func testQueryAndOnlyProblemsIntersect() {
        let flaggedMatch = record("Dark Reader")
        let flaggedOther = record("uBlock Origin")
        let healthyMatch = record("Dark Mode Toggle")
        let records = [flaggedMatch, flaggedOther, healthyMatch]

        let kept = ExtensionListFilter.apply(records, query: "dark", onlyProblems: true,
                                             issues: [flaggedMatch.id: .adHoc,
                                                      flaggedOther.id: .unsigned])

        XCTAssertEqual(kept.map(\.id), [flaggedMatch.id])
    }

    func testNoMatchGivesAnEmptyList() {
        let records = [record("Dark Reader"), record("uBlock Origin")]

        let kept = ExtensionListFilter.apply(records, query: "nothing like this", onlyProblems: false, issues: [:])

        XCTAssertTrue(kept.isEmpty)
    }

    /// `matches` is the same folding `apply` uses, for lists that are not
    /// records (the native extension hosts): an empty query matches everything,
    /// case and diacritics are ignored, and a non-match answers false.
    func testMatchesFoldsLikeApply() {
        XCTAssertTrue(ExtensionListFilter.matches("Đọc Báo", query: ""))
        XCTAssertTrue(ExtensionListFilter.matches("Đọc Báo", query: "  doc  "))
        XCTAssertTrue(ExtensionListFilter.matches("TwoFactor", query: "twofactor"))
        XCTAssertFalse(ExtensionListFilter.matches("TwoFactor", query: "one"))
    }

    /// The native hosts narrow with the same search the converted rows take, and
    /// the "needs attention" toggle drops them all: nothing about a native
    /// extension is this app's to fix, so a list of what needs attention must not
    /// list one — and the two halves of the list must not disagree about a query.
    func testNativeHostsNarrowWithTheSameSearchAsConvertedRows() {
        let hosts = [native("OneTab"), native("TwoFactor")]

        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "", onlyProblems: false).map(\.name),
                       ["OneTab", "TwoFactor"])
        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "  factor ", onlyProblems: false).map(\.name),
                       ["TwoFactor"])
        XCTAssertTrue(ExtensionListFilter.native(hosts, query: "nothing like this", onlyProblems: false).isEmpty)
        XCTAssertTrue(ExtensionListFilter.native(hosts, query: "", onlyProblems: true).isEmpty)
        XCTAssertTrue(ExtensionListFilter.native(hosts, query: "TwoFactor", onlyProblems: true).isEmpty)
    }

    private func native(_ name: String) -> NativeExtensionEntry {
        NativeExtensionEntry(ExtensionRecovery.Found(
            name: name, appName: name, installedPath: "/Applications/\(name).app",
            bundleID: "com.example.\(name)", version: nil,
            date: Date(timeIntervalSince1970: 1_730_000_000)))
    }

    private func record(_ name: String) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: nil,
                         installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                         adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
    }
}
