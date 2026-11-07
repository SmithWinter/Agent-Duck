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

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: !Updater.isDevBuild, updaterDelegate: self, userDriverDelegate: nil)

    /// Set at launch to report whether a conversion is in flight. An update
    /// that relaunches the app mid-convert would kill xcodebuild halfway.
    var isBusy: () -> Bool = { false }

    /// True after a background or manual check finds a newer release, and false
    /// again once a check finds none. Drives the teal dot on the menu-bar mark.
    @Published private(set) var updateAvailable = false

    private override init() {
        super.init()
        _ = controller   // starts the updater and its background checks (release builds)
    }

    /// The menu item is live for a release build that can check, and always for a
    /// test build, where choosing it explains why updates are off.
    var canOfferUpdateCheck: Bool {
        Updater.isDevBuild || canCheckForUpdates
    }

    /// Always the production feed from Info.plist. Sparkle otherwise prefers a
    /// SUFeedURL left in user defaults (a test override, or one carried over from
    /// the previous bundle id), which would leave the app checking a dead feed.
    func feedURLString(for updater: SPUUpdater) -> String? {
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
    }

    /// Sparkle persists this in user defaults; we mirror it for the SwiftUI toggle.
    var automaticallyChecksForUpdates: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set {
            objectWillChange.send()
            controller.updater.automaticallyChecksForUpdates = newValue
        }
    }

    /// Whether a check can currently be initiated
    var canCheckForUpdates: Bool {
        controller.updater.canCheckForUpdates
    }

    /// Settings and menu "Check for Updates" — triggers Sparkle's native update UI.
    /// A test build has no updater running, so it explains that instead.
    @MainActor
    func checkForUpdates() {
        guard !Updater.isDevBuild else {
            showDevBuildNotice()
            return
        }
        controller.updater.checkForUpdates()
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
    }

    /// The latest check found nothing newer, so the menu-bar dot goes away.
    @objc func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        updateAvailable = false
    }

    /// Sparkle's default is to install a downloaded update when the app quits.
    /// Vibeduck retreats to the menu-bar when windows close, so we install
    /// immediately unless a conversion is running.
    @objc func updater(_ updater: SPUUpdater,
                       willInstallUpdateOnQuit item: SUAppcastItem,
                       immediateInstallationBlock: @escaping () -> Void) -> Bool {
        guard !isBusy() else { return false }
        AppDelegate.allowRealQuit = true
        immediateInstallationBlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            AppDelegate.allowRealQuit = false
        }
        return true
    }

    /// The user clicked "Install Update" in Sparkle's dialog. Sparkle is about to
    /// terminate the app, so termination must be allowed or the app retreats to
    /// the menu bar and the install waits for a manual quit.
    @objc func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        AppDelegate.allowRealQuit = true
    }

    @objc func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        AppDelegate.allowRealQuit = true
    }

    /// A relaunch in the middle of a conversion would kill xcodebuild halfway and
    /// lose the run, so a user-started install waits for the conversion to finish.
    @objc func updater(_ updater: SPUUpdater,
                       shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                       untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        guard isBusy() else { return false }
        func waitUntilIdle() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self else { return }
                if self.isBusy() { waitUntilIdle() } else { installHandler() }
            }
        }
        waitUntilIdle()
        return true
    }

    /// An install that fails before relaunch leaves the app running; put back the
    /// normal quit policy so it keeps living in the menu bar.
    @objc func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        AppDelegate.allowRealQuit = false
    }

    /// Ends every cycle. Only a failed one resets the flag, so a successful
    /// install-and-relaunch is not undone before its termination arrives.
    @objc func updater(_ updater: SPUUpdater,
                       didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                       error: Error?) {
        if error != nil { AppDelegate.allowRealQuit = false }
    }
}
