import SwiftUI
import AppKit

// Shared building blocks for the Settings, Setup and detail screens.

// MARK: - Status pill

/// A small capsule that states a health result. Each kind has a fixed icon and
/// tint so the same state reads the same way everywhere.
struct StatusPill: View {
    enum Kind {
        case healthy, needsResign, expired, adHoc
        /// The app is not on disk any more. Neutral on purpose: the user deleted it,
        /// so nothing here is broken. Drawn with `mute` so it never joins the red and
        /// yellow pills that ask for a fix.
        case removed

        var symbol: String {
            switch self {
            case .healthy:     return "checkmark.circle.fill"
            case .needsResign: return "wrench.and.screwdriver.fill"
            case .expired:     return "clock.badge.exclamationmark"
            case .adHoc:       return "shield.lefthalf.filled"
            case .removed:     return "minus.circle"
            }
        }

        /// Fill and icon colour.
        var tint: Color {
            switch self {
            case .healthy:     return Theme.Colors.accentGreen
            case .needsResign: return Theme.Colors.accentYellowText
            case .expired:     return Theme.Colors.accentRed
            case .adHoc:       return Theme.Colors.mute
            case .removed:     return Theme.Colors.mute
            }
        }

        /// Label colour. Light-mode variants keep the text at 4.5:1 on the fill.
        var textTint: Color {
            switch self {
            case .healthy:     return Theme.Colors.accentGreenText
            case .needsResign: return Theme.Colors.accentYellowText
            case .expired:     return Theme.Colors.accentRedText
            case .adHoc:       return Theme.Colors.body
            case .removed:     return Theme.Colors.body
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
        // An opaque ground under the tint, so the pill reads the same on every
        // surface it lands on: over the queue's glass, the lift from a hover and
        // the plain canvas, a 15% tint of the accent was thin enough to sink the
        // words below AA. On `surface`, where a list row already paints it, the
        // look does not change.
        .background {
            Capsule()
                .fill(Theme.Colors.surface)
                .overlay(Capsule().fill(kind.tint.opacity(0.15)))
        }
        // A pill states one status; shrinking it to fit would wrap the words and
        // read as a broken layout next to the rows that fit.
        .fixedSize()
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
        // Decoration: the extension's full name always stands next to the tile, so
        // VoiceOver reading the monogram would say a lone letter first, and the
        // image is one more unlabelled node in a row.
        .accessibilityHidden(true)
    }

    /// The first letter of a name, upper-cased, for the tile fallback.
    static func monogram(for name: String) -> String {
        name.first.map { String($0).uppercased() } ?? "?"
    }
}

// MARK: - Agent stamp

/// The CLASSIFIED / TUYỆT MẬT seal that marks Agent mode: one mark in three
/// sizes, so the badge in the window chrome, the tilt beside the intro copy and
/// the rubber stamp over the transformation scene stop drifting apart.
///
/// The mark owns its shape and tilt. Callers own the entrance, because each
/// place lands it differently: the delivered card slams it down, the overlay
/// fades it in on the scene's schedule, and the intro just shows it.
struct AgentStamp: View {
    /// Where the seal is drawn. The sizes differ in scale, tilt, tint and border
    /// weight; everything else — the copy, the radius family, the padding tokens
    /// — is shared.
    enum Presence {
        /// The window chrome's badge: small, steeply tilted, in the accent colour.
        case compact
        /// The seal beside intro copy: same scale, a gentler tilt so it sits on
        /// the text instead of cutting across it.
        case regular
        /// The overlay's rubber stamp: larger, teal, with a heavier frame.
        case hero
    }

    var presence: Presence = .regular

    var body: some View {
        CopyText("reveal.stamp.text")
            .font(font)
            .foregroundStyle(tint)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(tint, lineWidth: borderWidth))
            .rotationEffect(.degrees(angle))
    }

    private var font: SwiftUI.Font {
        switch presence {
        case .compact, .regular: return Theme.Font.captionStrong()
        case .hero: return Theme.Font.headingSM()
        }
    }

    private var tint: Color {
        switch presence {
        case .compact, .regular: return Theme.Colors.primary
        case .hero: return Theme.Colors.tealBright
        }
    }

    private var horizontalPadding: CGFloat {
        switch presence {
        case .compact: return Theme.Space.sm
        case .regular, .hero: return Theme.Space.md
        }
    }

    private var verticalPadding: CGFloat {
        switch presence {
        case .compact, .regular: return Theme.Space.xxs
        case .hero: return Theme.Space.xs
        }
    }

    private var radius: CGFloat {
        switch presence {
        case .compact, .hero: return Theme.Radius.sm
        case .regular: return Theme.Radius.xs
        }
    }

    private var borderWidth: CGFloat {
        switch presence {
        case .compact, .regular: return 2
        case .hero: return 2.5
        }
    }

    private var angle: Double {
        switch presence {
        case .compact, .hero: return -12
        case .regular: return -4
        }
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

// MARK: - Step badge

/// A row's number: a ring that turns into a check once the step is done, or into
/// a cross when the check it stands for failed. VoiceOver reads each row's own
/// status, so the badge itself is decoration.
struct StepBadge: View {
    let number: Int
    let done: Bool
    let open: Bool
    var failed: Bool = false

    var body: some View {
        ZStack {
            if done {
                Circle()
                    .strokeBorder(Theme.Colors.accentGreen, lineWidth: 1.5)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.accentGreen)
            } else if failed {
                Circle()
                    .strokeBorder(Theme.Colors.accentRed, lineWidth: 1.5)
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.accentRedText)
            } else {
                Circle()
                    .strokeBorder(open ? Theme.Colors.primary : Theme.Colors.hairlineStrong, lineWidth: 1.5)
                Text(verbatim: "\(number)")
                    .font(Theme.Font.caption())
                    // The number sits on a 12% teal tint of the row it opens, where
                    // `primary` itself drops under 4:1. `primaryText` is the token
                    // for words on a `primary` tint; the ring still carries `primary`.
                    .foregroundStyle(open ? Theme.Colors.primaryText : Theme.Colors.mute)
            }
        }
        .frame(width: 28, height: 28)
        .background(Circle().fill(open ? fill : Color.clear))
        .accessibilityHidden(true)
    }

    private var fill: Color {
        failed ? Theme.Colors.accentRed.opacity(0.10) : Theme.Colors.primary.opacity(0.12)
    }
}
