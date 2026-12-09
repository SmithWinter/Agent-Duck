import SwiftUI

/// How to let Safari load an ad-hoc build: turn on the developer features, allow
/// unsigned extensions, then switch the extension on. Opened from the Delivered
/// card and from setup's "Later" on the Apple account step.
struct AdHocGuideSheet: View {
    /// The copy key of the button that closes the sheet.
    let dismissKey: String
    /// Closes the sheet. The caller decides what happens next.
    let close: () -> Void

    private static let steps = ["adhoc.guide.step1", "adhoc.guide.step2", "adhoc.guide.step3"]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                CopyText("adhoc.guide.title")
                    .font(Theme.Font.headingMD())
                    .foregroundStyle(Theme.Colors.ink)
                CopyText("adhoc.guide.subtitle")
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: Theme.Space.md) {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, key in
                    HStack(alignment: .top, spacing: Theme.Space.md) {
                        Text(verbatim: "\(index + 1)")
                            .font(Theme.Font.caption())
                            .foregroundStyle(Theme.Colors.onPrimary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Theme.Colors.primary))
                            .accessibilityHidden(true)
                        CopyText(key)
                            .font(Theme.Font.body())
                            .foregroundStyle(Theme.Colors.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            CopyText("adhoc.guide.note")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Theme.Space.md) {
                Button { SafariSettings.openSafari() } label: {
                    CopyText("adhoc.guide.open_safari")
                }
                .buttonStyle(.secondary)
                Spacer(minLength: 0)
                Button(action: close) {
                    CopyText(dismissKey)
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(Theme.Colors.canvas)
        .closesOnEscape(close)
    }
}
