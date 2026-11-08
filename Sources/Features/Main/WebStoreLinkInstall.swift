import SwiftUI

/// A message the main window shows once as an alert, for a finished download that
/// could not be converted.
struct WebStoreNotice: Equatable {
    let title: String
    let message: String
}

/// Whether a Chrome Web Store download is in flight, and the task that runs it. The
/// main window shows its progress card, with Cancel, and refuses other flows until
/// the download lands.
@MainActor
final class WebStoreDownloadState: ObservableObject {
    static let shared = WebStoreDownloadState()

    @Published private(set) var isDownloading = false
    /// A download that finished but could not be converted. The main window shows it
    /// as an alert and clears it.
    @Published var notice: WebStoreNotice?

    private var task: Task<Void, Never>?

    /// Sets the flag without a download task. Tests use it to hold the window in its
    /// downloading state.
    func setDownloading(_ value: Bool) {
        isDownloading = value
    }

    /// Runs one download. `work` clears the flag through `finish()` on every path.
    func begin(_ work: @escaping @MainActor () async -> Void) {
        isDownloading = true
        task = Task { @MainActor in await work() }
    }

    /// Cancels the download in flight. The work sees the cancellation and ends on its own path.
    func cancel() {
        task?.cancel()
    }

    func finish() {
        isDownloading = false
        task = nil
    }

    /// Shows a refusal as an alert, and says it to VoiceOver.
    func report(_ notice: WebStoreNotice) {
        self.notice = notice
        Announcer.say([notice.title, notice.message].joined(separator: ". "))
    }
}

/// Starts a store install the user asked for inside the app. It runs the same
/// download and convert path the store page uses, but the user started it here,
/// so it stays in the visible window and needs no install token.
@MainActor
enum WebStoreLinkInstall {
    /// Whether a new store install may start now. These are the same conditions
    /// that make the store-page URL wait behind a run, a batch, a download or an
    /// open question. `vm.isBusy` covers the in-app download.
    static func canStart(_ vm: ConverterViewModel) -> Bool {
        guard [.idle, .done, .failed].contains(vm.phase) else { return false }
        return !vm.isBusy
            && !vm.cliInstalling
            && !ConversionQueue.shared.isRunning
            && !InstallProgressBridge.shared.downloading
            && OfficialVersionPrompt.shared.question == nil
    }

    /// Starts the install and returns true. When something is already busy, it
    /// starts nothing and returns false, and the caller shows its busy behavior.
    @discardableResult
    static func start(extensionId: ChromeExtensionID, name: String?, vm: ConverterViewModel) -> Bool {
        guard canStart(vm) else { return false }
        // Asks first when the store has an official Safari version, as the store
        // page's install does. Otherwise the convert closure runs at once.
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: extensionId.rawValue) {
            MainWindow.show()
            vm.resetUserFlow()
            InstallProgressBridge.shared.downloading = true
            VibeduckApp.downloadAndConvert(extensionId: extensionId, displayName: name, vm: vm)
        }
        return true
    }
}

/// The main window's card while a store download runs. The download's own
/// progress is not measured, so the card shows an indeterminate spinner, and Cancel
/// stops the download.
struct WebStoreDownloadCard: View {
    @Environment(\.appMode) private var mode

    var body: some View {
        VStack(spacing: Theme.Space.md) {
            ProgressView()
                .controlSize(.small)
                // The spinner has no value to read, so its label says what it is for.
                .accessibilityLabel(copy("webstore.download.title", mode: mode))
            VStack(spacing: Theme.Space.xxs) {
                CopyText("webstore.download.title")
                    .font(Theme.Font.headingSM())
                    .foregroundStyle(Theme.Colors.ink)
                    .multilineTextAlignment(.center)
                CopyText("webstore.download.subtitle")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .multilineTextAlignment(.center)
            }
            Button { WebStoreDownloadState.shared.cancel() } label: {
                CopyText("import.action.cancel")
            }
            .buttonStyle(.secondary)
        }
    }
}
