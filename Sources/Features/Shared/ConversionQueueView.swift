import SwiftUI
import AppKit

/// The batch sheet: one row per extension with its live state, then what to do
/// once it's over.
struct ConversionQueueView: View {
    @ObservedObject var queue: ConversionQueue
    @ObservedObject var vm: ConverterViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(title)
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                Text(subtitle)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if queue.isRunning {
                ProgressView(value: Double(queue.finishedCount), total: Double(max(queue.items.count, 1)))
                    .tint(Theme.Colors.primary)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: queue.finishedCount)
            }

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(queue.items) { row($0) }
                }
            }
            .frame(minHeight: 160, maxHeight: 340)

            footer
        }
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(AmbientBackground())
    }

    private var title: String {
        if queue.isRunning {
            let n = min(queue.finishedCount + 1, queue.items.count)
            return String(localized: "Moving crate \(n) of \(queue.items.count)")
        }
        switch queue.stopReason {
        case .needsXcode: return String(localized: "Xcode is needed")
        case .cancelled:  return String(localized: "Stopped")
        case nil:         return String(localized: "Everything's delivered")
        }
    }

    private var subtitle: String {
        let done = queue.doneCount
        let failed = queue.items.filter { if case .failed = $0.status { return true }; return false }.count
        if queue.isRunning {
            return vm.phase == .idle ? String(localized: "Loading the next crate") : vm.phase.title
        }
        var parts = [String(localized: "\(done) delivered")]
        if failed > 0 { parts.append(String(localized: "\(failed) didn't make it")) }
        switch queue.stopReason {
        case .needsXcode:
            parts.append(String(localized: "install Xcode, then run the rest again"))
        default:
            break
        }
        var text = parts.joined(separator: ", ") + "."
        if done > 0 { text += " " + String(localized: "Turn them on in Safari's Extensions settings.") }
        return text
    }

    @ViewBuilder
    private var footer: some View {
        HStack {
            if queue.isRunning {
                Spacer()
                Button("Stop") { queue.cancel() }
                    .buttonStyle(.raycastTertiary)
            } else {
                Button("Close") { queue.dismiss() }
                    .buttonStyle(.raycastGhost)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if queue.doneCount > 0 {
                    Button("Open Safari Settings") {
                        queue.openSafariExtensionSettings()
                        queue.dismiss()
                    }
                    .buttonStyle(.raycastPrimary)
                }
            }
        }
    }

    private func row(_ item: QueueItem) -> some View {
        HStack(spacing: Theme.Space.sm) {
            HistoryIcon(iconData: item.iconPNG,
                        monogram: item.name.first.map(String.init)?.uppercased() ?? "?")
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1).truncationMode(.middle)
                if let detail = detail(item) {
                    Text(detail)
                        .font(Theme.Font.caption())
                        .foregroundStyle(detailColor(item))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: detail)
                }
            }
            Spacer(minLength: Theme.Space.sm)
            ZStack {
                statusIcon(item.status)
                    .id(statusKey(item.status))
                    .transition(reduceMotion
                                ? .opacity
                                : .opacity.combined(with: .offset(y: 4)))
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: statusKey(item.status))
        }
        .padding(.horizontal, Theme.Space.sm)
        .padding(.vertical, 6)
    }

    /// Statuses that look alike share a slot, so a spinner that moves from
    /// preparing to converting keeps spinning instead of crossfading into a new one.
    private enum StatusSlot: Hashable {
        case pending, busy, done, failed, skipped
    }

    private func statusKey(_ status: QueueItem.Status) -> StatusSlot {
        switch status {
        case .pending:                         return .pending
        case .preparing, .converting, .waiting: return .busy
        case .done:                            return .done
        case .failed:                          return .failed
        case .skipped:                         return .skipped
        }
    }

    private func detail(_ item: QueueItem) -> String? {
        switch item.status {
        case .pending:              return item.note
        case .preparing:            return String(localized: "Loading the crate")
        case .converting:           return vm.phase == .idle ? String(localized: "Setting off") : vm.phase.title
        case .waiting:              return String(localized: "Answer the signing question in the Vibeduck window")
        case .done:                 return item.note
        case let .failed(why):      return why
        case let .skipped(why):     return why.isEmpty ? nil : why
        }
    }

    private func detailColor(_ item: QueueItem) -> Color {
        if case .failed = item.status { return Theme.Colors.accentRed }
        return Theme.Colors.mute
    }

    @ViewBuilder
    private func statusIcon(_ status: QueueItem.Status) -> some View {
        switch status {
        case .pending:
            Image(systemName: "circle").foregroundStyle(Theme.Colors.stone)
        case .preparing, .converting, .waiting:
            ProgressView().controlSize(.small)
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Colors.accentGreen)
        case .failed:
            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Colors.accentRed)
        case .skipped:
            Image(systemName: "minus.circle").foregroundStyle(Theme.Colors.ash)
        }
    }
}
