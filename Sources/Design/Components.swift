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

/// The button styles live in Theme.swift as the Raycast family (interactive Liquid
/// Glass on macOS 26+, solid fill before it). These aliases point the older names
/// at that single implementation, so the two families cannot drift apart again.
typealias PrimaryButtonStyle = RaycastPrimaryButtonStyle
typealias SecondaryButtonStyle = RaycastTertiaryButtonStyle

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

// MARK: - Extension tile

/// An extension's own icon on a glass tile, or its first letter when no icon was
/// captured (older records, or an extension with no manifest icon). One tile for
/// every list: the rows, the import sheet, the batch grid and the queue all wear
/// the same radius, background and fallback type, so an extension looks the same
/// wherever it is listed.
///
/// The caller sets the size; the tile fills it.
struct HistoryIcon: View {
    let iconData: Data?
    var monogram: String = "?"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
        Group {
            if let data = iconData, let img = NSImage(data: data) {
                Image(nsImage: img)
                    .resizable().interpolation(.high)
                    .scaledToFit()
                    .padding(3)
            } else {
                Text(monogram)
                    .font(Theme.Font.captionStrong())
                    .foregroundStyle(Theme.Colors.body)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear.liquidGlass(radius: Theme.Radius.sm))
        .clipShape(shape)
    }

    /// The first letter of a name, upper-cased, for the tile fallback.
    static func monogram(for name: String) -> String {
        name.first.map { String($0).uppercased() } ?? "?"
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
                    // Comet at the leading edge of the fill: a glowing dot riding
                    // the bar's tip. Pure transform, animated with the bar itself.
                    if !reduceMotion, value > 0.001 {
                        Circle()
                            .fill(Theme.Colors.primary)
                            .frame(width: 8, height: 8)
                            .shadow(color: Theme.Colors.primary.opacity(0.8), radius: 6)
                            .offset(x: max(width * CGFloat(value), 4) - 4)
                    }
                }
            }
            .frame(height: 4)
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: value)
            Text(verbatim: "\(Int(value * 100))%")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .monospacedDigit()
                // The digits count up to the new value instead of swapping.
                .contentTransition(.numericText())
                .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: value)
                .frame(width: labelWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: "\(Int(value * 100))%"))
    }
}
