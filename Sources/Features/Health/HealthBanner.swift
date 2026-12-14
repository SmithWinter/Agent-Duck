import SwiftUI
import AppKit

/// A card at the top of a Settings page for something the user needs to act on.
struct NoticeBanner<Detail: View, Actions: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    /// Drives the symbol's pulse (see `Pulse`). Changing it plays one pulse per unit.
    var symbolPhase: Double = 0
    @ViewBuilder var detail: () -> Detail
    @ViewBuilder var actions: () -> Actions

    /// The text keeps at least this much width beside the actions. Narrower than
    /// that, the actions move under the text instead of squeezing it.
    private static var textMinWidth: CGFloat { 280 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Theme.Space.md) {
                content
                    .frame(minWidth: Self.textMinWidth, idealWidth: Self.textMinWidth,
                           maxWidth: .infinity, alignment: .leading)
                actions()
                    .fixedSize()
            }
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Theme.Space.sm) {
                    actions()
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.md)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .fill(tint.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(tint.opacity(0.35)))
    }

    /// The symbol beside the title and detail.
    private var content: some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
                .modifier(Pulse(phase: symbolPhase, amount: 0.14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: title)
                    .font(Theme.Font.headingSM())
                    .foregroundStyle(Theme.Colors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                detail()
            }
        }
    }
}

/// One installed extension that needs attention, as the Settings banner lists it.
struct ExtensionIssueItem: Identifiable {
    let id: ConversionRecord.ID
    let name: String
    let health: ExtensionResigner.Health
}

// MARK: - Health copy

/// The copy keys and tints that describe an extension's health in Settings. The
/// same state reads the same way in the row pill, the banner and the dossier.
enum ExtensionHealthCopy {
    static func pillKey(_ health: ExtensionResigner.Health) -> String {
        switch health {
        case .ok:              return "settings.extensions.status.healthy"
        case .adHoc:           return "settings.extensions.status.adhoc"
        case .missingSandbox,
             .invalidSignature,
             .unsigned:        return "settings.extensions.status.needs_resign"
        case .notRegistered:   return "settings.extensions.status.unregistered"
        case .disabledInSafari: return "settings.extensions.status.disabled"
        case .native:          return "settings.extensions.status.native"
        }
    }

    static func symbol(_ health: ExtensionResigner.Health) -> String {
        switch health {
        case .ok:              return "checkmark.circle.fill"
        case .adHoc:           return "shield.lefthalf.filled"
        case .missingSandbox,
             .invalidSignature,
             .unsigned:        return "wrench.and.screwdriver.fill"
        case .notRegistered:   return "exclamationmark.circle.fill"
        case .disabledInSafari: return "pause.circle.fill"
        // No compass here: a native app is not this app's to judge, and the
        // safari glyph reads as a health mark that was never earned.
        case .native:          return "circle.dashed"
        }
    }

    /// Icon and fill colour.
    static func tint(_ health: ExtensionResigner.Health) -> Color {
        switch health {
        case .ok:              return Theme.Colors.accentGreen
        case .adHoc:           return Theme.Colors.mute
        case .missingSandbox,
             .invalidSignature,
             .unsigned:        return Theme.Colors.accentYellowText
        case .notRegistered:   return Theme.Colors.accentRed
        case .disabledInSafari: return Theme.Colors.accentYellowText
        case .native:          return Theme.Colors.mute
        }
    }

    /// Label colour. Light-mode variants keep the text at 4.5:1 on the fill.
    static func textTint(_ health: ExtensionResigner.Health) -> Color {
        switch health {
        case .ok:              return Theme.Colors.accentGreenText
        case .adHoc:           return Theme.Colors.body
        case .missingSandbox,
             .invalidSignature,
             .unsigned:        return Theme.Colors.accentYellowText
        case .notRegistered:   return Theme.Colors.accentRedText
        case .disabledInSafari: return Theme.Colors.accentYellowText
        case .native:          return Theme.Colors.body
        }
    }

    /// What is wrong, as a short line for a banner. Empty for a healthy extension
    /// and for a native one, which is not a problem at all.
    @MainActor
    static func issueText(_ health: ExtensionResigner.Health, mode: AppMode) -> String {
        switch health {
        case .ok, .native:     return ""
        case .missingSandbox:  return copy("settings.extensions.health.lost_sandbox", mode: mode)
        case .invalidSignature: return copy("settings.extensions.health.broken_signature", mode: mode)
        case .unsigned:        return copy("settings.extensions.health.unsigned", mode: mode)
        case .adHoc, .notRegistered, .disabledInSafari:
            return copy(pillKey(health), mode: mode)
        }
    }
}

/// The state pill on an extension row or in its dossier.
struct ExtensionHealthPill: View {
    let health: ExtensionResigner.Health
    @Environment(\.appMode) private var mode

    var body: some View {
        let tint = ExtensionHealthCopy.tint(health)
        Label {
            Text(verbatim: copy(ExtensionHealthCopy.pillKey(health), mode: mode))
                .foregroundStyle(ExtensionHealthCopy.textTint(health))
        } icon: {
            Image(systemName: ExtensionHealthCopy.symbol(health))
                .foregroundStyle(tint)
        }
        .font(Theme.Font.caption())
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 20)
        // The same opaque ground `StatusPill` paints: today every row that carries
        // this pill sits on a card, so the tint alone would do, but the ground keeps
        // the words at AA on any surface a later layout puts them on.
        .background {
            Capsule()
                .fill(Theme.Colors.surface)
                .overlay(Capsule().fill(tint.opacity(0.15)))
        }
        .fixedSize()
    }
}

// MARK: - Extension health banner

/// The Settings → Extensions banner. "Fix all" repairs every listed extension in turn.
struct HealthBanner: View {
    let items: [ExtensionIssueItem]
    /// "Fixing 2 of 5…" while a Fix all runs.
    let progress: String?
    /// Overall 0…1 progress of the bulk run, shown as a loader under the status text.
    let progressValue: Double?
    let busy: Bool
    let fixAll: () -> Void

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Replay counter for the warning icon's pulse. Each new batch of issues
    /// plays three pulses and then rests, so the icon never pulses forever.
    @State private var pulse: Double = 0

    var body: some View {
        NoticeBanner(symbol: "exclamationmark.triangle.fill",
                     tint: Theme.Colors.accentYellowText,
                     title: copy("settings.extensions.health.banner.count", mode: mode, args: [items.count]),
                     symbolPhase: pulse) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                ForEach(items) { item in
                    Text(verbatim: "\(item.name): \(ExtensionHealthCopy.issueText(item.health, mode: mode))")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let progress {
                    Text(verbatim: progress)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.body)
                        .transition(runningTransition)
                    if let progressValue {
                        PercentLoader(progress: progressValue)
                            .transition(runningTransition)
                    }
                }
            }
            // The run's status line and loader arrive when Fix all starts and leave
            // when it ends, so the banner grows instead of switching layout.
            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                       value: progress != nil)
        } actions: {
            Button(copy("settings.extensions.health.fix_all", mode: mode), action: fixAll)
                .buttonStyle(.raycastPrimary)
                .fixedSize()
                .disabled(busy)
        }
        .onAppear {
            if !items.isEmpty { playPulse() }
        }
        .onChange(of: items.count) { count in
            if count > 0 { playPulse() }
        }
    }

    /// How the run's status line and loader enter: a short fade with a few points
    /// of travel. Reduce Motion keeps only the fade.
    private var runningTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4))
    }

    /// Three pulses over 1.5 s, then the icon rests.
    private func playPulse() {
        // `Pulse` is still under Reduce Motion, so the counter has nothing to drive.
        guard !reduceMotion else { return }
        withAnimation(.linear(duration: 1.5)) { pulse += 3 }
    }
}

// MARK: - Certificate notice

/// The General page notice about the Apple Development certificate.
struct CertificateBanner: View {
    enum Notice: Equatable {
        /// A newer certificate exists and the extensions still carry the old one.
        case renewed
        case expiring(days: Int, expires: Date)
        case expired(expires: Date)
    }

    let notice: Notice
    let busy: Bool
    let resignAll: () -> Void
    /// The installed Xcode, for the install guidance under the description.
    /// Injected so a test does not read the machine's Spotlight index.
    var checkXcode: () async -> URL? = { await ToolchainProbe.shared.installedXcodeApp() }

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What this banner's Renew button would open. Nil until the lookup answers,
    /// and nothing is drawn for nil, so the notice never blinks in and out.
    @State private var destination: CertificateExpiryDialog.Destination? = nil

    var body: some View {
        banner
            .task { await refreshDestination() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await refreshDestination() }
            }
    }

    /// The lookup behind the guidance line: absent Xcode means Renew opens the
    /// App Store page instead of the certificate, and the banner says so.
    private func refreshDestination() async {
        let app = await checkXcode()
        guard !Task.isCancelled else { return }
        destination = CertificateExpiryDialog.openXcodeDestination(xcodeApp: app)
    }

    @ViewBuilder
    private var banner: some View {
        switch notice {
        case .renewed:
            NoticeBanner(symbol: "key.fill", tint: Theme.Colors.primary,
                         title: copy("cert.renewed.headline", mode: mode)) {
                Text(verbatim: copy("cert.renewed.description", mode: mode))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            } actions: {
                Button(copy("settings.extensions.list.resign_all", mode: mode), action: resignAll)
                    .buttonStyle(.raycastPrimary)
                    .fixedSize()
                    .disabled(busy)
            }
        case .expiring(let days, _):
            NoticeBanner(symbol: "exclamationmark.triangle.fill", tint: Theme.Colors.accentYellowText,
                         title: days == 1
                            ? copy("cert.expiry.headline_one", mode: mode)
                            : copy("cert.expiry.headline_days", mode: mode, args: [days])) {
                detail {
                    Text(verbatim: copy("cert.expiry.description", mode: mode))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } actions: {
                openXcodeButton
            }
        case .expired(let expires):
            NoticeBanner(symbol: "xmark.octagon.fill", tint: Theme.Colors.accentRed,
                         title: copy("cert.expiry.headline_expired", mode: mode,
                                     args: [CertificateExpiryDialog.dateText(expires)])) {
                detail {
                    Text(verbatim: copy("cert.expiry.description_expired", mode: mode))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } actions: {
                openXcodeButton
            }
        }
    }

    /// The description and, on a Mac without Xcode, the line that says what
    /// Renew will actually do. Both branches share it so the notice reads the
    /// same either side of the expiry date.
    private func detail<Description: View>(@ViewBuilder description: () -> Description) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            description()
            if CertificateExpiryDialog.showsInstallGuidance(for: destination) {
                // `body`, never `mute`: this line sits on the banner's accent
                // tint, where mute falls under AA.
                Text(verbatim: copy("cert.expiry.needs_xcode", mode: mode))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4)))
            }
        }
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: destination)
    }

    private var openXcodeButton: some View {
        Button(copy("cert.expired.action.renew", mode: mode)) {
            CertificateExpiryDialog.openXcode()
        }
        .buttonStyle(.raycastTertiary)
        .fixedSize()
    }
}
