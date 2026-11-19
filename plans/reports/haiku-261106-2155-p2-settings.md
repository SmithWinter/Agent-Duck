# P2 Settings: implementation report

Scope: Vibeduck 2.0.0 redesign, phase P2 (Settings). Nothing committed. The app was not launched.

## Result

- Build: `scratchpad/verify-p2.sh` → `** BUILD SUCCEEDED **`. Full log at `/private/tmp/claude-501/-Users-merlindumbledore-Projects-viaduct-opengui/3914e373-bc00-47b4-b181-b5a7e9a45430/scratchpad/p2-xcode.log`, which has 0 warnings.
- The first build attempt failed in `Sources/Features/Setup/SetupView.swift` (another phase's file, mid-edit). It passed on retry without any change by me.
- `python3 -I scripts/gen-copy.py` ran clean: 4 tables, 293 keys.

## Files

Edited:
- `Sources/SettingsView.swift`: rewritten. Sidebar with General / Extensions / Advanced / About; General and Extensions pages; the Agent-mode toggle; sheets for the dossier, uninstall and certificate expiry. `SettingsSection` keeps its signature for the Intro and Setup callers.
- `Sources/SettingsWindowController.swift`: window title follows the mode.
- `Sources/Features/Health/HealthBanner.swift`: banners and the `ExtensionHealthPill` (state copy and tints in `ExtensionHealthCopy`).
- `Sources/Features/Health/ExtensionHealthMonitor.swift`: removed `Health.help`, which had no callers left. `problem` stays for the notifications.
- `Sources/Features/Advanced/AdvancedConversionSettings.swift`: the old card is gone. Kept the flag struct and `DebugLog` / `DebugLogAction`, which UserModeView uses.
- `Sources/Features/Migration/MigrationArchive.swift`: UI only (rows and status strings). Archive logic untouched.
- `Resources/Localization/copy/copy-settings.json`: 61 new keys, four variants each. No overlap with `copy.json`.

New:
- `Sources/Features/Advanced/AdvancedSettingsPage.swift`: engine, debug, signature warnings, side-panel query, page scripts, Mac migration.
- `Sources/Features/About/AboutSettingsPage.swift`: `AboutMark` (renders the bundled icon), identity, version and build, author and engine credit, tagline (`main.subtitle`), copyright, What's New.
- `Sources/Features/Health/CertificateExpiryDialog.swift`: the expiry sheet. "Remind Me Later" hides it for 24 hours.
- `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift`: dossier, opened by clicking a row.
- `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift`: destructive confirmation, wired to `ConversionHistory.remove`.

Not touched: `copy.json`, `Localizable.strings`, `Theme.swift`, the P0 `Sources/Design/*`, `AppLanguage.swift` logic, `SetupFlow.swift`, `IntroView.swift`, `App.swift`.

## Behaviour

- Language: segmented control (English | Tiếng Việt) in the row, so there is no popup to overlap. A change shows the restart note and a "Restart Now" button.
- Agent mode: always-visible toggle in General, bound to `ModeStore`. Switching is live. Plays `.reveal` on, `.suitDown` off.
- Extensions: health banner with "Fix All" when anything is flagged. Converted list with status pills (healthy / ad-hoc / needs re-sign / Safari unregistered) and a row menu (re-sign, reveal, debug log, remove). Row click opens the dossier. "Re-sign All" is kept. Store card shows status, open store or turn on, reinstall, and the weekly-update toggle.
- Dossier values are read live: bundle path from the record, signing team or ad-hoc from `SigningAccount.installedSignature`, sandbox and PlugInKit from `ExtensionResigner.health`, expiry from `CertificateExpiryMonitor`. A value that can't be read shows "Unknown", not a guess.
- Certificate: the General banner is kept. The sheet opens when the certificate is within 30 days or expired, unless snoozed.
- Motion: page cross-fade (180 ms), row insert and remove (spring), pill state change (200 ms), banner slide, symbol effects on macOS 14+ only (store bounce, engine gear) with Reduce Motion gating. Reduce Motion falls back to opacity.
- Agent decoration: 24 pt dot grid behind the pages and a tinted Agent card.

## Deviations and gaps (decide before shipping)

1. **Agent toggle in Standard.** The Standard General mockup has no Agent-mode row. The plan and IA require an always-visible toggle, so the row is shown in both modes.
2. **Menu-bar "keep running" toggle: not built.** The app has no such switch. Its close-to-menu-bar behaviour is hardwired in `App.swift`, which I don't own.
3. **Sparkle:** the toggle is `automaticallyChecksForUpdates`. There is no separate auto-download toggle, because `Updater.swift` doesn't expose one.
4. **No per-row "Check Store Update".** `startAutoUpdate()` is a global, weekly-gated pass with no single-record entry point.
5. **Dossier omissions:** no Settings Carry-Over section, because the carry-over count is never stored per record. No manifest version, because only `record.version` is stored. The certificate-expiry row shows the monitor's current development certificate, not a per-extension one.
6. **Agent decoration partial.** No sidebar accent line or AGENT badge (NSWindow titles can't carry a badge). The suit-up overlay is for a later phase.
7. **Engine:** the Node runtime status from IA is not shown.
8. **Notification text** in `ExtensionHealthMonitor` and `CertificateExpiryMonitor` still uses `String(localized:)`. Those strings fire outside views, so they need a separate pass.
9. **Unused elsewhere:** `SetupAgainSection` in `SetupFlow.swift` (not mine) is no longer used by Settings. Its owner can remove it.
10. **Stale copy in `copy.json` (not edited):** `settings.about.version` hard-codes "1.7.0 (Build 261106)". `cert.expired.description` hard-codes "Nov 18, 2026". `uninstall.confirm.headline` has no name argument. I used new keys for each of these.
11. Three sheets are attached to the Settings root (certificate, dossier, uninstall). They should never be open at the same time, but this is not enforced.

Status: DONE_WITH_CONCERNS
Summary: P2 Settings is implemented across the four pages, both modes, dialogs, motion and copy. The build succeeds with zero warnings.
Concerns/Blockers: Items 1–11 above. The main decisions for the user are the Agent-toggle placement (1), the missing menu-bar switch (2), and the missing Sparkle auto-download toggle (3).
