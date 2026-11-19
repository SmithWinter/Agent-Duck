# Health check and certificate expiry (Vibeduck 1.6.0 work)

## Done

Feature 1, extension health:
- `ExtensionResigner.Health` gained `notRegistered` (PlugInKit has no registration for the appex). The check runs `pluginkit -m -i <CFBundleIdentifier>` off the main thread. An unreadable identifier or a failed `pluginkit` launch counts as registered, so a tool failure never raises a warning.
- `ExtensionHealthMonitor` (`Sources/Features/Health/ExtensionHealthMonitor.swift`) scans at launch (20 s delay), after a conversion or auto-update (10 s delay, so the CLI can register with Safari first), after re-sign, reinstall, or remove, and every 6 h. Scans never overlap; a request during a scan queues one more pass.
- Notifications fire only for (record, problem) pairs not already announced. The announced set is stored in UserDefaults (`extensionHealth.announced`), so a relaunch doesn't repeat them. A click opens Settings → Extensions via `NotificationRouter`.
- Menu bar: `MenuBarBadge` draws a non-template icon (duck in label color, red dot). The menu gets "N extensions need attention…" at the top.
- Settings → Extensions: `HealthBanner` with "Fix all". Fix all re-signs signature problems through `history.resign`, and runs `pluginkit -a` plus `lsregister -f` for `notRegistered`. Progress shows in the banner. The summary alert appears only on failure. Row status text now covers `notRegistered`.

Feature 2, certificate expiry:
- `SigningAccount.developmentCertificateExpiry()` returns team, expiry and SHA-1. Valid certificates are preferred (team match first), and expired ones are returned only when nothing valid exists.
- `CertificateExpiryMonitor` (`Sources/Features/Health/CertificateExpiryMonitor.swift`): launch check plus every 6 h. Status is `noCertificate`, `ok`, `expiringSoon` (30 days or less), or `expired`. The expiry notification is limited to once per day (`certificateExpiry.lastNotified`).
- Renewal: the newest certificate is stored in `certificateExpiry.lastSHA1` / `.lastExpiry`. A later expiry triggers the renewal banner and notification, once. The pending flag is persisted and cleared only by a Re-sign all in which every extension is signed with a real certificate.
- General page shows `CertificateBanner`. The renewal banner takes precedence over expiry banners.

## Deviations from the brief

- The expiring-soon text reads "Then re-sign your extensions in Vibeduck." The brief's "then Vibeduck re-signs your extensions" implied an automatic re-sign that doesn't exist.
- The status enum case is `noCertificate`, not `none`, to avoid clashing with `Optional.none`.
- `Health` now has a `String` raw value, so it serves as a stable key in the announced set.

## Verification

- `scratchpad/verify-app.sh` prints `** BUILD SUCCEEDED **`.
- A compile with warnings shown: no warnings in the touched Health, SigningAccount, ExtensionResigner, SettingsView, ConversionHistory or App files. Two pre-existing warnings in `ConverterViewModel.swift` (the store-button observer and the `[weak self]` capture in `ensureCLIInstalled`) were fixed in passing.
- Not verified: the app was not launched, and no `pluginkit -a`, `-r` or `codesign` ran against real apps. The notRegistered check, the badge rendering in light and dark menu bars, and the notification delivery are untested at runtime.

## Concerns

- `pluginkit -m -i` reports a registration for any copy of the bundle id. If a stale copy elsewhere is registered and this copy isn't, the check reads "registered". This matches the brief's rule, but it can miss that case.
- `ExtensionUpdater.swift:180` still has a pre-existing `UserNotifications` Sendable warning. It's outside the touched set and was left as is.
- The working tree also contains changes from other work, including `project.yml`, `build.sh`, `.gitignore`, `README.md`, `Info.plist` files and `Vibeduck.xcodeproj/project.pbxproj`. `xcodegen generate` (run by the verify script) rewrites the project file, so the pbxproj diff may come from regeneration, not from hand edits. Nothing was committed.
- Cleanup: my warning-check run created `dd3/` (about 740 MB) inside the repo. It has been removed.

Status: DONE_WITH_CONCERNS
Summary: Both features are implemented and `verify-app.sh` prints `** BUILD SUCCEEDED **`. Runtime behavior of the new notRegistered check, the menu-bar badge and notification delivery is untested because the app was not launched.
Concerns/Blockers: See the Concerns section above.
