import SwiftUI
import AppKit

/// Settings → About: identity, version, the engine credit and What's New (IA Tab 4).
/// Shows only the bundled facts. It has no repository link and no hidden targets.
struct AboutSettingsPage: View {
    @Environment(\.appMode) private var mode

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SettingsCard {
                VStack(spacing: Theme.Space.sm) {
                    AboutMark()
                        .padding(.bottom, Theme.Space.xs)
                    Text(verbatim: copy("settings.about.app_name", mode: mode))
                        .font(Theme.Font.headingMD())
                        .foregroundStyle(Theme.Colors.ink)
                    Text(verbatim: versionLine)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                    Text(verbatim: "\(copy("settings.about.author", mode: mode)) • \(copy("settings.about.engine_credit", mode: mode))")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.primary)
                        .multilineTextAlignment(.center)
                    Text(verbatim: copy("main.subtitle", mode: mode))
                        .font(Theme.Font.body())
                        .foregroundStyle(Theme.Colors.body)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Theme.Space.xs)
                    Text(verbatim: copy("settings.about.copyright", mode: mode))
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.ash)
                        .padding(.top, Theme.Space.xs)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Space.lg)
                .padding(.vertical, Theme.Space.xl)
            }

            if let releases = Changelog.bundled {
                SettingsCard {
                    VStack(alignment: .leading, spacing: Theme.Space.md) {
                        HStack(spacing: Theme.Space.sm) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.Colors.primary)
                                .frame(width: 18)
                            Text(verbatim: copy("settings.about.whats_new", mode: mode))
                                .font(Theme.Font.headingSM())
                                .foregroundStyle(Theme.Colors.ink)
                        }
                        ChangelogView(releases: releases)
                    }
                    .padding(Theme.Space.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return copy("settings.about.version_line", mode: mode, args: [version, build])
    }
}

/// The mark at the top of About. It shows the bundled app icon; a later phase
/// animates it with the Agent D transformation.
struct AboutMark: View {
    var size: CGFloat = 72

    var body: some View {
        DuckMark(look: .followMode, size: size)
            .accessibilityHidden(true)
    }
}
