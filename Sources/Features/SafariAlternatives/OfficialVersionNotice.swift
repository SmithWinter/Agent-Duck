import SwiftUI
import AppKit

/// Shown on the ready card when the picked extension's maker already ships it
/// for Safari. Doesn't block converting; just makes sure the user knows.
struct OfficialVersionBanner: View {
    let path: String
    let storeId: String?
    @Environment(\.appMode) private var mode
    @State private var alternative: SafariAlternative?

    var body: some View {
        Group {
            if let alternative {
                Button { NSWorkspace.shared.open(alternative.url) } label: {
                    Label(ModeCopy(mode: mode)("official.banner.title", alternative.name), systemImage: "safari")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.primary)
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: path) {
            let known = storeId
            // Deriving the id may unpack the source archive, which blocks the
            // thread it waits on: run it on a thread of its own.
            alternative = try? await ProcessSupervisor.offPool {
                (known ?? ExtensionIdentity.chromeId(forSource: path)).flatMap { SafariAlternatives.lookup(chromeId: $0) }
            }
        }
    }
}

/// The store-page flow converts without the window ever coming forward, so
/// the notice there has to be a question asked before the download starts.
@MainActor
final class OfficialVersionPrompt: ObservableObject {
    static let shared = OfficialVersionPrompt()

    /// Brings the window that hosts the question's sheet to the front. Injectable so
    /// a test can see that a click asked for it without opening a window.
    private let revealWindow: @MainActor () -> Void

    init(revealWindow: @escaping @MainActor () -> Void = { MainWindow.show() }) {
        self.revealWindow = revealWindow
    }

    struct Question: Identifiable {
        let id = UUID()
        let alternative: SafariAlternative
        let convert: () -> Void
    }

    @Published var question: Question?

    /// Chrome ids this session has already asked about, whether the ask came
    /// from the store flow or the local Convert button. Keeps the button from
    /// re-asking about an extension the user just answered; the store flow
    /// still asks on every store click, as it always has.
    private var askedChromeIds: Set<String> = []

    /// The question whose sheet has appeared. The sheet reports it, so a question
    /// that never shows can be told apart from one that is waiting for an answer.
    private(set) var presentedQuestionID: UUID?

    /// How long a question may go unshown before it is dropped. A question that is
    /// never shown would otherwise block every pick, drop and store install.
    private static let presentationDeadline: Duration = .seconds(5)

    /// Calls `convert` straight away unless there's an official version to
    /// mention first.
    func checkBeforeStoreInstall(chromeId: String, convert: @escaping () -> Void) {
        guard let alt = SafariAlternatives.lookup(chromeId: chromeId) else {
            convert()
            return
        }
        // A question is already up. Answering it is the only way forward, so this
        // install goes ahead rather than replacing the pending question — which
        // would drop the conversion that question was holding, silently.
        guard question == nil else {
            convert()
            return
        }
        // The question is a sheet on the main window, which is usually closed
        // when a store click arrives.
        MainWindow.show()
        askedChromeIds.insert(chromeId)
        let asked = Question(alternative: alt, convert: convert)
        question = asked
        Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: Self.presentationDeadline)
            } catch {
                return
            }
            _ = self?.dropIfUnshown(asked.id)
        }
    }

    /// The main Convert button's gate, for an input the user picked and is
    /// about to convert. Asks once per session per extension; an unknown or
    /// already-answered extension goes straight through, and a question that
    /// is up already stays the only thing waiting for an answer. Never blocks
    /// a conversion on missing identity: a nil chrome id converts at once.
    func checkBeforeLocalConvert(chromeId: String?, convert: @escaping () -> Void) {
        // An ask is already up (or waiting to show). Answering it is the only way
        // forward, so the click brings that question back in front of the user
        // instead of being dropped: Convert can be reached from a menu command or a
        // shortcut while the window sits behind another app, and a click that does
        // nothing reads as a broken button.
        guard question == nil else {
            revealWindow()
            return
        }
        guard let chromeId, let alt = SafariAlternatives.lookup(chromeId: chromeId) else {
            convert()
            return
        }
        // Asked once this session: the user's answer stands.
        guard !askedChromeIds.contains(chromeId) else {
            convert()
            return
        }
        askedChromeIds.insert(chromeId)
        // The user just clicked in the visible window; no need to bring it forward.
        let asked = Question(alternative: alt, convert: convert)
        question = asked
        Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: Self.presentationDeadline)
            } catch {
                return
            }
            _ = self?.dropIfUnshown(asked.id)
        }
    }

    /// Called by the question sheet when it appears.
    func questionPresented(_ id: UUID) {
        presentedQuestionID = id
    }

    /// Drops the question `id` when it is still open and no sheet has shown it, so nothing
    /// can answer it and the install does not start. Returns true when it dropped it.
    @discardableResult
    func dropIfUnshown(_ id: UUID) -> Bool {
        guard question?.id == id, presentedQuestionID != id else { return false }
        question = nil
        Announcer.say(T("webstore.error.presentation"))
        return true
    }
}

extension View {
    /// Hosts the store-install question on the main window.
    func officialVersionPrompt() -> some View {
        modifier(OfficialVersionPromptHost())
    }
}

private struct OfficialVersionPromptHost: ViewModifier {
    @ObservedObject private var prompt = OfficialVersionPrompt.shared

    func body(content: Content) -> some View {
        // A background sheet, like the import sheet, so it never competes with
        // the batch queue's sheet for the same presentation slot.
        content.background(
            Color.clear.sheet(item: $prompt.question) { question in
                OfficialVersionSheet(question: question)
            })
    }
}

/// The official-version question: what the maker already ships, and the two
/// ways forward. "Convert Chrome Version Anyway" runs the conversion; the App
/// Store button opens the listing and does not convert.
struct OfficialVersionSheet: View {
    let question: OfficialVersionPrompt.Question

    @Environment(\.appMode) private var mode
    private var t: ModeCopy { ModeCopy(mode: mode) }

    private var isAppStore: Bool {
        question.alternative.url.host == "apps.apple.com"
    }

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            Image(systemName: "star.fill")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Theme.Colors.accentGreen)
                .frame(width: 64, height: 64)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                    .fill(Theme.Colors.accentGreen.opacity(0.14)))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                    .strokeBorder(Theme.Colors.accentGreen, lineWidth: 1.5))
                .padding(.top, Theme.Space.sm)

            Text(verbatim: isAppStore ? t("official.version.headline") : t("official.version.headline_web"))
                .font(Theme.Font.headingMD())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(verbatim: t("official.version.description"))
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Theme.Space.md) {
                Image(systemName: "app.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.Colors.mute)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(verbatim: question.alternative.name)
                        .font(Theme.Font.bodyStrong())
                        .foregroundStyle(Theme.Colors.ink)
                    Text(verbatim: isAppStore ? "Mac App Store" : (question.alternative.url.host ?? ""))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))

            HStack(spacing: Theme.Space.md) {
                Button(t("official.version.action.convert_anyway")) {
                    close()
                    question.convert()
                }
                .buttonStyle(.secondary)
                .frame(maxWidth: .infinity)

                Button(isAppStore ? t("official.version.action.app_store") : t("official.version.action.get_web")) {
                    NSWorkspace.shared.open(question.alternative.url)
                    close()
                }
                .buttonStyle(.primary)
                .frame(maxWidth: .infinity)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xxl)
        .frame(width: 440)
        .background(AmbientBackground())
        .closesOnEscape(close)
        .onAppear { OfficialVersionPrompt.shared.questionPresented(question.id) }
    }

    /// Clears the question, which dismisses the sheet. Esc does the same, and then the store
    /// install that asked the question does not start.
    private func close() {
        OfficialVersionPrompt.shared.question = nil
    }
}
