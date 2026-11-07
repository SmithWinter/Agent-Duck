import SwiftUI

/// Copy lookup for the generated tables (see scripts/gen-copy.py). Standard
/// strings live in `Copy.strings`; agent-mode overrides live in `CopyAgent.strings`,
/// and any key missing there falls back to the standard text.
///
/// The bundle is pinned to the language this process launched with, because
/// macOS only applies a changed AppleLanguages override at the next launch.
/// Reading it through the app's own language folder keeps the lookup correct
/// even when the system language and the app language differ.
@MainActor
enum CopyTables {
    static let standard = "Copy"
    static let agent = "CopyAgent"

    static let bundle: Bundle = {
        let code = AppLanguage.launchedWith == .vietnamese ? "vi" : "en"
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let localized = Bundle(path: path) {
            return localized
        }
        return Bundle.main
    }()

    /// Distinct from any real value, so a missing key can be told apart from a
    /// translation that happens to equal the key.
    fileprivate static let missingMarker = "\u{0}copy-missing"

    static func lookup(_ key: String, table: String) -> String? {
        let value = bundle.localizedString(forKey: key, value: missingMarker, table: table)
        return value == missingMarker ? nil : value
    }
}

/// The copy for `key` in the given mode, with `args` applied as printf-style
/// format arguments. A key missing from every table is returned unchanged, so
/// a gap shows up on screen as the key rather than as an empty label.
@MainActor
func copy(_ key: String, mode: AppMode, args: [CVarArg] = []) -> String {
    let standardText = CopyTables.lookup(key, table: CopyTables.standard) ?? key
    let agentText = mode == .agent ? CopyTables.lookup(key, table: CopyTables.agent) : nil
    let text = agentText ?? standardText
    guard !args.isEmpty else { return text }
    return String(format: text, arguments: args)
}

/// Looks up `key` for the active mode. Use it wherever a plain `String` is
/// needed (alerts, notifications, accessibility labels). In views, prefer
/// `CopyText`, which re-renders when the mode changes.
@MainActor
func T(_ key: String, _ args: CVarArg...) -> String {
    copy(key, mode: ModeStore.shared.mode, args: args)
}

/// Copy rendered as text. It reads the mode from the environment, so it
/// re-renders when the mode changes. (A `Text` initializer can't read the
/// environment, so this view stands in for `Text(copy:)`.)
struct CopyText: View {
    let key: String
    var args: [CVarArg] = []

    @Environment(\.appMode) private var mode

    init(_ key: String, _ args: CVarArg...) {
        self.key = key
        self.args = args
    }

    var body: some View {
        Text(verbatim: copy(key, mode: mode, args: args))
    }
}
