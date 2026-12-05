import AppIntents
import Foundation

/// Shortcuts actions.
struct ShortcutsError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { LocalizedStringResource(stringLiteral: message) }

    static let notReady = ShortcutsError(message: String(localized: "Agent Duck isn't ready yet. Open it once, then run the shortcut again."))
    static let busy = ShortcutsError(message: String(localized: "Agent Duck is busy converting something else."))
    static let unfinished = ShortcutsError(message: String(localized: "The conversion didn't finish."))
}

/// Refuses a conversion shortcut while another run owns the engine. The CLI runs
/// one process at a time, so a second run would queue behind it and never start.
@MainActor
private func requireIdle() throws {
    let vm = ConverterViewModel.shared
    guard !ConversionQueue.shared.isRunning, !vm.isRunning else { throw ShortcutsError.busy }
}

/// Runs `item` through the batch queue — the same path a drop takes, so signing
/// and history behave the same — and waits for the batch to end. Returns the
/// installed app's name on success.
@MainActor
private func convertAndWait(_ item: QueueItem) async throws -> String {
    let queue = ConversionQueue.shared
    // A refused start leaves any previous batch's rows in place, so the result
    // must be found by this item's id, never by position.
    guard queue.start([item], vm: ConverterViewModel.shared) else { throw ShortcutsError.busy }
    // The batch drives the window; wait it out so the shortcut can act on the result.
    // A batch parked on the signing question is pending, not finished.
    while queue.isBatchPendingOrRunning {
        try await Task.sleep(nanoseconds: 500_000_000)
    }
    guard let done = queue.items.first(where: { $0.id == item.id }) else { throw ShortcutsError.notReady }
    switch done.status {
    case .done:
        return done.installedPath ?? done.name
    case let .failed(why), let .skipped(why):
        throw ShortcutsError(message: why.isEmpty ? ShortcutsError.unfinished.message : why)
    default:
        throw ShortcutsError.unfinished
    }
}

struct ConvertExtensionIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert Chrome Extension"
    static var description = IntentDescription("Converts a Chrome extension (.zip or .crx) and installs it in Safari. Waits until it's done.")
    static var openAppWhenRun = true

    @Parameter(title: "Extension", supportedTypeIdentifiers: ["public.zip-archive", "public.data", "public.folder"])
    var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        try requireIdle()
        let url = try localCopy(of: file)
        // The queue sheet and the signing question live on the main window,
        // which is closed if the app is sitting in the menu bar.
        MainWindow.show()
        // Building the queue item reads the manifest, extracting the archive when
        // the source is one — that blocks the thread it waits on, so it must not
        // run on the main actor this intent performs on.
        let item = try await ProcessSupervisor.offPool { QueueItem.file(url) }
        return .result(value: try await convertAndWait(item))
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

/// Downloads a package from a web address and converts it. For a Chrome Web Store
/// extension the store's own install path is better — it carries the store id, so
/// the extension keeps updating — but a project's release archive or a
/// self-hosted package only has a link.
struct ConvertFromLinkIntent: AppIntent {
    static var title: LocalizedStringResource = "Convert Extension from a Link"
    static var description = IntentDescription("Downloads a .zip or .crx from a web address and converts it into a Safari extension. Waits until it's done.")
    static var openAppWhenRun = true

    @Parameter(title: "Link", description: "An http or https address that serves a .zip or .crx file.")
    var link: URL

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard ExtensionDownload.isWebAddress(link) else {
            throw ShortcutsError(message: String(localized: "That link isn't a web address. Use one that starts with http:// or https://."))
        }
        try requireIdle()
        MainWindow.show()
        // The download and the archive read both block; neither may run on the
        // main actor this intent performs on.
        let package = try await ExtensionDownload.download(from: link)
        let item = try await ProcessSupervisor.offPool { QueueItem.file(package) }
        return .result(value: try await convertAndWait(item))
    }
}

/// What the re-sign shortcut does once it owns the app: repair every extension
/// the monitor flagged, and answer how many came out fixed. It runs the window's
/// own Fix all path — the same plan, the same per-record repair, the same
/// `bulkStatus` claim — so the two cannot drift apart again.
@MainActor
enum ResignShortcut {
    /// What a shortcut-driven fix-all ended with: how many records came out fixed,
    /// and each failure by name and error, so the intent can say which extension
    /// failed instead of reporting only a count.
    struct Outcome {
        let fixed: Int
        let failures: [(name: String, error: Error)]

        var summary: String { ResignShortcut.summary(fixed: fixed, failures: failures) }
    }

    /// The spoken result of a fix-all: the fixed count, then one clause per failed
    /// record. Pure, so tests pin the wording.
    nonisolated static func summary(fixed: Int, failures: [(name: String, error: Error)]) -> String {
        var parts: [String] = []
        if fixed > 0 {
            parts.append(String(localized: "Fixed \(fixed) extensions.",
                                comment: "Shortcut result: how many extensions the fix-all repaired."))
        }
        for failure in failures {
            parts.append(String(localized: "\(failure.name) failed: \(failure.error.localizedDescription)",
                                comment: "Shortcut result: one clause per extension that could not be repaired, with its name and error."))
        }
        if parts.isEmpty {
            return String(localized: "Nothing needed fixing.",
                          comment: "Shortcut result when the fix-all found no flagged extensions.")
        }
        return parts.joined(separator: " ")
    }

    /// Repairs `plan` and answers the outcome. Throws `ShortcutsError.busy`
    /// when another run already owns the bundles; a plan with nothing in it
    /// answers an empty outcome without claiming anything.
    static func run(bulk: BulkActions, plan: [BulkActions.FixTarget]) async throws -> Outcome {
        guard !plan.isEmpty else { return Outcome(fixed: 0, failures: []) }
        guard bulk.canRunFix(plan) else { throw ShortcutsError.busy }
        let result = await bulk.runFixPlan(plan)
        ExtensionHealthMonitor.shared.scan()
        return Outcome(fixed: result.fixed, failures: result.failures)
    }
}

/// Re-signs the extensions the health monitor flagged, one after another, and
/// reports how many came out signed — and, spoken aloud, which ones failed and why.
/// Runs the same plan and the same per-record repair the window's own Fix All does,
/// so the results and the notifications match.
struct ResignExtensionsIntent: AppIntent {
    static var title: LocalizedStringResource = "Re-sign Extensions That Need Attention"
    static var description = IntentDescription("Re-signs every converted extension Safari has flagged, so it loads again. Waits until the re-signs are done.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let bulk = BulkActions.shared
        ExtensionHealthMonitor.shared.scan()
        let plan = BulkActions.fixPlan(records: bulk.records,
                                       issues: ExtensionHealthMonitor.shared.issues)
        let outcome = try await ResignShortcut.run(bulk: bulk, plan: plan)
        return .result(value: outcome.fixed, dialog: IntentDialog("\(outcome.summary)"))
    }
}

/// The settings pages a shortcut can ask for.
enum SettingsPageChoice: String, AppEnum {
    case general, extensions, advanced, about

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Settings Page")
    static var caseDisplayRepresentations: [SettingsPageChoice: DisplayRepresentation] = [
        .general: DisplayRepresentation(title: "General"),
        .extensions: DisplayRepresentation(title: "Extensions"),
        .advanced: DisplayRepresentation(title: "Advanced"),
        .about: DisplayRepresentation(title: "About"),
    ]

    /// The page this choice opens in the window.
    var tab: SettingsTab {
        switch self {
        case .general: return .general
        case .extensions: return .extensions
        case .advanced: return .advanced
        case .about: return .about
        }
    }
}

struct OpenSettingsIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Agent Duck Settings"
    static var description = IntentDescription("Opens Agent Duck's settings window, on the page you pick.")
    static var openAppWhenRun = true

    @Parameter(title: "Page", default: .general)
    var page: SettingsPageChoice

    @MainActor
    func perform() async throws -> some IntentResult {
        HealthNotifications.openSettings(page.tab)
        return .result()
    }
}

/// The conversions the history holds, newest first, as readable lines. Read-only,
/// so the shortcut can ask without the window coming forward.
struct ShowConversionHistoryIntent: AppIntent {
    static var title: LocalizedStringResource = "Show Conversion History"
    static var description = IntentDescription("Returns the extensions Agent Duck converted, newest first.")

    /// How many records to return. The history keeps up to 200.
    @Parameter(title: "How Many", default: 10, inclusiveRange: (lowerBound: 1, upperBound: 50))
    var limit: Int

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let style = Date.RelativeFormatStyle(presentation: .named).locale(AppLanguage.locale)
        let lines = ConverterViewModel.shared.history.records.prefix(limit).map { record in
            "\(record.name) — \(record.date.formatted(style))"
        }
        return .result(value: Array(lines))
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
        AppShortcut(intent: ConvertExtensionIntent(),
                    phrases: ["Convert an extension with \(.applicationName)"])
        AppShortcut(intent: ConvertFromLinkIntent(),
                    phrases: ["Convert an extension link with \(.applicationName)"])
        AppShortcut(intent: ResignExtensionsIntent(),
                    phrases: ["Fix my \(.applicationName) extensions"])
        AppShortcut(intent: OpenSettingsIntent(),
                    phrases: ["Open \(.applicationName) settings"])
        AppShortcut(intent: ShowConversionHistoryIntent(),
                    phrases: ["Show my \(.applicationName) history"])
    }
}
