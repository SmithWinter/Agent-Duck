import SwiftUI

/// The converting state: the extension being built, a status pill, and the six
/// phases the conversion walks through, one at a time.
struct ConvertingCard: View {
    @ObservedObject var vm: ConverterViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When this card appeared, so the elapsed line counts from the start of the run.
    @State private var startedAt = Date()
    /// When the build step began, or nil while another step runs. The slow-step
    /// note counts from here, so it is about the build and nothing else.
    @State private var buildStartedAt: Date?

    /// Index of the build step (the one that signs) in `steps`.
    private static let buildStepIndex = 4

    /// The six steps in the CLI's own order: extracting, reading, staging, packaging,
    /// building (which signs), installing. Each key is the copy for that step.
    private var steps: [String] {
        [
            "main.phases.unpacking",
            "main.phases.inspecting",
            "main.phases.swapping",
            "main.phases.packaging",
            Self.signingStepKey(hasTeam: vm.signingTeam != nil, adhocDespiteAccount: vm.adhocDespiteAccount),
            "main.phases.installing",
        ]
    }

    /// The building step names the Apple team only when that team will sign the build.
    /// Without a team, or when the run was forced ad-hoc, the step says so instead.
    static func signingStepKey(hasTeam: Bool, adhocDespiteAccount: Bool) -> String {
        hasTeam && !adhocDespiteAccount ? "main.phases.signing.team" : "main.phases.signing.adhoc"
    }

    /// Index of the step in progress. Every step before it is done, and when the
    /// CLI has finished, the index is past the last step.
    private var current: Int {
        if vm.phase.isFinishing { return steps.count }
        return ConvertPhase.track.firstIndex(of: vm.phase) ?? 0
    }

    /// The run's progress as 0…1 for the percent loader. A failed run freezes at
    /// the step it stopped on, the same place the route's crate stops.
    private var progress: Double {
        if vm.phase == .failed { return vm.lastReachedTrackPhase?.fraction ?? 0 }
        return vm.phase.fraction
    }

    /// The loader: a slim bar filling under the step list, with the percentage
    /// spelled out next to it so the number is readable, not just the fill.
    private var percentLoader: some View {
        PercentLoader(progress: progress)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            HStack(spacing: Theme.Space.sm) {
                iconTile
                Text(verbatim: extensionDisplayName(vm.extInfo, inputPath: vm.options.inputPath))
                    .font(Theme.Font.headingSM())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: Theme.Space.sm)
                CopyText("main.converting.title")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.primaryText)
                    .fixedSize()
                    .padding(.horizontal, Theme.Space.sm)
                    .frame(height: 20)
                    .background(Capsule().fill(Theme.Colors.primary.opacity(0.12)))
            }

            // The rows sit a little tighter than they used to: the rail under this
            // box spends that height, so the card keeps its floor at the window's
            // minimum size.
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, key in
                    PhaseRow(key: key, state: stepState(index), running: index == current)
                }
            }
            .padding(Theme.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.clear.liquidGlass(radius: Theme.Radius.lg))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                    .strokeBorder(Theme.Colors.hairlineSoft, lineWidth: 1))

            // The duck walks the six legs on this rail. The route above the card
            // keeps RouteRun's shipping box as the macro map, so the card shows
            // the character carrying the run rather than a second crate.
            DuckTrackStrip(stepIndex: current, totalSteps: steps.count)

            percentLoader

            ElapsedLine(since: startedAt, buildSince: buildStartedAt)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: current)
        .onAppear { trackBuildStart() }
        .onChange(of: current) { _ in trackBuildStart() }
    }

    /// Starts the build clock when the build step begins and clears it when the step ends.
    private func trackBuildStart() {
        buildStartedAt = current == Self.buildStepIndex ? Date() : nil
    }

    private func stepState(_ index: Int) -> PhaseRow.StepState {
        if index < current { return .done }
        if index == current { return .active }
        return .pending
    }

    private var iconTile: some View {
        Group {
            if let icon = vm.extInfo?.icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(6)
            } else {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.Colors.primary)
            }
        }
        .frame(width: 44, height: 44)
        .background(Color.clear.liquidGlass(radius: Theme.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }
}

/// The time since the run started, and the reassurance once the build step has
/// been running a while. The timer re-renders once a second, and nothing else
/// in the card does.
private struct ElapsedLine: View {
    let since: Date
    /// When the build step began, or nil while another step runs.
    let buildSince: Date?

    /// After this many seconds in the build step the card says the build is normally slow.
    private static let slowAfterSeconds: TimeInterval = 20

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(since)))
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText("main.converting.elapsed", NSString(string: Self.format(seconds)))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                if let buildSince, context.date.timeIntervalSince(buildSince) >= Self.slowAfterSeconds {
                    CopyText("progress.phase.building.subtitle")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Minutes and seconds, as in "1:05".
    private static func format(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// One step of the conversion: a status glyph and the step's copy.
private struct PhaseRow: View {
    enum StepState: Equatable {
        case done, active, pending
    }

    let key: String
    let state: StepState
    /// True for the step in progress. Only that step's gear spins.
    let running: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Theme.Space.sm) {
            glyph
                .frame(width: 16)
            CopyText(key)
                .font(state == .active ? Theme.Font.bodyStrong() : Theme.Font.body())
                .foregroundStyle(textColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: state)
    }

    @ViewBuilder
    private var glyph: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.Colors.accentGreen)
                .replaceSymbol()
                // The tick lands with one bounce when the step completes.
                .bounceSymbol(state)
        case .active:
            Image(systemName: "gearshape.2.fill")
                .foregroundStyle(Theme.Colors.primary)
                .runningGear(running)
        case .pending:
            Image(systemName: "circle")
                .foregroundStyle(Theme.Colors.mute)
        }
    }

    private var textColor: Color {
        switch state {
        case .done:    return Theme.Colors.body
        case .active:  return Theme.Colors.ink
        case .pending: return Theme.Colors.mute
        }
    }
}

/// The thin rail above the percent loader: the duck itself walks the six legs of
/// the run, and every leg that finishes leaves a small green check on the line.
/// The route above the card still shows `RouteRun` and its shipping box, so this
/// rail shows the character carrying the run instead of a second crate.
///
/// The duck's position is the leg in progress, not a loop: it moves only when a
/// leg completes, on the shared gentle spring, and jumps straight to the new mark
/// under Reduce Motion.
struct DuckTrackStrip: View {
    /// Index of the leg in progress; `totalSteps` once the run is finishing.
    var stepIndex: Int
    var totalSteps: Int

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The duck's stage. It overhangs the rail by a hair at each end, which is
    /// what makes the duck read as standing on the line.
    private static let duckSize: CGFloat = 28
    /// The rail's weight, the height the strip occupies, and the finished mark.
    private static let lineHeight: CGFloat = 1.5
    private static let height: CGFloat = 24
    private static let checkSize: CGFloat = 6

    /// Where the duck's centre sits on the rail: 0 at the start of the first leg,
    /// 1 once the last one has finished.
    static func duckFraction(stepIndex: Int, totalSteps: Int) -> Double {
        guard totalSteps > 0 else { return 0 }
        return min(max(Double(stepIndex) / Double(totalSteps), 0), 1)
    }

    /// One mark per finished leg, each on the point that leg ran to.
    static func checkFractions(stepIndex: Int, totalSteps: Int) -> [Double] {
        guard totalSteps > 0 else { return [] }
        let done = min(max(stepIndex, 0), totalSteps)
        return (0..<done).map { Double($0 + 1) / Double(totalSteps) }
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let travel = max(width - Self.duckSize, 0)
            let fraction = Self.duckFraction(stepIndex: stepIndex, totalSteps: totalSteps)
            let mid = Self.height / 2
            ZStack(alignment: .topLeading) {
                // The rail the run has still to cover.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: mid))
                    path.addLine(to: CGPoint(x: width, y: mid))
                }
                .stroke(Theme.Colors.hairlineSoft,
                        style: StrokeStyle(lineWidth: Self.lineHeight, lineCap: .round))

                // The legs already walked, in the route's dashed teal.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: mid))
                    path.addLine(to: CGPoint(x: width, y: mid))
                }
                .trim(from: 0, to: CGFloat(fraction))
                .stroke(Theme.Colors.primary.opacity(0.45),
                        style: StrokeStyle(lineWidth: Self.lineHeight, lineCap: .round, dash: [2, 3]))

                ForEach(Self.checkFractions(stepIndex: stepIndex, totalSteps: totalSteps), id: \.self) { check in
                    Circle()
                        .fill(Theme.Colors.accentGreen)
                        .frame(width: Self.checkSize, height: Self.checkSize)
                        .offset(x: travel * CGFloat(check) + Self.duckSize / 2 - Self.checkSize / 2,
                                y: mid - Self.checkSize / 2)
                        .transition(.opacity)
                }

                DuckStageView(state: .working, look: .followMode, size: Self.duckSize,
                              prop: mode == .agent ? .crate : .puzzle)
                    .offset(x: travel * CGFloat(fraction), y: mid - Self.duckSize / 2)
            }
            .frame(width: width, height: Self.height)
        }
        .frame(height: Self.height)
        // Reduce Motion jumps the duck to the new mark: a slide is movement, and
        // the marks are what carry the progress there.
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion, reduced: nil),
                   value: stepIndex)
        // The strip is a second reading of the six rows beside it, so it stays out
        // of VoiceOver.
        .accessibilityHidden(true)
    }
}
