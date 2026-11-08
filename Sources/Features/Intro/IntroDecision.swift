import Foundation

/// Where an install came from, recorded once on the first launch of this build.
/// An upgrader already had Vibeduck state before this build ran, so it gets
/// What's New and never the Welcome. A fresh install gets only the Welcome.
enum InstallLineage: String, Equatable {
    case fresh
    case upgraded
}

/// The intro window a launch shows, if any.
enum IntroPresentation: Equatable {
    case none
    case welcome
    case whatsNew
}

/// The UserDefaults keys the intro windows read and write.
enum IntroKeys {
    /// The lineage recorded on the first launch of this build.
    static let lineage = "intro.lineage"
    /// The Welcome version last shown. Written by the Welcome, as before this build.
    static let welcomeSeen = "intro.seenVersion"
    /// The app version What's New was last shown at.
    static let whatsNewSeen = "whatsnew.seenVersion"
}

/// Decides which intro window a launch shows. Pure: the caller reads the stored
/// values and the bundle version, then records what the answer says it showed.
enum IntroDecision {
    /// The release that introduced the Welcome. A fresh install sees it until its
    /// stored Welcome version reaches this.
    static let welcomeVersion = "1.6.0"
    /// The first release with What's New. Any build at or above it shows What's
    /// New once to an upgrader, so a direct jump from 1.x to a later 2.x still
    /// gets the notes.
    static let whatsNewVersion = "2.0.0"

    /// Classifies an install from what was stored before this build's first launch.
    /// Any one of these means Vibeduck ran before: setup was marked done (every
    /// install from 1.4 on has it), conversion history exists, or the Welcome was seen.
    static func lineage(setupMarked: Bool, hasHistory: Bool, welcomeSeen: Bool) -> InstallLineage {
        setupMarked || hasHistory || welcomeSeen ? .upgraded : .fresh
    }

    /// - Parameters:
    ///   - lineage: the value recorded on the first launch of this build.
    ///   - appVersion: the running build's `CFBundleShortVersionString`.
    ///   - setupReady: setup has finished and is not on screen.
    ///   - welcomeSeen: the Welcome version last shown, if any.
    ///   - whatsNewSeen: the app version What's New was last shown at, if any.
    static func decide(lineage: InstallLineage, appVersion: String, setupReady: Bool,
                       welcomeSeen: String?, whatsNewSeen: String?) -> IntroPresentation {
        guard setupReady else { return .none }
        switch lineage {
        case .upgraded:
            // Upgraders never get the Welcome. What's New is shown once, at 2.0.0 or later.
            guard whatsNewSeen == nil, !CLIUpdater.semverLess(appVersion, whatsNewVersion) else {
                return .none
            }
            return .whatsNew
        case .fresh:
            guard CLIUpdater.semverLess(welcomeSeen ?? "0", welcomeVersion) else { return .none }
            return .welcome
        }
    }
}
