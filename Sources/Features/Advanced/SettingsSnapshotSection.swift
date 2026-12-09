import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Settings → Advanced: what the user chose on every Settings page, as one file
/// that another Mac can read back. Extensions and their history are not in it —
/// those travel as the migration archive, because they carry apps and sources.
struct SettingsSnapshotSection: View {
    @Environment(\.appMode) private var mode
    /// The file that was read and is waiting for a yes, and the name to show for
    /// it. Non-nil is also what opens the confirmation sheet.
    @State private var pending: AppSettingsSnapshot?
    @State private var pendingName = ""
    /// The last export or import, in the reader's own words.
    @State private var status: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: copy("settings.advanced.settings_file.title", mode: mode),
                        caption: copy("settings.advanced.settings_file.subtitle", mode: mode)) {
                HStack(spacing: Theme.Space.sm) {
                    Button(copy("settings.advanced.settings_file.export", mode: mode),
                           action: exportSettings)
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                    Button(copy("settings.advanced.settings_file.import", mode: mode),
                           action: chooseSettingsFile)
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                }
            }
            if let status {
                Text(verbatim: status)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.bottom, Theme.Space.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(isPresented: Binding(get: { pending != nil },
                                    set: { if !$0 { pending = nil } })) {
            confirmSheet
        }
    }

    // MARK: - Export

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Agent Duck settings.json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            // Read at the moment of the save, so the file is what Settings shows.
            try AppSettingsSnapshot.capture().write(to: url)
            status = copy("settings.advanced.settings_file.exported", mode: mode,
                          args: [url.lastPathComponent])
        } catch {
            status = error.localizedDescription
        }
    }

    // MARK: - Import

    private func chooseSettingsFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = copy("settings.advanced.settings_file.choose", mode: mode)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let snapshot = try AppSettingsSnapshot.read(from: url)
            pendingName = url.lastPathComponent
            pending = snapshot
        } catch {
            status = error.localizedDescription
        }
    }

    /// True when the file names a language other than the one this process is
    /// running in, so the confirmation can say the words change at next launch.
    private var languageChanges: Bool {
        guard let language = pending?.language else { return false }
        return language != AppLanguage.launchedWith.code
    }

    private var confirmSheet: some View {
        VStack(spacing: Theme.Space.lg) {
            VStack(spacing: Theme.Space.sm) {
                Text(verbatim: copy("settings.advanced.settings_file.confirm.title", mode: mode,
                                    args: [pendingName]))
                    .font(Theme.Font.headingSM())
                    .foregroundStyle(Theme.Colors.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: copy(languageChanges
                                        ? "settings.advanced.settings_file.confirm.body_restart"
                                        : "settings.advanced.settings_file.confirm.body",
                                    mode: mode,
                                    args: [pending?.count ?? 0]))
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Theme.Space.md) {
                Button(copy("settings.advanced.settings_file.confirm.cancel", mode: mode)) {
                    pending = nil
                }
                .buttonStyle(.raycastGhost)
                .keyboardShortcut(.cancelAction)
                .frame(maxWidth: .infinity)
                Button(copy("settings.advanced.settings_file.confirm.apply", mode: mode),
                       action: applyPending)
                    .buttonStyle(.raycastPrimary)
                    .keyboardShortcut(.defaultAction)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(Theme.Colors.canvas)
        .modifier(SheetEntrance())
    }

    private func applyPending() {
        guard let snapshot = pending else { return }
        // Read before the sheet closes: it compares the file against the language
        // this process is running in, and the pending file is what it reads.
        let languageWillChange = languageChanges
        let changed = snapshot.apply()
        pending = nil
        // The stores that keep their own copy of a setting are told, so the skin
        // and the update channel the user is looking at match the file. Everything
        // else is read through `@AppStorage`, which follows the defaults.
        if changed.contains(AppSettingsSnapshot.Key.appMode),
           let raw = snapshot.appMode, let applied = AppMode(rawValue: raw) {
            ModeStore.shared.set(applied)
        }
        if changed.contains(AppSettingsSnapshot.Key.betaChannel),
           let beta = snapshot.betaChannel, Updater.shared.betaChannel != beta {
            Updater.shared.betaChannel = beta
        }
        status = changed.isEmpty
            ? copy("settings.advanced.settings_file.unchanged", mode: mode)
            : copy(languageWillChange
                       ? "settings.advanced.settings_file.imported_restart"
                       : "settings.advanced.settings_file.imported",
                   mode: mode,
                   args: [changed.count])
    }
}
