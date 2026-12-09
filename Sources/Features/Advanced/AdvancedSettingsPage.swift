import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Settings → Advanced: the converter engine, developer flags, side-panel and
/// page scripts, and the move to another Mac (IA Tab 3).
struct AdvancedSettingsPage: View {
    @ObservedObject var vm: ConverterViewModel

    @AppStorage(AdvancedConversionSettings.Key.debugBuild) private var debugBuild = false
    @AppStorage(AdvancedConversionSettings.Key.overridePanelQuery) private var overridePanelQuery = false
    @AppStorage(AdvancedConversionSettings.Key.panelQuery) private var panelQuery = ""
    @AppStorage(AdvancedConversionSettings.Key.pageScriptPath) private var pageScriptPath = ""

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SettingsCard {
                engineRow
                SettingsDivider()
                debugRow
                SettingsDivider()
                warningsRow
            }
            SettingsCard {
                panelQueryRows
                SettingsDivider()
                pageScriptRows
            }
            SettingsCard {
                SettingsSnapshotSection()
            }
            SettingsCard {
                MigrationSection(vm: vm, history: vm.history)
            }
        }
    }

    private func t(_ key: String) -> String { copy(key, mode: mode) }

    // MARK: - Engine

    /// Read-only: the engine is built into the app at the app's own version, so
    /// there is nothing to install, update or repair from here.
    private var engineRow: some View {
        SettingsRow(title: t("settings.advanced.engine.title"),
                    caption: t("settings.advanced.engine.subtitle")) {
            if let version = NativeEngine.version {
                Text(verbatim: copy("settings.advanced.engine.bundled", mode: mode, args: [version]))
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.primary)
            } else {
                Text(verbatim: t("settings.advanced.engine.missing"))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.accentYellowText)
            }
        }
    }

    // MARK: - Developer

    private var debugRow: some View {
        let title = t("settings.advanced.debug.title")
        return SettingsRow(title: title,
                           caption: t("settings.advanced.debug.subtitle"),
                           toggle: $debugBuild) {
            Toggle(isOn: $debugBuild) {
                Text(verbatim: title)
            }
            .toggleStyle(GlassToggleStyle(showsLabel: false))
        }
    }

    private var warningsRow: some View {
        let title = t("settings.advanced.warnings.title")
        return SettingsRow(title: title,
                           caption: t("settings.advanced.warnings.ignore_adhoc"),
                           toggle: $vm.adhocAcknowledged) {
            Toggle(isOn: $vm.adhocAcknowledged) {
                Text(verbatim: title)
            }
            .toggleStyle(GlassToggleStyle(showsLabel: false))
        }
    }

    // MARK: - Side panel and page scripts

    private var panelQueryRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            let title = t("settings.advanced.panel_query.title")
            SettingsRow(title: title,
                        caption: t("settings.advanced.panel_query.subtitle"),
                        toggle: $overridePanelQuery) {
                Toggle(isOn: $overridePanelQuery) {
                    Text(verbatim: title)
                }
                .toggleStyle(GlassToggleStyle(showsLabel: false))
            }
            // The field is a row of its own, labelled and captioned like every
            // other dependent row in Settings, and only while the override is on:
            // a bare field pushed to the right edge read as unrelated to the switch
            // above it.
            if overridePanelQuery {
                SettingsRow(title: t("settings.advanced.panel_query.field"),
                            caption: t("settings.advanced.panel_query.example")) {
                    TextField("", text: $panelQuery, prompt: Text(verbatim: "?view=sidebar"))
                        .textFieldStyle(.glass)
                        .accessibilityLabel(t("settings.advanced.panel_query.field"))
                        .frame(width: 180)
                }
                .transition(.opacity)
            }
        }
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                   value: overridePanelQuery)
    }

    private var pageScriptRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: t("settings.advanced.page_script.title"),
                        caption: pageScriptsFolderCaption) {
                Button(t("settings.advanced.page_script.open_folder"), action: openPageScriptsFolder)
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
            }
            SettingsDivider()
            SettingsRow(title: t("settings.advanced.page_script.label"), caption: pageScriptLabel) {
                HStack(spacing: Theme.Space.sm) {
                    Button(t("settings.advanced.page_script.choose"), action: choosePageScript)
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                    Button(t("settings.advanced.page_script.clear")) { pageScriptPath = "" }
                        .buttonStyle(.raycastGhost)
                        .fixedSize()
                        .disabled(pageScriptPath.isEmpty)
                }
            }
        }
    }

    /// The subtitle names the folder the engine actually reads, rendered with
    /// `~` for the home directory rather than hardcoded, so it never names a
    /// folder the app is not using. When the resolved folder is the pre-rename
    /// one, its old path must not be printed, so a generic caption is shown.
    private var pageScriptsFolderCaption: String {
        let dir = AdvancedConversionSettings.pageScriptsDirectory
        let home = FileManager.default.homeDirectoryForCurrentUser
        if AdvancedConversionSettings.isLegacyPageScriptsDirectory(dir, home: home) {
            return copy("settings.advanced.page_script.subtitle_legacy", mode: mode)
        }
        let tilde = (dir.path as NSString).abbreviatingWithTildeInPath
        return copy("settings.advanced.page_script.subtitle", mode: mode, args: [tilde])
    }

    private var pageScriptMissing: Bool {
        !pageScriptPath.isEmpty && !FileManager.default.fileExists(atPath: pageScriptPath)
    }

    private var pageScriptLabel: String {
        if pageScriptPath.isEmpty { return t("settings.advanced.page_script.none") }
        let name = URL(fileURLWithPath: pageScriptPath).lastPathComponent
        return pageScriptMissing
            ? copy("settings.advanced.page_script.missing", mode: mode, args: [name])
            : name
    }

    private func choosePageScript() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = UTType(filenameExtension: "js").map { [$0] } ?? []
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = t("settings.advanced.page_script.pick_message")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pageScriptPath = url.path
    }

    private func openPageScriptsFolder() {
        let dir = AdvancedConversionSettings.pageScriptsDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }
}
