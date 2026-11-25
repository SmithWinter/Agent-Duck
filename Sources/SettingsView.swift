import SwiftUI
import AppKit

/// The pages in the Settings sidebar.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, extensions, advanced, about

    var id: Self { self }

    var copyKey: String { "settings.tab.\(rawValue)" }

    var systemImage: String {
        switch self {
        case .general:    return "gearshape"
        case .extensions: return "puzzlepiece.extension"
        case .advanced:   return "wrench.and.screwdriver"
        case .about:      return "info.circle"
        }
    }
}

/// Which page is showing. Shared so other code can open Settings on a page.
@MainActor
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var selectedTab: SettingsTab? = .general
}

struct SettingsView: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject private var history: ConversionHistory
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var navigation = SettingsNavigation.shared
    @ObservedObject private var healthMonitor = ExtensionHealthMonitor.shared
    @ObservedObject private var certificate = CertificateExpiryMonitor.shared
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the next conversion signs with: the best team, ad-hoc, or a named team.
    /// Stored as the string SigningSelection reads rather than an index, so a team
    /// detected or lost under it never shifts the choice onto a different team.
    @AppStorage("signingSelection") private var signingSelection = SigningSelection.autoRaw

    /// Back/forward through the pages visited, like System Settings.
    @State private var visited: [SettingsTab] = [.general]
    @State private var visitedIndex = 0
    @State private var steppingThroughHistory = false
    /// Signature state per converted extension, computed off the main thread and
    /// refreshed when the row appears or after it is re-signed.
    @State private var health: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
    /// Rows with a re-sign in flight; their menu becomes a spinner.
    @State private var resigningIDs: Set<ConversionRecord.ID> = []
    /// 0…1 progress of the re-sign currently running, for the sheet's percent loader.
    @State private var resignProgress: Double = 0
    /// "Re-signing 2 of 6…" while Re-sign all or Fix all runs.
    @State private var bulkStatus: String?
    /// True while the Safari extension is being registered again.
    @State private var reinstallingSafariExtension = false
    /// The language picked in General; differs from the running one until relaunch.
    @State private var language = AppLanguage.current
    @State private var languageChanged = false
    /// The extension whose dossier is open, and the one awaiting removal confirmation.
    @State private var detailID: ConversionRecord.ID?
    @State private var pendingRemovalID: ConversionRecord.ID?
    @State private var showingCertificateDialog = false
    /// Set once this visit has offered the expiry sheet. The General banner waits
    /// for the next visit, so a visit shows one of the two, never both.
    @State private var certificateSheetOffered = false
    /// The extension whose store check is running, and the result it leaves behind.
    @State private var checkingStoreID: ConversionRecord.ID?
    @State private var storeCheckStatus: String?
    /// The extension list's search text and its "needs attention" filter.
    @State private var query = ""
    @State private var onlyProblems = false
    /// Runs the one-off store checks from the extension menu.
    private let storeChecker: ExtensionUpdater

    init(vm: ConverterViewModel) {
        self.vm = vm
        _history = ObservedObject(wrappedValue: vm.history)
        // The view model already runs an updater for this history, and a second one
        // would archive and stamp the same records from two places.
        storeChecker = ExtensionUpdater.forHistory(vm.history)
        // The page the window opens on is where the history starts. Seeding it with
        // General regardless made Back point at a page never visited, and left
        // Forward dead after the first step away from the page the user arrived on.
        _visited = State(initialValue: [SettingsNavigation.shared.selectedTab ?? .general])
    }

    private var activeTab: SettingsTab { navigation.selectedTab ?? .general }

    /// The narrowest an extension row's name and subtitle column may get before its pill and menu wrap.
    private static let rowTextMinWidth: CGFloat = 280
    /// Width reserved for the store button's pill and button, in either state.
    private static let storeControlsWidth: CGFloat = 232
    /// Width reserved for the Safari reinstall button, so its spinner doesn't shift the text.
    private static let reinstallControlWidth: CGFloat = 48

    private func t(_ key: String) -> String { copy(key, mode: mode) }

    private var pageAnimation: Animation? {
        Theme.Motion.pick(.easeOut(duration: 0.18), reduceMotion: reduceMotion)
    }

    private var bannerTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            sidebar
                .navigationSplitViewColumnWidth(min: 190, ideal: 190, max: 190)
                .removingSidebarToggle()
        } detail: {
            page(activeTab)
                .navigationTitle(t(activeTab.copyKey))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .animation(pageAnimation, value: activeTab)
        }
        .navigationTitle(t("settings.window.title"))
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 680, minHeight: 520)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(visitedIndex == 0)
                    .help(t("settings.nav.back"))
                    .accessibilityLabel(t("settings.nav.back"))
                Button { step(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(visitedIndex >= visited.count - 1)
                    .help(t("settings.nav.forward"))
                    .accessibilityLabel(t("settings.nav.forward"))
            }
        }
        .onChange(of: navigation.selectedTab) { _ in recordVisit() }
        .onChange(of: certificate.status) { _ in presentCertificateDialogIfNeeded() }
        .sheet(isPresented: $showingCertificateDialog) {
            CertificateExpiryDialog(
                status: certificate.status,
                later: {
                    CertificateExpiryDialog.remindLater()
                    showingCertificateDialog = false
                },
                openXcode: {
                    CertificateExpiryDialog.openXcode()
                    showingCertificateDialog = false
                })
        }
        .sheet(isPresented: Binding(get: { detailRecord != nil },
                                    set: { if !$0 { detailID = nil } })) {
            if let rec = detailRecord {
                ExtensionDetailSheet(record: rec, isBusy: resignBusy,
                                     resignProgress: resigningIDs.contains(rec.id) ? resignProgress : nil,
                                     resign: { resignOne(rec) },
                                     close: { detailID = nil })
            }
        }
        .sheet(isPresented: Binding(get: { pendingRemovalRecord != nil },
                                    set: { if !$0 { pendingRemovalID = nil } })) {
            if let rec = pendingRemovalRecord {
                UninstallConfirmSheet(name: rec.name,
                                      cancel: { pendingRemovalID = nil },
                                      remove: { remove(rec) })
            }
        }
        // Settings can be the first window a menu-bar-resident launch ever
        // shows, so the store-button state can't rely on the launch hook.
        .task {
            vm.refreshStoreButton()
            certificateSheetOffered = false
            presentCertificateDialogIfNeeded()
        }
    }

    private var sidebar: some View {
        // Clicking empty sidebar space or cmd-clicking the selected row would
        // clear the selection; keep the current page instead.
        List(selection: Binding(get: { navigation.selectedTab },
                                set: { if let tab = $0 { navigation.selectedTab = tab } })) {
            ForEach(SettingsTab.allCases) { tab in
                sidebarRow(tab).tag(tab)
            }
        }
        .listStyle(.sidebar)
        .softScrollEdges()
    }

    /// A sidebar entry. In agent mode the selected entry gets the teal accent
    /// line on its leading edge and a badge at its trailing edge (design-system §6.2).
    private func sidebarRow(_ tab: SettingsTab) -> some View {
        let selected = activeTab == tab
        let marked = mode == .agent && selected
        return HStack(spacing: Theme.Space.sm) {
            Label(t(tab.copyKey), systemImage: tab.systemImage)
            if marked {
                Spacer(minLength: Theme.Space.xs)
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Colors.primary)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .leading) {
            if marked {
                Capsule()
                    .fill(Theme.Colors.primary)
                    .frame(width: 3)
                    .padding(.vertical, Theme.Space.xs)
                    .offset(x: -Theme.Space.md)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.lg) {
                switch tab {
                case .general:    generalPage
                case .extensions: extensionsPage
                case .advanced:   AdvancedSettingsPage(vm: vm)
                case .about:      AboutSettingsPage()
                }
            }
            // System Settings' rhythm: one readable column, not cards stretched
            // across whatever width the window happens to be.
            .frame(maxWidth: 560, alignment: .leading)
            .padding(Theme.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background {
            ZStack {
                Theme.Colors.canvas
                if mode == .agent {
                    SettingsGridTexture()
                }
            }
        }
        // A page of its own, so switching pages doesn't keep the last scroll offset.
        .id(tab)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: 6)))
    }

    // MARK: - Page history

    private func step(_ delta: Int) {
        let target = visitedIndex + delta
        guard visited.indices.contains(target) else { return }
        steppingThroughHistory = true
        visitedIndex = target
        navigation.selectedTab = visited[target]
        DispatchQueue.main.async { steppingThroughHistory = false }
    }

    private func recordVisit() {
        guard !steppingThroughHistory, let tab = navigation.selectedTab, visited[visitedIndex] != tab else { return }
        visited = Array(visited.prefix(visitedIndex + 1)) + [tab]
        visitedIndex = visited.count - 1
    }

    // MARK: - General

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            if let notice = certificateNotice, !certificateSheetOffered {
                CertificateBanner(notice: notice, busy: resignBusy, resignAll: resignAll)
                    .transition(bannerTransition)
            }
            SettingsCard {
                languageRow
                SettingsDivider()
                updatesRows
                SettingsDivider()
                setupRow
            }
            SettingsCard {
                signingSection
            }
            SettingsCard(tint: mode == .agent ? Theme.Colors.primary : nil) {
                agentModeRow
            }
            SettingsCard {
                feedbackRow
            }
        }
    }

    /// The report form lives on the main window, so this brings that window up and
    /// opens the sheet over it. Settings is its own window, and a sheet presented
    /// there would be a second copy of the same form.
    private var feedbackRow: some View {
        SettingsRow(title: t("settings.general.feedback.title"),
                    caption: t("settings.general.feedback.subtitle")) {
            Button(t("settings.general.feedback.action")) {
                MainWindow.show()
                // Off this pass, so the window is up before the sheet opens over it.
                DispatchQueue.main.async { FeedbackSheetState.shared.isPresented = true }
            }
            .buttonStyle(.raycastTertiary)
            .fixedSize()
        }
    }

    /// The interface language. A segmented control, so the choice is always visible
    /// and never opens a popup that could overlap its card.
    private var languageRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: t("settings.general.language.title"),
                        caption: t("settings.general.language.subtitle")) {
                Picker(t("settings.general.language.title"), selection: $language) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(verbatim: option.label).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            if languageChanged {
                SettingsRow(title: t("settings.general.language.restart_note")) {
                    Button(t("settings.general.language.restart_now")) { AppRelaunch.relaunch() }
                        .buttonStyle(.raycastPrimary)
                        .fixedSize()
                        .disabled(vm.isRunning)
                }
            }
        }
        .onChange(of: language) { choice in
            choice.apply()
            languageChanged = choice != AppLanguage.launchedWith
        }
    }

    /// What the next conversion signs with. A popup rather than a segmented
    /// control: the middle rows are the teams this Mac can sign with, and that
    /// list changes with the keychain, while the two named choices stay fixed.
    private var signingSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: t("settings.signing.title")) {
                Picker(t("settings.signing.title"), selection: $signingSelection) {
                    Text(verbatim: t("settings.signing.auto"))
                        .tag(SigningSelection.autoRaw)
                    ForEach(vm.signingTeams) { team in
                        Text(verbatim: signingTeamLabel(team)).tag(team.id)
                    }
                    // A stored team id the keychain no longer answers to still
                    // needs its row, or the menu would render nothing selected.
                    // The resolver signs with the best team in that case.
                    if case .team(let id) = SigningSelection(raw: signingSelection),
                       !vm.signingTeams.contains(where: { $0.id == id }) {
                        Text(verbatim: copy("settings.signing.team", mode: mode, args: [id]))
                            .tag(id)
                    }
                    Text(verbatim: t("settings.signing.adhoc"))
                        .tag(SigningSelection.adhocRaw)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
            SettingsDivider()
            SettingsRow(title: t("settings.signing.note"),
                        titleFont: Theme.Font.caption(),
                        titleColor: Theme.Colors.mute) {
                EmptyView()
            }
        }
    }

    /// A team row: the id the engine gets as `--team`, and which kind of
    /// membership it is where the keychain could tell them apart.
    private func signingTeamLabel(_ team: SigningAccount.Team) -> String {
        let name = copy("settings.signing.team", mode: mode, args: [team.id])
        switch team.account {
        case .paid?: return "\(name) · \(t("settings.signing.paid"))"
        case .free?: return "\(name) · \(t("settings.signing.free"))"
        case nil:   return name
        }
    }

    /// Sparkle's automatic check, and the manual check with the version it reports.
    /// Sparkle presents its own progress and "you're up to date" window.
    private var updatesRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            let title = t("settings.general.updates.title")
            SettingsRow(title: title,
                        caption: t("settings.general.updates.auto"),
                        toggle: autoUpdatesBinding) {
                Toggle(isOn: autoUpdatesBinding) {
                    Text(verbatim: title)
                }
                .toggleStyle(GlassToggleStyle(showsLabel: false))
            }
            let betaTitle = t("settings.general.updates.beta.title")
            SettingsRow(title: betaTitle,
                        caption: betaCaption,
                        toggle: betaBinding) {
                Toggle(isOn: betaBinding) {
                    Text(verbatim: betaTitle)
                }
                .toggleStyle(GlassToggleStyle(showsLabel: false))
                .disabled(Updater.isDevBuild)
            }
            SettingsRow(title: copy("settings.general.updates.version", mode: mode, args: [appVersion]),
                        titleFont: Theme.Font.mono(),
                        titleColor: Theme.Colors.body) {
                Button(t("settings.general.updates.check_now")) { updater.checkForUpdates() }
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
                    .disabled(!updater.canCheckForUpdates)
            }
        }
    }

    private var betaBinding: Binding<Bool> {
        Binding(get: { updater.betaChannel }, set: { updater.betaChannel = $0 })
    }

    /// What the channel does, in the state the user is in. A beta build is not
    /// downgraded when the channel goes off, so the caption says what replaces it
    /// instead of promising an immediate return to the official build.
    private var betaCaption: String {
        t(updater.betaChannel
            ? "settings.general.updates.beta.caption_on"
            : "settings.general.updates.beta.caption_off")
    }

    private var autoUpdatesBinding: Binding<Bool> {
        Binding(get: { updater.automaticallyChecksForUpdates },
                set: { updater.automaticallyChecksForUpdates = $0 })
    }

    private var setupRow: some View {
        SettingsRow(title: t("settings.general.setup.title"),
                    caption: t("settings.general.setup.subtitle")) {
            Button(t("settings.general.setup.rerun")) {
                SetupFlow.shared.start()
                MainWindow.show()
            }
            .buttonStyle(.raycastTertiary)
            .fixedSize()
            .disabled(vm.isRunning || ConversionQueue.shared.isRunning)
        }
    }

    /// Always visible, so either mode can be switched on or off from here. It is
    /// live: the view re-renders in the new mode with no relaunch.
    private var agentModeRow: some View {
        let title = t("settings.general.agentmode.title")
        return SettingsRow(title: title,
                           caption: t("settings.general.agentmode.subtitle"),
                           titleColor: mode == .agent ? Theme.Colors.primary : Theme.Colors.ink,
                           toggle: agentModeBinding) {
            Toggle(isOn: agentModeBinding) {
                Text(verbatim: title)
            }
            .toggleStyle(GlassToggleStyle(showsLabel: false))
        }
    }

    private var agentModeBinding: Binding<Bool> {
        Binding(get: { mode == .agent }, set: { setAgentMode($0) })
    }

    /// Turns Agent mode on or off. The view re-renders in the new mode at once.
    /// AgentModeCoordinator plays the suit-up moment and its sounds when turning
    /// on, and the suit-down moment when turning off.
    private func setAgentMode(_ on: Bool) {
        withAnimation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion)) {
            ModeStore.shared.set(on ? .agent : .standard)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    // MARK: - Extensions

    private var extensionsPage: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            if !healthItems.isEmpty {
                HealthBanner(items: healthItems, progress: bulkStatus,
                             progressValue: bulkStatus == nil ? nil : resignProgress,
                             busy: resignBusy, fixAll: fixAll)
                    .transition(bannerTransition)
            }
            storeCard
            extensionsCard
        }
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: healthItems.map(\.id))
    }

    /// The bundled Safari extension that adds an Add-to-Safari button to
    /// Chrome Web Store pages. Safari ships it off, so this card is its
    /// permanent home: state, the switch, and (once on) a store shortcut.
    private var storeCard: some View {
        let enabled = vm.storeButtonEnabled == true
        return SettingsCard {
            SettingsRow(title: t("settings.extensions.store_button.title"),
                        caption: t("settings.extensions.store_button.subtitle")) {
                // The pill and button change width with the store state. Reserving
                // the wider state keeps the text column from re-wrapping when it flips.
                HStack(spacing: Theme.Space.sm) {
                    SettingsPill(text: enabled
                                    ? t("settings.extensions.store_button.status_on")
                                    : t("settings.extensions.store_button.status_off"),
                                 tint: enabled ? Theme.Colors.accentGreen : Theme.Colors.mute,
                                 symbol: enabled ? "checkmark.circle.fill" : "circle")
                    if enabled {
                        Button(t("settings.extensions.store_button.open_store")) { StoreButton.openWebStore() }
                            .buttonStyle(.raycastTertiary)
                            .fixedSize()
                    } else {
                        Button(t("settings.extensions.store_button.turn_on")) { StoreButton.openSafariSettings() }
                            .buttonStyle(.raycastPrimary)
                            .fixedSize()
                    }
                }
                .symbolBounce(enabled, reduceMotion: reduceMotion)
                .frame(minWidth: Self.storeControlsWidth, alignment: .trailing)
            }
            SettingsDivider()
            SettingsRow(title: t("settings.extensions.store_button.reinstall"),
                        caption: t("settings.extensions.store_button.reinstall_hint")) {
                Group {
                    if reinstallingSafariExtension {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button { reinstallSafariExtension() } label: {
                            Image(systemName: "arrow.clockwise.circle")
                        }
                        .buttonStyle(.raycastTertiary)
                        .help(t("settings.extensions.store_button.reinstall"))
                        .accessibilityLabel(t("settings.extensions.store_button.reinstall"))
                    }
                }
                .frame(minWidth: Self.reinstallControlWidth, alignment: .trailing)
            }
            SettingsDivider()
            let title = t("settings.extensions.store_updates.weekly")
            SettingsRow(title: title,
                        caption: t("settings.extensions.store_updates.caption"),
                        toggle: $vm.autoUpdate) {
                Toggle(isOn: $vm.autoUpdate) {
                    Text(verbatim: title)
                }
                .toggleStyle(GlassToggleStyle(showsLabel: false))
            }
        }
        .onChange(of: vm.autoUpdate) { _ in vm.startAutoUpdate() }
    }

    /// Converted extensions, one row each. A click opens the dossier; the trailing
    /// menu holds the row actions.
    private var extensionsCard: some View {
        SettingsCard {
            SettingsRow(title: copy("settings.extensions.list.count", mode: mode, args: [history.records.count])) {
                if !history.records.isEmpty {
                    Button(t("settings.extensions.list.resign_all"), action: resignAll)
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                        .disabled(resignBusy)
                }
            }
            // Search and the "needs attention" filter, above the rows they narrow.
            if !history.records.isEmpty {
                SettingsDivider()
                HStack(spacing: Theme.Space.sm) {
                    TextField(t("search.extensions.placeholder"), text: $query)
                        .textFieldStyle(.roundedBorder)
                    Toggle(t("search.extensions.problems"), isOn: $onlyProblems)
                        .toggleStyle(.button)
                        .controlSize(.small)
                }
                .padding(.horizontal, Theme.Space.lg)
                .padding(.vertical, Theme.Space.sm)
            }
            // Progress lines under the row, so the header's width never changes mid-run.
            if let bulkStatus {
                statusLine(bulkStatus, progress: resignProgress)
            }
            if let storeCheckStatus {
                statusLine(storeCheckStatus)
            }
            if history.records.isEmpty {
                SettingsDivider()
                Text(verbatim: t("settings.extensions.list.empty"))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.vertical, Theme.Space.md)
            } else if filteredRecords.isEmpty {
                SettingsDivider()
                // An empty query here means the "needs attention" switch found
                // nothing, so the message names that instead of quoting "".
                Text(verbatim: query.isEmpty
                     ? copy("search.extensions.none_flagged", mode: mode)
                     : copy("search.extensions.empty", mode: mode, args: [query]))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.vertical, Theme.Space.md)
            } else {
                ForEach(filteredRecords) { rec in
                    extensionRow(rec)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: filteredRecords.map(\.id))
    }

    /// A progress or result line under the extensions header.
    private func statusLine(_ text: String, progress: Double? = nil) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: text)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let progress {
                PercentLoader(progress: progress)
            }
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.bottom, Theme.Space.sm)
    }

    /// The records with the ones the health monitor flagged first. Each group keeps
    /// its history order, so a row doesn't move when nothing about it changes.
    private var recordsProblemsFirst: [ConversionRecord] {
        history.records.enumerated().sorted { lhs, rhs in
            let lhsFlagged = healthMonitor.issues[lhs.element.id] != nil
            let rhsFlagged = healthMonitor.issues[rhs.element.id] != nil
            if lhsFlagged != rhsFlagged { return lhsFlagged }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// `recordsProblemsFirst` after the user's search and filter.
    private var filteredRecords: [ConversionRecord] {
        ExtensionListFilter.apply(recordsProblemsFirst,
                                  query: query,
                                  onlyProblems: onlyProblems,
                                  issues: healthMonitor.issues)
    }

    private func extensionRow(_ rec: ConversionRecord) -> some View {
        let state = healthMonitor.issues[rec.id] ?? health[rec.id] ?? .ok
        let installed = rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
        return VStack(spacing: 0) {
            SettingsDivider()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: Theme.Space.md) {
                    extensionIdentity(rec, state: state, installed: installed)
                        .frame(minWidth: Self.rowTextMinWidth, idealWidth: Self.rowTextMinWidth,
                               maxWidth: .infinity, alignment: .leading)
                    extensionTrailing(rec, state: state, installed: installed)
                        .fixedSize()
                }
                VStack(alignment: .leading, spacing: Theme.Space.sm) {
                    extensionIdentity(rec, state: state, installed: installed)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: Theme.Space.sm) {
                        extensionTrailing(rec, state: state, installed: installed)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, Theme.Space.lg)
            .padding(.vertical, Theme.Space.sm)
        }
        .task(id: rec.installedPath) { await refreshHealth(rec) }
    }

    /// The icon, name and subtitle. The whole identity is a button that opens the dossier.
    private func extensionIdentity(_ rec: ConversionRecord, state: ExtensionResigner.Health,
                                   installed: Bool) -> some View {
        Button { detailID = rec.id } label: {
            HStack(spacing: Theme.Space.md) {
                HistoryIcon(iconData: rec.iconData,
                            monogram: rec.name.first.map(String.init)?.uppercased() ?? "?")
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: rec.name)
                        .font(Theme.Font.bodyStrong())
                        .foregroundStyle(Theme.Colors.ink)
                        .lineLimit(1).truncationMode(.middle)
                    Text(verbatim: rowSubtitle(rec, state: state, installed: installed))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .lineLimit(1).truncationMode(.middle)
                    if rec.lastUpdateFailed == true {
                        Text(verbatim: t("settings.extensions.row.update_failed"))
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.accentYellowText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The state pill and the row menu, or a spinner while this row re-signs.
    private func extensionTrailing(_ rec: ConversionRecord, state: ExtensionResigner.Health,
                                   installed: Bool) -> some View {
        HStack(spacing: Theme.Space.sm) {
            if resigningIDs.contains(rec.id) {
                ProgressView()
                    .controlSize(.small)
            } else {
                if installed {
                    ExtensionHealthPill(health: state)
                        .animation(.easeInOut(duration: 0.2), value: state)
                }
                extensionMenu(rec, installed: installed)
            }
        }
    }

    /// The subtitle: the version, then the signature in words when it is team-signed.
    /// A missing app says so here, since its row has no state pill to show it.
    private func rowSubtitle(_ rec: ConversionRecord, state: ExtensionResigner.Health, installed: Bool) -> String {
        let version = rec.version.map { "v\($0)" } ?? t("settings.extensions.row.version_unknown")
        if !installed {
            return "\(version) • \(t("settings.extensions.row.missing_app"))"
        }
        guard state == .ok else { return version }
        return "\(version) • \(t("settings.extensions.row.signed_via"))"
    }

    private func extensionMenu(_ rec: ConversionRecord, installed: Bool) -> some View {
        Menu {
            Button(t("settings.extensions.row.details")) { detailID = rec.id }
            if rec.storeId != nil {
                Button(t("settings.extensions.row.check_store")) { checkStore(rec) }
                    .disabled(resignBusy || checkingStoreID != nil)
            }
            Divider()
            if installed {
                Button(t("settings.extensions.row.resign")) { resignOne(rec) }
                    .disabled(resignBusy)
                Button(t("settings.extensions.row.reveal")) { reveal(rec) }
            }
            if rec.debug == true, DebugLog.isAvailable {
                Button(t("settings.extensions.row.debug_log")) {
                    Task { await DebugLog.open(rec) }
                }
            }
            Divider()
            Button(t("settings.extensions.row.remove"), role: .destructive) {
                pendingRemovalID = rec.id
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 15))
                .foregroundStyle(Theme.Colors.mute)
                // The icon is 15 pt; the click target is the 28 pt square around it.
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(t("settings.extensions.row.more"))
        .accessibilityLabel(t("settings.extensions.row.more"))
    }

    private func reveal(_ rec: ConversionRecord) {
        guard let path = rec.installedPath else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// Checks the store for one install now and leaves the result under the header.
    private func checkStore(_ rec: ConversionRecord) {
        guard checkingStoreID == nil else { return }
        checkingStoreID = rec.id
        storeCheckStatus = copy("settings.extensions.check.checking", mode: mode,
                                args: [NSString(string: rec.name)])
        Task {
            let outcome = await storeChecker.checkNow(rec)
            checkingStoreID = nil
            storeCheckStatus = storeCheckMessage(outcome, name: rec.name)
        }
    }

    /// The result line for one store check. Every failure says the installed
    /// version still works, since that is what the user needs to know.
    private func storeCheckMessage(_ outcome: ExtensionUpdater.StoreCheck?, name: String) -> String {
        let nameArg = NSString(string: name)
        switch outcome {
        case .upToDate:
            return copy("settings.extensions.check.up_to_date", mode: mode, args: [nameArg])
        case let .updated(version):
            return copy("settings.extensions.check.updated", mode: mode,
                        args: [nameArg, NSString(string: version)])
        case .unreachable:
            return t("settings.extensions.check.unreachable")
        case .cancelled:
            return copy("settings.extensions.check.cancelled", mode: mode, args: [nameArg])
        case .failed, nil:
            return copy("settings.extensions.check.failed", mode: mode, args: [nameArg])
        }
    }

    /// The record whose dossier is open. Looked up each time, so the sheet shows the
    /// latest state after a re-sign and goes blank if the record is removed.
    private var detailRecord: ConversionRecord? {
        detailID.flatMap { id in history.records.first { $0.id == id } }
    }

    private var pendingRemovalRecord: ConversionRecord? {
        pendingRemovalID.flatMap { id in history.records.first { $0.id == id } }
    }

    /// Removal runs once the user confirms. It deletes the app, its Safari
    /// registration and the archived source.
    private func remove(_ rec: ConversionRecord) {
        pendingRemovalID = nil
        history.remove(rec)
    }

    // MARK: - Certificate dialog

    /// Shows the expiry sheet when the certificate is within 30 days or expired,
    /// unless the user chose "Remind Me Later" within the last day.
    private func presentCertificateDialogIfNeeded() {
        switch certificate.status {
        case .expiringSoon, .expired:
            break
        case .noCertificate, .ok:
            showingCertificateDialog = false
            return
        }
        if let until = UserDefaults.standard.object(forKey: CertificateExpiryDialog.snoozeKey) as? Date,
           until > Date() {
            return
        }
        showingCertificateDialog = true
        certificateSheetOffered = true
    }

    // MARK: - Re-signing and fixing

    /// Computes a record's signature state off the main thread. A record whose app
    /// is gone clears its state rather than reporting it as unsigned. The read runs
    /// `pluginkit`, which blocks the thread it waits on, so it takes a thread of its
    /// own: one parked pool thread per row would leave nothing to run the rest of
    /// the page, a re-sign included.
    private func refreshHealth(_ rec: ConversionRecord) async {
        guard let path = rec.installedPath, FileManager.default.fileExists(atPath: path) else {
            health[rec.id] = nil
            return
        }
        // A read that was stopped before it answered leaves the row without a
        // verdict rather than reporting it healthy.
        guard let state = try? await ProcessSupervisor.offPool({ ExtensionResigner.health(appPath: path) }) else {
            return
        }
        health[rec.id] = state
    }

    /// Any re-sign in progress, single or bulk. Only one runs at a time, since
    /// two codesign passes over the same bundle would race.
    private var resignBusy: Bool {
        bulkStatus != nil || !resigningIDs.isEmpty
    }

    /// The General page notice for the certificate, if one applies. A renewal comes
    /// first: re-signing with the new certificate settles the old one's expiry too.
    private var certificateNotice: CertificateBanner.Notice? {
        if certificate.renewalPending { return .renewed }
        switch certificate.status {
        case .expiringSoon(let days, let expires): return .expiring(days: days, expires: expires)
        case .expired(let expires): return .expired(expires: expires)
        case .noCertificate, .ok: return nil
        }
    }

    /// The banner's rows: every installed extension the monitor flagged, in history order.
    private var healthItems: [ExtensionIssueItem] {
        history.records.compactMap { rec in
            healthMonitor.issues[rec.id].map { ExtensionIssueItem(id: rec.id, name: rec.name, health: $0) }
        }
    }

    /// How one re-sign ended. `adHoc` means it succeeded without an Apple
    /// Development certificate, which Safari only accepts with unsigned extensions allowed.
    private enum ResignOutcome {
        case signed
        case adHoc
        case failed(Error)
    }

    /// Re-signs one record and refreshes its health. The caller decides how to report it.
    /// `progressRange` maps the record's own 0…1 progress into the run's overall 0…1,
    /// so a bulk run can show one continuous loader across all its rows.
    private func resignRecord(_ rec: ConversionRecord, progressRange: Range<Double> = 0.0..<1.0) async -> ResignOutcome {
        resigningIDs.insert(rec.id)
        resignProgress = progressRange.lowerBound
        let span = progressRange.upperBound - progressRange.lowerBound
        let outcome: ResignOutcome
        do {
            outcome = try await history.resign(rec, progress: { value in
                Task { @MainActor in self.resignProgress = progressRange.lowerBound + value * span }
            }) ? .adHoc : .signed
        } catch {
            outcome = .failed(error)
        }
        resigningIDs.remove(rec.id)
        // Read the row's health after the run, not inside it: a check that answers
        // slowly must not hold the run on the record it has just finished, which is
        // a percent loader frozen at the last step of the first record.
        Task { await refreshHealth(rec) }
        return outcome
    }

    /// The slice of an overall 0…1 run that record `index` of `count` occupies, so
    /// one continuous loader covers a bulk re-sign instead of one bar per row.
    /// An empty list maps to the whole run rather than dividing by it: `0 / 0` is a
    /// not-a-number, and a range built from one poisons every percentage after it.
    static func bulkRange(index: Int, count: Int) -> Range<Double> {
        guard count > 0 else { return 0.0..<1.0 }
        let total = Double(count)
        return Double(index) / total ..< Double(index + 1) / total
    }

    private func resignOne(_ rec: ConversionRecord) {
        guard !resignBusy else { return }
        // Claim the run synchronously, before the task's first hop: the guard above
        // reads resignBusy, and without an insert here a second click in that window
        // would start a second codesign pass over the same bundle.
        resigningIDs.insert(rec.id)
        Task {
            let outcome = await resignRecord(rec)
            ExtensionHealthMonitor.shared.scan()
            switch outcome {
            case .signed:
                break
            case .adHoc:
                ResignReport.adHocNotice(name: rec.name)
            case .failed(let error):
                ResignReport.failure(name: rec.name, error: error)
            }
        }
    }

    /// Re-signs every record whose installed app is still on disk, one at a time,
    /// and reports how many worked and which did not.
    private func resignAll() {
        let targets = history.records.filter { rec in
            rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
        }
        guard !resignBusy, !targets.isEmpty else { return }
        // Claim the run before the task starts: `bulkStatus` is what makes
        // `resignBusy` true, and a click that lands before the task's first pass
        // would otherwise read the flag as clear and start a second pass over the
        // same bundles, two codesigns deep, on the same files.
        bulkStatus = copy("settings.extensions.list.resigning", mode: mode, args: [1, targets.count])
        Task {
            var signed = 0
            var adHoc = 0
            var failures: [(name: String, error: Error)] = []
            for (index, rec) in targets.enumerated() {
                bulkStatus = copy("settings.extensions.list.resigning", mode: mode, args: [index + 1, targets.count])
                let range = Self.bulkRange(index: index, count: targets.count)
                switch await resignRecord(rec, progressRange: range) {
                case .signed: signed += 1
                case .adHoc: adHoc += 1
                case .failed(let error): failures.append((rec.name, error))
                }
            }
            bulkStatus = nil
            // Only a run that put the new certificate on every extension retires the renewal notice.
            if failures.isEmpty, adHoc == 0 {
                CertificateExpiryMonitor.shared.renewalResigned()
            }
            ExtensionHealthMonitor.shared.scan()
            ResignReport.summary(signed: signed, adHoc: adHoc, failures: failures)
        }
    }

    /// Repairs every extension the monitor flagged, one at a time. A signature
    /// problem is re-signed, and a registration problem is registered again. Only
    /// failures are reported, and then the monitor rescans so the banner shows what is left.
    private func fixAll() {
        let issues = healthMonitor.issues
        let targets = history.records.filter { issues[$0.id] != nil }
        guard !resignBusy, !targets.isEmpty else { return }
        // Claimed before the task starts, for the same reason `resignAll` does.
        bulkStatus = copy("settings.extensions.health.progress", mode: mode, args: [1, targets.count])
        Task {
            var failures: [(name: String, error: Error)] = []
            for (index, rec) in targets.enumerated() {
                bulkStatus = copy("settings.extensions.health.progress", mode: mode, args: [index + 1, targets.count])
                let range = Self.bulkRange(index: index, count: targets.count)
                if issues[rec.id] == .notRegistered {
                    do {
                        try await registerRecord(rec)
                        resignProgress = range.upperBound
                    } catch {
                        failures.append((rec.name, error))
                    }
                } else if case .failed(let error) = await resignRecord(rec, progressRange: range) {
                    failures.append((rec.name, error))
                }
            }
            bulkStatus = nil
            ResignReport.fixFailures(failures)
            ExtensionHealthMonitor.shared.scan()
        }
    }

    /// Registers one record's extensions with Safari again. The row shows a spinner meanwhile.
    private func registerRecord(_ rec: ConversionRecord) async throws {
        guard let path = rec.installedPath else { return }
        resigningIDs.insert(rec.id)
        defer { resigningIDs.remove(rec.id) }
        try await ExtensionResigner.register(appPath: path)
        await refreshHealth(rec)
    }

    /// Registers the app's extension again, then opens Safari's Extensions page
    /// and refreshes the store-button state. Safari's page opens even after a
    /// failure so the user can see where the extension stands.
    private func reinstallSafariExtension() {
        guard !reinstallingSafariExtension else { return }
        reinstallingSafariExtension = true
        Task {
            let failures = await SafariExtensionReinstaller.reinstall(appPath: Bundle.main.bundlePath)
            reinstallingSafariExtension = false
            StoreButton.openSafariSettings()
            vm.refreshStoreButton()
            ExtensionHealthMonitor.shared.scan()
            if !failures.isEmpty {
                SafariExtensionReinstaller.showFailures(failures)
            }
        }
    }
}

// MARK: - Settings building blocks

/// A Settings card: a hairline-bordered glass surface holding stacked rows. Callers
/// place `SettingsRow`s and `SettingsDivider`s inside it. `tint` adds the Agent-mode
/// wash without changing the card's geometry.
struct SettingsCard<Content: View>: View {
    var tint: Color?
    @ViewBuilder var content: () -> Content

    init(tint: Color? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.tint = tint
        self.content = content
    }

    var body: some View {
        RaycastCard(padding: 0, glass: true) {
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background {
            if let tint {
                RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                    .fill(tint.opacity(0.06))
            }
        }
    }
}

/// One row in a Settings card: a title with an optional caption, and a trailing
/// control. The row is at least 44 pt tall, the spec's standard height.
///
/// The text keeps at least `textMinWidth` beside the controls. When the controls
/// are too wide for that (two buttons, a pill and a button), they move under the
/// text instead of squeezing it into a column of single words.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var caption: String?
    var titleFont: Font = Theme.Font.bodyStrong()
    var titleColor: Color = Theme.Colors.ink
    /// The switch this row controls. A click on the title flips it. The switch
    /// stays the keyboard and VoiceOver path, so the title is hidden from
    /// accessibility to avoid a second, duplicate stop with the same name.
    var toggle: Binding<Bool>? = nil
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var textMinWidth: CGFloat { 280 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Theme.Space.md) {
                text
                    .frame(minWidth: Self.textMinWidth, idealWidth: Self.textMinWidth,
                           maxWidth: .infinity, alignment: .leading)
                trailing()
                    .fixedSize()
            }
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                text
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Theme.Space.sm) {
                    trailing()
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            titleView
            if let caption {
                Text(verbatim: caption)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var titleView: some View {
        let label = Text(verbatim: title)
            .font(titleFont)
            .foregroundStyle(titleColor)
            .fixedSize(horizontal: false, vertical: true)
        if let toggle {
            Button {
                withAnimation(Theme.Motion.pick(.spring(response: 0.25, dampingFraction: 0.75),
                                                reduceMotion: reduceMotion)) {
                    toggle.wrappedValue.toggle()
                }
            } label: {
                label
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        } else {
            label
        }
    }
}

/// The hairline between rows of a card.
struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.Colors.hairlineSoft)
            .frame(height: 1)
    }
}

/// A tinted capsule that states a store or engine condition.
private struct SettingsPill: View {
    let text: String
    let tint: Color
    let symbol: String

    var body: some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: symbol)
        }
        .font(Theme.Font.caption())
        .foregroundStyle(tint)
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 20)
        .background(Capsule().fill(tint.opacity(0.15)))
        .fixedSize()
    }
}

/// The 24 pt tactical grid drawn behind the Settings pages in Agent mode. It is
/// static, so it adds no redraw at idle.
private struct SettingsGridTexture: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 24
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.5, height: 1.5)),
                                 with: .color(Theme.Colors.gridLine))
                    x += step
                }
                y += step
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// A bounce each time `value` changes (macOS 14+). Earlier systems, and Reduce
    /// Motion, keep the symbol still.
    @ViewBuilder
    func symbolBounce<Value: Equatable>(_ value: Value, reduceMotion: Bool) -> some View {
        if #available(macOS 14.0, *), !reduceMotion {
            self.symbolEffect(.bounce, value: value)
        } else {
            self
        }
    }

    /// The iterative variable-color effect while `active` (macOS 14+). Earlier
    /// systems, and Reduce Motion, keep the symbol still.
    @ViewBuilder
    func symbolWorking(_ active: Bool, reduceMotion: Bool) -> some View {
        if #available(macOS 14.0, *), !reduceMotion {
            self.symbolEffect(.variableColor.iterative, isActive: active)
        } else {
            self
        }
    }
}
