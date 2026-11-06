import SwiftUI
import AppKit

/// The pages in the Settings sidebar.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, extensions, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general:    return String(localized: "General")
        case .extensions: return String(localized: "Extensions")
        case .about:      return String(localized: "About")
        }
    }

    var systemImage: String {
        switch self {
        case .general:    return "gearshape"
        case .extensions: return "puzzlepiece.extension"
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
    /// "You're on the latest" confirmation after a manual CLI check, cleared on a timer so
    /// it doesn't linger as permanent chrome.
    @State private var cliUpToDate = false
    /// True only between a click on the version number and that check finishing,
    /// so background checks never trigger the inline confirmation.
    @State private var cliCheckRequested = false
    /// Back/forward through the pages visited, like System Settings.
    @State private var visited: [SettingsTab] = [.general]
    @State private var visitedIndex = 0
    @State private var steppingThroughHistory = false
    /// Signature state per converted extension, computed off the main thread and
    /// refreshed when the row appears or after it is re-signed.
    @State private var health: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
    /// Rows with a re-sign in flight; their button becomes a spinner.
    @State private var resigningIDs: Set<ConversionRecord.ID> = []
    /// "Re-signing 2 of 6…" while Re-sign all runs.
    @State private var bulkStatus: String?
    /// True while the Safari extension is being registered again; the button
    /// becomes a spinner so a second click can't start a second run.
    @State private var reinstallingSafariExtension = false
    /// The language picked in General; differs from the running one until relaunch.
    @State private var language = AppLanguage.current
    @State private var languageChanged = false

    init(vm: ConverterViewModel) {
        self.vm = vm
        _history = ObservedObject(wrappedValue: vm.history)
    }

    private var activeTab: SettingsTab { navigation.selectedTab ?? .general }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            sidebar
                .navigationSplitViewColumnWidth(min: 190, ideal: 190, max: 190)
                .removingSidebarToggle()
        } detail: {
            page(activeTab)
                .navigationTitle(activeTab.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle("Settings")
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 680, minHeight: 520)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(visitedIndex == 0)
                Button { step(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(visitedIndex >= visited.count - 1)
            }
        }
        .onChange(of: navigation.selectedTab) { _ in recordVisit() }
        // Settings can be the first window a menu-bar-resident launch ever
        // shows, so the store-button state can't rely on the launch hook.
        .task { vm.refreshStoreButton() }
    }

    private var sidebar: some View {
        // Clicking empty sidebar space or cmd-clicking the selected row would
        // clear the selection; keep the current page instead.
        List(selection: Binding(get: { navigation.selectedTab },
                                set: { if let tab = $0 { navigation.selectedTab = tab } })) {
            ForEach(SettingsTab.allCases) { tab in
                Label(tab.title, systemImage: tab.systemImage).tag(tab)
            }
        }
        .listStyle(.sidebar)
        .softScrollEdges()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.lg) {
                switch tab {
                case .general:
                    if let notice = certificateNotice {
                        CertificateBanner(notice: notice, busy: resignBusy, resignAll: resignAll)
                    }
                    appUpdateCard
                    languageCard
                    cliCard
                    AdvancedConversionCard()
                    warningsCard
                    SetupAgainSection(vm: vm)
                case .extensions:
                    if !healthItems.isEmpty {
                        HealthBanner(items: healthItems, progress: bulkStatus,
                                     busy: resignBusy, fixAll: fixAll)
                    }
                    storeCard
                    MigrationSection(vm: vm, history: history)
                    historyCard
                case .about:
                    aboutCard
                    if let releases = Changelog.bundled {
                        SettingsSection(title: "What's New", symbol: "sparkles") {
                            ChangelogView(releases: releases)
                        }
                    }
                }
            }
            // System Settings' rhythm: one readable column, not cards stretched
            // across whatever width the window happens to be.
            .frame(maxWidth: 560, alignment: .leading)
            .padding(Theme.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.Colors.canvas)
        // A page of its own, so switching pages doesn't keep the last scroll offset.
        .id(tab)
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

    // MARK: - Cards

    private var cliCard: some View {
        SettingsSection(title: "Engine room", symbol: "terminal") {
            VersionRow(version: vm.installedVersion,
                       status: cliStatus,
                       check: checkCLI,
                       checkDisabled: vm.updateChecking || vm.cliInstalling || vm.isRunning,
                       update: vm.updateAvailable ? { vm.updateCLI() } : nil,
                       updateDisabled: vm.isRunning)
            .onChange(of: vm.updateChecking) { checking in
                if !checking { cliCheckFinished() }
            }
        }
    }

    private var cliStatus: String? {
        if vm.cliInstalling { return String(localized: "Installing…") }
        if vm.updateChecking { return String(localized: "Checking…") }
        if vm.updateAvailable { return String(localized: "New orders in") }
        return cliUpToDate ? String(localized: "You're on the latest") : nil
    }

    /// Manual CLI check. `vm.checkForUpdates()` installs a newer version on its
    /// own, so "up to date" is confirmed when the check finishes with nothing
    /// available. Driven by the checking flag flipping back (see .onChange
    /// below) rather than a fixed delay, which a slow check would outrun.
    private func checkCLI() {
        guard !vm.updateChecking, !vm.isRunning else { return }
        cliUpToDate = false
        cliCheckRequested = true
        vm.checkForUpdates()
    }

    /// Called when a check finishes: show the confirmation briefly, then clear.
    private func cliCheckFinished() {
        guard cliCheckRequested else { return }
        cliCheckRequested = false
        guard !vm.updateAvailable else { return }
        cliUpToDate = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { cliUpToDate = false }
    }

    private var aboutCard: some View {
        SettingsSection {
            HStack(spacing: Theme.Space.md) {
                if let icon = NSImage(named: NSImage.applicationIconName) {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 48, height: 48)
                }
                Text("Vibeduck")
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                Spacer()
            }

            Text("Agent D gets your Chrome extensions out of Chromium City and into the Safari Zone. Quietly.")
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.body)

            Text("A native Mac app for converting Chrome extensions into Safari Web Extensions, powered by Viaduct-CLI.")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)

            Button("Read the briefing") { IntroWindow.show() }
                .buttonStyle(.raycastTertiary)
                .fixedSize()

            Divider().overlay(Theme.Colors.hairlineSoft)

            HStack {
                Text("by Agent Duck")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                Spacer()
                Text("Version \(appVersion)")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
            }
        }
    }

    /// Language for Vibeduck's own interface. The choice is read at launch, so
    /// after a change the card offers a relaunch instead of pretending it applied.
    private var languageCard: some View {
        SettingsSection(title: "Language", symbol: "globe") {
            HStack(spacing: Theme.Space.sm) {
                Picker("Language", selection: $language) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .onChange(of: language) { choice in
                    choice.apply()
                    languageChanged = choice != AppLanguage.launchedWith
                }
                Spacer()
                if languageChanged {
                    Button("Restart now") { AppRelaunch.relaunch() }
                        .buttonStyle(.raycastPrimary)
                        .fixedSize()
                        .disabled(vm.isRunning)
                }
            }
            if languageChanged {
                Text("I'll switch languages after a quick restart.")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
            }
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    private var appUpdateCard: some View {
        SettingsSection(title: "Updates from HQ", symbol: "arrow.down.app") {
            // Sparkle presents its own progress and "you're up to date" window,
            // so this row only needs to start the check.
            VersionRow(version: Bundle.main
                .object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
                       check: { updater.checkForUpdates() },
                       checkDisabled: !updater.canCheckForUpdates)
            Divider().overlay(Theme.Colors.hairlineSoft)
            Toggle("Install updates on my own",
                   isOn: Binding(get: { updater.automaticallyChecksForUpdates },
                                 set: { updater.automaticallyChecksForUpdates = $0 }))
                .toggleStyle(.glass)
        }
    }

    /// The bundled Safari extension that adds an Add-to-Safari button to
    /// Chrome Web Store pages. Safari ships it off, so this card is its
    /// permanent home: state, the switch, and (once on) a store shortcut.
    private var storeCard: some View {
        let enabled = vm.storeButtonEnabled == true
        return SettingsSection(title: "Chrome Web Store", symbol: "safari") {
            if enabled {
                StatusBadge(text: "ON", color: Theme.Colors.accentGreen)
            }
        } content: {
            if enabled {
                Button("Head to the Chrome Web Store") { StoreButton.openWebStore() }
                    .buttonStyle(.raycastTertiary)
            } else {
                Button("Turn On in Safari") { StoreButton.openSafariSettings() }
                    .buttonStyle(.raycastPrimary)
            }
            reinstallSafariExtensionRow
            Divider().overlay(Theme.Colors.hairlineSoft)

            Toggle("Check the Chrome Web Store for new versions every week", isOn: $vm.autoUpdate)
                .toggleStyle(.glass)
                .onChange(of: vm.autoUpdate) { _ in vm.startAutoUpdate() }
        }
    }

    /// Repair for when Safari has lost the embedded extension or shows a stale
    /// one. The caption names the situations, since the button alone doesn't say why.
    private var reinstallSafariExtensionRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            if reinstallingSafariExtension {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button { reinstallSafariExtension() } label: {
                    Label("Reinstall my Safari extension", systemImage: "arrow.clockwise.circle")
                }
                .buttonStyle(.raycastTertiary)
                .help("I re-register my Safari extension and open Safari's Extensions settings for you")
            }
            Text("Add to Safari button gone missing on the Chrome Web Store, or you just came over from Viaduct OpenGUI? Hit this.")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
        }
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

    /// Shows and clears the pre-convert signing warning's opt-out. "Convert
    /// Anyway" on that alert stores the choice for good, so this is where a user
    /// sees that the warning is off and turns it back on. Without it, one click
    /// leaves every later conversion signing ad-hoc with nothing said.
    private var warningsCard: some View {
        SettingsSection(title: "Alarms", symbol: "exclamationmark.triangle") {
            Toggle("Don't warn me about runs without a signature", isOn: $vm.adhocAcknowledged)
                .toggleStyle(.glass)
        }
    }

    private var historyCard: some View {
        SettingsSection(title: "Delivered extensions", symbol: "clock.arrow.circlepath") {
            if history.records.contains(where: { $0.installedPath != nil }) {
                HStack(spacing: Theme.Space.sm) {
                    if let bulkStatus {
                        Text(bulkStatus)
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                    }
                    Button("Re-sign all", action: resignAll)
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                        .disabled(resignBusy)
                }
            }
        } content: {
            if !history.records.isEmpty{
                ScrollView {
                    VStack(spacing: Theme.Space.xs) {
                        ForEach(history.records) { historyRow($0) }
                    }
                }
                .frame(maxHeight: 360)
            }
        }
    }

    /// Any re-sign in progress, single or bulk. Only one runs at a time, since
    /// two codesign passes over the same bundle would race.
    private var resignBusy: Bool {
        bulkStatus != nil || !resigningIDs.isEmpty
    }

    /// Per-row state. A problem with the extension comes first, because Safari won't
    /// load it or keeps disabling it; then a store update that didn't go through.
    /// The monitor's answer wins when it has one, since it is the newest scan.
    @ViewBuilder
    private func rowStatus(_ rec: ConversionRecord) -> some View {
        let state = healthMonitor.issues[rec.id] ?? health[rec.id] ?? .ok
        if state != .ok {
            statusWarning(state.problem)
                .help(state.help)
        } else if rec.lastUpdateFailed == true {
            statusWarning(String(localized: "The new store version wouldn't come across. The one you have still works."))
        }
    }

    /// The banner's rows: every installed extension the monitor flagged, in history order.
    private var healthItems: [ExtensionIssueItem] {
        history.records.compactMap { rec in
            healthMonitor.issues[rec.id].map { ExtensionIssueItem(id: rec.id, name: rec.name, health: $0) }
        }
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

    private func statusWarning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(Theme.Font.caption())
            .foregroundStyle(Theme.Colors.accentYellow)
            // Two lines: the row is narrow enough that one truncates these to
            // "Ad-hoc signed: Safari turn…", which says nothing.
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Computes a record's signature state off the main thread. A record whose app
    /// is gone clears its state rather than reporting it as unsigned.
    private func refreshHealth(_ rec: ConversionRecord) async {
        guard let path = rec.installedPath, FileManager.default.fileExists(atPath: path) else {
            health[rec.id] = nil
            return
        }
        health[rec.id] = await Task.detached { ExtensionResigner.health(appPath: path) }.value
    }

    /// How one re-sign ended. `adHoc` means it succeeded without an Apple
    /// Development certificate, which Safari only accepts with unsigned extensions allowed.
    private enum ResignOutcome {
        case signed
        case adHoc
        case failed(Error)
    }

    /// Re-signs one record and refreshes its health. The caller decides how to report it.
    private func resignRecord(_ rec: ConversionRecord) async -> ResignOutcome {
        resigningIDs.insert(rec.id)
        let outcome: ResignOutcome
        do {
            outcome = try await history.resign(rec) ? .adHoc : .signed
        } catch {
            outcome = .failed(error)
        }
        resigningIDs.remove(rec.id)
        await refreshHealth(rec)
        return outcome
    }

    private func resignOne(_ rec: ConversionRecord) {
        guard !resignBusy else { return }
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
        Task {
            var signed = 0
            var adHoc = 0
            var failures: [(name: String, error: Error)] = []
            for (index, rec) in targets.enumerated() {
                bulkStatus = String(localized: "Re-signing \(index + 1) of \(targets.count)…")
                switch await resignRecord(rec) {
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
        Task {
            var failures: [(name: String, error: Error)] = []
            for (index, rec) in targets.enumerated() {
                bulkStatus = String(localized: "Fixing \(index + 1) of \(targets.count)…")
                if issues[rec.id] == .notRegistered {
                    do {
                        try await registerRecord(rec)
                    } catch {
                        failures.append((rec.name, error))
                    }
                } else if case .failed(let error) = await resignRecord(rec) {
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

    private func historyRow(_ rec: ConversionRecord) -> some View {
        HStack(spacing: Theme.Space.md) {
            HistoryIcon(iconData: rec.iconData,
                        monogram: rec.name.first.map(String.init)?.uppercased() ?? "?")
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(rec.name)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1).truncationMode(.middle)
                Text(rec.date.formatted(date: .abbreviated, time: .shortened))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                rowStatus(rec)
            }
            Spacer()
            if rec.installedPath != nil {
                if resigningIDs.contains(rec.id) {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 20)
                } else {
                    Button {
                        resignOne(rec)
                    } label: {
                        Image(systemName: "signature")
                            .foregroundStyle(Theme.Colors.primary)
                    }
                    .buttonStyle(.raycastGhost)
                    .disabled(resignBusy)
                    .help("Re-sign with your Apple Development certificate")
                }
            }
            if let path = rec.installedPath {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .foregroundStyle(Theme.Colors.primary)
                }
                .buttonStyle(.raycastGhost)
                .help("Reveal in Finder")
            }
            if rec.debug == true, CLIRunner.cliAtLeast(CLIRunner.Feature.debugBuild, version: CLIRunner.cliVersion) {
                DebugLogAction(record: rec) {
                    Image(systemName: "ladybug")
                        .foregroundStyle(Theme.Colors.primary)
                }
                .buttonStyle(.raycastGhost)
                .help("View debug log")
            }
            Button {
                history.remove(rec)
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(Color.red)
            }
            .buttonStyle(.raycastGhost)
            .help("Remove this extension")
        }
        .padding(.vertical, Theme.Space.xs)
        .padding(.horizontal, Theme.Space.sm)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
            .fill(Theme.Colors.surfaceElevated))
        .task(id: rec.installedPath) { await refreshHealth(rec) }
    }
}

/// A small capsule tag. White text on a solid accent fill — a same-hue text on a
/// low-alpha same-hue capsule washed out to near-invisible in light mode.
struct StatusBadge: View {
    let text: LocalizedStringKey
    var color: Color
    var body: some View {
        Text(text)
            .font(Theme.Font.caption())
            .foregroundStyle(.white)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color))
    }
}

// MARK: - Settings building blocks

/// A glass card with an icon + title header and an optional trailing accessory.
/// A card that is the only thing on its page passes no title: the page title
/// already says it, and a card saying it again is the same label twice.
struct SettingsSection<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey?
    let symbol: String?
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    init(title: LocalizedStringKey? = nil, symbol: String? = nil,
         @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() },
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.symbol = symbol
        self.accessory = accessory
        self.content = content
    }

    var body: some View {
        RaycastCard(glass: true) {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                if let title {
                    HStack(spacing: Theme.Space.sm) {
                        if let symbol {
                            Image(systemName: symbol)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.Colors.primary)
                                .frame(width: 18)
                        }
                        Text(title)
                            .font(Theme.Font.headingSM())
                            .foregroundStyle(Theme.Colors.ink)
                        Spacer()
                        accessory()
                    }
                }
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Version line with an explicit update control: the number is plain text and
/// the action is a real button, so nothing is hidden behind clicking the
/// version. `status` carries the inline result ("Checking…", "You're on the latest").
/// When a newer version is already known, the check button gives way to
/// "Update Now" — the two never compete for the same row.
private struct VersionRow: View {
    let version: String
    var status: String?
    let check: () -> Void
    var checkDisabled = false
    var update: (() -> Void)?
    var updateDisabled = false

    var body: some View {
        HStack(spacing: Theme.Space.sm) {
            Image(systemName: "shippingbox")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Colors.primary)
                .frame(width: 18)
            // No "Version" label: the card title already says what this is, and
            // the word costs the width the button needs to stay on one line
            // once a status ("You're on the latest") shares the row.
            Text(version)
                .font(Theme.Font.mono())
                .foregroundStyle(Theme.Colors.body)
            Spacer(minLength: Theme.Space.sm)
            if let status {
                Text(status)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize()
                    .transition(.opacity)
            }
            if let update {
                Button("Update Now", action: update)
                    .buttonStyle(.raycastPrimary)
                    .fixedSize()
                    .disabled(updateDisabled)
            } else {
                Button("Check for Updates", action: check)
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
                    .disabled(checkDisabled)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: status)
    }
}
