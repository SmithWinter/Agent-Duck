import SwiftUI
import AppKit

/// The batch panel, inline in the main window's action column while the queue holds
/// a batch: a progress bar, then one row per extension with its live state, then
/// what to do once it's over. It takes the column in place of the drop card, so a
/// batch never takes the window over as a modal sheet.
struct ConversionQueueView: View {
    @ObservedObject var queue: ConversionQueue
    @ObservedObject var vm: ConverterViewModel

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var t: ModeCopy { ModeCopy(mode: mode) }
    /// The failed row whose log popover is open.
    @State private var logRowID: UUID?
    /// Confetti burst progress (0...1) for a fully delivered batch; 0 means not
    /// playing. Skipped under Reduce Motion.
    @State private var celebration: CGFloat = 0
    /// Bumped on every burst, so a late unmount task only clears its own burst.
    @State private var celebrateToken = UUID()

    /// Whether the header shows its title. A batch that landed fully delivered holds
    /// the stamp until the panel takes its celebration; every other case — a partial
    /// batch, a panel re-opened after the burst played — shows the title at once.
    private var stampShown: Bool { !queue.isCelebrationPending }

    /// The supervisor's pose for the batch as it stands, from the same rule the
    /// running grid reads, so the batch looks like one duck's work end to end.
    private var supervisorState: DuckState {
        QueueSupervisor.state(isRunning: queue.isRunning,
                              itemCount: queue.items.count,
                              doneCount: queue.doneCount,
                              failedCount: queue.failedCount)
    }

    private var supervisorProp: DuckProp {
        QueueSupervisor.prop(supervisorState, agent: mode == .agent)
    }

    var body: some View {
        RaycastCard(radius: Theme.Radius.xl, padding: Theme.Space.lg, glass: true) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                // The supervisor stands beside the titles rather than above them, so
                // the header keeps the height the column's minimum width already
                // leaves it. It wears the batch's state: hauling while it runs, folded
                // when an item failed, hopping once when the whole batch landed.
                HStack(alignment: .top, spacing: Theme.Space.md) {
                    DuckStageView(state: supervisorState, look: .followMode,
                                  size: QueueSupervisor.size, prop: supervisorProp)
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        Text(verbatim: title)
                            .font(Theme.Font.headingMD())
                            .foregroundStyle(Theme.Colors.ink)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            // StampIn hides content at shown == false, so under Reduce
                            // Motion the title is always "shown" and the stamp is a fade.
                            .modifier(StampIn(shown: stampShown || reduceMotion))
                        Text(verbatim: subtitle)
                            .font(Theme.Font.body())
                            .foregroundStyle(Theme.Colors.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .overlay {
                    if !reduceMotion, celebration > 0 {
                        ConfettiBurst(progress: celebration, colors: Theme.Colors.confetti)
                            // The header is inert, and so is its confetti: particles
                            // flung above it must not catch clicks or VoiceOver focus.
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .onAppear {
                    // The panel is only built once the batch is over — a running batch
                    // holds the column through the grid — so landing fully delivered
                    // happens here, not as a change on a live view. The queue keeps
                    // the celebration until a panel takes it, which is also what
                    // releases the header stamp, so the burst is one per batch.
                    guard queue.takeCelebration() else { return }
                    guard !reduceMotion else { return }
                    celebrateToken = UUID()
                    celebration = 0.001
                    withAnimation(.linear(duration: 1.1)) { celebration = 1 }
                    // Unmount the burst once it has played out, so the particles
                    // stop being laid out for the rest of the panel's life. The
                    // token guards a replayed task from unmounting a newer burst.
                    let token = celebrateToken
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.3))
                        if token == celebrateToken { celebration = 0 }
                    }
                }

                if queue.isRunning {
                    ProgressView(value: Double(queue.finishedCount), total: Double(max(queue.items.count, 1)))
                        .progressViewStyle(.linear)
                        .tint(Theme.Colors.primary)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: queue.finishedCount)
                }

                rowsCard

                footer
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Header

    private var title: String {
        if queue.isRunning { return queue.runningTitle }
        return queue.closingTitle
    }

    private var subtitle: String {
        if queue.isRunning { return queue.runningSubtitle }
        let done = queue.doneCount
        let failed = queue.failedCount
        var parts = [t("queue.summary.delivered", done)]
        if failed > 0 { parts.append(t("queue.summary.failed", failed)) }
        var text = parts.joined(separator: ", ") + "."
        if done > 0 { text += " " + t("queue.summary.turn_on") }
        return text
    }

    // MARK: - Rows

    /// The rows sit in a well inside the panel and take whatever height the window
    /// leaves them, scrolling their content. At the window's minimum height the panel
    /// still shows the batch: the well shrinks rather than pushing the buttons out.
    private var rowsCard: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        return ScrollView {
            VStack(spacing: Theme.Space.xs) {
                ForEach(queue.items) { row($0) }
            }
            .padding(Theme.Space.sm)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(Theme.Colors.canvas))
        .overlay(shape.strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        .clipShape(shape)
    }

    private func row(_ item: QueueItem) -> some View {
        let active = item.status.isBusy
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
        return HStack(spacing: Theme.Space.sm) {
            HistoryIcon(iconData: item.iconPNG, monogram: HistoryIcon.monogram(for: item.name))
                .frame(width: 26, height: 26)
            Text(verbatim: item.name)
                .font(Theme.Font.body())
                .foregroundStyle(item.status == .pending ? Theme.Colors.ashText : Theme.Colors.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Theme.Space.sm)
            statusLabel(item)
            if item.status.isFailed, !item.log.isEmpty {
                Button { logRowID = item.id } label: {
                    Text(verbatim: t("queue.action.show_log"))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.primaryText)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .popover(isPresented: logBinding(for: item.id), arrowEdge: .leading) {
                    logPopover(item)
                }
            }
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(shape.fill(active ? Theme.Colors.primary.opacity(0.12) : Theme.Colors.surfaceElevated))
        .overlay(shape.strokeBorder(active ? Theme.Colors.primary.opacity(0.7) : Color.clear, lineWidth: 1))
        .animation(reduceMotion ? nil : Theme.Motion.snappy, value: active)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -6)))
    }

    private func logBinding(for id: UUID) -> Binding<Bool> {
        Binding(get: { logRowID == id }, set: { if !$0 { logRowID = nil } })
    }

    /// One failed row's log: the same excerpt the single-run card shows, with a copy.
    private func logPopover(_ item: QueueItem) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            Text(verbatim: item.name)
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            LogExcerpt(lines: LogExcerpt.tail(of: item.log))
            Button(t("main.failed.copy_log")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.log.joined(separator: "\n"), forType: .string)
            }
            .buttonStyle(.secondary)
        }
        .padding(Theme.Space.md)
        .frame(width: 420)
    }

    /// The right-hand status of a row: queued, the live phase, done, or why it
    /// stopped. Each state is a separate view so its symbol effects start fresh.
    @ViewBuilder
    private func statusLabel(_ item: QueueItem) -> some View {
        switch item.status {
        case .pending:
            Text(verbatim: t("queue.status.queued"))
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.ashText)
        case .preparing:
            HStack(spacing: Theme.Space.xs) {
                BusyMark()
                Text(verbatim: t("queue.status.preparing"))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.primaryText)
            }
        case .converting:
            HStack(spacing: Theme.Space.xs) {
                BusyMark()
                Text(verbatim: vm.phase == .idle ? t("queue.status.starting") : vm.phase.title)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.primaryText)
                    .lineLimit(1)
            }
        case .done:
            HStack(spacing: Theme.Space.xs) {
                DoneMark()
                Text(verbatim: t("queue.status.done"))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.accentGreenText)
            }
        case let .failed(why):
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.xs) {
                FailedMark()
                Text(verbatim: why)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.accentRedText)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case let .skipped(why):
            Text(verbatim: why)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
        }
    }

    // MARK: - Footer

    /// The buttons in one row when their labels fit the column, and stacked when
    /// they don't: the inline panel is bounded by the window's minimum width, where
    /// the localized labels would otherwise be cut off. The horizontal candidate
    /// holds no Spacer on purpose — a flexible child makes the row "fit" any width,
    /// so ViewThatFits would never pick the stacked candidate and the labels would
    /// be truncated instead of stacking.
    @ViewBuilder
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.sm) { footerActions(stacked: false) }
            VStack(alignment: .leading, spacing: Theme.Space.sm) { footerActions(stacked: true) }
        }
    }

    @ViewBuilder
    private func footerActions(stacked: Bool) -> some View {
        if queue.isRunning {
            Button { queue.cancel() } label: {
                label("queue.action.cancel", fills: stacked)
            }
            .buttonStyle(.secondary)
            .disabled(vm.isRecordingRun)
        } else if stacked {
            if queue.doneCount > 0 { safariButton(fills: true) }
            HStack(spacing: Theme.Space.sm) {
                if queue.retryableFailedCount > 0 { retryButton(fills: true) }
                closeButton(fills: true)
            }
        } else {
            closeButton(fills: false)
            if queue.retryableFailedCount > 0 { retryButton(fills: false) }
            if queue.doneCount > 0 { safariButton(fills: false) }
        }
    }

    private func closeButton(fills: Bool) -> some View {
        Button { queue.dismiss() } label: {
            label("queue.action.close", fills: fills)
        }
        .buttonStyle(.secondary)
        .keyboardShortcut(.cancelAction)
    }

    private func retryButton(fills: Bool) -> some View {
        Button { queue.retryFailed() } label: {
            label("queue.action.retry_failed", fills: fills)
        }
        .buttonStyle(.secondary)
    }

    private func safariButton(fills: Bool) -> some View {
        // No `.defaultAction` here: the panel lives in the main window now, where
        // Return is a neutral key, and pressing it must not both open Safari and
        // throw away the results the panel is showing. Close keeps Esc.
        Button {
            queue.openSafariExtensionSettings()
            queue.dismiss()
        } label: {
            label("store.prompt.action.open_safari", fills: fills)
        }
        .buttonStyle(.primary)
    }

    private func label(_ key: String, fills: Bool) -> some View {
        Text(verbatim: t(key))
            .lineLimit(1)
            .frame(maxWidth: fills ? .infinity : nil)
    }
}

// MARK: - Supervisor

/// The batch's supervisor: the duck that stands at the top of the queue, and the
/// one rule both batch surfaces read — the grid while the batch runs, the panel
/// once it ends — so the batch is one duck's work end to end instead of two
/// different characters. Kept pure so the mapping is pinned by a test rather than
/// inspected by eye.
enum QueueSupervisor {
    /// The supervisor's size in points: the same at the top of both surfaces, and
    /// small enough that it never sets the header's height on its own.
    static let size: CGFloat = 40

    /// The pose for the batch as it stands. The order matters: a batch that landed
    /// every item hops once, a live one hauls, an emptied one sleeps, a stopped one
    /// holding failures folds, and anything else — a cancelled batch, a batch still
    /// waiting on the signing answer — simply stands by.
    static func state(isRunning: Bool, itemCount: Int, doneCount: Int,
                      failedCount: Int) -> DuckState {
        if ConversionQueue.celebrates(isRunning: isRunning, itemCount: itemCount,
                                      doneCount: doneCount) {
            return .success
        }
        if isRunning { return .working }
        if itemCount == 0 { return .sleeping }
        if failedCount > 0 { return .fail }
        return .idle
    }

    /// The prop beside the pose. Working hauls the mode's own cargo — the agent's
    /// crate, the standard mode's turning gear — and every settled state keeps the
    /// prop its pose asks for.
    static func prop(_ state: DuckState, agent: Bool) -> DuckProp {
        if state == .working { return agent ? .crate : .gear }
        return state.suggestedProp(agent: agent)
    }
}

// MARK: - Status marks

/// The mark for an item that is working: the duck crouched low over its crate at
/// row scale. The batch runs one item at a time, so exactly one of these is on
/// screen. It holds its pose still — the row already carries the motion in its
/// phase text and its progress loader, and a second loop beside them reads as
/// noise — which is what `isActive: false` pauses in the stage. Shared by the
/// batch panel's rows and the grid's cards.
struct BusyMark: View {
    static let state: DuckState = .sneaking
    /// Big enough to read the beak and the brim at row scale, small enough not to
    /// grow the row it sits in.
    static let size: CGFloat = 18

    var body: some View {
        DuckStageView(state: Self.state, look: .followMode, size: Self.size, isActive: false)
    }
}

/// The warning for an item that failed. It shakes once as it appears — the same
/// one-wobble cue the single-run failure card uses — so a row that stopped reads
/// as stopped and not only as red text. Reduce Motion leaves it still.
struct FailedMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shake: Double = 0

    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.Colors.accentRed)
            .modifier(Shake(phase: shake, amplitude: 3))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.45)) { shake += 1 }
            }
    }
}

/// The checkmark for a finished item. It bounces once as it appears. Reduce
/// Motion skips the bounce. Shared by the batch panel's rows and the grid's cards.
struct DoneMark: View {
    @State private var landed = false

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.Colors.accentGreen)
            .bounceSymbol(landed)
            .onAppear { landed = true }
    }
}
