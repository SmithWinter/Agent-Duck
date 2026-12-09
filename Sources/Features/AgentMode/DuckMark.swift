import SwiftUI

/// The look a DuckMark wears at rest. `followMode` takes the hat from the active
/// app mode, so the mark is Agent D in Agent mode wherever it is drawn.
enum DuckLook: Equatable {
    case plain
    case hat
    case followMode
}

/// The two moments of the logo transformation (plans/261106-2105-v170-ui-ux-redesign/design/logo-transform/spec.md).
enum DuckTransition: Equatable {
    case suitUp
    case suitDown
}

/// A request to play a transition. Each request carries its own id, so playing
/// the same transition twice starts a second run.
struct DuckPlay: Equatable {
    let transition: DuckTransition
    let id = UUID()
}

/// The animated value of every layer, and of the whole mark. Layer angles are
/// degrees, layer scales are multipliers, and layer offsets are in the 768 canvas.
/// The container fields (`offsetX`, `offsetY`, `facing`, `lean`, `squashX`,
/// `squashY`) move the whole mark: offsets are in points, and the mark is
/// mirrored when `facing` is -1.
struct DuckPose: Equatable {
    var bodyRotation: Double = 0
    var bodyScaleX: Double = 1
    var bodyScaleY: Double = 1
    var eyeScaleY: Double = 1
    /// 0 is the round eye, 1 is the narrowed agent eye.
    var slyEye: Double = 0
    var hatOffsetX: Double = 0
    var hatOffsetY: Double = -320
    var hatRotation: Double = -16
    var hatScaleX: Double = 0.9
    var hatScaleY: Double = 0.9
    var hatOpacity: Double = 0
    var brimRotation: Double = 0
    var shineOffset: Double = -400
    var shineOpacity: Double = 0
    var ringScale: Double = 0.4
    var ringOpacity: Double = 0

    /// The whole mark's position in points from its resting spot.
    var offsetX: Double = 0
    var offsetY: Double = 0
    /// 1 faces right, -1 is mirrored to face left.
    var facing: Double = 1
    /// Degrees before mirroring, so positive leans forward for either facing.
    var lean: Double = 0
    /// Squash from the feet, for footfalls.
    var squashX: Double = 1
    var squashY: Double = 1

    /// The plain duck, or the suited duck with the hat settled on its head.
    /// Reduce Motion parks the hat where it is worn and keeps the brim level, so the
    /// cross-fade between the two moves nothing.
    static func resting(hat: Bool, reduceMotion: Bool = false) -> DuckPose {
        var pose = DuckPose()
        if reduceMotion {
            pose.hatOffsetY = 0
            pose.hatRotation = 0
            pose.hatScaleX = 1
            pose.hatScaleY = 1
        }
        guard hat else { return pose }
        pose.hatOffsetX = 0
        pose.hatOffsetY = 0
        pose.hatRotation = 0
        pose.hatScaleX = 1
        pose.hatScaleY = 1
        pose.hatOpacity = 1
        pose.brimRotation = reduceMotion ? 0 : DuckScene.brimTip
        pose.slyEye = 1
        pose.ringScale = 1.4
        return pose
    }
}

/// Draws every layer of the mark at a pose, on the 768 canvas.
struct DuckArt: View {
    var pose: DuckPose
    /// Scales the eye's height for the idle blink. 1 is open.
    var blink: Double = 1

    var body: some View {
        ZStack(alignment: .topLeading) {
            DuckRingShape()
                .stroke(DuckGeometry.tealSolid, style: StrokeStyle(lineWidth: 4, dash: [8, 6]))
                .scaleEffect(CGFloat(pose.ringScale), anchor: UnitPoint(x: 0.651, y: 0.293))
                .opacity(pose.ringOpacity)
            DuckBodyShape()
                .fill(DuckGeometry.teal, style: FillStyle(eoFill: true))
                .scaleEffect(x: CGFloat(pose.bodyScaleX), y: CGFloat(pose.bodyScaleY), anchor: DuckGeometry.bodyPivot)
                .rotationEffect(.degrees(pose.bodyRotation), anchor: DuckGeometry.bodyPivot)
            shine
            DuckEyeShape()
                .fill(DuckGeometry.ink)
                .scaleEffect(x: 1, y: CGFloat(pose.eyeScaleY * blink), anchor: DuckGeometry.eyePivot)
                .opacity(1 - pose.slyEye)
            DuckSlyEyeShape()
                .fill(DuckGeometry.ink)
                .opacity(pose.slyEye)
            hat
        }
        .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
    }

    /// The fedora: crown, band and brim, tilted 5 degrees, then moved as one group around the head apex.
    private var hat: some View {
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                DuckCrownShape().fill(DuckGeometry.teal)
                DuckBandShape().fill(DuckGeometry.hatband)
                DuckBrimShape()
                    .fill(DuckGeometry.teal)
                    .shadow(color: DuckGeometry.shadow.opacity(0.65), radius: 6, x: 0, y: 8)
                    .rotationEffect(.degrees(pose.brimRotation), anchor: DuckGeometry.brimPivot)
            }
            .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
            .rotationEffect(.degrees(DuckGeometry.hatTilt), anchor: DuckGeometry.hatPivot)
        }
        .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
        .opacity(pose.hatOpacity)
        .scaleEffect(x: CGFloat(pose.hatScaleX), y: CGFloat(pose.hatScaleY), anchor: DuckGeometry.hatPivot)
        .rotationEffect(.degrees(pose.hatRotation), anchor: DuckGeometry.hatPivot)
        .offset(x: CGFloat(pose.hatOffsetX), y: CGFloat(pose.hatOffsetY))
    }

    /// The diagonal teal-white sheen, visible only over the duck and the hat.
    /// The offset sits inside the masked container, so the mask stays on the
    /// silhouette while the sheen sweeps across it.
    private var shine: some View {
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(LinearGradient(
                        stops: [
                            .init(color: DuckGeometry.tealSolid.opacity(0), location: 0),
                            .init(color: Color.white.opacity(0.85), location: 0.35),
                            .init(color: Color.white.opacity(0.95), location: 0.5),
                            .init(color: DuckGeometry.tealSolid.opacity(0.85), location: 0.65),
                            .init(color: DuckGeometry.tealSolid.opacity(0), location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing))
                    .frame(width: 180, height: 1200)
                    .offset(x: -350, y: -100)
            }
            .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
            .rotationEffect(.degrees(-30))
            .offset(x: CGFloat(pose.shineOffset))
        }
        .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
        .mask {
            ZStack(alignment: .topLeading) {
                DuckBodyShape().fill(Color.white, style: FillStyle(eoFill: true))
                ZStack(alignment: .topLeading) {
                    DuckCrownShape().fill(Color.white)
                    DuckBrimShape().fill(Color.white)
                }
                .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
                .rotationEffect(.degrees(DuckGeometry.hatTilt), anchor: DuckGeometry.hatPivot)
            }
            .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
        }
        .opacity(pose.shineOpacity)
    }
}

/// The Agent D mark: the duck, plain or in the fedora, that plays the suit-up and
/// suit-down moments. It draws nothing new at idle except a blink every six seconds.
///
/// Usage: `DuckMark(look: .followMode, size: 96)`. To play a moment, pass a new
/// `DuckPlay` in `play`, with `travel` as the distance in points from the centre to
/// the off-stage spot: `DuckMark(look: .plain, size: 160, play: DuckPlay(transition: .suitUp), travel: 480)`.
/// Reduce Motion replaces the moves with a 150 ms cross-fade.
struct DuckMark: View {
    var look: DuckLook
    var size: CGFloat
    var play: DuckPlay?
    /// Points from the centre to the off-stage spot, for the run in and out.
    var travel: CGFloat

    @Environment(\.appMode) private var appMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The pose of the mark. Idle poses are set directly; a moment animates it along its timeline.
    @State private var pose: DuckPose
    /// Identifies the moment that owns the pose, so a cancelled moment does not overwrite a newer one.
    @State private var runToken: UUID?
    @State private var blink: Double = 1
    /// False while the window is minimized, hidden or covered; the blink stops then.
    @State private var windowVisible = true

    init(look: DuckLook = .followMode, size: CGFloat = 96, play: DuckPlay? = nil, travel: CGFloat = 0) {
        self.look = look
        self.size = size
        self.play = play
        self.travel = travel
        if let play {
            _pose = State(initialValue: DuckScene.startPose(play.transition, travel: travel, reduceMotion: false))
        } else {
            _pose = State(initialValue: DuckPose.resting(hat: look == .hat))
        }
    }

    var body: some View {
        stage
            .frame(width: size, height: size, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: copy("mark.label", mode: appMode)))
            .task(id: followedHat) {
                guard play == nil else { return }
                adoptRest(followedHat)
            }
            .task(id: play?.id) {
                await runPlay()
            }
            // The blink task is keyed on visibility: it starts when the window is
            // seen and is cancelled when it is not, so a hidden window holds no timer.
            .task(id: windowVisible) {
                guard windowVisible else { return }
                await blinkLoop()
            }
            .background(WindowVisibilityReader { windowVisible = $0 }
                .accessibilityHidden(true))
    }

    /// The mark at canvas size, scaled down to `size`, then moved as a whole.
    private var stage: some View {
        DuckArt(pose: pose, blink: blink)
            .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
            .scaleEffect(size / DuckGeometry.canvas, anchor: .topLeading)
            .frame(width: size, height: size, alignment: .topLeading)
            .rotationEffect(.degrees(pose.lean), anchor: DuckGeometry.bodyPivot)
            .scaleEffect(x: CGFloat(pose.facing * pose.squashX), y: CGFloat(pose.squashY), anchor: DuckGeometry.bodyPivot)
            .offset(x: CGFloat(pose.offsetX), y: CGFloat(pose.offsetY))
    }

    private var followedHat: Bool {
        switch look {
        case .plain: return false
        case .hat: return true
        case .followMode: return appMode == .agent
        }
    }

    private func adoptRest(_ hat: Bool) {
        let rest = DuckPose.resting(hat: hat, reduceMotion: reduceMotion)
        // Reduce Motion keeps the shared cross-fade where a movement would be; with
        // motion on, the rest pose lands at once, as it always has.
        if reduceMotion {
            withAnimation(Theme.Motion.fade) { pose = rest }
        } else {
            pose = rest
        }
    }

    // MARK: - Playing a moment

    /// Runs the moment's timeline. A cancelled run stops at once; if it still owns
    /// the pose, the pose jumps to the moment's end state without animation.
    @MainActor
    private func runPlay() async {
        guard let play else { return }
        let token = UUID()
        runToken = token
        let start = DuckScene.startPose(play.transition, travel: travel, reduceMotion: reduceMotion)
        let end = DuckScene.endPose(play.transition, travel: travel, reduceMotion: reduceMotion)
        withoutAnimation { pose = start }
        await perform(DuckScene.beats(play.transition, size: size, travel: travel, reduceMotion: reduceMotion),
                      duration: DuckScene.duration(play.transition, reduceMotion: reduceMotion))
        guard runToken == token else { return }
        withoutAnimation { pose = end }
    }

    /// Applies each beat at its time from the start of the moment, then waits out the moment.
    /// Times come from one clock origin, so a late wake-up does not push later beats back.
    @MainActor
    private func perform(_ beats: [DuckBeat], duration: Double) async {
        let clock = ContinuousClock()
        let origin = clock.now
        for beat in beats {
            guard await wait(until: beat.at, from: origin, clock) else { return }
            var next = pose
            beat.change(&next)
            withAnimation(beat.animation) { pose = next }
        }
        _ = await wait(until: duration, from: origin, clock)
    }

    /// Sleeps until `seconds` after `origin`. Returns false when the task was cancelled.
    private func wait(until seconds: Double, from origin: ContinuousClock.Instant, _ clock: ContinuousClock) async -> Bool {
        do {
            try await clock.sleep(until: origin.advanced(by: .milliseconds(Int((seconds * 1000).rounded()))))
        } catch {
            return false
        }
        return !Task.isCancelled
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    /// The idle blink: every six seconds, a 120 ms close and open. The loop ends when
    /// the mark leaves the view hierarchy or its window is hidden. Reduce Motion turns it off.
    @MainActor
    private func blinkLoop() async {
        guard !reduceMotion else { return }
        while !Task.isCancelled {
            await pause(6)
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: 0.06)) { blink = 0.1 }
            await pause(0.06)
            withAnimation(.linear(duration: 0.06)) { blink = 1 }
        }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
