import SwiftUI
import AppKit
import ServiceManagement
import Combine
import WidgetKit

@MainActor
final class ConverterViewModel: ObservableObject {
    @Published var options = ConvertOptions()
    @Published var logLines: [String] = []
    @Published var isRunning = false

    // User-mode flow
    @Published var phase: ConvertPhase = .idle
    @Published var installedAppPath: String? = nil
    @Published var failureSummary: String? = nil
    @Published var extInfo: ExtensionInfo? = nil
    @Published var inspecting = false
    /// The number of the inspection the card is waiting on. A pick bumps it, so an
    /// answer that arrives for an input the flow has already left cannot end the
    /// spinner of the one now picked.
    private var inspectionToken = 0
    /// Highest real track phase reached this run — survives the flip to `.failed`
    /// so the failure card can name the step that broke.
    @Published var lastReachedTrackPhase: ConvertPhase? = nil
    /// The exit status of the last failed run, for the failure card's context
    /// line. Nil when the run timed out or stopped before a process started, so
    /// the card never blames an exit code the engine did not produce.
    @Published var lastFailureExitCode: Int? = nil
    /// The technical half of the last failure: the engine's reason, its detail
    /// and the stderr trail, capped by `FailureTechnicalDetail`. The summary
    /// stays in the user's words; this is what gets pasted into a report.
    @Published var failureTechnicalDetail: String? = nil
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

    /// Set when the user needs Xcode for the one thing it is still needed for:
    /// minting the signing certificate. Converting never waits on it — the host
    /// template route needs no Xcode — so this drives the "Xcode only for the
    /// certificate" card, not a conversion blocker.
    @Published var needsXcode = false

    /// The precise reason Xcode can't mint a certificate — drives which one-click
    /// fix the card offers (install / re-select / finish setup) instead of one
    /// dead-end "install Xcode" message that keeps re-failing for users who
    /// already did.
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
    /// It lands in a plain .failed state rather than in `needsXcode`, so without
    /// its own flag the focus-regain recheck skips it and the user has to
    /// relaunch the app before it notices they signed in.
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
    /// What the last run carried over and what it left behind, for the delivered
    /// card. Nil when the run read no browser settings at all.
    @Published var settingsCarryReport: SettingsCarryReport?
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

    /// The user's signing pick: `SigningSelection.autoRaw`, `adhocRaw`, or a team
    /// id. The default is auto, so a Mac that never opens Settings signs with the
    /// best team it has, as before the pick existed.
    @AppStorage("signingSelection") var signingSelectionRaw = SigningSelection.autoRaw

    /// Auto-update installed store extensions when the Chrome Web Store ships a
    /// newer version. Off by default — it polls the CWS, so it's opt-in.
    @AppStorage("autoUpdate") var autoUpdate = false

    /// The stored toggle, read through one name by the update paths.
    var autoUpdateEnabled: Bool { autoUpdate }

    private let runner: ConversionEngine
    private let lease: CLILease
    /// Measures the Xcode and signing answers the checks read. Shared by the app,
    /// injected by tests.
    let probe: ToolchainProbe
    let extensionUpdater: ExtensionUpdater
    /// True while a re-sign writes installed bundles. `BulkActions` installs this
    /// hook, so the quit guard and Sparkle see a re-sign as busy without the view
    /// model depending on the Features layer. False until then is safe: no re-sign
    /// can be running before `BulkActions` exists.
    var extensionResignInFlight: () -> Bool = { false }
    /// The launch and daily-update state lives here, private to the lifecycle
    /// file; the view model reaches it only through narrow methods.
    let lifecycleWatches = LifecycleWatches()
    /// The rolling log's content and publish scheduling; the view model's log
    /// methods only forward to it.
    let log = ConversionLog()
    /// Reads a picked input's name and icon, delivering the result on the main actor.
    typealias InputInspection = (String, @escaping (ExtensionInfo?) -> Void) -> Void

    /// Reads what a delivered run's record needs from disk. Injected by tests so they
    /// can hold a run in its recording step.
    private let measureRun: (FinishedRun) async -> RunRecording.Facts
    /// Reads a picked input's name and icon. Injected by tests so they can land an
    /// inspection after a newer input has been picked.
    private let inspectInput: InputInspection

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
    /// Whether the engine slot is held by anything, mirrored from `CLILease`.
    @Published private(set) var engineBusy = false
    /// The native Safari extension hosts found in the install folders by the last
    /// refresh, newest first. Informational only: the list labels them, and nothing
    /// adopts, rebuilds or re-signs them.
    @Published var nativeExtensions: [NativeExtensionEntry] = []
    /// True once the native-host scan has landed at least once. Until then
    /// `nativeExtensions` is empty because nothing has been read yet, not because
    /// nothing is installed, and the main window's first-run branch waits for it.
    @Published var nativeExtensionsLoaded = false
    /// True while a refresh (prune + recovery + native scan + health rescan) runs.
    @Published var refreshingExtensions = false
    /// Whether the run in flight passed `--debug`, so its history record can say so.
    private var runUsedDebug = false
    /// When the run in flight started, so its stats entry can say how long it took.
    private var runStartedAt: Date?

    /// Runs the user's CLI conversions. Its events come back to `handle(_:)` on
    /// the main actor, and the phase it reads is the one on screen.
    private lazy var pipeline = ConversionPipeline(
        engine: runner,
        lease: lease,
        currentPhase: { [weak self] in self?.phase ?? .idle },
        onEvent: { [weak self] event in self?.handle(event) })

    /// The app's view model uses the defaults. Tests pass a temporary history, a
    /// fake engine, and a probe.
    init(history: ConversionHistory? = nil,
         engine: ConversionEngine = NativeEngine(),
         lease: CLILease = CLILease.shared,
         probe: ToolchainProbe = ToolchainProbe.shared,
         measure: @escaping (FinishedRun) async -> RunRecording.Facts = RunRecording.measure,
         inspect: @escaping InputInspection = ExtensionInspector.inspect) {
        self.history = history ?? ConversionHistory()
        self.runner = engine
        self.lease = lease
        self.probe = probe
        self.measureRun = measure
        self.inspectInput = inspect
        self.extensionUpdater = ExtensionUpdater(history: self.history, engine: engine,
                                                 lease: lease, probe: probe)
        updaterWatch = extensionUpdater.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        // The log publishes through its debounced flush; this is where the
        // published lines catch up.
        log.onPublish = { [weak self] in
            guard let self else { return }
            logLines = self.log.attemptLines
        }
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

    /// Something holds the CLI or the app's relaunch: a user conversion, a batch
    /// (including one parked before its first item), a background update, an engine
    /// query, a re-sign, or a Chrome Web Store download. Sparkle waits for this to
    /// clear, so the app isn't relaunched under any of them — and the quit guard
    /// reads this same predicate, so a quit Sparkle sends after that wait never
    /// meets a second question.
    var isBusy: Bool {
        hasActiveAttempt || ConversionQueue.shared.isBatchPendingOrRunning || engineBusy
            || extensionUpdater.isRunning || extensionResignInFlight()
            || WebStoreDownloadState.shared.isDownloading
    }

    /// Pure form of `canPickInput`, pinned by tests.
    static func canPickInput(
        hasActiveAttempt: Bool,
        batchActive: Bool,
        downloading: Bool,
        promptUp: Bool,
        resignInFlight: Bool
    ) -> Bool {
        !hasActiveAttempt && !batchActive && !downloading && !promptUp && !resignInFlight
    }

    /// Whether the picker, its File menu item and drops may choose a new input. Only
    /// work that the new input would collide with blocks it: an attempt in flight, a
    /// batch, a store download (its completion picks up the input), a store install
    /// waiting on its official-version question, or a re-sign in flight — a re-sign
    /// takes no engine lease, so a new conversion of the same record would race its
    /// `replaceItemAt` swap and roll the old bundle back over the new one. A background
    /// update and a one-off engine query don't block: the pipeline queues behind them.
    var canPickInput: Bool {
        Self.canPickInput(
            hasActiveAttempt: hasActiveAttempt,
            batchActive: ConversionQueue.shared.isBatchPendingOrRunning,
            downloading: WebStoreDownloadState.shared.isDownloading,
            promptUp: OfficialVersionPrompt.shared.question != nil,
            resignInFlight: extensionResignInFlight()
        )
    }

    /// Whether a new flow may start or replace the one on screen: a batch, a reconvert,
    /// an import, a store install or a Retry. It is `canPickInput` plus the signing
    /// alert that is still up for a parked run, which a new flow would silently answer.
    var canStartNewFlow: Bool {
        canPickInput && !showAdhocWarning
    }

    // MARK: - Convert

    /// Whether a background extension update is rebuilding an app. It holds the
    /// engine slot, and quitting now would interrupt the install it is writing.
    var isUpdatingExtensions: Bool { extensionUpdater.isRunning }

    /// Polls the extension store for updates now. The launch hook and the
    /// daily timer in the lifecycle file go through this; the weekly
    /// per-record gate inside keeps CWS polling rare.
    func updateStoreExtensionsIfNeeded() {
        extensionUpdater.updateIfNeeded()
    }

    /// Whether an attempt is starting, running, or ending. The batch queue and every
    /// guard that would replace the input or the run's settings read this, so the
    /// window between a click and the engine's first line counts as busy.
    var hasActiveAttempt: Bool { isRunning || convertCheck != nil || recording != nil }


    /// The main Convert button: a locally picked input gets the official-version
    /// question here first, once per session per extension. The plain
    /// `userConvert()` stays the internal path for the queue, the Xcode-fix
    /// resumes and the store flow, which confirmed with the user already.
    func userConvertWithOfficialCheck() {
        let path = options.inputPath
        guard !path.isEmpty else { userConvert(); return }
        let storeId = pendingStoreId
        Task { @MainActor [weak self] in
            // A store download already knows its id; only a local pick reads
            // the manifest, off the main thread like the banner does it.
            let chromeId: String?
            if let storeId {
                chromeId = storeId
            } else {
                // Reading the manifest key may extract the archive, which blocks
                // the thread it waits on: run it on a thread of its own.
                chromeId = (try? await ProcessSupervisor.offPool {
                    ExtensionIdentity.chromeId(forSource: path)
                }) ?? nil
            }
            guard let self else { return }
            OfficialVersionPrompt.shared.checkBeforeLocalConvert(chromeId: chromeId) { [weak self] in
                self?.userConvert()
            }
        }
    }

    /// Starts one attempt. The attempt ends through `userRunEnded` on every path,
    /// including the ones that stop before a run (missing input, the signing
    /// question), so a batch never waits on an attempt that is gone.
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
        // card shows the checking phase's title while they are read.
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
        // Staging seeds the snapshot into a copy of the input, which unpacks the
        // source archive: that blocks the thread it waits on, so it runs on a
        // thread of its own. A cancelled caller gets no carry-over, which is safe.
        return await (try? ProcessSupervisor.offPool {
            SettingsCarryOver.apply(to: source, carry: carry)
        }) ?? nil
    }

    /// The signing gate and the start of the run, once the toolchain answer is in.
    /// `cancel()` abandons the check before this runs. `carried` is the seeded copy
    /// for this run, and it is deleted again on every path that doesn't start a run.
    /// Xcode is recorded but never gated on: it is only what mints a certificate.
    private func beginConversion(with snapshot: ToolchainProbe.Snapshot,
                                 carried: SettingsCarryOver.Outcome?) {
        // A conversion assembles the host template the app ships and signs it with
        // `codesign`, so it needs no Xcode at all. Xcode's one remaining job is
        // minting the Apple Development certificate, which is a setup step the
        // user may skip — so its state is recorded here, and never stops a run.
        xcodeStatus = snapshot.xcode

        // The teams come from the probe, which is refreshed whenever the app becomes
        // active. So the row that lets the user pick between two accounts is picking
        // between the current two.
        signingTeams = snapshot.teams

        // The CLI silently falls back to ad-hoc signing when Xcode has no Apple
        // account — and Safari disables ad-hoc extensions on every quit. Warn
        // up front instead of letting the extension quietly vanish later. A user
        // who picked ad-hoc signing already accepted exactly that, so the warning
        // would only tell them what they chose.
        if !adhocAcknowledged, !adhocBypassOnce, !signingWarningAnsweredForBatch,
           SigningSelection(raw: signingSelectionRaw) != .adhoc, signingTeams.isEmpty {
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

        // Sign with the team the user picked. Auto means the best team this Mac
        // has, and the id goes to the CLI explicitly: left to detect a team itself
        // it takes whichever Xcode cached first, which on a Mac with a personal
        // team and a paid one isn't the paid one.
        options.useTeam(SigningSelection.teamArgument(selection: signingSelectionRaw,
                                                      teams: signingTeams))

        installedAppPath = nil
        failureSummary = nil
        lastReachedTrackPhase = nil
        lastFailureExitCode = nil
        failureTechnicalDetail = nil
        lastBuildAdHoc = false
        let tooLargeNotice = carried?.tooLarge == true ? T("settings.carry.too_large") : nil
        settingsNotice = tooLargeNotice
        settingsCarryReport = carried?.report
        if let note = carried?.note ?? tooLargeNotice { appendLog("→ \(note)") }
        runStaged = carried?.staged
        // There is no pre-flight analyzer any more: a refusal is read off the run's
        // own log.
        compatibilityCheck?.cancel()
        phase = .extracting
        options.advanced = AdvancedConversionSettings.current
        // The engine converts the seeded copy when there is one. `options.inputPath`
        // stays the source, which is what history archives.
        // The request asks for the host app to launch hidden (it still registers
        // with Safari) so its window doesn't pop over the converting card, which
        // `completeFinishing()` opens once the run is done. The native engine has no
        // flag for it yet, so `nativeArguments()` leaves it out and the app opens the
        // way the engine opens it.
        let request = options.request(inputPath: carried?.input.path, backgroundLaunch: true)
        runCLI { request.nativeArguments() }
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

    /// The name this run is recorded under: the manifest name unless it's an
    /// unresolved `__MSG_` i18n key, then the store display name (appName), then the
    /// filename — which for store installs is the random-looking extension id, so it
    /// is the last resort. A failed run has the same fields, so both use this rule.
    private var runDisplayName: String {
        if let name = extInfo?.name, !name.hasPrefix("__MSG_") { return name }
        if !options.appName.isEmpty { return options.appName }
        let file = URL(fileURLWithPath: options.inputPath).deletingPathExtension().lastPathComponent
        return file.isEmpty ? String(localized: "Unknown extension") : file
    }

    /// Records a delivered run, then ends it. The reads that inspect the built app
    /// and unpack the source run off the main actor, so the run ends once its record
    /// is in. Records therefore land in run order, and a batch's next item starts
    /// only after its own record.
    private func recordFinishedRun() {
        let name = runDisplayName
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
        // Read the clock here, not after the artifact inspection, so the recorded
        // seconds are the engine's run and not the bookkeeping that follows it.
        let elapsed = runStartedAt.map { Int(Date().timeIntervalSince($0).rounded()) }
        recording = Task { @MainActor [weak self] in
            guard let self else { return }
            let facts = await self.measureRun(run)
            self.recording = nil
            // Read the artifact, because a run can succeed and still have come out
            // ad-hoc.
            self.lastBuildAdHoc = facts.build.adHoc
            let added = self.history.add(name: run.name, sourcePath: run.sourcePath,
                                         appName: run.appName,
                                         installedPath: run.installedPath,
                                         build: facts.build,
                                         iconData: run.iconData,
                                         storeId: run.storeId,
                                         chromeId: run.chromeId ?? facts.chromeId,
                                         version: run.version,
                                         debug: run.debug)
            // A conversion can install over a path whose origin was cached
            // (e.g. a native app of the same name); drop stale entries.
            ConversionRecord.clearOriginCache()
            // A rebuild of a removed record puts the app back, so its row must stop
            // reading as gone now rather than after the delayed scan. The record
            // `add` stored is the one to clear, not whatever sits at the front of
            // the list. The scan below still runs: it re-reads PlugInKit and drops
            // the announced pair.
            ExtensionHealthMonitor.shared.clearRemoved(added.id)
            self.recordStat(outcome: .ok,
                            chromeId: run.chromeId ?? facts.chromeId,
                            extensionVersion: run.version,
                            source: run.storeId == nil ? .file : .store,
                            adHoc: facts.build.adHoc,
                            seconds: elapsed)
            ExtensionHealthMonitor.shared.scanSoon()
            self.noteFinishedRun(.done, name: run.name)
            self.finishUserPhase(code: 0, failure: nil)
            self.userRunEnded?(.installed)
        }
    }

    /// The store the widget's snapshot goes in, or nil when this Mac has nowhere to
    /// put it yet: the widget's own container only exists once the widget has run.
    /// Nil is the safe answer — the widget shows its empty state and the next run
    /// writes it.
    ///
    /// A test run never writes one: the container belongs to the machine, not to the
    /// test, and a snapshot written from a fake run would show up in the real widget.
    private var widgetSnapshotStore: WidgetSnapshotStore? {
        guard !TestHost.isRunning else { return nil }
        return WidgetSnapshotStore.forWidget(ofApp: Bundle.main.bundleIdentifier)
    }

    /// Publishes a finished run to the widget, and asks WidgetKit to redraw now
    /// instead of at its next scheduled refresh.
    private func noteFinishedRun(_ status: WidgetSnapshot.Status, name: String) {
        guard let store = widgetSnapshotStore else { return }
        let run = WidgetSnapshot.LastRun(name: name, status: status, finishedAt: Date())
        store.write(WidgetSnapshot(lastRun: run, totalCount: history.records.count))
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Rewrites the widget's snapshot from the history at launch, so a widget added
    /// later still shows what this Mac has converted. The last run stays as the
    /// previous snapshot had it: a launch says nothing about a conversion, and a
    /// restart must not turn a failed run into a delivered one.
    func refreshWidgetSnapshot() {
        guard let store = widgetSnapshotStore else { return }
        let newest = history.records.first
        store.write(WidgetSnapshot.refreshed(previous: store.read(),
                                             newestName: newest?.name,
                                             newestDate: newest?.date,
                                             totalCount: history.records.count))
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Records what this attempt did, for the compatibility table. Nothing here
    /// reaches the user: a stats write that fails is logged and forgotten, and
    /// nothing is sent anywhere — a report leaves the Mac only when the user
    /// presses the button on the failure card, and it goes to the maintainer's form
    /// endpoint.
    private func recordStat(outcome: ConversionStat.Outcome,
                            chromeId: String?,
                            extensionVersion: String?,
                            source: ConversionStat.Source,
                            failure: FailureReason? = nil,
                            compatibility verdict: CompatibilityVerdict? = nil,
                            adHoc: Bool? = nil,
                            seconds: Int? = nil,
                            failureKind: String? = nil) {
        let stat = ConversionStat(
            day: StatsEnvironment.day(),
            appVersion: StatsEnvironment.appVersion,
            build: StatsEnvironment.build,
            macOS: StatsEnvironment.macOS,
            arch: StatsEnvironment.arch,
            engineVersion: NativeEngine.version,
            outcome: outcome,
            // The key already names the kind; the prefix belongs to the copy table.
            // A failure the table doesn't know is the most interesting one, so it is
            // recorded as `unknown`: nil would read as a success in the same field.
            // A caller that knows the kind (a deadline stop, say) names it directly.
            failureKind: failureKind
                ?? failure?.causeKey?.replacingOccurrences(of: "failure.cause.", with: "")
                ?? (outcome == .failed ? "unknown" : nil),
            compatibility: verdict.flatMap { $0.categories.isEmpty ? nil : $0.categories },
            chromeId: chromeId,
            extensionVersion: extensionVersion,
            source: source,
            adHoc: adHoc,
            debug: runUsedDebug,
            seconds: seconds ?? runStartedAt.map { Int(Date().timeIntervalSince($0).rounded()) })
        runStartedAt = nil
        ConversionStatsStore.application.append(stat)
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
        // No engine ran for this one: the download failed before a conversion.
        lastFailureExitCode = nil
        failureTechnicalDetail = nil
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
            // Re-measure instead of assuming: a fix that left a below-minimum
            // Xcode must not be erased by a hardcoded .ready here — the probe
            // re-runs and beginConversion reads the real status from it.
            probe.invalidate()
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
        lastFailureExitCode = nil
        failureTechnicalDetail = nil
        lastBuildAdHoc = false
    }


    func resetUserFlow() {
        phase = .idle
        installedAppPath = nil
        failureSummary = nil
        lastReachedTrackPhase = nil
        lastFailureExitCode = nil
        failureTechnicalDetail = nil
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
        settingsCarryReport = nil
    }

    /// Starts the engine run. `makeArgs` builds the arguments, so the flags an engine
    /// version gates are chosen for the bundled engine that will convert.
    private func runCLI(makeArgs: @escaping () -> [String]) {
        if let err = options.validationError() {
            endRun()
            appendLog("✗ \(err)")
            failureSummary = err
            // Refused before the engine ran: no exit status and no output.
            lastFailureExitCode = nil
            failureTechnicalDetail = nil
            // The engine never started, so the run says nothing about the
            // extension: the request was refused before it could.
            recordStat(outcome: .invalidInput,
                       chromeId: pendingChromeId ?? pendingStoreId,
                       extensionVersion: extInfo?.version,
                       source: pendingStoreId == nil ? .file : .store)
            phase = .failed
            userRunEnded?(.failed)
            return
        }
        isRunning = true
        runStartedAt = Date()
        let generation = pipeline.beginAttempt()
        let args = makeArgs()
        runUsedDebug = args.contains("--debug")
        appendLog("$ vibeduck-engine \(args.joined(separator: " "))")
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
            // The process never started, so there is no exit status and no
            // engine output to show as technical detail.
            lastFailureExitCode = nil
            failureTechnicalDetail = nil
            recordStat(outcome: .engineLaunchFailed,
                       chromeId: pendingChromeId ?? pendingStoreId,
                       extensionVersion: extInfo?.version,
                       source: pendingStoreId == nil ? .file : .store)
            phase = .failed
            userRunEnded?(.failed)
        }
    }

    /// The CLI process ended and its run is still current, so the card follows it.
    private func finishRun(_ exit: ConversionPipeline.Exit) {
        isRunning = false
        // The exit verdict joins the log before it is published, so the published
        // log a failure card reads already ends with it.
        if exit.code == 0 {
            publishLog()
            appendLog("✓ Done.")
        } else {
            appendLog("✗ Exit \(exit.code).")
            publishLog()
        }
        // Refused only for being a webRequest content blocker: it still
        // installs and its element hiding works, so convert it anyway. The
        // refusal prose is the node engine's, and the native engine rejects
        // the unknown `--force` flag outright, so a contract run never retries.
        if exit.code != 0, !exit.args.contains("--force"), !exit.contract,
           let refused = CompatibilityCheck.refusal(inLog: logLines),
           !refused.isEmpty, refused.allSatisfy(\.isContentBlocker) {
            // The forced run reads the same seeded copy, so it is kept until that run ends.
            runCLI(makeArgs: { exit.args + ["--force"] })
            return
        }
        endRun()
        guard exit.code == 0 else {
            finishUserPhase(code: exit.code, failure: exit.failure, timedOut: exit.timedOut)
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

    private func finishUserPhase(code: Int32, failure: FailureReason?, timedOut: Bool = false) {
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
            // A deadline stop is not a verdict the log can answer: the engine was
            // killed mid-run, so the card says so instead of pointing at a log whose
            // last line is a phase, not a cause.
            let verdict = timedOut ? nil : CompatibilityCheck.verdict(fromLog: logLines)
            if let verdict {
                compatibility = verdict
                failureSummary = verdict.message
            } else if timedOut {
                let minutes = Int(ConversionPipeline.userRunTimeout / 60)
                failureSummary = String(localized: "The conversion didn't finish within \(minutes) minutes, so it was stopped. Nothing was installed — try again, and report it if it happens every time.")
            } else {
                failureSummary = failure.map(Self.failureText(for:))
                    ?? String(localized: "The conversion stopped partway through. Copy the log to see what failed, or report it.")
            }
            // The summary speaks to the user; the engine's reason, its detail and
            // the stderr trail go to the card's technical fold, where nothing is
            // folded into (or lost from) the summary above.
            lastFailureExitCode = timedOut ? nil : Int(code)
            failureTechnicalDetail = FailureTechnicalDetail.make(failure: failure, log: logLines)
            recordStat(outcome: .failed,
                       chromeId: pendingChromeId ?? pendingStoreId,
                       extensionVersion: extInfo?.version,
                       source: pendingStoreId == nil ? .file : .store,
                       failure: failure,
                       compatibility: verdict,
                       failureKind: timedOut ? "timeout" : nil)
            phase = .failed
            noteFinishedRun(.failed, name: runDisplayName)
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
        // A different input is a different extension, so the name it converts under
        // is derived from it. Keeping the previous name would install the new
        // extension over the old app and replace its history record. Callers that
        // know the name (reconvert, store installs, the batch queue) set it after
        // this call. Picking the same input again keeps a name the user typed.
        let previousPath = options.inputPath
        options.inputPath = path
        if options.appName.isEmpty || path != previousPath {
            options.appName = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }
        extInfo = nil
        inspecting = true
        inspectionToken += 1
        let inspection = inspectionToken
        inspectInput(path) { [weak self] info in
            guard let self else { return }
            // The newest inspection is the only one that ends the spinner. Tying it
            // to the answered path would leave the card on "Inspecting…" whenever the
            // input was replaced or cleared meanwhile, since a fresh pick sets the
            // flag without waiting for the old answer.
            if self.inspectionToken == inspection { self.inspecting = false }
            // An inspection of an input that has since been replaced must not stamp
            // its name and icon on the one picked after it.
            guard self.options.inputPath == path else { return }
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
