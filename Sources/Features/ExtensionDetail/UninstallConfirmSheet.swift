import SwiftUI

/// The destructive confirmation before an extension is removed (IA 7.5). Removal
/// deletes the app bundle, its Safari registration and its archived source, so
/// the sheet names the extension and says the step cannot be undone.
struct UninstallConfirmSheet: View {
    let name: String
    let cancel: () -> Void
    let remove: () -> Void

    @Environment(\.appMode) private var mode

    var body: some View {
        sheetContent
            .modifier(SheetEntrance())
    }

    private var sheetContent: some View {
        VStack(spacing: Theme.Space.lg) {
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(Theme.Colors.accentRed.opacity(0.15))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                        .strokeBorder(Theme.Colors.accentRed, lineWidth: 1.5))
                .overlay(
                    Image(systemName: "trash")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.Colors.accentRed))
                .frame(width: 52, height: 52)

            VStack(spacing: Theme.Space.sm) {
                Text(verbatim: copy("settings.uninstall.headline", mode: mode, args: [name]))
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: copy("uninstall.confirm.description_undoable", mode: mode))
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Theme.Space.md) {
                Button(copy("uninstall.confirm.action.cancel", mode: mode), action: cancel)
                    .buttonStyle(.raycastGhost)
                    .keyboardShortcut(.cancelAction)
                    .frame(maxWidth: .infinity)
                // The fill comes from the style and wraps the label, so the label
                // is what stretches to half the row.
                Button(role: .destructive, action: remove) {
                    Text(verbatim: copy("uninstall.confirm.action.delete", mode: mode))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.raycastDestructive)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(Theme.Colors.canvas)
    }
}
