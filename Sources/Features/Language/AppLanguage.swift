import AppKit
import SwiftUI

/// The language Vibeduck's own interface uses. macOS reads the per-app
/// AppleLanguages override once, at launch, so a change applies on the next start.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english, vietnamese

    var id: Self { self }

    var label: LocalizedStringKey {
        switch self {
        case .system:     return "System"
        case .english:    return "English"
        case .vietnamese: return "Tiếng Việt"
        }
    }

    /// The code written to AppleLanguages, or nil to follow macOS.
    private var code: String? {
        switch self {
        case .system:     return nil
        case .english:    return "en"
        case .vietnamese: return "vi"
        }
    }

    /// The override this app saved for itself. It reads the app's own defaults
    /// domain: the global AppleLanguages is the macOS language list, and would
    /// look like an explicit choice to anyone who never picked one.
    static var current: AppLanguage {
        let saved = UserDefaults.standard
            .persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String]
        guard let first = saved?.first else { return .system }
        if first.hasPrefix("vi") { return .vietnamese }
        if first.hasPrefix("en") { return .english }
        return .system
    }

    /// The language this process started with. Captured at launch because the
    /// saved choice changes while Settings is open, and the relaunch prompt
    /// compares against what is actually running.
    static let launchedWith: AppLanguage = current

    func apply() {
        let defaults = UserDefaults.standard
        if let code {
            defaults.set([code], forKey: "AppleLanguages")
        } else {
            defaults.removeObject(forKey: "AppleLanguages")
        }
    }
}

/// Restarts Vibeduck so a language change takes effect. The new copy starts
/// first, and this one quits only once macOS has accepted the launch, so a
/// failed launch never leaves the user with no app running.
@MainActor
enum AppRelaunch {
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL,
                                           configuration: configuration) { _, error in
            Task { @MainActor in
                guard error == nil else {
                    let alert = NSAlert()
                    alert.messageText = String(localized: "Couldn't relaunch Vibeduck. Quit it and open it again to switch languages.")
                    alert.runModal()
                    return
                }
                AppDelegate.allowRealQuit = true
                NSApp.terminate(nil)
            }
        }
    }
}
