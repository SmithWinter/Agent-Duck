import SwiftUI

/// The colour a log line is painted with, shared by the terminal panel and the
/// failure card's excerpt so one line reads the same in both.
///
/// Only `...Text` tokens are used: `ash` and `accentYellow` fall under AA on the
/// light surfaces, which is why they never carry words here.
enum LogLineStyle {
    /// What a line's leading text marks it as.
    enum Kind: Equatable {
        /// The command the run started with, `$ vibeduck-engine …`.
        case command
        /// A failure: the engine's `✗` verdict, a stderr line, or a compiler's
        /// `error:` / `fatal:` line.
        case failure
        /// A warning: the `⚠︎` marker or a `warning` line.
        case warning
        /// Everything else the run printed.
        case plain
    }

    /// The group a line belongs to, decided by how it opens.
    static func kind(for line: String) -> Kind {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .plain }
        if trimmed.hasPrefix("$") { return .command }
        if trimmed.hasPrefix("✗") || trimmed.hasPrefix("[stderr]") { return .failure }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("error:") || lower.hasPrefix("fatal:") { return .failure }
        if trimmed.hasPrefix("⚠︎") || lower.hasPrefix("warning") { return .warning }
        return .plain
    }

    /// The colour for a line, from the group it belongs to.
    static func color(for line: String) -> Color {
        switch kind(for: line) {
        case .command: return Theme.Colors.primaryText
        case .failure: return Theme.Colors.accentRedText
        case .warning: return Theme.Colors.accentYellowText
        case .plain:   return Theme.Colors.body
        }
    }
}
