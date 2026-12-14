import SwiftUI

/// One character on a stage, with a prop beside it: the shared scene every duck
/// animation in the app draws. The duck itself is always `DuckArt` at a
/// `DuckPose.preset`, so the silhouette, the three-stop teal gradient, the
/// even-odd doorway, the fedora and the narrowed eye are the shipped artwork —
/// this view only chooses a pose and moves it.
///
/// Motion rules:
/// - A loop (`.working`, `.sleeping`, `.sneaking`) runs only while the window is
///   visible, the stage is active and Reduce Motion is off. Otherwise the
///   `TimelineView` is paused and the pose holds still.
/// - `.idle` has no loop: it runs a six-second blink task that is cancelled the
///   moment the window hides or the stage deactivates.
/// - `.success` and `.fail` are one-shots: a hop with one ring and one shine, or
///   one short wobble. Nothing repeats, and an inactive stage plays neither.
/// - A state change settles on a `Theme.Motion` spring; Reduce Motion replaces
///   it with the shared 150 ms cross-fade.
///
/// The stage is decoration: it hides itself from VoiceOver and takes no clicks.
/// The words that describe a state live in the copy beside it.
struct DuckStageView: View {
    var state: DuckState
    var look: DuckLook = .followMode
    var size: CGFloat = 64
    var prop: DuckProp = .none
    /// 0…1 when the stage follows a run's progress: a sneaking duck then moves
    /// only as the progress moves, and never loops on its own.
    var progress: Double? = nil
    /// A soft teal wash behind the duck, as on the update stage.
    var showGlow: Bool = false
    /// False while a card is covered or a panel is closed: the loop pauses.
    var isActive: Bool = true

    @Environment(\.appMode) private var appMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// False while the hosting window is minimized, hidden or covered.
    @State private var windowVisible = true
    @State private var blink: Double = 1
    /// One whole unit per failure wobble, so the shake ends at rest.
    @State private var shakePhase: Double = 0
    @State private var transient = Transient()

    var body: some View {
        stage
            .frame(width: size, height: size)
            .background(WindowVisibilityReader { windowVisible = $0 }
                .accessibilityHidden(true))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .task(id: blinkKey) { await blinkLoop() }
            .task(id: state) { await enterState() }
            .task(id: wearsHat) { await armHat() }
            .animation(state.settleAnimation(reduceMotion: reduceMotion), value: state)
    }

    // MARK: - Stage

    private var stage: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: paused)) { timeline in
            let now = paused ? nil : timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                if showGlow { glow }
                duck(at: now)
                propView(now: now)
                    .padding(size * 0.06)
                    .frame(width: size, height: size, alignment: .bottomTrailing)
            }
            .frame(width: size, height: size)
        }
    }

    private var paused: Bool {
        DuckStageTiming.timelinePaused(state: state, visible: windowVisible, active: isActive,
                                       reduceMotion: reduceMotion, progress: progress)
    }

    private var duckSide: CGFloat {
        // The prop corner needs a little air, so the character sits just inside
        // the stage and the decoration never lands on the silhouette.
        size * 0.88
    }

    private func duck(at now: TimeInterval?) -> some View {
        var pose = DuckPose.preset(state, hat: wearsHat, reduceMotion: reduceMotion)
        applyLoop(&pose, now: now)
        applyTransient(&pose)
        return DuckArt(pose: pose, blink: blink)
            .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
            .scaleEffect(duckSide / DuckGeometry.canvas, anchor: .topLeading)
            .frame(width: duckSide, height: duckSide, alignment: .topLeading)
            .rotationEffect(.degrees(pose.lean), anchor: DuckGeometry.bodyPivot)
            .scaleEffect(x: CGFloat(pose.facing * pose.squashX), y: CGFloat(pose.squashY),
                         anchor: DuckGeometry.bodyPivot)
            .offset(x: CGFloat(pose.offsetX), y: CGFloat(pose.offsetY))
            .modifier(Shake(phase: shakePhase, amplitude: max(1, size * 0.04)))
    }

    /// The loop part of a pose, sampled from the timeline clock. A paused stage
    /// passes nil, so every sample is the resting pose.
    private func applyLoop(_ pose: inout DuckPose, now: TimeInterval?) {
        guard let now else { return }
        if state == .sneaking, let progress {
            // Following a run: the duck walks the track as the progress does.
            let clamped = min(max(progress, 0), 1)
            pose.offsetX += (clamped - 0.5) * Double(size) * 0.9
            return
        }
        let cycle = DuckStageTiming.cycle(state)
        guard cycle > 0 else { return }
        let t = now.truncatingRemainder(dividingBy: cycle)
        switch state {
        case .working:
            let bump = abs(sin(.pi * (t / cycle)))
            pose.offsetY += -2.5 * bump
            pose.squashY = 0.98 + 0.04 * bump
        case .sleeping:
            pose.bodyScaleY = 0.96 + 0.02 * sin(2 * .pi * t / DuckStageTiming.sleepBreath)
        case .sneaking:
            let phase = (t / DuckStageTiming.sneakingStride).truncatingRemainder(dividingBy: 1)
            let lift = sin(.pi * phase)
            pose.offsetY += -0.03 * Double(size) * lift
            pose.squashY = 1 - 0.05 * lift
        case .idle, .success, .fail:
            break
        }
    }

    /// The one-shot offsets (the success hop, the arming hat) layered on the
    /// state's static pose.
    private func applyTransient(_ pose: inout DuckPose) {
        pose.offsetX += transient.offsetX
        pose.offsetY += transient.offsetY
        pose.squashX *= transient.squashX
        pose.squashY *= transient.squashY
        pose.ringScale = transient.ringScale
        pose.ringOpacity = transient.ringOpacity
        pose.shineOffset = transient.shineOffset
        pose.shineOpacity = transient.shineOpacity
        if wearsHat {
            pose.hatOffsetY += transient.hatLift
            pose.hatOpacity *= transient.hatFade
        }
    }

    /// The soft wash behind the duck: 10% at the centre, gone by the stage edge.
    private var glow: some View {
        Circle()
            .fill(RadialGradient(colors: [Theme.Colors.primary.opacity(0.10),
                                          Theme.Colors.primary.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: size * 0.8))
            .frame(width: size * 1.6, height: size * 1.6)
    }

    // MARK: - Props

    @ViewBuilder
    private func propView(now: TimeInterval?) -> some View {
        switch prop {
        case .none:
            EmptyView()
        case .crate:
            crateProp
        case .puzzle:
            puzzleProp
        case .gear:
            gearProp(now: now)
        case .radar:
            radarProp(now: now)
        case .zzz:
            zzzProp(now: now)
        case .badgeCheck:
            badge(symbol: "checkmark", tint: Theme.Colors.accentGreen)
        case .badgeAlert:
            badge(symbol: "exclamationmark", tint: Theme.Colors.accentRed)
        }
    }

    /// The shipping crate: the same lidded box language as the update stage, at
    /// stage scale.
    private var crateProp: some View {
        let side = max(8, size * 0.20)
        let box = RoundedRectangle(cornerRadius: max(2, side * 0.18), style: .continuous)
        return box
            .fill(Theme.Colors.surface)
            .frame(width: side, height: side * 0.86)
            .overlay(box.fill(Theme.Colors.primary.opacity(0.14)))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Theme.Colors.primary.opacity(0.30))
                    .frame(height: max(2, side * 0.20))
            }
            .overlay(box.strokeBorder(Theme.Colors.primary.opacity(0.75),
                                      lineWidth: max(1, side * 0.05)))
    }

    /// The standard-mode cargo: the extension puzzle piece.
    private var puzzleProp: some View {
        Image(systemName: "puzzlepiece.extension.fill")
            .font(.system(size: size * 0.20, weight: .semibold))
            .foregroundStyle(Theme.Colors.primary)
    }

    /// A gear turning beside the duck once every four seconds while the stage
    /// runs; a still gear under Reduce Motion.
    private func gearProp(now: TimeInterval?) -> some View {
        let spin: Double
        if let now, !paused {
            spin = 360 * (now / 4).truncatingRemainder(dividingBy: 1)
        } else {
            spin = 0
        }
        return Image(systemName: "gearshape.fill")
            .font(.system(size: size * 0.18, weight: .semibold))
            .foregroundStyle(Theme.Colors.primary)
            .rotationEffect(.degrees(spin))
    }

    /// Two rings sweeping out of the head on the update panel's 1.4 s beat; one
    /// still ring under Reduce Motion.
    private func radarProp(now: TimeInterval?) -> some View {
        let side = size * 0.56
        return ZStack {
            if let now, !paused {
                ForEach(0..<2, id: \.self) { index in
                    let t = (now / 1.4 + Double(index) * 0.5).truncatingRemainder(dividingBy: 1)
                    let eased = 1 - pow(1 - t, 3)
                    Circle()
                        .strokeBorder(Theme.Colors.primary, lineWidth: 1.5)
                        .scaleEffect(0.45 + 0.55 * eased)
                        .opacity(0.65 * (1 - eased))
                }
            } else {
                Circle()
                    .strokeBorder(Theme.Colors.primary, lineWidth: 1.5)
                    .scaleEffect(0.8)
                    .opacity(0.55)
            }
        }
        .frame(width: side, height: side)
        // Radar belongs on the head, not in the prop corner.
        .offset(x: size * 0.14, y: -size * 0.22)
    }

    /// The sleep marks: two small `z`s drifting up and fading on the same 3.2 s
    /// breath. Under Reduce Motion one `z` stands still at 70%.
    private func zzzProp(now: TimeInterval?) -> some View {
        let drift = zzzDrift(now: now)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<2, id: \.self) { index in
                let t = drift.map { ($0 + Double(index) * 0.5).truncatingRemainder(dividingBy: 1) }
                Text(verbatim: "z")
                    .font(Theme.Font.captionStrong())
                    .foregroundStyle(Theme.Colors.mute)
                    .opacity(t.map { 0.85 * (1 - $0) } ?? 0.7)
                    .offset(x: size * (0.10 + 0.06 * Double(index)),
                            y: -size * 0.42 - (t.map { CGFloat($0) * 12 } ?? 0)
                                + CGFloat(index) * size * 0.06)
            }
        }
        .frame(width: size, height: size, alignment: .topLeading)
    }

    /// 0…1 through the sleep breath, or nil on a paused stage.
    private func zzzDrift(now: TimeInterval?) -> Double? {
        guard let now, !paused else { return nil }
        return (now / DuckStageTiming.sleepBreath).truncatingRemainder(dividingBy: 1)
    }

    private func badge(symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.10, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: size * 0.20, height: size * 0.20)
            .background(Circle().fill(Theme.Colors.surface))
            .overlay(Circle().strokeBorder(tint, lineWidth: 1))
    }

    // MARK: - Modes

    /// Whether the fedora is worn: explicit on `.hat`, never on `.plain`, and
    /// from the active app mode on `.followMode`.
    private var wearsHat: Bool {
        switch look {
        case .plain: return false
        case .hat: return true
        case .followMode: return appMode == .agent
        }
    }

    // MARK: - Moments

    /// The arming moment: the fedora drops from its unworn rest (the default
    /// `hatOffsetY` of -320, `hatOpacity` 0) onto the head, on the stamp curve.
    /// Reduce Motion wears it at once — nothing moves.
    @MainActor
    private func armHat() async {
        guard wearsHat, !reduceMotion else {
            withoutAnimation {
                transient.hatLift = 0
                transient.hatFade = 1
            }
            return
        }
        withoutAnimation {
            transient.hatLift = DuckPose().hatOffsetY
            transient.hatFade = 0
        }
        withAnimation(Theme.Motion.durationStamp) {
            transient.hatLift = 0
            transient.hatFade = 1
        }
    }

    /// Clears the previous one-shot and plays the new state's, if it has one.
    @MainActor
    private func enterState() async {
        transient.offsetY = 0
        transient.offsetX = 0
        transient.squashX = 1
        transient.squashY = 1
        transient.ringOpacity = 0
        transient.shineOpacity = 0
        transient.shineOffset = -400
        shakePhase = 0
        // Moments play only on a stage the user can watch: an inactive stage — a
        // covered card, an alert's still picture — keeps the state's resting pose
        // and moves nothing.
        guard isActive, !reduceMotion else { return }
        switch state {
        case .success: await playSuccess()
        case .fail: await playFail()
        case .idle, .working, .sleeping, .sneaking: break
        }
    }

    /// The delivery: settle, hop, one shine across the body, one ring out of it,
    /// then land. 0.65 s total, once.
    @MainActor
    private func playSuccess() async {
        withAnimation(Theme.Motion.bouncy) {
            transient.squashX = 1.06
            transient.squashY = 0.92
        }
        await pause(0.10)
        withAnimation(Theme.Motion.bouncy) {
            transient.offsetY = -0.06 * Double(size)
            transient.squashY = 1.04
        }
        withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.40)) {
            transient.shineOpacity = 1
            transient.shineOffset = 650
        }
        withoutAnimation {
            transient.ringScale = 0.85
            transient.ringOpacity = 0.85
        }
        withAnimation(.easeOut(duration: 0.55)) {
            transient.ringScale = 1.55
            transient.ringOpacity = 0
        }
        await pause(0.14)
        withAnimation(Theme.Motion.bouncy) {
            transient.offsetY = 0
            transient.squashX = 1
            transient.squashY = 1
        }
        await pause(0.41)
        withAnimation(Theme.Motion.fade) { transient.shineOpacity = 0 }
    }

    /// The failure: the folded pose arrives on the state's settle animation, and
    /// one short wobble rides it out. No repeat.
    @MainActor
    private func playFail() async {
        withAnimation(Theme.Motion.snappy) { shakePhase += 1 }
        await pause(0.35)
    }

    // MARK: - Clock

    private var blinkKey: String {
        "\(state.rawValue)-\(windowVisible)-\(isActive)-\(reduceMotion)"
    }

    /// The idle blink: every six seconds a 60 ms close and open. It runs only on
    /// the conditions `DuckStageTiming.blinkRuns` allows, and a hidden window
    /// cancels the task so no timer survives.
    @MainActor
    private func blinkLoop() async {
        guard DuckStageTiming.blinkRuns(state: state, visible: windowVisible,
                                        active: isActive, reduceMotion: reduceMotion) else {
            blink = 1
            return
        }
        while !Task.isCancelled {
            await pause(DuckStageTiming.blinkEvery)
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: DuckStageTiming.blinkClosed)) { blink = 0.1 }
            await pause(DuckStageTiming.blinkClosed)
            withAnimation(.linear(duration: DuckStageTiming.blinkClosed)) { blink = 1 }
        }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

// MARK: - Transient values

/// The values a one-shot moves, layered on the state's static pose.
private struct Transient: Equatable {
    var offsetX: Double = 0
    var offsetY: Double = 0
    var squashX: Double = 1
    var squashY: Double = 1
    var ringScale: Double = 0
    var ringOpacity: Double = 0
    var shineOffset: Double = -400
    var shineOpacity: Double = 0
    /// The arming hat's lift from the worn spot; -320 is the unworn rest.
    var hatLift: Double = 0
    var hatFade: Double = 1
}
