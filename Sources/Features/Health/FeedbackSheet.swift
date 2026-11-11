import AppKit
import SwiftUI

/// The report form's state, shared by the Help menu and the window that presents
/// the sheet.
@MainActor
final class FeedbackSheetState: ObservableObject {
    static let shared = FeedbackSheetState()

    @Published var isPresented = false

    /// The title the next open starts with. A failure card already knows what went
    /// wrong, so it hands the summary over here rather than making the user retype it.
    @Published var draftTitle: String?

    /// Opens the form, with a title already in it when the caller has one. The Help
    /// menu and the Settings button call this with no title and get the default.
    func present(title: String? = nil) {
        draftTitle = title
        isPresented = true
    }
}

/// The report form. The user writes it here and sees the stats that go with it;
/// submitting opens their mail client with the report attached and the address
/// filled in, and the user presses Send there. Nothing leaves the Mac until the
/// user presses a button, and the app runs no server of its own: a report goes to
/// the maintainer's form endpoint or to their inbox, nowhere else.
struct FeedbackSheet: View {
    let onClose: () -> Void

    @Environment(\.appMode) private var mode
    @State private var title = ""
    @State private var whatHappened = ""
    @State private var entries: [ConversionStat] = []
    @State private var problem: String?
    @FocusState private var bodyFocused: Bool

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            CopyText("feedback.sheet.title")
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
            CopyText("feedback.sheet.message")
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .fixedSize(horizontal: false, vertical: true)

            TextField(copy("feedback.sheet.title_placeholder", mode: mode), text: $title)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(copy("feedback.sheet.title_placeholder", mode: mode))

            CopyText("feedback.sheet.body_placeholder")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
            TextEditor(text: $whatHappened)
                .font(Theme.Font.body())
                .frame(height: 88)
                .focused($bodyFocused)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.Colors.hairline))
                .accessibilityLabel(copy("feedback.sheet.body_placeholder", mode: mode))

            CopyText("feedback.sheet.stats_caption")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
            ScrollView {
                Text(verbatim: StatsReport.statsBlock(entries))
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Space.sm)
            }
            .frame(height: 104)
            .background(Theme.Colors.surface)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.Colors.hairline))

            HStack(spacing: Theme.Space.md) {
                if let problem {
                    Text(verbatim: problem)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.accentRedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(copy("import.action.cancel", mode: mode), action: onClose)
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(copy("feedback.sheet.submit", mode: mode), action: submit)
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedTitle.isEmpty)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 480)
        .background(Theme.Colors.canvas)
        .onAppear {
            entries = ConversionStatsStore.application.read()
            // A failure card hands its summary over as a draft. It is cleared once
            // used, so the next open from the Help menu starts from the default title
            // instead of inheriting the last failure.
            if let draft = FeedbackSheetState.shared.draftTitle {
                title = draft
                FeedbackSheetState.shared.draftTitle = nil
            } else if title.isEmpty {
                title = copy("stats.report.title", mode: mode)
            }
            bodyFocused = true
        }
    }

    /// Writes the report and opens the mail client with it attached, then closes.
    /// Mail is where the report is actually sent. A machine with no mail account
    /// keeps the sheet open and says where the file went, rather than closing on
    /// nothing.
    private func submit() {
        guard !trimmedTitle.isEmpty else { return }
        switch ReportMailer.send(title: trimmedTitle, whatHappened: whatHappened, entries: entries) {
        case .composed:
            problem = nil
            onClose()
        case .saved(let url):
            problem = copy("feedback.sheet.no_mail", mode: mode, args: [ReportMailer.address, url.path])
        case .failed:
            problem = copy("feedback.sheet.failed", mode: mode)
        }
    }
}
