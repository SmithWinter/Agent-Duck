# Full Vibeduck rename: report

Date: 2026-11-06 (Asia/Saigon). Scope: all internal names moved from Viaduct to Vibeduck, data migration added, menu-bar icon wired. Nothing committed. Uncommitted work kept.

## What changed

**Identity**
- App bundle id `com.smithwinter.vibeduck`; extension `com.smithwinter.vibeduck.Extension`; `bundleIdPrefix: com.smithwinter`; `CFBundleURLName` `com.smithwinter.vibeduck`.
- URL scheme `vibeduck://` (project.yml, root Info.plist, `App.swift`, `content.js`).
- Extension display name `Vibeduck`; manifest `"name": "Vibeduck"`.
- Native messaging host id and notification names (`com.smithwinter.vibeduck.progress.*`, `...storebutton.alive`) in `background.js`, `SafariWebExtensionHandler.swift`, `StoreButton.swift`, `InstallProgressBridge.swift`.
- Extension-to-background message types are now `vibeduck-progress` and `vibeduck-installed` (content.js and background.js updated together).
- `SUFeedURL` and `SUPublicEDKey` are byte-identical to HEAD (verified by checksum). `NSHumanReadableCopyright` unchanged.

**Swift symbols and files**
- `ViaductApp` to `VibeduckApp`; `ViaductShortcuts` to `VibeduckShortcuts`.
- `git mv Sources/Features/Shortcuts/ViaductIntents.swift` to `VibeduckIntents.swift`.
- `installViaduct`/`removeViaduct` in content.js to `installVibeduck`/`removeVibeduck`.
- User-Agent `VibeduckApp`; temp prefixes `vibeduck-export-`, `vibeduck-settings-`, `vibeduck-shortcut-`; seed script `vibeduck-storage-seed.js`.

**Storage paths**
- Application Support `Viaduct/` to `Vibeduck/` (CLI install dir, archived sources).
- Caches `Viaduct/` to `Vibeduck/` (import, seeded, migration staging). These are transient, so they are not migrated.
- Export manifest is written as `vibeduck-extensions.json` with root folder `Vibeduck extensions`. Import still accepts `viaduct-extensions.json`.
- The bundle-id fallback for logs is `Vibeduck`.
- No UserDefaults key contained "viaduct", so no key renames were needed.

**Scripts**
- `dmg/make-dmg.sh`: the `/Applications/Viaduct.app` fallback is removed; it only looks for `Vibeduck.app`.
- `Resources/bin/fetch-node.sh`: env var `VIADUCT_NODE_VERSION` is now `VIBEDUCK_NODE_VERSION`. Anyone who set the old variable must switch to the new one.
- `.gitignore`: `Vibeduck.dmg`.
- `build.sh` and `scripts/*.sh` already used Vibeduck names and killall target; no edits needed.

**Migration (new file `Sources/Features/Migration/LegacyMigration.swift`)**
- Called from `VibeduckApp.init()`. The App init is used instead of `applicationWillFinishLaunching` so the migration runs before `ConverterViewModel.shared` (and therefore `ConversionHistory`) is touched.
- Steps, all best-effort and logged with NSLog:
  1. If the running bundle is `Viaduct.app`, move it to `Vibeduck.app` (unless that already exists) and relaunch with `createsNewApplicationInstance`, then terminate. If the move fails, keep running. If the relaunch fails, keep running from the new path.
  2. Copy keys from `com.magicelk235.viaduct` that are not already set. Skip `Apple*` and `NS*` keys and `SULastCheckTime`. Set `migratedFromViaduct`.
  3. Move `Application Support/Viaduct` to `Vibeduck` if the target does not exist. Rewrite `/Application Support/Viaduct/` in the stored `conversionHistory` records. The rewrite works on the decoded JSON, because `JSONEncoder` escapes `/`.
  4. Unregister `*.appex` with `pluginkit -r`, then trash `/Applications/Viaduct.app` or `~/Applications/Viaduct.app` if its bundle id is `com.magicelk235.viaduct` and it is not the running app.
- The data steps still run in the process that starts a relaunch. They are idempotent, so the relaunched copy can run them again safely.
- Not run on this machine, per instructions.

**Menu bar icon**
- `menubarIcon` loads `Bundle.main.image(forResource: "menubar-icon")`, sets height 18 with aspect kept, `isTemplate = true`, `accessibilityDescription = "Vibeduck"`. The system-symbol fallback is kept.
- Deviation: the PNGs are not in the resources phase. When a PNG and its `@2x` sibling are both listed as resources, Xcode's `TiffUtil -cathidpicheck` merges them into one `menubar-icon.tiff`, and the two PNGs are not copied (seen in the Xcode activity log). `project.yml` instead has a `postBuildScripts` entry "Copy menu-bar icons" that `cp`s both PNGs into `$BUILT_PRODUCTS_DIR/$CONTENTS_FOLDER_PATH/Resources/`.

**Config and docs**
- `project.yml`, `Info.plist` and `Extension/Info.plist` updated (URL scheme, bundle ids, extension display name).
- `appcast.xml` release heading is now `Vibeduck 1.4.0`.
- `README.md` had no changes needed. The only remaining old-name uses there are the "Formerly" line, upstream-engine names and the GitHub repo URL and folder name.
- `MARKETING_VERSION` unchanged (1.5.0). No icon art touched.

## Verification

- `verify-app.sh`: `** BUILD SUCCEEDED **`, `id: com.smithwinter.vibeduck`, `name: Vibeduck`, appex `VibeduckExtension.appex`.
- Debug bundle: `Contents/Resources/menubar-icon.png` and `menubar-icon@2x.png` are present. The appex `CFBundleIdentifier` is `com.smithwinter.vibeduck.Extension`. The app URL scheme is `vibeduck`.
- `bash -n` passes for `build.sh`, `dmg/make-dmg.sh`, `scripts/re-sign.sh`, `scripts/sign-release.sh`, `Resources/bin/fetch-node.sh`.
- The app was not launched, and `/Applications` and `~/Applications` were not touched.

## Remaining `viaduct` hits (final grep)

Excluding `build/`, `.git/`, `plans/`, the generated project and binaries.

| Location | Category | Reason |
|---|---|---|
| `README.md:7` | Legacy label | "Formerly Viaduct OpenGUI." (allowed) |
| `README.md:10, 28, 34, 145` | Upstream | Viaduct-CLI, `@magicelk235/viaduct`, `magicelk235/Viaduct-CLI` |
| `README.md:63-64, 123` | Repo | `SmithWinter/viaduct-opengui` URL and checkout folder name |
| `appcast.xml:17` | Upstream | "for Viaduct-CLI" |
| `appcast.xml:26` | **Concern** | 1.4.0 enclosure `.../releases/download/v1.4.0/Viaduct.dmg`, a live release asset name |
| `Sources/SettingsView.swift:198, 209` | Upstream / repo | "Viaduct CLI" text, GitHub URL |
| `Sources/Updater.swift:5` | Repo | GitHub URL in comment |
| `Sources/CLIUpdater.swift:4, 11` | Upstream | npm package `@magicelk235/viaduct` |
| `Sources/ConverterViewModel.swift:228` | Upstream | "the viaduct engine" |
| `Sources/ConverterViewModel.swift:653` | Upstream | `$ viaduct` CLI command log line |
| `Sources/CLIRunner.swift:4` | Upstream | Comment: the installed viaduct CLI |
| `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:99` | Upstream | Matches the `$ viaduct` log prefix |
| `Sources/SigningAccount.swift:23` | Upstream | Mirrors upstream `detectXcodeTeam()` |
| `dmg/update-policy-selfcheck.swift:156` | Upstream | Comment referencing upstream packager |
| `Sources/Features/Advanced/AdvancedConversionSettings.swift:35` | Upstream | `~/.viaduct/page-scripts` (CLI path) |
| `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift:257, 505, 508` | Upstream | Comments on the upstream converter/runtime; `__viaduct` bookkeeping-key regex |
| `Sources/App.swift:86` | Legacy migration | Comment naming the pre-rename build |
| `Sources/Features/Migration/LegacyMigration.swift` (all hits) | Legacy migration | Reads old domain, old folder, old app |
| `Sources/Features/Migration/MigrationArchive.swift:12` | Legacy import | Accepts `viaduct-extensions.json` |
| `icon.svg:3`, `assets/icon.svg:3` | Art file | Description "Stylized Viaduct Arch" inside icon art; left per instruction |
| `dmg/make-dmg-bg.swift:4, 49` | Motif | "viaduct arch" is the bridge motif in the background art, not the app name |

Also present but not matched by the grep: `build/` (generated, contains old-name build outputs) and `Vibeduck.dmg` at the repo root (a stale DMG, created Nov 6). Both were left untouched.

## Concerns

1. **Sparkle and the bundle-id change.** Sparkle normally refuses an update whose `CFBundleIdentifier` differs from the installed app. An existing `com.magicelk235.viaduct` install may therefore not update in place to 1.5.0. This was not tested, and it needs checking before release. The `SUFeedURL` and `SUPublicEDKey` values are unchanged as requested.
2. **Safari extension identity.** The appex id changed, so Safari will treat it as a new extension. Users will need to enable the new one once.
3. **Appcast enclosure.** `appcast.xml` still points the 1.4.0 enclosure at the release asset `Viaduct.dmg`. Renaming it would break the link unless the asset is re-uploaded under the new name. The heading was renamed.
4. **Menu-bar PNGs.** Built via a post-build copy, not a resources entry (see above). If Xcode's TiffUtil behavior changes, the PNGs could be merged again.
5. **Extension manifest name.** `manifest.json` `"name"` changed from "Vibeduck Install" to "Vibeduck", following the spec. This changes the name shown in Safari's extension list.
6. **Warnings.** The build reports success. I did not audit warnings in the new Swift code.

Status: DONE_WITH_CONCERNS
Summary: Renamed all app-owned Viaduct names to Vibeduck (bundle ids, URL scheme, Swift symbols, storage paths, export format, scripts, menu bar icon), added the one-time LegacyMigration, and the Debug build succeeds with the expected bundle identity. Upstream engine names are kept, and the remaining hits are classified above.
Concerns/Blockers: Sparkle likely rejects an update that changes the bundle id, the 1.4.0 appcast enclosure still uses the old `Viaduct.dmg` asset name, and the menu-bar PNGs are copied by a post-build script because Xcode merges them into a TIFF when they are listed as resources.
