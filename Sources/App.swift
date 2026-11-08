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
        guard vm.hasActiveAttempt || queue.isRunning || vm.isUpdatingExtensions else { return true }

        let alert = NSAlert()
        alert.messageText = T("quit.running.message")
        alert.informativeText = T("quit.running.informative")
        alert.addButton(withTitle: T("quit.running.confirm"))
        alert.addButton(withTitle: T("import.action.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        queue.cancel()
        if vm.hasActiveAttempt { vm.cancel() }
        ExtensionUpdater.cancelAllRunningUpdates()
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

    /// Reopen with no window open (from the Dock, Finder or Spotlight): make sure
    /// the app runs as a regular app; AppKit/SwiftUI restores the window on the default path.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        sender.setActivationPolicy(.regular)
        return true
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
        // the pre-rename build (com.magicelk235.viaduct) is carried over here.
        if !TestHost.isRunning { LegacyMigration.run() }
        // Read the language before the Settings picker can change the saved one.
        _ = AppLanguage.launchedWith
    }

    /// The plain menu-bar silhouette. The status item itself is built by
    /// `MenuBarMark.image(mode:needsAttention:)`; this stays for callers that
    /// want the base mark without health state.
    static var menubarIcon: NSImage {
        MenuBarMark.image(mode: .standard, needsAttention: false)
    }

    var body: some Scene {
        // Single window (not WindowGroup) — one app window, no Cmd+N duplicates.
        Window("Vibeduck", id: "main") {
            RootView(vm: vm)
            // If the Xcode gate is up, a finished download / component install /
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

        // Always present: closing the window leaves the app here (the process
        // stays alive so its background timers keep firing). Quit is in this
        // menu too. The test host gets a plain placeholder label: the real one
        // observes `Updater`, which would start Sparkle.
        MenuBarExtra {
            StatusMenu(vm: vm).withAppMode()
        } label: {
            if TestHost.isRunning {
                Image(systemName: "circle")
            } else {
                MenuBarLabel().withAppMode()
            }
        }
    }

    /// Everything the app needs running whether or not a window is open.
    /// Called once, from `applicationDidFinishLaunching``.
    @MainActor
    static func bootstrap() {
        let vm = ConverterViewModel.shared
        // Set before launch finishes, so a click on a notification that
        // launched the app still gets routed.
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        vm.onLaunch()
        // Plaintext settings copies that older builds archived. Runs once; a failed
        // download is retried at the next launch.
        Task { @MainActor in await LegacySeedScrub.runOnce(history: vm.history) }
        ExtensionHealthMonitor.shared.start(history: vm.history)
        CertificateExpiryMonitor.shared.start()
        // Dock icon for the saved mode, and the suit-up/suit-down on later changes.
        AgentModeCoordinator.shared.start()
        // Needs to know when the CLI is busy so an update never relaunches mid-conversion.
        Updater.shared.isBusy = { [weak vm] in vm?.isBusy ?? false }
        InstallProgressBridge.shared.start()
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
            guard !vm.hasActiveAttempt, !ConversionQueue.shared.isRunning,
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
                // A headless install comes from the Safari extension on the store
                // page, which renders the progress bar (via InstallProgressBridge),
                // so keep the app out of the user's way instead of coming forward.
                if headless { NSApp.hide(nil) } else { MainWindow.show() }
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
                    "subtitle": String(localized: "Open Vibeduck to continue")]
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
            // The engine downloads on first launch, and a store-page install can
            // land in the middle of it. Say so, otherwise the page's bar drops
            // back to idle and the install looks like it never started.
            if vm.cliInstalling {
                return ["state": "active", "fraction": 0.03,
                        "title": T("progress.store.preparing.title"),
                        "subtitle": String(localized: "Installing the converter engine")]
            }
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
            let busy = vm.hasActiveAttempt || vm.phase.isFinishing || ConversionQueue.shared.isRunning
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
                // Whichever Xcode this Mac actually has — an Xcode beta on a
                // macOS beta is often the only one installed.
                Task {
                    if let app = await ToolchainProbe.shared.installedXcodeApp() {
                        NSWorkspace.shared.open(app)
                    }
                }
                vm.needsAppleAccount = true
                vm.failureSummary = vm.adhocDespiteAccount
                    ? copy("signing.instructions.cert", mode: mode)
                    : copy("signing.instructions.account", mode: mode)
                vm.phase = .failed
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

    var body: some Commands {
        // Sparkle's check sits in the application menu, where macOS users look for it.
        CommandGroup(after: .appInfo) {
            Button(copy("menubar.menu.check_updates", mode: modes.mode)) { Updater.shared.checkForUpdates() }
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
        }
    }
}

/// File → Convert Extension… (⌘O): brings the main window up, then opens the picker.
struct ConvertExtensionCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var modes = ModeStore.shared
    /// `canPickInput` reads these three, so the item re-enables when each one changes.
    @ObservedObject private var vm = ConverterViewModel.shared
    @ObservedObject private var storeDownload = WebStoreDownloadState.shared
    @ObservedObject private var officialPrompt = OfficialVersionPrompt.shared
    @ObservedObject private var setup = SetupFlow.shared

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button(copy("menubar.menu.convert_action", mode: modes.mode)) {
                NSApp.setActivationPolicy(.regular)
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                // Off this menu's own pass, so the window is up before the open panel appears over it.
                DispatchQueue.main.async { ConverterViewModel.shared.pickInput(allowBatch: true) }
            }
            .keyboardShortcut("o")
            .disabled(!vm.canPickInput)

            // File → Convert from Web Store Link…: brings the main window up, then
            // opens the link sheet on it.
            Button(copy("menubar.menu.convert_web_store", mode: modes.mode)) {
                NSApp.setActivationPolicy(.regular)
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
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

/// The menu-bar icon. Also where `MainWindow` gets its way to open the main
/// window when the app launched without one: the status item is on screen
/// from launch, the window may never have been.
private struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var health = ExtensionHealthMonitor.shared
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var vm = ConverterViewModel.shared

    private var needsAttention: Bool { !health.issues.isEmpty }

    var body: some View {
        icon
            .onAppear { MainWindow.openAction = openWindow }
    }

    /// Working, needs attention and update available each get their own state:
    /// - working: the duck breathes between two opacities, once every 0.6 s. The
    ///   timeline runs only while a conversion is going, so the bar is still at
    ///   idle, and Reduce Motion holds it steady.
    /// - needs attention: the red dot is part of the mark itself.
    /// - update available: a small teal dot, unless the red dot is already up.
    @ViewBuilder
    private var icon: some View {
        let image = Image(nsImage: MenuBarMark.image(mode: mode, needsAttention: needsAttention))
        if vm.isRunning && !reduceMotion {
            TimelineView(.periodic(from: .now, by: 0.6)) { context in
                let phase = Int(context.date.timeIntervalSinceReferenceDate / 0.6) % 2
                image.opacity(phase == 0 ? 1 : 0.35)
            }
        } else if updater.updateAvailable && !needsAttention {
            image.overlay(alignment: .topTrailing) {
                Circle()
                    .fill(Theme.Colors.primary)
                    .frame(width: 6, height: 6)
            }
        } else {
            image
        }
    }
}

/// The menu-bar dropdown: installed extensions at a glance + quick actions.
/// Lives here so the app stays resident (and its background timers keep
/// firing) after the window is closed.
struct StatusMenu: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject private var history: ConversionHistory
    @ObservedObject private var health = ExtensionHealthMonitor.shared
    @ObservedObject private var updater = Updater.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.appMode) private var mode
    private var t: ModeCopy { ModeCopy(mode: mode) }

    init(vm: ConverterViewModel) {
        self.vm = vm
        _history = ObservedObject(wrappedValue: vm.history)
    }

    var body: some View {
        // Status header, then the health item when something needs attention.
        Text(verbatim: statusLine)

        if !health.issues.isEmpty {
            Button("\(ExtensionHealthMonitor.headline(count: health.issues.count))…") {
                HealthNotifications.openSettings(.extensions)
            }
        }
        Divider()

        Button(t("menubar.menu.open_app")) { openMainWindow() }
        Button(t("menubar.menu.convert_action")) {
            openMainWindow()
            // Off the menu's own run-loop pass, so the window is up before the
            // modal open panel appears over it.
            DispatchQueue.main.async { vm.pickInput(allowBatch: true) }
        }
        .keyboardShortcut("o")
        Button(t("menubar.menu.import_action")) {
            ChromeImport.present(openWindow: openWindow)
        }
        .keyboardShortcut("i", modifiers: [.command, .shift])
        Divider()

        Menu(t("menubar.menu.deliveries")) {
            if history.records.isEmpty {
                Text(verbatim: t("menubar.deliveries.empty"))
            } else {
                ForEach(history.records.prefix(8)) { rec in
                    if rec.lastUpdateFailed == true {
                        Text(verbatim: t("menubar.deliveries.update_failed", rec.name))
                    } else {
                        Text(verbatim: rec.name)
                    }
                }
                if history.records.count > 8 {
                    Text(verbatim: t("menubar.deliveries.more", history.records.count - 8))
                }
            }
        }
        Divider()

        Button(t("menubar.menu.settings")) { SettingsWindowController.show(vm: vm) }
            .keyboardShortcut(",")
        Button(t("menubar.menu.briefing")) { IntroWindow.show() }
        Button(t("menubar.menu.check_updates")) {
            NSApp.activate(ignoringOtherApps: true)
            Updater.shared.checkForUpdates()
        }
        .disabled(!updater.canOfferUpdateCheck)
        Divider()

        Button(t("menubar.menu.quit")) { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// The header line: the state Agent D or the plain utility is in, in capitals.
    private var statusLine: String {
        if !health.issues.isEmpty { return t("menubar.status.needs_attention").uppercased() }
        if vm.isRunning { return t("menubar.status.converting").uppercased() }
        return t("menubar.status.idle").uppercased()
    }

    private func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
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
    @ObservedObject private var queue = ConversionQueue.shared
    @ObservedObject private var chromeImport = ChromeImport.shared
    @ObservedObject private var setup = SetupFlow.shared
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
            vm.checkForUpdates()
        }
        .sheet(isPresented: $queue.isPresented) {
            ConversionQueueView(queue: queue, vm: vm)
                .interactiveDismissDisabled(queue.isRunning)
        }
        .background(
            Color.clear.sheet(isPresented: $chromeImport.isPresented) {
                ChromeImportView(vm: vm) { chromeImport.isPresented = false }
            })
        .officialVersionPrompt()
    }
}
