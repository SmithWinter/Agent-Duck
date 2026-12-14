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
/// submitting posts it to the maintainer's form endpoint. Nothing leaves the Mac
/// until the user presses the button, and the app runs no server of its own: a
/// report goes to that endpoint, nowhere else.
struct FeedbackSheet: View {
    let onClose: () -> Void

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var title = ""
    @State private var whatHappened = ""
    @State private var entries: [ConversionStat] = []
    @State private var problem: String?
    @State private var isSending = false
    @State private var showsFullReport = false
    @FocusState private var bodyFocused: Bool

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            CopyText("feedback.sheet.title")
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)

            // The form scrolls between the title and the buttons: expanding the full
            // report adds 160 pt, and a multi-line send failure adds more, which used
            // to push the buttons past the bottom of a 13-inch screen.
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.md) {
                    CopyText("feedback.sheet.message")
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.mute)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField(copy("feedback.sheet.title_placeholder", mode: mode), text: $title)
                        .textFieldStyle(.glass)
                        .accessibilityLabel(copy("feedback.sheet.title_placeholder", mode: mode))

                    CopyText("feedback.sheet.body_placeholder")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                    TextEditor(text: $whatHappened)
                        .font(Theme.Font.body())
                        .frame(height: 88)
                        .focused($bodyFocused)
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                            .strokeBorder(Theme.Colors.hairline))
                        .accessibilityLabel(copy("feedback.sheet.body_placeholder", mode: mode))

                    CopyText("feedback.sheet.stats_caption")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                    // One scroll region per sheet: the outer scroller owns the
                    // wheel everywhere, so no bounded inner scroller can swallow
                    // it and leave the reader with a middle that does not move.
                    Text(verbatim: StatsReport.statsBlock(entries))
                        .font(Theme.Font.mono())
                        .foregroundStyle(Theme.Colors.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.sm)
                        .frame(height: 104, alignment: .topLeading)
                        .clipped()
                    .background(Theme.Colors.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                        .strokeBorder(Theme.Colors.hairline))

                    // The stats block above is only part of what is posted: the payload
                    // also carries the whole diagnostics report, which names every
                    // converted extension and includes the log. Showing the exact string
                    // that will be sent — not a rebuild of it — is the only way the
                    // caption above can be true. Collapsed by default so the sheet still
                    // fits a 13-inch screen.
                    DisclosureGroup(isExpanded: $showsFullReport) {
                        Text(verbatim: DiagnosticsExport.report(DiagnosticsExport.liveInput()))
                            .font(Theme.Font.mono())
                            .foregroundStyle(Theme.Colors.body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Theme.Space.sm)
                            .frame(height: 160, alignment: .topLeading)
                            .clipped()
                        .background(Theme.Colors.surface)
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                            .strokeBorder(Theme.Colors.hairline))
                    } label: {
                        CopyText("feedback.sheet.full_report_label")
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // A send that did not go through puts the reason on a line of its own,
            // above the buttons: a saved-report path is long, and a full-width line
            // keeps it readable and selectable without squeezing the buttons.
            if let problem {
                Text(verbatim: problem)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.accentRedText)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 4)))
            }
            HStack(spacing: Theme.Space.md) {
                Spacer(minLength: 0)
                Button(copy("import.action.cancel", mode: mode), action: onClose)
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(copy(isSending ? "report.send.sending" : "feedback.sheet.submit", mode: mode),
                       action: submit)
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedTitle.isEmpty || isSending)
            }
            .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: problem)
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

    /// Posts the report to the form endpoint, then closes. A send that does not go
    /// through keeps the sheet open and writes the report to disk instead, so the
    /// user is left with a file rather than with nothing.
    private func submit() {
        guard !trimmedTitle.isEmpty, !isSending else { return }
        isSending = true
        problem = nil
        Task {
            let outcome = await ReportUploader.upload(title: trimmedTitle,
                                                      whatHappened: whatHappened,
                                                      entries: entries)
            isSending = false
            switch outcome {
            case .sent:
                onClose()
            case .failed, .notConfigured:
                // The endpoint is filled in, so `notConfigured` cannot happen here;
                // if it ever does, the report is still worth keeping.
                saveInstead()
            }
        }
    }

    /// The fallback: the report on disk, and the path in the sheet.
    private func saveInstead() {
        let text = ReportStore.text(title: trimmedTitle,
                                    whatHappened: whatHappened,
                                    entries: entries,
                                    report: DiagnosticsExport.report(DiagnosticsExport.liveInput()))
        switch ReportStore.write(text) {
        case .saved(let url):
            problem = copy("report.send.failed_saved", mode: mode, args: [url.path])
        case .failed:
            problem = copy("feedback.sheet.failed", mode: mode)
        }
        // The sheet spells the fallback out in text; VoiceOver hears it too, so the
        // saved report does not pass by in silence for someone using the keyboard.
        if let problem {
            Announcer.say(problem)
        }
    }
}
