import Foundation

/// One origin group of an extension list: the history records and the native
/// hosts that share the origin. Rendered as one labeled section.
struct OriginSection: Identifiable {
    let origin: ExtensionOrigin
    var records: [ConversionRecord] = []
    var nativeEntries: [NativeExtensionEntry] = []
    var id: Int { origin.sortRank }
    var count: Int { records.count + nativeEntries.count }
}

/// Filters an extension list by a search query and by health state.
/// Pure: the same input always gives the same output, and no global state is read.
enum ExtensionListFilter {
    /// Which origin group the list shows. A history record answers with the
    /// origin of the app currently installed at its path (the `origins` map the
    /// caller builds from `installedOrigin`), so a converted extension the user
    /// later replaced with the App Store version filters as App Store, not as
    /// converted. Records missing from the map answer `.converted`: the record
    /// itself came from a conversion.
    enum OriginFilter: String, CaseIterable, Identifiable {
        case all, converted, own, appStore, native
        var id: String { rawValue }

        func allows(_ origin: ExtensionOrigin) -> Bool {
            switch self {
            case .all: return true
            case .converted: return origin == .converted
            case .own: return origin == .own
            case .appStore: return origin == .appStore
            case .native: return origin == .native
            }
        }
    }

    /// Keeps the records whose name or app name contains `query`, whose
    /// installed origin `origin` allows, and — when `onlyProblems` is set — only
    /// the ones the health monitor flagged. All conditions are ANDed, and the
    /// input order is preserved: sorting is the caller's job. `origins` maps a
    /// record to the origin of the app installed at its path; a record absent
    /// from it counts as `.converted`.
    static func apply(_ records: [ConversionRecord],
                      query: String,
                      onlyProblems: Bool,
                      issues: [ConversionRecord.ID: ExtensionResigner.Health],
                      origins: [ConversionRecord.ID: ExtensionOrigin] = [:],
                      origin: OriginFilter = .all) -> [ConversionRecord] {
        let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return records.filter { record in
            guard origin.allows(origins[record.id] ?? .converted) else { return false }
            if onlyProblems, issues[record.id] == nil { return false }
            guard !needle.isEmpty else { return true }
            return fold(record.name).contains(needle)
                || fold(record.resolvedAppName).contains(needle)
        }
    }

    /// Why a list came out empty, and the copy that says so. The sentence has to
    /// name what emptied the list: a search, the "needs attention" switch, or the
    /// origin group the chips narrowed to.
    enum EmptyListReason: Equatable {
        /// The search matched nothing.
        case query(String)
        /// The "needs attention" switch found nothing to flag.
        case noProblems
        /// The origin group the chips narrowed to has no row.
        case filteredOut
        /// A removal is waiting out its undo window and took the last row with it;
        /// the undo panel is already on screen, so the sentence points at it.
        case removalPending

        /// The copy key that explains this emptiness.
        var key: String {
            switch self {
            case .query: return "search.extensions.empty"
            case .noProblems: return "search.extensions.none_flagged"
            case .filteredOut: return "search.extensions.filtered_empty"
            case .removalPending: return "search.extensions.removal_pending"
            }
        }

        /// The arguments that copy takes.
        var args: [CVarArg] {
            switch self {
            case let .query(text): return [text]
            case .noProblems, .filteredOut, .removalPending: return []
            }
        }
    }

    /// Which sentence an empty list shows, from what narrowed it. The search comes
    /// first: a query the filter trims away matched everything, so it cannot be
    /// what emptied the list. A removal waiting out its undo window comes after
    /// the search and the flag switch, and never while either of them narrowed
    /// the list — it says the app was taken off on purpose, and can be undone.
    static func emptyReason(query: String, onlyProblems: Bool, removalPending: Bool = false) -> EmptyListReason {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .query(query) }
        if onlyProblems { return .noProblems }
        return removalPending ? .removalPending : .filteredOut
    }

    /// True when `text` matches `query` under the same folding `apply` uses — an
    /// empty query matches everything. For lists of things that are not records,
    /// such as the native extension hosts.
    static func matches(_ text: String, query: String) -> Bool {
        let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return true }
        return fold(text).contains(needle)
    }

    /// The native hosts a search and the "needs attention" toggle keep. The toggle
    /// hides every one of them: nothing about a native extension is this app's to
    /// fix, so a list of what needs attention must not list one. Otherwise the
    /// same name search the converted rows take applies, so the two halves of the
    /// list narrow together.
    static func native(_ entries: [NativeExtensionEntry],
                       query: String,
                       onlyProblems: Bool,
                       origin: OriginFilter = .all) -> [NativeExtensionEntry] {
        guard !onlyProblems else { return [] }
        return entries.filter { origin.allows($0.origin) && matches($0.name, query: query) }
    }

    /// Groups `items` by origin in display order — this app's own, converted,
    /// App Store, native — dropping empty groups and preserving each group's
    /// input order. Pure like `apply`: the caller supplies each item's origin.
    static func groupedByOrigin<T>(_ items: [T],
                                   originOf: (T) -> ExtensionOrigin) -> [(origin: ExtensionOrigin, items: [T])] {
        var buckets: [ExtensionOrigin: [T]] = [:]
        for item in items { buckets[originOf(item), default: []].append(item) }
        return buckets
            .map { (origin: $0.key, items: $0.value) }
            .sorted { $0.origin.sortRank < $1.origin.sortRank }
    }

    /// The filtered records and native hosts merged into one section per origin,
    /// in display order, so the list reads as clearly separated groups instead of
    /// one flat mix. `recordOrigins` is the same map `apply` takes.
    static func sections(records: [ConversionRecord],
                         recordOrigins: [ConversionRecord.ID: ExtensionOrigin],
                         nativeEntries: [NativeExtensionEntry]) -> [OriginSection] {
        var byOrigin: [ExtensionOrigin: OriginSection] = [:]
        for group in groupedByOrigin(records, originOf: { recordOrigins[$0.id] ?? .converted }) {
            byOrigin[group.origin, default: OriginSection(origin: group.origin)].records = group.items
        }
        for group in groupedByOrigin(nativeEntries, originOf: { $0.origin }) {
            byOrigin[group.origin, default: OriginSection(origin: group.origin)].nativeEntries = group.items
        }
        return byOrigin.values.sorted { $0.origin.sortRank < $1.origin.sortRank }
    }

    /// Case- and diacritic-insensitive form, so "Đọc" matches "doc". `đ` has no
    /// Unicode decomposition, so folding alone leaves it as `đ`; it is mapped to
    /// `d` first.
    private static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}
