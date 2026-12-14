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

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(Theme.Colors.canvas)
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
