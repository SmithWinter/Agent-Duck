import Sparkle
import SwiftUI

/// App self-updating, via Sparkle 2. Feed, public key, and automatic
/// checks are configured in Info.plist pointing to SmithWinter/Vibeduck.
///
/// Sparkle asks permission once on first launch before checking, then checks
/// periodically in the background and presents native update UI.
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = Updater()

    /// A test build (bundle id ending in ".dev") never starts Sparkle, so it
    /// neither checks the release feed in the background nor installs from it.
    static var isDevBuild: Bool {
        (Bundle.main.bundleIdentifier ?? "").hasSuffix(".dev")
    }

    /// Where the opt-in lives. Sparkle keeps its own settings in user defaults
    /// under the bundle id; this one is ours, so a Sparkle reset cannot lose it.
    static let betaChannelKey = "updates.betaChannel"

    /// The beta feed, next to SUFeedURL in Info.plist. It carries beta builds and
    /// every official release, so a user who opted in keeps receiving official
    /// releases without switching the toggle off.
    static let betaFeedURLKey = "SUBetaFeedURL"

    /// True when the user asked for beta builds. Turning it off stops beta
    /// delivery at once. The beta already installed is not downgraded — Sparkle
    /// never installs an older version — so the next official release replaces it,
    /// and that release arrives through the beta feed as well.
    @Published var betaChannel: Bool {
        didSet {
            guard betaChannel != oldValue else { return }
            UserDefaults.standard.set(betaChannel, forKey: Self.betaChannelKey)
            // Sparkle reads the feed URL on every check, so the change takes
            // effect now instead of on the next launch — but only through a check
            // Sparkle will actually run. Claiming one it declines leaves
            // `checkInProgress` set with no delegate callback to clear it, which
            // disables every update entry until the next launch.
            guard claimsCheck() else { return }
            controller.checkForUpdatesInBackground()
        }
    }

    /// Our own update UI, so every alert's copy is this app's (see
    /// `UpdaterUserDriver`). The beta feed is still chosen only while the
    /// beta toggle is on — `feedURLString(for:)`.
    private let userDriver = UpdaterUserDriver()

    /// A bare `SPUUpdater` rather than `SPUStandardUpdaterController`: the
    /// controller only ever drives Sparkle's stock UI, while this passes our
    /// own `SPUUserDriver` in. Started immediately unless this is a test build.
    private lazy var controller: SPUUpdater = {
        let updater = SPUUpdater(hostBundle: Bundle.main, applicationBundle: Bundle.main,
                                 userDriver: userDriver, delegate: self)
        if !Updater.isDevBuild {
            do {
                try updater.start()
                updaterStarted = true
            } catch {
                updaterStarted = false
            }
        }
        return updater
    }()

    /// Whether Sparkle accepted `start()`. When it did not (a misconfigured or
    /// unsigned build), its `canCheckForUpdates` stays false forever, so the
    /// update UI must key off this instead of off Sparkle's flag alone.
    private(set) var updaterStarted = false

    /// True while an update check is running. Sparkle's own `canCheckForUpdates`
    /// flips false for the whole check, but nothing tells SwiftUI when it flips
    /// back, so a view reading it directly would keep the button disabled until
    /// some unrelated state changed. This flag is published and cleared from
    /// every delegate callback a check can end in, so the button always comes
    /// back on its own.
    @Published private(set) var checkInProgress = false

    /// Set at launch to report whether a conversion is in flight. An update
    /// that relaunches the app mid-convert would kill xcodebuild halfway.
    var isBusy: () -> Bool = { false }

    /// True after a background or manual check finds a newer release, and false
    /// again once a check finds none. Drives the teal dot on the menu-bar mark.
    @Published private(set) var updateAvailable = false

    private override init() {
        betaChannel = UserDefaults.standard.bool(forKey: Self.betaChannelKey)
        super.init()
        // A declined update stops being "ready": Sparkle will not offer the
        // skipped release again, so the menu mark and the update-entry wording
        // must stop promising it.
        userDriver.onDeclineFoundUpdate = { [weak self] in self?.updateAvailable = false }
        _ = controller   // starts the updater and its background checks (release builds)
    }

    /// The menu item is live for a release build whose updater started and no
    /// check is running, and always for a test build, where choosing it explains
    /// why updates are off.
    var canOfferUpdateCheck: Bool {
        Self.canOfferCheck(devBuild: Updater.isDevBuild, started: updaterStarted, checking: checkInProgress)
    }

    /// The pure form of `canOfferUpdateCheck`: a test build always offers the
    /// entry (it explains that updates are off), a release build only when
    /// Sparkle accepted `start()` and no check is in flight.
    static func canOfferCheck(devBuild: Bool, started: Bool, checking: Bool) -> Bool {
        devBuild || (started && !checking)
    }

    /// Whether asking for a check may mark one as running. Sparkle declines
    /// silently while another check is in flight and when its updater never
    /// started; nothing but a delegate callback clears `checkInProgress`, so a
    /// claim Sparkle never honours keeps every update entry disabled until the
    /// next launch. Both entry points claim through this.
    static func claimsCheck(started: Bool, checking: Bool, sparkleCanCheck: Bool) -> Bool {
        started && !checking && sparkleCanCheck
    }

    /// Claims a check for the caller, or answers false when Sparkle would decline
    /// to run the one the claim would mark.
    private func claimsCheck() -> Bool {
        guard Self.claimsCheck(started: updaterStarted,
                               checking: checkInProgress,
                               sparkleCanCheck: canCheckForUpdates) else { return false }
        checkInProgress = true
        return true
    }

    /// The feed for the current opt-in state. Sparkle otherwise prefers a
    /// SUFeedURL left in user defaults (a test override, or one carried over from
    /// the previous bundle id), which would leave the app checking a dead feed.
    func feedURLString(for updater: SPUUpdater) -> String? {
        Self.feedURL(beta: betaChannel,
                     official: Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
                     betaFeed: Bundle.main.object(forInfoDictionaryKey: Self.betaFeedURLKey) as? String)
    }

    /// The beta feed when the user opted in and the build carries one, the
    /// production feed otherwise. The beta feed carries official releases too, so
    /// opting in never costs a user an official update. A build without
    /// SUBetaFeedURL (a test build, or one older than the beta feed) keeps checking
    /// the production feed rather than checking nothing.
    static func feedURL(beta: Bool, official: String?, betaFeed: String?) -> String? {
        guard beta, let betaFeed, !betaFeed.isEmpty else { return official }
        return betaFeed
    }

    /// Sparkle persists this in user defaults; we mirror it for the SwiftUI toggle.
    var automaticallyChecksForUpdates: Bool {
        get { controller.automaticallyChecksForUpdates }
        set {
            objectWillChange.send()
            controller.automaticallyChecksForUpdates = newValue
        }
    }

    /// Whether a check can currently be initiated
    var canCheckForUpdates: Bool {
        controller.canCheckForUpdates
    }

    /// Settings and menu "Check for Updates" — triggers Sparkle's native update UI.
    /// A test build has no updater running, so it explains that instead.
    @MainActor
    func checkForUpdates() {
        guard !Updater.isDevBuild else {
            showDevBuildNotice()
            return
        }
        // Sparkle no-ops when a check is already running or it never started, and
        // then no callback ever clears `checkInProgress` — so only mark the check
        // once Sparkle will actually run it.
        guard claimsCheck() else { return }
        controller.checkForUpdates()
    }

    @MainActor
    private func showDevBuildNotice() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = T("updates.dev_off.title")
        alert.informativeText = T("updates.dev_off.body")
        alert.addButton(withTitle: T("updates.dev_off.ok"))
        alert.runModal()
    }

    /// Sparkle found a newer release, from a background check or a manual one.
    @objc func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        updateAvailable = true
        checkInProgress = false
    }

    /// The latest check found nothing newer, so the menu-bar dot goes away.
    @objc func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        updateAvailable = false
        checkInProgress = false
    }

    /// A check ended in an error (offline, unreachable feed, bad signature).
    /// Without this the published `checkInProgress` would never clear and the
    /// update UI would stay disabled until some unrelated state changed.
    @objc func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        checkInProgress = false
    }

    /// Every non-immediate check cycle ends here, whatever its outcome. Clears
    /// `checkInProgress` a second time on the paths the callbacks above already
    /// cover; that is harmless and keeps one place that ends a check.
    @objc func updater(_ updater: SPUUpdater,
                       didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                       error: Error?) {
        checkInProgress = false
    }

    /// Sparkle's default is to install a downloaded update when the app quits.
    /// Vibeduck retreats to the menu-bar when windows close, so we install
    /// immediately unless a conversion is running.
    @objc func updater(_ updater: SPUUpdater,
                       willInstallUpdateOnQuit item: SUAppcastItem,
                       immediateInstallationBlock: @escaping () -> Void) -> Bool {
        guard !isBusy() else { return false }
        immediateInstallationBlock()
        return true
    }

    /// A relaunch in the middle of a conversion would kill xcodebuild halfway and
    /// lose the run, so a user-started install waits for the conversion to finish.
    /// Once idle, Sparkle's termination goes through the normal quit check, which
    /// passes at once because nothing is running.
    @objc func updater(_ updater: SPUUpdater,
                       shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                       untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        guard isBusy() else { return false }
        // Say so on screen: the install scene is the terminal log panel, and a
        // silent postpone reads as a restart button that does nothing.
        userDriver.showRelaunchPostponed(true)
        NSLog("Vibeduck: update relaunch postponed while work is running; installs when idle.")
        let deadline = Date().addingTimeInterval(Self.relaunchWaitLimit)
        func waitUntilIdle() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.relaunchPollInterval) { [weak self] in
                guard let self else { return }
                let busy = self.isBusy()
                if !busy {
                    userDriver.showRelaunchPostponed(false)
                    installHandler()
                } else if Self.keepsWaiting(busy: busy, now: Date(), deadline: deadline) {
                    waitUntilIdle()
                } else {
                    // The conversion outlasted the wait. Sparkle installs a
                    // downloaded update when the app quits, so stopping here costs
                    // the user nothing and keeps the poll from running forever.
                    userDriver.showRelaunchDeferredToQuit()
                    NSLog("Vibeduck: a conversion outlasted the wait for an update relaunch; the update installs when the app quits.")
                }
            }
        }
        waitUntilIdle()
        return true
    }

    /// How long a postponed relaunch waits for a conversion to finish. A slow build
    /// takes minutes, so the wait is generous; it is bounded because a run that never
    /// ends must not keep the poll alive for the life of the app.
    static let relaunchWaitLimit: TimeInterval = 30 * 60

    /// How often a postponed relaunch looks again.
    static let relaunchPollInterval: TimeInterval = 2

    /// Whether a postponed relaunch keeps waiting: it waits while a conversion runs,
    /// and stops once the deadline has passed.
    static func keepsWaiting(busy: Bool, now: Date, deadline: Date) -> Bool {
        busy && now < deadline
    }
}
