import AppKit
import SwiftUI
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
    private var downloadTotal: UInt64 = 0
    private var downloadReceived: UInt64 = 0
    /// The terminal-style log panel shown while a download/install runs. Lines
    /// append as Sparkle reports progress, so the scene reads as a terminal
    /// running the update instead of a bare progress bar.
    private let updateLog = UpdateTerminalLog()
    private var logPanel: NSPanel?
    private var logCancellation: (() -> Void)?
    /// Set once the postponed-relaunch line is in the log, so the line is not
    /// appended again on every poll tick.
    private var postponedLogged = false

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
    //
    // The download and extraction phases render as a terminal log panel: one line
    // per phase, plus an in-place "$ Downloaded N%" line that updates as bytes
    // arrive. `showRelaunchPostponed` adds the "waiting for background work" line
    // when Sparkle defers the relaunch, so a postponed restart says so on screen
    // instead of sitting silent.

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        dismissProgress()
        downloadTotal = 0
        downloadReceived = 0
        updateLog.reset()
        updateLog.append("$ " + T("updates.log.download"))
        logCancellation = cancellation
        presentLogPanel()
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        downloadTotal = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        downloadReceived += length
        if downloadTotal > 0 {
            updateLog.setProgress(min(1, Double(downloadReceived) / Double(downloadTotal)))
        }
    }

    func showDownloadDidStartExtractingUpdate() {
        updateLog.clearProgress()
        // The download is done: its cancellation is spent, so drop the closure
        // itself — no code path may fire it again — and the panel must not keep
        // offering a live-looking cancel button through extraction/install.
        updateLog.setCanCancel(false)
        logCancellation = nil
        updateLog.append("$ " + T("updates.log.extracting"))
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        updateLog.setProgress(progress)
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
        updateLog.setCanCancel(false)
        logCancellation = nil
        updateLog.append("$ " + T("updates.log.installing"))
        // The log panel carries the scene when there is one; without a window the
        // plain alert still says what is happening.
        guard logPanel == nil else { return }
        let alert = NSAlert()
        alert.messageText = T("updates.installing.title")
        presentSheet(alert)
        checkAlert = alert
    }

    /// Called by `Updater` when Sparkle postpones the relaunch because work is
    /// running: the log says the app is waiting instead of appearing stuck. On the
    /// manual path the ready prompt already dismissed the panel, so re-present it
    /// — floated, since the plain installing alert may be sheeted on the key window.
    func showRelaunchPostponed(_ postponed: Bool) {
        guard postponed else {
            postponedLogged = false
            return
        }
        guard !postponedLogged else { return }
        postponedLogged = true
        updateLog.append("$ " + T("updates.log.waiting"))
        if logPanel == nil, updateLog.isRunning {
            presentLogPanel(forceFloat: true)
        }
    }

    /// Called by `Updater` when the postponed relaunch gave up waiting: Sparkle
    /// installs the download when the app quits, so nothing else is coming on its
    /// own. The log says that and ends the run, which is also what re-enables the
    /// panel's done button — a panel left running would keep it disabled with
    /// "then relaunching…" on the last line, and no relaunch on the way.
    func showRelaunchDeferredToQuit() {
        postponedLogged = false
        updateLog.finish("$ " + T("updates.log.installs_on_quit"))
        // The app stays running and installs at quit, so say so on screen even
        // when the ready prompt had dismissed the panel on the manual path.
        if logPanel == nil {
            presentLogPanel(forceFloat: true)
        }
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool) async {
        dismissCheckAlert()
        updateLog.finish("$ " + T("updates.log.done"))
        let alert = NSAlert()
        alert.messageText = T("updates.installed.title")
        alert.addButton(withTitle: T("updates.ok"))
        alert.runModal()
    }

    // MARK: Teardown

    func dismissUpdateInstallation() {
        dismissCheckAlert()
        dismissProgress()
        updateLog.finish()
        // The update session is over, so the download's cancellation goes with it:
        // this is the teardown that owns it, since a panel's own teardown does not.
        logCancellation = nil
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
        dismissLogPanel()
    }

    // MARK: Terminal log panel

    /// Presents the log panel. Sheeted on the key window by default; `forceFloat`
    /// floats it instead, for when another sheet (the installing alert) may already
    /// own the key window's sheet stack.
    private func presentLogPanel(forceFloat: Bool = false) {
        dismissLogPanel()
        let sheet = UpdateLogSheet(log: updateLog,
                                   onCancel: { [weak self] in self?.logCancellation?() },
                                   onDone: { [weak self] in self?.dismissLogPanel() })
        let hosting = NSHostingView(rootView: sheet)
        // Size the panel to the content rather than a fixed rect, so the floated
        // log has no dead margins around it (a sheeted panel sizes itself anyway).
        let fitting = hosting.fittingSize
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: max(fitting.height, 300)),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = T("updates.log.title")
        panel.contentView = hosting
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        if !forceFloat, let window = NSApp.keyWindow {
            window.beginSheet(panel)
        } else {
            // No window to attach to (a background check), or a sheet already owns
            // the key window: float the panel instead.
            panel.center()
            panel.makeKeyAndOrderFront(nil)
        }
        logPanel = panel
    }

    private func dismissLogPanel() {
        if let panel = logPanel {
            if let parent = panel.sheetParent { parent.endSheet(panel) }
            panel.orderOut(nil)
        }
        logPanel = nil
        // The download's cancellation outlives this panel, and presenting a panel
        // dismisses whatever was up first: dropping it here would leave the download
        // panel's cancel button wired to nothing. It is dropped where the download
        // itself ends instead — extraction, install, a closed panel, or the teardown
        // of the whole update session.
    }

    /// The panel's content: the terminal log plus the cancel/done buttons. Observes
    /// the log so new lines render as they arrive.
    private struct UpdateLogSheet: View {
        @ObservedObject var log: UpdateTerminalLog
        let onCancel: () -> Void
        let onDone: () -> Void

        var body: some View {
            // The cancel button only while the download can still be cancelled:
            // past extraction/install the Sparkle cancellation closure is spent.
            let canCancel = log.canOfferCancel
            return TerminalLogPanel(title: T("updates.log.title"),
                                    lines: log.displayLines,
                                    isRunning: log.isRunning,
                                    cancelTitle: canCancel ? T("updates.download.cancel") : nil,
                                    onCancel: canCancel ? onCancel : nil,
                                    onDone: onDone)
        }
    }
}

/// A panel that had no window to sheet onto floats, and a floating panel can be
/// closed by the user. Closing it hides the scene, not the download: Sparkle keeps
/// going and installs when it is done. Clearing the reference here is what keeps
/// the closed panel from reading as still on screen — `showInstallingUpdate` skips
/// its plain alert whenever `logPanel` is set, so a stale one would leave the
/// install with no UI at all.
extension UpdaterUserDriver: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === logPanel else { return }
        logPanel = nil
        logCancellation = nil
    }
}

/// The buffer behind the update terminal panel: the lines Sparkle reports as the
/// install progresses, plus an in-place progress line while bytes download. Pure
/// buffer — the panel renders `displayLines` through `TerminalLogView`.
@MainActor
final class UpdateTerminalLog: ObservableObject {
    /// Cap so a long session stays cheap to render; old lines drop off the front.
    private static let capacity = 400

    @Published private(set) var lines: [String] = []
    @Published private(set) var isRunning = false
    /// The live progress line, rendered after `lines` and replaced as bytes arrive.
    @Published private(set) var progressLine: String?
    /// Whether the panel may still offer cancel. True only while the download runs:
    /// past extraction/install Sparkle's download cancellation is spent, so the
    /// button must disappear rather than look live.
    @Published private(set) var canCancel = false

    /// Whether the panel may offer cancel right now: only while the run is in
    /// flight and the download phase has not ended. Pure rule, so tests pin it.
    var canOfferCancel: Bool { isRunning && canCancel }

    private var lastPercent = -1

    func reset() {
        lines = []
        progressLine = nil
        lastPercent = -1
        isRunning = true
        canCancel = true
    }

    func setCanCancel(_ value: Bool) {
        canCancel = value
    }

    func append(_ line: String) {
        lines.append(line)
        if lines.count > Self.capacity { lines.removeFirst(lines.count - Self.capacity) }
    }

    /// Updates the in-place progress line, at most once per percent so the log
    /// does not flood with one line per chunk.
    func setProgress(_ fraction: Double) {
        let percent = Int(fraction * 100)
        guard percent != lastPercent else { return }
        lastPercent = percent
        progressLine = T("updates.log.progress", NSString(string: String(percent)))
    }

    func clearProgress() {
        progressLine = nil
        lastPercent = -1
    }

    func finish(_ line: String? = nil) {
        if let line { append(line) }
        progressLine = nil
        isRunning = false
    }

    /// What the panel renders: the buffered lines plus the live progress line.
    var displayLines: [String] {
        if let progressLine { lines + [progressLine] } else { lines }
    }
}
