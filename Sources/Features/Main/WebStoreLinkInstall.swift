import SwiftUI

/// Whether a Chrome Web Store download is in flight. The main window shows its
/// progress card and refuses other flows until the download lands.
@MainActor
final class WebStoreDownloadState: ObservableObject {
    static let shared = WebStoreDownloadState()

    @Published private(set) var isDownloading = false

    func setDownloading(_ value: Bool) {
        isDownloading = value
    }
}

/// Starts a store install the user asked for inside the app. It runs the same
/// download and convert path the store page uses, but the user started it here,
/// so it stays in the visible window and needs no install token.
@MainActor
enum WebStoreLinkInstall {
    /// Whether a new store install may start now. These are the same conditions
    /// that make the store-page URL wait behind a run, a batch, a download or an
    /// open question.
    static func canStart(_ vm: ConverterViewModel) -> Bool {
        guard [.idle, .done, .failed].contains(vm.phase) else { return false }
        return !vm.isBusy
            && !vm.cliInstalling
            && !ConversionQueue.shared.isRunning
            && !WebStoreDownloadState.shared.isDownloading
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
/// progress is not measured, so the card shows an indeterminate spinner.
struct WebStoreDownloadCard: View {
    var body: some View {
        VStack(spacing: Theme.Space.md) {
            ProgressView().controlSize(.small)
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
        }
    }
}
