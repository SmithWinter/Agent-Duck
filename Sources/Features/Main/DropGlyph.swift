import SwiftUI

/// The empty drop card's glyph: a puzzle piece in standard mode and a shipping
/// crate in agent mode, in a glass tile. It bobs for two cycles when it appears
/// and then rests, so the window isn't redrawn while it waits for a file. A drop
/// squashes it once, and a drag lifts and tilts it.
struct DropGlyph: View {
    var active: Bool = false
    /// Replay counter: each accepted drop adds one, which squashes the glyph once.
    var drop: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appMode) private var mode
    /// Replay counter for the idle bob. Two units is two full cycles, and it
    /// ends at rest because each unit is a whole sine period.
    @State private var bob: Double = 0

    /// Lift and tilt belong to the drag state. Reduce Motion keeps the border only.
    private var lifted: Bool { active && !reduceMotion }

    /// The SF Symbol for the glyph: a puzzle piece in standard mode, the crate in agent mode.
    static func symbolName(for mode: AppMode) -> String {
        mode == .agent ? "shippingbox.fill" : "puzzlepiece.extension"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        ZStack {
            Color.clear
                .liquidGlass(radius: Theme.Radius.lg)
                .overlay(shape.strokeBorder(active ? Theme.Colors.primary : Theme.Colors.hairline,
                                            lineWidth: active ? 1.5 : 1))
            Image(systemName: Self.symbolName(for: mode))
                .font(.system(size: 26))
                .foregroundStyle(Theme.Colors.primary)
                .symbolRenderingMode(.hierarchical)
                // Two pulses each time the drag state flips, so the glyph
                // answers a drag entering and leaving the zone.
                .pulseSymbol(active, count: 2)
                .modifier(Bob(phase: bob, amount: reduceMotion ? 0 : 2.5))
                .offset(y: lifted ? -7 : 0)
                .rotationEffect(.degrees(lifted ? -10 : 0))
                .animation(Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion, reduced: nil),
                           value: lifted)
                .modifier(Squash(phase: drop, amount: 0.12))
        }
        .frame(width: 64, height: 64)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.8)) { bob += 2 }
        }
    }
}

/// A vertical float: `amount` points up and down over each unit of `phase`.
private struct Bob: ViewModifier, Animatable {
    var phase: Double
    var amount: CGFloat

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func body(content: Content) -> some View {
        content.offset(y: -amount * CGFloat(sin(2 * .pi * phase)))
    }
}
