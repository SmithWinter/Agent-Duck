import SwiftUI
import AppKit

/// First-launch setup: gets a new install to the point where a conversion can
/// succeed (Xcode, an Apple account in it, read access to the browsers), offers
/// the store button, then ends on a welcome screen that hands over to Import
/// from Chrome.
@MainActor
final class SetupFlow: ObservableObject {
    static let shared = SetupFlow()

    enum Step: Int, CaseIterable, Identifiable {
        case xcode, appleAccount, diskAccess, storeButton
        var id: Int { rawValue }
    }

    enum AccountState: Equatable {
        case signedIn
        /// An Apple ID is in Xcode but it hasn't issued a signing certificate.
        case needsCertificate
        case signedOut
    }

    @Published private(set) var isActive = false
    @Published private(set) var step: Step = .xcode
    /// Past the last step: the welcome screen that closes setup.
    @Published private(set) var showingWelcome = false
    /// True from `start()` until the first checks land. Then setup opens the
    /// first step that still needs something, so a Mac that's already ready
    /// goes straight to the welcome screen.
    @Published private(set) var preparing = false

    /// What the last check found for each step. Nil until the first check lands.
    @Published private(set) var xcode: CLIRunner.XcodeStatus?
    @Published private(set) var account: AccountState?
    /// Browsers macOS won't let Vibeduck read. Nil until the user has been
    /// asked, because the check itself is what raises the macOS prompt.
    @Published private(set) var blockedBrowsers: [ChromiumBrowser]?
    @Published private(set) var checkingDiskAccess = false
    /// True while the probe build that creates the signing certificate runs.
    @Published private(set) var creatingCertificate = false
    /// The tail of the failed probe build's output, shown under the account step.
    @Published private(set) var certificateError: String?

    private let doneKey = "setupDone"

    /// True once setup has been finished, or marked done for an existing install.
    var isComplete: Bool { UserDefaults.standard.bool(forKey: doneKey) }

    // MARK: - Showing it

    /// Fresh installs only: nothing converted yet.
    /// Anyone else is marked done the first time this runs, so an update never
    /// drops an existing user into setup.
    func startIfFreshInstall(history: ConversionHistory) {
        let defaults = UserDefaults.standard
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
        UserDefaults.standard.set(true, forKey: "storeButtonPromptSeen")
        step = steps.first ?? .xcode
        showingWelcome = false
        preparing = true
        isActive = true
        refresh()
    }

    /// Ends setup. `openImport` goes straight on to the browser import list.
    func finish(openImport: Bool) {
        UserDefaults.standard.set(true, forKey: doneKey)
        isActive = false
        // The intro comes after setup, once the main surface is back in place.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            IntroWindow.showIfDue()
        }
        guard openImport else { return }
        // Let the main surface replace setup before a sheet goes over it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            ChromeImport.shared.isPresented = true
        }
    }

    // MARK: - Steps

    /// The steps this Mac needs. Disk access only makes sense with a Chromium
    /// browser installed.
    var steps: [Step] {
        Step.allCases.filter { $0 != .diskAccess || ChromeImport.hasBrowsers }
    }

    /// Whether the welcome screen offers Import from Chrome.
    var canImport: Bool { ChromeImport.hasBrowsers }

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

    /// Re-check what can be checked quietly: Xcode, the Apple account and the
    /// store button, so every row of the checklist is right from the start. Called on
    /// entering a step and whenever the app comes back to the front, since
    /// every fix happens in another app.
    func refresh() {
        // Each step keeps its last answer until the new one lands, so going
        // back to a done row doesn't flash a spinner or reopen it.
        Task {
            // The probe measures off the main actor and caches the answer until
            // the app is next activated, so repeated refreshes don't re-scan.
            let snapshot = await ToolchainProbe.shared.snapshot()
            let state: AccountState = !snapshot.teams.isEmpty ? .signedIn
                : (snapshot.xcodeAccountPresent ? .needsCertificate : .signedOut)
            self.xcode = snapshot.xcode
            self.account = state
            if state == .signedIn { ConverterViewModel.shared.refreshSigningTeams() }
            if self.preparing {
                self.preparing = false
                if let first = self.steps.first(where: { !self.isDone($0) }) {
                    self.step = first
                    if first == .diskAccess, self.blockedBrowsers != nil { self.checkDiskAccess() }
                } else {
                    self.showingWelcome = true
                }
            }
        }
        ConverterViewModel.shared.refreshStoreButton()
        // Disk access only once the user has been asked: checking is asking.
        if step == .diskAccess, blockedBrowsers != nil { checkDiskAccess() }
    }

    /// Builds the throwaway probe project so Xcode mints the "Apple Development"
    /// certificate into the login keychain. Only the account step offers it, and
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
        Task.detached(priority: .userInitiated) {
            let blocked = BrowserProfiles.blocked()
            await MainActor.run {
                self.blockedBrowsers = blocked
                self.checkingDiskAccess = false
            }
        }
    }

    /// Whether a step needs nothing more from the user.
    func isDone(_ step: Step) -> Bool {
        switch step {
        case .xcode:        return xcode == .ready
        case .appleAccount: return account == .signedIn
        case .diskAccess:   return blockedBrowsers?.isEmpty == true
        case .storeButton:  return ConverterViewModel.shared.storeButtonEnabled == true
        }
    }
}
