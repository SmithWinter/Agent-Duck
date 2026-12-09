import SwiftUI

// Symbol effects for the main window. Every effect is one-shot or tied to a
// running state, so none of them repeats at idle.

extension View {
    /// A single bounce each time `value` changes. Reduce Motion leaves the symbol still.
    func bounceSymbol<Value: Equatable>(_ value: Value) -> some View {
        modifier(BounceSymbolModifier(value: value))
    }

    /// `count` pulses each time `value` changes. Reduce Motion leaves the symbol still.
    func pulseSymbol<Value: Equatable>(_ value: Value, count: Int = 3) -> some View {
        modifier(PulseSymbolModifier(value: value, count: count))
    }

    /// Cross-fades a symbol into its replacement instead of swapping it hard.
    func replaceSymbol() -> some View {
        self.contentTransition(.symbolEffect(.replace))
    }

    /// Runs the gear's iterative colour cycle while `running` is true. It stops
    /// as soon as the step ends, because the effect is tied to that state, and
    /// Reduce Motion leaves the gear still like the other symbol effects here.
    func runningGear(_ running: Bool) -> some View {
        modifier(RunningGearModifier(running: running))
    }
}

private struct BounceSymbolModifier<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if !reduceMotion {
            content.symbolEffect(.bounce, value: value)
        } else {
            content
        }
    }
}

private struct RunningGearModifier: ViewModifier {
    let running: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if !reduceMotion {
            content.symbolEffect(.variableColor.iterative, isActive: running)
        } else {
            content
        }
    }
}

private struct PulseSymbolModifier<Value: Equatable>: ViewModifier {
    let value: Value
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if !reduceMotion {
            content.symbolEffect(.pulse, options: .repeat(count), value: value)
        } else {
            content
        }
    }
}
