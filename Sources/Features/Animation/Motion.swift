import SwiftUI

// MARK: - Shared motion helpers
//
// The app's small motions are driven by an animatable `phase`. Each whole unit
// of `phase` is one cycle and every whole number rests at identity. Callers
// replay a motion by adding to `phase` inside `withAnimation`, which keeps the
// state monotonic: no reset step is needed and no timer runs. Everything here
// is a transform or an opacity change, so it stays on the GPU.
//
// Reduce Motion turns the movement off. Entrances keep their opacity fade.

/// A sine bump per phase unit. Used for the drop-zone squash and the route
/// bounce, where one unit is one hit.
private func bump(_ phase: Double) -> CGFloat {
    CGFloat(max(0, sin(2 * .pi * phase)))
}

/// A scale pulse. `phase += 3` gives three gentle pulses and then rest.
struct Pulse: ViewModifier, Animatable {
    var phase: Double
    var amount: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func body(content: Content) -> some View {
        content.scaleEffect(reduceMotion ? 1 : 1 + amount * bump(phase))
    }
}

/// A squash on impact: the shape flattens toward its bottom edge and widens a
/// little, then springs back to rest.
struct Squash: ViewModifier, Animatable {
    var phase: Double
    var amount: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func body(content: Content) -> some View {
        let b = reduceMotion ? 0 : bump(phase)
        content.scaleEffect(x: 1 + amount * 0.5 * b, y: 1 - amount * b, anchor: .bottom)
    }
}

/// A short horizontal shake that decays within each unit of phase, so one
/// increment is one wobble that ends at rest.
struct Shake: ViewModifier, Animatable {
    var phase: Double
    var amplitude: CGFloat = 7

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func body(content: Content) -> some View {
        let f = phase - phase.rounded(.down)
        let x = reduceMotion ? 0 : amplitude * CGFloat(sin(4 * .pi * f) * (1 - f))
        content.offset(x: x)
    }
}

/// Reveals content with a fade and a short upward or downward slide. `dy` is
/// the starting offset; a negative value makes the content drop in from above.
/// The delay staggers siblings that share a `shown` flag.
struct RevealIn: ViewModifier {
    let shown: Bool
    var dy: CGFloat = 10
    var delay: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : dy)
            .animation(.easeOut(duration: 0.4).delay(delay), value: shown)
    }
}

/// A stamp: the content lands from a larger scale with a slight tilt that
/// settles to rest. Reduce Motion keeps only the fade.
struct StampIn: ViewModifier {
    let shown: Bool
    var from: CGFloat = 1.3
    var tilt: Double = 0
    var delay: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let settled = shown || reduceMotion
        content
            .scaleEffect(settled ? 1 : from)
            .rotationEffect(.degrees(settled ? 0 : tilt))
            .opacity(shown ? 1 : 0)
            .animation(.spring(response: 0.35, dampingFraction: 0.6).delay(delay), value: shown)
    }
}
