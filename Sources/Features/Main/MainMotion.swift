import SwiftUI

// Symbol effects for the main window. SF Symbol effects need macOS 14, so each
// helper applies the effect there and leaves the symbol still on macOS 13. Every
// effect is one-shot or tied to a running state, so none of them repeats at idle.

extension View {
    /// A single bounce each time `value` changes.
    @ViewBuilder
    func bounceSymbol<Value: Equatable>(_ value: Value) -> some View {
        if #available(macOS 14, *) {
            self.symbolEffect(.bounce, value: value)
        } else {
            self
        }
    }

    /// `count` pulses each time `value` changes.
    @ViewBuilder
    func pulseSymbol<Value: Equatable>(_ value: Value, count: Int = 3) -> some View {
        if #available(macOS 14, *) {
            self.symbolEffect(.pulse, options: .repeat(count), value: value)
        } else {
            self
        }
    }

    /// Cross-fades a symbol into its replacement instead of swapping it hard.
    @ViewBuilder
    func replaceSymbol() -> some View {
        if #available(macOS 14, *) {
            self.contentTransition(.symbolEffect(.replace))
        } else {
            self
        }
    }

    /// Runs the gear's iterative colour cycle while `running` is true. It stops
    /// as soon as the step ends, because the effect is tied to that state.
    @ViewBuilder
    func runningGear(_ running: Bool) -> some View {
        if #available(macOS 14, *) {
            self.symbolEffect(.variableColor.iterative, isActive: running)
        } else {
            self
        }
    }
}
