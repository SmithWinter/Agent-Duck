import SwiftUI

// Agent-only decorations for the main window. Each one is drawn over space that
// standard mode also reserves, so switching modes never moves a control.

/// The 3% tactical grid behind the canvas in agent mode. It is drawn once per
/// size change and never animates.
struct AgentGridTexture: View {
    private let step: CGFloat = 24

    var body: some View {
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: 0 as CGFloat, through: size.width, by: step) {
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 0 as CGFloat, through: size.height, by: step) {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(grid, with: .color(Theme.Colors.gridLine), lineWidth: 1)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The route row under the header, shown in agent mode only. The Chromium City →
/// Safari Operation Base chip and the crate track are drawn into its 26 pt height
/// and below it, inside the gap to the card. Standard mode does not place the row at all.
struct RouteRow: View {
    /// 0 at the Chromium City end, 1 at the Safari Operation Base end.
    var progress: Double
    var crateVisible: Bool
    /// Replay counter that bumps the Safari Operation Base glyph when a crate lands.
    var bump: Double

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .overlay(alignment: .top) {
                VStack(spacing: 2) {
                    RouteChip(bump: bump)
                    RouteRun(progress: progress, visible: crateVisible)
                }
            }
            .accessibilityHidden(true)
    }
}

/// The smuggling route as a capsule: Chromium City, an arrow and Safari Operation Base.
private struct RouteChip: View {
    var bump: Double

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            Image(systemName: "building.2.fill")
            CopyText("main.route.from")
            Image(systemName: "arrow.right")
                .font(.system(size: 10, weight: .semibold))
            Image(systemName: "safari.fill")
                .foregroundStyle(Theme.Colors.primary)
                .modifier(Pulse(phase: bump, amount: 0.22))
            CopyText("main.route.to")
                .foregroundStyle(Theme.Colors.primary)
        }
        .font(Theme.Font.caption())
        .foregroundStyle(Theme.Colors.mute)
        .padding(.horizontal, Theme.Space.md)
        .frame(height: 26)
        .background(Capsule().fill(Theme.Colors.surface))
        .overlay(Capsule().strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }
}

/// The CLASSIFIED seal that slams down on delivery. It lands at a slight tilt,
/// with the stamp sound, and holds still under Reduce Motion.
struct AgentStamp: View {
    @State private var landed = false

    var body: some View {
        CopyText("reveal.stamp.text")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.Colors.primary)
            .padding(.horizontal, Theme.Space.sm)
            .padding(.vertical, Theme.Space.xxs + 1)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .strokeBorder(Theme.Colors.primary, lineWidth: 2))
            .modifier(StampIn(shown: landed, from: 1.3))
            .rotationEffect(.degrees(-12))
            .onAppear {
                landed = true
                SoundPlayer.play(.stamp)
            }
    }
}
