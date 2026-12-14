import SwiftUI
import AppKit

// The content of the main window's drop card, one view per state. The card
// itself (glass, border, shake and size) is drawn by UserModeView.

/// The name shown for a picked extension. Chrome's localized placeholders
/// (`__MSG_…__`) aren't readable, so the file name stands in for them.
func extensionDisplayName(_ info: ExtensionInfo?, inputPath: String) -> String {
    let fileName = URL(fileURLWithPath: inputPath).deletingPathExtension().lastPathComponent
    guard let info = info, !info.name.hasPrefix("__MSG_") else { return fileName }
    return info.name
}

/// Empty: invite a drop or a browse. The duck stands beside the glyph and leans
/// in to take the cargo while a file hovers, then shoulders it as the drop lands.
/// The glyph lifts and tilts while a file is dragged over the card. The content
/// takes no clicks, so the card's picker button behind it gets every click on the
/// glyph, the duck and the title.
struct EmptyDropCard: View {
    var isTargeted: Bool
    /// Replay counter from the parent: each accepted drop squashes the glyph.
    var drop: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appMode) private var mode
    /// True for the one greeting lean when the card first appears.
    @State private var greeting = false
    /// True for the short shoulder-the-cargo beat right after a drop.
    @State private var carrying = false

    /// The pose the duck stands in: shouldering while a drop lands, leaning in
    /// while a file hovers or the duck greets, watching the rest of the time.
    static func stageState(hovering: Bool, carrying: Bool, greeting: Bool) -> DuckState {
        if carrying { return .sneaking }
        return hovering || greeting ? .working : .idle
    }

    /// The cargo that travels with the pose: the crate once a drop is taken, the
    /// mode's own prop while a file hovers, and nothing while watching or
    /// greeting, so the empty card stays an invitation rather than a delivery.
    static func stageProp(hovering: Bool, carrying: Bool, agent: Bool) -> DuckProp {
        if carrying { return .crate }
        guard hovering else { return .none }
        return agent ? .crate : .puzzle
    }

    private var duckState: DuckState {
        Self.stageState(hovering: isTargeted, carrying: carrying, greeting: greeting)
    }

    private var duckProp: DuckProp {
        Self.stageProp(hovering: isTargeted, carrying: carrying, agent: mode == .agent)
    }

    var body: some View {
        VStack(spacing: Theme.Space.md) {
            // Side by side, so the pair never makes the card taller than the glyph
            // alone did at the window's minimum height.
            HStack(spacing: Theme.Space.md) {
                DuckStageView(state: duckState, look: .followMode, size: 64,
                              prop: duckProp, showGlow: isTargeted)
                DropGlyph(active: isTargeted, drop: drop)
            }
            VStack(spacing: Theme.Space.xs) {
                // The two titles crossfade instead of swapping hard, and the hint
                // fades out, so a drag entering the zone reads as one motion.
                ZStack {
                    CopyText("main.drop.hover.title")
                        .font(Theme.Font.headingSM())
                        .foregroundStyle(Theme.Colors.primary)
                        .opacity(isTargeted ? 1 : 0)
                        // An opacity-0 text still lands in the accessibility tree.
                        .accessibilityHidden(!isTargeted)
                    CopyText("main.drop.idle.title")
                        .font(Theme.Font.headingSM())
                        .foregroundStyle(Theme.Colors.ink)
                        .opacity(isTargeted ? 0 : 1)
                        .accessibilityHidden(isTargeted)
                }
                .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion),
                           value: isTargeted)
                if !isTargeted {
                    CopyText("main.drop.idle.subtitle")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .multilineTextAlignment(.center)
                        .transition(.opacity)
                }
            }
            .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion),
                       value: isTargeted)
        }
        .allowsHitTesting(false)
        .task { await greet() }
        .onChange(of: drop) { _ in shoulderCargo() }
    }

    /// One lean-in when the card appears, so the duck greets whoever opened it.
    /// Reduce Motion skips it: a greeting is movement, and the pose is what stays.
    private func greet() async {
        guard !reduceMotion else { return }
        greeting = true
        try? await Task.sleep(for: .seconds(0.4))
        greeting = false
    }

    /// The cargo lands: the duck shoulders it for one beat before the next card
    /// takes over. Reduce Motion leaves the pose still.
    private func shoulderCargo() {
        guard !reduceMotion else { return }
        carrying = true
        Task {
            try? await Task.sleep(for: .seconds(0.15))
            carrying = false
        }
    }
}

/// A picked extension, while it is being inspected and once it is known.
struct ReadyCard: View {
    @ObservedObject var vm: ConverterViewModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if vm.inspecting {
                VStack(spacing: Theme.Space.md) {
                    ProgressView().controlSize(.small)
                    CopyText("main.inspecting.title")
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.mute)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            } else if let info = vm.extInfo {
                VStack(spacing: Theme.Space.md) {
                    // The icon and name take no clicks, so a click on them reopens the picker
                    // like the rest of the card. The banner's own buttons keep theirs.
                    ExtensionIcon(image: info.icon)
                        .allowsHitTesting(false)
                    Text(verbatim: extensionDisplayName(info, inputPath: vm.options.inputPath))
                        .font(Theme.Font.headingMD())
                        .foregroundStyle(Theme.Colors.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .allowsHitTesting(false)
                    if let verdict = vm.compatibility {
                        CompatibilityNotice(verdict: verdict)
                    } else {
                        if let version = info.version, !version.isEmpty {
                            CopyText("main.version.caption", NSString(string: version))
                                .font(Theme.Font.caption())
                                .foregroundStyle(Theme.Colors.mute)
                        }
                        OfficialVersionBanner(path: vm.options.inputPath, storeId: vm.pendingStoreId)
                    }
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
            }
        }
        // The spinner gives way to the known extension in one motion instead of
        // a hard swap.
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: vm.inspecting)
    }
}

/// Delivered. The duck makes the delivery itself — one hop, one ring, one shine
/// — with a green check on its shoulder, the confetti bursting over the card,
/// and the build's stamps landing a beat behind it.
struct DeliveredCard: View {
    @ObservedObject var vm: ConverterViewModel
    /// Whether the carry-over list under the card's text is open. The fold that
    /// answers it lives beside the buttons, because the card itself takes no clicks.
    @Binding var showsCarryDetail: Bool
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false
    /// Confetti burst progress (0...1); 0 means not playing. Skipped under Reduce Motion.
    @State private var confetti: CGFloat = 0
    /// Bumped on every appear, so a late unmount task only clears its own burst.
    @State private var playToken = UUID()

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            // The delivered duck and the titles are what the card is about, so
            // they stay put.
            head

            // The rest is what can grow: the signing pill, the notes, and the
            // carry-over keys when the fold beside the buttons is open. Only this
            // part scrolls, and only when the window leaves the card too little
            // room, so a long carry list never pushes the seal out of sight or
            // nests a second scroll view under the card.
            ViewThatFits(in: .vertical) {
                tail(carryScrolls: true)
                // Too little room: the tail is the one thing that scrolls. The
                // carry list then expands inside it instead of taking a scroll
                // view of its own, so the card never nests two.
                ScrollView { tail(carryScrolls: false) }
            }
        }
        // Drives the carry fold's insert/remove; on the parent so the conditional
        // content picks it up, and RM leaves a plain fade.
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                   value: showsCarryDetail)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // The card takes no action of its own — the buttons beside it do — but it does
        // take hits: the folded carry-over list scrolls inside it, and a card that
        // ignored the pointer could not be read past its first few keys.
        .overlay {
            if !reduceMotion, confetti > 0 {
                ConfettiBurst(progress: confetti, colors: Theme.Colors.confetti)
                    // The card is inert, and so is its confetti: particles flung
                    // above the card must not catch clicks or VoiceOver focus.
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .agentDecoration(alignment: .bottomTrailing) {
            AgentStamp(presence: .compact)
                // The seal slams down a beat after the check lands, which is the
                // card's entrance rather than the mark's own.
                .modifier(StampIn(shown: landed, from: 1.3))
                .offset(x: -Theme.Space.sm, y: -Theme.Space.xs)
        }
        .onAppear {
            landed = true
            playToken = UUID()
            if !reduceMotion {
                confetti = 0.001
                withAnimation(.linear(duration: 1.1).delay(0.1)) { confetti = 1 }
                // Unmount the burst once it has played out (opacity is already 0
                // at progress 1), so the 40 particles stop being laid out for the
                // rest of the card's life. The token guards a replayed onAppear
                // from unmounting a newer burst early.
                let token = playToken
                Task {
                    try? await Task.sleep(for: .seconds(1.3))
                    if token == playToken { confetti = 0 }
                }
            }
            if mode == .standard {
                SoundPlayer.play(.chime)
            } else {
                SoundPlayer.play(.stamp)
            }
        }
    }

    /// The pose the card lands in: the delivered duck, hopping once.
    static let stageState = DuckState.success

    /// The delivered duck, its check and the delivery headline: fixed, so the
    /// result reads the same whether or not the tail below it is scrolling.
    private var head: some View {
        VStack(spacing: Theme.Space.sm) {
            ZStack(alignment: .bottomTrailing) {
                // The delivery lands on the shipped duck art: the stage plays its
                // one hop, one ring and one shine as the card appears. Reduce
                // Motion drops all three and settles on the static pose.
                DuckStageView(state: Self.stageState, look: .followMode, size: 64)
                checkBadge
                    .bounceSymbol(landed)
            }
            // With motion on, the hop is the entrance; Reduce Motion keeps this
            // shared fade and nothing else moves.
            .opacity(landed || reduceMotion ? 1 : 0)
            .animation(Theme.Motion.pick(Theme.Motion.durationStandard, reduceMotion: reduceMotion), value: landed)

            VStack(spacing: Theme.Space.xxs) {
                Text(verbatim: extensionDisplayName(vm.extInfo, inputPath: vm.options.inputPath))
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                CopyText("main.delivered.title")
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.body)
                CopyText("main.delivered.subtitle")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .multilineTextAlignment(.center)
            }
        }
    }

    /// The green check on the duck's shoulder. The disc paints the opaque surface
    /// first, so the tick keeps its contrast on the glass card and in dark mode.
    private var checkBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.Colors.accentGreen)
            .frame(width: 20, height: 20)
            .background(Circle().fill(Theme.Colors.surface))
            .overlay(Circle().strokeBorder(Theme.Colors.accentGreen, lineWidth: 1))
            .accessibilityHidden(true)
    }

    /// Everything under the headline: the signing pill, the two notes and the
    /// carry-over keys. `carryScrolls` says whether the carry list keeps its own
    /// scroll view, which it only does while the tail as a whole still fits.
    private func tail(carryScrolls: Bool) -> some View {
        tailBody(carryScrolls: carryScrolls)
    }

    @ViewBuilder
    private func tailBody(carryScrolls: Bool) -> some View {
        VStack(spacing: Theme.Space.sm) {
            // How the build is signed decides whether Safari needs anything more
            // from the user: a team-signed build only needs the switch in Safari.
            // The version it carried is stamped alongside.
            signingRow

            // A run can succeed and still come out ad-hoc: Safari then refuses
            // the extension until the unsigned toggle is on, so it is said here.
            if vm.lastBuildAdHoc {
                CopyText("main.delivered.adhoc")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.accentYellowText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Saved settings over the size cap were left in the browser.
            if vm.settingsNotice != nil {
                CopyText("settings.carry.too_large")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // What the browser's saved settings came to, while the fold beside the
            // buttons is open: the keys that came along and the ones that could not
            // be carried, so a theme that did not survive is explained here rather
            // than staying a mystery inside the extension.
            if showsCarryDetail, let report = vm.settingsCarryReport, !report.isEmpty {
                SettingsCarryDetail(report: report, scrolls: carryScrolls)
                    .padding(.top, Theme.Space.xxs)
                    .transition(.opacity)
            }
        }
    }

    /// The version the run produced, or nil when the build carries none.
    private var buildVersion: String? {
        guard let version = vm.extInfo?.version, !version.isEmpty else { return nil }
        return version
    }

    /// The signing pill and, beside it, the version stamp. Side by side while the
    /// card has the width for both; stacked when the window is narrow, so neither
    /// is squeezed at the column's minimum.
    @ViewBuilder
    private var signingRow: some View {
        let pill = StatusPill(text: copy(vm.lastBuildAdHoc ? "main.delivered.pill.adhoc"
                                                           : "main.delivered.pill.team",
                                         mode: mode),
                              kind: vm.lastBuildAdHoc ? .adHoc : .healthy)
            .fixedSize()
        if let version = buildVersion {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.sm) {
                    pill
                    versionStamp(version)
                }
                VStack(spacing: Theme.Space.xxs) {
                    pill
                    versionStamp(version)
                }
            }
        } else {
            pill
        }
    }

    /// The build's version, stamped on the card a beat after the delivery. The
    /// capsule paints the opaque surface first and the teal tint over it, so the
    /// text keeps its contrast wherever the glass card lands.
    private func versionStamp(_ version: String) -> some View {
        CopyText("main.delivered.version_stamp", NSString(string: version))
            .font(Theme.Font.captionStrong())
            .foregroundStyle(Theme.Colors.primaryText)
            .padding(.horizontal, Theme.Space.sm)
            .padding(.vertical, Theme.Space.xxs)
            .background(Capsule().fill(Theme.Colors.surface))
            .overlay(Capsule().fill(Theme.Colors.primary.opacity(0.15)))
            .overlay(Capsule().strokeBorder(Theme.Colors.primary.opacity(0.25), lineWidth: 1))
            .modifier(StampIn(shown: landed, from: 1.3, tilt: -8, delay: 0.25))
            .fixedSize()
    }

}

/// What a carry-over kept and what it could not. The whole card is inert, so this
/// list never carries a control of its own: the fold lives beside the card's
/// buttons, and `showsCarryDetail` is the fold's answer. The list stays folded
/// because one extension can keep dozens of keys and the card would then be
/// taller than the window.
private struct SettingsCarryDetail: View {
    let report: SettingsCarryReport
    /// Whether the list caps its own height and scrolls. False when the card is
    /// already scrolling the list's parent, which keeps one scroll region under
    /// the pointer instead of two.
    var scrolls: Bool = true

    /// How tall the list may get before it scrolls. A browser profile can carry
    /// dozens of keys, and every one of them would otherwise push the buttons under
    /// the card out of the window.
    private static let maxHeight: CGFloat = 96

    @Environment(\.appMode) private var mode

    @ViewBuilder
    var body: some View {
        if scrolls {
            ScrollView {
                rows
            }
            .frame(maxHeight: Self.maxHeight)
        } else {
            rows
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(report.kept, id: \.self) { key in
                Text(verbatim: key)
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.body)
            }
            ForEach(Array(report.dropped.enumerated()), id: \.offset) { _, drop in
                Text(verbatim: copy("main.carry.dropped", mode: mode,
                                    args: [drop.key, reason(for: drop.reason)]))
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.mute)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }

    /// Why the browser's key is not in the extension, in the reader's own terms.
    private func reason(for drop: ExtensionStorageSnapshot.DropReason) -> String {
        switch drop {
        case .unreadableKey:   return copy("main.carry.reason.key", mode: mode)
        case .unreadableValue: return copy("main.carry.reason.value", mode: mode)
        case .notJSON:         return copy("main.carry.reason.json", mode: mode)
        }
    }
}

/// A drop the app refuses: the failed look, with the message that says what to
/// drop instead. Convert stays disabled, since nothing was picked. The error cue
/// is played by the window when the drop is refused, not here, so a second refusal
/// that leaves this card in place still makes its sound.
struct RejectedDropCard: View {
    let rejection: DropRejection
    @State private var pulsed = false

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28))
                .foregroundStyle(Theme.Colors.accentRed)
                .pulseSymbol(pulsed)
            CopyText("drop.rejected.title")
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
            CopyText(rejection.messageKey)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .allowsHitTesting(false)
        .onAppear {
            pulsed = true
        }
    }
}

/// Failed: the folded duck, the step-specific headline, where the run stopped,
/// and the summary. The log, the technical fold and the retry actions sit below
/// the card. The error cue is played by the window when the run fails, not here,
/// so re-creating the card stays silent.
struct FailedCard: View {
    @ObservedObject var vm: ConverterViewModel
    /// Set from the action row's "Show Details" toggle.
    var showingDetails = false
    /// The technical fold, owned by the window so a click on the card's own
    /// picker stands down while the fold is open.
    @Binding var showsTechnicalDetail: Bool

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The red seal slams in once, slightly after the card itself lands.
    @State private var stamped = false
    @State private var copiedError = false

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            // The duck carries the verdict: folded with the brim down for a real
            // failure, standing by the gear when the card is Xcode guidance. The
            // badge keeps the icon the card has always worn.
            ZStack(alignment: .bottomTrailing) {
                DuckStageView(state: Self.stageState(needsXcode: vm.needsXcode),
                              look: .followMode,
                              size: Self.stageSize(needsXcode: vm.needsXcode),
                              prop: Self.stageProp(needsXcode: vm.needsXcode))
                statusBadge
            }
            headline
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
            // Where the run stopped and what it returned, so the card answers
            // "how far did it get" without a trip through the log.
            if let metaText {
                Text(verbatim: metaText)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
            }
            summary
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
                // The plain cause and the next step. The CLI's own line and the full
                // output are one toggle away, and stay in the log behind "Copy Log".
                // The Xcode guidance is the whole fix, so it is never cut short.
                .lineLimit(vm.needsXcode ? nil : 4)
            if !vm.needsXcode, let detail = vm.failureTechnicalDetail {
                technicalDetails(detail)
            }
            if showingDetails {
                LogExcerpt(lines: LogExcerpt.tail(of: vm.logLines),
                           headerSummary: logHeaderSummary,
                           copyErrorText: errorReportText)
                    .frame(maxWidth: .infinity)
            }
        }
        // The seal is the failure verdict. The certificate card is a guide,
        // not a verdict, so it never gets stamped.
        .overlay(alignment: .topTrailing) {
            if !vm.needsXcode {
                Image(systemName: "xmark.seal.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.Colors.accentRed)
                    .rotationEffect(.degrees(Theme.Motion.stampTilt(stamped: stamped, reduceMotion: reduceMotion)))
                    .scaleEffect(stamped || reduceMotion ? 1 : 2.4)
                    .opacity(stamped ? 0.9 : 0)
                    .offset(x: -Theme.Space.md, y: Theme.Space.md)
                    .animation(Theme.Motion.pick(Theme.Motion.durationStamp.delay(0.15), reduceMotion: reduceMotion),
                               value: stamped)
            }
        }
        .onAppear {
            stamped = true
        }
    }

    /// The pose the card shows: the folded duck for a failed run, and the duck
    /// standing by the gear for the Xcode guidance, which is a setup step rather
    /// than a verdict.
    static func stageState(needsXcode: Bool) -> DuckState {
        needsXcode ? .idle : .fail
    }

    /// The prop that comes with the pose: a gear for the guidance, nothing for
    /// the failure, whose own badge sits on the duck's shoulder.
    static func stageProp(needsXcode: Bool) -> DuckProp {
        needsXcode ? .gear : .none
    }

    /// The guidance duck sits a step smaller, so the card's taller text block
    /// still fits the window's minimum height.
    static func stageSize(needsXcode: Bool) -> CGFloat {
        needsXcode ? 52 : 56
    }

    /// The verdict's icon, or the guidance's wrench, in the kit's badge shape: the
    /// opaque surface disc under the tinted ring, so it reads on the glass card in
    /// either appearance.
    private var statusBadge: some View {
        Image(systemName: vm.needsXcode ? "wrench.and.screwdriver.fill" : "exclamationmark")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(vm.needsXcode ? Theme.Colors.accentYellowText : Theme.Colors.accentRed)
            .frame(width: 18, height: 18)
            .background(Circle().fill(Theme.Colors.surface))
            .overlay(Circle().strokeBorder(vm.needsXcode ? Theme.Colors.accentYellowText : Theme.Colors.accentRed,
                                           lineWidth: 1))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var headline: some View {
        if let verdict = vm.compatibility {
            Text(verbatim: verdict.title)
        } else if vm.needsXcode {
            CopyText(vm.xcodeHeadlineKey)
        } else {
            CopyText("main.failed.title")
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let text = vm.failureSummary {
            Text(verbatim: text)
        } else {
            CopyText("main.failed.subtitle")
        }
    }

    /// The step and exit line. Only a real conversion failure carries one: the
    /// certificate card is a setup step, and a compatibility verdict speaks for
    /// itself.
    private var metaText: String? {
        guard !vm.needsXcode, vm.compatibility == nil else { return nil }
        return FailureMeta.text(phase: vm.lastReachedTrackPhase,
                                exitCode: vm.lastFailureExitCode,
                                mode: mode)
    }

    /// The strip above the log: the step and exit when there is one, otherwise
    /// the verdict the card already shows.
    private var logHeaderSummary: String? {
        if let metaText { return metaText }
        guard let summary = vm.failureSummary, !summary.isEmpty else { return nil }
        return summary
    }

    /// What the Copy Error buttons put on the pasteboard: the extension, the
    /// step line, the summary and the technical detail, one per line.
    private var errorReportText: String? {
        FailureMeta.errorReport(name: extensionDisplayName(vm.extInfo, inputPath: vm.options.inputPath),
                                meta: metaText,
                                summary: vm.failureSummary,
                                detail: vm.failureTechnicalDetail)
    }

    /// The folded technical block: the engine's reason, its detail and the stderr
    /// trail, with a button that copies the report text. A fold, not a scroll
    /// view: the card already scrolls its own body when the window is short.
    private func technicalDetails(_ detail: String) -> some View {
        DisclosureGroup(isExpanded: $showsTechnicalDetail) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(spacing: Theme.Space.sm) {
                    Spacer(minLength: 0)
                    Button { copyError() } label: {
                        Label {
                            CopyText(copiedError ? "main.failed.copied_error" : "main.failed.copy_error")
                        } icon: {
                            Image(systemName: copiedError ? "checkmark" : "doc.on.doc")
                        }
                    }
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.primaryText)
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                }
                Text(verbatim: detail)
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        } label: {
            CopyText("main.failed.technical_details")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.body)
        }
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: showsTechnicalDetail)
    }

    private func copyError() {
        guard let text = errorReportText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedError = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copiedError = false
        }
    }
}
