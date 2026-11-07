import SwiftUI

/// The converting state: the extension being built, a status pill, and the six
/// phases the conversion walks through, one at a time.
struct ConvertingCard: View {
    @ObservedObject var vm: ConverterViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The six phases in order. Each key is the design's copy for that step.
    private static let steps = [
        "main.phases.unpacking",
        "main.phases.inspecting",
        "main.phases.swapping",
        "main.phases.building",
        "main.phases.signing",
        "main.phases.installing",
    ]

    /// Index of the step in progress. Every step before it is done, and when the
    /// CLI has finished, the index is past the last step.
    private var current: Int {
        if vm.phase.isFinishing { return Self.steps.count }
        return ConvertPhase.track.firstIndex(of: vm.phase) ?? 0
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
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, key in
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: current)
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
