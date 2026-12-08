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
        // Reduce Motion keeps the fade and drops the landing: the spring becomes the
        // shared 150 ms cross-fade, and the stagger it was riding on goes with it —
        // a delay exists to sequence movement, and nothing moves here.
        let animation = Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion)
        content
            .scaleEffect(settled ? 1 : from)
            .rotationEffect(.degrees(settled ? 0 : tilt))
            .opacity(shown ? 1 : 0)
            .animation(reduceMotion ? animation : animation?.delay(delay), value: shown)
    }
}

/// A vertical drift: `amount` points up and down over each unit of `phase`, and
/// every whole unit rests at identity. One-shot use — add whole units inside
/// `withAnimation` on appear and the content bobs, then rests. Reduce Motion
/// keeps the content still.
struct Drift: ViewModifier, Animatable {
    var phase: Double
    var amount: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func body(content: Content) -> some View {
        content.offset(y: reduceMotion ? 0 : -amount * CGFloat(sin(2 * .pi * phase)))
    }
}

/// A sheet's entrance: the content lands once from a slightly larger scale and
/// fades in, then rests. Reduce Motion keeps only the fade (StampIn already
/// drops the scale and tilt there).
struct SheetEntrance: ViewModifier {
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .modifier(StampIn(shown: shown, from: 1.08))
            .onAppear { shown = true }
    }
}
