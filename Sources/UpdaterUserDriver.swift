import AppKit
import Sparkle

/// Sparkle's own update windows, replaced by alerts whose copy this app owns.
/// The stock "no update found" alert prints the feed's newest version next to
/// the running one, which reads as a contradiction on a local beta (running
/// 3.0.4-beta while the feed's newest is 3.0.2); these alerts name only what the
/// user needs: the running version when up to date, the new version when not.
///
/// Every callback arrives on the main actor (the protocol is UI-actor), so
/// plain `NSAlert`s are safe. The beta channel is not a driver concern: the
/// feed choice happens in `Updater.feedURLString(for:)`, which returns the beta
/// feed only while the beta toggle is on.
final class UpdaterUserDriver: NSObject, SPUUserDriver {
    /// The "checking…" alert while a user-initiated check runs, closed by the
    /// terminal callback (found / not found / error) or `dismissUpdateInstallation`.
    private var checkAlert: NSAlert?
    /// The download/extract progress alert, same lifecycle.
    private var progressAlert: NSAlert?
    private var progressBar: NSProgressIndicator?
    private var downloadTotal: UInt64 = 0
    private var downloadReceived: UInt64 = 0

    // MARK: Permission

    func show(_ request: SPUUpdatePermissionRequest,
              reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        let alert = NSAlert()
        alert.messageText = T("updates.permission.title")
        alert.informativeText = T("updates.permission.body")
        alert.addButton(withTitle: T("updates.permission.allow"))
        alert.addButton(withTitle: T("updates.permission.decline"))
        let allowed = alert.runModal() == .alertFirstButtonReturn
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: allowed, sendSystemProfile: false))
    }

    // MARK: Update check

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        dismissCheckAlert()
        let alert = NSAlert()
        alert.messageText = T("updates.checking.title")
        alert.addButton(withTitle: T("updates.checking.cancel"))
        presentSheet(alert) { _ in cancellation() }
        checkAlert = alert
    }

    // MARK: Update found

    func showUpdateFound(with appcastItem: SUAppcastItem,
                         state: SPUUserUpdateState,
                         reply: @escaping (SPUUserUpdateChoice) -> Void) {
        dismissCheckAlert()
        dismissProgress()
        let version = appcastItem.displayVersionString
        let alert = NSAlert()
        alert.messageText = T("updates.found.title")
        alert.informativeText = T("updates.found.body", version)
        alert.addButton(withTitle: T("updates.found.install"))
        alert.addButton(withTitle: T("updates.found.later"))
        alert.addButton(withTitle: T("updates.found.skip"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: reply(.install)
        case .alertThirdButtonReturn: reply(.skip)
        default: reply(.dismiss)
        }
    }

    /// Release notes are linked from the appcast, not embedded; the GitHub
    /// release page carries them, so there is nothing extra to show here.
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

    // MARK: No update / error

    /// The one the stock UI got wrong: name only the running version, never the
    /// feed's, so a local beta does not read as "3.0.2 is newest" while running
    /// a newer one.
    func showUpdateNotFoundWithError(_ error: Error) async {
        dismissCheckAlert()
        let running = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let alert = NSAlert()
        alert.messageText = T("updates.not_found.title")
        alert.informativeText = T("updates.not_found.body", running)
        alert.addButton(withTitle: T("updates.ok"))
        alert.runModal()
    }

    func showUpdaterError(_ error: Error) async {
        dismissCheckAlert()
        dismissProgress()
        let alert = NSAlert()
        alert.messageText = T("updates.error.title")
        alert.informativeText = T("updates.error.body", error.localizedDescription)
        alert.addButton(withTitle: T("updates.ok"))
        alert.runModal()
    }

    // MARK: Download & extract

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        dismissProgress()
        downloadTotal = 0
        downloadReceived = 0
        let bar = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 220, height: 12))
        bar.isIndeterminate = true
        bar.startAnimation(nil)
        let alert = NSAlert()
        alert.messageText = T("updates.download.title")
        alert.accessoryView = bar
        alert.addButton(withTitle: T("updates.download.cancel"))
        presentSheet(alert) { _ in cancellation() }
        progressAlert = alert
        progressBar = bar
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        downloadTotal = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        downloadReceived += length
        updateProgressBar()
    }

    func showDownloadDidStartExtractingUpdate() {
        progressBar?.isIndeterminate = true
        progressBar?.startAnimation(nil)
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        progressBar?.isIndeterminate = false
        progressBar?.doubleValue = progress
    }

    private func updateProgressBar() {
        guard downloadTotal > 0 else { return }
        progressBar?.isIndeterminate = false
        progressBar?.doubleValue = min(1, Double(downloadReceived) / Double(downloadTotal))
    }

    // MARK: Install

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        dismissProgress()
        let alert = NSAlert()
        alert.messageText = T("updates.ready.title")
        alert.informativeText = T("updates.ready.body")
        alert.addButton(withTitle: T("updates.ready.install"))
        alert.addButton(withTitle: T("updates.ready.later"))
        reply(alert.runModal() == .alertFirstButtonReturn ? .install : .dismiss)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool,
                              retryTerminatingApplication: @escaping () -> Void) {
        dismissProgress()
        let alert = NSAlert()
        alert.messageText = T("updates.installing.title")
        presentSheet(alert)
        checkAlert = alert
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool) async {
        dismissCheckAlert()
        let alert = NSAlert()
        alert.messageText = T("updates.installed.title")
        alert.addButton(withTitle: T("updates.ok"))
        alert.runModal()
    }

    // MARK: Teardown

    func dismissUpdateInstallation() {
        dismissCheckAlert()
        dismissProgress()
    }

    /// Sheets need a window; without one the alert is skipped and the
    /// completion handler runs at once so Sparkle never waits on invisible UI.
    private func presentSheet(_ alert: NSAlert,
                              completion: ((NSApplication.ModalResponse) -> Void)? = nil) {
        if let window = NSApp.keyWindow {
            alert.beginSheetModal(for: window, completionHandler: completion)
        } else {
            completion?(.alertFirstButtonReturn)
        }
    }

    private func dismissCheckAlert() {
        if let window = checkAlert?.window { window.endSheet(window) }
        checkAlert = nil
    }

    private func dismissProgress() {
        if let window = progressAlert?.window { window.endSheet(window) }
        progressAlert = nil
        progressBar = nil
    }
}
