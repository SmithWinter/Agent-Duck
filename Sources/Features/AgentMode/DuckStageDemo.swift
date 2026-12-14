import SwiftUI

/// Every slide of the duck animation kit on one page, for previews and for
/// checking the poses in both looks without wiring them into a screen yet.
/// Nothing in the app calls this view: the phases that follow attach
/// `DuckStageView` to their own surfaces.
struct DuckStageDemo: View {
    @Environment(\.appMode) private var appMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = [GridItem(.adaptive(minimum: 132), spacing: Theme.Space.lg)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(verbatim: "Duck animation kit")
                        .font(Theme.Font.headingLG())
                        .foregroundStyle(Theme.Colors.ink)
                    Text(verbatim: appMode == .agent ? "Agent look · fedora on" : "Standard look · fedora off")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                }

                LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.lg) {
                    ForEach(DuckState.allCases, id: \.self) { state in
                        poseCard(state)
                    }
                }

                propsSection

                Text(verbatim: reduceMotion ? "Reduce Motion: every pose holds still." : "Reduce Motion: off.")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
            }
            .padding(Theme.Space.xl)
        }
        .background(Theme.Colors.canvas)
        .frame(width: 560, height: 640)
    }

    private func poseCard(_ state: DuckState) -> some View {
        VStack(spacing: Theme.Space.sm) {
            DuckStageView(state: state,
                          look: .followMode,
                          size: 88,
                          prop: state.suggestedProp(agent: appMode == .agent),
                          showGlow: state == .success)
            Text(verbatim: state.rawValue)
                .font(Theme.Font.captionStrong())
                .foregroundStyle(Theme.Colors.body)
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Space.md)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                        .strokeBorder(Theme.Colors.hairline, lineWidth: 1)))
    }

    private var propsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            Text(verbatim: "Props beside the character")
                .font(Theme.Font.bodyStrong())
                .foregroundStyle(Theme.Colors.ink)
            HStack(spacing: Theme.Space.lg) {
                ForEach([DuckProp.crate, .puzzle, .gear, .radar, .zzz, .badgeCheck, .badgeAlert],
                        id: \.self) { prop in
                    VStack(spacing: Theme.Space.xs) {
                        DuckStageView(state: .idle, look: .followMode, size: 56, prop: prop)
                        Text(verbatim: prop.rawValue)
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                    }
                }
            }
        }
    }
}
