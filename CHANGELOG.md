# Changelog

## 1.5.1 — 2026-11-06

### Fixed
- The Dock icon now matches the Vibeduck logo: the logo's own teal on a solid charcoal background, with no glass or tint effect washing it out.
- Settings → About shows the real app version instead of a fixed "1.0.0", along with the app icon.
- Update checks always use the production feed, even if a different feed URL was left in the app's settings.

### Added
- A "What's New" section in Settings → About that shows this changelog.
- Reinstall Safari Extension in Settings → Extensions: registers Vibeduck's Safari extension again and opens Safari's Extensions settings to turn it on.

## 1.5.0 — 2026-11-06 (first release as Vibeduck)

Viaduct OpenGUI is now **Vibeduck**, with a new logo and the features of Viaduct-CLI up to 1.18.

### Changed
- New name: Vibeduck. The app, its Safari extension, menus, windows and installer all use the new name.
- New logo: a duck whose wings form a bridge arch. It is used for the app icon, the menu bar icon, the Safari extension and the installer.
- New bundle id `com.smithwinter.vibeduck` and URL scheme `vibeduck://`.
- On first launch, Vibeduck brings over your settings, conversion history and converter engine from Viaduct OpenGUI. It then moves the old app to the Trash.
- Removing an extension goes through the engine's `--uninstall`. This also removes the login item that older engines added for native-messaging host apps.

### Added
- **Re-sign** in Settings → Extensions, per extension or for all at once. Vibeduck signs with your Apple Development certificate and falls back to ad-hoc only when the Mac has none. Each extension keeps its sandbox entitlement, so Safari keeps loading it.
- A warning on extensions that Safari can't load because their signature lost its sandbox entitlement.
- **Advanced conversion** settings:
  - Debug builds (`--debug`), with a "View debug log" button for those extensions.
  - Override of the side-panel query (`--panel-query`).
  - A page script for every page of an extension (`--page-script`).
  - A shortcut to the `~/.viaduct/page-scripts` folder.
- The Safari extension now ships icons at 16 to 128 px.

### Fixed
- `scripts/re-sign.sh` keeps each extension's entitlements, and restores the Safari set when they are missing. It used to strip them, so Safari stopped loading the re-signed extensions.

### Updating from 1.4.0
- Sparkle installs 1.5.0 as an installer package, because the bundle id changed. macOS asks for your password once.
- Safari lists the Vibeduck extension as new. Turn it on once in Safari → Settings → Extensions.

## 1.4.0 — 2026-10-27 (Viaduct OpenGUI)

- 100% free and open-source native GUI for Viaduct-CLI.
- Paywall and the 7-day limit removed.
- Import extensions from Chromium browsers.
- Carry extension settings over to Safari.
- Automatic updates through Sparkle, with a GitHub Gist appcast.
- DMG installer with a background that stays sharp on Retina.
