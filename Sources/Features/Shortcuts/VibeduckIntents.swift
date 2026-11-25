import AppIntents
import Foundation

/// Shortcuts actions.
struct ShortcutsError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { LocalizedStringResource(stringLiteral: message) }

    static let notReady = ShortcutsError(message: String(localized: "Agent Duck isn't ready yet. Open it once, then run the shortcut again."))
}

struct ConvertExtensionIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert Chrome Extension"
    static var description = IntentDescription("Converts a Chrome extension (.zip or .crx) and installs it in Safari. Waits until it's done.")
    static var openAppWhenRun = true

    @Parameter(title: "Extension", supportedTypeIdentifiers: ["public.zip-archive", "public.data", "public.folder"])
    var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let vm = ConverterViewModel.shared
        let queue = ConversionQueue.shared
        guard !queue.isRunning, !vm.isRunning else {
            throw ShortcutsError(message: String(localized: "Agent Duck is busy converting something else."))
        }
        let url = try localCopy(of: file)
        // The queue sheet and the signing question live on the main window,
        // which is closed if the app is sitting in the menu bar.
        MainWindow.show()
        // Building the queue item reads the manifest, extracting the archive when
        // the source is one — that blocks the thread it waits on, so it must not
        // run on the main actor this intent performs on.
        let item = try await ProcessSupervisor.offPool { QueueItem.file(url) }
        queue.start([item], vm: vm)
        // The batch drives the window; wait it out so the shortcut can act on
        // the result.
        while queue.isRunning {
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        guard let item = queue.items.first else { throw ShortcutsError.notReady }
        switch item.status {
        case .done:
            return .result(value: item.installedPath ?? item.name)
        case let .failed(why), let .skipped(why):
            throw ShortcutsError(message: why.isEmpty ? String(localized: "The conversion didn't finish.") : why)
        default:
            throw ShortcutsError(message: String(localized: "The conversion didn't finish."))
        }
    }

    /// Shortcuts may hand over bytes rather than a path (a file from another
    /// action); give those a real file with the original name.
    private func localCopy(of file: IntentFile) throws -> URL {
        if let url = file.fileURL, FileManager.default.fileExists(atPath: url.path) { return url }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-shortcut-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(ShortcutFileName.sanitized(file.filename))
        try file.data.write(to: dest)
        return dest
    }
}

/// The file name a Shortcuts hand-off is written under. The name comes from the
/// shortcut, so only its last path component is kept: a name like
/// "../../LaunchAgents/x.plist" must not steer the write out of the temporary
/// folder.
enum ShortcutFileName {
    /// Used when the hand-off carries no usable name.
    static let fallback = "extension.zip"

    static func sanitized(_ raw: String) -> String {
        let last = (raw as NSString).lastPathComponent
        guard !last.isEmpty, last != ".", last != ".." else { return fallback }
        let name = SafeName.fileName(last)
        // SafeName's own fallback means the component held nothing usable (a bare
        // separator, only dots), so the file gets the fallback name instead.
        return name == SafeName.fallback ? fallback : name
    }
}

struct ListConvertedExtensionsIntent: AppIntent {
    static var title: LocalizedStringResource = "List Converted Extensions"
    static var description = IntentDescription("Returns the names of the extensions Agent Duck has installed in Safari.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let history = ConverterViewModel.shared.history
        let installed = history.records.filter { rec in
            rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
        }
        return .result(value: installed.map(\.name))
    }
}

struct VibeduckShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ListConvertedExtensionsIntent(),
                    phrases: ["List my \(.applicationName) extensions"])
    }
}
