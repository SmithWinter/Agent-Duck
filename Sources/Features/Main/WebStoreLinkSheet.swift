import SwiftUI

/// Whether the Web Store link sheet is open. The File menu and the main window's
/// button both set it, and the main window presents the sheet.
@MainActor
final class WebStoreLinkSheetState: ObservableObject {
    static let shared = WebStoreLinkSheetState()

    @Published var isPresented = false
}

/// Takes a Chrome Web Store link or a bare extension id, and starts the same
/// install a dropped link starts. A refusal stays on the sheet, so the user can
/// correct the text.
struct WebStoreLinkSheet: View {
    @ObservedObject var vm: ConverterViewModel
    let close: () -> Void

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
                    .foregroundStyle(Theme.Colors.accentRed)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Theme.Space.md) {
                Spacer(minLength: 0)
                Button(copy("import.action.cancel", mode: mode), action: close)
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
        .onAppear { fieldFocused = true }
    }

    /// Parses the field. A valid link starts the install and closes the sheet, which
    /// leaves the main window to show progress. A refusal or a busy app stays here.
    private func convert() {
        switch WebStoreLink.parse(trimmed) {
        case let .success(link):
            guard WebStoreLinkInstall.start(extensionId: link.id, name: link.nameHint, vm: vm) else {
                errorKey = "webstore.error.busy"
                return
            }
            close()
        case let .failure(error):
            errorKey = error.messageKey ?? "webstore.error.invalid"
        }
    }
}
