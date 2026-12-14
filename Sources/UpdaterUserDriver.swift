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
    /// The "checking…" sheet while a user-initiated check runs on the key window,
    /// closed by the terminal callback (found / not found / error) or
    /// `dismissUpdateInstallation`.
    private var checkAlert: NSAlert?
    /// The checking scene when there is no window to sheet onto. It floats and
    /// takes no modal session: Sparkle starts the appcast fetch only after
    /// `showUserInitiatedUpdateCheck` returns, so a presentation that waits for
    /// the user holds the check behind its own UI.
    private var checkPanel: CheckProgressPanel?
    /// The check's own cancellation while the panel offers it. Whoever runs it
    /// first empties it, so a click landing after the check ended cannot abort
    /// a finished run.
    private var checkCancellation: (() -> Void)?
    private var downloadTotal: UInt64 = 0
    private var downloadReceived: UInt64 = 0
    /// The terminal-style log panel shown while a download/install runs. Lines
    /// append as Sparkle reports progress, so the scene reads as a terminal
    /// running the update instead of a bare progress bar.
    private let updateLog = UpdateTerminalLog()
    private var logPanel: NSPanel?
    /// The panel's hosting view, kept so the panel can be fitted to the height the
    /// content reports after "Technical details" opens or closes.
    private var logHosting: NSHostingView<UpdateUpgradeSheet>?
    private var logCancellation: (() -> Void)?
    /// Set once the postponed-relaunch line is in the log, so the line is not
    /// appended again on every poll tick.
    private var postponedLogged = false
    /// Sparkle's retry for a quit the app did not take: invoking it sends the
    /// quit again. Kept so a declined quit does not leave the install waiting
    /// on a process that never ends.
    private var retryTermination: (() -> Void)?
    /// The quit-retry budget for the install in progress. It lives outside the
    /// callback because the budget belongs to the install: only a new download
    /// or the session teardown resets it, and the bound holds however often
    /// the callback fires (Sparkle 2.10.1 reports once per install, but a
    /// future re-resolve of the 2.x range could report more).
    private var terminationRetry = TerminationRetryBudget(maxAttempts: UpdaterUserDriver.maxTerminationRetries)
    /// True while a re-sent quit is waiting out its delay, so a second
    /// `showInstallingUpdate` cannot start a parallel retry chain.
    private var terminationRetryScheduled = false
    /// Called when the user answers "skip" or "later" to a found update: the
    /// release it named will not be offered again (skip) or not until the next
    /// check finds it again (later), so the menu's update mark must stop
    /// promising it. Wired by `Updater`, which owns the flag.
    var onDeclineFoundUpdate: (() -> Void)?

    /// Runs an alert modally with the app activated: Sparkle's callbacks can
    /// arrive while the app is menu-bar-only and inactive (a background check
    /// finding an update, a re-sent quit), and an alert from an app that is
    /// not active is easy to miss.
    private func activateAndRunModal(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }

    // MARK: Permission

    func show(_ request: SPUUpdatePermissionRequest,
              reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        let alert = NSAlert()
        alert.messageText = T("updates.permission.title")
        alert.informativeText = T("updates.permission.body")
        alert.addButton(withTitle: T("updates.permission.allow"))
        alert.addButton(withTitle: T("updates.permission.decline"))
        let allowed = activateAndRunModal(alert) == .alertFirstButtonReturn
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: allowed, sendSystemProfile: false))
    }

    // MARK: Update check

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        dismissCheckAlert()
        // A sheet needs a window to hang from. Without one the app is menu-bar
        // only, and the checking state floats instead of running modally: the
        // check Sparkle starts on the line after this returns is what takes it
        // down, so nothing here may wait for the user.
        guard let window = NSApp.keyWindow else {
            presentCheckProgress(cancellation: cancellation)
            return
        }
        let alert = NSAlert()
        alert.messageText = T("updates.checking.title")
        alert.addButton(withTitle: T("updates.checking.cancel"))
        // The same still duck the windowless panel draws, so the check looks the
        // same whichever scene the app had room for.
        alert.accessoryView = UpdateCheckDuck.checking.accessory()
        // Claimed before presenting, on this path as on the panel's: a terminal
        // callback that lands while the scene is coming up must find it to dismiss.
        checkAlert = alert
        alert.beginSheetModal(for: window) { [weak self] response in
            // A terminal callback may already have retired this alert; a click on
            // it then must not cancel a check that has finished.
            guard let self, self.checkAlert === alert else { return }
            self.checkAlert = nil
            if response == .alertFirstButtonReturn { cancellation() }
        }
    }

    // MARK: Checking panel

    /// The narrowest the checking panel may be drawn: below this the spinner,
    /// the copy and Cancel stop reading as one strip.
    static let minimumCheckProgressWidth: CGFloat = 280
    /// The widest it may be drawn, so a wide copy still leaves the corner of the
    /// desktop the user was working in.
    static let maximumCheckProgressWidth: CGFloat = 360

    /// Presents the checking state as a floating panel and returns at once: the
    /// check Sparkle starts after this call is what dismisses it.
    private func presentCheckProgress(cancellation: @escaping () -> Void) {
        let onCancel: () -> Void = { [weak self] in self?.cancelCheckProgress() }
        // Two passes: the copy's own width sets the panel's, then that width
        // decides how tall the copy wraps.
        let ideal = NSHostingView(rootView: CheckProgressContent(width: nil, onCancel: onCancel)).fittingSize
        let width = min(max(ideal.width, Self.minimumCheckProgressWidth), Self.maximumCheckProgressWidth)
        let hosting = NSHostingView(rootView: CheckProgressContent(width: width, onCancel: onCancel).withAppMode())
        let panel = CheckProgressPanel(contentRect: NSRect(x: 0, y: 0,
                                                           width: width,
                                                           height: hosting.fittingSize.height))
        panel.contentView = hosting
        panel.setAccessibilityTitle(T("updates.checking.title"))
        checkCancellation = cancellation
        // Claimed before presenting: a terminal callback that lands while the
        // panel is coming up must find it to take down.
        checkPanel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        Announcer.say(T("updates.checking.title"))
    }

    /// Runs the check's cancellation once, then takes the panel down. A click that
    /// lands after a terminal callback retired the panel finds nothing to spend,
    /// so a finished check is not cancelled.
    private func cancelCheckProgress() {
        guard let cancellation = checkCancellation else { return }
        checkCancellation = nil
        dismissCheckAlert()
        cancellation()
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
        alert.accessoryView = UpdateCheckDuck.found.accessory()
        switch activateAndRunModal(alert) {
        case .alertFirstButtonReturn:
            // The user chose this release, so the scene can name it. A declined
            // prompt names nothing: whatever runs later is a background download.
            updateLog.setTargetVersion(version)
            reply(.install)
        case .alertThirdButtonReturn:
            updateLog.setTargetVersion(nil)
            onDeclineFoundUpdate?()
            reply(.skip)
        default:
            updateLog.setTargetVersion(nil)
            onDeclineFoundUpdate?()
            reply(.dismiss)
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
        alert.accessoryView = UpdateCheckDuck.notFound.accessory()
        activateAndRunModal(alert)
    }

    func showUpdaterError(_ error: Error) async {
        dismissCheckAlert()
        dismissProgress()
        let alert = NSAlert()
        alert.messageText = T("updates.error.title")
        alert.informativeText = T("updates.error.body", error.localizedDescription)
        alert.addButton(withTitle: T("updates.ok"))
        alert.accessoryView = UpdateCheckDuck.failed.accessory()
        activateAndRunModal(alert)
    }

    // MARK: Download & extract
    //
    // The download and extraction phases render as the gear-bay sheet: the step's
    // name, a progress bar, and the duck being kitted out. The terminal lines are
    // still buffered — they live behind the sheet's "Technical details" fold, so
    // the byte counts are one click away instead of being the whole panel.
    // `showRelaunchPostponed` moves the scene to its waiting step when Sparkle
    // defers the relaunch, so a postponed restart says so instead of sitting
    // silent.

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        dismissProgress()
        downloadTotal = 0
        downloadReceived = 0
        resetTerminationRetry()
        updateLog.reset()
        updateLog.setPhase(.downloading)
        updateLog.append(T("updates.log.download"))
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
        updateLog.setPhase(.extracting)
        updateLog.append(T("updates.log.extracting"))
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
        reply(activateAndRunModal(alert) == .alertFirstButtonReturn ? .install : .dismiss)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool,
                              retryTerminatingApplication: @escaping () -> Void) {
        updateLog.setCanCancel(false)
        logCancellation = nil
        if applicationTerminated {
            resetTerminationRetry()
            updateLog.setPhase(.installing)
            updateLog.append(T("updates.log.installing"))
        } else {
            // The quit was declined or delayed, and Sparkle's installer waits for
            // this process to end before it installs — with no end in sight that
            // reads as a restart button that does nothing. Re-send the quit a
            // bounded number of times; past that the update installs when the
            // app quits on its own, which the log says.
            //
            // Sparkle 2.10.1 reports this once per install: a re-sent quit is
            // re-purposed into another terminate Apple event, not another
            // report. The budget still belongs to the install rather than this
            // callback, so the bound holds however often it fires, and only
            // the first report announces the retry.
            retryTermination = retryTerminatingApplication
            updateLog.setPhase(.retryingQuit)
            if terminationRetry.isFirstReport {
                updateLog.append(T("updates.log.installing"))
                updateLog.append(T("updates.log.quit_retry"))
                if logPanel == nil, updateLog.isRunning {
                    presentLogPanel(forceFloat: true)
                }
            }
            scheduleTerminationRetry()
        }
        // The install needs one scene, and it has to be the log panel: floated, so
        // no other sheet owns it. A plain alert is not an option here — AppKit adds
        // an OK button to a buttonless alert, and that button would close the only
        // thing saying the update is still installing.
        guard logPanel == nil else { return }
        presentLogPanel(forceFloat: true)
    }

    /// How long to wait before asking a still-running app to quit again.
    static let terminationRetryDelay: TimeInterval = 5
    /// How many times one install re-sends the quit before giving up and
    /// letting the update install when the app quits on its own.
    static let maxTerminationRetries = 3

    /// Whether an install that has re-sent the quit `attempt` times may send it
    /// once more. Pure, so a test pins the budget.
    static func shouldRetryTermination(attempt: Int, maxAttempts: Int) -> Bool {
        attempt < maxAttempts
    }

    /// What one quit re-send may do next.
    enum TerminationAttempt: Equatable {
        /// The budget has an attempt left: send the quit again.
        case resend
        /// The budget just ran out: nothing more goes out, and this is the one
        /// caller that says the update installs on quit.
        case spentNow
        /// The budget was already spent: nothing goes out and nothing is said
        /// again.
        case alreadySpent
    }

    /// The quit-retry budget for the install in progress.
    ///
    /// The count belongs to the install, not to the callback: Sparkle 2.10.1
    /// fires `showInstallingUpdate` once per install, and even if a future
    /// Sparkle re-resolve reported it again per re-sent quit, a per-callback
    /// count would restart itself and the bound would never run out. The only
    /// thing that resets it is a new install's own download or the end of the
    /// update session.
    struct TerminationRetryBudget: Equatable {
        let maxAttempts: Int
        /// Quit re-sends taken for the install in progress.
        private(set) var attempts = 0
        /// True once the budget ran out, so the closing line is logged once and
        /// no later report arms another retry.
        private(set) var spent = false

        init(maxAttempts: Int) { self.maxAttempts = maxAttempts }

        /// Whether a still-running report opens the chain — the only one that
        /// announces why the quit is being re-sent.
        var isFirstReport: Bool { attempts == 0 && !spent }

        /// Spends the next quit re-send, or reports the budget as spent.
        mutating func takeAttempt() -> TerminationAttempt {
            if spent { return .alreadySpent }
            guard UpdaterUserDriver.shouldRetryTermination(attempt: attempts, maxAttempts: maxAttempts) else {
                spent = true
                return .spentNow
            }
            attempts += 1
            return .resend
        }

        /// Starts over: the next report belongs to a new install.
        mutating func reset() {
            attempts = 0
            spent = false
        }
    }

    /// Drops any pending quit retry: the install it belonged to is over.
    private func resetTerminationRetry() {
        retryTermination = nil
        terminationRetry.reset()
        terminationRetryScheduled = false
    }

    /// Re-sends the quit to a still-running app until the retry budget is spent.
    /// Each retry goes through Sparkle's own handler, which restarts stage 2 and
    /// reports this install again; the budget keeps that from looping, and the
    /// last line says what happens instead.
    private func scheduleTerminationRetry() {
        guard !terminationRetryScheduled, retryTermination != nil else { return }
        switch terminationRetry.takeAttempt() {
        case .resend:
            break
        case .spentNow:
            retryTermination = nil
            // The download installs when the app quits, so the run is over: the
            // panel stops promising a relaunch and its done button comes back.
            updateLog.setPhase(.installsOnQuit)
            updateLog.finish(T("updates.log.installs_on_quit"))
            return
        case .alreadySpent:
            retryTermination = nil
            return
        }
        terminationRetryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.terminationRetryDelay) { [weak self] in
            guard let self else { return }
            self.terminationRetryScheduled = false
            guard let retry = self.retryTermination else { return }
            retry()
            self.scheduleTerminationRetry()
        }
    }

    /// Called by `Updater` when Sparkle postpones the relaunch because work is
    /// running: the log says the app is waiting instead of appearing stuck. On the
    /// manual path the ready prompt already dismissed the panel, so re-present it
    /// — floated, since the plain installing alert may be sheeted on the key window.
    func showRelaunchPostponed(_ postponed: Bool) {
        guard postponed else {
            postponedLogged = false
            // The work it was waiting for is done, so the install is under way
            // again: the scene returns from its waiting step.
            updateLog.setPhase(.installing)
            return
        }
        guard !postponedLogged else { return }
        postponedLogged = true
        updateLog.setPhase(.waitingForWork)
        updateLog.append(T("updates.log.waiting"))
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
        updateLog.setPhase(.installsOnQuit)
        updateLog.finish(T("updates.log.installs_on_quit"))
        // The app stays running and installs at quit, so say so on screen even
        // when the ready prompt had dismissed the panel on the manual path.
        if logPanel == nil {
            presentLogPanel(forceFloat: true)
        }
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool) async {
        dismissCheckAlert()
        updateLog.setPhase(.done)
        updateLog.finish(T("updates.log.done"))
        let alert = NSAlert()
        alert.messageText = T("updates.installed.title")
        alert.addButton(withTitle: T("updates.ok"))
        activateAndRunModal(alert)
    }

    // MARK: Teardown

    func dismissUpdateInstallation() {
        dismissCheckAlert()
        dismissProgress()
        resetTerminationRetry()
        updateLog.finish()
        // The session and the release it named are both over: a later background
        // download must not wear the version of an update the user declined.
        updateLog.setTargetVersion(nil)
        // The update session is over, so the download's cancellation goes with it:
        // this is the teardown that owns it, since a panel's own teardown does not.
        logCancellation = nil
    }

    /// Takes down whichever checking scene is up: the floating panel, the sheet, or
    /// both. Every terminal callback runs through here, so it drops the check's
    /// cancellation without running it: the check reached its own end.
    private func dismissCheckAlert() {
        checkCancellation = nil
        if let panel = checkPanel {
            // Cleared first, so nothing below can dismiss it a second time.
            checkPanel = nil
            panel.orderOut(nil)
        }
        guard let alert = checkAlert else { return }
        // Cleared first: ending the sheet re-enters the completion handler above,
        // which must find nothing to speak for.
        checkAlert = nil
        if let parent = alert.window.sheetParent {
            parent.endSheet(alert.window)
        }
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
        let sheet = UpdateUpgradeSheet(log: updateLog,
                                       onCancel: { [weak self] in self?.logCancellation?() },
                                       onDone: { [weak self] in self?.dismissLogPanel() },
                                       onHeightChange: { [weak self] height in self?.fitLogPanel(to: height) })
        let hosting = NSHostingView(rootView: sheet)
        // Size the panel to its content, then fit that inside the window it will be
        // sheeted on. A fixed 600pt panel is wider than Setup (540) and the intro and
        // what's-new windows (560), which is where the sheet used to hang over the
        // edge of its parent.
        let fitting = hosting.fittingSize
        let host = forceFloat ? nil : NSApp.keyWindow
        let width = Self.logPanelWidth(content: fitting.width, host: host?.contentLayoutRect.width)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: max(fitting.height, 300)),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = T("updates.upgrade.title")
        panel.contentView = hosting
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        if let host {
            host.beginSheet(panel)
        } else {
            // No window to attach to (a background check), or a sheet already owns
            // the key window: float the panel instead.
            panel.center()
            panel.makeKeyAndOrderFront(nil)
        }
        logPanel = panel
        logHosting = hosting
    }

    /// Grows or shrinks the panel to the height its content reports. The content
    /// measures itself after every layout, so opening "Technical details" fits
    /// instead of clipping; the 300 pt floor stops a short phase from making the
    /// panel jump on every progress tick.
    private func fitLogPanel(to contentHeight: CGFloat) {
        guard let panel = logPanel else { return }
        let height = max(contentHeight, 300)
        guard abs(panel.contentLayoutRect.height - height) > 1 else { return }
        let width = panel.contentLayoutRect.width
        // Applied on the next runloop: a size change from inside the layout pass
        // that reported it re-enters SwiftUI's layout mid-update.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.logPanel === panel else { return }
            panel.setContentSize(NSSize(width: width, height: height))
        }
    }

    /// The narrowest the log panel may be drawn. Below this the line grid and the
    /// button row stop reading, so the panel stays put and hangs over the edge of a
    /// window narrower than this rather than becoming useless.
    static let minimumLogPanelWidth: CGFloat = 420

    /// The width to give the log panel: its own content, capped so it leaves the
    /// window it sheets onto some margin. `host` is nil for a floated panel, which
    /// has no parent to fit inside.
    static func logPanelWidth(content: CGFloat, host: CGFloat?) -> CGFloat {
        let room = host.map { $0 - Theme.Space.xxl } ?? content
        return max(minimumLogPanelWidth, min(content, room))
    }

    private func dismissLogPanel() {
        if let panel = logPanel {
            if let parent = panel.sheetParent { parent.endSheet(panel) }
            panel.orderOut(nil)
        }
        logPanel = nil
        logHosting = nil
        // The download's cancellation outlives this panel, and presenting a panel
        // dismisses whatever was up first: dropping it here would leave the download
        // panel's cancel button wired to nothing. It is dropped where the download
        // itself ends instead — extraction, install, a closed panel, or the teardown
        // of the whole update session.
    }
}

/// The checking scene when the app has no window to sheet onto: a borderless panel
/// that floats above the app. It can become key so its Cancel button answers Esc,
/// and it deliberately takes no modal session — Sparkle starts the appcast fetch
/// only after `showUserInitiatedUpdateCheck` returns, so a session here would hold
/// the check behind its own UI. Borderless, so there is no titlebar copy to keep in
/// step with the one inside, and no close button to compete with Cancel.
private final class CheckProgressPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless],
                   backing: .buffered,
                   defer: false)
        // Shown, hidden and shown again for the next check: AppKit must not release it.
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var canBecomeKey: Bool { true }
}

/// The checking panel's content: the duck listening to the feed, the copy saying
/// what runs, and the one way out. It fades in when it appears and leaves at once,
/// because the check's own result is the next thing the user sees.
private struct CheckProgressContent: View {
    /// The width the copy wraps inside, or nil to measure it on one line.
    let width: CGFloat?
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        HStack(spacing: Theme.Space.md) {
            HStack(spacing: Theme.Space.sm) {
                // The same scene the upgrade sheet draws, at badge size: the duck
                // and its radar, not a spinner that says nothing about what runs.
                UpdateUpgradeScene(phase: .checking, progress: nil, targetVersion: nil, layout: .compact)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                            .fill(Theme.Colors.surfaceElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                                    .strokeBorder(Theme.Colors.hairline, lineWidth: 1)))
                    // The copy beside it already says a check is running.
                    .accessibilityHidden(true)
                CopyText("updates.checking.title")
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.sm)
            Button(action: onCancel) {
                CopyText("updates.checking.cancel")
            }
            .buttonStyle(.raycastTertiary)
            .keyboardShortcut(.cancelAction)
        }
        .padding(Theme.Space.lg)
        .frame(width: width)
        // Solid, not glass: over an arbitrary desktop the copy's contrast is then
        // the surface's to guarantee.
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                        .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        )
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion, reduced: nil)) {
                appeared = true
            }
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
        logHosting = nil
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
    /// Which step of the update the scene draws. The driver moves it as Sparkle
    /// reports; the sheet renders it and nothing else.
    @Published private(set) var phase: UpdateUpgradePhase = .downloading
    /// The fraction the progress bar draws while a size is known: bytes on the
    /// download, files on the extraction. Nil while nothing is measured, so the
    /// sheet can show its indeterminate bar instead of a false 0%.
    @Published private(set) var progressFraction: Double?
    /// The release being installed, named by the check. Nil for a background
    /// download that never asked: the scene then shows no version stamp at all.
    @Published private(set) var targetVersion: String?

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
        phase = .downloading
        // A new download has measured nothing yet, and the release it installs is
        // already known: the version stamp outlives the log it was set for.
        progressFraction = nil
    }

    func setCanCancel(_ value: Bool) {
        canCancel = value
    }

    /// Moves the scene to `newPhase`. A repeat of the phase already showing is
    /// ignored: a retry report that lands on `.retryingQuit` twice must not replay
    /// the badge's single tap.
    func setPhase(_ newPhase: UpdateUpgradePhase) {
        guard phase != newPhase else { return }
        phase = newPhase
        // Each step starts with nothing measured. Extraction reports its own as it
        // goes; the install and every later step have no fraction at all.
        progressFraction = nil
    }

    /// The release the update will install, named by the check that found it.
    func setTargetVersion(_ version: String?) {
        targetVersion = version
    }

    func append(_ line: String) {
        lines.append(line)
        if lines.count > Self.capacity { lines.removeFirst(lines.count - Self.capacity) }
    }

    /// Updates the in-place progress line, at most once per percent so the log
    /// does not flood with one line per chunk. The fraction is clamped first: a
    /// NaN or an infinity reaching `Int(_ * 100)` traps, and both producers are
    /// divisions that can produce one.
    func setProgress(_ fraction: Double) {
        let value = PercentLoader.clamped(fraction)
        progressFraction = value
        let percent = Int(value * 100)
        guard percent != lastPercent else { return }
        lastPercent = percent
        progressLine = T("updates.log.progress", NSString(string: String(percent)))
    }

    func clearProgress() {
        progressLine = nil
        lastPercent = -1
        progressFraction = nil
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
