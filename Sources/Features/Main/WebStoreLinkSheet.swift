import SwiftUI
import AppKit

extension ChromeExtensionID: Identifiable {
    var id: String { rawValue }
}

/// The Web Store sheets' state, shared by the File menu, the main window's button and
/// a paste. A sheet accepts a link and closes. The install starts from the window's
/// `onDismiss`, once the sheet has gone, so two sheets never compete for the window.
@MainActor
final class WebStoreLinkSheetState: ObservableObject {
    static let shared = WebStoreLinkSheetState()

    /// The link sheet, opened from File or the action row.
    @Published var isPresented = false
    /// A bare id a paste asked to install, waiting on its confirmation sheet.
    @Published var confirming: ChromeExtensionID?
    /// The link a sheet accepted, until the window takes it.
    private var accepted: WebStoreLink?

    /// Records the accepted link and closes whichever sheet is showing.
    func accept(_ link: WebStoreLink) {
        accepted = link
        isPresented = false
        confirming = nil
    }

    /// The accepted link, returned once. Nil when no sheet accepted one.
    func takeAccepted() -> WebStoreLink? {
        defer { accepted = nil }
        return accepted
    }
}

/// Takes a Chrome Web Store link or a bare extension id. An accepted link closes the
/// sheet, and the window starts the install after that. A refusal stays on the sheet,
/// so the user can correct the text.
struct WebStoreLinkSheet: View {
    @ObservedObject var vm: ConverterViewModel
    let onAccept: (WebStoreLink) -> Void
    let onCancel: () -> Void

    @Environment(\.appMode) private var mode
    @FocusState private var fieldFocused: Bool
    @State private var text = ""
    /// The copy key of the refusal shown under the field. nil when there is none.
    @State private var errorKey: String?

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            CopyText("webstore.sheet.title")
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
            CopyText("webstore.sheet.message")
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .fixedSize(horizontal: false, vertical: true)

            TextField(copy("webstore.sheet.placeholder", mode: mode), text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit(convert)
                .accessibilityLabel(copy("webstore.sheet.placeholder", mode: mode))
                .onChange(of: text) { _ in errorKey = nil }

            if let errorKey {
                Text(verbatim: copy(errorKey, mode: mode))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.accentRedText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Theme.Space.md) {
                Spacer(minLength: 0)
                Button(copy("import.action.cancel", mode: mode), action: onCancel)
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(copy("webstore.sheet.convert", mode: mode), action: convert)
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 440)
        .background(Theme.Colors.canvas)
        .onAppear {
            prefillFromClipboard()
            fieldFocused = true
        }
    }

    /// Checks the field. A valid link is accepted, and the sheet closes. An empty field
    /// does nothing, and a refusal or a busy app stays here with its message.
    private func convert() {
        guard !trimmed.isEmpty else { return }
        switch WebStoreLink.parse(trimmed) {
        case let .success(link):
            guard WebStoreLinkInstall.canStart(vm) else {
                show("webstore.error.busy")
                return
            }
            onAccept(link)
        case let .failure(error):
            show(error.messageKey ?? "webstore.error.invalid")
        }
    }

    /// Shows a refusal under the field and says it to VoiceOver.
    private func show(_ key: String) {
        errorKey = key
        Announcer.say(copy(key, mode: mode))
    }

    /// Fills the field from the clipboard when it holds a Web Store link. A bare id is left
    /// for the user to type, so the field never guesses at one.
    private func prefillFromClipboard() {
        guard text.isEmpty,
              let clip = NSPasteboard.general.string(forType: .string)?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              case .success = WebStoreLink.parse(clip),
              WebStoreLink.looksLikeAddress(clip) else { return }
        text = clip
    }
}

/// Asks before a pasted bare extension id is installed. Install starts the install,
/// Cancel leaves everything as it was.
struct WebStoreInstallConfirmSheet: View {
    let id: ChromeExtensionID
    let onInstall: () -> Void
    let onCancel: () -> Void

    @Environment(\.appMode) private var mode

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            CopyText("webstore.confirm.title", NSString(string: id.rawValue))
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Theme.Space.md) {
                Spacer(minLength: 0)
                Button(copy("import.action.cancel", mode: mode), action: onCancel)
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(copy("webstore.confirm.install", mode: mode), action: onInstall)
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 440)
        .background(Theme.Colors.canvas)
    }
}
