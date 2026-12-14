import SwiftUI
import AppKit

/// First-launch setup: gets a new install to the point where a conversion can
/// succeed (a whole conversion engine, read access to the browsers), offers the
/// store button, then ends on a welcome screen that hands over to Import from
/// Chrome. Paid signing is offered last and is optional — converting does not
/// need it.
@MainActor
final class SetupFlow: ObservableObject {
    static let shared = SetupFlow()

    enum Step: Int, CaseIterable, Identifiable {
        /// Whether this copy of the app can convert at all. Always first.
        case engine
        /// Only offered when a Chromium browser is installed.
        case diskAccess
        case storeButton
        /// Xcode, an Apple ID in it and a certificate, in one optional row. Always
        /// last.
        case signing
        var id: Int { rawValue }
    }

    enum AccountState: Equatable {
        case signedIn
        /// An Apple ID is in Xcode but it hasn't issued a signing certificate.
        case needsCertificate
        case signedOut
    }

    @Published private(set) var isActive = false
    @Published private(set) var step: Step = .engine
    /// Past the last step: the welcome screen that closes setup.
    @Published private(set) var showingWelcome = false
    /// True from `start()` until the first checks land. Then setup opens the
    /// first step that still needs something, so a Mac that's already ready
    /// goes straight to the welcome screen.
    @Published private(set) var preparing = false

    /// What the last readiness check found. Nil until it lands.
    @Published private(set) var readiness: ConvertReadiness.Snapshot?
    /// What the last check found for each signing step. Nil until the first
    /// check lands.
    @Published private(set) var xcode: CLIRunner.XcodeStatus?
    @Published private(set) var account: AccountState?
    /// Browsers macOS won't let Vibeduck read. Nil until the user has been
    /// asked, because the check itself is what raises the macOS prompt.
    @Published private(set) var blockedBrowsers: [ChromiumBrowser]?
    @Published private(set) var checkingDiskAccess = false
    /// True while the probe build that creates the signing certificate runs.
    @Published private(set) var creatingCertificate = false
    /// The tail of the failed probe build's output, shown under the signing step.
    @Published private(set) var certificateError: String?

    private let doneKey = "setupDone"

    // MARK: - Dependencies

    // Every collaborator the checks reach is injected with its live implementation
    // as the default, the way `ToolchainProbe` takes its measurement: a test drives
    // the flow without launching Xcode, reading the disk or touching the real
    // defaults domain.
    private let defaults: UserDefaults
    private let readinessCheck: @Sendable () async -> ConvertReadiness.Snapshot
    private let toolchainCheck: @Sendable () async -> ToolchainProbe.Snapshot
    private let blockedBrowserCheck: @Sendable () -> [ChromiumBrowser]
    private let browsersInstalled: @MainActor () -> Bool
    private let storeButtonReady: @MainActor () -> Bool
    private let refreshSigningTeams: @MainActor () -> Void
    private let refreshStoreButton: @MainActor () -> Void
    /// Opens the browser import list, shows the briefing, and runs work later.
    /// Parameters so a test can watch what happens in which order instead of
    /// waiting on a sheet and a window.
    private let presentImport: @MainActor () -> Void
    private let presentIntro: @MainActor () -> Void
    private let schedule: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    /// True from `finish(openImport: true)` until the import sheet closes, while the
    /// briefing is held back.
    private var awaitingImport = false

    init(
        defaults: UserDefaults = .standard,
        readiness: @escaping @Sendable () async -> ConvertReadiness.Snapshot = {
            await ConvertReadiness.shared.snapshot()
        },
        toolchain: @escaping @Sendable () async -> ToolchainProbe.Snapshot = {
            await ToolchainProbe.shared.snapshot()
        },
        blockedBrowsers: @escaping @Sendable () -> [ChromiumBrowser] = {
            BrowserProfiles.blocked()
        },
        hasBrowsers: @escaping @MainActor () -> Bool = { ChromeImport.hasBrowsers },
        storeButtonReady: @escaping @MainActor () -> Bool = {
            ConverterViewModel.shared.storeButtonEnabled == true
        },
        refreshSigningTeams: @escaping @MainActor () -> Void = {
            ConverterViewModel.shared.refreshSigningTeams()
        },
        refreshStoreButton: @escaping @MainActor () -> Void = {
            ConverterViewModel.shared.refreshStoreButton()
        },
        presentImport: @escaping @MainActor () -> Void = {
            ChromeImport.shared.isPresented = true
        },
        presentIntro: @escaping @MainActor () -> Void = { IntroWindow.showIfDue() },
        schedule: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = {
            delay, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { work() }
        }
    ) {
        self.defaults = defaults
        self.readinessCheck = readiness
        self.toolchainCheck = toolchain
        self.blockedBrowserCheck = blockedBrowsers
        self.browsersInstalled = hasBrowsers
        self.storeButtonReady = storeButtonReady
        self.refreshSigningTeams = refreshSigningTeams
        self.refreshStoreButton = refreshStoreButton
        self.presentImport = presentImport
        self.presentIntro = presentIntro
        self.schedule = schedule
    }

    /// True once setup has been finished, or marked done for an existing install.
    var isComplete: Bool { defaults.bool(forKey: doneKey) }

    // MARK: - Showing it

    /// Fresh installs only: nothing converted yet.
    /// Anyone else is marked done the first time this runs, so an update never
    /// drops an existing user into setup.
    func startIfFreshInstall(history: ConversionHistory) {
        guard defaults.object(forKey: doneKey) == nil else { return }
        let fresh = history.records.isEmpty
        guard fresh else {
            defaults.set(true, forKey: doneKey)
            return
        }
        start()
    }

    func start() {
        // Setup asks about the store button itself, so the one-time popup that
        // used to do it would be a second ask.
        defaults.set(true, forKey: "storeButtonPromptSeen")
        step = steps.first ?? .engine
        showingWelcome = false
        preparing = true
        isActive = true
        refresh()
    }

    /// Ends setup. `openImport` goes straight on to the browser import list.
    func finish(openImport: Bool) {
        defaults.set(true, forKey: doneKey)
        isActive = false
        guard openImport else {
            // The intro comes after setup, once the main surface is back in place.
            schedule(0.6) { self.presentIntro() }
            return
        }
        // Import first, and the briefing only once that sheet is out of the way: a
        // window the user did not ask for used to land on top of the list they had.
        awaitingImport = true
        // Let the main surface replace setup before a sheet goes over it.
        schedule(0.3) { self.presentImport() }
    }

    /// The import sheet closed. The briefing it was holding back is due now.
    func importClosed() {
        guard awaitingImport else { return }
        awaitingImport = false
        schedule(0.3) { self.presentIntro() }
    }

    // MARK: - Steps

    /// The steps this Mac needs. Disk access only makes sense with a Chromium
    /// browser installed.
    var steps: [Step] {
        Step.allCases.filter { $0 != .diskAccess || browsersInstalled() }
    }

    /// Whether the welcome screen offers Import from Chrome.
    var canImport: Bool { browsersInstalled() }

    /// Opens a step's row. Any row can be picked, done or not, which is how
    /// the user goes back to one.
    func select(_ step: Step) {
        guard step != self.step else { return }
        self.step = step
        refresh()
    }

    /// The next step that still needs something, or the welcome screen.
    func next() {
        guard let i = steps.firstIndex(of: step) else { return }
        if let later = steps[(i + 1)...].first(where: { !isDone($0) }) {
            step = later
            refresh()
        } else {
            showingWelcome = true
        }
    }

    /// The step on screen just finished. Move on after a beat, so the green
    /// check registers before its row closes.
    func stepCompleted() {
        let finished = step
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard self.isActive, !self.showingWelcome, self.step == finished,
                  self.isDone(finished) else { return }
            self.next()
        }
    }

    // MARK: - Checks

    /// Re-check what can be checked quietly: readiness, Xcode, the Apple account
    /// and the store button, so every row of the checklist is right from the
    /// start. Called on entering a step and whenever the app comes back to the
    /// front, since every fix happens in another app.
    func refresh() {
        Task { await refreshNow() }
        refreshStoreButton()
        // Disk access only once the user has been asked: checking is asking.
        if step == .diskAccess, blockedBrowsers != nil { checkDiskAccess() }
    }

    /// The measurement half of `refresh()`, so a caller can wait for the answers
    /// instead of a published value landing on its own.
    func refreshNow() async {
        // Each step keeps its last answer until the new one lands, so going
        // back to a done row doesn't flash a spinner or reopen it.
        // Both measurements block on the disk and, for the toolchain, on
        // process launches; they run off the main actor and in parallel.
        async let measuredReadiness = readinessCheck()
        async let measuredToolchain = toolchainCheck()
        let snapshot = await measuredReadiness
        let toolchain = await measuredToolchain

        let state: AccountState = !toolchain.teams.isEmpty ? .signedIn
            : (toolchain.xcodeAccountPresent ? .needsCertificate : .signedOut)
        readiness = snapshot
        xcode = toolchain.xcode
        account = state
        if state == .signedIn { refreshSigningTeams() }
        if preparing {
            preparing = false
            if let first = steps.first(where: { !isDone($0) }) {
                step = first
                if first == .diskAccess, blockedBrowsers != nil { checkDiskAccess() }
            } else {
                showingWelcome = true
            }
        }
    }

    /// Builds the throwaway probe project so Xcode mints the "Apple Development"
    /// certificate into the login keychain. Only the signing step offers it, and
    /// only in the state that is missing exactly that. On success the probe cache
    /// is dropped and the checks re-run, which flips the step to done.
    func createCertificate() {
        guard !creatingCertificate, account == .needsCertificate else { return }
        creatingCertificate = true
        certificateError = nil
        // The build can take minutes on a first run, and runSync parks its
        // thread, so it goes off the main actor.
        Task.detached(priority: .userInitiated) {
            let result = CertificateCreator.createCertificate()
            await MainActor.run {
                self.creatingCertificate = false
                guard result.created else {
                    self.certificateError = result.outputTail
                    return
                }
                ToolchainProbe.shared.invalidate()
                self.refresh()
            }
        }
    }

    /// Reads each browser's folder. The first read is what makes macOS show its
    /// "access data from other apps" question, and it waits for the answer.
    func checkDiskAccess() {
        guard !checkingDiskAccess else { return }
        checkingDiskAccess = true
        Task { await readDiskAccess() }
    }

    /// The read half of `checkDiskAccess()`, so a caller can wait for the answer.
    func readDiskAccess() async {
        // The read blocks on a TCC answer, so it runs on a thread of its own
        // rather than on the main actor.
        blockedBrowsers = await ToolchainProbe.measureOffMain(blockedBrowserCheck)
        checkingDiskAccess = false
    }

    /// Whether a step needs nothing more from the user.
    func isDone(_ step: Step) -> Bool {
        switch step {
        case .engine:      return readiness?.isReady == true
        case .diskAccess:  return blockedBrowsers?.isEmpty == true
        case .storeButton: return storeButtonReady()
        case .signing:     return account == .signedIn
        }
    }
}
