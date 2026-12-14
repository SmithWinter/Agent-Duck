import SwiftUI
import AppKit
import ServiceManagement
import Combine
import UserNotifications

/// Whether this process is the host of the unit tests. The host still launches
/// with its real scenes, so startup work that touches the disk, the network or
/// the user's login items must be skipped while it runs.
enum TestHost {
    static var isRunning: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}

/// Keeps the test host's window frames and restoration state out of the app's
/// persistent defaults. AppKit writes frame autosave entries into the bundle's
/// preferences, which under tests are the user's real ones, so a window that the
/// host shows must not autosave or restore.
struct TestHostWindowGuard: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if TestHost.isRunning {
            content.background(WindowPersistenceGuard())
        } else {
            content
        }
    }
}

private struct WindowPersistenceGuard: NSViewRepresentable {
    func makeNSView(context: Context) -> GuardView { GuardView() }

    func updateNSView(_ view: GuardView, context: Context) {}

    final class GuardView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isRestorable = false
            window.setFrameAutosaveName("")
        }
    }
}

/// Turns on macOS native window tabbing so Cmd+T / the tab bar work. SwiftUI
/// leaves `allowsAutomaticWindowTabbing` off by default, which disables Cmd+T.
/// Also owns the quit policy: Quit (⌘Q, the Dock, the menu bar) quits, and closing
/// the last window leaves the app in the menu bar.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        if TestHost.isRunning {
            // Registered defaults live in memory only: quitting keeps no windows to restore.
            UserDefaults.standard.register(defaults: ["NSQuitAlwaysKeepsWindows": false])
        }
    }

    /// Launch work lives here, not on the window: the app often starts with no
    /// window at all (at login, or relaunched after the last window was closed
    /// while the menu-bar item kept it running), and the background timers and
    /// store-page handler are needed either way.
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !TestHost.isRunning else { return }
        VibeduckApp.bootstrap()
    }

    /// Quit terminates, and asks first when a conversion or batch is running.
    /// Logout, restart and shutdown always terminate, or the app would block the
    /// whole logout.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if Self.isSystemEnding { return .terminateNow }
        if Self.takeRelaunchConfirmation() { return .terminateNow }
        return Self.confirmQuitIfRunning() ? .terminateNow : .terminateCancel
    }

    /// Set by a relaunch that has already asked about the running work, and cancelled it.
    /// The quit that relaunch starts reads it once and skips the question, so the same
    /// work is never confirmed twice.
    static var relaunchConfirmed = false

    /// Reads and clears the relaunch's one-shot confirmation. True only once per relaunch.
    static func takeRelaunchConfirmation() -> Bool {
        defer { relaunchConfirmed = false }
        return relaunchConfirmed
    }

    /// Whether the app may quit now. Nothing running means yes at once. Otherwise
    /// the user is asked, and confirming cancels that work through its own cancel
    /// paths before it returns true. Quit and the relaunch paths share this check.
    /// Relaunches call it before they start the new copy, so declining leaves one
    /// copy running.
    static func confirmQuitIfRunning() -> Bool {
        let vm = ConverterViewModel.shared
        let queue = ConversionQueue.shared
        // The same predicate the update relaunch waits on (`vm.isBusy`), so a quit
        // Sparkle sends after that wait never meets a second question here — that
        // mismatch is what left an install hanging on a declined quit. A re-sign
        // counts too: it swaps installed bundles, and killing it mid-run leaves its
        // staging folder behind (the launch sweep clears it, but the user should
        // still be asked first).
        guard vm.isBusy else { return true }

        // The quit can arrive from Sparkle's install while the app is
        // menu-bar-only and inactive, so the question has to come forward.
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = T("quit.running.message")
        alert.informativeText = T("quit.running.informative")
        alert.addButton(withTitle: T("quit.running.confirm"))
        alert.addButton(withTitle: T("import.action.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        queue.cancel()
        if vm.hasActiveAttempt { vm.cancel() }
        ExtensionUpdater.cancelAllRunningUpdates()
        WebStoreDownloadState.shared.cancel()
        BulkActions.shared.cancelRunning()
        return true
    }

    /// Closing the last window leaves the app in the menu bar, where the background
    /// timers (store updates, health scans) keep running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Whether the Apple event asking to quit is a logout, restart or shutdown.
    private static var isSystemEnding: Bool {
        guard let why = NSAppleEventManager.shared().currentAppleEvent?
            .attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))?.enumCodeValue else { return false }
        return [UInt32(kAELogOut), UInt32(kAEReallyLogOut),
                UInt32(kAERestart), UInt32(kAEShowRestartDialog),
                UInt32(kAEShutDown), UInt32(kAEShowShutdownDialog)].contains(why)
    }

    /// Last hook before the process exits (real quit, or an update relaunch):
    /// stop every child process group, so no node or xcodebuild outlives the app,
    /// and close what's left.
    func applicationWillTerminate(_ notification: Notification) {
        ProcessSupervisor.shared.terminateAll(wait: 2)
        for w in NSApp.windows { w.close() }
    }

    /// Reopen (a Dock double-click, Finder or Spotlight): bring the main window
    /// back and forward here rather than leaving it to the default path.
    ///
    /// The default reopen does not order front a window SwiftUI keeps but the
    /// user closed, and the activation it performs arrives while the app is still
    /// `.accessory`. The presentation hold keeps the policy `.regular` until the
    /// window is actually back, so the `didBecomeActive` it triggers cannot take
    /// the policy down mid-restore.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        ActivationPolicy.beginPresentation()
        // A hidden app (Cmd+H) has no Dock icon, but a Finder or Spotlight
        // relaunch reaches here. Only the default path unhides it — returning
        // false would order front a window of an app that stays hidden. The
        // hold is already set, so the default restore cannot be taken down
        // mid-flight either.
        guard !NSApp.isHidden else { return true }
        // No window and no captured action that could create one: the system's
        // own reopen is the only way back.
        guard MainWindow.mainWindow() != nil else { return true }
        MainWindow.show()
        return false
    }

    /// vibeduck:// URLs land here, NOT on SwiftUI's .onOpenURL: that modifier
    /// lives on the window's view, so with the window closed and the process
    /// alive (menu-bar item still running) it never fires and store installs would hang.
    /// URLs arriving before the app wires up `openURLHandler` are buffered.
    static var openURLHandler: ((URL) -> Void)? {
        didSet {
            guard openURLHandler != nil else { return }
            let queued = pendingURLs
            pendingURLs.removeAll()
            queued.forEach { openURLHandler?($0) }
        }
    }
    private static var pendingURLs: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if let handler = Self.openURLHandler {
                handler(url)
            } else {
                Self.pendingURLs.append(url)
            }
        }
    }
}

@main
struct VibeduckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var vm = ConverterViewModel.shared

    init() {
        // Before anything reads defaults or Application Support: the data of
        // the pre-rename build (see LegacyMigration.legacyBundleID) is carried over here.
        if !TestHost.isRunning { LegacyMigration.run() }
        // Read the language before the Settings picker can change the saved one.
        _ = AppLanguage.launchedWith
    }

    /// The plain menu-bar silhouette. The status item itself is driven by
    /// `MenuBarIconState`; this stays for callers that want the base mark
    /// without health state.
    static var menubarIcon: NSImage {
        MenuBarMark.image(for: MenuBarMark.Look(mode: .standard, badge: .none, dimmed: false))
    }

    var body: some Scene {
        // Single window (not WindowGroup) — one app window, no Cmd+N duplicates.
        Window("Agent Duck", id: "main") {
            RootView(vm: vm)
            // If the Xcode card is up, a finished download / component install /
            // toolchain switch usually happens while the user is away in the App
            // Store or Xcode. Re-diagnose on focus so the card clears itself.
            .onReceive(NotificationCenter.default.publisher(
                for: NSApplication.didBecomeActiveNotification)) { _ in
                vm.recheckXcode()
            }
            .modifier(SigningWarningAlert(vm: vm))

            // Brand teal as the app-wide accent for in-app SwiftUI controls.
            .tint(Theme.Colors.primary)
            .withAppMode()
            // Follow the system appearance (light OR dark). Chrome is neutral and
            // adaptive; the brand teal accent reads on both — the Apple model.
            .modifier(TestHostWindowGuard())
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 880, height: 600)
        .commands {
            ChromeImportCommands()
            AppMenuCommands(vm: vm)
            ConvertExtensionCommands()
        }
    }

    /// Everything the app needs running whether or not a window is open.
    /// Called once, from `applicationDidFinishLaunching``.
    @MainActor
    static func bootstrap() {
        let vm = ConverterViewModel.shared
        // Before anything else, so a click that lands during launch is recorded.
        MenuBarDiagnostics.start()
        // The status item is AppKit's, not SwiftUI's: see StatusItemController for
        // why the click has to be AppKit's to open the menu. The test host skips
        // it, so a test run never puts an icon in the menu bar.
        if !TestHost.isRunning { StatusItemController.shared.install() }
        // Before the first click: a `.regular` app's status menu is not presented
        // over another app's full-screen Space. See ActivationPolicy.
        ActivationPolicy.start()
        // Set before launch finishes, so a click on a notification that
        // launched the app still gets routed.
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        vm.onLaunch()
        // Plaintext settings copies that older builds archived. Runs once; a failed
        // download is retried at the next launch.
        Task { @MainActor in await LegacySeedScrub.runOnce(history: vm.history) }
        ExtensionHealthMonitor.shared.start(history: vm.history)
        // The widget reads a file, not the history, so it is refreshed once a launch:
        // a widget added after the last conversion still shows what this Mac has done.
        vm.refreshWidgetSnapshot()
        CertificateExpiryMonitor.shared.start()
        // Dock icon for the saved mode, and the suit-up/suit-down on later changes.
        AgentModeCoordinator.shared.start()
        // Needs to know when the CLI is busy so an update never relaunches mid-conversion.
        Updater.shared.isBusy = { [weak vm] in vm?.isBusy ?? false }
        InstallProgressBridge.shared.start()
        // The Dock icon shows a running batch: a progress bar and the count.
        DockProgress.shared.start()
        InstallProgressBridge.shared.snapshot = { [weak vm] queryId in
            VibeduckApp.progressSnapshot(vm, queryId: queryId)
        }
        AppDelegate.openURLHandler = { handleOpenURL($0, vm: vm) }
    }

    private static func handleOpenURL(_ url: URL, vm: ConverterViewModel) {
        guard let request = VibeduckURLRequest(url: url) else {
            NSLog("Ignored a vibeduck://%@ request with a missing or invalid extension id.", url.host ?? "")
            return
        }
        switch request {
        case let .install(id, name, token):
            // Starting a store install resets the flow, which would wipe the
            // conversion or batch already running (and record its app under
            // this one's name). Show what's running instead.
            guard !vm.hasActiveAttempt, !ConversionQueue.shared.isBatchPendingOrRunning,
                  !InstallProgressBridge.shared.downloading,
                  OfficialVersionPrompt.shared.question == nil else {
                MainWindow.show()
                return
            }
            // The store page sends the token it got from the progress snapshot,
            // and that install runs headless as before. Without it the app comes
            // forward and asks first. The store URL is /detail/NAME/ID, so `name`
            // keeps the app from being named after the random-looking ID.
            let decision = InstallAuthorization.decide(
                presentedToken: token, expectedToken: InstallProgressBridge.shared.installToken)
            let headless = decision == .headless
            if !headless {
                MainWindow.show()
                guard ExternalRequestDialog.confirmInstall(chromeId: id, name: name ?? id.rawValue) else { return }
            }
            OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: id.rawValue) {
                // The store page renders its own progress bar (via
                // InstallProgressBridge), but the app window still comes forward
                // every time: a conversion can raise a question (signing, official
                // version) that only the window can answer, and hiding a running
                // app leaves the user staring at a page whose poll they cannot see
                // progressing. An app that was off is turned on the same way.
                MainWindow.show()
                vm.resetUserFlow()
                InstallProgressBridge.shared.downloading = true
                downloadAndConvert(extensionId: id, displayName: name, vm: vm)
            }
        case let .remove(id):
            // Store-page "Remove from Safari": deletes every install for this CWS
            // id (its .app + archived source + history record). Always asks first,
            // naming the extension the history knows. With no match, nothing happens.
            guard let record = vm.history.installs(storeId: id).first else {
                NSLog("Ignored a vibeduck://remove request for an extension that isn't installed.")
                return
            }
            MainWindow.show()
            guard ExternalRequestDialog.confirmRemove(name: record.resolvedAppName) else { return }
            vm.history.removeByStoreId(id)
        }
    }

    /// The state dict the Safari extension polls for; rendered as the install
    /// bar on the Chrome Web Store page. When `queryId` is set, also answers
    /// whether that CWS id is installed (drives the Add/Remove button).
    @MainActor
    private static func progressSnapshot(_ vm: ConverterViewModel?, queryId: String?) -> [String: Any] {
        var dict = baseSnapshot(vm)
        // The store page sends this back on vibeduck://install. Without it an
        // install asks the user first.
        dict["token"] = InstallProgressBridge.shared.installToken
        // Only added when asked: this snapshot is broadcast on an unauthenticated
        // bus, so we never volunteer the user's full installed set — just a
        // yes/no for the single id they queried.
        if let queryId {
            dict["forId"] = queryId
            dict["installed"] = vm?.history.isInstalled(storeId: queryId) ?? false
        }
        return dict
    }

    @MainActor
    private static func baseSnapshot(_ vm: ConverterViewModel?) -> [String: Any] {
        guard let vm else { return ["state": "idle"] }

        if vm.showAdhocWarning || OfficialVersionPrompt.shared.question != nil {
            return ["state": "active", "fraction": 0.04,
                    "title": String(localized: "Needs your answer"),
                    "subtitle": String(localized: "Open Agent Duck to continue")]
        }
        switch vm.phase {
        case .failed:
            // A code, never the failure text: that text can contain paths and
            // tool output, and the page only shows a fixed message per code.
            let code = FailureCode.classify(
                needsXcode: vm.needsXcode,
                needsAppleAccount: vm.needsAppleAccount,
                incompatible: vm.compatibility != nil,
                failureSummary: vm.failureSummary,
                downloadFailureSummary: InstallProgressBridge.shared.downloadFailureSummary)
            return ["state": "failed", "failureCode": code.rawValue]
        case .finishing, .done:
            // `.finishing` reaches `.done` on its own timer, shown or hidden.
            return ["state": "done"]
        case .idle:
            if InstallProgressBridge.shared.downloading {
                return ["state": "active", "fraction": 0.06,
                        "title": String(localized: "Picking up from the Chrome Web Store"),
                        "subtitle": String(localized: "This usually takes a few seconds")]
            }
            return ["state": "idle"]
        default:
            return ["state": "active", "fraction": vm.phase.fraction,
                    "title": vm.phase.title, "subtitle": vm.phase.subtitle]
        }
    }

    /// Downloads a store extension and converts it. Shared by the store page's
    /// `vibeduck://install` request and the in-app Web Store link. The window's
    /// download card shows while it runs, and its Cancel stops the download. A failure
    /// is kept on the view model, so Try Again downloads the same extension again. A
    /// download that ends while another run holds the window is reported and leaves
    /// that run alone. `download` and `carriesSettings` let tests serve a local package
    /// and keep the browser profiles out of the run.
    @MainActor
    static func downloadAndConvert(extensionId: ChromeExtensionID, displayName: String?, vm: ConverterViewModel,
                                   download: @escaping (String) async throws -> URL = ChromeStore.downloadCRX,
                                   carriesSettings: Bool = true) {
        let request = ConverterViewModel.StoreRequest(id: extensionId, name: displayName)
        // This attempt's log starts here, so a failed download never shows the run before it.
        vm.beginLogAttempt()
        Announcer.say(T("webstore.download.title"))
        WebStoreDownloadState.shared.begin {
            let outcome: Result<URL, Error>
            do {
                outcome = .success(try await download(extensionId.rawValue))
            } catch {
                outcome = .failure(error)
            }
            // The download is over on every path, so the flag never stays stuck.
            let state = WebStoreDownloadState.shared
            state.finish()
            InstallProgressBridge.shared.downloading = false

            // Cancel ends the download quietly. The flow was reset when it started, so nothing else changes.
            if Task.isCancelled {
                Announcer.say(T("webstore.download.cancelled"))
                return
            }
            // A run, a batch or a finishing card owns the window. Its state stays as it is.
            let busy = vm.hasActiveAttempt || vm.phase.isFinishing || ConversionQueue.shared.isBatchPendingOrRunning
            switch outcome {
            case let .failure(error):
                let summary = (error as? ChromeStore.DownloadError)?.errorDescription
                    ?? T("download.failed", error.localizedDescription)
                // Lets the progress snapshot report this failure as a network failure.
                InstallProgressBridge.shared.recordDownloadFailure(summary: summary)
                if busy {
                    state.report(WebStoreNotice(title: T("webstore.download.failed.title"), message: summary))
                    return
                }
                vm.appendLog("✗ \(summary)")
                vm.publishLog()
                vm.failStoreDownload(request, summary: summary)

            case let .success(downloaded):
                if busy {
                    state.report(WebStoreNotice(title: T("webstore.download.failed.title"),
                                                message: T("webstore.download.blocked")))
                    return
                }
                vm.resetUserFlow()
                vm.selectInput(path: downloaded.path)
                // Store name beats the manifest's __MSG_ key / the .crx filename.
                if let displayName, !displayName.isEmpty {
                    vm.options.appName = displayName
                }
                // Stamped onto the history record so auto-update can re-download this extension by id.
                vm.pendingStoreId = extensionId.rawValue
                // Settings saved by the same extension in a browser on this Mac come along.
                if carriesSettings {
                    vm.pendingSettingsCarry = SettingsCarry(chromeId: extensionId.rawValue, profile: nil,
                                                            name: displayName ?? extensionId.rawValue)
                }
                vm.userConvert()
            }
        }
    }
}

/// Records that the user picked Cancel on the signing alert. The main window reads
/// it on the next phase change, so the failure that Cancel ends is not played as an
/// error. Reading it clears it, so the choice applies to that one failure only.
@MainActor
enum SigningAlertChoice {
    private static var cancelledByUser = false

    static func recordCancel() {
        cancelledByUser = true
    }

    static func takeCancelled() -> Bool {
        defer { cancelledByUser = false }
        return cancelledByUser
    }
}

/// Pre-convert warning: no Apple account in Xcode means ad-hoc signing, which
/// Safari disables on every quit. "Convert Anyway" is a one-time pass, so the
/// next conversion asks again; silencing it for good is a deliberate trip to
/// Settings → Warnings. Every button leaves the flow in a terminal state — a
/// store-page progress card polling us must never be left spinning on an
/// abandoned conversion. The copy follows the app mode, so the modifier reads
/// it from the environment and re-renders when the mode changes.
private struct SigningWarningAlert: ViewModifier {
    @ObservedObject var vm: ConverterViewModel
    @Environment(\.appMode) private var mode

    func body(content: Content) -> some View {
        content.alert(
            copy(vm.adhocDespiteAccount ? "signing.alert.cert.title" : "signing.alert.account.title",
                 mode: mode),
            isPresented: $vm.showAdhocWarning
        ) {
            // A batch waiting on this question starts on "Convert Anyway" and
            // applies the answer to every item. A single conversion goes
            // through the gate once.
            Button(copy("signing.alert.convert_anyway", mode: mode)) {
                if ConversionQueue.shared.isAwaitingSigningAnswer {
                    ConversionQueue.shared.confirmParkedBatch()
                } else {
                    vm.convertIgnoringSigning()
                }
            }
            Button(copy("signing.alert.open_xcode", mode: mode)) {
                ConversionQueue.shared.discardParkedBatch()
                Task { @MainActor in
                    // Creating the certificate is the one thing Xcode is needed
                    // for, and a Mac without a usable one has nothing to open:
                    // the Xcode card names the fix instead. Converting itself
                    // never waits on Xcode.
                    let snapshot = await ToolchainProbe.shared.snapshot()
                    guard snapshot.xcode == .ready else {
                        vm.showXcodeForCertificate(snapshot.xcode)
                        return
                    }
                    // Whichever Xcode this Mac actually has — an Xcode beta on a
                    // macOS beta is often the only one installed.
                    if let app = await ToolchainProbe.shared.installedXcodeApp() {
                        NSWorkspace.shared.open(app)
                    }
                    vm.needsAppleAccount = true
                    vm.failureSummary = vm.adhocDespiteAccount
                        ? copy("signing.instructions.cert", mode: mode)
                        : copy("signing.instructions.account", mode: mode)
                    vm.phase = .failed
                }
            }
            Button(copy("import.action.cancel", mode: mode), role: .cancel) {
                ConversionQueue.shared.discardParkedBatch()
                vm.failureSummary = copy("signing.cancelled", mode: mode)
                SigningAlertChoice.recordCancel()
                vm.phase = .failed
            }
        } message: {
            // Two different failures wear the same symptom. Telling someone who
            // already signed in to go sign in is the fastest way to lose them.
            Text(verbatim: copy(vm.adhocDespiteAccount ? "signing.alert.cert.message"
                                                       : "signing.alert.account.message",
                                mode: mode))
        }
    }
}

/// The Settings and Help menu items. Menu commands sit outside the window tree,
/// so these observe the mode store directly and re-render when the mode changes.
private struct AppMenuCommands: Commands {
    let vm: ConverterViewModel
    @ObservedObject private var modes = ModeStore.shared
    // Read for `canOfferUpdateCheck`, so the menu item disables while a check
    // runs or the updater never started, instead of clicking into nothing.
    @ObservedObject private var updater = Updater.shared

    var body: some Commands {
        // Sparkle's check sits in the application menu, where macOS users look for it.
        CommandGroup(after: .appInfo) {
            // The entry names a waiting release the same way the status menu does,
            // so the teal dot on the status mark is answered wherever the user looks.
            let entry = StatusItemController.updateEntry(
                baseTitle: copy("menubar.menu.check_updates", mode: modes.mode),
                readyTitle: copy("menubar.menu.check_updates_ready", mode: modes.mode),
                updateAvailable: updater.updateAvailable)
            Button {
                // Nothing is raised first: the updater's driver sheets onto the key
                // window when there is one and presents modally on an activated app
                // when there is not, so a background check stays in the background.
                DispatchQueue.main.async { Updater.shared.checkForUpdates() }
            } label: {
                if let symbol = entry.symbolName {
                    Label(entry.title, systemImage: symbol)
                } else {
                    Text(verbatim: entry.title)
                }
            }
            .disabled(!updater.canOfferUpdateCheck)
        }
        // Settings lives in an AppKit window (see SettingsWindowController),
        // so ⌘, has to be wired to it by hand.
        CommandGroup(replacing: .appSettings) {
            Button(copy("menubar.menu.settings", mode: modes.mode)) { SettingsWindowController.show(vm: vm) }
                .keyboardShortcut(",", modifiers: .command)
        }
        // The default Help menu is replaced by the entries the app has: the intro and
        // What's New, which are how someone finds them again later, and the troubleshooting page.
        CommandGroup(replacing: .help) {
            Button(copy("menubar.menu.briefing", mode: modes.mode)) { IntroWindow.show() }
            Button(copy("help.menu.whats_new", mode: modes.mode)) { WhatsNewWindow.show() }
            Button(copy("help.menu.troubleshooting", mode: modes.mode)) {
                NSWorkspace.shared.open(VibeduckLinks.troubleshooting)
            }
            Button(copy("help.menu.export_diagnostics", mode: modes.mode)) {
                DiagnosticsExport.save()
            }
            Button(copy("help.menu.export_stats", mode: modes.mode)) {
                StatsExport.save()
            }
            Button(copy("help.menu.report_problem", mode: modes.mode)) {
                MainWindow.show()
                // Off this pass, so the window is up before the sheet opens over it.
                DispatchQueue.main.async { FeedbackSheetState.shared.isPresented = true }
            }
        }
    }
}

/// File → Convert Extension… (⌘O): brings the main window up, then opens the picker.
struct ConvertExtensionCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var modes = ModeStore.shared
    /// `canPickInput` reads these, so the item re-enables when each one changes.
    @ObservedObject private var vm = ConverterViewModel.shared
    @ObservedObject private var storeDownload = WebStoreDownloadState.shared
    @ObservedObject private var officialPrompt = OfficialVersionPrompt.shared
    @ObservedObject private var setup = SetupFlow.shared
    /// A re-sign holds the picker too; without observing it the item can look
    /// enabled while the click is a silent no-op.
    @ObservedObject private var bulk = BulkActions.shared

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button(copy("menubar.menu.convert_action", mode: modes.mode)) {
                MainWindow.show(using: openWindow)
                // Off this menu's own pass, so the window is up before the open panel appears over it.
                DispatchQueue.main.async { ConverterViewModel.shared.pickInput(allowBatch: true) }
            }
            .keyboardShortcut("o")
            .disabled(!vm.canPickInput)

            // File → Convert from Web Store Link…: brings the main window up, then
            // opens the link sheet on it.
            Button(copy("menubar.menu.convert_web_store", mode: modes.mode)) {
                MainWindow.show(using: openWindow)
                DispatchQueue.main.async { WebStoreLinkSheetState.shared.isPresented = true }
            }
            // Same gate as the picker: no link while a run, a download or setup owns the window.
            .disabled(!vm.canPickInput || setup.isActive)
        }
    }
}

/// Links the app opens outside itself. The source repository is private, so the
/// public releases repository carries the README that the help links point at.
enum VibeduckLinks {
    static let troubleshooting = URL(string: "https://github.com/SmithWinter/Vibeduck-releases")!
}

final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifier = response.notification.request.identifier
        DispatchQueue.main.async {
            if let tab = HealthNotifications.page(for: identifier) {
                HealthNotifications.openSettings(tab)
            } else {
                MainWindow.show()
            }
            completionHandler()
        }
    }
}

struct RootView: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject private var chromeImport = ChromeImport.shared
    @ObservedObject private var setup = SetupFlow.shared
    /// The report form. It hangs off the root, not the main window's content, so the
    /// Help item and the Settings button both reach it during setup too.
    @ObservedObject private var feedback = FeedbackSheetState.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if setup.isActive {
                SetupView(vm: vm, flow: setup)
            } else {
                UserModeView(vm: vm)
            }
        }
        .onAppear {
            MainWindow.openAction = openWindow
            guard !TestHost.isRunning else { return }
            // Before setup runs: setup marks an existing install done, which would hide
            // that this launch is an upgrade. Only the first launch of this build records it.
            IntroWindow.recordLaunchLineage(hasHistory: !vm.history.records.isEmpty)
            setup.startIfFreshInstall(history: vm.history)
            // After setup has been settled: an upgrade lands here already marked
            // done, so it sees What's New now, while a fresh install waits for setup.
            IntroWindow.showIfDue()
        }
        .sheet(isPresented: $feedback.isPresented) {
            FeedbackSheet { feedback.isPresented = false }
        }
        .background(
            // The sheet closing is what releases the briefing setup held back when
            // it handed over to the import list.
            Color.clear.sheet(isPresented: $chromeImport.isPresented,
                              onDismiss: { setup.importClosed() }) {
                ChromeImportView(vm: vm) { chromeImport.isPresented = false }
            })
        .officialVersionPrompt()
    }
}
