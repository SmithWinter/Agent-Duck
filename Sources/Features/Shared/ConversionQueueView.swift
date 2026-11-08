import SwiftUI
import AppKit

/// The batch sheet: a progress bar, then one row per extension with its live
/// state, then what to do once it's over.
struct ConversionQueueView: View {
    @ObservedObject var queue: ConversionQueue
    @ObservedObject var vm: ConverterViewModel

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var t: ModeCopy { ModeCopy(mode: mode) }
    /// The failed row whose log popover is open.
    @State private var logRowID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(verbatim: title)
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                Text(verbatim: subtitle)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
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
        .padding(Theme.Space.xl)
        .frame(width: 480)
        .background(AmbientBackground())
    }

    // MARK: - Header

    private var title: String {
        if queue.isRunning {
            let n = min(queue.finishedCount + 1, queue.items.count)
            return t("queue.header.title") + " " + t("queue.progress.count", n, queue.items.count)
        }
        switch queue.stopReason {
        case .needsXcode: return t("queue.finish.xcode")
        case .cancelled:  return t("queue.finish.stopped")
        case nil:         return t("queue.finish.delivered")
        }
    }

    private var subtitle: String {
        if queue.isRunning {
            guard let current = queue.items.first(where: { $0.status.isBusy }) else {
                return t("queue.status.starting")
            }
            return t("queue.subtitle.converting", current.name)
        }
        let done = queue.doneCount
        let failed = queue.failedCount
        var parts = [t("queue.summary.delivered", done)]
        if failed > 0 { parts.append(t("queue.summary.failed", failed)) }
        if queue.stopReason == .needsXcode { parts.append(t("queue.summary.xcode")) }
        var text = parts.joined(separator: ", ") + "."
        if done > 0 { text += " " + t("queue.summary.turn_on") }
        return text
    }

    // MARK: - Rows

    private var rowsCard: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        return ScrollView {
            VStack(spacing: Theme.Space.xs) {
                ForEach(queue.items) { row($0) }
            }
            .padding(Theme.Space.sm)
        }
        .frame(minHeight: 160, maxHeight: 340)
        .background(shape.fill(Theme.Colors.surface))
        .overlay(shape.strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        .clipShape(shape)
    }

    private func row(_ item: QueueItem) -> some View {
        let active = item.status.isBusy
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
        return HStack(spacing: Theme.Space.sm) {
            ExtensionGlyph(iconData: item.iconPNG, monogram: ExtensionGlyph.monogram(for: item.name))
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
                        .foregroundStyle(Theme.Colors.primary)
                }
                .buttonStyle(.plain)
                .popover(isPresented: logBinding(for: item.id), arrowEdge: .leading) {
                    logPopover(item)
                }
            }
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(shape.fill(active ? Theme.Colors.primary.opacity(0.16) : Theme.Colors.surfaceElevated))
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
                    .foregroundStyle(Theme.Colors.primary)
            }
        case .converting:
            HStack(spacing: Theme.Space.xs) {
                BusyMark()
                Text(verbatim: vm.phase == .idle ? t("queue.status.starting") : vm.phase.title)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.primary)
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
            Text(verbatim: why)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.accentRedText)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        case let .skipped(why):
            Text(verbatim: why)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
        }
    }

    // MARK: - Footer

    @ViewBuilder
    private var footer: some View {
        HStack {
            if queue.isRunning {
                Spacer()
                Button(t("queue.action.cancel")) { queue.cancel() }
                    .buttonStyle(.secondary)
            } else {
                Button(t("queue.action.close")) { queue.dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if queue.failedCount > 0 {
                    Button(t("queue.action.retry_failed")) { queue.retryFailed() }
                        .buttonStyle(.secondary)
                }
                if queue.doneCount > 0 {
                    Button(t("store.prompt.action.open_safari")) {
                        queue.openSafariExtensionSettings()
                        queue.dismiss()
                    }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }
}

// MARK: - Status marks

/// The spinner for a row that is working: a turning gear on macOS 14+, the
/// system spinner on macOS 13.
private struct BusyMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    var body: some View {
        if #available(macOS 14.0, *) {
            Image(systemName: "gearshape.2.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Colors.primary)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

/// The checkmark for a finished row. It bounces once as it appears: a symbol
/// bounce on macOS 14+, a spring pop on macOS 13. Reduce Motion skips both.
private struct DoneMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false
    @State private var pop: CGFloat = 1

    var body: some View {
        if #available(macOS 14.0, *) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Colors.accentGreen)
                .symbolEffect(.bounce, value: landed)
                .onAppear { landed = true }
        } else {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Colors.accentGreen)
                .scaleEffect(pop)
                .onAppear {
                    guard !reduceMotion else { return }
                    pop = 1.15
                    withAnimation(Theme.Motion.snappy) { pop = 1 }
                }
        }
    }
}

private extension QueueItem.Status {
    /// The item is being worked on right now.
    var isBusy: Bool {
        switch self {
        case .preparing, .converting: return true
        default: return false
        }
    }
}
