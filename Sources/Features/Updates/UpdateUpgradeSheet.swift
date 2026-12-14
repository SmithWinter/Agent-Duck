import SwiftUI

/// The download → extract → install sheet, told as the gear-bay scene plus the
/// phase it is in. It replaces the terminal log panel: the log is still there,
/// folded into "Technical details" for whoever wants it, and the default view is
/// the duck being kitted out.
///
/// The panel around it owns the window (title, close button, width); this view
/// owns the content and reports the height it wants, so an opened details box
/// grows the panel instead of being clipped.
struct UpdateUpgradeSheet: View {
    @ObservedObject var log: UpdateTerminalLog
    let onCancel: () -> Void
    let onDone: () -> Void
    /// The height the content wants, measured after every layout, so the panel can
    /// fit the details box when it opens.
    var onHeightChange: (CGFloat) -> Void = { _ in }

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsDetails = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.Colors.canvas)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            UpdateUpgradeScene(phase: log.phase,
                               progress: log.progressFraction,
                               targetVersion: log.targetVersion,
                               layout: .stage)
            status
            progressBar
            details
            buttons
        }
        .padding(Theme.Space.lg)
        .frame(minWidth: 420, idealWidth: 480, maxWidth: 520)
        // The content keeps its natural height inside a taller panel, so measuring
        // it reports what the content needs rather than the panel's own height.
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { onHeightChange(proxy.size.height) }
                    .onChange(of: proxy.size.height) { _, height in onHeightChange(height) }
            }
        )
        .onAppear { announce(log.phase) }
        .onChange(of: log.phase) { _, phase in announce(phase) }
    }

    // MARK: - Phase block

    /// The pill naming the step, the heading, and the sentence under it.
    private var status: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            HStack(spacing: Theme.Space.sm) {
                if let badgeKey = log.phase.badgeKey {
                    UpdatePhasePill(text: copy(badgeKey, mode: mode),
                                    symbol: log.phase.symbol,
                                    accent: log.phase.accent)
                }
                CopyText(log.phase.titleKey)
                    .font(Theme.Font.headingSM())
                    .foregroundStyle(Theme.Colors.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let bodyKey = log.phase.bodyKey {
                CopyText(bodyKey)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Progress

    /// The measured bar while a size is known, a travelling shuttle while it is
    /// not, and nothing at all once the run settles. Both bars keep the same
    /// height, so the block appearing does not shift the details row.
    @ViewBuilder
    private var progressBar: some View {
        if !log.phase.isSettled {
            if let progress = log.progressFraction {
                PercentLoader(progress: progress)
                    .accessibilityLabel(Text(copy("updates.progress.accessibility_label", mode: mode)))
                    .frame(height: 16)
            } else {
                HStack(spacing: Theme.Space.sm) {
                    IndeterminateBar(accent: indeterminateAccent, reduceMotion: reduceMotion)
                    if log.phase == .downloading {
                        CopyText("updates.progress.preparing")
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                            .fixedSize()
                    }
                }
                .frame(height: 16)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(copy("updates.progress.accessibility_label", mode: mode)))
                .accessibilityValue(Text(copy("updates.progress.preparing", mode: mode)))
            }
        }
    }

    /// A wait wears amber, work wears teal.
    private var indeterminateAccent: UpdateUpgradeAccent {
        switch log.phase {
        case .retryingQuit, .waitingForWork: return .warning
        default: return .primary
        }
    }

    // MARK: - Technical details

    /// The buffered lines, folded away. Closed by default: the scene says what is
    /// happening, and this is for the user who wants the byte counts.
    private var details: some View {
        DisclosureGroup(isExpanded: $showsDetails) {
            ScrollView {
                Text(verbatim: log.displayLines.joined(separator: "\n"))
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Space.sm)
            }
            .frame(height: 96)
            .background(Theme.Colors.surface)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .strokeBorder(Theme.Colors.hairline))
        } label: {
            CopyText("updates.details.toggle")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
        }
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: showsDetails)
    }

    // MARK: - Buttons

    /// Cancel only while the download can still be stopped; Done once the run is
    /// over — the settled phases are what re-enable it.
    private var buttons: some View {
        HStack(spacing: Theme.Space.sm) {
            if log.canOfferCancel {
                Button(action: onCancel) {
                    CopyText("updates.download.cancel")
                }
                .buttonStyle(.raycastTertiary)
                .keyboardShortcut(.cancelAction)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .leading)))
            }
            Spacer(minLength: 0)
            Button(action: onDone) {
                CopyText("updates.ok")
            }
            .buttonStyle(.raycastPrimary)
            .disabled(log.isRunning)
            .keyboardShortcut(log.isRunning ? nil : KeyboardShortcut.defaultAction)
        }
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: log.canOfferCancel)
    }

    // MARK: - VoiceOver

    /// Says each phase once, when it arrives. Never per progress tick: a number
    /// read aloud sixty times a second is noise, and the bar carries its own value.
    private func announce(_ phase: UpdateUpgradePhase) {
        guard phase != .checking else { return }
        Announcer.say(copy(phase.titleKey, mode: mode))
    }
}

/// The phase pill: the same construction as `StatusPill`, with the three tints an
/// update can wear. The opaque surface goes down first, then the 15% accent, so
/// the words clear AA whatever the pill sits on.
struct UpdatePhasePill: View {
    let text: String
    let symbol: String
    let accent: UpdateUpgradeAccent

    var body: some View {
        Label {
            Text(verbatim: text)
                .foregroundStyle(accent.textTint)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(accent.tint)
        }
        .font(Theme.Font.caption())
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 20)
        .background {
            Capsule()
                .fill(Theme.Colors.surface)
                .overlay(Capsule().fill(accent.tint.opacity(0.15)))
        }
        .fixedSize()
    }
}

// MARK: - Indeterminate bar

/// The progress bar before a size is known: a 32% shuttle sliding back and forth
/// over the same 4 pt track the measured bar uses. It never prints a percentage,
/// because there is none to print, and Reduce Motion parks it at a still 45%.
private struct IndeterminateBar: View {
    let accent: UpdateUpgradeAccent
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Theme.Colors.hairlineSoft)
                if reduceMotion {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(accent.tint.opacity(0.45))
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                        let now = timeline.date.timeIntervalSinceReferenceDate
                        let shuttle = geo.size.width * 0.32
                        let travel = max(geo.size.width - shuttle, 0)
                        // One back-and-forth every 1.1 s, eased at both ends.
                        let eased = 0.5 - 0.5 * cos(2 * .pi * now / 1.1)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(accent.tint)
                            .frame(width: shuttle)
                            .offset(x: travel * eased)
                    }
                }
            }
        }
        .frame(height: 4)
    }
}
