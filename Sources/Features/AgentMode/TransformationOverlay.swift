import SwiftUI

/// The moment shown over the window that holds the Agent mode toggle. Switching
/// on: the duck runs in, looks around, suits up, then the greeting and the
/// CLASSIFIED stamp land. Switching off: the duck lifts the hat, looks around and
/// runs off to the left. A tap dismisses it; the coordinator also times it out.
struct TransformationOverlay: View {
    let transition: DuckTransition
    var onDismiss: () -> Void

    /// The duck's height in points.
    private static let duckSize: CGFloat = 160
    /// Gap between the duck and the window's left edge when it is off stage.
    private static let offstageMargin: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Created with the view, so the duck starts its moment on the first frame.
    @State private var play: DuckPlay
    @State private var greetingShown = false
    @State private var stampShown = false

    init(transition: DuckTransition, onDismiss: @escaping () -> Void) {
        self.transition = transition
        self.onDismiss = onDismiss
        _play = State(initialValue: DuckPlay(transition: transition))
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.42)
                RadialGradient(colors: [Theme.Colors.tealBright.opacity(0.18), .clear],
                               center: .center, startRadius: 0, endRadius: 260)
                VStack(spacing: Theme.Space.lg) {
                    DuckMark(look: transition == .suitUp ? .plain : .hat,
                             size: Self.duckSize,
                             play: play,
                             travel: proxy.size.width / 2 + Self.duckSize / 2 + Self.offstageMargin)
                    if transition == .suitUp {
                        CopyText("reveal.greeting.short")
                            .font(Theme.Font.headingMD())
                            .foregroundStyle(Color.white)
                            .multilineTextAlignment(.center)
                            .opacity(greetingShown ? 1 : 0)
                        stamp
                    } else {
                        CopyText("reveal.off.line")
                            .font(Theme.Font.headingSM())
                            .foregroundStyle(Color.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(Theme.Space.xl)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onDismiss() }
        .task { await run() }
    }

    /// The CLASSIFIED / TUYỆT MẬT rubber stamp: a teal frame at -12 degrees.
    private var stamp: some View {
        CopyText("reveal.stamp.text")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Theme.Colors.tealBright)
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, Theme.Space.xs)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .strokeBorder(Theme.Colors.tealBright, lineWidth: 2.5))
            .rotationEffect(.degrees(-12))
            .scaleEffect(stampShown || reduceMotion ? 1 : 1.25)
            .opacity(stampShown ? 1 : 0)
    }

    /// Brings the greeting and the stamp in on the scene's schedule: the greeting
    /// shortly before the stamp, which lands at the end of the suit-up. Reduce Motion
    /// shows both with a cross-fade at the end of the 150 ms crossfade.
    private func run() async {
        guard transition == .suitUp else { return }
        if reduceMotion {
            await pause(DuckScene.crossfade)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.Motion.fade) {
                greetingShown = true
                stampShown = true
            }
            return
        }
        await pause(DuckScene.stamp - DuckScene.greetingLead)
        guard !Task.isCancelled else { return }
        withAnimation(Theme.Motion.gentle) {
            greetingShown = true
        }
        await pause(DuckScene.greetingLead)
        guard !Task.isCancelled else { return }
        withAnimation(Theme.Motion.durationStamp) {
            stampShown = true
        }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
