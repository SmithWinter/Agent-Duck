import Foundation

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

    /// Case- and diacritic-insensitive form, so "Đọc" matches "doc". `đ` has no
    /// Unicode decomposition, so folding alone leaves it as `đ`; it is mapped to
    /// `d` first.
    private static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}
