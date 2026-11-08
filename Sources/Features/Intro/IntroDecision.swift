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
    /// The major version What's New was last shown for, as a decimal string such as "2".
    static let whatsNewSeenMajor = "whatsnew.seenMajor"
}

/// Decides which intro window a launch shows. Pure: the caller reads the stored
/// values and the bundle version, then records what the answer says it showed.
enum IntroDecision {
    /// The release that introduced the Welcome. A fresh install sees it until its
    /// stored Welcome version reaches this.
    static let welcomeVersion = "1.6.0"
    /// The first major release with What's New. From here on, What's New is shown
    /// once per major release, so 2.0, 2.1 and 2.9 share one showing.
    static let whatsNewFirstMajor = 2

    /// The leading number of a version string, or nil when there is none.
    static func major(of version: String) -> Int? {
        version.split(separator: ".").first.flatMap { Int($0) }
    }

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
    ///   - whatsNewSeenMajor: the major version What's New was last shown for, if any.
    static func decide(lineage: InstallLineage, appVersion: String, setupReady: Bool,
                       welcomeSeen: String?, whatsNewSeenMajor: String?) -> IntroPresentation {
        guard setupReady else { return .none }
        if lineage == .fresh, CLIUpdater.semverLess(welcomeSeen ?? "0", welcomeVersion) {
            return .welcome
        }
        return whatsNewIsDue(lineage: lineage, appVersion: appVersion,
                             seenMajor: whatsNewSeenMajor) ? .whatsNew : .none
    }

    /// What's New is due when this major has not been shown yet. An upgrader that
    /// never saw it is due at 2.0 or later. Any install that saw an older major
    /// is due again at the next major. A fresh install records its major when it
    /// shows the Welcome, so it does not see What's New for that same major.
    static func whatsNewIsDue(lineage: InstallLineage, appVersion: String, seenMajor: String?) -> Bool {
        guard let current = major(of: appVersion), current >= whatsNewFirstMajor else { return false }
        if let seen = seenMajor.flatMap({ major(of: $0) }) {
            return seen < current
        }
        return lineage == .upgraded
    }
}
