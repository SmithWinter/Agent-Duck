import SwiftUI
import AppKit

/// The sheet that warns the user when the Apple Development certificate is within
/// 30 days of expiry or has expired (IA 7.2). "Remind Me Later" hides it for a day.
struct CertificateExpiryDialog: View {
    /// Until when the sheet stays hidden after "Remind Me Later".
    static let snoozeKey = "certificateExpiry.dialogSnoozedUntil"

    let status: CertificateExpiryMonitor.Status
    let later: () -> Void
    let openXcode: () -> Void
    /// The installed Xcode, for the guidance under the path. Injected so a test
    /// reads a fixed answer instead of the machine's Spotlight index.
    var checkXcode: () async -> URL? = { await ToolchainProbe.shared.installedXcodeApp() }

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the Renew button would open. Nil until the lookup answers; nothing is
    /// drawn for it, so a Mac that has Xcode never moves by a point.
    @State private var destination: Destination? = nil

    static func remindLater(now: Date = Date()) {
        UserDefaults.standard.set(now.addingTimeInterval(86_400), forKey: snoozeKey)
    }

    /// A date for the user's interface language, such as "7 November 2026" in Vietnamese.
    static func dateText(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .long, time: .omitted).locale(AppLanguage.locale))
    }

    /// Where the Renew button goes.
    enum Destination: Equatable {
        /// The installed Xcode, where the certificate is replaced.
        case app(URL)
        /// The App Store page, for a Mac that has no Xcode to open.
        case installPage
    }

    /// The installed Xcode, or the page where the user can get one.
    ///
    /// `installedXcodeApp()` answers nil on a Mac with only the command line tools,
    /// and the button used to return without a word: pressing the main action of a
    /// warning did nothing. Renewing needs Xcode, so the way to renew without it is
    /// to install it.
    static func openXcodeDestination(xcodeApp: URL?) -> Destination {
        guard let xcodeApp else { return .installPage }
        return .app(xcodeApp)
    }

    /// Whether the Renew button will lead somewhere other than the certificate:
    /// true only once the lookup has said there is no Xcode to open. A pending
    /// answer is not a reason to tell the user to install anything.
    static func showsInstallGuidance(for destination: Destination?) -> Bool {
        destination == .installPage
    }

    /// Asks where Renew would go. A sheet the user closed leaves the task
    /// cancelled, so its answer never lands on the next sheet's state.
    private func refreshDestination() async {
        let app = await checkXcode()
        guard !Task.isCancelled else { return }
        destination = Self.openXcodeDestination(xcodeApp: app)
    }

    /// Opens the installed Xcode, where the certificate is renewed. The lookup
    /// runs off the main actor, so the button stays responsive while it finishes.
    static func openXcode() {
        Task { @MainActor in
            let app = await ToolchainProbe.shared.installedXcodeApp()
            switch openXcodeDestination(xcodeApp: app) {
            case .app(let url):
                NSWorkspace.shared.open(url)
            case .installPage:
                ConverterViewModel.shared.openXcodeInstall()
            }
        }
    }

    var body: some View {
        sheetContent
            .modifier(SheetEntrance())
    }

    private var sheetContent: some View {
        let shown = presentation
        return VStack(spacing: Theme.Space.lg) {
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(shown.tint.opacity(0.15))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                        .strokeBorder(shown.tint, lineWidth: 1.5))
                .overlay(
                    Image(systemName: shown.symbol)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(shown.tint))
                .frame(width: 52, height: 52)

            VStack(spacing: Theme.Space.sm) {
                Text(verbatim: shown.headline)
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                Text(verbatim: shown.detail)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            // The certificate can reach a later state while this sheet is up: the
            // warning goes from "expiring" to "expired" without the text blinking.
            .animation(Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion), value: shown.headline)

            Text(verbatim: copy("cert.expiry.path", mode: mode))
                .font(Theme.Font.mono())
                .foregroundStyle(Theme.Colors.body)
                .textSelection(.enabled)
                .padding(Theme.Space.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .fill(Theme.Colors.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .strokeBorder(Theme.Colors.hairline, lineWidth: 1))

            VStack(spacing: Theme.Space.md) {
                if Self.showsInstallGuidance(for: destination) {
                    // The path above names a place this Mac may not have yet, so
                    // the sentence sits between it and Renew, the button that
                    // leads out of Xcode and into the App Store.
                    Text(verbatim: copy("cert.expiry.needs_xcode", mode: mode))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.body)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4)))
                }
                HStack(spacing: Theme.Space.md) {
                    Button(copy("cert.expired.action.dismiss", mode: mode), action: later)
                        .buttonStyle(.raycastGhost)
                        .keyboardShortcut(.cancelAction)
                        .frame(maxWidth: .infinity)
                    Button(copy("cert.expired.action.renew", mode: mode), action: openXcode)
                        .buttonStyle(.raycastPrimary)
                        .keyboardShortcut(.defaultAction)
                        .frame(maxWidth: .infinity)
                }
            }
            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: destination)
        }
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(Theme.Colors.canvas)
        // The lookup runs while the sheet is up, and again whenever the app comes
        // back: a user who installed Xcode from the App Store mid-sheet finds the
        // sentence gone instead of needing to reopen the sheet.
        .task { await refreshDestination() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshDestination() }
        }
    }

    private struct Presentation {
        let symbol: String
        let tint: Color
        let headline: String
        let detail: String
    }

    private var presentation: Presentation {
        switch status {
        case .expiringSoon(let days, _):
            return Presentation(
                symbol: "exclamationmark.triangle.fill",
                tint: Theme.Colors.accentYellowText,
                headline: days == 1
                    ? copy("cert.expiry.headline_one", mode: mode)
                    : copy("cert.expiry.headline_days", mode: mode, args: [days]),
                detail: copy("cert.expiry.description", mode: mode))
        case .expired(let expires):
            return Presentation(
                symbol: "xmark.octagon.fill",
                tint: Theme.Colors.accentRed,
                headline: copy("cert.expiry.headline_expired", mode: mode,
                               args: [Self.dateText(expires)]),
                detail: copy("cert.expiry.description_expired", mode: mode))
        case .noCertificate, .ok:
            // Never presented for these states; the empty values keep the view total.
            return Presentation(symbol: "checkmark.circle.fill", tint: Theme.Colors.accentGreen,
                                headline: "", detail: "")
        }
    }
}
