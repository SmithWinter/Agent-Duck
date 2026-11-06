import Sparkle
import SwiftUI

/// App self-updating, via Sparkle 2. Feed, public key, and automatic
/// checks are configured in Info.plist pointing to SmithWinter/Vibeduck.
///
/// Sparkle asks permission once on first launch before checking, then checks
/// periodically in the background and presents native update UI.
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = Updater()

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)

    /// Set at launch to report whether a conversion is in flight. An update
    /// that relaunches the app mid-convert would kill xcodebuild halfway.
    var isBusy: () -> Bool = { false }

    private override init() {
        super.init()
        _ = controller   // starts the updater and its background checks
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

    /// Settings "Check for Updates" — triggers Sparkle's native update UI.
    func checkForUpdates() {
        controller.updater.checkForUpdates()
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
}
