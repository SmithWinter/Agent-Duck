# Mission Log

Field reports from Agent Duck, newest operation first.

## 1.6.0 — 2026-11-06

**Operation Safari Zone.** Agent Duck learns Vietnamese, patrols the extensions it has delivered, and warns you before your papers run out.

### New gear
- **Vietnamese interface.** Every screen, menu, alert and notification is translated. Pick System, English or Tiếng Việt in Settings → General. The Safari extension's Add to Safari button follows Safari's language.
- **Field patrol.** Vibeduck checks your converted extensions at launch, after each delivery or re-sign, and every 6 hours. It spots a lost sandbox entitlement, an ad-hoc or broken signature, and extensions Safari no longer knows about.
  - Trouble shows up as a notification and a red dot on the menu bar icon.
  - **Fix all** in Settings → Extensions re-signs or re-registers every casualty in one go.
- **Papers expiry alert.** You get a warning 30 days before your Apple Development certificate expires, and again once it has, with the steps to renew it in Xcode. When a new certificate turns up, Vibeduck offers to re-sign all your extensions.
- **Mission Briefing.** Agent Duck, your undercover operative inside Safari, walks you through what Vibeduck can do. It opens once after this update, and any time from Help → Mission Briefing or Settings → About.
- **What's New in Vietnamese** when the app runs in Vietnamese.

### Change of tactics
- The main screen now runs like a smuggling job, from Chromium City to the Safari Zone: drop the goods, Smuggle into Safari, follow the crate across the border, and find it under Recent deliveries. Importing from your browsers is now **Raid Chromium City**.
- Crates replace puzzle pieces as the drop-zone icon.
- About shows the author, Agent Duck, and no longer links to the repository.
- Leftovers from the old paid plan, such as Pro and free-quota screens nobody could reach, are gone.
- Each release ships with one command, `scripts/release.sh`. It checks that the update downloads without a login before anything goes live.

## 1.5.1 — 2026-11-06

**Operation Clean Cover.** The disguise is now complete.

### Patched holes
- The Dock icon matches the Vibeduck logo: the logo's own teal on solid charcoal, with no glass or tint washing it out.
- Settings → About shows the real app version instead of a fixed "1.0.0", next to the app icon.
- Update checks always use the official feed, even if an old feed address was left behind in the app's settings.

### New gear
- A What's New section in Settings → About that shows this log.
- **Reinstall Safari Extension** in Settings → Extensions registers Vibeduck's Safari extension again and opens Safari's Extensions settings so you can turn it on.

## 1.5.0 — 2026-11-06 (first operation as Vibeduck)

**Operation New Identity.** Viaduct OpenGUI goes undercover as **Vibeduck**, with a new face and the features of Viaduct-CLI up to 1.18.

### Change of tactics
- New name: Vibeduck. The app, its Safari extension, menus, windows and installer all use it.
- New logo: a duck with an arch-shaped door. It's on the app icon, the menu bar, the Safari extension and the installer.
- New bundle id `com.smithwinter.vibeduck` and URL scheme `vibeduck://`.
- On first launch, Vibeduck moves your settings, conversion history and converter engine over from Viaduct OpenGUI, then sends the old app to the Trash.
- Removing an extension goes through the engine's `--uninstall`, which also clears the login item older engines left behind for native-messaging host apps.

### New gear
- **Re-sign** in Settings → Extensions, one extension at a time or all at once. Vibeduck signs with your Apple Development certificate, and falls back to ad-hoc only when the Mac has none. Each extension keeps its sandbox entitlement, so Safari keeps loading it.
- A warning on extensions Safari can't load because their signature lost its sandbox entitlement.
- **Advanced conversion** settings:
  - Debug builds (`--debug`), with a View debug log button for those extensions.
  - Override the side-panel query (`--panel-query`).
  - A page script for every page of an extension (`--page-script`).
  - A shortcut to the `~/.viaduct/page-scripts` folder.
- The Safari extension ships icons from 16 to 128 px.

### Patched holes
- `scripts/re-sign.sh` keeps each extension's entitlements, and restores the Safari set when they are missing. It used to strip them, so Safari stopped loading the re-signed extensions.

### Moving in from 1.4.0
- Sparkle installs 1.5.0 as an installer package, because the bundle id changed. macOS asks for your password once.
- Safari lists the Vibeduck extension as new. Turn it on once in Safari → Settings → Extensions.

## 1.4.0 — 2026-10-27 (archived file: Viaduct OpenGUI)

- A free native GUI for Viaduct-CLI.
- Paywall and the 7-day limit removed.
- Import extensions from Chromium browsers.
- Carry extension settings over to Safari.
- Automatic updates through Sparkle, with a GitHub Gist appcast.
- DMG installer with a background that stays sharp on Retina.
