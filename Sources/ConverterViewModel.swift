import SwiftUI
import AppKit
import ServiceManagement
import Combine

@MainActor
final class ConverterViewModel: ObservableObject {
    @Published var options = ConvertOptions()
    @Published var logLines: [String] = []
    @Published var isRunning = false

    @Published var installedVersion: String = String(localized: "not installed")

    /// True while the pinned engine is being installed: on first launch, after
    /// someone clears Application Support, or when the installed engine differs
    /// from the pin. The engine isn't shipped in the .app, so this wait has to be
    /// visible instead of looking like a dead button.
    @Published var cliInstalling = false

    /// Why the first install failed, if it did — almost always no network.
    @Published var cliInstallError: String?

    // User-mode flow
    @Published var phase: ConvertPhase = .idle
    @Published var installedAppPath: String? = nil
    @Published var failureSummary: String? = nil
    @Published var extInfo: ExtensionInfo? = nil
    @Published var inspecting = false
    /// Highest real track phase reached this run — survives the flip to `.failed`
    /// so the failure card can name the step that broke.
    @Published var lastReachedTrackPhase: ConvertPhase? = nil
    /// Set when the picked extension can't work in Safari: by the check that
    /// runs as soon as it's picked, or read off a conversion the CLI refused.
    @Published var compatibility: CompatibilityVerdict?
    private var compatibilityCheck: Task<Void, Never>?

    /// True when the conversion that just finished came out ad-hoc signed. The
    /// CLI rebuilds ad-hoc when the team it detected can't sign, so a run the
    /// app expected to be team-signed can still land unsigned — and Safari then
    /// refuses the extension until the unsigned toggle is on, which the done
    /// card has to say out loud.
    @Published var lastBuildAdHoc = false

    /// Whether the bundled Safari extension (the Add-to-Safari button on
    /// Chrome Web Store pages) is enabled in Safari. nil until Safari answers,
    /// which the UI reads as off. Refreshed at launch and on focus regain, so
    /// enabling it in Safari shows up the moment the user switches back.
    @Published var storeButtonEnabled: Bool?

    /// Set when a conversion needs full Xcode but it isn't installed/selected.
    /// Drives the honest "install Xcode" card instead of a silent build failure.
    @Published var needsXcode = false

    /// The precise reason the Xcode gate is up — drives which one-click fix the
    /// card offers (install / re-select / finish setup) instead of one dead-end
    /// "install Xcode" message that keeps re-failing for users who already did.
    @Published var xcodeStatus: CLIRunner.XcodeStatus = .ready

    /// True while a privileged Xcode fix is running. `-runFirstLaunch` installs
    /// packages and can take minutes, so the card has to say something is
    /// happening instead of freezing behind a synchronous call.
    @Published var xcodeFixing = false

    /// Set when converting would fall back to ad-hoc signing (no Apple account
    /// in Xcode). Drives a pre-convert warning instead of letting the extension
    /// silently vanish on the next Safari quit.
    @Published var showAdhocWarning = false

    /// Set when a conversion was parked waiting on an Apple account in Xcode.
    /// Unlike the Xcode gate this lands in a plain .failed state, so without its
    /// own flag the focus-regain recheck skips it and the user has to relaunch
    /// the app before it notices they signed in.
    @Published var needsAppleAccount = false

    /// True when Xcode knows about an Apple ID but still can't team-sign. The
    /// account is signed in and the warning would otherwise tell the user to do
    /// the thing they already did, so the message has to say what's actually
    /// missing: the signing certificate Xcode only creates once a project
    /// targets the team.
    @Published var adhocDespiteAccount = false

    /// Silences the pre-convert signing warning for good. Off unless the user
    /// turns it on under Settings → Warnings. "Convert Anyway" on the alert
    /// deliberately doesn't set this: one click shouldn't leave every later
    /// conversion signing ad-hoc with nothing said.
    @AppStorage("adhocAcknowledged") var adhocAcknowledged = false

    /// One-time pass from "Convert Anyway", consumed by the gate that raised the
    /// alert. In memory only, so the warning is back on the next conversion and
    /// on the next launch.
    private var adhocBypassOnce = false

    /// Chrome Web Store id of the install in flight (store flow only). Stamped
    /// onto the history record so auto-update can re-download it by id.
    var pendingStoreId: String?

    /// A Chrome Web Store download that failed, with what is needed to ask for it
    /// again. Set by `failStoreDownload`, and cleared whenever a new input or flow
    /// starts, so Try Again only ever repeats the download that failed.
    private(set) var lastStoreRequest: StoreRequest?

    /// The store identity of a download: the id, and the name hint shown as the app name.
    struct StoreRequest: Equatable {
        let id: ChromeExtensionID
        let name: String?
    }

    /// Chrome id of the install in flight when it's known up front (Import
    /// from Chrome), recorded so a later import can tell it's already here.
    var pendingChromeId: String?
    /// The Chrome settings the next run brings along. Set by the caller that knows
    /// the extension, after `selectInput`. Each run seeds its own copy from it, so
    /// Try Again seeds again rather than reusing a copy that was deleted.
    var pendingSettingsCarry: SettingsCarry?
    /// Set when the settings were too large to carry over. The delivered card says so.
    @Published var settingsNotice: String?
    /// The seeded settings copy the run in flight converts. Deleted when the run ends.
    private var runStaged: SettingsCarryOver.Staged?
    /// The history record the current input is being reconverted from, so Try Again
    /// converts that same record. Cleared when a different input is picked.
    private var reconvertRecordID: UUID?

    /// How a user-mode attempt ended. Every attempt that starts ends with exactly one
    /// of these, including one that stops before any engine run, so the batch queue
    /// counts each item once.
    enum RunEnd: Equatable {
        /// The app was installed.
        case installed
        /// The attempt failed. `failureSummary` says why.
        case failed
        /// The Xcode gate stopped it. A batch can't go on until Xcode is fixed.
        case needsXcode
        /// `cancel()` stopped it.
        case cancelled
    }

    /// Fired once when a user-mode attempt ends, whether it ran or stopped before a
    /// run started. The batch queue advances on it.
    var userRunEnded: ((RunEnd) -> Void)?

    /// "Convert Anyway" answered once for a whole batch, so a queue of nine
    /// extensions asks about signing once rather than nine times. The queue
    /// clears it when the batch ends.
    var signingWarningAnsweredForBatch = false
    var batchActive = false

    /// The one view model the app runs on. Shared rather than owned by the
    /// window, because launch work (store auto-update, the store-page URL
    /// handler) has to run even when the app starts with no window open.
    static let shared = ConverterViewModel()

    let history: ConversionHistory

    /// Every Apple team this Mac can sign with, best first. Cached here because
    /// detecting them shells out to `defaults` and scans the keychain, which is
    /// far too costly to run from a SwiftUI body. Empty until the first
    /// detection lands, and on a Mac with no Apple account at all.
    @Published var signingTeams: [SigningAccount.Team] = []

    /// The team the next conversion signs with.
    var signingTeam: SigningAccount.Team? {
        SigningAccount.signingTeam(from: signingTeams)
    }

    /// Auto-update installed store extensions when the Chrome Web Store ships a
    /// newer version. Off by default — it polls the CWS, so it's opt-in.
    @AppStorage("autoUpdate") var autoUpdate = false

    /// The stored toggle, read through one name by the update paths.
    var autoUpdateEnabled: Bool { autoUpdate }

    private let runner: ConversionEngine
    private let updater: CLIUpdater
    private let lease: CLILease
    /// Measures the Xcode and signing answers the checks read. Shared by the app,
    /// injected by tests.
    let probe: ToolchainProbe
    private let extensionUpdater: ExtensionUpdater
    /// Reads what a delivered run's record needs from disk. Injected by tests so they
    /// can hold a run in its recording step.
    private let measureRun: (FinishedRun) async -> RunRecording.Facts

    private var updateTimer: Timer?
    private var historyWatch: AnyCancellable?
    /// Forwards the background updater's changes, so views that read the busy state refresh.
    private var updaterWatch: AnyCancellable?
    /// The Xcode and signing check that runs before a conversion starts.
    private var convertCheck: Task<Void, Never>?
    /// The record of a delivered run that is still being written. The run isn't over
    /// until it is, so the next attempt waits for it.
    private var recording: Task<Void, Never>? {
        didSet { isRecordingRun = recording != nil }
    }
    /// True while a delivered run is being written to history. Its install is already
    /// done, so cancel is refused until the record is in.
    @Published private(set) var isRecordingRun = false
    /// Log lines as they arrive, before they are published to `logLines`.
    private var logBuffer = LogRingBuffer(capacity: ConverterViewModel.logCapacity)
    /// The pending publish of `logBuffer`, when one is scheduled.
    private var logFlush: Task<Void, Never>?
    /// Whether the engine slot is held by anything, mirrored from `CLILease`.
    @Published private(set) var engineBusy = false
    /// The first-install download in flight, so concurrent callers share it.
    private var cliInstallTask: Task<Bool, Never>?
    /// Whether the run in flight passed `--debug`, so its history record can say so.
    private var runUsedDebug = false

    /// Runs the user's CLI conversions. Its events come back to `handle(_:)` on
    /// the main actor, and the phase it reads is the one on screen.
    private lazy var pipeline = ConversionPipeline(
        engine: runner,
        lease: lease,
        currentPhase: { [weak self] in self?.phase ?? .idle },
        onEvent: { [weak self] event in self?.handle(event) })

    /// The app's view model uses the defaults. Tests pass a temporary history, a
    /// fake engine, and probe and updater roots under a temporary directory.
    init(history: ConversionHistory? = nil,
         engine: ConversionEngine = CLIRunner.shared,
         updater: CLIUpdater = CLIUpdater.shared,
         lease: CLILease = CLILease.shared,
         probe: ToolchainProbe = ToolchainProbe.shared,
         measure: @escaping (FinishedRun) async -> RunRecording.Facts = RunRecording.measure) {
        self.history = history ?? ConversionHistory()
        self.runner = engine
        self.updater = updater
        self.lease = lease
        self.probe = probe
        self.measureRun = measure
        self.extensionUpdater = ExtensionUpdater(history: self.history, engine: engine,
                                                 lease: lease, probe: probe)
        updaterWatch = extensionUpdater.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        installedVersion = updater.installedVersion ?? String(localized: "not installed")
        // The store-button heartbeat: the appex relays the extension's hello
        // over the distributed bus whenever Safari starts its worker. Stamp it
        // and flip the flag, so an open "turn it on" popup stands down live.
        DistributedNotificationCenter.default().addObserver(
            forName: StoreButton.aliveNote, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                StoreButton.markAlive()
                self?.storeButtonEnabled = true
            }
        }
        // Mirror the engine slot for the UI. The stream delivers changes in order.
        Task { @MainActor [weak self] in
            for await busy in lease.holdChanges {
                self?.engineBusy = busy
            }
        }
    }

    /// Launch hook: make sure the CLI exists (first launch downloads it), keep it
    /// current, and start store auto-update. Idempotent.
    func onLaunch() {
        // Undo what an install interrupted by a crash left behind. This runs
        // before the update check, so no staging can be in flight yet.
        do {
            try updater.recoverInterruptedInstall()
        } catch {
            appendLog("✗ \(error.localizedDescription)")
        }
        // Install or repair the pinned engine now, so it is there before the
        // user drops anything on the window. A matching engine costs nothing.
        checkForUpdates()
        // Forget extensions the user deleted from Finder.
        history.pruneDeleted()
        // Settings copies left by a run that never finished. No run exists yet.
        ExtensionSettingsTransfer.removeLeftoverSeeds()
        refreshSigningTeams()
        refreshStoreButton()
        startAutoUpdate()
        historyWatch = history.$records
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncLoginItem()
            }
    }

    /// Re-read the store-button heartbeat (live changes arrive via the
    /// observer in init).
    func refreshStoreButton() {
        storeButtonEnabled = StoreButton.isEnabled
    }

    /// Work out which Apple teams this Mac can sign with, and whether it can
    /// team-sign at all. Off the main thread: it's four `defaults` reads, a
    /// keychain scan and the provisioning profiles on disk, and nothing on
    /// screen is waiting for the answer.
    func refreshSigningTeams() {
        Task {
            signingTeams = await SigningService.answer(probe: probe).teams
        }
    }

    /// Install the pinned engine unless it is already in place, and report
    /// whether a usable engine is on disk afterwards. Several callers can race
    /// here (launch, a conversion started from the store page, a click on Convert,
    /// Repair), so they all join one install instead of each starting their own.
    /// `force` reinstalls the pin even when it is already present.
    @discardableResult
    func ensureCLIInstalled(force: Bool = false) async -> Bool {
        if !force && updater.isPinnedInstalled { return true }
        if let inFlight = cliInstallTask { return await inFlight.value }
        let task = Task { @MainActor () -> Bool in
            cliInstalling = true
            cliInstallError = nil
            let ok = await installPinnedEngine(force: force)
            cliInstalling = false
            cliInstallTask = nil
            installedVersion = updater.installedVersion ?? String(localized: "not installed")
            if ok {
                // Auto-update was skipped at launch for want of an engine; now
                // there is one, so give it its pass — unless a conversion is
                // already queued behind this download, since an update would
                // take the single CLI slot out from under it.
                if !hasActiveAttempt { startAutoUpdate() }
            } else {
                let msg = cliInstallError ?? String(localized: "The converter engine could not be installed.")
                cliInstallError = msg
            }
            return ok
        }
        cliInstallTask = task
        return await task.value
    }

    /// Stage the pin, then swap it in through the engine lease. The swap runs at
    /// once when the engine is idle, or when the current run releases it, so a
    /// run never loses its engine underneath it. Returns whether a usable engine
    /// is installed afterwards. A failed or deferred install keeps the engine that
    /// was there, so a conversion can still run on it when the network is down.
    private func installPinnedEngine(force: Bool) async -> Bool {
        do {
            guard let staged = try await updater.stagePinnedEngine(force: force, log: logLine) else {
                return true
            }
            let installer = updater
            // The swap runs off the main actor, so its log lines and outcome hop back here.
            let report: @Sendable (String) -> Void = { [weak self] line in
                Task { @MainActor in self?.appendLog(line) }
            }
            let finish: @Sendable (String?) -> Void = { [weak self] failure in
                Task { @MainActor in self?.engineSwapFinished(failure: failure) }
            }
            await lease.requestEngineSwap(CLILease.DeferredSwap(
                apply: {
                    do {
                        try installer.swapInstalledEngine(staged, log: report)
                        finish(nil)
                    } catch {
                        finish(error.localizedDescription)
                    }
                },
                discard: { installer.discard(staged) }))
            return updater.isInstalled
        } catch {
            cliInstallError = error.localizedDescription
            appendLog("✗ \(error.localizedDescription)")
            return updater.isInstalled
        }
    }

    /// Runs after every engine swap, whichever thread it ran on. A deferred swap
    /// finishes long after the install call returned, so this is where the version
    /// shown in the UI and any failure reach the user.
    private func engineSwapFinished(failure: String?) {
        installedVersion = updater.installedVersion ?? String(localized: "not installed")
        if let failure {
            cliInstallError = failure
            appendLog("✗ \(failure)")
        }
    }

    /// Engine log lines are delivered on the main queue, so the main actor is the executor here.
    private var logLine: @Sendable (String) -> Void {
        { [weak self] line in MainActor.assumeIsolated { self?.appendLog(line); return } }
    }

    /// Start store auto-update at launch and re-check daily. Idempotent. The
    /// per-record weekly gate keeps CWS polling to at most once a week.
    func startAutoUpdate() {
        syncLoginItem()
        guard autoUpdateEnabled else { return }
        extensionUpdater.updateIfNeeded()
        guard updateTimer == nil else { return }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.autoUpdateEnabled, !self.hasActiveAttempt, !self.batchActive else { return }
                self.extensionUpdater.updateIfNeeded()
            }
        }
    }

    /// Something holds the CLI or the app's relaunch: a user conversion, a background
    /// update, an engine query, or a Chrome Web Store download. Sparkle and the engine
    /// repair wait for this to clear, so the CLI folder isn't swapped and the app isn't
    /// relaunched under any of them.
    var isBusy: Bool {
        hasActiveAttempt || engineBusy || extensionUpdater.isRunning || WebStoreDownloadState.shared.isDownloading
    }

    /// Whether the picker, its File menu item and drops may choose a new input. Only
    /// work that the new input would collide with blocks it: an attempt in flight, a
    /// batch, a store download (its completion picks up the input), an engine install
    /// in progress, or a store install waiting on its official-version question. A
    /// background update and a one-off engine query don't block: the pipeline queues
    /// behind them.
    var canPickInput: Bool {
        !hasActiveAttempt
            && !ConversionQueue.shared.isRunning
            && !WebStoreDownloadState.shared.isDownloading
            && !cliInstalling
            && OfficialVersionPrompt.shared.question == nil
    }

    /// Whether a new flow may start or replace the one on screen: a batch, a reconvert,
    /// an import, a store install or a Retry. It is `canPickInput` plus the signing
    /// alert that is still up for a parked run, which a new flow would silently answer.
    var canStartNewFlow: Bool {
        canPickInput && !showAdhocWarning
    }

    /// Register/unregister the app as a login item for whatever needs it
    /// running. SMAppService.mainApp — no separate helper bundle/plist to maintain.
    func syncLoginItem() {
        do {
            // Background features need the app relaunched at login so their
            // timers survive reboots: the weekly store update.
            if autoUpdateEnabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
        } catch {
            appendLog("⚠︎ Login-item update failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Logging

    /// Lines the log keeps. Older lines drop off the front as new ones arrive.
    private static let logCapacity = 5_000
    /// How long a buffered line waits before it is published. Noisy build output
    /// would otherwise republish the whole log for every line.
    private static let logFlushNanos: UInt64 = 100_000_000
    /// The line an attempt writes first. `logLines` shows only what follows the
    /// last one, so the log, Copy Log and the failure excerpt are one attempt's.
    private static let attemptMarker = "$ attempt"

    /// The lines of the attempt the log belongs to: everything after its last marker.
    /// Without a marker, the whole buffer is one attempt's, because older lines can
    /// only have dropped off the front.
    static func attemptLines(of lines: [String]) -> [String] {
        guard let marker = lines.lastIndex(of: attemptMarker) else { return lines }
        return Array(lines[(marker + 1)...])
    }

    @discardableResult
    func appendLog(_ line: String) -> String {
        let clean = ConversionOutput.stripANSI(line)
        logBuffer.append(clean)
        if logFlush == nil {
            logFlush = Task { @MainActor [weak self] in
                do { try await Task.sleep(nanoseconds: Self.logFlushNanos) } catch { return }
                self?.publishLog()
            }
        }
        return clean
    }

    /// Publishes every buffered line now, for the attempt in flight or the last one.
    /// Code that reads `logLines` right after writing to the log calls this first, so
    /// it sees the lines it just wrote.
    func publishLog() {
        logFlush?.cancel()
        logFlush = nil
        logLines = Self.attemptLines(of: logBuffer.lines)
    }

    // MARK: - Convert

    /// Convert + install + register with Safari. Drives `phase` for the
    /// animated UI instead of exposing the raw log.
    /// Whether a background extension update is rebuilding an app. It holds the engine
    /// slot, and quitting now would interrupt the install it is writing.
    var isUpdatingExtensions: Bool { extensionUpdater.isRunning }

    /// Whether an attempt is starting, running, or ending. The batch queue and every
    /// guard that would replace the input or the run's settings read this, so the
    /// window between a click and the engine's first line counts as busy.
    var hasActiveAttempt: Bool { isRunning || convertCheck != nil || recording != nil }

    /// Starts a log attempt. Lines written from here on are its own, and `logLines`
    /// drops the ones before it. Work that writes to the log before its attempt
    /// starts (a store download) calls this first, so a failure never shows an older run.
    func beginLogAttempt() {
        logBuffer.append(Self.attemptMarker)
        publishLog()
    }

    /// Starts one attempt. The attempt ends through `userRunEnded` on every path,
    /// including the ones that stop before a run (missing input, the Xcode gate,
    /// the signing question), so a batch never waits on an attempt that is gone.
    func userConvert() {
        guard !hasActiveAttempt else { return }
        beginLogAttempt()
        guard !options.inputPath.isEmpty,
              FileManager.default.fileExists(atPath: options.inputPath) else {
            failureSummary = String(localized: "Pick an extension first.")
            phase = .failed
            userRunEnded?(.failed)
            return
        }
        if options.appName.isEmpty {
            options.appName = URL(fileURLWithPath: options.inputPath)
                .deletingPathExtension().lastPathComponent
        }

        // The Xcode and signing answers are measured off the main actor, so the
        // card shows "Checking Xcode…" while they are read.
        phase = .checking
        convertCheck = Task { @MainActor [weak self] in
            guard let self else { return }
            let snapshot = await self.probe.snapshot()
            guard !Task.isCancelled else { return }
            let carried = await self.carryPendingSettings()
            // cancel() clears convertCheck while the settings are read. The copy made
            // for the abandoned run goes with it.
            guard !Task.isCancelled else {
                carried?.staged?.finish()
                return
            }
            self.convertCheck = nil
            self.beginConversion(with: snapshot, carried: carried)
        }
    }

    /// Seeds the pending settings into a copy of the input, off the main actor. Nil
    /// when no settings are pending.
    private func carryPendingSettings() async -> SettingsCarryOver.Outcome? {
        guard let carry = pendingSettingsCarry else { return nil }
        let source = URL(fileURLWithPath: options.inputPath)
        return await Task.detached(priority: .userInitiated) {
            SettingsCarryOver.apply(to: source, carry: carry)
        }.value
    }

    /// The Xcode gate, the signing gate and the start of the run, once the toolchain
    /// answer is in. `cancel()` abandons the check before this runs. `carried` is the
    /// seeded copy for this run, and it is deleted again on every path that doesn't
    /// start a run.
    private func beginConversion(with snapshot: ToolchainProbe.Snapshot,
                                 carried: SettingsCarryOver.Outcome?) {
        // Full Xcode is required to package + sign the extension (Apple ships the
        // Safari packager only with Xcode). Detect it up front and explain, rather
        // than letting the run die deep inside xcodebuild with a cryptic log.
        guard snapshot.xcode == .ready else {
            carried?.staged?.finish()
            xcodeStatus = snapshot.xcode
            needsXcode = true
            failureSummary = Self.xcodeMessage(for: snapshot.xcode)
            phase = .failed
            Feedback.failure()
            userRunEnded?(.needsXcode)
            return
        }

        // The teams come from the probe, which is refreshed whenever the app becomes
        // active. So the row that lets the user pick between two accounts is picking
        // between the current two.
        signingTeams = snapshot.teams

        // The CLI silently falls back to ad-hoc signing when Xcode has no Apple
        // account — and Safari disables ad-hoc extensions on every quit. Warn
        // up front instead of letting the extension quietly vanish later.
        if !adhocAcknowledged, !adhocBypassOnce, !signingWarningAnsweredForBatch, signingTeams.isEmpty {
            carried?.staged?.finish()
            if batchActive {
                // A batch settles the signing question when it starts. An item that
                // reaches the question now fails with the reason, rather than raising
                // an alert under the batch sheet.
                failureSummary = T("queue.reason.signing_question")
                phase = .failed
                userRunEnded?(.failed)
                return
            }
            adhocDespiteAccount = snapshot.xcodeAccountPresent
            phase = .idle
            // Surface the alert even for headless vibeduck:// installs. It lives
            // on the main window, which may be closed while the menu-bar item keeps the app running.
            MainWindow.show()
            showAdhocWarning = true
            return
        }
        // Past the gate, so the pass has done its job. The ad-hoc label that the
        // parked question set describes that question only, so this run starts without it.
        adhocBypassOnce = false
        adhocDespiteAccount = false

        // Sign with the best team this Mac has. The id goes to the CLI explicitly:
        // left to detect a team itself it takes whichever Xcode cached first, which
        // on a Mac with a personal team and a paid one isn't the paid one.
        options.useTeam(signingTeam?.id)

        installedAppPath = nil
        failureSummary = nil
        lastReachedTrackPhase = nil
        lastBuildAdHoc = false
        let tooLargeNotice = carried?.tooLarge == true ? T("settings.carry.too_large") : nil
        settingsNotice = tooLargeNotice
        if let note = carried?.note ?? tooLargeNotice { appendLog("→ \(note)") }
        runStaged = carried?.staged
        // The run analyzes it anyway, and a refusal is read off its log.
        compatibilityCheck?.cancel()
        phase = .extracting
        options.advanced = AdvancedConversionSettings.current
        // The engine converts the seeded copy when there is one. `options.inputPath`
        // stays the source, which is what history archives.
        // Ask the CLI to launch the host app hidden (it still registers with
        // Safari) so its window doesn't pop over the converting card, which
        // `completeFinishing()` opens once the run is done. The request only
        // sends the flag to an engine that knows it.
        // The arguments are built when the run starts, not here: a first install of the
        // engine happens inside `runCLI`, and the version-gated flags depend on it.
        let request = options.request(inputPath: carried?.input.path, backgroundLaunch: true)
        let engine = self.updater
        runCLI { request.arguments(cliVersion: engine.installedVersion) }
    }

    /// The run in flight has ended, or never started. Deletes its seeded settings
    /// copy: the copy holds the settings in plain text, so it must not outlive the run.
    private func endRun() {
        runStaged?.finish()
        runStaged = nil
    }

    /// "Convert Anyway" on the signing warning: run this one conversion without
    /// the gate. The next one asks again unless the user silences the warning in
    /// Settings.
    func convertIgnoringSigning() {
        adhocBypassOnce = true
        if batchActive { signingWarningAnsweredForBatch = true }
        userConvert()
    }

    /// Records a delivered run, then ends it. The reads that inspect the built app
    /// and unpack the source run off the main actor, so the run ends once its record
    /// is in. Records therefore land in run order, and a batch's next item starts
    /// only after its own record.
    private func recordFinishedRun() {
        // Manifest name unless it's an unresolved __MSG_ i18n key; then the store
        // display name (appName), then the filename — which for store installs is
        // the random-looking extension id, so it's the last resort.
        let name = extInfo?.name.hasPrefix("__MSG_") == false
            ? extInfo!.name
            : (!options.appName.isEmpty
                ? options.appName
                : URL(fileURLWithPath: options.inputPath).deletingPathExtension().lastPathComponent)
        // The source is the unseeded input: the history archives it, so the settings
        // copy the run converted never reaches the archive or a migration export.
        let run = FinishedRun(name: name,
                              sourcePath: options.inputPath,
                              appName: options.appName,
                              installedPath: installedAppPath,
                              iconData: extInfo?.icon?.pngData(),
                              storeId: pendingStoreId,
                              chromeId: pendingChromeId ?? pendingStoreId,
                              version: extInfo?.version,
                              debug: runUsedDebug)
        pendingStoreId = nil
        pendingChromeId = nil
        // Delivered, so the settings have been carried; a later conversion of this
        // input must not seed them again. A failed run keeps them for Try Again.
        pendingSettingsCarry = nil
        // The install is done and nothing can supersede the run while it is recorded:
        // cancel is refused until the record is in, so the result below always stands.
        recording = Task { @MainActor [weak self] in
            guard let self else { return }
            let facts = await self.measureRun(run)
            self.recording = nil
            // Read the artifact, because a run can succeed and still have come out
            // ad-hoc.
            self.lastBuildAdHoc = facts.build.adHoc
            self.history.add(name: run.name, sourcePath: run.sourcePath,
                             appName: run.appName,
                             installedPath: run.installedPath,
                             build: facts.build,
                             iconData: run.iconData,
                             storeId: run.storeId,
                             chromeId: run.chromeId ?? facts.chromeId,
                             version: run.version,
                             debug: run.debug)
            ExtensionHealthMonitor.shared.scanSoon()
            self.finishUserPhase(code: 0, failure: nil)
            self.userRunEnded?(.installed)
        }
    }

    /// Honest, per-state guidance for the Xcode gate. Each case names exactly
    /// what's wrong and what the button will do, so a user who already has Xcode
    /// never hits the same dead-end "install Xcode" text again.
    static func xcodeMessage(for status: CLIRunner.XcodeStatus) -> String {
        switch status {
        case .ready:
            return ""
        case .notInstalled:
            return String(localized: "Building a Safari extension needs Apple's Xcode, so Vibeduck can't bundle it. It's free on the App Store.")
        case let .notSelected(dev):
            // Name the copy: with an Xcode beta beside a release, "point macOS at
            // Xcode" is otherwise a blind switch between two different Xcodes.
            return String(localized: "\(Self.appName(developerDir: dev)) is installed, but macOS is still pointed at the Command Line Tools. Vibeduck can point macOS at it for you; you'll be asked for your password.")
        case .setupIncomplete:
            return String(localized: "Xcode hasn't finished its first-launch setup, so nothing can build yet. Vibeduck can accept the license and install the missing components. You'll be asked for your password, and it takes a few minutes.")
        case .installIncomplete:
            return String(localized: "This copy of Xcode is missing the pieces that build Safari extensions, so the install is incomplete or damaged. Reinstalling Xcode should sort it out.")
        }
    }

    /// Display name of the Xcode behind a developer dir ("Xcode", "Xcode-beta"),
    /// falling back to "Xcode" for a path that isn't inside an app bundle.
    private static func appName(developerDir: String) -> String {
        let app = URL(fileURLWithPath: developerDir)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return app.pathExtension == "app"
            ? app.deletingPathExtension().lastPathComponent
            : "Xcode"
    }

    /// Open Xcode's App Store page so the user can install it in one click.
    func openXcodeInstall() {
        // Apple\u{2019}s Xcode App Store product page.
        if let url = URL(string: "macappstore://apps.apple.com/app/xcode/id497799835") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Apple's developer downloads, filtered to Xcode. The route for anyone the
    /// App Store can't serve: a macOS beta (where the released Xcode won't run)
    /// or a Mac that needs an older Xcode. Free Apple ID, same as signing.
    func openXcodeDeveloperDownloads() {
        if let url = URL(string: "https://developer.apple.com/download/all/?q=xcode") {
            NSWorkspace.shared.open(url)
        }
    }

    /// One-click recovery for the "Xcode installed but not selected" trap: point
    /// macOS at Xcode (admin prompt), then, if that clears the gate, resume the
    /// conversion the user was trying to run.
    func fixXcodeSelection() {
        guard case let .notSelected(dev) = xcodeStatus else { return }
        runXcodeFix { CLIRunner.selectXcode(developerDir: dev) }
    }

    /// One-click recovery for a fresh Xcode that hasn't finished first-launch.
    func finishXcodeSetup() {
        runXcodeFix { CLIRunner.finishXcodeFirstLaunch() }
    }

    /// Run a privileged fix off the main thread, then act on what actually
    /// happened. Reporting the command's own output matters: a fix that cannot
    /// work otherwise looks exactly like one the user cancelled, which is how a
    /// stuck machine ends up clicking the same button forever.
    private func runXcodeFix(_ fix: @escaping () -> CLIRunner.FixOutcome) {
        guard !xcodeFixing else { return }
        xcodeFixing = true
        Task.detached(priority: .userInitiated) {
            let outcome = fix()
            await MainActor.run { self.applyXcodeFix(outcome) }
        }
    }

    private func applyXcodeFix(_ outcome: CLIRunner.FixOutcome) {
        xcodeFixing = false
        // The fix changed the machine, so the cached toolchain answer is stale.
        probe.invalidate()
        switch outcome {
        case .fixed:
            clearXcodeGateAndRetry()
        case .cancelled:
            recheckXcode()
        case let .failed(detail):
            recheckXcode()
            let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            appendLog("\u{2717} " + trimmed)
            // The card stays readable; the untruncated text is in the log the
            // failure view can copy.
            let short = trimmed.count > 300
                ? String(trimmed.prefix(300)) + "\u{2026}"
                : trimmed
            failureSummary = (failureSummary.map { $0 + "\n\n" } ?? "") + String(localized: "Xcode said: ") + short
        }
    }

    /// Re-diagnose Xcode; drop the gate if it's now clear. Called when the app
    /// regains focus so a finished download/install/switch clears the card
    /// without the user hunting for a "try again" button. Keeps the picked
    /// extension so the CTA falls back to "Convert & Install".
    func recheckXcode() {
        // Someone who joined the Developer Program in another window shouldn't
        // have to relaunch to see the year they now sign for.
        refreshSigningTeams()
        // Same trip: the focus regain after "Turn On in Safari" is when the
        // store-button nudge learns it can stand down.
        refreshStoreButton()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let snapshot = await self.probe.snapshot()
            self.applyToolchainRecheck(snapshot)
        }
    }

    private func applyToolchainRecheck(_ snapshot: ToolchainProbe.Snapshot) {
        // Signing into Xcode and switching back should be enough. Resume the
        // parked conversion the same way the Xcode gate's one-click fixes do.
        if needsAppleAccount, !snapshot.teams.isEmpty {
            needsAppleAccount = false
            failureSummary = nil
            phase = .idle
            if !options.inputPath.isEmpty { userConvert() }
            return
        }
        guard needsXcode else { return }
        let status = snapshot.xcode
        xcodeStatus = status
        if status == .ready {
            needsXcode = false
            failureSummary = nil
            if phase == .failed { phase = .idle }
        } else {
            failureSummary = Self.xcodeMessage(for: status)
        }
    }

    /// Gate is clear after a one-click fix: resume the conversion in flight, or
    /// just drop the card if there's nothing queued.
    private func clearXcodeGateAndRetry() {
        needsXcode = false
        xcodeStatus = .ready
        failureSummary = nil
        if options.inputPath.isEmpty { phase = .idle }
        else { phase = .idle; userConvert() }
    }

    /// Reveal a previously-installed extension app in Finder (used by history).
    func reveal(path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// Re-run a past conversion: reload its source and kick off the one-tap flow.
    /// Does nothing while a conversion, a batch, a store download or a finishing card
    /// is in flight, because resetting the flow would rewrite the run that owns it.
    func reconvert(_ record: ConversionRecord) {
        guard canStartNewFlow, !phase.isFinishing else { return }
        guard FileManager.default.fileExists(atPath: record.sourcePath) else {
            // Nothing is left to convert, so the input is cleared and Try Again asks for a file.
            resetUserFlow()
            failureSummary = String(localized: "The original file has moved or been deleted, so it can't be converted again. It was at \(record.sourcePath).")
            phase = .failed
            return
        }
        resetUserFlow()
        selectInput(path: record.sourcePath)
        // Same app name as the record, so the rebuild lands on the same .app
        // and history replaces this record instead of adding a second one.
        options.appName = record.resolvedAppName
        // The store and Chrome ids are what let auto-update and the store page
        // recognise this extension, so the new run carries them over.
        pendingStoreId = record.storeId
        pendingChromeId = record.chromeId
        reconvertRecordID = record.id
        userConvert()
    }

    /// What Try Again does for the failure on screen, decided by what failed and
    /// what the attempt was started from.
    enum RetryAction: Equatable {
        /// The input is missing or moved, or the extension can't convert: pick a file.
        case chooseFile
        /// A failed reconvert: convert that same history record again.
        case reconvert(UUID)
        /// A Chrome Web Store download failed: download the same extension again.
        case storeDownload(StoreRequest)
        /// Any other failure: run the picked input again.
        case rerun
    }

    /// The action Try Again takes now. A store download failure comes first, because
    /// no input is picked yet. A reconvert whose record has since been removed falls
    /// back to running the picked input again.
    var retryAction: RetryAction {
        if let request = lastStoreRequest { return .storeDownload(request) }
        if compatibility != nil || !inputIsAvailable { return .chooseFile }
        if let id = reconvertRecordID, history.records.contains(where: { $0.id == id }) {
            return .reconvert(id)
        }
        return .rerun
    }

    /// Whether the picked input is still on disk.
    private var inputIsAvailable: Bool {
        !options.inputPath.isEmpty && FileManager.default.fileExists(atPath: options.inputPath)
    }

    /// Records a store download that failed, and shows it as a failed run. Try Again
    /// then downloads the same extension again.
    func failStoreDownload(_ request: StoreRequest, summary: String) {
        lastStoreRequest = request
        failureSummary = summary
        phase = .failed
    }

    /// Try Again after a failed run, routed by `retryAction`. A failed store download
    /// downloads the same extension again. A missing or unusable input opens the
    /// picker. A failed reconvert converts its record again. Any other failure runs
    /// the picked input again, keeping its name and store identity, because
    /// `resetUserFlow()` would clear the file the user would then pick again.
    func retry() {
        guard canStartNewFlow else { return }
        switch retryAction {
        case let .storeDownload(request):
            WebStoreLinkInstall.start(extensionId: request.id, name: request.name, vm: self)
        case .chooseFile:
            resetUserFlow()
            pickInput(allowBatch: true)
        case let .reconvert(id):
            guard let record = history.records.first(where: { $0.id == id }) else { return }
            reconvert(record)
        case .rerun:
            clearRunOutcome()
            needsXcode = false
            needsAppleAccount = false
            xcodeStatus = .ready
            userConvert()
        }
    }

    /// Stops the run in flight and returns to the idle card with the same
    /// extension still picked, so Convert can be pressed again without picking it.
    func cancelKeepingSelection() {
        guard !isRecordingRun else { return }
        cancel()
        clearRunOutcome()
    }

    /// Clears what the last run left on screen: the phase, the install result,
    /// and the failure. The picked input and its name are left alone.
    private func clearRunOutcome() {
        phase = .idle
        installedAppPath = nil
        failureSummary = nil
        lastReachedTrackPhase = nil
        lastBuildAdHoc = false
    }

    /// Put the whole log on the pasteboard (used by the failure card).
    func copyLog() {
        publishLog()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logLines.joined(separator: "\n"), forType: .string)
    }

    func resetUserFlow() {
        phase = .idle
        installedAppPath = nil
        failureSummary = nil
        extInfo = nil
        needsXcode = false
        needsAppleAccount = false
        lastBuildAdHoc = false
        reconvertRecordID = nil
        lastStoreRequest = nil
        options.inputPath = ""
        compatibilityCheck?.cancel()
        compatibility = nil
        options.appName = ""
        // A store install that stopped early would otherwise stamp its id on
        // the next, unrelated conversion.
        pendingStoreId = nil
        pendingChromeId = nil
        pendingSettingsCarry = nil
        settingsNotice = nil
    }

    /// Starts the engine run. `makeArgs` runs only once the engine is in place, so the
    /// flags an engine version gates are chosen for the engine that will convert.
    /// `installAttempted` is set once this attempt has already tried the pinned install,
    /// so the run that follows that try never installs again.
    private func runCLI(makeArgs: @escaping () -> [String], installAttempted: Bool = false) {
        if let err = options.validationError() {
            endRun()
            appendLog("✗ \(err)")
            failureSummary = err
            phase = .failed
            userRunEnded?(.failed)
            return
        }
        // No pinned engine yet (first launch, a different engine on disk, or the
        // launch install hasn't landed): install it once, then start the run.
        // `isRunning` covers the install too, so a second click can't queue a
        // second conversion behind the same install, and Sparkle won't relaunch
        // us mid-install. A failed install, or a swap deferred behind a rebuild, runs the
        // conversion on the engine already on disk. The run never reinstalls, so a missing
        // pin can't loop back into a download.
        if !installAttempted, !updater.isPinnedInstalled {
            isRunning = true
            let generation = pipeline.beginAttempt()
            Task {
                let ok = await ensureCLIInstalled()
                // Cancelled while the download ran (cancel() bumps the
                // generation), or a newer run took over.
                guard isRunning, pipeline.generation == generation else { return }
                isRunning = false
                guard ok else {
                    endRun()
                    failureSummary = cliInstallError ?? String(localized: "The converter engine could not be installed.")
                    phase = .failed
                    userRunEnded?(.failed)
                    return
                }
                runCLI(makeArgs: makeArgs, installAttempted: true)
            }
            return
        }
        isRunning = true
        let generation = pipeline.beginAttempt()
        let args = makeArgs()
        runUsedDebug = args.contains("--debug")
        appendLog("$ viaduct \(args.joined(separator: " "))")
        Task { @MainActor [weak self] in
            await self?.pipeline.start(args: args, generation: generation)
        }
    }

    /// Applies one event from the run in flight to the screen. Events of superseded
    /// runs never arrive here.
    private func handle(_ event: ConversionPipeline.Event) {
        switch event {
        case let .line(text):
            appendLog(text)
        case let .phase(next):
            phase = next
            if ConvertPhase.track.contains(next) { lastReachedTrackPhase = next }
            Feedback.step()
        case let .installed(path):
            installedAppPath = path
        case let .exited(exit):
            finishRun(exit)
        case let .launchFailed(message):
            isRunning = false
            endRun()
            appendLog("✗ \(message)")
            failureSummary = message
            phase = .failed
            userRunEnded?(.failed)
        }
    }

    /// The CLI process ended and its run is still current, so the card follows it.
    private func finishRun(_ exit: ConversionPipeline.Exit) {
        isRunning = false
        publishLog()
        appendLog(exit.code == 0 ? "✓ Done." : "✗ Exit \(exit.code).")
        // Refused only for being a webRequest content blocker: it still
        // installs and its element hiding works, so convert it anyway.
        if exit.code != 0, !exit.args.contains("--force"),
           let refused = CompatibilityCheck.refusal(inLog: logLines),
           !refused.isEmpty, refused.allSatisfy(\.isContentBlocker) {
            // The forced run reads the same seeded copy, so it is kept until that run ends.
            // It is the same attempt, so it never installs the engine again.
            runCLI(makeArgs: { exit.args + ["--force"] }, installAttempted: true)
            return
        }
        endRun()
        guard exit.code == 0 else {
            finishUserPhase(code: exit.code, failure: exit.failure)
            userRunEnded?(.failed)
            return
        }
        recordFinishedRun()
    }

    /// The CLI's own failure text, recognised by the `✗` it prefixes errors with.
    static func errorReason(in line: String) -> FailureReason? {
        ConversionPipeline.errorReason(in: line)
    }

    /// The failure card's text for a CLI reason.
    static func failureText(for reason: FailureReason) -> String {
        ConversionPipeline.failureText(for: reason)
    }

    /// How long `.finishing` stays on screen before `.done`: the response of the
    /// spring the stepper settles its last step with (`Theme.Motion.snappy`).
    /// Reduce Motion skips the wait, because that step has no movement to finish.
    private static let finishingSettleSeconds: Double = 0.22

    private func finishUserPhase(code: Int32, failure: FailureReason?) {
        if code == 0 {
            // The CLI is done, but the stepper must show its last step complete
            // on screen before the Delivered card replaces it. Completion is
            // scheduled once for both window states, so a hidden window and a
            // visible one take the same path. A newer run, or a cancel, moves
            // the pipeline's generation on and leaves this completion alone.
            phase = .finishing
            let generation = pipeline.generation
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let settle = reduceMotion ? 0 : Self.finishingSettleSeconds
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(settle * 1_000_000_000))
                guard let self, self.pipeline.generation == generation else { return }
                self.completeFinishing()
            }
        } else {
            if let verdict = CompatibilityCheck.verdict(fromLog: logLines) {
                compatibility = verdict
                failureSummary = verdict.message
            } else {
                failureSummary = failure.map(Self.failureText(for:))
                    ?? String(localized: "The conversion stopped partway through. Copy the log to see what failed, or report it.")
            }
            phase = .failed
            Feedback.failure()
        }
    }

    /// Moves `.finishing` to `.done` once the last step has settled. Marks the
    /// flow done and opens the converted extension app so its enable-in-Safari
    /// window appears after the card, never over it (the CLI's own install
    /// launch is hidden via --background-launch).
    func completeFinishing() {
        guard phase == .finishing else { return }
        phase = .done
        Feedback.success()
        // A batch opens Safari's settings once at the end instead of launching
        // every converted app over the queue.
        if !batchActive { openConvertedApp() }
    }

    /// Launch the freshly-built Safari Web Extension host app so its enable
    /// sheet appears. Falls back to revealing it in Finder if launch fails.
    func openConvertedApp() {
        guard let path = installedAppPath else { return }
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.openApplication(at: url,
                                           configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if error != nil {
                DispatchQueue.main.async {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
        }
    }

    /// Stops the attempt in flight. Refused while a delivered run is being recorded:
    /// its app is already installed, so it is reported as installed, not cancelled.
    func cancel() {
        guard !isRecordingRun else { return }
        let wasActive = hasActiveAttempt
        pipeline.cancel()
        convertCheck?.cancel()
        convertCheck = nil
        if phase == .checking { phase = .idle }
        appendLog("⚠︎ Cancelled.")
        isRunning = false
        endRun()
        if wasActive { userRunEnded?(.cancelled) }
    }

    // MARK: - Update

    /// Bring the engine to the pinned version: install it when it is missing or
    /// differs from the pin, which covers both upgrades and downgrades. Runs at
    /// launch and whenever the main window appears. A matching engine returns
    /// without network access, and a busy engine defers the swap to the end of
    /// the run in progress.
    func checkForUpdates() {
        Task { await ensureCLIInstalled() }
    }

    /// Reinstall the pinned engine even when it is already in place. Refused
    /// while a run is using the engine, because the swap would pull it out from
    /// under that run.
    func repairEngine() {
        guard !isBusy, !cliInstalling else { return }
        Task { await ensureCLIInstalled(force: true) }
    }

    // MARK: - File pickers

    /// Set the input path, derive a default app name, and inspect for name + icon.
    func selectInput(path: String) {
        // A new input starts with no store identity. Callers that know the
        // identity (store installs, batches, reconvert) set it after this call,
        // so an id left by an abandoned run can't stamp the next extension.
        pendingStoreId = nil
        pendingChromeId = nil
        pendingSettingsCarry = nil
        reconvertRecordID = nil
        lastStoreRequest = nil
        options.inputPath = path
        if options.appName.isEmpty {
            options.appName = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }
        extInfo = nil
        inspecting = true
        ExtensionInspector.inspect(path: path) { [weak self] info in
            guard let self else { return }
            self.inspecting = false
            self.extInfo = info
            // Prefer the manifest name for the app if the user hasn't typed one.
            if let n = info?.name, !n.hasPrefix("__MSG_"), self.options.appName.isEmpty {
                self.options.appName = n
            }
        }
        // Say up front when it can't work, before Xcode or signing come into it.
        // A batch starts converting straight away and
        // gets the same answer from the run's log instead.
        compatibilityCheck?.cancel()
        compatibility = nil
        guard !batchActive else { return }
        compatibilityCheck = Task { [weak self] in
            let verdict = await CompatibilityCheck.run(path: path)
            guard !Task.isCancelled, let self, self.options.inputPath == path,
                  self.phase == .idle else { return }
            self.compatibility = verdict
        }
    }

    /// `allowBatch` lets user mode pick several at once; more than one goes to
    /// the batch queue.
    func pickInput(allowBatch: Bool = false) {
        guard canPickInput else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = allowBatch
        panel.message = panel.allowsMultipleSelection
            ? String(localized: "Choose one or more .zip, .crx, or unpacked extension folders.")
            : String(localized: "Choose a .zip, .crx, or unpacked extension folder.")
        guard panel.runModal() == .OK else { return }
        // A store download can start while the panel is open, from a vibeduck:// link.
        // Its completion picks up the input, so a pick made after it started is dropped.
        guard canPickInput else { return }
        if panel.urls.count > 1 {
            BatchConvert.start(panel.urls, vm: self)
        } else if let url = panel.url {
            selectInput(path: url.path)
        }
    }

}
