import SwiftUI

/// Which way the tour is turning. Each page enters from the side the user came
/// from, so a step back reads as a step back.
enum PageDirection {
    case forward
    case backward
}

/// The first page of the tour: why the app exists, and in agent mode the stamp
/// that sets the tone for the three steps after it.
struct IntroHeroPage: View {
    let titleKey: String
    let subtitleKey: String

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Flips once when the page appears. The pages carry `.id(currentPage)`, so
    /// arriving at a page builds a fresh one and the reveal runs again.
    @State private var pageShown = false

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            Text(verbatim: copy(titleKey, mode: mode))
                .font(Theme.Font.displayLG())
                .heading()
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .modifier(Staggered(index: 0, shown: pageShown, reduceMotion: reduceMotion))
            Text(verbatim: copy(subtitleKey, mode: mode))
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .lineSpacing(4)
                .frame(maxWidth: 440)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(Staggered(index: 1, shown: pageShown, reduceMotion: reduceMotion))
            if mode == .agent {
                AgentStamp(presence: .regular)
                    .padding(.top, Theme.Space.xs)
                    .modifier(StampIn(shown: pageShown,
                                      from: 1.25,
                                      tilt: -6,
                                      delay: Theme.Motion.entranceDelay(index: 2,
                                                                        reduceMotion: reduceMotion)))
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { pageShown = true }
    }
}

/// One step page of the tour: the step counter, its numbered badge, and the
/// step's title and detail on a card that matches the app's other surfaces.
struct IntroStepPage: View {
    let stepNumber: Int
    let totalSteps: Int
    let item: IntroItem

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageShown = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                pill.padding(.bottom, Theme.Space.lg)
                badge.padding(.bottom, Theme.Space.md)
            }
            .modifier(Staggered(index: 0, shown: pageShown, reduceMotion: reduceMotion))
            Text(verbatim: copy(item.titleKey, mode: mode))
                .font(Theme.Font.headingLG())
                .heading()
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Theme.Space.sm)
                .modifier(Staggered(index: 1, shown: pageShown, reduceMotion: reduceMotion))
            Text(verbatim: copy(item.detailKey, mode: mode))
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.body)
                .lineSpacing(4)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(Staggered(index: 2, shown: pageShown, reduceMotion: reduceMotion))
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: 512)
        .background(Theme.Colors.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        .onAppear { pageShown = true }
    }

    /// "Step n of 3": the one line that tells the reader where they are.
    private var pill: some View {
        Text(verbatim: copy("briefing.page.step", mode: mode, args: [stepNumber, totalSteps]))
            .font(Theme.Font.captionStrong())
            .tracked()
            .foregroundStyle(Theme.Colors.primaryText)
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, Theme.Space.xs)
            .background(Capsule().fill(Theme.Colors.primary.opacity(0.14)))
    }

    /// The step's number as a symbol, landing a beat after the pill.
    private var badge: some View {
        Image(systemName: item.symbol)
            .font(.system(size: 40, weight: .regular))
            .foregroundStyle(Theme.Colors.primary)
            .symbolRenderingMode(.hierarchical)
            .glowRing(Theme.Colors.primary, diameter: 56, opacity: 0.16)
            .scaleEffect(reduceMotion ? 1 : (pageShown ? 1 : 0.82))
            .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.bouncy, value: pageShown)
            .accessibilityHidden(true)
    }
}
