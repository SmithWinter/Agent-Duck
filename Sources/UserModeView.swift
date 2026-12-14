import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// The main window. One layout serves both modes: a header bar, a two-column
/// dashboard (the actions column with the route row, drop card and buttons, and
/// the recent-extensions panel), and a status line. The window's minimum width
/// keeps both columns usable. Only copy, accents and decorations change with the mode.
struct UserModeView: View {
    @ObservedObject var vm: ConverterViewModel
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isTargeted = false
    @State private var copiedLog = false
    /// The failure card's log excerpt, toggled from the action row.
    @State private var showingFailureDetails = false
    /// The failure card's technical detail fold. It lives here so the card's own
    /// picker stands down while the fold is open, the same as the log toggle.
    @State private var showsTechnicalDetail = false
    /// The delivered card's carry-over fold, toggled from the action row.
    @State private var showsCarryDetail = false
    /// What the failure card's report button is doing. Nil until it is pressed.
    @State private var reportSend: ReportSendState?
    /// Where a report that could not be sent was written, so the card can say so.
    @State private var savedReport: URL?
    /// Replay counters for the one-shot motions (see Sources/Features/Animation/Motion.swift).
    @State private var failShake: Double = 0
    @State private var deliveryBump: Double = 0
    @State private var dropSquash: Double = 0
    /// Replay counter for the drop-zone glow pulse: two units while a drag hovers.
    @State private var hoverPulse: Double = 0
    /// The drop the app refused. The card shows why until the next pick.
    @State private var dropRejection: DropRejection?
    /// The ad-hoc guide, opened from the Delivered card.
    @State private var showingAdHocGuide = false

    /// The store-button popup: shown once, the first time Safari reports the
    /// bundled extension off. `seen` persists so it never nags twice.
    @AppStorage("storeButtonPromptSeen") private var storePromptSeen = false
    @State private var showStorePrompt = false

    /// A Chrome Web Store download in flight: its card shows, and nothing else starts.
    @ObservedObject private var storeDownload = WebStoreDownloadState.shared
    /// The Convert from Web Store Link sheet, opened from File or the action row.
    @ObservedObject private var webStoreSheet = WebStoreLinkSheetState.shared
    /// The batch queue. Its panel takes the action column while a batch is on screen.
    @ObservedObject private var queue = ConversionQueue.shared

    /// The drop card grows with the window's height from its phase minimum, up to this cap.
    private static let dropCardMaxHeight: CGFloat = 520
    /// The route row agent mode puts above the card. It is decoration, but it still
    /// costs height, and that height has to come out of the card's floor rather than
    /// out of the buttons under it.
    private static let routeRowHeight: CGFloat = 26

    var body: some View {
        ZStack {
            AmbientBackground()
            if mode == .agent {
                AgentGridTexture()
            }

            VStack(spacing: 0) {
                header
                HStack(alignment: .top, spacing: Theme.Space.lg) {
                    actionColumn()
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    RecentConversions(vm: vm, history: vm.history)
                        // Wide enough that a row's name survives next to the
                        // origin chip and status mark instead of truncating hard.
                        .frame(width: 360)
                        .frame(maxHeight: .infinity)
                }
                .padding(Theme.Space.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                MainStatusBar(vm: vm)
            }
        }
        .frame(minWidth: 800, minHeight: 600)
        .onAppear {
            // Offer the store button once. Heartbeat state is synchronous, so
            // this can't race the launch hook.
            if !storePromptSeen, !StoreButton.isEnabled, vm.phase == .idle {
                showStorePrompt = true
            }
        }
        // Web addresses are accepted so a store link starts its install, and any
        // other address gets a refusal. See `handleDroppedWebURL`.
        .onDrop(of: [.fileURL, .url],
                isTargeted: $isTargeted.animation(Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion,
                                                                    reduced: nil)),
                perform: handleDrop)
        .background(WebStorePasteCatcher(onPaste: handlePaste))
        // Edit → Paste reaches the window when no text field has focus. It follows the same rules as ⌘V.
        .onPasteCommand(of: [.plainText]) { _ in handlePasteCommand() }
        // Phase swaps (idle → ready → done/failed) land with a spring overshoot
        // so a picked or delivered card feels physical, not just faded in.
        .animation(Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion), value: vm.phase)
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: vm.options.inputPath)
        // Each phase change replays its motion once. The first value is skipped,
        // so opening the window never plays a finished state's motion again.
        .onReceive(vm.$phase.dropFirst()) { phase in
            copiedLog = false
            showingFailureDetails = false
            showsTechnicalDetail = false
            showsCarryDetail = false
            // A run of the user's own takes the column back: a batch that is already
            // over steps aside, so its results never hide the run just started. The
            // queue's own runs are skipped, since the panel is how they show.
            if phase == .checking, !queue.isRunning { queue.dismiss() }
            // Read on every transition, so a cancel choice applies to the one failure it ends.
            let cancelledByUser = SigningAlertChoice.takeCancelled()
            // The error cue and the shake belong to a failure the user must act on.
            // The Xcode card is an expected setup step, and a Cancel the user picked
            // is their own choice, so neither gets them. The cue is played here, on
            // the transition, so re-creating the card never repeats it.
            if phase == .failed, !vm.needsXcode, !cancelledByUser {
                SoundPlayer.play(.error)
                // Reduce Motion replays the counter without a transaction: the
                // shake modifier is still, so there is nothing to animate.
                withAnimation(Theme.Motion.pick(.linear(duration: 0.45), reduceMotion: reduceMotion,
                                                reduced: nil)) { failShake += 1 }
            }
            if phase == .done {
                withAnimation(Theme.Motion.pick(.linear(duration: 0.6).delay(0.35),
                                                reduceMotion: reduceMotion, reduced: nil)) {
                    deliveryBump += 1
                }
            }
            announce(phase)
            // A conversion started (drop, store install): the popup would sit
            // over the converting card, so it steps aside. Not marked seen —
            // it may offer again next launch.
            if phase != .idle { showStorePrompt = false }
        }
        // A pick replaces a refused drop; the card then shows the picked item.
        .onChange(of: vm.options.inputPath) { path in
            if !path.isEmpty { dropRejection = nil }
        }
        .sheet(isPresented: $showingAdHocGuide) {
            AdHocGuideSheet(dismissKey: "adhoc.guide.done") { showingAdHocGuide = false }
        }
        // The heartbeat arrived (user flipped the switch in Safari): the
        // popup's job is done, close it under them.
        .onReceive(vm.$storeButtonEnabled.dropFirst()) { enabled in
            if enabled == true { showStorePrompt = false }
        }
        .sheet(isPresented: $showStorePrompt) {
            StoreButtonPromptSheet {
                storePromptSeen = true
                showStorePrompt = false
            }
        }
        // Each sheet hands its accepted install to `startAcceptedInstall` once it has
        // closed, so the official-version question never competes with it for the window.
        .sheet(isPresented: $webStoreSheet.isPresented, onDismiss: startAcceptedInstall) {
            WebStoreLinkSheet(vm: vm, onAccept: webStoreSheet.accept) {
                webStoreSheet.isPresented = false
            }
        }
        .sheet(item: $webStoreSheet.confirming, onDismiss: startAcceptedInstall) { id in
            WebStoreInstallConfirmSheet(id: id) {
                webStoreSheet.accept(WebStoreLink(id: id, nameHint: nil))
            } onCancel: {
                webStoreSheet.confirming = nil
            }
        }
        .alert(storeNotice?.title ?? "", isPresented: storeNoticeShown) {
            Button(copy("webstore.notice.ok", mode: mode)) { storeDownload.notice = nil }
        } message: {
            Text(verbatim: storeNotice?.message ?? "")
        }
    }

    /// The download notice the alert shows. Setting nil from the alert's button dismisses it.
    private var storeNotice: WebStoreNotice? { storeDownload.notice }

    /// SwiftUI sets this binding to false when it dismisses the alert itself, during its own
    /// update. The write only happens while a notice is still set, so that update never
    /// publishes a change it did not cause.
    private var storeNoticeShown: Binding<Bool> {
        Binding(get: { storeDownload.notice != nil },
                set: { shown in
                    guard !shown, storeDownload.notice != nil else { return }
                    storeDownload.notice = nil
                })
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: Theme.Space.md) {
                BrandMark(size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    CopyText("main.title")
                        .font(Theme.Font.headingLG())
                        .foregroundStyle(Theme.Colors.ink)
                    CopyText("main.subtitle")
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.mute)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Theme.Space.md)
                Button { SettingsWindowController.show(vm: vm) } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14, weight: .medium))
                }
                .buttonStyle(.raycastGhost)
                .help(copy("main.settings.help", mode: mode))
                .accessibilityLabel(copy("main.settings.help", mode: mode))
            }
            .padding(.horizontal, Theme.Space.lg)
            .padding(.vertical, Theme.Space.md)
            Divider()
        }
    }

    /// The left column: route row, then the batch (a card per extension while it runs,
    /// the row panel once it is over), or the drop card, actions and the import shortcut.
    private func actionColumn() -> some View {
        VStack(spacing: Theme.Space.lg) {
            if mode == .agent {
                RouteRow(progress: routeProgress, crateVisible: routeCrateVisible, bump: deliveryBump)
            }
            if showsQueuePanel {
                if queue.showsWorkspaceGrid {
                    WorkspaceGrid(queue: queue, vm: vm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                } else {
                    ConversionQueueView(queue: queue, vm: vm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                }
            } else {
                dropCard
                ctaBlock
                if vm.phase == .idle {
                    sourceRow
                }
            }
        }
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: showsQueuePanel)
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: queue.showsWorkspaceGrid)
    }

    /// Whether the batch surface takes the column. The rule itself lives on the
    /// queue, next to the running flag and the finish contract it leans on, so it is
    /// testable without a window.
    private var showsQueuePanel: Bool {
        ConversionQueue.panelTakesColumn(isPanelVisible: queue.isPanelVisible,
                                         isRunning: queue.isRunning,
                                         phase: vm.phase,
                                         inputPicked: !vm.options.inputPath.isEmpty,
                                         storeDownloading: storeDownload.isDownloading)
    }

    /// The two ways in besides dropping: the browsers' extensions and a store link.
    /// They share one row, so the column still fits the 600 pt minimum height. Delivered
    /// and Failed leave them out, because their own buttons take that space.
    private var sourceRow: some View {
        HStack(spacing: Theme.Space.md) {
            if ChromeImport.hasBrowsers {
                Button { ChromeImport.shared.isPresented = true } label: {
                    CopyText("main.import.button")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.raycastTertiary)
                .disabled(!vm.canPickInput)
            }
            Button { webStoreSheet.isPresented = true } label: {
                CopyText("main.webstore.button")
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.raycastTertiary)
            .disabled(!vm.canPickInput)
        }
    }

    /// Where the crate is on the route: the phase's share of the run. A failed
    /// run leaves the crate where it stopped.
    private var routeProgress: Double {
        if vm.phase == .failed { return vm.lastReachedTrackPhase?.fraction ?? 0 }
        return vm.phase.fraction
    }

    private var routeCrateVisible: Bool {
        switch vm.phase {
        case .failed: return vm.lastReachedTrackPhase != nil
        default:      return ConvertPhase.track.contains(vm.phase) || vm.phase.isFinishing
        }
    }

    // MARK: - Drop card

    /// Each state gets the height its content needs. Animated by the phase
    /// spring on the outer stack.
    private var dropCardHeight: CGFloat {
        switch vm.phase {
        case .done:          return vm.lastBuildAdHoc ? 300 : 230
        case .idle, .failed: return 230
        default:             return 300
        }
    }

    /// The floor the card may not be drawn below. Agent mode spends the route row's
    /// height above the card and the gap under it, so the card gives that back: at
    /// the window's 600 pt minimum the column has 472 pt, and reserving 124 pt for
    /// the delivered button stack plus one gap leaves 332 pt for card and row
    /// together in either mode.
    private var dropCardFloor: CGFloat {
        guard mode == .agent else { return dropCardHeight }
        return dropCardHeight - Self.routeRowHeight - Theme.Space.lg
    }

    /// Whether the card body can outgrow the height its state asks for. The failed
    /// card shows a log excerpt, which scrolls instead of pushing the buttons below
    /// the fold. The delivered card is not here: it pins its own head and scrolls
    /// only its tail, so a second scroll view around it would nest two.
    private var cardBodyScrolls: Bool {
        vm.phase == .failed
    }

    private var dropCard: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
        // Glass is applied to the sized frame (not a ZStack sibling), so the
        // pane and its border can never disagree with the card's real bounds.
        return ZStack {
            // The whole card is the picker's button, sitting behind the content so
            // the banner's own buttons in the ready card still get their clicks.
            // Delivered has no such button: its result stays until one of its own buttons acts.
            if cardPicks {
                Button { reselect() } label: {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(shape)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copy(vm.options.inputPath.isEmpty ? "main.drop.idle.title" : "main.browse.button",
                                         mode: mode))
            }
            cardBody
                .padding(Theme.Space.xl)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: dropCardFloor, maxHeight: Self.dropCardMaxHeight)
        .liquidGlass(radius: Theme.Radius.xl)
        // The tint and border only paint: they must never take a click meant for the card.
        .background(shape.fill(Theme.Colors.primary.opacity(dropHover ? 0.08 : 0)).allowsHitTesting(false))
        // The failure red is the run's verdict; the optional certificate card
        // is guidance and stays out of it. A refused drop still gets the tint.
        .overlay(shape.fill(Theme.Colors.accentRed.opacity((vm.phase == .failed && !vm.needsXcode) || dropRejection != nil ? 0.08 : 0))
            .allowsHitTesting(false))
        .overlay(
            shape.strokeBorder(
                dropHover ? Theme.Colors.primary : Theme.Colors.hairlineStrong,
                style: StrokeStyle(lineWidth: dropHover ? 2 : 1,
                                   dash: vm.options.inputPath.isEmpty ? [6, 5] : []))
                .allowsHitTesting(false)
        )
        .shadow(color: Theme.Colors.primary.opacity(dropHover ? 0.25 : 0), radius: 12)
        .scaleEffect(dropHover && !reduceMotion ? 1.02 : 1)
        // While a drag hovers, the card breathes twice and then rests: the glow
        // is felt without an idle animation loop.
        .modifier(Pulse(phase: hoverPulse, amount: 0.02))
        .animation(Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion, reduced: Theme.Motion.fade),
                   value: dropHover)
        .animation(Theme.Motion.pick(Theme.Motion.durationStandard, reduceMotion: reduceMotion),
                   value: vm.phase == .failed)
        .onChange(of: dropHover) { on in
            guard on, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.55)) { hoverPulse += 2 }
        }
        // A failed run shakes the card once, so the failure is felt as well as read.
        .modifier(Shake(phase: failShake))
    }

    /// Whether the window may take a new input: a drop, a pick or a store link. A run owns
    /// the card while it works. Delivered still takes a drop, which replaces its result.
    private var canReselect: Bool {
        (vm.phase == .idle || vm.phase == .done || vm.phase == .failed) && vm.canPickInput
    }

    /// Whether a click on the card reopens the picker. Only at rest, and not on Delivered,
    /// where a click must not throw away the result. A failure whose log or technical
    /// fold is open is not at rest either: those folds hold clickable and selectable
    /// content, and a near-miss beside them must not open the picker.
    private var cardPicks: Bool {
        if vm.phase == .failed, showingFailureDetails || showsTechnicalDetail { return false }
        return (vm.phase == .idle || vm.phase == .failed) && vm.canPickInput
    }

    /// The drop highlight. A drag over a card that is busy is refused, so it gets no highlight.
    private var dropHover: Bool {
        isTargeted && canReselect
    }

    /// The card's inside. A state that cannot grow draws straight, so no inert
    /// scroll view sits under a card at rest; one that can wraps its content and
    /// scrolls when the window leaves it too little room.
    @ViewBuilder
    private var cardBody: some View {
        if cardBodyScrolls {
            // The content stays centred while it fits — the card has always centred
            // it — and scrolls itself once the window leaves it less room than it
            // needs, instead of growing over the buttons.
            ViewThatFits(in: .vertical) {
                cardContent
                ScrollView { cardContent }
            }
        } else {
            cardContent
        }
    }

    @ViewBuilder
    private var cardContent: some View {
        if storeDownload.isDownloading {
            WebStoreDownloadCard()
        } else if let dropRejection, vm.phase == .idle {
            RejectedDropCard(rejection: dropRejection)
        } else {
            switch vm.phase {
            case .idle where vm.options.inputPath.isEmpty:
                EmptyDropCard(isTargeted: dropHover, drop: dropSquash)
            case .failed:
                FailedCard(vm: vm, showingDetails: showingFailureDetails,
                           showsTechnicalDetail: $showsTechnicalDetail)
            case .done:
                DeliveredCard(vm: vm, showsCarryDetail: $showsCarryDetail)
            case .idle:
                ReadyCard(vm: vm)
            default:
                ConvertingCard(vm: vm)
            }
        }
    }

    // MARK: - Actions

    @ViewBuilder
    private var ctaBlock: some View {
        switch vm.phase {
        // Nothing to retry and nothing to set up: the extension itself is the
        // problem, so the way forward is a different one.
        case .idle where vm.compatibility != nil, .failed where vm.compatibility != nil:
            Button {
                vm.resetUserFlow()
                vm.pickInput(allowBatch: true)
            } label: {
                CopyText("main.pick_another.button")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .keyboardShortcut(.defaultAction)

        case .idle:
            HStack(spacing: Theme.Space.md) {
                Button { vm.userConvertWithOfficialCheck() } label: {
                    CopyText("main.convert.cta")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
                .disabled(vm.inspecting || vm.options.inputPath.isEmpty)

                Button { vm.pickInput(allowBatch: true) } label: {
                    CopyText("main.browse.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .disabled(!vm.canPickInput)
            }

        case .done:
            // Safari keeps a converted extension off until it is switched on there, so
            // Safari Settings is the only way forward. An ad-hoc build needs the
            // developer switch first, so its guide leads and Safari Settings follows.
            VStack(spacing: Theme.Space.sm) {
                HStack(spacing: Theme.Space.md) {
                    if vm.lastBuildAdHoc {
                        ctaButton("main.delivered.guide") { showingAdHocGuide = true }
                            .buttonStyle(.primary)
                            .keyboardShortcut(.defaultAction)
                        ctaButton("store.prompt.action.open_safari") { revealSafariSettings() }
                            .buttonStyle(.secondary)
                    } else {
                        ctaButton("store.prompt.action.open_safari") { revealSafariSettings() }
                            .buttonStyle(.primary)
                            .keyboardShortcut(.defaultAction)
                    }
                }
                ctaButton("main.delivered.convert_another", fills: false) { vm.resetUserFlow() }
                    .buttonStyle(.raycastTertiary)
                if let carry = vm.settingsCarryReport, !carry.isEmpty {
                    Button { showsCarryDetail.toggle() } label: {
                        CopyText(showsCarryDetail ? "main.carry.hide" : "main.carry.title", carry.kept.count)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.raycastTertiary)
                }
            }

        case .failed where vm.needsXcode:
            // The certificate card: Xcode is optional for converting, so the
            // primary action matches the actual problem rather than falling back
            // to a bare Try Again, and "installed but still blocked" isn't a dead
            // end either.
            xcodeGateActions

        case .failed:
            VStack(spacing: Theme.Space.sm) {
                Button { vm.retry() } label: {
                    CopyText(retryLabelKey)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)

                // Outside the row below, which needs a log to show anything: a run
                // that failed before it wrote a line is exactly the one worth
                // reporting, so the report has to stay reachable without one.
                reportAction

                if !vm.logLines.isEmpty {
                    HStack(spacing: Theme.Space.md) {
                        Button { showingFailureDetails.toggle() } label: {
                            CopyText(showingFailureDetails ? "main.failed.details.hide" : "main.failed.details.show")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.secondary)

                        Button {
                            vm.copyLog()
                            copiedLog = true
                        } label: {
                            CopyText(copiedLog ? "main.failed.copied" : "main.failed.copy_log")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.secondary)
                    }
                }
            }
            // A new attempt is a new failure, so the card starts from the button
            // again instead of showing the last report's outcome.
            .onChange(of: vm.phase) { _ in
                reportSend = nil
                savedReport = nil
            }

        default:
            // Converting: cancel is the only action, and it is held while the
            // last stretch of the run is still landing.
            Button { vm.cancelKeepingSelection() } label: {
                CopyText("main.converting.cancel")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.secondary)
            .disabled(vm.phase.isFinishing)
        }
    }

    /// The Try Again label names what the button will do for this failure.
    private var retryLabelKey: String {
        switch vm.retryAction {
        case .chooseFile: return "main.failed.retry.choose"
        case .reconvert: return "main.failed.retry.reconvert"
        case .storeDownload, .rerun: return "main.failed.retry"
        }
    }

    /// The report action on the failure card.
    ///
    /// One press sends the report and the card says what happened, so the user
    /// never has to leave the app or type anything. A send that does not go through
    /// writes the report to disk and the card says where, so the report is never
    /// lost to a dead endpoint.
    @ViewBuilder
    private var reportAction: some View {
        if ReportEndpoint.isConfigured {
            VStack(spacing: Theme.Space.xs) {
                Button { sendReport() } label: {
                    CopyText(reportButtonKey)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .disabled(reportSend == .sending || reportSend == .sent)

                if reportSend == .failed {
                    Text(verbatim: savedReport.map { copy("report.send.failed_saved", mode: mode, args: [$0.path]) }
                         ?? copy("report.send.failed", mode: mode))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.accentRedText)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        } else {
            Button {
                FeedbackSheetState.shared.present(title: vm.failureSummary)
            } label: {
                CopyText("main.failed.report")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.secondary)
        }
    }

    /// The button's own label: what it will do, then what it did.
    private var reportButtonKey: String {
        switch reportSend {
        case .sending: return "report.send.sending"
        case .sent: return "report.send.sent"
        case .failed, .none: return "report.send.button"
        }
    }

    /// Sends the report the card is about. The title is the failure summary, which
    /// is what the form's title field would have been pre-filled with; the body is
    /// left empty because the user was not asked to write one. A failure with no
    /// summary falls back to the form's own default title.
    private func sendReport() {
        guard reportSend != .sending else { return }
        reportSend = .sending
        savedReport = nil
        let title = vm.failureSummary ?? copy("stats.report.title", mode: mode)
        let entries = ConversionStatsStore.application.read()
        Task {
            let outcome = await ReportUploader.upload(title: title,
                                                      whatHappened: "",
                                                      entries: entries)
            switch outcome {
            case .sent:
                reportSend = .sent
            case .failed:
                reportSend = .failed
                // The report is not lost to a dead endpoint: it goes to disk and
                // the card says where — carrying the same fields the post would.
                if case .saved(let url) = ReportStore.write(ReportStore.text(title: title,
                                                                            whatHappened: "",
                                                                            entries: entries,
                                                                            report: DiagnosticsExport.report(DiagnosticsExport.liveInput()))) {
                    savedReport = url
                }
            case .notConfigured:
                // The endpoint went away between the check and the press, so the
                // form is the only path left.
                reportSend = nil
                FeedbackSheetState.shared.present(title: vm.failureSummary)
            }
        }
    }

    @ViewBuilder
    private var xcodeGateActions: some View {
        VStack(spacing: Theme.Space.sm) {
            switch vm.xcodeStatus {
            case .notSelected:
                Button {
                    Feedback.haptic(.generic)
                    vm.fixXcodeSelection()
                } label: {
                    fixLabel("main.xcode.point.button", busy: "main.xcode.point.busy")
                }
                .buttonStyle(.primary)
                .disabled(vm.xcodeFixing)
                Button { vm.openXcodeInstall() } label: {
                    CopyText("main.xcode.install_other.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .disabled(vm.xcodeFixing)

            case let .setupIncomplete(dev):
                Button {
                    Feedback.haptic(.generic)
                    vm.finishXcodeSetup()
                } label: {
                    fixLabel("main.xcode.finish.button", busy: "main.xcode.finish.busy")
                }
                .buttonStyle(.primary)
                .disabled(vm.xcodeFixing)
                Button { openXcode(developerDir: dev) } label: {
                    CopyText("main.xcode.open.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .disabled(vm.xcodeFixing)

            case .installIncomplete:
                // Nothing xcodebuild can do puts a missing packager back, so
                // the only action offered here is the one that can.
                Button {
                    Feedback.haptic(.generic)
                    vm.openXcodeInstall()
                } label: {
                    CopyText("main.xcode.reinstall.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                Button { vm.recheckXcode() } label: {
                    CopyText("main.xcode.recheck.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)

            case .tooOld:
                // Xcode is installed but too old; user needs to update it.
                Button {
                    Feedback.haptic(.generic)
                    vm.openXcodeInstall()
                } label: {
                    CopyText("main.xcode.update.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                // The App Store only carries the released Xcode; Apple's
                // developer downloads also list builds for newer macOS lines.
                Button { vm.openXcodeDeveloperDownloads() } label: {
                    CopyText("main.xcode.developer_downloads.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                Button { vm.recheckXcode() } label: {
                    CopyText("main.xcode.recheck.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)

            default:
                Button {
                    Feedback.haptic(.generic)
                    vm.openXcodeInstall()
                } label: {
                    CopyText("main.xcode.install.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                // The App Store is a dead end on a prerelease macOS: it only
                // offers the released Xcode, which won't launch there. Apple's
                // developer downloads carry the matching beta.
                Button { vm.openXcodeDeveloperDownloads() } label: {
                    CopyText("main.xcode.developer_downloads.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                Button { vm.recheckXcode() } label: {
                    CopyText("main.xcode.installed.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
            }
        }
    }

    // MARK: - Helpers

    /// Tapping the card at rest reopens the picker to switch extensions. The card
    /// only takes the click when no attempt owns it, so there is nothing to cancel.
    private func reselect() {
        dropRejection = nil
        vm.resetUserFlow()
        vm.pickInput(allowBatch: true)
    }

    /// A button in the action block. `fills` stretches the label across the row,
    /// which the primary and secondary styles need to look like full-width buttons.
    private func ctaButton(_ key: String, fills: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CopyText(key)
                .frame(maxWidth: fills ? .infinity : nil)
        }
    }

    /// Opens the Safari extension settings for the converted app, or Safari itself.
    private func revealSafariSettings() {
        Feedback.haptic(.generic)
        SafariSettings.open(hostAppAt: vm.installedAppPath)
    }

    /// VoiceOver hears three moments of a run: its start, the build step (the slow
    /// one, where the wait happens), and how it ended. Per-step noise stays silent.
    /// Batch items are skipped, because the queue announces the batch itself.
    private func announce(_ phase: ConvertPhase) {
        guard !ConversionQueue.shared.isRunning else { return }
        switch phase {
        case .checking:
            Announcer.say(copy("main.converting.title", mode: mode))
        case .building:
            Announcer.say(copy("progress.phase.building.title", mode: mode))
        case .done:
            Announcer.say(copy("main.delivered.title", mode: mode))
        case .failed:
            // The certificate card is guidance, not a verdict: VoiceOver reads
            // the card's own headline instead of announcing a failed conversion.
            let titleKey = vm.needsXcode ? vm.xcodeHeadlineKey : "main.failed.title"
            Announcer.say([copy(titleKey, mode: mode), vm.failureSummary]
                .compactMap { $0 }
                .joined(separator: ". "))
        default:
            break
        }
    }

    /// Label for a one-click Xcode fix. `-runFirstLaunch` installs packages and
    /// can run for minutes, so the button has to keep saying something while it
    /// works instead of looking dead.
    @ViewBuilder
    private func fixLabel(_ title: String, busy: String) -> some View {
        HStack(spacing: Theme.Space.sm) {
            if vm.xcodeFixing {
                ProgressView().controlSize(.small)
                CopyText(busy)
            } else {
                Image(systemName: "wrench.and.screwdriver")
                CopyText(title)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func openXcode(developerDir: String) {
        let app = URL(fileURLWithPath: developerDir)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        NSWorkspace.shared.open(app)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard canReselect else { return false }
        guard !providers.isEmpty else { return false }
        withAnimation(Theme.Motion.pick(.linear(duration: 0.3), reduceMotion: reduceMotion,
                                        reduced: nil)) { dropSquash += 1 }
        if providers.count > 1 {
            BatchConvert.loadURLs(from: providers) { urls in
                startBatch(urls)
            }
            return true
        }
        _ = providers[0].loadObject(ofClass: URL.self) { url, _ in
            DispatchQueue.main.async { acceptSingleDrop(url) }
        }
        return true
    }

    /// One dropped item: checked off the main thread, then picked, or refused on
    /// the card with the reason. A refused drop never reaches the conversion flow.
    private func acceptSingleDrop(_ url: URL?) {
        guard let url else {
            refuseDrop(.unreadable)
            return
        }
        guard url.isFileURL else {
            handleDroppedWebURL(url)
            return
        }
        Task {
            // Reading a .zip/.crx extracts it, which blocks the thread it waits on:
            // wait on a thread of its own instead of a cooperative-pool thread.
            let verdict: DropRejection?
            do {
                verdict = try await ProcessSupervisor.offPool { DropRejection.check(url) }
            } catch {
                return
            }
            guard canReselect else { return }
            if let rejection = verdict {
                refuseDrop(rejection)
                return
            }
            dropRejection = nil
            vm.resetUserFlow()
            vm.selectInput(path: url.path)
            // The drop was accepted: one soft reveal cue, like the delivered chime.
            SoundPlayer.play(.reveal)
        }
    }

    /// Several items: each becomes a queue row. A refused item shows as a failed row
    /// with its reason, so nothing in the drop disappears silently. The flow on
    /// screen is reset only once the queue accepts the batch (inside `accept`), so a
    /// refused batch never clears the card that is showing.
    private func startBatch(_ urls: [URL]) {
        guard canReselect else { return }
        dropRejection = nil
        let messages = Dictionary(uniqueKeysWithValues: DropRejection.allCases.map { ($0, copy($0.messageKey, mode: mode)) })
        Task {
            _ = await BatchConvert.accept(urls, vm: vm, messages: messages)
        }
    }

    /// The one place a dropped web address is routed. A Chrome Web Store link starts
    /// its install in this window. Any other address, or a store link without a valid
    /// id, is refused. A busy app takes nothing, as it does for any other drop.
    private func handleDroppedWebURL(_ url: URL) {
        guard WebStoreLinkInstall.canStart(vm) else { return }
        switch WebStoreLink.parse(url.absoluteString) {
        case let .success(link):
            WebStoreLinkInstall.start(extensionId: link.id, name: link.nameHint, vm: vm)
        case let .failure(error):
            refuseDrop(error == .invalid ? .invalidStoreLink : .webAddress)
        }
    }

    /// ⌘V in the main window, with no text field focused. The rules are in
    /// `WebStorePaste`: a Web Store link starts its install, a bare id asks first, and a
    /// store link with a bad id is refused without touching the picked input. Any other
    /// text is not ours, so it returns false and the paste goes on as usual.
    private func handlePaste(_ text: String) -> Bool {
        switch WebStorePaste.decide(text) {
        case let .install(link):
            // A taken paste is consumed even when busy, so Edit → Paste can't repeat it.
            if !WebStoreLinkInstall.start(extensionId: link.id, name: link.nameHint, vm: vm) {
                Announcer.say(T("webstore.error.busy"))
            }
            return true
        case let .confirm(id):
            guard WebStoreLinkInstall.canStart(vm) else {
                Announcer.say(T("webstore.error.busy"))
                return true
            }
            webStoreSheet.confirming = id
            return true
        case .refuseInvalidLink:
            refuseDrop(.invalidStoreLink)
            return true
        case .ignore:
            return false
        }
    }

    /// Edit → Paste with no text field focused. The same rules as ⌘V, applied only when the
    /// main window itself is the target: no sheet is open on it, and it is not a sheet.
    private func handlePasteCommand() {
        guard let window = NSApp.keyWindow, window.sheetParent == nil, window.attachedSheet == nil,
              let text = NSPasteboard.general.string(forType: .string) else { return }
        _ = handlePaste(text)
    }

    /// Starts the install a sheet accepted. It runs once that sheet has closed, so the
    /// official-version question never competes with it for the window.
    private func startAcceptedInstall() {
        guard let link = webStoreSheet.takeAccepted() else { return }
        if !WebStoreLinkInstall.start(extensionId: link.id, name: link.nameHint, vm: vm) {
            Announcer.say(T("webstore.error.busy"))
        }
    }

    /// Refuses a drop or a paste. With nothing picked and the window idle, the card shows
    /// the reason. Otherwise the picked input and any run keep the card, and the refusal is
    /// only spoken. Every refusal plays the error cue and shakes the card.
    private func refuseDrop(_ rejection: DropRejection) {
        if vm.phase == .idle, vm.options.inputPath.isEmpty {
            dropRejection = rejection
        }
        SoundPlayer.play(.error)
        withAnimation(Theme.Motion.pick(.linear(duration: 0.45), reduceMotion: reduceMotion,
                                        reduced: nil)) { failShake += 1 }
        Announcer.say([copy("drop.rejected.title", mode: mode), copy(rejection.messageKey, mode: mode)]
            .joined(separator: ". "))
    }
}

/// The recent-extensions panel in the right column. It fills the height it is
/// given and lists every record, scrolling, with the native Safari extension
/// hosts as a labelled group under them. Two chips count the extensions that
/// are healthy and the ones that need attention, and a search field plus a
/// "needs attention" filter narrow the list. A record needs attention when
/// the health monitor flagged it or its build fell back to ad-hoc signing.
/// The header's refresh button re-scans the extensions on disk.
struct RecentConversions: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject var history: ConversionHistory
    @ObservedObject private var healthMonitor = ExtensionHealthMonitor.shared
    /// The re-sign runs. The list hands its dossier's re-sign to the same owner the
    /// Settings rows and the bulk runs use, so the no-race rule has one definition.
    @ObservedObject private var bulk = BulkActions.shared
    /// The dossier the menu bar or a menu command asked to open. The sheet lives
    /// here, so the request is taken here.
    @ObservedObject private var detailRequest = DetailSheetRequest.shared
    /// Whether setup is finished, which the first-run checklist paints as its
    /// first step's state.
    @ObservedObject private var setup = SetupFlow.shared
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The record whose dossier is open, by id: looked up again on every pass, so a
    /// rebuild or a re-sign behind the sheet shows the extension as it is now.
    @State private var selectedID: ConversionRecord.ID?
    /// The row the pointer is over. Both kinds of row share it, so a record row
    /// and a native host row lift the same way.
    @State private var hovered: HoveredRow?
    /// The record waiting on the remove confirmation, by id, for the same reason.
    @State private var pendingRemovalID: ConversionRecord.ID?
    /// Origin groups the user collapsed in this list. The group header is the
    /// fold control, same as in Settings.
    @State private var collapsedOrigins: Set<ExtensionOrigin> = []
    /// The panel's search text.
    @State private var query = ""
    /// Whether the list keeps only the extensions that need attention.
    @State private var onlyProblems = false
    /// Which origin group the native hosts below the records are narrowed to.
    @State private var originFilter: ExtensionListFilter.OriginFilter = .all
    /// The first-run checklist's duck: its pose, the wave it gives on appearing, and
    /// whether the hop for a finished setup has already played.
    @State private var duckPose: DuckState = FirstRunDuck.rest
    @State private var waveAngle: Double = 0
    @State private var hasCelebrated = false
    /// Where the first-run checklist's stagger starts; set once on appear.
    @State private var checklistShown = false

    /// A row in this list, by the id its kind uses: a record carries a UUID, a
    /// native host a bundle identifier. One hover state covers both, so the two
    /// row kinds lift the same way.
    private enum HoveredRow: Hashable {
        case record(UUID)
        case native(String)
    }

    var body: some View {
        RaycastCard(radius: Theme.Radius.xl, padding: Theme.Space.lg, glass: true) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                header
                // Above the first-run branch on purpose: a removal that leaves the
                // app on disk can empty the list, and the warning must survive that.
                if !history.visibleUntrashedApps.isEmpty {
                    TrashFailureBanner(apps: history.visibleUntrashedApps,
                                       retry: { history.retryTrash(); return history.visibleUntrashedApps },
                                       dismiss: { history.dismissUntrashedAlerts() })
                        .transition(trashBannerTransition)
                }
                if showsFirstRunChecklist {
                    firstRunChecklist
                } else {
                    summary
                    searchRow
                    if filtered.isEmpty && filteredNative.isEmpty && vm.nativeExtensionsLoaded {
                        // The sentence names what emptied the list, so a filter that
                        // matched no row never claims nothing needs attention. It also
                        // waits for the native scan: an unloaded list is empty because
                        // nothing has been read yet, not because a group was narrowed.
                        Text(verbatim: emptyListCopy)
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(originSections) { section in
                                    sectionHeader(origin: section.origin, count: section.count)
                                    Group {
                                        if !collapsedOrigins.contains(section.origin) {
                                            ForEach(Array(section.records.enumerated()), id: \.element.id) { index, rec in
                                                row(rec).transition(Theme.Motion.rowEntrance(
                                                    base: rowTransition, index: index, reduceMotion: reduceMotion))
                                            }
                                            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                                                       value: section.records.map(\.id))
                                            ForEach(Array(section.nativeEntries.enumerated()), id: \.element.id) { index, entry in
                                                nativeRow(entry).transition(Theme.Motion.rowEntrance(
                                                    base: rowTransition, index: index, reduceMotion: reduceMotion))
                                            }
                                            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                                                       value: section.nativeEntries.map(\.id))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                       value: history.visibleUntrashedApps.map(\.id))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A row clicked in the menu bar's Recent Conversions submenu opens its
        // dossier here; the window may only be created by that click, so the
        // request is also taken on appear.
        .onAppear { adoptDetailRequest() }
        .onChange(of: detailRequest.recordID) { _ in adoptDetailRequest() }
        .sheet(isPresented: Binding(get: { selectedRecord != nil },
                                    set: { if !$0 { selectedID = nil } })) {
            if let rec = selectedRecord {
                ExtensionDetailSheet(record: rec, isBusy: !bulk.canResignOne,
                                     resignProgress: bulk.resigningGenerations[rec.id] != nil
                                         ? bulk.resignProgress : nil,
                                     resign: { bulk.resignOne(rec) },
                                     remove: { pendingRemovalID = rec.id },
                                     close: { selectedID = nil })
            }
        }
        .background(Color.clear.sheet(isPresented: Binding(get: { pendingRemovalRecord != nil },
                                                          set: { if !$0 { pendingRemovalID = nil } })) {
            if let rec = pendingRemovalRecord {
                UninstallConfirmSheet(name: rec.name,
                                      cancel: { pendingRemovalID = nil },
                                      remove: {
                                          pendingRemovalID = nil
                                          history.remove(rec)
                                      })
            }
        })
    }

    /// Whether the panel shows the first-run checklist. The rule lives on the model,
    /// so it is pinned without a window.
    private var showsFirstRunChecklist: Bool {
        ConverterViewModel.showsFirstRunChecklist(records: history.records,
                                                  nativeExtensions: vm.nativeExtensions,
                                                  nativeLoaded: vm.nativeExtensionsLoaded,
                                                  removalPending: history.pendingRemoval != nil)
    }

    /// The record whose dossier is open. Looked up each time, so the sheet shows the
    /// latest state after a rebuild and goes blank if the record is removed.
    private var selectedRecord: ConversionRecord? {
        history.record(id: selectedID)
    }

    /// The record waiting on the remove confirmation, by id for the same reason.
    private var pendingRemovalRecord: ConversionRecord? {
        history.record(id: pendingRemovalID)
    }

    /// Opens the dossier a menu or shortcut asked for, then clears the request so
    /// it fires once. A record the history no longer holds opens nothing — the
    /// request is cleared anyway, or the panel would retry on every redraw.
    private func adoptDetailRequest() {
        guard let id = detailRequest.recordID else { return }
        detailRequest.clear()
        guard history.record(id: id) != nil else { return }
        selectedID = id
    }

    private var header: some View {
        HStack(spacing: Theme.Space.sm) {
            CopyText("main.recent.title")
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
            Text(verbatim: "\(history.records.count)")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .contentTransition(.numericText())
                .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                           value: history.records.count)
                .padding(.horizontal, Theme.Space.sm)
                .frame(height: 18)
                .background(Capsule().fill(Theme.Colors.surfaceElevated))
            Spacer(minLength: 0)
            // Re-scans the extensions on disk: recovers converted apps the
            // history lost and re-classifies the native hosts.
            if vm.refreshingExtensions {
                ProgressView()
                    .controlSize(.small)
                    .help(copy("settings.extensions.list.refresh", mode: mode))
            } else {
                Button { vm.refreshExtensions() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.raycastTertiary)
                .help(copy("settings.extensions.list.refresh", mode: mode))
                .accessibilityLabel(copy("settings.extensions.list.refresh", mode: mode))
            }
        }
    }

    /// The search field with the "needs attention" filter, on their own row under
    /// the chips, and the origin chips on a second row beneath. The field gets the
    /// full width of the 360 pt column: sharing one row with the picker left it a
    /// bare ~80 pt outline that read as invisible when empty.
    private var searchRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            TextField(copy("search.recent.placeholder", mode: mode), text: $query)
                .textFieldStyle(.glassSearch)
                .accessibilityLabel(copy("search.recent.placeholder", mode: mode))
            HStack(spacing: Theme.Space.sm) {
                OriginFilterBar(selection: $originFilter, counts: originCounts)
                Spacer(minLength: 0)
                problemsToggle
            }
        }
    }

    /// Per-origin row counts for the filter bar, computed with the origin filter
    /// off (and the query on), so every chip keeps its count while another group
    /// is selected. "all" is the total.
    private var originCounts: [ExtensionListFilter.OriginFilter: Int] {
        let records = ExtensionListFilter.apply(history.records, query: query, onlyProblems: onlyProblems,
                                                issues: healthMonitor.issues,
                                                origins: recordOrigins(history.records), origin: .all)
        let natives = ExtensionListFilter.native(vm.nativeExtensions, query: query,
                                                 onlyProblems: onlyProblems, origin: .all)
        let sections = ExtensionListFilter.sections(records: records,
                                                    recordOrigins: recordOrigins(history.records),
                                                    nativeEntries: natives)
        var counts: [ExtensionListFilter.OriginFilter: Int] = [.all: 0]
        for section in sections {
            let key: ExtensionListFilter.OriginFilter
            switch section.origin {
            case .own: key = .own
            case .converted: key = .converted
            case .appStore: key = .appStore
            case .native: key = .native
            }
            counts[key] = section.count
            counts[.all, default: 0] += section.count
        }
        return counts
    }

    /// The records the search and the "needs attention" filter keep. The origin
    /// filter reads each record's installed origin, so a converted extension the
    /// user replaced with the App Store version no longer sits in the
    /// "converted" group.
    private var filtered: [ConversionRecord] {
        ExtensionListFilter.apply(history.records, query: query, onlyProblems: onlyProblems,
                                  issues: healthMonitor.issues,
                                  origins: recordOrigins(history.records),
                                  origin: originFilter)
    }

    /// What an empty list says: the reason names what emptied it, so a filter that
    /// matched no row never claims nothing needs attention, and a removal waiting
    /// out its undo window says so instead of blaming a group.
    private var emptyListCopy: String {
        let reason = ExtensionListFilter.emptyReason(query: query,
                                                     onlyProblems: onlyProblems,
                                                     removalPending: history.pendingRemoval != nil)
        return copy(reason.key, mode: mode, args: reason.args)
    }

    /// The installed origin of every record, keyed by record id. `installedOrigin`
    /// is cached per path, so building this map costs one plist read per new app.
    private func recordOrigins(_ records: [ConversionRecord]) -> [ConversionRecord.ID: ExtensionOrigin] {
        Dictionary(records.map { ($0.id, $0.installedOrigin) }, uniquingKeysWith: { first, _ in first })
    }

    /// The filtered records and native hosts as one section per origin, so the
    /// list reads as separated groups — own, converted, App Store, native —
    /// instead of one flat mix.
    private var originSections: [OriginSection] {
        ExtensionListFilter.sections(records: filtered,
                                     recordOrigins: recordOrigins(history.records),
                                     nativeEntries: filteredNative)
    }

    /// A group's header: the group label with its count, like the old native
    /// section header. The whole header folds the group's rows away; the
    /// chevron shows the fold state.
    private func sectionHeader(origin: ExtensionOrigin, count: Int) -> some View {
        let collapsed = collapsedOrigins.contains(origin)
        return Button {
            withAnimation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion)) {
                if collapsed { collapsedOrigins.remove(origin) } else { collapsedOrigins.insert(origin) }
            }
        } label: {
            HStack(spacing: Theme.Space.xs) {
                Text(verbatim: copy(origin.sectionKey, mode: mode, args: [count]))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .contentTransition(.numericText())
                    .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                               value: count)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .rotationEffect(.degrees(collapsed ? -90 : 0))
                    .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                               value: collapsed)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Theme.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The native Safari extension hosts the search keeps. The "needs attention"
    /// filter hides them: nothing about a native extension is this app's to fix.
    /// Within a group the most recently seen host comes first.
    private var filteredNative: [NativeExtensionEntry] {
        ExtensionListFilter.native(vm.nativeExtensions, query: query, onlyProblems: onlyProblems,
                                   origin: originFilter)
            .sorted { ($0.origin.sortRank, $1.date) < ($1.origin.sortRank, $0.date) }
    }

    /// Rows slide in from the top when the search or a filter adds them; Reduce
    /// Motion keeps only the fade.
    private var rowTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))
    }

    /// The trash-failure banner arrives the way Settings' banners do, and Reduce
    /// Motion keeps the fade without the slide.
    private var trashBannerTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    /// A native host row: icon, name, date, and its origin label (own, App
    /// Store, or native). No dossier — this app doesn't manage it — but tapping
    /// the row opens System Settings → Extensions, where it can be enabled or
    /// disabled.
    private func nativeRow(_ entry: NativeExtensionEntry) -> some View {
        // The same shape and hover rules as a record row: a native host is
        // clickable too, so it must look clickable and read as one list.
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
        // Fill the row's width so the origin pill right-aligns with the record
        // rows above it, instead of hugging the name's length.
        return Button {
            NSWorkspace.shared.open(ExtensionOrigin.systemExtensionsURL)
        } label: {
            HStack(spacing: Theme.Space.sm) {
                HistoryIcon(iconData: entry.iconData,
                            monogram: entry.name.first.map(String.init)?.uppercased() ?? "?")
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: entry.name)
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(verbatim: nativeSeenText(entry))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                }
                Spacer(minLength: Theme.Space.sm)
                OriginLabel(origin: entry.origin)
                // The record rows reserve a fixed slot for their status mark after
                // the pill; reserve the same slot here so the origin pills right-align
                // across row kinds within a section, not per row kind.
                Color.clear
                    .frame(width: 16)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.sm)
            .padding(.vertical, Theme.Space.sm)
            .background(shape.fill(hovered == .native(entry.id) ? Theme.Colors.surfaceElevated : .clear))
        }
        .buttonStyle(.plain)
        // The label's padding and the gaps between its pieces are empty space, so
        // the row needs a shape of its own to be clickable end to end — the same
        // whole-row target the record rows take.
        .contentShape(shape)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil),
                   value: hovered == .native(entry.id))
        .onHover { inside in
            hovered = inside ? .native(entry.id) : (hovered == .native(entry.id) ? nil : hovered)
        }
        .help(copy("settings.extensions.native.open_help", mode: mode))
        .accessibilityLabel(entry.name)
        // The label replaces the row's own text, so the origin chip would go
        // unspoken: it leads the value instead.
        .accessibilityValue("\(copy(OriginLabel.textKey(for: entry.origin), mode: mode)), \(nativeSeenText(entry))")
        .accessibilityHint(copy("settings.extensions.native.open_help", mode: mode))
    }

    /// The native row's subtitle: when the host app was first seen here, in words.
    private func nativeSeenText(_ entry: NativeExtensionEntry) -> String {
        entry.date.formatted(Date.RelativeFormatStyle(presentation: .named).locale(AppLanguage.locale))
    }

    /// The chips sit in one row when they fit. Narrower than that, they stack so
    /// no chip text is cut off; each chip keeps its ideal width.
    private var summary: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.sm) {
                summaryChips
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                summaryChips
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The "needs attention" filter, the same control Settings puts above its
    /// rows.
    private var problemsToggle: some View {
        Toggle(copy("search.extensions.problems", mode: mode), isOn: $onlyProblems)
            .toggleStyle(.button)
            .controlSize(.small)
            .fixedSize()
    }

    @ViewBuilder
    private var summaryChips: some View {
        summaryChip("main.recent.chip.healthy", healthyCount,
                    symbol: "checkmark.circle.fill", tint: Theme.Colors.accentGreen)
        if attentionCount > 0 {
            // Opens Settings on the extensions page, where the problem rows come
            // first and Fix All sits above them.
            Button { HealthNotifications.openSettings(.extensions) } label: {
                summaryChip(attentionCount == 1 ? "main.recent.chip.attention.one" : "main.recent.chip.attention",
                            attentionCount,
                            symbol: "exclamationmark.triangle.fill", tint: Theme.Colors.accentYellowText)
            }
            .buttonStyle(.plain)
            .help(copy("main.recent.chip.attention.help", mode: mode))
        }
    }

    private func summaryChip(_ key: String, _ count: Int, symbol: String, tint: Color) -> some View {
        Label {
            CopyText(key, count)
                .contentTransition(.numericText())
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(tint)
        }
        .font(Theme.Font.caption())
        .foregroundStyle(Theme.Colors.body)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: count)
        .fixedSize()
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 22)
        .background(Capsule().fill(tint.opacity(0.12)))
    }

    /// Nothing converted yet: the three steps that lead to a first extension,
    /// instead of an empty panel. It sits at the top, in line with the drop card
    /// across the window, and scrolls so a large system text size can never cut
    /// off the last step or the tour link.
    private var firstRunChecklist: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                checklistHeader
                    .modifier(Staggered(index: 0, shown: checklistShown, reduceMotion: reduceMotion))
                checklistCard
                checklistTourLink
                    .modifier(Staggered(index: 4, shown: checklistShown, reduceMotion: reduceMotion))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { checklistShown = true }
    }

    /// The first-run checklist's duck: the pose it holds while the steps wait, and
    /// the one wave and one hop it gives as the reader moves through them. Pure, so
    /// the mapping is pinned by a test rather than inspected by eye.
    enum FirstRunDuck {
        /// Beside the checklist's title: small enough that the 360 pt column still
        /// leaves its text the ~280 pt those two lines need.
        static let size: CGFloat = 40
        /// Waiting on the first step: standing, looking down the list.
        static let rest: DuckState = .idle
        /// The first step landing: one hop, then back to `rest`.
        static let celebration: DuckState = .success
        /// The single wave on the duck's first appearance: right, left, upright.
        static let waveAngles: [Double] = [-4, 4, 0]
        static let waveDuration: Double = 0.55
        static var waveStep: Double { waveDuration / Double(waveAngles.count) }
        /// How long the hop stays on before the duck stands again.
        static var celebrationLength: Double { DuckState.success.oneShotDuration ?? 0 }

        /// Whether a finished setup is the duck's cue to hop. It happens once: the
        /// checklist moves on to its second step, and a hop must not replay on every
        /// redraw that re-reads the same finished setup.
        static func shouldCelebrate(setupComplete: Bool, celebrated: Bool) -> Bool {
            setupComplete && !celebrated
        }
    }

    private var checklistHeader: some View {
        HStack(alignment: .top, spacing: Theme.Space.sm) {
            // The duck replaces the static box: it waves once when the checklist
            // appears, then stands at the head of the steps it is pointing at. Reduce
            // Motion keeps it upright and fades the pose changes instead.
            DuckStageView(state: duckPose, look: .followMode, size: FirstRunDuck.size)
                .rotationEffect(.degrees(waveAngle))
                .frame(width: FirstRunDuck.size, height: FirstRunDuck.size)
                .task { await greet() }
                .onChange(of: setup.isComplete) { _, complete in
                    guard FirstRunDuck.shouldCelebrate(setupComplete: complete,
                                                       celebrated: hasCelebrated) else { return }
                    celebrate()
                }
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText("main.onboard.title")
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                CopyText("main.onboard.subtitle")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The one wave the duck gives the reader when the empty checklist appears: a
    /// rock right, a rock left, then upright. Reduce Motion keeps it still — the
    /// checklist is a list to read, not a show.
    @MainActor
    private func greet() async {
        guard !reduceMotion else { return }
        for angle in FirstRunDuck.waveAngles {
            guard !Task.isCancelled else { return }
            withAnimation(Theme.Motion.gentle) { waveAngle = angle }
            try? await Task.sleep(nanoseconds: UInt64(FirstRunDuck.waveStep * 1_000_000_000))
        }
    }

    /// The first step landed: the duck hops once and then stands again, over the
    /// steps that are still open. Reduce Motion stays at the standing pose.
    @MainActor
    private func celebrate() {
        hasCelebrated = true
        guard !reduceMotion else { return }
        withAnimation(Theme.Motion.bouncy) { duckPose = FirstRunDuck.celebration }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(FirstRunDuck.celebrationLength * 1_000_000_000))
            withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)) {
                duckPose = FirstRunDuck.rest
            }
        }
    }

    private var checklistCard: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        return VStack(spacing: 0) {
            checklistRow(index: 1, number: 1,
                         done: setup.isComplete, open: !setup.isComplete,
                         titleKey: "main.onboard.step1.title",
                         descKey: "main.onboard.step1.desc",
                         // Setup is the only step with something to press right
                         // here; it goes away once the tools are ready.
                         actionKey: setup.isComplete ? nil : "main.onboard.step1.action",
                         action: { SetupFlow.shared.start() })
            checklistDivider
            checklistRow(index: 2, number: 2,
                         done: false, open: setup.isComplete,
                         titleKey: "main.onboard.step2.title",
                         descKey: "main.onboard.step2.desc")
            checklistDivider
            checklistRow(index: 3, number: 3,
                         done: false, open: false,
                         titleKey: "main.onboard.step3.title",
                         descKey: "main.onboard.step3.desc")
        }
        .background(Theme.Colors.surfaceElevated)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }

    private var checklistDivider: some View {
        Rectangle()
            .fill(Theme.Colors.hairline)
            .frame(height: 1)
    }

    /// One checklist step. The text group is a single VoiceOver element that ends
    /// with the step's status, so the state is spoken rather than left to the
    /// badge's colour; an action sits outside that group, as its own element, so
    /// a button never nests inside the text.
    private func checklistRow(index: Int, number: Int, done: Bool, open: Bool,
                              titleKey: String, descKey: String,
                              actionKey: String? = nil, action: @escaping () -> Void = {}) -> some View {
        let title = copy(titleKey, mode: mode)
        let desc = copy(descKey, mode: mode)
        let statusKey = done ? "main.onboard.status.done" : "main.onboard.status.todo"
        return HStack(alignment: .top, spacing: Theme.Space.md) {
            StepBadge(number: number, done: done, open: open)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    CopyText(titleKey)
                        .font(Theme.Font.bodyStrong())
                        .foregroundStyle(Theme.Colors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    CopyText(descKey)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(verbatim: "\(title). \(desc)"))
                .accessibilityValue(Text(verbatim: copy(statusKey, mode: mode)))
                if let actionKey {
                    // Under the description, not beside it: the 264 pt text
                    // column would be squeezed to ~140 pt otherwise.
                    Button(action: action) {
                        CopyText(actionKey)
                    }
                    .buttonStyle(ChecklistPillButtonStyle())
                    .padding(.top, Theme.Space.xxs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.md)
        // A quiet ring on the open step, so the duck's gaze and the eye land on the
        // same row. Behind the row's own content, so it never boxes the text in.
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .strokeBorder(Theme.Colors.primary.opacity(0.18), lineWidth: 1)
                .opacity(open ? 1 : 0)
        }
        .modifier(Staggered(index: index, shown: checklistShown, reduceMotion: reduceMotion))
    }

    private var checklistTourLink: some View {
        Button { IntroWindow.show() } label: {
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: "book.pages")
                    .font(Theme.Font.captionStrong())
                    .accessibilityHidden(true)
                CopyText("main.onboard.tour_link")
                    .font(Theme.Font.captionStrong())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.Colors.primaryText)
        }
        .buttonStyle(.plain)
        .frame(minHeight: 28, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func row(_ rec: ConversionRecord) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
        let state = health(of: rec)
        let isRemoved = isRemoved(rec)
        let status = copy(isRemoved ? "settings.extensions.status.removed"
                                    : ExtensionHealthCopy.pillKey(state), mode: mode)
        let mark = statusMark(state)
        // A foreign app is only marked when it has a real problem; a removed app is
        // marked regardless of origin.
        let showsMark = isRemoved
            || ExtensionOrigin.showsHealthMark(origin: rec.installedOrigin, health: state)
        return Button { selectedID = rec.id } label: {
            // Fill the row's width so the Spacer really pushes the origin pill and
            // the status mark to the right edge — otherwise each row hugs its own
            // content and the pills land at a different x per name length.
            HStack(spacing: Theme.Space.sm) {
                HistoryIcon(iconData: rec.iconData,
                            monogram: rec.name.first.map(String.init)?.uppercased() ?? "?")
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: rec.name)
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(verbatim: subtitle(rec))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: Theme.Space.sm)
                OriginLabel(origin: rec.installedOrigin)
                // The status is an icon here so the name keeps the row's width; the
                // full status text is the tooltip and the accessibility label. A
                // foreign app (App Store, another developer's) gets no mark at all:
                // a filled slot next to its origin pill reads as "this app manages
                // it", which is false — only a real problem earns a mark there. An
                // app deleted outside this app says so regardless: the record is
                // still here, and the row should not read as healthy.
                Group {
                    if showsMark {
                        StatusMarkView(symbol: isRemoved ? "minus.circle" : mark.symbol,
                                       tint: isRemoved ? Theme.Colors.mute : mark.tint,
                                       label: status)
                    } else {
                        // A foreign app with nothing wrong gets no mark at all, and
                        // the slot stays silent: its origin label already says where
                        // it came from, so a spoken "Healthy" would be a claim this
                        // app never made.
                        Color.clear
                            .frame(width: 16)
                            .accessibilityHidden(true)
                    }
                }
                // One mark view for both states, so the symbol swaps in place with
                // its replace transition instead of a fresh tile landing again.
                .transition(.opacity)
                .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                           value: isRemoved)
                .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                           value: state)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.sm)
            .padding(.vertical, Theme.Space.sm)
            .background(shape.fill(hovered == .record(rec.id) ? Theme.Colors.surfaceElevated : .clear))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil),
                   value: hovered == .record(rec.id))
        .onHover { inside in
            hovered = inside ? .record(rec.id) : (hovered == .record(rec.id) ? nil : hovered)
        }
        .contextMenu {
            if rec.debug == true, DebugLog.isAvailable {
                Button(copy("settings.extensions.row.debug_log", mode: mode)) {
                    Task { await DebugLog.open(rec) }
                }
            }
            // Converts the original source again, when it is still where it was and
            // nothing else is running: `reconvert` refuses either way, and an item
            // that stays enabled and does nothing reads as broken.
            Button(copy("main.recent.reconvert", mode: mode)) {
                ConverterViewModel.shared.reconvert(rec)
            }
            .disabled(!FileManager.default.fileExists(atPath: rec.sourcePath)
                      || !vm.canStartNewFlow)
            Divider()
            Button(copy("settings.extensions.row.remove", mode: mode), role: .destructive) {
                pendingRemovalID = rec.id
            }
        }
    }

    /// The monitor's finding wins. Otherwise a record is healthy, or ad-hoc when
    /// its build fell back to ad-hoc signing.
    private func health(of rec: ConversionRecord) -> ExtensionResigner.Health {
        healthMonitor.issues[rec.id] ?? (rec.adHoc == true ? .adHoc : .ok)
    }

    /// True when the monitor reports the app as gone and it is still gone now. The
    /// second read keeps an app that was just reinstalled from reading as removed
    /// until the next scan catches up.
    private func isRemoved(_ rec: ConversionRecord) -> Bool {
        guard healthMonitor.removed.contains(rec.id), let path = rec.installedPath else { return false }
        return !FileManager.default.fileExists(atPath: path)
    }

    /// The row's second line: the relative date, led by the removed state when the
    /// app is gone, so the narrow column cuts the date rather than the state.
    private func subtitle(_ rec: ConversionRecord) -> String {
        let when = rec.date.formatted(
            Date.RelativeFormatStyle(presentation: .named).locale(AppLanguage.locale))
        guard isRemoved(rec) else { return when }
        return "\(copy("main.recent.removed_short", mode: mode)) · \(when)"
    }

    /// The row's glyph: a check when healthy, a warning for ad-hoc signing, a
    /// cross for a problem that needs a fix, and a neutral dashed ring for a
    /// native extension this app didn't build — deliberately not Safari's
    /// compass, which reads as a mark this app gave.
    /// The 16pt status mark in a list row. The symbol swaps with a replace
    /// transition when health or origin changes, and lands with a one-shot stamp
    /// on first appear. Reduce Motion keeps a plain fade for both.
    private struct StatusMarkView: View {
        let symbol: String
        let tint: Color
        let label: String
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var shown = false

        var body: some View {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 16)
                .help(label)
                .accessibilityLabel(label)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                // A content transition only plays inside an animation, and nothing
                // above this view animates the symbol: scope one to the swap so the
                // replace effect runs (and stays a fade under Reduce Motion).
                .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                           value: symbol)
                .modifier(StampIn(shown: shown, from: 1.4, tilt: -8))
                .onAppear { shown = true }
        }
    }

    private func statusMark(_ health: ExtensionResigner.Health) -> (symbol: String, tint: Color) {
        switch health {
        case .ok:                                        return ("checkmark.circle.fill", Theme.Colors.accentGreen)
        case .adHoc:                                     return ("exclamationmark.triangle.fill", Theme.Colors.accentYellowText)
        case .missingSandbox, .invalidSignature, .unsigned, .notRegistered: return ("xmark.circle.fill", Theme.Colors.accentRed)
        case .disabledInSafari:                              return ("pause.circle.fill", Theme.Colors.accentYellowText)
        // Native carries no compass: the safari glyph reads as a mark this app
        // gave, and a native extension was never this app's to judge.
        case .native:                                    return ("circle.dashed", Theme.Colors.mute)
        }
    }

    /// Extensions that need attention. A removed extension is not one: the user
    /// deleted the app, so there is nothing for Safari or a re-sign to fix.
    private var attentionCount: Int {
        history.records.filter { !isRemoved($0) && health(of: $0) != .ok }.count
    }

    /// Everything in the history that is present and healthy, so the green chip
    /// counts neither a deleted app nor one with a problem.
    private var healthyCount: Int {
        history.records.filter { !isRemoved($0) && health(of: $0) == .ok }.count
    }
}

/// Rounded-glass icon tile. Shows the extension icon, or — in `placeholder`
/// mode — a dashed "select an extension" slot.
struct ExtensionIcon: View {
    var image: NSImage?
    var placeholder: Bool = false

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.clear
                .liquidGlass(radius: Theme.Radius.xl)
                .overlay(border)

            if let image {
                Image(nsImage: image)
                    .resizable().interpolation(.high)
                    .scaledToFit()
                    .padding(8)
            } else {
                Image(systemName: placeholder ? "plus" : "shippingbox.fill")
                    .font(.system(size: placeholder ? 24 : 26,
                                  weight: placeholder ? .semibold : .regular))
                    .foregroundStyle(placeholder ? AnyShapeStyle(Theme.Colors.mute)
                                                 : AnyShapeStyle(Theme.Colors.primary))
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 60, height: 60)
        .scaleEffect(hovering && placeholder ? 1.06 : 1)
        .onHover { hovering = $0 }
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion, reduced: nil),
                   value: hovering)
    }

    @ViewBuilder
    private var border: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
        if placeholder {
            shape.strokeBorder(
                (hovering ? Theme.Colors.primary : Theme.Colors.hairlineStrong),
                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        } else {
            shape.strokeBorder(Theme.Colors.hairline, lineWidth: 1)
        }
    }
}

/// What the failure card's report button is doing. The card shows one line of
/// state in place of the button's label, so a press is never silent.
private enum ReportSendState: Equatable {
    case sending
    case sent
    case failed
}

/// The pill under the first-run checklist's first step: the same filled pill as
/// setup's rows, in the narrower column.
private struct ChecklistPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.button())
            .foregroundStyle(Theme.Colors.onPrimary)
            .padding(.horizontal, Theme.Space.md)
            .frame(height: 26)
            .fixedSize()
            .background(Capsule().fill(Theme.Colors.primary))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
