import SwiftUI
import AppKit

/// The end of a conversion log in a scrolling monospaced block. The failure card
/// and a batch row's log both show it, so the lines a user sees match the log.
/// Lines are painted by what they are — a command, a failure, a warning — through
/// `LogLineStyle`, and a failure card can pin a summary strip above them.
struct LogExcerpt: View {
    let lines: [String]
    /// The failure summary pinned above the log. Nil keeps the plain block a
    /// batch row's popover shows.
    var headerSummary: String? = nil
    /// What the strip's Copy Error button puts on the pasteboard. Nil hides the
    /// button; the summary alone is still shown when it has one.
    var copyErrorText: String? = nil

    /// How many lines of the log the excerpt shows, from its end.
    static let lineCount = 150

    /// The last `lineCount` lines of `log`, oldest first.
    static func tail(of log: [String]) -> [String] {
        Array(log.suffix(lineCount))
    }

    @Environment(\.appMode) private var mode
    @State private var copiedError = false

    var body: some View {
        VStack(spacing: 0) {
            if let headerSummary, !headerSummary.isEmpty {
                header(headerSummary)
                // One hairline under the strip, so it reads as pinned above the
                // log rather than as the first row of it.
                Rectangle()
                    .fill(Theme.Colors.hairline)
                    .frame(height: 1)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line.isEmpty ? " " : line)
                            .font(Theme.Font.mono())
                            .foregroundStyle(LogLineStyle.color(for: line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .multilineTextAlignment(.leading)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(Theme.Space.sm)
            }
            .frame(maxHeight: 180)
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }

    /// The error strip: what failed, and a copy button for the report text.
    private func header(_ summary: String) -> some View {
        HStack(spacing: Theme.Space.sm) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Colors.accentRedText)
            Text(verbatim: summary)
                .font(Theme.Font.captionStrong())
                .foregroundStyle(Theme.Colors.accentRedText)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if let copyErrorText {
                Button { copyError(copyErrorText) } label: {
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
        }
        .padding(.horizontal, Theme.Space.sm)
        .padding(.vertical, Theme.Space.xs)
        // The opaque ground under the tint, the way a pill paints itself, so the
        // red words keep their contrast on whatever the card sits on.
        .background {
            ZStack {
                Theme.Colors.surface
                Theme.Colors.accentRed.opacity(0.10)
            }
        }
    }

    private func copyError(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedError = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copiedError = false
        }
    }
}
