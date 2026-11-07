import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Settings → Advanced: the converter engine, developer flags, side-panel and
/// page scripts, and the move to another Mac (IA Tab 3). A flag the installed
/// engine predates is shown disabled, with the engine version it needs.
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
                MigrationSection(vm: vm, history: vm.history)
            }
        }
    }

    private func t(_ key: String) -> String { copy(key, mode: mode) }

    private func supported(_ minimum: String) -> Bool {
        CLIRunner.cliAtLeast(minimum, version: CLIRunner.cliVersion)
    }

    // MARK: - Engine

    private var engineRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: t("settings.advanced.engine.title"),
                        caption: t("settings.advanced.engine.subtitle")) {
                // Reserved width: the version and the repair button sit in one
                // place, and the text column must not move when the engine state changes.
                HStack(spacing: Theme.Space.sm) {
                    Text(verbatim: copy("settings.advanced.engine.pinned", mode: mode,
                                        args: [EnginePin.version]))
                        .font(Theme.Font.mono())
                        .foregroundStyle(Theme.Colors.primary)
                    repairButton
                }
                .frame(minWidth: Self.engineControlsWidth, alignment: .trailing)
            }
            // Progress and state lines sit under the row, so they never widen the controls.
            if let status = engineStatus {
                HStack(spacing: Theme.Space.xxs) {
                    Image(systemName: "gearshape.2")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Colors.primary)
                        .symbolWorking(vm.cliInstalling, reduceMotion: reduceMotion)
                    Text(verbatim: status)
                }
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Space.lg)
                .padding(.bottom, Theme.Space.sm)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: engineStatus)
    }

    /// Reinstalls the pin. Prominent only when the installed engine differs from it.
    @ViewBuilder
    private var repairButton: some View {
        let button = Button(t("settings.advanced.engine.repair")) { vm.repairEngine() }
            .fixedSize()
            .disabled(vm.isRunning || vm.cliInstalling)
        if engineNeedsRepair {
            button.buttonStyle(.raycastPrimary)
        } else {
            button.buttonStyle(.raycastTertiary)
        }
    }

    /// Width reserved for the version and the repair button.
    private static let engineControlsWidth: CGFloat = 180

    private var engineNeedsRepair: Bool { vm.installedVersion != EnginePin.version }

    private var engineStatus: String? {
        if vm.cliInstalling { return t("settings.advanced.engine.installing") }
        guard engineNeedsRepair else { return nil }
        return copy("settings.advanced.engine.mismatch", mode: mode, args: [EnginePin.version])
    }

    // MARK: - Developer

    private var debugRow: some View {
        let title = t("settings.advanced.debug.title")
        return VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: title,
                        caption: t("settings.advanced.debug.subtitle"),
                        toggle: $debugBuild) {
                Toggle(isOn: $debugBuild) {
                    Text(verbatim: title)
                }
                .toggleStyle(GlassToggleStyle(showsLabel: false))
            }
            .disabled(!supported(CLIRunner.Feature.debugBuild))
            needsEngineNote(CLIRunner.Feature.debugBuild)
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
            .disabled(!supported(CLIRunner.Feature.panelQuery))
            HStack {
                Spacer(minLength: Theme.Space.sm)
                TextField("", text: $panelQuery, prompt: Text(verbatim: "?view=sidebar"))
                    .textFieldStyle(GlassTextFieldStyle())
                    .frame(width: 180)
                    .disabled(!overridePanelQuery || !supported(CLIRunner.Feature.panelQuery))
            }
            .padding(.horizontal, Theme.Space.lg)
            .padding(.bottom, Theme.Space.sm)
            needsEngineNote(CLIRunner.Feature.panelQuery)
        }
    }

    private var pageScriptRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: t("settings.advanced.page_script.title"),
                        caption: t("settings.advanced.page_script.subtitle")) {
                Button(t("settings.advanced.page_script.open_folder"), action: openPageScriptsFolder)
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
                    .disabled(!supported(CLIRunner.Feature.pageScript))
            }
            SettingsDivider()
            SettingsRow(title: t("settings.advanced.page_script.label"), caption: pageScriptLabel) {
                HStack(spacing: Theme.Space.sm) {
                    Button(t("settings.advanced.page_script.choose"), action: choosePageScript)
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                        .disabled(!supported(CLIRunner.Feature.pageScript))
                    Button(t("settings.advanced.page_script.clear")) { pageScriptPath = "" }
                        .buttonStyle(.raycastGhost)
                        .fixedSize()
                        .disabled(pageScriptPath.isEmpty)
                }
            }
            needsEngineNote(CLIRunner.Feature.pageScript)
        }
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
        panel.message = T("settings.advanced.page_script.pick_message")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pageScriptPath = url.path
    }

    private func openPageScriptsFolder() {
        let dir = AdvancedConversionSettings.pageScriptsDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    /// The engine version a flag needs, shown only while the installed engine is older.
    @ViewBuilder
    private func needsEngineNote(_ minimum: String) -> some View {
        if !supported(minimum) {
            Text(verbatim: copy("settings.advanced.needs_engine", mode: mode, args: [minimum]))
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.accentYellowText)
                .padding(.horizontal, Theme.Space.lg)
                .padding(.bottom, Theme.Space.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
