import Foundation

/// Reads and writes the intro records in a defaults store. The intro windows use
/// `UserDefaults.standard`, and tests inject their own suite.
enum IntroRecords {
    /// Records how this install came to be. Only the first call writes the value,
    /// so a later launch never reclassifies an install.
    static func recordLineage(setupMarked: Bool, hasHistory: Bool, in defaults: UserDefaults) {
        guard defaults.string(forKey: IntroKeys.lineage) == nil else { return }
        let lineage = IntroDecision.lineage(
            setupMarked: setupMarked,
            hasHistory: hasHistory,
            welcomeSeen: defaults.string(forKey: IntroKeys.welcomeSeen) != nil)
        defaults.set(lineage.rawValue, forKey: IntroKeys.lineage)
    }

    /// Decides the intro due for this launch and records what it shows before the
    /// window opens, so each one shows once. Without a recorded lineage there is no
    /// basis for a decision, so nothing is shown or written.
    static func claimDuePresentation(appVersion: String, setupReady: Bool,
                                     in defaults: UserDefaults) -> IntroPresentation {
        guard let raw = defaults.string(forKey: IntroKeys.lineage),
              let lineage = InstallLineage(rawValue: raw) else { return .none }
        let presentation = IntroDecision.decide(
            lineage: lineage,
            appVersion: appVersion,
            setupReady: setupReady,
            welcomeSeen: defaults.string(forKey: IntroKeys.welcomeSeen),
            whatsNewSeenMajor: defaults.string(forKey: IntroKeys.whatsNewSeenMajor))
        switch presentation {
        case .none:
            break
        case .welcome:
            defaults.set(IntroDecision.welcomeVersion, forKey: IntroKeys.welcomeSeen)
            // A fresh install marks its major as seen here, so What's New waits for the next major.
            if let major = IntroDecision.major(of: appVersion) {
                defaults.set(String(major), forKey: IntroKeys.whatsNewSeenMajor)
            }
        case .whatsNew:
            if let major = IntroDecision.major(of: appVersion) {
                defaults.set(String(major), forKey: IntroKeys.whatsNewSeenMajor)
            }
        }
        return presentation
    }
}
