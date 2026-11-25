import SwiftUI
import AppKit

// Shared building blocks for the Settings, Setup and detail screens.

// MARK: - Status pill

/// A small capsule that states a health result. Each kind has a fixed icon and
/// tint so the same state reads the same way everywhere.
struct StatusPill: View {
    enum Kind {
        case healthy, needsResign, expired, adHoc

        var symbol: String {
            switch self {
            case .healthy:     return "checkmark.circle.fill"
            case .needsResign: return "wrench.and.screwdriver.fill"
            case .expired:     return "clock.badge.exclamationmark"
            case .adHoc:       return "shield.lefthalf.filled"
            }
        }

        /// Fill and icon colour.
        var tint: Color {
            switch self {
            case .healthy:     return Theme.Colors.accentGreen
            case .needsResign: return Theme.Colors.accentYellowText
            case .expired:     return Theme.Colors.accentRed
            case .adHoc:       return Theme.Colors.mute
            }
        }

        /// Label colour. Light-mode variants keep the text at 4.5:1 on the fill.
        var textTint: Color {
            switch self {
            case .healthy:     return Theme.Colors.accentGreenText
            case .needsResign: return Theme.Colors.accentYellowText
            case .expired:     return Theme.Colors.accentRedText
            case .adHoc:       return Theme.Colors.body
            }
        }
    }

    let text: String
    let kind: Kind

    var body: some View {
        Label {
            Text(verbatim: text)
                .foregroundStyle(kind.textTint)
        } icon: {
            Image(systemName: kind.symbol)
                .foregroundStyle(kind.tint)
        }
        .font(Theme.Font.caption())
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 20)
        .background(Capsule().fill(kind.tint.opacity(0.15)))
    }
}

// MARK: - Buttons

/// The primary action: a solid teal pill, dark teal in light mode and bright
/// teal in dark mode (both come from the adaptive primary tokens).
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(Theme.Colors.onPrimary)
            .padding(.horizontal, Theme.Space.lg)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    .fill(configuration.isPressed ? Theme.Colors.primaryPressed : Theme.Colors.primary))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                       value: configuration.isPressed)
    }
}

/// The secondary action: clear Liquid Glass with a hairline edge and ink label.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(Theme.Colors.ink)
            .padding(.horizontal, Theme.Space.lg)
            .frame(height: 36)
            .background(Color.clear.liquidGlass(radius: Theme.Radius.md, interactive: true))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    .strokeBorder(Theme.Colors.hairlineStrong, lineWidth: 1))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                       value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { .init() }
}
extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { .init() }
}

// MARK: - VoiceOver

/// Speaks a status change without moving focus. It covers the changes a sighted
/// user sees at a glance and a VoiceOver user would otherwise miss: a phase
/// change, a finished or failed run, and batch progress.
@MainActor
enum Announcer {
    static func say(_ message: String) {
        guard !message.isEmpty else { return }
        let element: Any
        if let window = NSApp.mainWindow {
            element = window
        } else {
            element = NSApplication.shared
        }
        NSAccessibility.post(
            element: element,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }
}

// MARK: - Agent decoration

/// Adds an agent-only decoration over the view. Standard mode renders the view
/// unchanged. The decoration never takes hits and never changes layout, so it
/// can't alter the geometry that both modes share.
struct AgentDecorationModifier<Decoration: View>: ViewModifier {
    @Environment(\.appMode) private var mode
    let alignment: Alignment
    let decoration: () -> Decoration

    func body(content: Content) -> some View {
        content.overlay(alignment: alignment) {
            if mode == .agent {
                decoration()
                    .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    /// Overlays `decoration` only while the app is in agent mode, for example a
    /// stamp, a route chip or an operative badge. Use it instead of branching
    /// the layout on mode.
    func agentDecoration<Decoration: View>(
        alignment: Alignment = .center,
        @ViewBuilder _ decoration: @escaping () -> Decoration
    ) -> some View {
        modifier(AgentDecorationModifier(alignment: alignment, decoration: decoration))
    }
}

// MARK: - Percent loader

/// A slim progress bar with the percentage spelled out next to it, so the number
/// is readable, not just the fill. `progress` is 0…1; the bar animates to it.
/// Used by the converting card and by the re-sign sheet while a run is busy.
struct PercentLoader: View {
    var progress: Double
    /// Fixed width for the numeric label so the bar doesn't jiggle as digits change.
    var labelWidth: CGFloat = 40

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The progress as the loader can draw it: 0…1, and 0 for a value that isn't a
    /// number. The producers are all divisions, and one of them fed an empty list
    /// would be `0 / 0`: NaN reaching `Int(progress * 100)` traps, and a value above
    /// 1 draws the fill past the end of its track and prints a percentage over 100.
    static func clamped(_ progress: Double) -> Double {
        guard progress.isFinite else { return 0 }
        return min(max(progress, 0), 1)
    }

    var body: some View {
        let value = Self.clamped(progress)
        HStack(spacing: Theme.Space.sm) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Theme.Colors.hairlineSoft)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Theme.Colors.primary)
                        .frame(width: max(width * CGFloat(value), 4))
                }
            }
            .frame(height: 4)
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: value)
            Text(verbatim: "\(Int(value * 100))%")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .monospacedDigit()
                .frame(width: labelWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: "\(Int(value * 100))%"))
    }
}
