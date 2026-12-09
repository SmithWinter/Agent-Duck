import SwiftUI
import AppKit

/// Central design tokens. DARK mode, lit by the app icon's teal-slate palette:
/// a deep teal-black canvas with a 4-step surface ladder, and the icon teal
/// (#21AF9F bright → #16746F deep, from the arch icon) carrying the CTA, accents,
/// hairlines and glow. Token NAMES are unchanged so every consumer view keeps
/// working without edits. Inter is substituted with SF Pro (macOS fallback).
enum Theme {

    // MARK: - Colors

    // APPLE-STYLE: neutral system-adaptive chrome (light OR dark, follows the
    // system) with the app icon's TEAL as the single brand accent — the model
    // Pages/Keynote/Numbers use (neutral surfaces, icon-colored symbols). Every
    // surface/text token is an adaptive light/dark pair; the accent is teal in
    // both. Token NAMES are unchanged so every consumer view re-themes for free.
    enum Colors {
        // Brand accent — the arch icon's teal (#21AF9F → #16746F). Deep end in light,
        // bright end in dark, for legible contrast. THE one hue: symbols, selection, primary
        // action, focus.
        static let primary        = Color(light: LightHex.primary, dark: DarkHex.primary)
        static let primaryPressed = Color(light: 0x0F5551, dark: 0x1B958A)
        static let onPrimary      = Color(light: LightHex.onPrimary, dark: DarkHex.onPrimary)   // text on the teal pill
        /// Words set on a `primary` tint. `primary` reads fine straight on any
        /// ladder step, but drops to ~3.9:1 once the same hue is behind it at
        /// 12–18%, which is exactly how a badge paints. This is the pair for that.
        static let primaryText    = Color(light: LightHex.primaryText, dark: DarkHex.primaryText)

        // Surface ladder (canvas → surface → elevated → card). Neutral greys,
        // a hair warm-cool-neutral, that flip with the system appearance.
        static let canvas          = Color(light: LightHex.canvas, dark: DarkHex.canvas)
        static let surface         = Color(light: LightHex.surface, dark: DarkHex.surface)
        static let surfaceElevated = Color(light: LightHex.surfaceElevated, dark: DarkHex.surfaceElevated)
        static let surfaceCard     = Color(light: LightHex.surfaceCard, dark: DarkHex.surfaceCard)

        // Hairlines — neutral separators, visible in both themes.
        static let hairline       = Color(light: 0x000000, dark: 0xFFFFFF).opacity(0.10)
        static let hairlineSoft   = Color(light: 0x000000, dark: 0xFFFFFF).opacity(0.05)
        static let hairlineStrong = Color(light: 0x000000, dark: 0xFFFFFF).opacity(0.18)

        // Text — neutral ink, dark-on-light / light-on-dark. Hierarchy by value.
        static let ink      = Color(light: LightHex.ink, dark: DarkHex.ink)   // headlines
        static let body     = Color(light: LightHex.body, dark: DarkHex.body)   // paragraph
        static let mute     = Color(light: LightHex.mute, dark: DarkHex.mute)   // metadata
        static let ash      = Color(light: LightHex.ash, dark: DarkHex.ash)   // disabled

        // Status accents — semantic, also adaptive for contrast in both themes.
        // These paint fills, icons and rings. Status TEXT uses the `...Text`
        // variants below, which are darker in light mode.
        static let accentRed    = Color(light: LightHex.accentRed, dark: DarkHex.accentRed)   // failure / destructive
        static let accentGreen  = Color(light: LightHex.accentGreen, dark: DarkHex.accentGreen) // success & progress (true green, distinct from teal accent)
        static let accentYellow = Color(light: LightHex.accentYellow, dark: DarkHex.accentYellow) // warning
        static let accentBlue   = Color(light: LightHex.accentBlue, dark: DarkHex.accentBlue)   // App Store provenance

        // Text variants. Light values reach WCAG AA 4.5:1 on all four ladder steps
        // and on the accent's 15% tint (pinned by ContrastTests); surfaceCard is
        // the darkest step, so it sets the ceiling for every light text value.
        // Dark values mostly equal the accents, which already pass on the dark
        // ladder.
        static let accentRedText    = Color(light: LightHex.accentRedText, dark: DarkHex.accentRedText)
        static let accentGreenText  = Color(light: LightHex.accentGreenText, dark: DarkHex.accentGreenText)
        static let accentYellowText = Color(light: LightHex.accentYellowText, dark: DarkHex.accentYellowText)
        static let accentBlueText   = Color(light: LightHex.accentBlueText, dark: DarkHex.accentBlueText)
        static let ashText          = Color(light: LightHex.ashText, dark: DarkHex.ashText)

        /// The switch knob's shadow. A fixed dark value rather than a theme ink:
        /// `ink` is near-white in dark mode, where a shadow painted with it reads
        /// as a glowing outline instead of a shadow.
        static let knobShadow = Color.black.opacity(0.22)

        /// The confetti for a delivered run: the brand's two teals, then the warm
        /// and blue accents, so the burst reads as celebration in the app's own
        /// colours instead of the system's saturated primaries. One list, so the
        /// delivered card and the batch panel throw the same confetti.
        static let confetti: [Color] = [accentGreen, primary, accentYellow, tealBright, accentBlue]

        /// Light-mode hex values behind the tokens. Exposed so the contrast test
        /// checks the exact values the app paints, in both schemes.
        enum LightHex {
            static let primary: UInt = 0x16746F
            static let primaryText: UInt = 0x0F5551
            static let onPrimary: UInt = 0xFFFFFF
            static let canvas: UInt = 0xF5F5F7
            static let surface: UInt = 0xFFFFFF
            static let surfaceElevated: UInt = 0xF0F0F2
            static let surfaceCard: UInt = 0xEAEAEC
            static let ink: UInt = 0x1D1D1F
            static let body: UInt = 0x3A3A3C
            static let mute: UInt = 0x646469
            static let accentRed: UInt = 0xE5484D
            static let accentGreen: UInt = 0x1A9D5A
            static let accentYellow: UInt = 0xD4A017
            static let accentBlue: UInt = 0x0A6FD8
            static let ash: UInt = 0x9A9AA0
            static let accentRedText: UInt = 0xCE1D23
            static let accentGreenText: UInt = 0x12703F
            static let accentYellowText: UInt = 0x826108
            static let accentBlueText: UInt = 0x0A57B0
            static let ashText: UInt = 0x66666D
        }

        /// The dark half of the same tokens, for the same reason.
        enum DarkHex {
            static let primary: UInt = 0x21AF9F
            static let primaryText: UInt = 0x3FCBBD
            static let onPrimary: UInt = 0x0A1A1E
            static let canvas: UInt = 0x1A1A1C
            static let surface: UInt = 0x222225
            static let surfaceElevated: UInt = 0x2A2A2E
            static let surfaceCard: UInt = 0x323237
            static let ink: UInt = 0xF5F5F7
            static let body: UInt = 0xD4D4D8
            static let mute: UInt = 0xA0A0A8
            static let accentRed: UInt = 0xFF6369
            static let accentGreen: UInt = 0x30D158
            static let accentYellow: UInt = 0xFFC53D
            static let accentBlue: UInt = 0x4A9BFF
            static let ash: UInt = 0x68686E
            static let accentRedText: UInt = 0xFF7378
            static let accentGreenText: UInt = 0x30D158
            static let accentYellowText: UInt = 0xFFC53D
            static let accentBlueText: UInt = 0x64A8FF
            static let ashText: UInt = 0x9A9AA0
        }
    }

    // MARK: - Radius

    enum Radius {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 6
        static let md: CGFloat = 8
        static let lg: CGFloat = 10
        static let xl: CGFloat = 16
        static let full: CGFloat = 9999
    }

    // MARK: - Spacing

    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // MARK: - Typography
    //
    // Inter is substituted with SF Pro (the documented macOS fallback). The
    // ss03 alternate-g signature can't be reproduced with SF, so we hold the
    // positive letter-spacing that gives Vibeduck's chrome its airy feel.

    // Weights carry the hierarchy (display/heading bumped one step heavier than
    // before for a sharper top-of-scale). Tracking lives in the `.tracked()` /
    // `.heading()` text modifiers below so it's one call, not scattered numbers.
    enum Font {
        static func displayLG() -> SwiftUI.Font { .system(size: 30, weight: .semibold, design: .default) }
        /// The window header's title, a step under the display size.
        static func headingLG() -> SwiftUI.Font { .system(size: 20, weight: .semibold, design: .default) }
        static func headingMD() -> SwiftUI.Font { .system(size: 18, weight: .semibold, design: .default) }
        static func headingSM() -> SwiftUI.Font { .system(size: 16, weight: .medium,   design: .default) }
        static func body()      -> SwiftUI.Font { .system(size: 14, weight: .regular,  design: .default) }
        static func bodyStrong()-> SwiftUI.Font { .system(size: 14, weight: .medium,   design: .default) }
        static func caption()   -> SwiftUI.Font { .system(size: 12, weight: .regular,  design: .default) }
        /// A caption that carries a value: a stamp, a count, a step's number.
        static func captionStrong() -> SwiftUI.Font { .system(size: 12, weight: .semibold, design: .default) }
        static func button()    -> SwiftUI.Font { .system(size: 13, weight: .medium,   design: .default) }
        static func mono()      -> SwiftUI.Font { .system(size: 12, weight: .regular,  design: .monospaced) }
    }
}

// MARK: - Type tracking
//
// Premium hierarchy needs deliberate letter-spacing: small labels open up,
// headings hold a hair of positive tracking. These are the canonical values —
// use them instead of bare `.tracking(...)` numbers at call sites.
extension Text {
    /// Metadata / helper text: tracked open (+0.3) so 12pt reads as intentional.
    func tracked() -> Text { self.tracking(0.3) }
    /// Heading text: a hair of positive tracking (+0.2) for an airy chrome.
    func heading() -> Text { self.tracking(0.2) }
}

// MARK: - Hex + adaptive helpers

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red:   Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue:  Double(hex & 0xFF) / 255,
            opacity: alpha)
    }

    /// An appearance-adaptive color: resolves to `light` in light mode and
    /// `dark` in dark mode, following the system the way AppKit's semantic
    /// colors do. This is what lets the chrome flip light/dark while the accent
    /// stays the brand teal.
    init(light: UInt, dark: UInt, alpha: Double = 1) {
        let l = NSColor(Color(hex: light, alpha: alpha))
        let d = NSColor(Color(hex: dark, alpha: alpha))
        self = Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? d : l
        })
    }
}

// MARK: - Liquid Glass
//
// Uses Apple's real Liquid Glass (`.glassEffect`, macOS 26 Tahoe) when
// available, and falls back to a tuned `.ultraThinMaterial` glass on macOS
// 15–25 so the app still reads as glass below Tahoe.

extension View {
    /// Apply Liquid Glass clipped to a rounded rect. `tint` lightly colors the
    /// glass; `interactive` enables the press/hover lensing on the native API.
    @ViewBuilder
    func liquidGlass(radius: CGFloat = Theme.Radius.lg,
                     tint: Color? = nil,
                     interactive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26.0, *) {
            self.glassEffect(Self.buildGlass(tint: tint, interactive: interactive), in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.fill((tint ?? Theme.Colors.surfaceCard).opacity(0.45)))
                .overlay(                       // top edge highlight (fake refraction)
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.30), .white.opacity(0.06), .clear],
                            startPoint: .top, endPoint: .bottom),
                        lineWidth: 1))
        }
    }

    @available(macOS 26.0, *)
    private static func buildGlass(tint: Color?, interactive: Bool) -> Glass {
        var glass: Glass = .regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

// MARK: - Ambient canvas
//
// Apple's productivity apps (Pages/Keynote/Numbers) sit on a flat, neutral
// system-adaptive canvas — nothing behind the content. Just the adaptive canvas
// color. Struct name kept so consumers don't change.
struct AmbientBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Drives the aurora blobs. Flipped once on appear; the slow linear
    /// repeatForever animations do the drifting, so no timer runs.
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.Colors.canvas
                if !reduceMotion {
                    // Two soft radial-gradient blobs drifting in opposite phases.
                    // Gradients (not blur) keep this on the GPU and cheap.
                    Circle()
                        .fill(RadialGradient(
                            colors: [Theme.Colors.primary.opacity(0.14), .clear],
                            center: .center, startRadius: 0, endRadius: 280))
                        .frame(width: 560, height: 560)
                        .offset(x: drift ? geo.size.width * 0.18 : -geo.size.width * 0.12,
                                y: drift ? -60 : 40)
                        .animation(.linear(duration: 26).repeatForever(autoreverses: true), value: drift)
                    Circle()
                        .fill(RadialGradient(
                            colors: [Theme.Colors.accentGreen.opacity(0.09), .clear],
                            center: .center, startRadius: 0, endRadius: 320))
                        .frame(width: 640, height: 640)
                        .offset(x: drift ? -geo.size.width * 0.15 : geo.size.width * 0.1,
                                y: drift ? 60 : -40)
                        .animation(.linear(duration: 34).repeatForever(autoreverses: true), value: drift)
                }
            }
            .ignoresSafeArea()
            .onAppear { drift = true }
        }
    }
}

// MARK: - Glow ring
//
// The app's icon motif: a rounded-square (squircle) glass tile floating inside a
// soft circular glow. ExtensionIcon builds it inline; this
// modifier applies the same circle-behind-square treatment to any square icon view.
extension View {
    func glowRing(_ color: Color, diameter: CGFloat, opacity: Double = 0.20) -> some View {
        self.background(
            Circle()
                .fill(color.opacity(opacity))
                .frame(width: diameter, height: diameter)
                .blur(radius: 14))
    }
}

// MARK: - Reusable surfaces

/// A hairline-bordered card on the Raycast surface ladder. Depth comes from the
/// surface color step, never from a drop shadow. With `glass`, the card floats
/// on Liquid Glass instead of a solid surface.
struct RaycastCard<Content: View>: View {
    var surface: Color = Theme.Colors.surface
    var radius: CGFloat = Theme.Radius.lg
    var padding: CGFloat = Theme.Space.xl
    var border: Color = Theme.Colors.hairline
    var glass: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content()
            .padding(padding)
            .background {
                if glass {
                    Color.clear.liquidGlass(radius: radius)
                } else {
                    shape.fill(surface)
                }
            }
            .overlay(shape.strokeBorder(border, lineWidth: 1))
    }
}

// MARK: - Button styles (all Liquid Glass)

/// The universal primary action — a white-tinted interactive Liquid Glass pill.
/// The disabled state is styled, not faded: whole-button opacity left the label
/// near-black on darkened teal (~1.3:1), so the CTA read as a blank button. A
/// disabled pill keeps its shape on a neutral surface and says so in ash.
struct RaycastPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(isEnabled ? Theme.Colors.onPrimary : Theme.Colors.ashText)
            .padding(.horizontal, Theme.Space.lg)
            .frame(height: 36)
            .background {
                if #available(macOS 26.0, *) {
                    Color.clear.liquidGlass(radius: Theme.Radius.md,
                                            tint: isEnabled ? Theme.Colors.primary : nil,
                                            interactive: isEnabled)
                } else if isEnabled {
                    shape.fill(configuration.isPressed
                               ? Theme.Colors.primaryPressed : Theme.Colors.primary)
                } else {
                    shape.fill(Theme.Colors.surfaceElevated)
                }
            }
            .overlay(shape.strokeBorder(Theme.Colors.hairline, lineWidth: isEnabled ? 0 : 1))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion, reduced: nil),
                       value: configuration.isPressed)
    }
}

/// Mid-emphasis action — clear interactive Liquid Glass with a hairline edge.
struct RaycastTertiaryButtonStyle: ButtonStyle {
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
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion, reduced: nil),
                       value: configuration.isPressed)
    }
}

/// The destructive action — a solid red fill carrying `onPrimary`.
///
/// It deliberately does not use Liquid Glass: a glass destructive pill puts a
/// white label on a translucent light surface, which reads worse than either
/// solid state. The fill is `accentRedText`, not `accentRed`, because white on
/// `accentRed` is 3.9:1 in light mode — below AA for a button label — while the
/// text variant carries it at 5.5:1 there and 6.8:1 in dark.
struct RaycastDestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(Theme.Colors.onPrimary)
            .padding(.horizontal, Theme.Space.lg)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .fill(Theme.Colors.accentRedText))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : (isEnabled ? 1 : 0.4))
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion, reduced: nil),
                       value: configuration.isPressed)
    }
}

/// Lowest-emphasis text button.
struct RaycastGhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(Theme.Colors.body)
            .padding(.horizontal, Theme.Space.md)
            .frame(height: 32)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == RaycastPrimaryButtonStyle {
    static var raycastPrimary: RaycastPrimaryButtonStyle { .init() }
}
extension ButtonStyle where Self == RaycastTertiaryButtonStyle {
    static var raycastTertiary: RaycastTertiaryButtonStyle { .init() }
}
extension ButtonStyle where Self == RaycastGhostButtonStyle {
    static var raycastGhost: RaycastGhostButtonStyle { .init() }
}
extension ButtonStyle where Self == RaycastDestructiveButtonStyle {
    static var raycastDestructive: RaycastDestructiveButtonStyle { .init() }
}

// MARK: - Glass form controls

/// A Liquid Glass text field — clear glass capsule, ink text, hairline edge.
struct GlassTextFieldStyle: TextFieldStyle {
    /// A symbol drawn inside the capsule at its leading edge, for a search field.
    /// The text is laid out after it, so the glyph and the text never overlap.
    var leadingSymbol: String? = nil

    func _body(configuration: TextField<Self._Label>) -> some View {
        HStack(spacing: Theme.Space.sm) {
            if let leadingSymbol {
                Image(systemName: leadingSymbol)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .accessibilityHidden(true)
            }
            configuration
                .textFieldStyle(.plain)
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.ink)
        }
        .padding(.horizontal, Theme.Space.md)
        .frame(height: 32)
        .background(Color.clear.liquidGlass(radius: Theme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }
}

extension TextFieldStyle where Self == GlassTextFieldStyle {
    static var glass: GlassTextFieldStyle { .init() }
    /// A glass field that shows a magnifier at its leading edge.
    static var glassSearch: GlassTextFieldStyle { GlassTextFieldStyle(leadingSymbol: "magnifyingglass") }
}

/// A Liquid Glass switch with an accent-green "on" track. The label and the
/// switch form one button: a click on either flips it, Tab reaches it under Full
/// Keyboard Access, and Space toggles it. VoiceOver reads the label as a toggle
/// with its On or Off value.
struct GlassToggleStyle: ToggleStyle {
    /// False keeps the label for VoiceOver only. Use it where the row already
    /// draws the same title beside the switch.
    var showsLabel: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        Button {
            // A style is not a View, so it cannot read the environment. The setting is
            // read when the switch is flipped, which is the only moment the spring runs.
            let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            withAnimation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduced)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 0) {
                if showsLabel {
                    configuration.label
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.body)
                    Spacer(minLength: Theme.Space.md)
                } else {
                    configuration.label
                        .frame(width: 0, height: 0)
                        .clipped()
                }
                switchFace(isOn: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(configuration.isOn ? String(localized: "On") : String(localized: "Off")))
        .modifier(ToggleTraitModifier())
    }

    private func switchFace(isOn: Bool) -> some View {
        SwitchFace(isOn: isOn)
    }
}

/// The switch's capsule and knob. Each flip pulses the knob once (one unit of
/// `knobPulse` is one pulse, then rest), so the change is felt as well as seen.
/// Reduce Motion skips the pulse; the slide still runs with the row's spring.
private struct SwitchFace: View {
    let isOn: Bool
    @State private var knobPulse: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn
                      ? AnyShapeStyle(Theme.Colors.accentGreen.opacity(0.9))
                      : AnyShapeStyle(.clear))
                .background(isOn ? nil : Color.clear.liquidGlass(radius: Theme.Radius.full))
                .overlay(Capsule().strokeBorder(Theme.Colors.hairlineStrong, lineWidth: 1))
                .frame(width: 40, height: 24)
            Circle()
                .fill(.white)
                .overlay(Circle().strokeBorder(
                    isOn ? Color.clear : Theme.Colors.hairlineStrong, lineWidth: 1))
                .frame(width: 18, height: 18)
                .padding(3)
                .shadow(color: Theme.Colors.knobShadow, radius: 2, y: 1)
                .modifier(Pulse(phase: knobPulse, amount: 0.15))
        }
        .frame(width: 40, height: 24)
        .onChange(of: isOn) { _ in
            guard !reduceMotion else { return }
            withAnimation(Theme.Motion.micro) { knobPulse += 1 }
        }
    }
}

/// Marks the control as a toggle for VoiceOver.
private struct ToggleTraitModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.accessibilityAddTraits(.isToggle)
    }
}

extension ToggleStyle where Self == GlassToggleStyle {
    static var glass: GlassToggleStyle { .init() }
}
