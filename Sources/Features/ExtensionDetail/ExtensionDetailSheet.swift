import SwiftUI
import AppKit

/// The dossier for one converted extension, opened from its row in Settings →
/// Extensions (IA 7.1). Every value is read from the installed bundle, the signing
/// state or the certificate monitor; a value that can't be read says so.
struct ExtensionDetailSheet: View {
    let record: ConversionRecord
    /// A re-sign or fix is running for this extension or the whole list.
    let isBusy: Bool
    /// 0…1 progress of this extension's own re-sign, or nil while the run is on
    /// another record. Nil hides the loader: a bar held at 0% for a whole bulk run
    /// reads as a stuck run, which is the thing the loader exists to disprove.
    let resignProgress: Double?
    let resign: () -> Void
    /// Drops the record from history, through the caller's removal lane so the
    /// confirmation sheet and its undo window still run. The sheet closes itself
    /// first; the caller opens the confirmation on the next run-loop pass.
    let remove: () -> Void
    let close: () -> Void

    @ObservedObject private var certificate = CertificateExpiryMonitor.shared
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inspection: Inspection?

    /// What the installed bundle says about itself, read off the main thread.
    private struct Inspection: Sendable {
        let health: ExtensionResigner.Health
        let signature: SigningAccount.ArtifactSignature?
    }

    private var installedPath: String? {
        guard let path = record.installedPath, FileManager.default.fileExists(atPath: path) else { return nil }
        return path
    }

    /// True when the app on disk is not this app's to re-sign: an App Store
    /// download or another developer's native host. Decided by origin, not by the
    /// health sample — before the inspection lands there is no sample yet, and a
    /// re-sign button enabled for that window fails on the developer's signature.
    private var isForeign: Bool {
        !ExtensionOrigin.signedByThisApp(origin: record.installedOrigin)
    }

    /// True when the record knows where its app was installed and the app is no
    /// longer there: the user deleted it outside this app. A record that never
    /// installed (`installedPath == nil`) is not this case, and gets neither the
    /// pill nor the note.
    private var isRemovedExternally: Bool {
        RemovedExtensionActions.isRemoved(installedPath: record.installedPath,
                                          appExists: installedPath != nil)
    }

    var body: some View {
        sheetContent
            // The sheet lands once from a slight overscale instead of popping in.
            .modifier(SheetEntrance())
    }

    private var sheetContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            Text(verbatim: copy("extension.detail.window_title", mode: mode))
                .font(Theme.Font.headingSM())
                .foregroundStyle(Theme.Colors.ink)

            // The dossier scrolls between the title and the buttons: a foreign host
            // with a long name, or a re-sign's loader and note, used to push the
            // buttons off a short screen. The button row stays put and clickable.
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.lg) {
                    // The health pills' red and yellow text miss AA on the bare
                    // sheet canvas (4.18:1 and 4.31:1), so the header sits on a
                    // card like the sections below it — the pills clear AA on a
                    // card ground (4.53:1 and 4.64:1). The card grounds nothing
                    // itself, so the header carries the same inset the section
                    // cards below it use.
                    SettingsCard {
                        header
                            .padding(Theme.Space.lg)
                    }

                    SettingsCard {
                        VStack(alignment: .leading, spacing: Theme.Space.sm) {
                            Text(verbatim: copy("extension.detail.section.tech", mode: mode).uppercased())
                                .font(Theme.Font.caption())
                                .foregroundStyle(Theme.Colors.primary)
                                .padding(.bottom, Theme.Space.xxs)
                            // The path the app used to live at: provenance the user
                            // needs to recognise the entry, shown muted because
                            // nothing is there now.
                            propertyRow(copy("extension.detail.label.app_path", mode: mode),
                                        value: record.installedPath ?? "—", mono: true,
                                        muted: isRemovedExternally)
                            propertyRow(copy("extension.detail.label.signing", mode: mode), value: signingText)
                            propertyRow(copy("extension.detail.label.expiry", mode: mode), value: expiryText)
                            propertyRow(copy("extension.detail.label.sandbox", mode: mode), value: sandboxText)
                            propertyRow(copy("extension.detail.label.pluginkit", mode: mode), value: pluginKitText)
                        }
                        .padding(Theme.Space.lg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // The app is gone, so the technical rows below the path are empty.
                    // Say why, and what the user can still do about it, where the
                    // buttons are rather than only in a tooltip.
                    if isRemovedExternally {
                        Text(verbatim: copy("extension.detail.removed_note", mode: mode))
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(swapTransition)
                    }

                    // While this extension re-signs, the percent loader shows where it is —
                    // the steps (copy, sign each extension, sign the app, swap, register) can
                    // take a while on a big extension, and a disabled button alone says
                    // nothing about that.
                    if isBusy, let resignProgress {
                        PercentLoader(progress: resignProgress)
                            .transition(swapTransition)
                    }

                    // A foreign host is signed by its own developer, so this app won't touch
                    // it: the reason sits where the button is, not only in a tooltip. The
                    // copy follows the origin — App Store vs another developer's native.
                    if isForeign {
                        Text(verbatim: copy(ExtensionOrigin.resignRefusalKey(origin: record.installedOrigin),
                                            mode: mode))
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.mute)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(swapTransition)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            actionButtons
        }
        .padding(Theme.Space.xl)
        .frame(width: 520)
        .background(Theme.Colors.canvas)
        // The loader and the native note arrive and leave as the re-sign state
        // changes; a cross-fade carries them, so the sheet never jumps open.
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: isBusy)
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: isForeign)
        .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: isRemovedExternally)
        .task(id: isBusy) { await inspect() }
    }

    /// How a part of the sheet that appears or leaves enters: a short fade with a
    /// few points of travel. Reduce Motion keeps only the fade.
    private var swapTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4))
    }

    /// The actions in one row when they fit; otherwise stacked, each full width.
    /// A record whose app was deleted outside this app offers the pair its note
    /// promises — convert the extension again, or drop the entry — instead of the
    /// two buttons that need an app on disk and would both sit dead.
    private var actionButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.sm) {
                Spacer(minLength: 0)
                actionSet(fullWidth: false)
            }
            VStack(spacing: Theme.Space.sm) {
                actionSet(fullWidth: true)
            }
        }
    }

    @ViewBuilder
    private func actionSet(fullWidth: Bool) -> some View {
        let revealTitle = copy("settings.extensions.row.reveal", mode: mode)
        let resignTitle = copy("extension.detail.action.resign", mode: mode)
        let reconvertTitle = copy("extension.detail.action.reconvert", mode: mode)
        let removeTitle = copy("extension.detail.action.remove", mode: mode)
        let doneTitle = copy("extension.detail.action.done", mode: mode)
        if isRemovedExternally {
            // Destructive by role so VoiceOver says what the button does; the text
            // variant keeps the words at AA on the sheet's card ground.
            Button(role: .destructive, action: removeEntry) {
                Text(verbatim: removeTitle)
                    .foregroundStyle(Theme.Colors.accentRedText)
                    .frame(maxWidth: fullWidth ? .infinity : nil)
            }
            .buttonStyle(.raycastTertiary)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .disabled(isBusy)
            Button(action: convertAgain) {
                Text(verbatim: reconvertTitle)
                    .frame(maxWidth: fullWidth ? .infinity : nil)
            }
            .buttonStyle(.raycastPrimary)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .disabled(!RemovedExtensionActions.canReconvert(
                sourceExists: FileManager.default.fileExists(atPath: record.sourcePath),
                isBusy: isBusy))
        } else {
            Button(action: reveal) {
                Text(verbatim: revealTitle)
                    .frame(maxWidth: fullWidth ? .infinity : nil)
            }
            .buttonStyle(.raycastTertiary)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .disabled(installedPath == nil)
            Button(action: resign) {
                Text(verbatim: resignTitle)
                    .frame(maxWidth: fullWidth ? .infinity : nil)
            }
            .buttonStyle(.raycastPrimary)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .disabled(isBusy || installedPath == nil || isForeign)
        }
        Button(action: close) {
            Text(verbatim: doneTitle)
                .frame(maxWidth: fullWidth ? .infinity : nil)
        }
        .buttonStyle(.raycastTertiary)
        .fixedSize(horizontal: !fullWidth, vertical: false)
        .keyboardShortcut(.cancelAction)
    }

    /// Closes the sheet, then drops the entry through the caller's removal lane on
    /// the next run-loop pass: two sheets may not dismiss and present in the same
    /// update, and the confirmation carries history's undo window.
    private func removeEntry() {
        close()
        DispatchQueue.main.async { remove() }
    }

    /// Closes the sheet and rebuilds from the source under the same app name. The
    /// main window comes up first so the run reports into it, and the rebuild runs
    /// after the menu's own run-loop pass, the way the menu bar's Convert Again
    /// does it.
    private func convertAgain() {
        close()
        MainWindow.show()
        DispatchQueue.main.async { ConverterViewModel.shared.reconvert(record) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            HistoryIcon(iconData: record.iconData,
                        monogram: record.name.first.map(String.init)?.uppercased() ?? "?")
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(verbatim: record.name)
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1).truncationMode(.middle)
                Text(verbatim: subtitle)
                    .font(Theme.Font.mono())
                    .foregroundStyle(Theme.Colors.mute)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.sm)
            OriginLabel(origin: record.installedOrigin)
            // Neutral, not a fault: the app was deleted outside this app.
            if isRemovedExternally {
                StatusPill(text: copy("settings.extensions.status.removed", mode: mode), kind: .removed)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))
            }
            if installedPath != nil, let inspection,
               // Same rule as the list rows: a foreign app (App Store, another
               // developer's) gets no health pill unless it has a real problem —
               // a MAS receipt reads as `.native` health, which is not "Bản gốc".
               ExtensionOrigin.showsHealthMark(origin: record.installedOrigin, health: inspection.health) {
                ExtensionHealthPill(health: inspection.health)
                    // The pill reads the installed bundle, which takes a moment, so
                    // it fades in once the inspection returns instead of popping in.
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                   value: inspection != nil)
        // The removed pill and the swap to the convert-again pair land together
        // while the sheet stays open: a scan can find the app gone under it.
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                   value: isRemovedExternally)
        // A re-sign changes the health under an inspection that is already there,
        // so the pill swaps with an animation instead of a jump cut.
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion),
                   value: inspection?.health)
    }

    /// The extension ID, then the version, in one mono line.
    private var subtitle: String {
        let version = record.version.map { "v\($0)" } ?? copy("settings.extensions.row.version_unknown", mode: mode)
        guard let id = record.chromeId ?? record.storeId else { return version }
        return "\(id) • \(version)"
    }

    private var signingText: String {
        guard let inspection else { return "—" }
        guard let signature = inspection.signature else { return copy("extension.detail.value.unknown", mode: mode) }
        if signature.adHoc { return copy("extension.detail.value.adhoc", mode: mode) }
        guard let team = signature.teamID else { return copy("extension.detail.value.unknown", mode: mode) }
        return copy("extension.detail.value.team", mode: mode, args: [team])
    }

    private var expiryText: String {
        switch certificate.status {
        case .ok(let expires), .expiringSoon(_, let expires):
            return copy("extension.detail.value.valid_until", mode: mode,
                        args: [CertificateExpiryDialog.dateText(expires)])
        case .expired:
            return copy("settings.extensions.status.expired", mode: mode)
        case .noCertificate:
            return copy("extension.detail.value.unknown", mode: mode)
        }
    }

    private var sandboxText: String {
        guard let inspection else { return "—" }
        switch inspection.health {
        case .missingSandbox: return copy("extension.detail.value.missing", mode: mode)
        case .unsigned:       return copy("extension.detail.value.unknown", mode: mode)
        // Read but not this app's: the entitlements belong to its own developer.
        case .native:         return "—"
        default:              return copy("extension.detail.value.present", mode: mode)
        }
    }

    private var pluginKitText: String {
        guard let inspection else { return "—" }
        switch inspection.health {
        case .notRegistered:                 return copy("settings.extensions.status.unregistered", mode: mode)
        case .disabledInSafari:              return copy("settings.extensions.status.disabled", mode: mode)
        case .missingSandbox, .unsigned:     return copy("extension.detail.value.unknown", mode: mode)
        case .native:                        return "—"
        default:                             return copy("extension.detail.value.registered", mode: mode)
        }
    }

    private func propertyRow(_ label: String, value: String, mono: Bool = false,
                             muted: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.md) {
            Text(verbatim: label)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
            Spacer(minLength: Theme.Space.sm)
            Text(verbatim: value)
                .font(mono ? Theme.Font.mono() : Theme.Font.caption())
                .foregroundStyle(muted ? Theme.Colors.mute : Theme.Colors.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .padding(.vertical, Theme.Space.xxs)
    }

    private func reveal() {
        guard let path = installedPath else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// Reads the bundle's health and signature. Runs when the sheet appears and
    /// again when a re-sign or fix finishes, so the dossier shows the new state.
    private func inspect() async {
        guard let path = installedPath else {
            inspection = nil
            return
        }
        inspection = try? await ProcessSupervisor.offPool {
            Inspection(health: ExtensionResigner.health(appPath: path),
                       signature: SigningAccount.installedSignature(appPath: path))
        }
    }
}
