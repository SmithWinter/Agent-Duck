import SwiftUI

/// The one-time prompt for the bundled Safari extension that puts an "Add to
/// Safari" button on Chrome Web Store pages. Safari ships the extension off, so
/// this walks the user through turning it on.
///
/// "Open Safari Settings" opens the extension's row and keeps the sheet up; the
/// heartbeat closes it once Safari reports the extension running. "Got It" calls
/// `dismiss`, which the caller records so the prompt never returns.
struct StoreButtonPromptSheet: View {
    /// Called on any explicit dismissal, so the prompt never shows again.
    let dismiss: () -> Void

    @Environment(\.appMode) private var mode
    private var t: ModeCopy { ModeCopy(mode: mode) }

    var body: some View {
        sheetContent
            .modifier(SheetEntrance())
    }

    private var sheetContent: some View {
        VStack(spacing: Theme.Space.lg) {
            Image(systemName: "safari")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(Theme.Colors.primary)
                .frame(width: 64, height: 64)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                    .fill(Theme.Colors.primary.opacity(0.14)))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                    .strokeBorder(Theme.Colors.primary, lineWidth: 1.5))
                .padding(.top, Theme.Space.sm)

            Text(verbatim: t("store.prompt.headline"))
                .font(Theme.Font.headingMD())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(verbatim: t("store.prompt.body"))
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 380)

            VStack(spacing: Theme.Space.sm) {
                step(1, t("store.prompt.step1"))
                step(2, t("store.prompt.step2"))
                step(3, t("store.prompt.step3"))
            }

            HStack(spacing: Theme.Space.md) {
                Button(t("store.prompt.action.dismiss"), action: dismiss)
                    .buttonStyle(.plain)
                    .font(Theme.Font.button())
                    .foregroundStyle(Theme.Colors.body)
                    .padding(.horizontal, Theme.Space.md)
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: Theme.Space.sm)
                Button(t("store.prompt.action.open_safari")) {
                    StoreButton.openSafariSettings()
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, Theme.Space.xs)
        }
        .padding(Theme.Space.xxl)
        .frame(width: 460)
        .background(AmbientBackground())
    }

    /// One numbered instruction on an elevated card.
    private func step(_ number: Int, _ text: String) -> some View {
        HStack(spacing: Theme.Space.md) {
            Text(verbatim: "\(number)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Colors.primaryText)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.Colors.primary.opacity(0.12)))
            Text(verbatim: text)
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .fill(Theme.Colors.surfaceElevated))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }
}
