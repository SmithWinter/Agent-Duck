import AppKit
import SwiftUI

/// The language Vibeduck's own interface uses. macOS reads the per-app
/// AppleLanguages override once, at launch, so a change applies on the next start.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english, vietnamese

    var id: Self { self }

    /// Each language is named in its own script, so a user who can't read the
    /// current language can still find theirs. These names are not translated.
    var label: String {
        switch self {
        case .english:    return "English"
        case .vietnamese: return "Tiếng Việt"
        }
    }

    /// The code written to AppleLanguages. Readable so a caller comparing a saved
    /// file's language against the running one uses the same codes.
    var code: String {
        switch self {
        case .english:    return "en"
        case .vietnamese: return "vi"
        }
    }

    /// The override this app saved for itself, or nil when there is none. It reads
    /// the app's own defaults domain: the global AppleLanguages is the macOS
    /// language list, and would look like an explicit choice to anyone who never
    /// picked one.
    private static var saved: AppLanguage? {
        let stored = UserDefaults.standard
            .persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String]
        guard let first = stored?.first else { return nil }
        if first.hasPrefix("vi") { return .vietnamese }
        if first.hasPrefix("en") { return .english }
        return nil
    }

    /// First-launch pick: Vietnamese when the first macOS preferred language is
    /// Vietnamese, English otherwise.
    private static var fromSystem: AppLanguage {
        Locale.preferredLanguages.first?.hasPrefix("vi") == true ? .vietnamese : .english
    }

    /// The choice in effect: the saved one, or the first-launch pick if none is saved yet.
    static var current: AppLanguage { saved ?? fromSystem }

    /// The language this process started with. Captured at launch because the
    /// saved choice changes while Settings is open, and the relaunch prompt
    /// compares against what is actually running.
    ///
    /// A user with no saved choice (new installs, and users who had the old
    /// "System" option) gets the first-launch pick written down here, once. After
    /// that the choice is explicit and macOS language changes no longer move it.
    static let launchedWith: AppLanguage = {
        if saved == nil { fromSystem.apply() }
        return current
    }()

    func apply() {
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
    }

    /// The locale dates and numbers are written in: the running interface
    /// language, keeping the Mac's region (so a Vietnamese UI on a US Mac still
    /// says "hôm qua", not "yesterday"). AppleLanguages only picks the .lproj, so
    /// Locale.current alone would follow the macOS language instead.
    static var locale: Locale {
        let region = Locale.current.region?.identifier
        let id = region.map { "\(launchedWith.code)_\($0)" } ?? launchedWith.code
        return Locale(identifier: id)
    }
}

/// Restarts Vibeduck so a language change takes effect. The new copy starts
/// first, and this one quits only once macOS has accepted the launch, so a
/// failed launch never leaves the user with no app running. A conversion in
/// progress is confirmed before anything launches: declining keeps this copy
/// running, and the saved language applies at the next launch.
@MainActor
enum AppRelaunch {
    static func relaunch() {
        guard AppDelegate.confirmQuitIfRunning() else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL,
                                           configuration: configuration) { _, error in
            Task { @MainActor in
                guard error == nil else {
                    // The new copy never started, so this copy keeps running and the
                    // background updates the confirmation stopped may run again.
                    ExtensionUpdater.resumeAllUpdates()
                    NSApp.activate(ignoringOtherApps: true)
                    let alert = NSAlert()
                    alert.messageText = String(localized: "Couldn't relaunch Agent Duck. Quit it and open it again to switch languages.")
                    alert.runModal()
                    return
                }
                // The running work was confirmed above, so the quit that follows must not ask again.
                AppDelegate.relaunchConfirmed = true
                NSApp.terminate(nil)
            }
        }
    }
}
