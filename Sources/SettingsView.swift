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
    /// Bulk re-sign / fix-all state and runs, owned by `BulkActions.shared`.
    @ObservedObject private var bulk = BulkActions.shared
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
    /// The terminal-style log of a running store check / update sweep.
    @State private var showUpdateLog = false
    /// The extension list's search text and its "needs attention" filter.
    @State private var query = ""
    @State private var onlyProblems = false
    @State private var originFilter: ExtensionListFilter.OriginFilter = .all
    /// Origin groups the user collapsed in the extension list. Tapping a group's
    /// header folds its rows away; the header stays as the fold control.
    @State private var collapsedOrigins: Set<ExtensionOrigin> = []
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

    /// Width reserved for the store button's pill and button, in either state.
    /// Sized to fit beside the row's text at the window's 720 pt minimum, so the
    /// store row holds one line like the rows above it instead of folding first.
    private static let storeControlsWidth: CGFloat = 216
    /// Width reserved for the Safari reinstall button, so its spinner doesn't shift the text.
    private static let reinstallControlWidth: CGFloat = 48
    /// The slot the row menu occupies at the trailing edge: its 28 pt click
    /// target. A native row reserves the same width with an invisible placeholder,
    /// so the origin pills of both row kinds land at the same x in a mixed section.
    static let rowMenuSlotWidth: CGFloat = 28

    private func t(_ key: String) -> String { copy(key, mode: mode) }

    private var pageAnimation: Animation? {
        Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion)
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
        .frame(minWidth: 720, minHeight: 520)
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
                ExtensionDetailSheet(record: rec, isBusy: !bulk.canResignOne,
                                     resignProgress: bulk.resigningGenerations[rec.id] != nil ? bulk.resignProgress : nil,
                                     resign: { bulk.resignOne(rec) },
                                     remove: { pendingRemovalID = rec.id },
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
        .sheet(isPresented: $showUpdateLog) {
            TerminalLogPanel(title: copy("settings.extensions.log.title", mode: mode),
                             lines: storeChecker.logLines,
                             isRunning: storeChecker.isRunning,
                             cancelTitle: nil, onCancel: nil,
                             onDone: { showUpdateLog = false })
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
                    .font(Theme.Font.captionStrong())
                    .foregroundStyle(Theme.Colors.primary)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .leading) {
            // Always drawn and scaled away, rather than inserted: the line then
            // grows out of the row as the selection moves instead of appearing
            // whole on the newly selected one.
            Capsule()
                .fill(Theme.Colors.primary)
                .frame(width: 3)
                .padding(.vertical, Theme.Space.xs)
                .offset(x: -Theme.Space.md)
                .scaleEffect(x: 1, y: marked ? 1 : 0.4, anchor: .center)
                .opacity(marked ? 1 : 0)
                .animation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion),
                           value: marked)
                .accessibilityHidden(true)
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
            // across whatever width the window happens to be. Wide enough that an
            // extension row keeps its pills on the right (icon + pills + gaps
            // need ~330 pt), so rows do not truncate their names into unreadable
            // slivers at the window's default width.
            .frame(maxWidth: 640, alignment: .leading)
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
                CertificateBanner(notice: notice, busy: !bulk.canResignAll, resignAll: bulk.resignAll)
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
            SettingsDivider()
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
            SettingsDivider()
            // The version is its own row with a label: the label follows the
            // card's type, and the number is set in mono at the trailing edge,
            // so it reads as a value instead of as a headline.
            SettingsRow(title: t("settings.general.updates.version_label")) {
                HStack(spacing: Theme.Space.md) {
                    Text(verbatim: appVersion)
                        .font(Theme.Font.mono())
                        .foregroundStyle(Theme.Colors.body)
                        .accessibilityLabel(copy("settings.general.updates.version",
                                                 mode: mode, args: [appVersion]))
                    Button(t("settings.general.updates.check_now")) { updater.checkForUpdates() }
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                        .disabled(!updater.canOfferUpdateCheck)
                }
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
                           // Words on the agent wash's 6% primary tint read in
                           // primaryText — plain primary drops below AA there.
                           titleColor: mode == .agent ? Theme.Colors.primaryText : Theme.Colors.ink,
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
                HealthBanner(items: healthItems, progress: bulk.bulkStatus,
                             progressValue: bulk.bulkStatus == nil ? nil : bulk.resignProgress,
                             busy: !bulk.canFixAll, fixAll: bulk.fixAll)
                    .transition(bannerTransition)
            }
            // Outside the list card on purpose: a removal that leaves its app on
            // disk can empty the list, and the warning has to survive that.
            if !history.visibleUntrashedApps.isEmpty {
                TrashFailureBanner(apps: history.visibleUntrashedApps,
                                   retry: { history.retryTrash(); return history.visibleUntrashedApps },
                                   dismiss: { history.dismissUntrashedAlerts() })
                    .transition(bannerTransition)
            }
            storeCard
            extensionsCard
        }
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: healthItems.map(\.id))
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                   value: history.visibleUntrashedApps.map(\.id))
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
                                 textTint: enabled ? Theme.Colors.accentGreenText : Theme.Colors.body,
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
                .bounceSymbol(enabled)
                .frame(minWidth: Self.storeControlsWidth, alignment: .trailing)
            }
            SettingsDivider()
            SettingsRow(title: t("settings.extensions.store_button.reinstall"),
                        caption: t("settings.extensions.store_button.reinstall_hint")) {
                Group {
                    if bulk.reinstallingSafariExtension {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Button { bulk.reinstallSafariExtension() } label: {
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

    /// Converted extensions, one row each, then the native hosts found on disk.
    /// A click on a converted row opens the dossier; the trailing menu holds the
    /// row actions. The header's refresh button re-scans the list from disk.
    private var extensionsCard: some View {
        SettingsCard {
            SettingsRow(title: copy("settings.extensions.list.count", mode: mode, args: [history.records.count])) {
                HStack(spacing: Theme.Space.sm) {
                    if vm.refreshingExtensions {
                        ProgressView()
                            .controlSize(.small)
                            .help(t("settings.extensions.list.refresh"))
                    } else {
                        Button { vm.refreshExtensions() } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.raycastTertiary)
                        .help(t("settings.extensions.list.refresh"))
                        .accessibilityLabel(t("settings.extensions.list.refresh"))
                    }
                    if !history.records.isEmpty {
                        Button(t("settings.extensions.list.resign_all"), action: bulk.resignAll)
                            .buttonStyle(.raycastTertiary)
                            .fixedSize()
                            .disabled(!bulk.canResignAll)
                    }
                }
            }
            // Search and the "needs attention" filter, above the rows they narrow.
            // Shown whenever either half of the list can be non-empty, so the
            // origin picker also reaches a list of only native hosts.
            if !history.records.isEmpty || !vm.nativeExtensions.isEmpty {
                SettingsDivider()
                // Two rows, like the main window's search block: sharing one row
                // with the filter bar squeezed the field and dropped the chips into
                // the overflow menu on the narrow Settings width.
                VStack(alignment: .leading, spacing: Theme.Space.sm) {
                    TextField(t("search.extensions.placeholder"), text: $query)
                        .textFieldStyle(.glassSearch)
                        .accessibilityLabel(t("search.extensions.placeholder"))
                    HStack(spacing: Theme.Space.sm) {
                        OriginFilterBar(selection: $originFilter, counts: originCounts)
                        Spacer(minLength: 0)
                        Toggle(t("search.extensions.problems"), isOn: $onlyProblems)
                            .toggleStyle(.button)
                            .controlSize(.small)
                            .fixedSize()
                    }
                }
                .padding(.horizontal, Theme.Space.lg)
                .padding(.vertical, Theme.Space.sm)
            }
            // Progress lines under the row, so the header's width never changes mid-run.
            if let status = bulk.bulkStatus {
                statusLine(status, progress: bulk.resignProgress)
            }
            if let storeCheckStatus {
                statusLine(storeCheckStatus)
            }
            // While a store check or update sweep is running, its terminal log is
            // one click away.
            if checkingStoreID != nil || storeChecker.isRunning {
                Button(copy("settings.extensions.log.button", mode: mode)) { showUpdateLog = true }
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.bottom, Theme.Space.sm)
            }
            // Asked of the data, not of the filtered view: a native host the
            // search or the filters narrowed away is still an extension this Mac
            // has, so the row must not claim nothing was converted. The filtered
            // emptiness is the next branch's question.
            if history.records.isEmpty && vm.nativeExtensions.isEmpty {
                SettingsDivider()
                Text(verbatim: t("settings.extensions.list.empty"))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.vertical, Theme.Space.md)
            } else if filteredRecords.isEmpty && filteredNative.isEmpty {
                SettingsDivider()
                // The sentence names what emptied the list, so a filter that
                // matched no row never claims nothing needs attention.
                Text(verbatim: emptyListCopy)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.vertical, Theme.Space.md)
            } else {
                sectionsList
            }
        }
    }

    /// The extension list as one section per origin. Extracted from `body` so
    /// the type checker gets a small expression; the two `onChange` hooks keep
    /// row health in sync with the monitor and the bulk signature checks.
    private var sectionsList: some View {
        ForEach(originSections) { section in
            sectionBlock(section)
        }
        .onChange(of: healthMonitor.issues, perform: refreshRowsClearedByMonitor)
        .onChange(of: bulk.health, perform: refreshRowsFlaggedOnlyByBulk)
    }

    /// A problem the monitor just cleared must not keep its pill from the stale
    /// signature check: re-derive the health of every row that no longer has a
    /// finding but still shows one.
    private func refreshRowsClearedByMonitor(_ new: [ConversionRecord.ID: ExtensionResigner.Health]) {
        for rec in history.records where new[rec.id] == nil {
            if let health = bulk.health[rec.id], health.isIssue {
                Task { await bulk.refreshHealth(rec) }
            }
        }
    }

    /// The reverse direction: a signature-check problem the monitor does not
    /// hold must not stick either — a flake sampled right after a re-sign clears
    /// on the next refresh even when the monitor's issues dict never changed. A
    /// refresh that writes the same value does not re-fire this, so a genuine
    /// problem settles instead of looping.
    private func refreshRowsFlaggedOnlyByBulk(_ new: [ConversionRecord.ID: ExtensionResigner.Health]) {
        for rec in history.records
            where new[rec.id]?.isIssue == true && healthMonitor.issues[rec.id] == nil {
            Task { await bulk.refreshHealth(rec) }
        }
    }

    /// The filtered records and native hosts as one section per origin — own,
    /// converted, App Store, native — so each group is visibly its own block.
    private var originSections: [OriginSection] {
        ExtensionListFilter.sections(
            records: filteredRecords,
            recordOrigins: Dictionary(recordsProblemsFirst.map { ($0.id, $0.installedOrigin) },
                                     uniquingKeysWith: { first, _ in first }),
            nativeEntries: filteredNative)
    }

    /// Per-origin row counts for the filter bar, computed with the origin filter
    /// off (and the query on), so every chip keeps its count while another group
    /// is selected. "all" is the total.
    private var originCounts: [ExtensionListFilter.OriginFilter: Int] {
        let origins = Dictionary(recordsProblemsFirst.map { ($0.id, $0.installedOrigin) },
                                uniquingKeysWith: { first, _ in first })
        let records = ExtensionListFilter.apply(recordsProblemsFirst, query: query,
                                                onlyProblems: onlyProblems,
                                                issues: healthMonitor.issues,
                                                origins: origins, origin: .all)
        let natives = ExtensionListFilter.native(vm.nativeExtensions, query: query,
                                                 onlyProblems: onlyProblems, origin: .all)
        var counts: [ExtensionListFilter.OriginFilter: Int] = [.all: 0]
        for section in ExtensionListFilter.sections(records: records, recordOrigins: origins,
                                                    nativeEntries: natives) {
            let key: ExtensionListFilter.OriginFilter
            switch section.origin {
            case .own: key = .own
            case .converted: key = .converted
            case .appStore: key = .appStore
            case .native: key = .native
            }
            counts[key] = section.count
            counts[.all, default: 0] += section.count
        }
        return counts
    }

    /// One origin group: divider, header, then its record rows and native rows.
    /// Kept as its own builder so the list body stays type-checkable. A collapsed
    /// group keeps only its header, which is the fold control.
    private func sectionBlock(_ section: OriginSection) -> some View {
        let collapsed = collapsedOrigins.contains(section.origin)
        return VStack(spacing: 0) {
            SettingsDivider()
            sectionHeader(origin: section.origin, count: section.count)
            Group {
                if !collapsed {
                    let slide: AnyTransition = reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top))
                    ForEach(Array(section.records.enumerated()), id: \.element.id) { index, rec in
                        extensionRow(rec)
                            .transition(Theme.Motion.rowEntrance(base: slide, index: index, reduceMotion: reduceMotion))
                    }
                    .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                               value: section.records.map(\.id))
                    ForEach(Array(section.nativeEntries.enumerated()), id: \.element.id) { index, entry in
                        nativeRow(entry)
                            .transition(Theme.Motion.rowEntrance(base: slide, index: index, reduceMotion: reduceMotion))
                    }
                    .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion),
                               value: section.nativeEntries.map(\.id))
                }
            }
        }
    }

    /// A group's header: the group label with its count, plus the explanation
    /// line for the native group only. The whole header is a button that folds
    /// the group's rows away; the chevron shows the fold state.
    private func sectionHeader(origin: ExtensionOrigin, count: Int) -> some View {
        let collapsed = collapsedOrigins.contains(origin)
        return Button {
            withAnimation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion)) {
                if collapsed { collapsedOrigins.remove(origin) } else { collapsedOrigins.insert(origin) }
            }
        } label: {
            HStack(alignment: .top, spacing: Theme.Space.xs) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: copy(origin.sectionKey, mode: mode, args: [count]))
                        .font(Theme.Font.bodyStrong())
                        .foregroundStyle(Theme.Colors.ink)
                        .contentTransition(.numericText())
                        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                                   value: count)
                    if origin == .native {
                        Text(verbatim: t("settings.extensions.native.caption"))
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .rotationEffect(.degrees(collapsed ? -90 : 0))
                    .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                               value: collapsed)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Space.lg)
            .padding(.vertical, Theme.Space.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// What an empty list says: the reason names what emptied it, so a filter that
    /// matched no row never claims nothing needs attention, and a removal waiting
    /// out its undo window says so instead of blaming a group.
    private var emptyListCopy: String {
        let reason = ExtensionListFilter.emptyReason(query: query,
                                                     onlyProblems: onlyProblems,
                                                     removalPending: history.pendingRemoval != nil)
        return copy(reason.key, mode: mode, args: reason.args)
    }

    /// The native hosts the search and the filter keep.
    private var filteredNative: [NativeExtensionEntry] {
        ExtensionListFilter.native(vm.nativeExtensions, query: query, onlyProblems: onlyProblems,
                                   origin: originFilter)
            // Own first, then converted, App Store, native — and within a group
            // the most recently seen host first.
            .sorted { ($0.origin.sortRank, $1.date) < ($1.origin.sortRank, $0.date) }
    }

    /// One native host: icon, name and location, with the origin label. No
    /// dossier — this app doesn't manage it — but tapping the row opens System
    /// Settings → Extensions, where it can be enabled or disabled. The trailing
    /// keeps the record rows' shape (label + menu slot) so the pills of both row
    /// kinds align within a mixed section; the menu slot is an invisible
    /// placeholder here, since there is no menu to show.
    private func nativeRow(_ entry: NativeExtensionEntry) -> some View {
        VStack(spacing: 0) {
            SettingsDivider()
            Button {
                NSWorkspace.shared.open(ExtensionOrigin.systemExtensionsURL)
            } label: {
                HStack(alignment: .center, spacing: Theme.Space.md) {
                    HistoryIcon(iconData: entry.iconData,
                                monogram: entry.name.first.map(String.init)?.uppercased() ?? "?")
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: entry.name)
                            .font(Theme.Font.bodyStrong())
                            .foregroundStyle(Theme.Colors.ink)
                            .lineLimit(1).truncationMode(.middle)
                        Text(verbatim: nativeSubtitle(entry))
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Same trailing cluster as the record rows (label + menu slot,
                    // sm gap), so the pills align exactly in a mixed section.
                    HStack(spacing: Theme.Space.sm) {
                        OriginLabel(origin: entry.origin)
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 15))
                            .frame(width: Self.rowMenuSlotWidth, height: Self.rowMenuSlotWidth)
                            .opacity(0)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, Theme.Space.lg)
                .padding(.vertical, Theme.Space.sm)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .help(t("settings.extensions.native.open_help"))
            .accessibilityLabel(entry.name)
            // The label replaces the row's own text, so the origin chip would go
            // unspoken: it leads the value instead.
            .accessibilityValue("\(copy(OriginLabel.textKey(for: entry.origin), mode: mode)), \(nativeSubtitle(entry))")
            .accessibilityHint(t("settings.extensions.native.open_help"))
        }
    }

    /// The native row's subtitle: the extension's own version, then the folder
    /// the host app lives in.
    private func nativeSubtitle(_ entry: NativeExtensionEntry) -> String {
        let version = entry.version.map { "v\($0)" } ?? t("settings.extensions.row.version_unknown")
        let folder = URL(fileURLWithPath: entry.installedPath).deletingLastPathComponent().lastPathComponent
        return "\(version) • \(folder)"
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

    /// `recordsProblemsFirst` after the user's search and filter. The origin
    /// filter reads each record's installed origin, so a replaced app filters as
    /// its new origin, not as converted.
    private var filteredRecords: [ConversionRecord] {
        ExtensionListFilter.apply(recordsProblemsFirst,
                                  query: query,
                                  onlyProblems: onlyProblems,
                                  issues: healthMonitor.issues,
                                  origins: Dictionary(recordsProblemsFirst.map { ($0.id, $0.installedOrigin) },
                                                      uniquingKeysWith: { first, _ in first }),
                                  origin: originFilter)
    }

    /// The pill's state: the monitor's finding wins. While the monitor is holding a
    /// finding back for its confirming scan the row shows no problem — the monitor
    /// hid it deliberately, and the signature fallback must not contradict it.
    /// Otherwise the last signature check stands in until a scan change refreshes it.
    private func rowState(_ rec: ConversionRecord) -> ExtensionResigner.Health {
        if let issue = healthMonitor.issues[rec.id] { return issue }
        if healthMonitor.pendingConfirmation.contains(rec.id) { return .ok }
        return bulk.health[rec.id] ?? .ok
    }

    /// True when the monitor reports the app as gone and it is still gone now. Kept
    /// out of `rowState`: a deletion is not a health problem, so it earns a neutral
    /// pill rather than a red one and never reaches Fix All.
    private func isRemoved(_ rec: ConversionRecord) -> Bool {
        guard healthMonitor.removed.contains(rec.id), let path = rec.installedPath else { return false }
        return !FileManager.default.fileExists(atPath: path)
    }

    private func extensionRow(_ rec: ConversionRecord) -> some View {
        let state = rowState(rec)
        let installed = rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
        return VStack(spacing: 0) {
            SettingsDivider()
            // One row shape at every width, like the main window's list: the
            // name truncates and the pills stay right-aligned, instead of the
            // row flipping to a stacked layout at narrower widths and reading
            // as a broken layout next to rows that did not flip. The text
            // column fills what is left, so the pills align across rows.
            HStack(alignment: .center, spacing: Theme.Space.md) {
                extensionIdentity(rec, state: state, installed: installed)
                    .frame(maxWidth: .infinity, alignment: .leading)
                extensionTrailing(rec, state: state, installed: installed)
                    .fixedSize()
            }
            .padding(.horizontal, Theme.Space.lg)
            .padding(.vertical, Theme.Space.sm)
        }
        .task(id: rec.installedPath) { await bulk.refreshHealth(rec) }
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
                        .layoutPriority(1)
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

    /// The origin label, the state pill and the row menu, or a spinner while this
    /// row re-signs. The label leads the cluster so it sits at the same x on
    /// every row kind — native rows carry an invisible menu placeholder for the
    /// same right edge.
    private func extensionTrailing(_ rec: ConversionRecord, state: ExtensionResigner.Health,
                                   installed: Bool) -> some View {
        let pillTransition: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.92))
        let showsPill = !isRemoved(rec) && installed
            && ExtensionOrigin.showsHealthMark(origin: rec.installedOrigin, health: state)
        return HStack(spacing: Theme.Space.sm) {
            OriginLabel(origin: rec.installedOrigin)
            if bulk.resigningGenerations[rec.id] != nil {
                ProgressView()
                    .controlSize(.small)
            } else {
                if isRemoved(rec) {
                    // The app is gone, not faulted: a neutral pill, and no Fix All
                    // entry, because there is nothing on disk to repair.
                    StatusPill(text: copy("settings.extensions.status.removed", mode: mode), kind: .removed)
                        .transition(pillTransition)
                } else if showsPill {
                    // A foreign app (App Store, another developer's) that is healthy shows
                    // no pill: the check would read as "this app converted it", and a
                    // MAS-receipt `.native` reads as "Bản gốc" even though an App Store
                    // row is not one. Its origin pill already says what it is; real
                    // problems still get a pill.
                    ExtensionHealthPill(health: state)
                        .transition(pillTransition)
                }
                extensionMenu(rec, installed: installed)
            }
        }
        // The pill enters and leaves with the row's animation, not with its own: a
        // branch that creates the view has no animation of its own to inherit.
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: isRemoved(rec))
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: state)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: installed)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                   value: bulk.resigningGenerations[rec.id] != nil)
    }

    /// The subtitle: the version, then the signature in words when it is team-signed
    /// by this app. A missing app says so here, in neutral words that match the
    /// neutral pill: the path it used to live at is in the dossier.
    private func rowSubtitle(_ rec: ConversionRecord, state: ExtensionResigner.Health, installed: Bool) -> String {
        let version = rec.version.map { "v\($0)" } ?? t("settings.extensions.row.version_unknown")
        if !installed {
            return "\(version) • \(t("settings.extensions.row.removed"))"
        }
        guard state == .ok, ExtensionOrigin.signedByThisApp(origin: rec.installedOrigin) else { return version }
        return "\(version) • \(t("settings.extensions.row.signed_via"))"
    }

    private func extensionMenu(_ rec: ConversionRecord, installed: Bool) -> some View {
        Menu {
            Button(t("settings.extensions.row.details")) { detailID = rec.id }
            // A rebuild installs the app, so it is only offered while there is one:
            // checking the store for a deleted app would put it back behind the
            // user's back. Convert again is the action the removed row offers.
            if rec.storeId != nil, installed {
                Button(t("settings.extensions.row.check_store")) { checkStore(rec) }
                    .disabled(resignBusy || checkingStoreID != nil)
            }
            Divider()
            if installed {
                // Decided by origin, not health: a foreign app (App Store, another
                // developer's) can never be re-signed by this app, whatever the last
                // health sample said, so it gets the reason instead of a button
                // that would fail on the developer's signature.
                if ExtensionOrigin.signedByThisApp(origin: rec.installedOrigin) {
                    Button(t("settings.extensions.row.resign")) { bulk.resignOne(rec) }
                        .disabled(!bulk.canResignOne)
                } else {
                    Button(t(ExtensionOrigin.resignRefusalKey(origin: rec.installedOrigin))) {}
                        .disabled(true)
                }
                Button(t("settings.extensions.row.reveal")) { reveal(rec) }
            } else if rec.installedPath != nil {
                // The app was deleted outside this app, so a re-sign has nothing to
                // sign and Reveal has nothing to show. The source is still archived,
                // so the row offers the rebuild instead.
                Button(t("settings.extensions.row.reconvert")) { reconvert(rec) }
                    .disabled(!bulk.canResignOne || checkingStoreID != nil
                              || !FileManager.default.fileExists(atPath: rec.sourcePath))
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
                // The icon is 15 pt; the click target is the square around it.
                .frame(width: Self.rowMenuSlotWidth, height: Self.rowMenuSlotWidth)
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

    /// Rebuilds a removed record from its archived source. The main window comes up
    /// so the run reports into it, and the rebuild lands off the menu's own run-loop
    /// pass, the way the menu bar's Convert Again does it.
    private func reconvert(_ rec: ConversionRecord) {
        MainWindow.show()
        DispatchQueue.main.async { ConverterViewModel.shared.reconvert(rec) }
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
        history.record(id: detailID)
    }

    private var pendingRemovalRecord: ConversionRecord? {
        history.record(id: pendingRemovalID)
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

    /// Any re-sign in progress, single or bulk, owned by `BulkActions`.
    private var resignBusy: Bool {
        bulk.resignBusy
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

}

// MARK: - Settings building blocks

/// A Settings card: a hairline-bordered solid surface holding stacked rows. The
/// ground is solid `surface` — the exact step the status pills' AA ratios are
/// pinned to — because the glass composite on macOS 15–25 renders darker than
/// `surface` and drops the red and yellow pill text below AA in Light mode.
/// Callers place `SettingsRow`s and `SettingsDivider`s inside it. `tint` adds
/// the Agent-mode wash without changing the card's geometry.
struct SettingsCard<Content: View>: View {
    var tint: Color?
    @ViewBuilder var content: () -> Content

    init(tint: Color? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.tint = tint
        self.content = content
    }

    var body: some View {
        RaycastCard(padding: 0, glass: false) {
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

    /// The narrowest the text may get before the row folds its controls under it.
    /// 280 pt folded the store row at the window's own 720 pt minimum, while the
    /// rows around it held one line; 220 keeps that card's rows folding together.
    private static var textMinWidth: CGFloat { 220 }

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
                withAnimation(Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion)) {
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
///
/// `tint` paints the capsule and the glyph, `textTint` the words. They are
/// split for the same reason `StatusPill` splits them: a status fill is light
/// enough to read as an accent, not light enough to carry 12 pt text on the
/// 15% tint it makes of itself.
private struct SettingsPill: View {
    let text: String
    let tint: Color
    let textTint: Color
    let symbol: String

    var body: some View {
        Label {
            Text(verbatim: text)
                .foregroundStyle(textTint)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(tint)
        }
        .font(Theme.Font.caption())
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 20)
        .background(Capsule().fill(tint.opacity(0.12)))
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
