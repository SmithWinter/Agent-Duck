import Foundation

/// Filters an extension list by a search query and by health state.
/// Pure: the same input always gives the same output, and no global state is read.
enum ExtensionListFilter {
    /// Keeps the records whose name or app name contains `query`, and — when
    /// `onlyProblems` is set — only the ones the health monitor flagged. Both
    /// conditions are ANDed, and the input order is preserved: sorting is the
    /// caller's job.
    static func apply(_ records: [ConversionRecord],
                      query: String,
                      onlyProblems: Bool,
                      issues: [ConversionRecord.ID: ExtensionResigner.Health]) -> [ConversionRecord] {
        let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return records.filter { record in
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

    /// Case- and diacritic-insensitive form, so "Đọc" matches "doc". `đ` has no
    /// Unicode decomposition, so folding alone leaves it as `đ`; it is mapped to
    /// `d` first.
    private static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}
