import SwiftUI

/// The crate's trip along the route: a dashed track under the Chromium City →
/// Safari Operation Base chip, with the crate riding it from the start to the end.
///
/// The crate's position is the conversion's progress, not a loop, so it can
/// only move when the run does. It is hidden at rest and fades in when a run
/// starts, and the track is drawn behind it as a faint trail. Under Reduce
/// Motion the crate and trail jump to their new position, and only the fade
/// animates.
struct RouteRun: View {
    /// 0 at the Chromium City end, 1 at the Safari Operation Base end.
    var progress: Double
    var visible: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let crate: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let mid = geo.size.height / 2
            // The crate's centre runs from crate/2 to width - crate/2. The trail
            // ends at the far centre, so its length is that far point, and the
            // trim fraction is the crate's centre over that length.
            let trailLength = max(width - crate / 2, 1)
            let travel = max(width - crate, 0)
            let centre = crate / 2 + travel * CGFloat(progress)

            ZStack(alignment: .leading) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: mid))
                    path.addLine(to: CGPoint(x: trailLength, y: mid))
                }
                .trim(from: 0, to: Double(centre / trailLength))
                .stroke(Theme.Colors.primary.opacity(0.45),
                        style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 3]))

                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.primary)
                    .frame(width: crate, height: crate)
                    .offset(x: travel * CGFloat(progress))
            }
            .frame(width: width, height: geo.size.height)
            .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.85),
                       value: progress)
        }
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 14)
        .opacity(visible ? 1 : 0)
        .animation(Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion), value: visible)
        .accessibilityHidden(true)
    }
}
