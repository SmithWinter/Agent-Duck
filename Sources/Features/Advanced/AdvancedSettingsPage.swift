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
    /// "You're on the latest" after a manual engine check, cleared on a timer so
    /// it doesn't linger as permanent chrome.
    @State private var engineUpToDate = false
    /// True only between a click on Check and that check finishing, so background
    /// checks never trigger the inline confirmation.
    @State private var engineCheckRequested = false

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
        .onChange(of: vm.updateChecking) { checking in
            if !checking { engineCheckFinished() }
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
                // Reserved width: the version and the check or update button swap
                // with the engine state, and the text column must not move when they do.
                HStack(spacing: Theme.Space.sm) {
                    Text(verbatim: vm.installedVersion)
                        .font(Theme.Font.mono())
                        .foregroundStyle(Theme.Colors.primary)
                    if vm.updateAvailable {
                        Button(t("settings.advanced.engine.update_now")) { vm.updateCLI() }
                            .buttonStyle(.raycastPrimary)
                            .fixedSize()
                            .disabled(vm.isRunning)
                    } else {
                        Button(t("settings.advanced.engine.check"), action: checkEngine)
                            .buttonStyle(.raycastTertiary)
                            .fixedSize()
                            .disabled(vm.updateChecking || vm.cliInstalling || vm.isRunning)
                    }
                }
                .frame(minWidth: Self.engineControlsWidth, alignment: .trailing)
            }
            // Progress and state lines sit under the row, so they never widen the controls.
            if let status = engineStatus {
                HStack(spacing: Theme.Space.xxs) {
                    Image(systemName: "gearshape.2")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Colors.primary)
                        .symbolWorking(vm.cliInstalling || vm.updateChecking, reduceMotion: reduceMotion)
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

    /// Width reserved for the version and the engine button, in either state.
    private static let engineControlsWidth: CGFloat = 180

    private var engineStatus: String? {
        if vm.cliInstalling { return t("settings.advanced.engine.installing") }
        if vm.updateChecking { return t("settings.advanced.engine.checking") }
        if vm.updateAvailable { return t("settings.advanced.engine.update_available") }
        return engineUpToDate ? t("settings.advanced.engine.up_to_date") : nil
    }

    /// Manual engine check. `vm.checkForUpdates()` installs a newer engine on its
    /// own, so "up to date" is confirmed when the check finishes with nothing available.
    private func checkEngine() {
        guard !vm.updateChecking, !vm.isRunning else { return }
        engineUpToDate = false
        engineCheckRequested = true
        vm.checkForUpdates()
    }

    /// Shows the confirmation briefly, then clears it.
    private func engineCheckFinished() {
        guard engineCheckRequested else { return }
        engineCheckRequested = false
        guard !vm.updateAvailable else { return }
        engineUpToDate = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { engineUpToDate = false }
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
