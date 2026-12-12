import AppKit
import Foundation

extension ConverterViewModel {
    // MARK: - Xcode certificate card & diagnostic guidance

    /// Honest, per-state guidance for the card that says why Xcode can't mint the
    /// signing certificate. Each case names exactly what's wrong and what the
    /// button will do, so a user who already has Xcode never hits the same
    /// dead-end "install Xcode" text again.
    static func xcodeMessage(for status: CLIRunner.XcodeStatus) -> String {
        switch status {
        case .ready:
            return ""
        case .notInstalled:
            return String(localized: "Xcode is only needed to create your signing certificate; Agent Duck converts without it. It's free on the App Store.")
        case let .notSelected(dev):
            // Name the copy: with an Xcode beta beside a release, "point macOS at
            // Xcode" is otherwise a blind switch between two different Xcodes.
            return String(localized: "\(Self.appName(developerDir: dev)) is installed, but macOS is still pointed at the Command Line Tools, so it can't create your signing certificate. Agent Duck can point macOS at it for you; you'll be asked for your password.")
        case .setupIncomplete:
            return String(localized: "Xcode hasn't finished its first-launch setup, so it can't create your signing certificate yet. Agent Duck can accept the license and install the missing components. You'll be asked for your password, and it takes a few minutes.")
        case .installIncomplete:
            return String(localized: "This copy of Xcode is missing the pieces that create signing certificates, so the install is incomplete or damaged. Reinstalling Xcode should sort it out.")
        case let .tooOld(version, minimum):
            return String(localized: "Xcode \(version) is too old to create a signing certificate; Agent Duck needs Xcode \(minimum) or newer.")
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
    /// macOS at Xcode (admin prompt). Nothing converts because of it — Xcode only
    /// mints the signing certificate — so success just clears the card.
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
    private func runXcodeFix(_ fix: @escaping @Sendable () -> CLIRunner.FixOutcome) {
        guard !xcodeFixing else { return }
        xcodeFixing = true
        Task.detached(priority: .userInitiated) {
            // The fix can sit in the admin password prompt or run
            // `-runFirstLaunch` for minutes, so it blocks on a thread of its own:
            // a pool thread parked in that prompt is lost until the user answers.
            let outcome = await (try? ProcessSupervisor.offPool(fix)) ?? fix()
            await MainActor.run { self.applyXcodeFix(outcome) }
        }
    }

    private func applyXcodeFix(_ outcome: CLIRunner.FixOutcome) {
        xcodeFixing = false
        // The fix changed the machine, so the cached toolchain answer is stale.
        probe.invalidate()
        switch outcome {
        case .fixed:
            clearCertificateCard()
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
        // parked conversion the same way the card's one-click fixes do.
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

    /// The Xcode card's headline key, matched to the precise reason Xcode can't
    /// mint the signing certificate. Converting never waits on this: the card is
    /// the optional certificate step, not a blocked conversion. VoiceOver
    /// announces the same key, so the card and what it reads always agree.
    var xcodeHeadlineKey: String {
        switch xcodeStatus {
        case .notSelected:       return "main.xcode.not_selected.title"
        case .setupIncomplete:   return "main.xcode.setup_incomplete.title"
        case .installIncomplete: return "main.xcode.install_incomplete.title"
        case .tooOld:            return "main.xcode.too_old.title"
        default:                 return "main.xcode.required.title"
        }
    }

    /// Xcode is needed for one thing now — minting the Apple Development
    /// certificate — and even that is optional, since a conversion can sign
    /// ad-hoc. So a Mac whose Xcode can't do it gets the card that names the fix,
    /// instead of instructions to sign in to an app it does not have.
    func showXcodeForCertificate(_ status: CLIRunner.XcodeStatus) {
        guard status != .ready else { return }
        xcodeStatus = status
        needsXcode = true
        needsAppleAccount = false
        failureSummary = Self.xcodeMessage(for: status)
        phase = .failed
    }

    /// Card is clear after a one-click fix. There is no conversion to resume: a
    /// run never waits on Xcode, so the fix only reopens the certificate path.
    private func clearCertificateCard() {
        needsXcode = false
        xcodeStatus = .ready
        failureSummary = nil
        if phase == .failed { phase = .idle }
    }
}
