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

    func testOriginFilterNarrowsNativeHostsByGroup() {
        let hosts = [
            native("Own", origin: .own),
            native("Converted", origin: .converted),
            native("Store", origin: .appStore),
            native("Foreign", origin: .native),
        ]
        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "", onlyProblems: false).count, 4)
        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "", onlyProblems: false, origin: .all).count, 4)
        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "", onlyProblems: false, origin: .own).map(\.name),
                       ["Own"])
        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "", onlyProblems: false, origin: .appStore).map(\.name),
                       ["Store"])
        XCTAssertEqual(ExtensionListFilter.native(hosts, query: "", onlyProblems: false, origin: .native).map(\.name),
                       ["Foreign"])
        // The query still applies inside the chosen group.
        XCTAssertTrue(ExtensionListFilter.native(hosts, query: "store", onlyProblems: false, origin: .native).isEmpty)
        // Records answer to .converted only: any other group empties the history.
        let rec = record("OneTab")
        XCTAssertEqual(ExtensionListFilter.apply([rec], query: "", onlyProblems: false,
                                                 issues: [:], origin: .converted).count, 1)
        XCTAssertTrue(ExtensionListFilter.apply([rec], query: "", onlyProblems: false,
                                                 issues: [:], origin: .own).isEmpty)
        XCTAssertTrue(ExtensionListFilter.apply([rec], query: "", onlyProblems: false,
                                                 issues: [:], origin: .appStore).isEmpty)
    }

    func testOriginFilterUsesTheInstalledOriginOfEachRecord() {
        // A converted record whose app was replaced by the App Store version
        // filters as App Store, not as converted.
        let replaced = record("2FAS")
        let stillConverted = record("Dark Reader")
        let origins: [ConversionRecord.ID: ExtensionOrigin] = [replaced.id: .appStore]

        XCTAssertEqual(ExtensionListFilter.apply([replaced, stillConverted], query: "", onlyProblems: false,
                                                 issues: [:], origins: origins, origin: .all).count, 2)
        XCTAssertEqual(ExtensionListFilter.apply([replaced, stillConverted], query: "", onlyProblems: false,
                                                 issues: [:], origins: origins, origin: .converted).map(\.name),
                       ["Dark Reader"])
        XCTAssertEqual(ExtensionListFilter.apply([replaced, stillConverted], query: "", onlyProblems: false,
                                                 issues: [:], origins: origins, origin: .appStore).map(\.name),
                       ["2FAS"])
        // A record missing from the map still counts as converted.
        XCTAssertEqual(ExtensionListFilter.apply([stillConverted], query: "", onlyProblems: false,
                                                 issues: [:], origins: origins, origin: .converted).count, 1)
    }

    func testGroupedByOriginOrdersGroupsAndKeepsOrderWithinThem() {
        let a = record("Store app")
        let b = record("Dark Reader")
        let c = record("uBlock")
        let origins: [ConversionRecord.ID: ExtensionOrigin] = [
            a.id: .appStore, b.id: .converted, c.id: .converted,
        ]

        let groups = ExtensionListFilter.groupedByOrigin([a, b, c], originOf: { origins[$0.id] ?? .converted })

        XCTAssertEqual(groups.map(\.origin), [.converted, .appStore])
        XCTAssertEqual(groups[0].items.map(\.name), ["Dark Reader", "uBlock"])
        XCTAssertEqual(groups[1].items.map(\.name), ["Store app"])
    }

    func testSectionsMergeRecordsAndNativeHostsPerOrigin() {
        let converted = record("Dark Reader")
        let replaced = record("2FAS")
        let origins: [ConversionRecord.ID: ExtensionOrigin] = [replaced.id: .appStore]
        let hosts = [native("Agent Duck", origin: .own), native("Refined GitHub", origin: .native)]

        let sections = ExtensionListFilter.sections(records: [converted, replaced],
                                                    recordOrigins: origins,
                                                    nativeEntries: hosts)

        // own → converted → appStore → native; empty groups are dropped.
        XCTAssertEqual(sections.map(\.origin), [.own, .converted, .appStore, .native])
        XCTAssertEqual(sections[0].nativeEntries.map(\.name), ["Agent Duck"])
        XCTAssertEqual(sections[1].records.map(\.name), ["Dark Reader"])
        XCTAssertEqual(sections[2].records.map(\.name), ["2FAS"])
        XCTAssertEqual(sections[3].nativeEntries.map(\.name), ["Refined GitHub"])
        XCTAssertEqual(sections.map(\.count), [1, 1, 1, 1])
    }

    // MARK: - What an empty list says

    func testASearchThatMatchedNothingQuotesTheSearch() {
        let reason = ExtensionListFilter.emptyReason(query: "dark", onlyProblems: false)

        XCTAssertEqual(reason.key, "search.extensions.empty")
        XCTAssertEqual(reason.args.count, 1)
        XCTAssertEqual(reason.args.first as? String, "dark")
    }

    func testTheNeedsAttentionSwitchReportsNothingFlagged() {
        let reason = ExtensionListFilter.emptyReason(query: "", onlyProblems: true)

        XCTAssertEqual(reason.key, "search.extensions.none_flagged")
        XCTAssertTrue(reason.args.isEmpty)
    }

    /// The origin chips can empty a list with no search and no health switch. That
    /// list has extensions, so it must not claim nothing needs attention: it says
    /// the group is empty.
    func testAnOriginFilterThatMatchedNothingNamesTheGroup() {
        let reason = ExtensionListFilter.emptyReason(query: "", onlyProblems: false)

        XCTAssertEqual(reason.key, "search.extensions.filtered_empty")
        XCTAssertTrue(reason.args.isEmpty)
    }

    func testAWhitespaceQueryIsNotASearch() {
        let reason = ExtensionListFilter.emptyReason(query: "   ", onlyProblems: false)

        XCTAssertEqual(reason.key, "search.extensions.filtered_empty",
                       "a query the filter trims away did not empty the list")
    }

    func testARemovalWaitingOutItsUndoWindowSaysSoInsteadOfNamingAGroup() {
        let reason = ExtensionListFilter.emptyReason(query: "", onlyProblems: false, removalPending: true)

        XCTAssertEqual(reason.key, "search.extensions.removal_pending")
        XCTAssertTrue(reason.args.isEmpty)
    }

    func testTheRemovalSentenceYieldsToASearchThatMatchedNothing() {
        let reason = ExtensionListFilter.emptyReason(query: "dark", onlyProblems: false, removalPending: true)

        XCTAssertEqual(reason.key, "search.extensions.empty",
                       "a query the user typed names what emptied the list, even mid-window")
    }

    func testTheRemovalSentenceYieldsToTheNeedsAttentionSwitch() {
        let reason = ExtensionListFilter.emptyReason(query: "", onlyProblems: true, removalPending: true)

        XCTAssertEqual(reason.key, "search.extensions.none_flagged")
    }

    func testNoRemovalPendingKeepsNamingTheGroup() {
        let reason = ExtensionListFilter.emptyReason(query: "", onlyProblems: false, removalPending: false)

        XCTAssertEqual(reason.key, "search.extensions.filtered_empty")
    }

    private func native(_ name: String, origin: ExtensionOrigin = .native) -> NativeExtensionEntry {
        NativeExtensionEntry(ExtensionRecovery.Found(
            name: name, appName: name, installedPath: "/Applications/\(name).app",
            bundleID: "com.example.\(name)", version: nil,
            date: Date(timeIntervalSince1970: 1_730_000_000), origin: origin))
    }

    private func record(_ name: String) -> ConversionRecord {
        ConversionRecord(name: name, sourcePath: "/archive/\(name).crx", appName: nil,
                         installedPath: nil, date: Date(timeIntervalSince1970: 1_730_000_000),
                         adHoc: nil, iconData: nil, storeId: nil, chromeId: nil)
    }
}
