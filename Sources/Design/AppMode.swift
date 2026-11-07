import SwiftUI

/// The two skins of the same layout. Standard is the calm native utility;
/// agent is the covert-operative story. Only copy, accents and decorations
/// differ between them, never geometry or controls.
enum AppMode: String {
    case standard
    case agent
}

/// Holds the active mode and persists it. Switching is live: every view that
/// reads the mode through the environment re-renders, so no relaunch is needed.
@MainActor
final class ModeStore: ObservableObject {
    static let shared = ModeStore()

    /// Stored under the app's own defaults domain, so the Dev build keeps its
    /// own mode and the installed app's choice is never touched.
    private static let defaultsKey = "appMode"

    @Published var mode: AppMode {
        didSet {
            guard mode != oldValue else { return }
            UserDefaults.standard.set(mode.rawValue, forKey: Self.defaultsKey)
        }
    }

    private init() {
        // An unknown or missing value falls back to standard, the default for
        // every user who has never switched.
        let saved = UserDefaults.standard.string(forKey: Self.defaultsKey)
        mode = saved.flatMap(AppMode.init(rawValue:)) ?? .standard
    }

    func set(_ mode: AppMode) {
        self.mode = mode
    }
}

// MARK: - Environment

private struct AppModeKey: EnvironmentKey {
    static let defaultValue: AppMode = .standard
}

extension EnvironmentValues {
    /// The active mode for this view tree. Injected at each root with
    /// `.withAppMode()`, which keeps it in step with `ModeStore`.
    var appMode: AppMode {
        get { self[AppModeKey.self] }
        set { self[AppModeKey.self] = newValue }
    }
}

/// Observes the shared store and passes its mode down the tree. Roots use this
/// instead of reading `ModeStore` directly, so views only depend on the
/// environment value they actually render with.
private struct AppModeInjector: ViewModifier {
    @ObservedObject private var store = ModeStore.shared

    func body(content: Content) -> some View {
        content.environment(\.appMode, store.mode)
    }
}

extension View {
    /// Injects the live app mode into this view tree. Apply it at every
    /// window root (main, Settings, Mission Briefing) and the menu bar.
    func withAppMode() -> some View {
        modifier(AppModeInjector())
    }
}
