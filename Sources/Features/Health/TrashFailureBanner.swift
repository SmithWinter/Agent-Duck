import SwiftUI
import AppKit

/// The warning about a removal that could not move its app to the Trash: the
/// record left the list, but the app is still installed and Safari can still load
/// it. Built on `NoticeBanner`, so the layout, the tint and the narrow-width
/// fallback match the health and certificate notices.
///
/// It lives outside the extension list in both windows, because a failed removal
/// can empty that list. Every detail line paints `Theme.Colors.body`: `mute` drops
/// under 4.5:1 on the banner's own yellow tint over a glass card.
struct TrashFailureBanner: View {
    let apps: [UntrashedApp]
    /// Tries the move again and returns how many apps are still stuck, so a pass
    /// that fails can replay the warning.
    let retry: () -> Int
    let dismiss: () -> Void

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Replay counter for the warning icon's pulse. A failed retry plays three
    /// pulses and then rests, the way the health banner does.
    @State private var pulse: Double = 0

    var body: some View {
        NoticeBanner(symbol: "exclamationmark.triangle.fill",
                     tint: Theme.Colors.accentYellowText,
                     title: title,
                     symbolPhase: pulse) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(verbatim: copy("settings.extensions.trash_failed.detail", mode: mode))
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
                if apps.count == 1, let app = apps.first {
                    Text(verbatim: app.path)
                        .font(Theme.Font.mono())
                        .foregroundStyle(Theme.Colors.body)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                } else {
                    // One line per app, each with its own Reveal: a single button
                    // cannot point at more than one file.
                    ForEach(apps) { app in
                        HStack(spacing: Theme.Space.sm) {
                            Text(verbatim: app.name)
                                .font(Theme.Font.captionStrong())
                                .foregroundStyle(Theme.Colors.ink)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(verbatim: app.path)
                                .font(Theme.Font.mono())
                                .foregroundStyle(Theme.Colors.body)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                            Button(copy("settings.extensions.row.reveal", mode: mode)) { reveal(app) }
                                .buttonStyle(.raycastGhost)
                                .controlSize(.small)
                                .fixedSize()
                        }
                    }
                }
            }
        } actions: {
            Button(copy("settings.extensions.trash_failed.retry", mode: mode)) { retryAndPulse() }
                .buttonStyle(.raycastPrimary)
                .fixedSize()
            if apps.count == 1, let app = apps.first {
                Button(copy("settings.extensions.row.reveal", mode: mode)) { reveal(app) }
                    .buttonStyle(.raycastTertiary)
                    .fixedSize()
            }
            Button(copy("settings.extensions.trash_failed.dismiss", mode: mode), action: dismiss)
                .buttonStyle(.raycastGhost)
                .fixedSize()
        }
    }

    private var title: String {
        guard apps.count != 1 else {
            return copy("settings.extensions.trash_failed.title_one", mode: mode,
                        args: [apps.first?.name ?? ""])
        }
        return copy("settings.extensions.trash_failed.title_many", mode: mode, args: [apps.count])
    }

    /// One more try. A pass that leaves an app behind replays the warning — spoken
    /// as well as drawn, so a VoiceOver user learns the retry did not work.
    private func retryAndPulse() {
        let remaining = retry()
        guard remaining > 0 else { return }
        if !reduceMotion { pulse += 3 }
        Announcer.say(remaining == 1
            ? copy("settings.extensions.trash_failed.title_one", mode: mode,
                   args: [apps.first?.name ?? ""])
            : copy("settings.extensions.trash_failed.title_many", mode: mode, args: [remaining]))
    }

    private func reveal(_ app: UntrashedApp) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: app.path)])
    }
}
