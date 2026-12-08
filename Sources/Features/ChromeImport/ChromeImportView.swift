import SwiftUI
import AppKit

/// Presentation state for the import sheet, so the menu command and the
/// button on the main card open the same thing.
@MainActor
final class ChromeImport: ObservableObject {
    static let shared = ChromeImport()
    @Published var isPresented = false

    /// Whether any Chromium browser is installed. Doesn't read inside its
    /// folder, so it never sets off the privacy prompt just by drawing a button.
    /// Computed rather than stored: a browser installed while the app runs has to
    /// show up in the menu and the setup steps without a relaunch.
    static var hasBrowsers: Bool { !BrowserProfiles.installed().isEmpty }

    /// Brings up the main window with the import sheet on top. Shared by the
    /// File menu command and the menu-bar item. While a flow is busy the import is
    /// refused: the window still comes forward, so the running work is in view.
    /// The action is optional because the menu-bar item may run before the main
    /// window has ever appeared to supply it.
    @MainActor
    static func present(openWindow: OpenWindowAction?) {
        MainWindow.show(using: openWindow)
        guard ConverterViewModel.shared.canStartNewFlow else { return }
        shared.isPresented = true
    }
}

/// How a fresh scan folds into the sheet's tick boxes. A reload happens when the
/// user comes back from System Settings, so ticks they already made have to
/// survive as long as their extension is still listed; extensions that appear
/// for the first time start from their default.
enum ChromeImportSelection {
    static func merged(selected: Set<String>, previousIds: Set<String>,
                       presentIds: Set<String>, defaults: Set<String>) -> Set<String> {
        selected.intersection(presentIds).union(defaults.subtracting(previousIds))
    }
}

/// File → Import from Browsers…
struct ChromeImportCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    /// Menu commands sit outside the window tree, so the mode comes from the store.
    @ObservedObject private var modes = ModeStore.shared

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button(copy("menubar.menu.import_action", mode: modes.mode)) {
                ChromeImport.present(openWindow: openWindow)
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
        }
    }
}

/// Every extension installed in the user's Chromium browsers, with a tick box
/// each, converted in one batch.
struct ChromeImportView: View {
    @ObservedObject var vm: ConverterViewModel
    let dismiss: () -> Void

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var t: ModeCopy { ModeCopy(mode: mode) }

    @State private var extensions: [InstalledBrowserExtension]?
    @State private var selected: Set<String> = []
    /// Browsers macOS wouldn't let Vibeduck read on the last scan.
    @State private var blocked: [ChromiumBrowser] = []
    @State private var hovered: String?

    /// The narrowest a row's checkbox, icon and name column may get before its badges wrap under it.
    private static let rowTextMinWidth: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(verbatim: t("import.title"))
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                Text(verbatim: t("import.subtitle"))
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !blocked.isEmpty { blockedNotice }

            listCard

            footer
        }
        .padding(Theme.Space.xl)
        .frame(width: 520)
        .background(AmbientBackground())
        .task { await load() }
        // Back from System Settings with access granted: look again.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard !blocked.isEmpty else { return }
            Task { await load() }
        }
    }

    private var blockedNotice: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            Label {
                Text(verbatim: t("import.blocked.title",
                                 ListFormatter.localizedString(byJoining: blocked.map(\.name))))
            } icon: {
                Image(systemName: "lock.fill")
            }
            .font(Theme.Font.bodyStrong())
            .foregroundStyle(Theme.Colors.ink)

            Text(verbatim: t("import.blocked.body"))
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.body)
                .fixedSize(horizontal: false, vertical: true)

            Button(t("import.blocked.open_settings")) {
                NSWorkspace.shared.open(BrowserProfiles.privacySettingsURL)
            }
            .buttonStyle(.secondary)
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .fill(Theme.Colors.accentYellow.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(Theme.Colors.accentYellow.opacity(0.35), lineWidth: 1))
    }

    // MARK: - List

    private var listCard: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        return Group {
            if let extensions {
                if extensions.isEmpty {
                    Text(verbatim: blocked.isEmpty ? t("import.empty.none") : t("import.empty.blocked"))
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.mute)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(Theme.Space.lg)
                } else {
                    let profiles = orderedProfiles(extensions)
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Space.sm) {
                            ForEach(profiles, id: \.self) { profile in
                                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                    // One profile: the sheet's title already names the browser.
                                    if profiles.count > 1 {
                                        Text(verbatim: profile.label(among: profiles))
                                            .font(Theme.Font.caption())
                                            .foregroundStyle(Theme.Colors.mute)
                                            .padding(.leading, Theme.Space.sm)
                                    }
                                    ForEach(extensions.filter { $0.profile == profile }) { row($0) }
                                }
                            }
                        }
                        .padding(Theme.Space.sm)
                    }
                }
            } else {
                VStack(spacing: Theme.Space.sm) {
                    ProgressView().controlSize(.small)
                    Text(verbatim: t("import.scouting"))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minHeight: 220, maxHeight: 380)
        .background(Color.clear.liquidGlass(radius: Theme.Radius.lg))
        .overlay(shape.strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        .clipShape(shape)
        .animation(reduceMotion ? nil : Theme.Motion.gentle, value: extensions?.count)
    }

    /// One extension: checkbox, icon, name with browser and version, the reason
    /// it starts unticked (if any), and the trailing badges.
    private func row(_ ext: InstalledBrowserExtension) -> some View {
        let isOn = Binding(get: { selected.contains(ext.id) },
                           set: { on in if on { selected.insert(ext.id) } else { selected.remove(ext.id) } })
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.md) {
                selectionControls(ext, isOn: isOn)
                    .frame(minWidth: Self.rowTextMinWidth, idealWidth: Self.rowTextMinWidth,
                           maxWidth: .infinity, alignment: .leading)
                trailingBadges(ext)
                    .fixedSize()
            }
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                selectionControls(ext, isOn: isOn)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Theme.Space.sm) {
                    trailingBadges(ext)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(shape.fill(hovered == ext.id ? Theme.Colors.surfaceCard : Theme.Colors.surfaceElevated))
        .contentShape(shape)
        .onHover { hovered = $0 ? ext.id : (hovered == ext.id ? nil : hovered) }
        .onTapGesture { isOn.wrappedValue.toggle() }
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
    }

    /// The checkbox, icon, and name with its browser, version and status.
    private func selectionControls(_ ext: InstalledBrowserExtension, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Theme.Space.md) {
            Toggle("", isOn: isOn)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(ext.name)
            ExtensionGlyph(iconData: ext.iconPNG, monogram: ExtensionGlyph.monogram(for: ext.name))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: ext.name)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(verbatim: "\(ext.profile.browser.name) • \(ext.version)")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .lineLimit(1)
                if let status = status(ext) {
                    Text(verbatim: status)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .lineLimit(2)
                }
            }
        }
    }

    /// The badges at the row's trailing edge: stored settings and the Safari version link.
    private func trailingBadges(_ ext: InstalledBrowserExtension) -> some View {
        HStack(spacing: Theme.Space.sm) {
            if ext.hasStoredSettings { settingsBadge }
            if let alt = SafariAlternatives.lookup(chromeId: ext.chromeId) {
                Button { NSWorkspace.shared.open(alt.url) } label: {
                    Label(t("import.row.safari_version"), systemImage: "safari")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// The trailing badge for an extension whose settings come along.
    private var settingsBadge: some View {
        Text(verbatim: t("import.row.settings_found"))
            .font(Theme.Font.caption())
            .foregroundStyle(Theme.Colors.primaryText)
            .padding(.horizontal, Theme.Space.sm)
            .frame(height: 20)
            .background(Capsule().fill(Theme.Colors.primary.opacity(0.12)))
            .fixedSize()
    }

    /// The one reason a row starts unticked, if there is one.
    private func status(_ ext: InstalledBrowserExtension) -> String? {
        if alreadyInSafari(ext) { return t("import.status.in_safari") }
        if !ext.enabled { return t("import.status.off", ext.profile.browser.name) }
        if ext.unpacked { return t("import.status.unpacked") }
        return nil
    }

    // MARK: - Footer

    private var footer: some View {
        let count = selected.count
        return HStack(alignment: .center) {
            Button(t("import.action.cancel"), action: dismiss)
                .buttonStyle(.plain)
                .font(Theme.Font.button())
                .foregroundStyle(Theme.Colors.body)
                .padding(.horizontal, Theme.Space.md)
                .keyboardShortcut(.cancelAction)
            Spacer()
            Button(count == 0 ? t("import.action.convert") : t("import.action.convert_count", count)) { start() }
                .buttonStyle(.primary)
                .disabled(count == 0)
                .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: - Actions

    private func load() async {
        let (found, denied) = await Task.detached(priority: .userInitiated) {
            (BrowserExtensionScanner.scan(), BrowserProfiles.blocked())
        }.value
        // The ids the previous scan listed, so a reload can tell an extension
        // that just appeared from one the user already decided about.
        let previousIds = Set((extensions ?? []).map(\.id))
        withAnimation(reduceMotion ? nil : Theme.Motion.gentle) {
            blocked = denied
            extensions = found
        }
        // Start with what's worth converting: on in the browser, installed from
        // a store (an unpacked folder is someone's work in progress), not
        // already in Safari, and not something its maker already ships for Safari.
        let defaults = Set(found.filter { ext in
            ext.enabled && !ext.unpacked && !alreadyInSafari(ext)
                && SafariAlternatives.lookup(chromeId: ext.chromeId) == nil
        }.map(\.id))
        selected = ChromeImportSelection.merged(selected: selected,
                                                previousIds: previousIds,
                                                presentIds: Set(found.map(\.id)),
                                                defaults: defaults)
    }

    private func start() {
        guard let extensions else { return }
        // Refused while a flow is busy. The sheet stays open with the selection, and the window comes forward.
        guard vm.canStartNewFlow else {
            MainWindow.show()
            return
        }
        let items = extensions.filter { selected.contains($0.id) }.map { ext in
            QueueItem(name: ext.name, iconPNG: ext.iconPNG,
                      storeId: ext.fromWebStore ? ext.chromeId : nil,
                      chromeId: ext.chromeId,
                      settingsProfile: ext.profile) {
                try await Task.detached(priority: .userInitiated) {
                    try BrowserExtensionScanner.stage(ext)
                }.value
            }
        }
        dismiss()
        // The queue's panel opens on the same window; let this one close first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            ConversionQueue.shared.start(items, vm: vm)
        }
    }

    private func alreadyInSafari(_ ext: InstalledBrowserExtension) -> Bool {
        vm.history.isInstalled(chromeId: ext.chromeId)
    }

    private func orderedProfiles(_ list: [InstalledBrowserExtension]) -> [BrowserProfile] {
        var seen = Set<BrowserProfile>()
        return list.map(\.profile).filter { seen.insert($0).inserted }
    }
}
