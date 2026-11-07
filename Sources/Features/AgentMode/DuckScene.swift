import SwiftUI

/// One change to the mark: at `at` seconds into a moment, `change` is applied and
/// animated with `animation`.
struct DuckBeat {
    let at: Double
    let animation: Animation
    let change: (inout DuckPose) -> Void
}

/// The timeline of both moments, in seconds from the start of the moment.
///
/// Suit up: the duck waddles in from the left edge, looks left and right, then
/// the hat drops and the spec.md landing, brim, eye, shine and ring follow. Suit
/// down: the hat comes off, the duck looks both ways and runs out to the left.
/// Reduce Motion replaces all of it with one cross-fade.
enum DuckScene {
    /// The hat lands here. AgentModeCoordinator starts the reveal sound early enough
    /// that the thunk inside that file falls on this moment.
    static let landing: Double = 2.16
    /// Degrees the brim settles at once the hat is on. Negative tips the front
    /// of the brim up, the jaunty angle of a worn fedora; the drawn brim already
    /// slopes down toward the beak, so this lifts it past level.
    static let brimTip: Double = -12
    /// The CLASSIFIED stamp: 0.75 s after the landing, as in spec.md.
    static let stamp: Double = landing + 0.75
    /// The greeting comes in this long before the stamp.
    static let greetingLead: Double = 0.93
    /// The hat lifts here, which is when the suit-down sound plays.
    static let suitDownLift: Double = 0.15
    /// The duck is off the left edge here.
    static let suitDownEnd: Double = 1.90
    /// The Reduce Motion cross-fade between the plain and hat marks.
    static let crossfade: Double = 0.15

    /// How long the moment runs before its end pose is set.
    static func duration(_ transition: DuckTransition, reduceMotion: Bool) -> Double {
        if reduceMotion { return crossfade }
        return transition == .suitUp ? stamp : suitDownEnd
    }

    /// The pose before the first beat. A suit-up starts off the left edge; the
    /// mark is set to this before the moment plays, so nothing shows at the centre.
    static func startPose(_ transition: DuckTransition, travel: CGFloat, reduceMotion: Bool) -> DuckPose {
        if reduceMotion { return DuckPose.resting(hat: transition == .suitDown, reduceMotion: true) }
        switch transition {
        case .suitUp:
            var pose = DuckPose()
            pose.offsetX = -Double(travel)
            return pose
        case .suitDown:
            return DuckPose.resting(hat: true)
        }
    }

    /// The pose after the last beat. A suit-down ends off the left edge, so the
    /// mark does not jump back to the centre while the overlay fades.
    static func endPose(_ transition: DuckTransition, travel: CGFloat, reduceMotion: Bool) -> DuckPose {
        if reduceMotion { return DuckPose.resting(hat: transition == .suitUp, reduceMotion: true) }
        switch transition {
        case .suitUp:
            return DuckPose.resting(hat: true)
        case .suitDown:
            var pose = DuckPose.resting(hat: false)
            pose.offsetX = -Double(travel)
            pose.facing = -1
            return pose
        }
    }

    static func beats(_ transition: DuckTransition, size: CGFloat, travel: CGFloat, reduceMotion: Bool) -> [DuckBeat] {
        if reduceMotion {
            let end = endPose(transition, travel: travel, reduceMotion: true)
            return [beat(0, Theme.Motion.fade) { $0 = end }]
        }
        let hop = 0.05 * Double(size)
        switch transition {
        case .suitUp: return suitUpBeats(hop: hop, travel: Double(travel))
        case .suitDown: return suitDownBeats(hop: hop, travel: Double(travel))
        }
    }

    // MARK: - Suit up

    private static func suitUpBeats(hop: Double, travel: Double) -> [DuckBeat] {
        var beats: [DuckBeat] = [
            beat(0, .easeOut(duration: 0.12)) { $0.lean = 4 },
        ]

        // Enter: five 0.18 s steps. Each step covers a smaller share of the way in
        // (ease-out), and every step is one hop: up for 90 ms, down for 90 ms.
        let shares = [0.36, 0.64, 0.84, 0.96, 1.0]
        for (step, share) in shares.enumerated() {
            let t = 0.18 * Double(step)
            beats.append(beat(t, .linear(duration: 0.18)) { $0.offsetX = -travel + travel * share })
            beats.append(beat(t, .easeOut(duration: 0.09)) { $0.offsetY = -hop })
            beats.append(beat(t + 0.09, .easeIn(duration: 0.09)) { $0.offsetY = 0 })
            beats += landingSquash(at: t + 0.18)
        }

        // Skid: overshoot past the centre while leaning back, then settle.
        beats.append(beat(0.90, .easeOut(duration: 0.10)) { $0.offsetX = 12; $0.lean = -6 })
        beats.append(beat(1.00, .easeInOut(duration: 0.10)) { $0.offsetX = 0; $0.lean = 0 })

        // Look around: left, a blink, right, then a quicker second glance left.
        beats += [
            beat(1.10, .easeInOut(duration: 0.10)) { $0.facing = -1 },
            beat(1.25, .linear(duration: 0.03)) { $0.eyeScaleY = 0.1 },
            beat(1.28, .linear(duration: 0.03)) { $0.eyeScaleY = 1 },
            beat(1.42, .easeInOut(duration: 0.10)) { $0.facing = 1 },
            beat(1.52, .easeInOut(duration: 0.04)) { $0.facing = -1 },
            beat(1.60, .easeInOut(duration: 0.04)) { $0.facing = 1 },
        ]

        // Suit up, from spec.md: the hat drops from above the frame, then lands.
        let landing = DuckScene.landing
        beats += [
            beat(1.76, .easeOut(duration: 0.12)) { $0.bodyRotation = -2 },
            beat(1.76, .linear(duration: 0.12)) { $0.hatOpacity = 1 },
            beat(1.76, .timingCurve(0.55, 0.05, 0.67, 0.19, duration: 0.40)) {
                $0.hatOffsetY = 0
                $0.hatRotation = 0
                $0.hatScaleX = 1
                $0.hatScaleY = 1
            },
            beat(1.88, .easeIn(duration: 0.28)) { $0.bodyRotation = 0 },
            beat(landing, Theme.Motion.bouncy) {
                $0.bodyScaleX = 1.06
                $0.bodyScaleY = 0.92
                $0.hatScaleX = 1.08
                $0.hatScaleY = 0.88
            },
            beat(landing + 0.08, Theme.Motion.snappy) {
                $0.bodyScaleX = 1
                $0.bodyScaleY = 1
                $0.hatScaleX = 1
                $0.hatScaleY = 1
            },
            beat(landing + 0.27, Theme.Motion.micro) { $0.brimRotation = DuckScene.brimTip },
            beat(landing + 0.27, .easeInOut(duration: 0.12)) { $0.slyEye = 1 },
            beat(landing + 0.40, .linear(duration: 0.06)) { $0.shineOpacity = 1 },
            beat(landing + 0.40, .timingCurve(0.25, 0.1, 0.25, 1, duration: 0.30)) { $0.shineOffset = 650 },
            beat(landing + 0.64, .linear(duration: 0.06)) { $0.shineOpacity = 0 },
            beat(landing + 0.45, .linear(duration: 0.05)) { $0.ringOpacity = 0.8 },
            beat(landing + 0.45, .timingCurve(0.1, 0.7, 0.1, 1, duration: 0.30)) { $0.ringScale = 1.35 },
            beat(landing + 0.50, .easeIn(duration: 0.25)) { $0.ringOpacity = 0 },
        ]
        return beats
    }

    // MARK: - Suit down

    private static func suitDownBeats(hop: Double, travel: Double) -> [DuckBeat] {
        var beats: [DuckBeat] = [
            // The eye relaxes and the brim levels.
            beat(0, .easeOut(duration: 0.15)) { $0.slyEye = 0; $0.brimRotation = 0 },
            // The hat lifts off, then tips up and away and leaves the frame.
            beat(DuckScene.suitDownLift, Theme.Motion.snappy) {
                $0.hatOffsetY = -42
                $0.bodyScaleX = 0.98
                $0.bodyScaleY = 1.02
            },
            beat(0.35, Theme.Motion.bouncy) {
                $0.hatOffsetX = 15
                $0.hatOffsetY = -70
                $0.hatRotation = 16
                $0.bodyScaleX = 1
                $0.bodyScaleY = 1
            },
            beat(0.50, .timingCurve(0.4, 0, 1, 1, duration: 0.30)) {
                $0.hatOffsetX = 50
                $0.hatOffsetY = -450
                $0.hatRotation = 35
                $0.hatScaleX = 0.65
                $0.hatScaleY = 0.65
            },
            beat(0.50, .linear(duration: 0.22)) { $0.hatOpacity = 0 },
            // Look left, then right, then turn to face the exit on the left.
            beat(0.80, .easeInOut(duration: 0.10)) { $0.facing = -1 },
            beat(1.00, .easeInOut(duration: 0.10)) { $0.facing = 1 },
            beat(1.16, .easeInOut(duration: 0.10)) { $0.facing = -1 },
            beat(1.26, .easeOut(duration: 0.10)) { $0.lean = 4 },
        ]

        // Run off to the left: four 0.16 s hops, accelerating (ease-in).
        let shares = [0.0625, 0.25, 0.5625, 1.0]
        for (step, share) in shares.enumerated() {
            let t = 1.26 + 0.16 * Double(step)
            beats.append(beat(t, .linear(duration: 0.16)) { $0.offsetX = -travel * share })
            beats.append(beat(t, .easeOut(duration: 0.08)) { $0.offsetY = -hop })
            beats.append(beat(t + 0.08, .easeIn(duration: 0.08)) { $0.offsetY = 0 })
            if step < shares.count - 1 {
                beats += landingSquash(at: t + 0.16)
            }
        }
        return beats
    }

    // MARK: - Helpers

    /// A squash from the feet at a footfall, easing back to full size.
    private static func landingSquash(at t: Double) -> [DuckBeat] {
        [
            beat(t, .easeOut(duration: 0.04)) { $0.squashX = 1.04; $0.squashY = 0.94 },
            beat(t + 0.04, .easeOut(duration: 0.08)) { $0.squashX = 1; $0.squashY = 1 },
        ]
    }

    private static func beat(_ at: Double, _ animation: Animation,
                             _ change: @escaping (inout DuckPose) -> Void) -> DuckBeat {
        DuckBeat(at: at, animation: animation, change: change)
    }
}
