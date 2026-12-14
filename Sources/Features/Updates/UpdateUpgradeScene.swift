import SwiftUI

/// The upgrade as one picture: Agent Duck on the left, a supply crate on the
/// right, and the gear that travels between them. It tells the whole update
/// story in one place, and the sheet and the checking panel read the same code
/// at two sizes.
///
/// `.compact` is the 36 pt badge beside the checking copy. `.stage` is the
/// 168 pt scene at the top of the upgrade sheet: the duck, the crate, the
/// version it is installing, and the stamp the run settles under.
///
/// Everything here is decoration: the scene is hidden from VoiceOver, and the
/// sheet's phase block carries the words. Under Reduce Motion no loop runs and
/// every phase change is the shared 150 ms cross-fade.
struct UpdateUpgradeScene: View {
    enum Layout {
        /// The checking panel's badge: the duck and its radar, nothing else.
        case compact
        /// The sheet's stage: duck, crate, gear, version and status stamps.
        case stage
    }

    let phase: UpdateUpgradePhase
    /// 0…1 while bytes or files are counted, nil while the size is unknown.
    let progress: Double?
    /// The release being installed, when the check named one. Nil for a
    /// background download that never asked: the stamp is then simply absent.
    let targetVersion: String?
    var layout: Layout = .stage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The status stamp's entrance. It is set once when the run settles, so the
    /// `StampIn` spring plays a single time.
    @State private var stamped = false
    /// The green halo that bursts once when the update is installed.
    @State private var haloScale: CGFloat = 0.7
    @State private var haloOpacity: Double = 0
    /// The retry badge's single tap. One whole unit is one bump that ends at
    /// rest, so a repeated report cannot leave it shaking.
    @State private var retryTap: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { timeline in
            content(now: timeline.date.timeIntervalSinceReferenceDate)
        }
        .accessibilityHidden(true)
        // The stamp is set the way every other `StampIn` in the app sets it: on
        // appearance, so the spring plays once and a panel reopened on a settled
        // phase still shows its stamp.
        .onAppear { stamped = phase.isSettled }
        .onChange(of: phase) { _, new in stamped = new.isSettled }
        .task(id: phase) { await enterPhase() }
    }

    @ViewBuilder
    private func content(now: TimeInterval) -> some View {
        switch layout {
        case .compact: compact
        case .stage: stage(now: now)
        }
    }

    // MARK: - Compact

    /// The 36 pt badge: the duck, and its radar while the feed is read. No crate
    /// and no stamps — at this size they would be noise, and the copy beside the
    /// badge already says what runs.
    private var compact: some View {
        ZStack {
            if phase == .checking {
                RadarPing(size: 30, reduceMotion: reduceMotion)
            }
            UpgradeDuck(size: 36, phase: phase, reduceMotion: reduceMotion)
        }
        .frame(width: 36, height: 36)
    }

    // MARK: - Stage

    private func stage(now: TimeInterval) -> some View {
        GeometryReader { geo in
            let geometry = StageGeometry(size: geo.size)
            ZStack {
                glow(geometry)
                UpgradeDuck(size: StageGeometry.duckSize, phase: phase, reduceMotion: reduceMotion)
                    .position(geometry.duckCenter)
                cargo(geometry, now: now)
                if phase == .checking {
                    RadarPing(size: 64, reduceMotion: reduceMotion)
                        .position(geometry.duckHead)
                }
                if phase == .downloading, !reduceMotion {
                    supplyChips(geometry, now: now)
                }
                if phase == .extracting {
                    assemblyRing(geometry, now: now)
                    gearPieces(geometry)
                }
                if phase == .installing || phase == .waitingForWork {
                    breathingHalo(geometry, now: now)
                }
                if phase == .done {
                    halo(geometry)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: StageGeometry.height)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(Theme.Colors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                        .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        )
        .overlay(alignment: .topTrailing) { versionStamp.padding(Theme.Space.sm) }
        .overlay(alignment: .bottomTrailing) { statusStamp.padding(Theme.Space.sm) }
    }

    /// The soft teal wash behind the duck: 8% at the centre, gone by 72 pt. No
    /// blur — a radial gradient is one layer and stays cheap while the scene loops.
    private func glow(_ geometry: StageGeometry) -> some View {
        Circle()
            .fill(RadialGradient(colors: [Theme.Colors.primary.opacity(0.08), Theme.Colors.primary.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: 72))
            .frame(width: 144, height: 144)
            .position(geometry.duckCenter)
    }

    private func cargo(_ geometry: StageGeometry, now: TimeInterval) -> some View {
        let lid = Self.lidAngle(phase: phase, progress: progress)
        // The crate rocks 1.5 degrees while bytes come in, on the same 1.1 s beat
        // as the capsules: the crate is being unloaded, not just sitting open.
        let wobble = (phase == .downloading && !reduceMotion)
            ? 1.5 * sin(2 * .pi * now / Self.chipCycle)
            : 0
        return CargoBay(lidAngle: lid,
                        wobble: wobble,
                        locked: phase == .installsOnQuit || phase == .waitingForWork,
                        waiting: phase == .waitingForWork,
                        retrying: phase == .retryingQuit,
                        retryPulse: retryTap,
                        reduceMotion: reduceMotion)
            .position(geometry.boxCenter)
            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion, reduced: nil),
                       value: lid)
    }

    /// How far the crate's lid is thrown back. The download opens it in step with
    /// the bytes — at least a crack, so a fresh download reads as started — the
    /// extract throws it wide, and every later phase closes it.
    static func lidAngle(phase: UpdateUpgradePhase, progress: Double?) -> Double {
        switch phase {
        case .downloading:
            let open = progress.map { 0.2 + 0.8 * PercentLoader.clamped($0) } ?? 1
            return -28 * open
        case .extracting:
            return -42
        default:
            return 0
        }
    }

    /// Three capsules of supply riding a parabola from the crate mouth to the
    /// duck's visor, one every third of a 1.1 s cycle. The flight is the download
    /// telling the user bytes are moving; it carries no information, which is why
    /// Reduce Motion drops it entirely.
    private func supplyChips(_ geometry: StageGeometry, now: TimeInterval) -> some View {
        ForEach(0..<3, id: \.self) { index in
            let t = (now / Self.chipCycle + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            Capsule()
                .fill(Theme.Colors.primary)
                .frame(width: 7, height: 3.5)
                .position(Self.flight(t, from: geometry.boxMouth, to: geometry.duckHead))
                .opacity(Self.flightOpacity(t))
        }
    }

    static let chipCycle: Double = 1.1

    /// A point on the capsule's arc: from `a` to `b` with a control point lifted
    /// above both, so the capsule rises off the crate and drops onto the duck.
    static func flight(_ t: Double, from a: CGPoint, to b: CGPoint) -> CGPoint {
        let control = CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - 34)
        let inverse = 1 - t
        return CGPoint(x: inverse * inverse * a.x + 2 * inverse * t * control.x + t * t * b.x,
                       y: inverse * inverse * a.y + 2 * inverse * t * control.y + t * t * b.y)
    }

    /// Fade in over the first eighth of the flight, out over the last fifth, so a
    /// capsule appears at the crate and is gone before it overshoots the duck.
    static func flightOpacity(_ t: Double) -> Double {
        if t < 0.12 { return t / 0.12 }
        if t > 0.8 { return max(0, (1 - t) / 0.2) }
        return 1
    }

    /// The dashed assembly ring, turning once every eight seconds around the
    /// duck's head. Under Reduce Motion it stands still.
    ///
    /// `DuckRingShape` is drawn on the 768 canvas, so its centre sits at
    /// (500, 225) of the canvas — at a 180 pt frame that is (117.2, 52.7) from the
    /// frame's top-left. Offsetting by the difference against the frame's own
    /// centre puts the ring's centre on the duck's head instead of above it.
    private func assemblyRing(_ geometry: StageGeometry, now: TimeInterval) -> some View {
        let spin = reduceMotion ? 0 : 360 * (now / 8).truncatingRemainder(dividingBy: 1)
        let frame: CGFloat = 180
        return DuckRingShape()
            .stroke(DuckGeometry.tealSolid.opacity(0.75), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
            .frame(width: frame, height: frame)
            .rotationEffect(.degrees(spin), anchor: UnitPoint(x: 0.651, y: 0.293))
            .position(x: geometry.duckHead.x + (frame / 2 - 500 / DuckGeometry.canvas * frame),
                      y: geometry.duckHead.y + (frame / 2 - 225 / DuckGeometry.canvas * frame))
    }

    /// The three pieces of gear, each snapping into its slot as its share of the
    /// extraction completes: the visor at 5%, the chevron badge at 35%, the ring
    /// at 70%.
    private func gearPieces(_ geometry: StageGeometry) -> some View {
        let fraction = PercentLoader.clamped(progress ?? 0)
        return ZStack {
            GearPiece(slot: geometry.duckHead,
                      from: geometry.boxMouth,
                      shown: fraction >= 0.05,
                      reduceMotion: reduceMotion) {
                VisorLens().frame(width: 20, height: 6)
            }
            GearPiece(slot: geometry.duckBadge,
                      from: geometry.boxMouth,
                      shown: fraction >= 0.35,
                      reduceMotion: reduceMotion) {
                ChevronBadge().frame(width: 10, height: 10)
            }
            GearPiece(slot: geometry.duckBase,
                      from: geometry.boxMouth,
                      shown: fraction >= 0.70,
                      reduceMotion: reduceMotion) {
                Ellipse()
                    .strokeBorder(Theme.Colors.primary, lineWidth: 1.5)
                    .frame(width: 34, height: 9)
            }
        }
    }

    /// The even ring of light that breathes around the duck while the installer
    /// waits to relaunch: 0.35 to 0.75 opacity over 1.6 s. A still 0.55 under
    /// Reduce Motion.
    private func breathingHalo(_ geometry: StageGeometry, now: TimeInterval) -> some View {
        let opacity = reduceMotion ? 0.55 : 0.35 + 0.4 * (0.5 + 0.5 * sin(2 * .pi * now / 1.6))
        return Circle()
            .strokeBorder(Theme.Colors.primary, lineWidth: 1.2)
            .frame(width: 104, height: 104)
            .opacity(opacity)
            .position(geometry.duckCenter)
    }

    /// The green burst that marks the installed update: one expansion, then gone.
    private func halo(_ geometry: StageGeometry) -> some View {
        Circle()
            .strokeBorder(Theme.Colors.accentGreen, lineWidth: 2)
            .frame(width: 104, height: 104)
            .scaleEffect(haloScale)
            .opacity(haloOpacity)
            .position(geometry.duckCenter)
    }

    // MARK: - Stamps

    /// The release being installed, in the top corner. It is absent rather than
    /// "v?" when the check never named a version (a background download).
    @ViewBuilder
    private var versionStamp: some View {
        if let targetVersion, !targetVersion.isEmpty {
            CopyText("updates.upgrade.version", targetVersion)
                .font(Theme.Font.captionStrong())
                .foregroundStyle(Theme.Colors.primaryText)
                .monospacedDigit()
                .padding(.horizontal, Theme.Space.sm)
                .frame(height: 20)
                .background {
                    Capsule()
                        .fill(Theme.Colors.surface)
                        .overlay(Capsule().fill(Theme.Colors.primary.opacity(0.15)))
                }
        }
    }

    /// The settled state's stamp: READY once installed, ON QUIT when the update
    /// waits for the app to close. It lands once and stays put.
    @ViewBuilder
    private var statusStamp: some View {
        if let stampKey = phase.stampKey {
            CopyText(stampKey)
                .font(Theme.Font.captionStrong())
                .foregroundStyle(phase == .done ? Theme.Colors.accentGreenText : Theme.Colors.accentYellowText)
                .padding(.horizontal, Theme.Space.sm)
                .padding(.vertical, Theme.Space.xxs)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous)
                        .strokeBorder(phase == .done ? Theme.Colors.accentGreen : Theme.Colors.accentYellowText,
                                      lineWidth: 1.5))
                .modifier(StampIn(shown: stamped, from: 1.3, tilt: -8))
        }
    }

    // MARK: - Phase entry

    /// The one-shot parts of a phase: the retry badge's single tap and the green
    /// burst. The stamp is not here — it is set on appearance, as above.
    @MainActor
    private func enterPhase() async {
        if phase == .retryingQuit {
            withAnimation(Theme.Motion.snappy) { retryTap += 1 }
        }
        guard phase == .done else {
            haloOpacity = 0
            return
        }
        guard !reduceMotion else {
            haloOpacity = 0.6
            return
        }
        haloScale = 0.7
        haloOpacity = 0.9
        withAnimation(.easeOut(duration: 0.6)) {
            haloScale = 1.5
            haloOpacity = 0
        }
    }
}

/// Where the stage's pieces sit inside its own frame. The pair is centred as one
/// unit, so a wider sheet widens the gaps on both sides and never drifts the
/// duck and the crate apart.
private struct StageGeometry {
    static let height: CGFloat = 168
    static let duckSize: CGFloat = 88
    static let boxSize = CGSize(width: 56, height: 52)
    /// The clear space between the duck and the crate.
    static let gap: CGFloat = 24

    let size: CGSize

    var duckCenter: CGPoint {
        CGPoint(x: size.width / 2 - (Self.gap + Self.boxSize.width) / 2, y: size.height / 2)
    }

    var boxCenter: CGPoint {
        CGPoint(x: size.width / 2 + (Self.gap + Self.duckSize) / 2, y: size.height / 2)
    }

    /// The duck's visor line, read off the mark's own canvas: the eye sits at
    /// (500, 294) of 768, which in an 88 pt frame is 13 pt right of the centre and
    /// 10 pt above it. The hat is higher still, so the supply lands on the eye and
    /// not on the brim.
    var duckHead: CGPoint {
        CGPoint(x: duckCenter.x + 13, y: duckCenter.y - 10)
    }

    /// The chest badge: the belly left of the arch doorway. The doorway is the
    /// mark's white cut-out, so the badge sits clear of it and keeps its disc.
    var duckBadge: CGPoint {
        CGPoint(x: duckCenter.x - 18, y: duckCenter.y + 18)
    }

    /// The ground ring: an ellipse under the duck's feet, which the mark draws at
    /// y 681 of 768 — 34 pt below the centre of an 88 pt frame. The ring sits just
    /// outside that edge, so it reads as a floor and not as a belly band.
    var duckBase: CGPoint {
        CGPoint(x: duckCenter.x, y: duckCenter.y + 36)
    }

    /// The top-left of the crate's opening: where the supply and the gear leave.
    var boxMouth: CGPoint {
        CGPoint(x: boxCenter.x - Self.boxSize.width / 2 + 10,
                y: boxCenter.y - Self.boxSize.height / 2 - 2)
    }
}

// MARK: - Duck

/// The duck at one size, wearing whatever the phase has given it. The fedora is
/// always on; the visor and the chevron arrive with the install and stay.
///
/// The install is the only moment that moves: the gear drops from above on
/// `Theme.Motion.durationStamp`'s curve, the feet take the weight with a squash,
/// one shine crosses the body and one ring bursts out. Every other phase just
/// settles into its pose, and Reduce Motion keeps only the cross-fade.
private struct UpgradeDuck: View {
    let size: CGFloat
    let phase: UpdateUpgradePhase
    let reduceMotion: Bool

    @State private var pose = DuckPose.resting(hat: true)
    /// The visor and the chevron: worn from `.installing` on.
    @State private var gearWorn = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            DuckArt(pose: pose)
            if gearWorn {
                gear
                    .transition(reduceMotion ? .opacity
                                : .asymmetric(insertion: .offset(y: -18).combined(with: .opacity),
                                              removal: .opacity))
            }
        }
        .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
        .scaleEffect(size / DuckGeometry.canvas, anchor: .topLeading)
        .frame(width: size, height: size, alignment: .topLeading)
        .rotationEffect(.degrees(pose.lean), anchor: DuckGeometry.bodyPivot)
        .task(id: phase) { await play(phase) }
    }

    /// The tactical kit, drawn on the duck's own canvas so it scales with it: a
    /// dark lens over the eye, a chevron badge on the belly, and the ground ring
    /// on the feet — the same three pieces the extraction throws out of the crate.
    private var gear: some View {
        ZStack(alignment: .topLeading) {
            Ellipse()
                .strokeBorder(Theme.Colors.primary, lineWidth: 1.5)
                .frame(width: 297, height: 79)
                .offset(x: 235, y: 658)
            VisorLens()
                .frame(width: 172, height: 52)
                .offset(x: 414, y: 268)
            ChevronBadge()
                .frame(width: 84, height: 84)
                .offset(x: 185, y: 499)
        }
        .frame(width: DuckGeometry.canvas, height: DuckGeometry.canvas, alignment: .topLeading)
    }

    @MainActor
    private func play(_ phase: UpdateUpgradePhase) async {
        let rest = DuckPose.resting(hat: true, reduceMotion: reduceMotion)
        switch phase {
        case .checking:
            withoutAnimation {
                pose = rest
                gearWorn = false
            }
            // The duck leans two degrees into the feed it is listening to. Under
            // Reduce Motion it stands straight.
            pose.lean = reduceMotion ? 0 : 2

        case .downloading, .extracting:
            gearWorn = false
            withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion, reduced: nil)) {
                pose = rest
                pose.lean = 0
            }

        case .installing:
            guard !reduceMotion else {
                withAnimation(Theme.Motion.fade) {
                    pose = rest
                    gearWorn = true
                }
                return
            }
            // 1. The kit drops onto the duck.
            withoutAnimation {
                pose = rest
                pose.hatOffsetY = -260
                pose.hatOpacity = 1
                pose.ringOpacity = 0
                gearWorn = false
            }
            withAnimation(.timingCurve(0.175, 0.885, 0.32, 1.275, duration: 0.22)) {
                pose.hatOffsetY = 0
                gearWorn = true
            }
            await Self.pause(0.22)
            // 2. The feet take the weight, then spring back.
            withAnimation(Theme.Motion.bouncy) {
                pose.bodyScaleX = 1.05
                pose.bodyScaleY = 0.94
            }
            await Self.pause(0.10)
            withAnimation(Theme.Motion.bouncy) {
                pose.bodyScaleX = 1
                pose.bodyScaleY = 1
            }
            // 3. One shine crosses the body…
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.45)) {
                pose.shineOpacity = 1
                pose.shineOffset = 0
            }
            await Self.pause(0.45)
            withAnimation(Theme.Motion.fade) { pose.shineOpacity = 0 }
            // 4. …and one ring bursts out of it.
            withoutAnimation {
                pose.ringScale = 0.9
                pose.ringOpacity = 0.85
            }
            withAnimation(.easeOut(duration: 0.6)) {
                pose.ringScale = 1.6
                pose.ringOpacity = 0
            }

        case .retryingQuit, .waitingForWork, .installsOnQuit, .done:
            gearWorn = true
            withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion, reduced: nil)) {
                pose = rest
                pose.lean = 0
            }
        }
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

/// The tactical visor: a dark lens band across the eye with a bright scan line
/// through it. The lens is drawn in the mark's own ink because a teal band on a
/// teal head disappears at badge size.
private struct VisorLens: View {
    var body: some View {
        GeometryReader { geo in
            let lens = RoundedRectangle(cornerRadius: geo.size.height / 2, style: .continuous)
            lens
                .fill(DuckGeometry.ink.opacity(0.9))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: geo.size.width * 0.26, height: max(geo.size.height * 0.16, 1))
                        .padding(.leading, geo.size.width * 0.14)
                }
                .overlay(lens.strokeBorder(Theme.Colors.hairlineStrong, lineWidth: 1))
        }
    }
}

/// The chevron badge on the chest: a surface disc with the rank's V on it.
private struct ChevronBadge: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .fill(Theme.Colors.surface)
                Circle()
                    .strokeBorder(Theme.Colors.primary, lineWidth: max(side * 0.08, 1))
                Path { path in
                    path.move(to: CGPoint(x: side * 0.28, y: side * 0.40))
                    path.addLine(to: CGPoint(x: side * 0.50, y: side * 0.62))
                    path.addLine(to: CGPoint(x: side * 0.72, y: side * 0.40))
                }
                .stroke(Theme.Colors.primaryText,
                        style: StrokeStyle(lineWidth: max(side * 0.09, 1), lineCap: .round, lineJoin: .round))
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

// MARK: - Crate

/// The supply crate: a lidded box with a teal band, a centre rib, and one badge
/// on its corner that says what the crate is doing (locked, waiting, quitting).
private struct CargoBay: View {
    let lidAngle: Double
    /// Degrees the crate rocks while it is being unloaded, 0 at rest.
    let wobble: Double
    /// The update is on disk: the crate is shut and locked.
    let locked: Bool
    /// The relaunch waits for a running conversion.
    let waiting: Bool
    /// The installer is asking the app to quit again.
    let retrying: Bool
    /// One whole unit per report, so the badge taps once and rests.
    let retryPulse: Double
    let reduceMotion: Bool

    private let width: CGFloat = 56
    private let height: CGFloat = 52

    var body: some View {
        ZStack(alignment: .top) {
            crate
            lid
        }
        .frame(width: width, height: height)
        .rotationEffect(.degrees(wobble), anchor: .bottom)
        .overlay(alignment: .bottomLeading) { badge.offset(x: -8, y: 8) }
    }

    /// The crate's walls: an opaque face with a teal wash, one strap across the
    /// upper third and one rib down the middle, so it reads as a shipping bay and
    /// not as a blank card.
    private var crate: some View {
        let box = RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
        return box
            .fill(Theme.Colors.surface)
            .overlay(box.fill(Theme.Colors.primary.opacity(0.10)))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Theme.Colors.primary.opacity(0.22))
                    .frame(height: 9)
                    .clipShape(
                        UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.sm,
                                               topTrailingRadius: Theme.Radius.sm,
                                               style: .continuous))
                    .padding(.top, 1)
            }
            .overlay(alignment: .bottom) {
                UnevenRoundedRectangle(bottomLeadingRadius: Theme.Radius.sm,
                                       bottomTrailingRadius: Theme.Radius.sm,
                                       style: .continuous)
                    .fill(Theme.Colors.primary.opacity(0.28))
                    .frame(height: 14)
            }
            .overlay {
                Rectangle()
                    .fill(Theme.Colors.primary.opacity(0.30))
                    .frame(width: 1.2, height: 26)
            }
            .overlay(box.strokeBorder(Theme.Colors.primary.opacity(0.7), lineWidth: 1.3))
    }

    /// The lid hangs from the crate's top-left corner, so a negative angle lifts
    /// its right end up and back — the mouth opens away from the duck and the
    /// inside stays visible.
    private var lid: some View {
        let plate = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        return plate
            .fill(Theme.Colors.surface)
            .overlay(plate.fill(Theme.Colors.primary.opacity(0.40)))
            .overlay(plate.strokeBorder(Theme.Colors.primary, lineWidth: 1.3))
            .frame(width: width, height: 10)
            .rotationEffect(.degrees(lidAngle), anchor: .bottomLeading)
            .offset(y: -2)
    }

    @ViewBuilder
    private var badge: some View {
        // Waiting outranks locked: the crate is shut either way, and the clock says
        // why the app has not restarted yet.
        if waiting {
            badgeDisc(symbol: "clock.fill", accent: .warning)
                .modifier(StandbyBreath(reduceMotion: reduceMotion))
        } else if locked {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(Theme.Colors.accentGreen)
                .background(Circle().fill(Theme.Colors.surface).frame(width: 15, height: 15))
        } else if retrying {
            // A single tap, not a shake: the retry is a nudge, and a badge that
            // kept rocking would read as an alarm.
            badgeDisc(symbol: "clock.arrow.2.circlepath", accent: .primary)
                .modifier(Pulse(phase: retryPulse, amount: 0.16))
        }
    }

    private func badgeDisc(symbol: String, accent: UpdateUpgradeAccent) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(accent.textTint)
            .frame(width: 18, height: 18)
            .background {
                Circle()
                    .fill(Theme.Colors.surface)
                    .overlay(Circle().fill(accent.tint.opacity(0.15)))
            }
            .overlay(Circle().strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }
}

/// The waiting badge's slow breath: 0.6 to 1.0 over 1.8 s, off under Reduce
/// Motion where the badge simply stands.
private struct StandbyBreath: ViewModifier {
    let reduceMotion: Bool
    @State private var dim = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion ? 1 : (dim ? 0.6 : 1))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                    dim = true
                }
            }
    }
}

// MARK: - Gear on the move

/// A piece of gear that leaves the crate and lands in its slot. It travels from
/// `from` to `slot` the first time `shown` turns true, on the bouncy spring, so
/// the extraction reads as a kit being unpacked in order.
private struct GearPiece<Content: View>: View {
    let slot: CGPoint
    let from: CGPoint
    let shown: Bool
    let reduceMotion: Bool
    @ViewBuilder var content: Content

    var body: some View {
        content
            .offset(x: shown ? 0 : from.x - slot.x, y: shown ? 0 : from.y - slot.y)
            .scaleEffect(shown ? 1 : 0.4)
            .opacity(shown ? 1 : 0)
            .position(slot)
            .animation(Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion), value: shown)
    }
}

// MARK: - Radar

/// The checking ping: two rings sweeping out from the duck's head, one 1.4 s
/// easeOut each, from 0.45 of the frame to its edge while fading 0.65 to nothing.
/// The ring never leaves `size`, so the badge tile keeps its corners. Reduce
/// Motion keeps one still ring at 0.55.
private struct RadarPing: View {
    let size: CGFloat
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { timeline in
            let now = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                if reduceMotion {
                    ring(scale: 0.8, opacity: 0.55)
                } else {
                    ForEach(0..<2, id: \.self) { index in
                        let t = (now / Self.cycle + Double(index) * 0.5).truncatingRemainder(dividingBy: 1)
                        let eased = 1 - pow(1 - t, 3)
                        ring(scale: 0.45 + 0.55 * eased, opacity: 0.65 * (1 - eased))
                    }
                }
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
    }

    private static let cycle: Double = 1.4

    private func ring(scale: CGFloat, opacity: Double) -> some View {
        Circle()
            .strokeBorder(Theme.Colors.primary, lineWidth: 1.5)
            .scaleEffect(scale)
            .opacity(opacity)
    }
}
