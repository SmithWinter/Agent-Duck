import Foundation

/// One executable command, listed by the ⌘K palette (and reusable from the
/// menu bar). `titleKey` is a copy-table key so every surface localizes the
/// same way; `isEnabled` is read when the list renders, so a command greys out
/// instead of disappearing while a run owns the app.
struct PaletteCommand: Identifiable {
    let id: String
    let titleKey: String
    let icon: String
    let isEnabled: () -> Bool
    let run: () -> Void
}

/// The app's commands in one place. Pure matching lives in `matches(_:query:)`
/// so the palette's filtering is testable without a view.
@MainActor
final class CommandRegistry: ObservableObject {
    static let shared = CommandRegistry()

    private init() {}

    /// Case-insensitive substring match on the localized title. An empty or
    /// whitespace-only query matches everything.
    nonisolated static func matches(_ title: String, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return true }
        return title.localizedCaseInsensitiveContains(q)
    }

    nonisolated static func filter(_ commands: [PaletteCommand], titles: [String: String], query: String) -> [PaletteCommand] {
        commands.filter { matches(titles[$0.id] ?? $0.titleKey, query: query) }
    }

    var commands: [PaletteCommand] {
        let vm = ConverterViewModel.shared
        let bulk = BulkActions.shared
        return [
            PaletteCommand(id: "convert", titleKey: "menubar.menu.convert_action", icon: "doc.badge.plus",
                           isEnabled: { vm.canPickInput },
                           run: {
                               MainWindow.show()
                               DispatchQueue.main.async { vm.pickInput(allowBatch: true) }
                           }),
            PaletteCommand(id: "convert-web-store", titleKey: "menubar.menu.convert_web_store", icon: "link.badge.plus",
                           isEnabled: { vm.canPickInput && !SetupFlow.shared.isActive },
                           run: {
                               MainWindow.show()
                               DispatchQueue.main.async { WebStoreLinkSheetState.shared.isPresented = true }
                           }),
            PaletteCommand(id: "resign-all", titleKey: "settings.extensions.list.resign_all", icon: "pencil.and.scribble",
                           isEnabled: { bulk.canResignAll },
                           run: { bulk.resignAll() }),
            PaletteCommand(id: "fix-all", titleKey: "settings.extensions.health.fix_all", icon: "wrench.and.screwdriver",
                           isEnabled: { bulk.canFixAll },
                           run: { bulk.fixAll() }),
            PaletteCommand(id: "export-diagnostics", titleKey: "help.menu.export_diagnostics", icon: "doc.text.magnifyingglass",
                           isEnabled: { true },
                           run: { DiagnosticsExport.save() }),
            PaletteCommand(id: "export-stats", titleKey: "help.menu.export_stats", icon: "chart.bar.doc.horizontal",
                           isEnabled: { true },
                           run: { StatsExport.save() }),
            PaletteCommand(id: "report-problem", titleKey: "help.menu.report_problem", icon: "exclamationmark.bubble",
                           isEnabled: { true },
                           run: {
                               MainWindow.show()
                               DispatchQueue.main.async { FeedbackSheetState.shared.isPresented = true }
                           }),
            PaletteCommand(id: "check-updates", titleKey: "menubar.menu.check_updates", icon: "arrow.triangle.2.circlepath",
                           isEnabled: { true },
                           run: { Updater.shared.checkForUpdates() }),
        ] + SettingsTab.allCases.map { tab in
            PaletteCommand(id: "settings-\(tab.rawValue)", titleKey: tab.copyKey, icon: tab.systemImage,
                           isEnabled: { true },
                           run: {
                               SettingsNavigation.shared.selectedTab = tab
                               SettingsWindowController.show(vm: vm)
                           })
        }
    }

    /// Localized titles keyed by command id, for filtering and display.
    func titles() -> [String: String] {
        let mode = ModeStore.shared.mode
        var out: [String: String] = [:]
        for c in commands { out[c.id] = copy(c.titleKey, mode: mode) }
        return out
    }
}
