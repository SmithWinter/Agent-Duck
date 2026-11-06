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

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
                .modifier(Pulse(phase: symbolPhase, amount: 0.14))
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(title)
                    .font(Theme.Font.headingSM())
                    .foregroundStyle(Theme.Colors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                detail()
            }
            Spacer(minLength: Theme.Space.sm)
            actions()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.md)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .fill(tint.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(tint.opacity(0.35)))
    }
}

/// One installed extension that needs attention, as the Settings banner lists it.
struct ExtensionIssueItem: Identifiable {
    let id: ConversionRecord.ID
    let name: String
    let health: ExtensionResigner.Health
}

/// The Settings → Extensions banner. "Fix all" repairs every listed extension in turn.
struct HealthBanner: View {
    let items: [ExtensionIssueItem]
    /// "Fixing 2 of 5…" while a Fix all runs.
    let progress: String?
    let busy: Bool
    let fixAll: () -> Void

    /// Set once the banner is on screen; drives the slide-down.
    @State private var shown = false
    /// Replay counter for the warning icon's pulse. Each new batch of issues
    /// plays three pulses and then rests, so the icon never pulses forever.
    @State private var pulse: Double = 0

    var body: some View {
        NoticeBanner(symbol: "exclamationmark.triangle.fill",
                     tint: Theme.Colors.accentYellow,
                     title: ExtensionHealthMonitor.headline(count: items.count),
                     symbolPhase: pulse) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                ForEach(items) { item in
                    Text("\(item.name): \(item.health.problem)")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let progress {
                    Text(progress)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                }
            }
        } actions: {
            Button("Fix all", action: fixAll)
                .buttonStyle(.raycastPrimary)
                .fixedSize()
                .disabled(busy)
        }
        .modifier(RevealIn(shown: shown, dy: -12))
        .onAppear {
            shown = true
            if !items.isEmpty { playPulse() }
        }
        .onChange(of: items.count) { count in
            if count > 0 { playPulse() }
        }
    }

    /// Three pulses over 1.5 s, then the icon rests.
    private func playPulse() {
        withAnimation(.linear(duration: 1.5)) { pulse += 3 }
    }
}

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

    var body: some View {
        switch notice {
        case .renewed:
            NoticeBanner(symbol: "key.fill", tint: Theme.Colors.primary,
                         title: String(localized: "New certificate found")) {
                Text("Re-sign your extensions so they keep loading after the old one expires.")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            } actions: {
                Button("Re-sign all", action: resignAll)
                    .buttonStyle(.raycastPrimary)
                    .fixedSize()
                    .disabled(busy)
            }
        case .expiring(let days, let expires):
            NoticeBanner(symbol: "exclamationmark.triangle.fill", tint: Theme.Colors.accentYellow,
                         title: days == 1
                            ? String(localized: "Your Apple Development certificate expires in 1 day (\(Self.dateText(expires)))")
                            : String(localized: "Your Apple Development certificate expires in \(days) days (\(Self.dateText(expires)))")) {
                Text("Renew it in Xcode → Settings → Accounts → Manage Certificates. Then re-sign your extensions in Vibeduck.")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            } actions: {
                openXcodeButton
            }
        case .expired(let expires):
            NoticeBanner(symbol: "xmark.octagon.fill", tint: Theme.Colors.accentRed,
                         title: String(localized: "Your Apple Development certificate expired on \(Self.dateText(expires))")) {
                Text("Extensions you re-sign now are signed ad-hoc, so Safari turns them off every time it quits. Renew the certificate in Xcode → Settings → Accounts → Manage Certificates.")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            } actions: {
                openXcodeButton
            }
        }
    }

    private var openXcodeButton: some View {
        Button("Open Xcode") {
            if let app = CLIRunner.installedXcodeApp() {
                NSWorkspace.shared.open(app)
            }
        }
        .buttonStyle(.raycastTertiary)
        .fixedSize()
    }

    private static func dateText(_ date: Date) -> String {
        date.formatted(date: .long, time: .omitted)
    }
}

/// The menu-bar icon with a red dot, shown while an extension needs attention.
/// It can't stay a template, since a template is drawn in one color and the dot
/// must be red. The duck is drawn in the label color instead, which resolves
/// for the menu bar's current appearance when the image is drawn.
@MainActor
enum MenuBarBadge {
    static let icon: NSImage = {
        let base = VibeduckApp.menubarIcon
        return NSImage(size: base.size, flipped: false) { rect in
            // Mask a label-colored fill by the duck's alpha, so only the silhouette shows.
            NSColor.labelColor.setFill()
            rect.fill()
            base.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)

            let diameter: CGFloat = 6
            let dot = NSRect(x: rect.maxX - diameter, y: rect.maxY - diameter,
                             width: diameter, height: diameter)
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
    }()
}
