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
    /// Tries the move again and returns the apps that are still stuck, so a pass
    /// that fails can replay the warning with the names that are still true.
    let retry: () -> [UntrashedApp]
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
    /// as well as drawn, so a VoiceOver user learns the retry did not work. A pass
    /// that clears the rest takes the banner off screen, so it says that too:
    /// otherwise the warning a VoiceOver user just heard simply vanishes, with no
    /// word on whether the retry worked. The spoken names come from the list the
    /// retry returns, not the snapshot the banner was built with.
    private func retryAndPulse() {
        let remainingApps = retry()
        if !remainingApps.isEmpty, !reduceMotion {
            withAnimation(.linear(duration: 1.5)) { pulse += 3 }
        }
        let remainingPaths = Set(remainingApps.map(\.path))
        let cleared = apps.filter { !remainingPaths.contains($0.path) }
        Announcer.say(Self.retryAnnouncement(cleared: cleared, remaining: remainingApps, mode: mode))
    }

    /// What VoiceOver hears after a retry: the warning again while an app is still
    /// stuck, and the confirmation when the pass moved the rest. Pure, so the
    /// sentence can be checked without a banner on screen.
    static func retryAnnouncement(cleared: [UntrashedApp], remaining: [UntrashedApp],
                                  mode: AppMode) -> String {
        if !remaining.isEmpty {
            return remaining.count == 1
                ? copy("settings.extensions.trash_failed.title_one", mode: mode,
                       args: [remaining.first?.name ?? ""])
                : copy("settings.extensions.trash_failed.title_many", mode: mode,
                       args: [remaining.count])
        }
        guard !cleared.isEmpty else { return "" }
        return cleared.count == 1
            ? copy("settings.extensions.trash_failed.retried_one", mode: mode,
                   args: [cleared.first?.name ?? ""])
            : copy("settings.extensions.trash_failed.retried_many", mode: mode,
                   args: [cleared.count])
    }

    private func reveal(_ app: UntrashedApp) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: app.path)])
    }
}
