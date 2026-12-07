import SwiftUI

// Tokens from plans/261106-2105-v170-ui-ux-redesign/design/design-system.md that Theme does not define yet. Theme
// keeps the colors, radii, type scale and spacing; this file adds what the spec
// adds on top of them. Everything here is additive, so existing views compile
// unchanged.

extension Theme {
    /// Motion tokens. Springs carry physical feel; the timing curves are for
    /// fades and slides. Reduce Motion swaps each one for the spec's fallback
    /// through `pick(_:reduceMotion:reduced:)`.
    enum Motion {
        static let snappy   = Animation.spring(response: 0.22, dampingFraction: 0.75)
        static let gentle   = Animation.spring(response: 0.35, dampingFraction: 0.85)
        static let bouncy   = Animation.spring(response: 0.30, dampingFraction: 0.60)
        static let micro    = Animation.spring(response: 0.18, dampingFraction: 0.80)

        static let durationStandard   = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.25)
        static let durationStamp      = Animation.timingCurve(0.175, 0.885, 0.32, 1.275, duration: 0.22)

        /// The 150 ms cross-fade that stands in for movement under Reduce Motion.
        static let fade = Animation.easeInOut(duration: 0.15)

        /// Returns `token` normally. With Reduce Motion, returns `reduced`
        /// (the fade by default), and nil means the change happens instantly.
        static func pick(_ token: Animation, reduceMotion: Bool,
                         reduced: Animation? = Motion.fade) -> Animation? {
            reduceMotion ? reduced : token
        }

        /// The failed-seal tilt in degrees. Reduce Motion keeps the seal
        /// upright — only the fade remains, matching `StampIn`.
        static func stampTilt(stamped: Bool, reduceMotion: Bool) -> Double {
            reduceMotion ? 0 : (stamped ? -12 : 0)
        }

        /// Entrance stagger for list rows: each row starts a beat after the
        /// previous one, capped so a long section never makes the last row wait.
        /// Reduce Motion gets no delay — the transition is a fade there anyway.
        static func entranceDelay(index: Int, reduceMotion: Bool) -> Double {
            reduceMotion ? 0 : Double(min(max(index, 0), 10)) * 0.02
        }

        /// A row's entrance transition with the per-index stagger baked into its
        /// animation (`AnyTransition` has no `delay`, so it rides on `animation`).
        /// Reduce Motion collapses both the transition animation and the delay.
        static func rowEntrance(base: AnyTransition, index: Int, reduceMotion: Bool) -> AnyTransition {
            let delay = entranceDelay(index: index, reduceMotion: reduceMotion)
            let animation = pick(gentle, reduceMotion: reduceMotion, reduced: fade) ?? fade
            return base.animation(animation.delay(delay))
        }
    }
}

extension Theme.Colors {
    /// The 3% tactical grid drawn over the agent-mode canvas (rgba(44,213,196,0.03)).
    static let gridLine = Color(hex: 0x2CD5C4, alpha: 0.03)
    /// Brightest teal, used for glows and the agent-mode accent line.
    static let tealBright = Color(hex: 0x2CD5C4)
}
