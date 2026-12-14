import SwiftUI

/// The six emotions the stage plays. Each state is expressed only with the
/// duck art the app already draws — a lean, a squash, the worn fedora, the
/// narrowed eye, the ring and the shine — never with a new path.
enum DuckState: String, CaseIterable, Hashable {
    /// Watching the room: straight up, breathing nothing, blinking now and then.
    case idle
    /// Hauling cargo: a forward lean and a small working bob.
    case working
    /// The delivery landed: a hop, a ring and one shine.
    case success
    /// The drop failed: the body folds, the brim tips down over the eye.
    case fail
    /// Off duty: the body settles low, the eye closes, the breath slows.
    case sleeping
    /// On the move low to the ground: crouched, hugging a crate.
    case sneaking

    /// Whether the state's motion is a continuous loop that needs frames.
    /// `idle` blinks on its own timer instead, and `success`/`fail` are one-shots.
    var loops: Bool {
        switch self {
        case .working, .sleeping, .sneaking: return true
        case .idle, .success, .fail: return false
        }
    }

    /// The one-shot length in seconds, or nil for a loop.
    var oneShotDuration: Double? {
        switch self {
        case .success: return 0.65
        case .fail: return 0.45
        case .idle, .working, .sleeping, .sneaking: return nil
        }
    }

    /// The crate or puzzle piece a state arrives with, picked by the app mode:
    /// agent mode hauls the shipping crate, standard mode works the puzzle piece.
    func suggestedProp(agent: Bool) -> DuckProp {
        switch self {
        case .working: return agent ? .crate : .puzzle
        case .sleeping: return .zzz
        case .fail: return .badgeAlert
        case .sneaking: return .crate
        case .idle, .success: return .none
        }
    }

    /// The spring a state change settles with. Reduce Motion swaps it for the
    /// shared 150 ms cross-fade, so a pose change never moves anything.
    func settleAnimation(reduceMotion: Bool) -> Animation? {
        switch self {
        case .success:
            return Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion)
        case .fail:
            return Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion)
        case .idle, .working, .sleeping, .sneaking:
            return Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)
        }
    }
}

/// A decoration that sits beside the duck, outside the character itself. Props
/// are plain SwiftUI shapes and symbols — the duck's silhouette stays exactly
/// the paths `DuckShapes` already draws.
enum DuckProp: String, CaseIterable, Hashable {
    case none
    /// The shipping crate: agent mode's cargo.
    case crate
    /// The puzzle piece: standard mode's extension.
    case puzzle
    /// A gear turning beside the duck while it works.
    case gear
    /// A radar ping sweeping out of the duck's head.
    case radar
    /// The drifting sleep marks.
    case zzz
    /// The small green check of a landed delivery.
    case badgeCheck
    /// The small warning badge of a failed one.
    case badgeAlert
}

// MARK: - Pose

extension DuckPose {
    /// The static pose of a stage state. It starts from `resting(hat:)`, so the
    /// fedora lands where the mark already wears it, and then only leans,
    /// squashes and tips the layers `DuckArt` draws.
    ///
    /// Reduce Motion keeps every transform at rest: no lean, no brim tip, no hat
    /// rotation — only the worn hat and the element itself (closed eye, folded
    /// body) stay, so the cross-fade between poses changes nothing that moves.
    static func preset(_ state: DuckState, hat: Bool, reduceMotion: Bool = false) -> DuckPose {
        var pose = DuckPose.resting(hat: hat, reduceMotion: reduceMotion)
        switch state {
        case .idle:
            break

        case .working:
            pose.lean = reduceMotion ? 0 : 4
            pose.bodyRotation = reduceMotion ? 0 : 1.5
            pose.eyeScaleY = 1.05
            if hat { pose.hatOffsetY = 4 }

        case .success:
            pose.eyeScaleY = 1.08
            pose.offsetY = reduceMotion ? 0 : -2
            if hat { pose.brimRotation = reduceMotion ? 0 : -5 }

        case .fail:
            pose.lean = reduceMotion ? 0 : -3
            pose.bodyRotation = reduceMotion ? 0 : -3
            pose.bodyScaleX = 1.04
            pose.bodyScaleY = 0.94
            pose.eyeScaleY = reduceMotion ? 0.6 : 0.55
            if hat {
                pose.hatOffsetY = reduceMotion ? 10 : 14
                pose.brimRotation = reduceMotion ? 0 : 14
                pose.hatRotation = reduceMotion ? 0 : -6
                pose.slyEye = 0.65
            }

        case .sleeping:
            pose.lean = reduceMotion ? 0 : -2
            pose.bodyScaleX = 1.03
            pose.bodyScaleY = 0.96
            // The round eye closes all the way; the sly eye is hidden with it.
            pose.eyeScaleY = 0.12
            pose.slyEye = 0
            if hat {
                pose.hatOffsetY = 10
                pose.brimRotation = reduceMotion ? 0 : 8
            }

        case .sneaking:
            pose.lean = reduceMotion ? 0 : 8
            pose.bodyScaleX = 1.06
            pose.bodyScaleY = 0.90
            // The narrowed eye carries the crouch on the agent mark; the round
            // eye squeezes to a slit on the standard one.
            pose.eyeScaleY = hat ? 1 : 0.45
            if hat {
                pose.hatOffsetY = 12
                pose.brimRotation = reduceMotion ? 0 : 6
                pose.slyEye = 1
            }
        }
        return pose
    }
}

// MARK: - Timing

/// The stage's clock rules, kept as pure functions so the pause conditions can
/// be pinned by a test instead of inspected by eye.
enum DuckStageTiming {
    /// One loop length per state, in seconds.
    static func cycle(_ state: DuckState) -> Double {
        switch state {
        case .working: return 1.2
        case .sleeping: return 3.2
        case .sneaking: return sneakingStride
        case .idle: return blinkEvery
        case .success, .fail: return state.oneShotDuration ?? 0
        }
    }

    /// The idle blink: shut for `blinkClosed`, open again, then rest until the
    /// next beat six seconds later.
    static let blinkEvery: Double = 6.0
    static let blinkClosed: Double = 0.06
    /// One sneaking step, up for half, down for half.
    static let sneakingStride: Double = 0.4
    /// The sleep breath's single period, shared with the `zzz` drift.
    static let sleepBreath: Double = 3.2

    /// True when the loop must hold still: Reduce Motion, a hidden window, an
    /// inactive stage (card covered, panel closed), or a one-shot state.
    static func timelinePaused(state: DuckState, visible: Bool, active: Bool,
                               reduceMotion: Bool, progress: Double?) -> Bool {
        reduceMotion || !visible || !active || !runsLoop(state: state, progress: progress)
    }

    /// A snake that is following an externally supplied `progress` does not loop
    /// on its own: it only moves when the progress does.
    static func runsLoop(state: DuckState, progress: Double?) -> Bool {
        if state == .sneaking && progress != nil { return false }
        return state.loops
    }

    /// The idle blink task runs only on a visible, active, motion-allowed stage
    /// sitting in `.idle`. Every other state is driven by the timeline or by its
    /// one-shot sequence.
    static func blinkRuns(state: DuckState, visible: Bool, active: Bool, reduceMotion: Bool) -> Bool {
        state == .idle && visible && active && !reduceMotion
    }
}
