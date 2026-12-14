import SwiftUI

/// The batch while it runs: one card per extension, laid out in a grid that drops
/// columns instead of reading badly at the window's minimum width. The queue runs its
/// items strictly one after another, so exactly one card is live and the rest wait
/// their turn — the grid says that at a glance, where a column of rows hid the items
/// past the fold.
///
/// Once the batch ends the panel in `ConversionQueueView` takes the column back,
/// because that is where the results and the closing actions live.
struct WorkspaceGrid: View {
    @ObservedObject var queue: ConversionQueue
    @ObservedObject var vm: ConverterViewModel

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var t: ModeCopy { ModeCopy(mode: mode) }

    /// A card keeps at least this width. The window's 800 pt minimum leaves the action
    /// column one card per row; a wide window fits three or four.
    private static let minCardWidth: CGFloat = 220

    var body: some View {
        RaycastCard(radius: Theme.Radius.xl, padding: Theme.Space.lg, glass: true) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                header
                batchProgress
                cards
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Header

    /// The supervisor's pose, from the same rule the finished panel reads: a batch
    /// held here is always running, so it always hauls.
    private var supervisorState: DuckState {
        QueueSupervisor.state(isRunning: queue.isRunning,
                              itemCount: queue.items.count,
                              doneCount: queue.doneCount,
                              failedCount: queue.failedCount)
    }

    private var supervisorProp: DuckProp {
        QueueSupervisor.prop(supervisorState, agent: mode == .agent)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            DuckStageView(state: supervisorState, look: .followMode,
                          size: QueueSupervisor.size, prop: supervisorProp)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(verbatim: queue.runningTitle)
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: queue.runningSubtitle)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.sm)
            // The cards carry no controls of their own: the batch is cancelled or
            // closed as a whole, so the one action sits here, out of the way of the
            // live state.
            Button { queue.cancel() } label: {
                Text(verbatim: t("queue.action.cancel"))
                    .lineLimit(1)
            }
            .buttonStyle(.secondary)
            .disabled(vm.isRecordingRun)
        }
    }

    /// How much of the batch is behind the queue. The cards carry their own state, so
    /// this is only the whole batch's position.
    private var batchProgress: some View {
        ProgressView(value: Double(queue.finishedCount),
                     total: Double(max(queue.items.count, 1)))
            .progressViewStyle(.linear)
            .tint(Theme.Colors.primary)
            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                       value: queue.finishedCount)
    }

    // MARK: - Cards

    /// The cards scroll inside the column, so a long batch never pushes the header or
    /// the window's status line out of reach.
    private var cards: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.minCardWidth),
                                         spacing: Theme.Space.md,
                                         alignment: .top)],
                      alignment: .leading,
                      spacing: Theme.Space.md) {
                ForEach(Array(queue.items.enumerated()), id: \.element.id) { index, item in
                    QueueCard(item: item, position: index + 1, phase: livePhase(for: item))
                        .transition(reduceMotion ? .opacity
                                                 : .opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .padding(Theme.Space.xxs)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: queue.finishedCount)
    }

    /// The live phase belongs to the item the batch is converting: the queue drives the
    /// one view model, so a card waiting its turn has no phase of its own to show.
    private func livePhase(for item: QueueItem) -> ConvertPhase? {
        item.status == .converting ? vm.phase : nil
    }
}

/// One extension in the batch: its own icon and name, its state, and — for the item
/// being converted — the step it is on and how far through it is.
private struct QueueCard: View {
    let item: QueueItem
    /// The item's place in the batch, counted from 1.
    let position: Int
    /// The live phase of this card's run, or nil while it waits its turn.
    let phase: ConvertPhase?

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var t: ModeCopy { ModeCopy(mode: mode) }
    /// The pointer is over this card. Lifts its glass a step, the same feedback the
    /// recent-extensions rows give, so a grid of cards does not read as static.
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        return VStack(alignment: .leading, spacing: Theme.Space.sm) {
            HStack(alignment: .top, spacing: Theme.Space.sm) {
                HistoryIcon(iconData: item.iconPNG,
                            monogram: HistoryIcon.monogram(for: item.name))
                    .frame(width: 32, height: 32)
                Text(verbatim: item.name)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(isWaiting ? Theme.Colors.body : Theme.Colors.ink)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.xs)
                // Settled states (done/failed/skipped) cascade down the grid: the
                // pill waits its turn by position, so a finished batch ripples
                // instead of popping at once. Busy states (preparing/converting)
                // deliberately keep the immediate animation, so the live chip and
                // the card border never lag behind the run.
                status
                    .animation(
                        Theme.Motion.pick(
                            item.status.isBusy
                                ? Theme.Motion.snappy
                                : Theme.Motion.snappy.delay(Theme.Motion.entranceDelay(
                                    index: position - 1, reduceMotion: reduceMotion)),
                            reduceMotion: reduceMotion,
                            reduced: Theme.Motion.fade),
                        value: item.status)
            }
            detail
            Spacer(minLength: 0)
            if let phase {
                PercentLoader(progress: phase.fraction)
            }
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(
            Color.clear.liquidGlass(radius: Theme.Radius.lg)
                // Drawn inside the background, so the lift sits under the card's
                // content instead of washing over it.
                .overlay(shape.fill(Theme.Colors.surfaceElevated.opacity(hovering ? 0.55 : 0)))
        )
        .overlay(shape.strokeBorder(isLive ? Theme.Colors.primary.opacity(0.7) : Theme.Colors.hairline,
                                    lineWidth: 1))
        .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion), value: item.status)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil),
                   value: hovering)
        .onHover { hovering = $0 }
        // VoiceOver reads the card as one element: its name, its state, and its step.
        .accessibilityElement(children: .combine)
    }

    /// The item the queue is working on right now.
    private var isLive: Bool { item.status.isBusy }

    /// An item that has not started yet reads quieter than the rest.
    private var isWaiting: Bool { item.status == .pending }

    /// The card's state. The two working states get the live chip the converting card
    /// uses, so "busy" looks the same everywhere; settled states keep the design
    /// system's status pill.
    @ViewBuilder
    private var status: some View {
        switch item.status {
        case .pending:
            StatusPill(text: t("queue.status.queued"), kind: .adHoc)
        case .preparing:
            busyChip(t("queue.status.preparing"))
        case .converting:
            busyChip(t("queue.status.converting"))
        case .done:
            StatusPill(text: t("queue.status.done"), kind: .healthy)
        case .failed:
            StatusPill(text: t("queue.status.failed"), kind: .expired)
        case let .skipped(why):
            StatusPill(text: why.isEmpty ? t("queue.reason.cancelled") : why, kind: .adHoc)
        }
    }

    private func busyChip(_ text: String) -> some View {
        HStack(spacing: Theme.Space.xs) {
            BusyMark()
            Text(verbatim: text)
                .foregroundStyle(Theme.Colors.primaryText)
                .lineLimit(1)
        }
        .font(Theme.Font.caption())
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 20)
        .background(Capsule().fill(Theme.Colors.primary.opacity(0.12)))
    }

    /// What the card has to add beyond its state: where the item is in line, the step
    /// its run is on, or why it failed. A delivered or skipped card has nothing to add.
    @ViewBuilder
    private var detail: some View {
        switch item.status {
        case .pending:
            Text(verbatim: t("queue.position", position))
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .fixedSize(horizontal: false, vertical: true)
        case .converting:
            if let phase {
                Text(verbatim: phase == .idle ? t("queue.status.starting") : phase.title)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case let .failed(why):
            Text(verbatim: why)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.accentRedText)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
        // The pill already carries the reason a skipped item never ran.
        case .preparing, .done, .skipped:
            EmptyView()
        }
    }
}
