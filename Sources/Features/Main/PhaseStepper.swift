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
        HStack(spacing: Theme.Space.sm) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Theme.Colors.hairlineSoft)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Theme.Colors.primary)
                        .frame(width: max(width * CGFloat(progress), 4))
                }
            }
            .frame(height: 4)
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: progress)
            Text(verbatim: "\(Int(progress * 100))%")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: "\(Int(progress * 100))%"))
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
                    .foregroundStyle(Theme.Colors.primary)
                    .fixedSize()
                    .padding(.horizontal, Theme.Space.sm)
                    .frame(height: 20)
                    .background(Capsule().fill(Theme.Colors.primary.opacity(0.15)))
            }

            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, key in
                    PhaseRow(key: key, state: stepState(index), running: index == current)
                }
            }
            .padding(Theme.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                    .fill(Theme.Colors.surfaceElevated))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                    .strokeBorder(Theme.Colors.hairlineSoft, lineWidth: 1))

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
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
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
        case .active:
            Image(systemName: "gearshape.2.fill")
                .foregroundStyle(Theme.Colors.primary)
                .runningGear(running && !reduceMotion)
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
