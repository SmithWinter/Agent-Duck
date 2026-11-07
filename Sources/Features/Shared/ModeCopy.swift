import SwiftUI

/// Copy for the active mode, read through the environment. A view that builds
/// its text with this re-renders when the mode switches; `T()` reads the shared
/// store instead, which does not trigger a redraw. Use it inside a view body:
///
///     private var t: ModeCopy { ModeCopy(mode: mode) }   // mode = @Environment(\.appMode)
///     Text(verbatim: t("import.action.convert_count", count))
@MainActor
struct ModeCopy {
    let mode: AppMode

    func callAsFunction(_ key: String, _ args: CVarArg...) -> String {
        copy(key, mode: mode, args: args)
    }
}
