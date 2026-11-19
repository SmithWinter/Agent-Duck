# Vibeduck rename report

Status: DONE_WITH_CONCERNS

## Files changed (app identity)

Text only, no bundle IDs, URL schemes, paths, or engine references touched.

- /Users/merlindumbledore/Projects/viaduct-opengui/Info.plist (display name, CFBundleName, usage text)
- /Users/merlindumbledore/Projects/viaduct-opengui/Extension/Info.plist (display name, CFBundleName)
- /Users/merlindumbledore/Projects/viaduct-opengui/Extension/Resources/manifest.json, content.js, background.js (UI text)
- /Users/merlindumbledore/Projects/viaduct-opengui/Extension/SafariWebExtensionHandler.swift (header comment)
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/App.swift, SettingsView.swift, UserModeView.swift, StoreButton.swift, Updater.swift, ConversionHistory.swift, ExtensionUpdater.swift, ConverterViewModel.swift
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Theme.swift
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Features/Setup/SetupView.swift, SetupFlow.swift
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Features/ChromeImport/ChromeImportView.swift
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Features/Shared/ConversionQueue.swift, ConversionQueueView.swift, ChromiumBrowsers.swift
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift, LevelDBReader.swift, Snappy.swift, SettingsCarryOver.swift
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Features/Migration/MigrationArchive.swift (dialog text and default save name only)
- /Users/merlindumbledore/Projects/viaduct-opengui/Sources/Features/Shortcuts/ViaductIntents.swift (strings only)
- /Users/merlindumbledore/Projects/viaduct-opengui/build.sh, dmg/make-dmg.sh, dmg/dmg-split.swift, dmg/make-dmg-bg.swift, scripts/re-sign.sh
- /Users/merlindumbledore/Projects/viaduct-opengui/.gitignore (added Vibeduck.dmg, kept Viaduct.dmg and *.dmg)
- /Users/merlindumbledore/Projects/viaduct-opengui/README.md (title, alt text, install and build steps, "Formerly Viaduct OpenGUI." line)
- /Users/merlindumbledore/Projects/viaduct-opengui/appcast.xml (channel title only)

## File operations

- Old entitlements removed and new ones staged as a rename: Viaduct.entitlements -> Vibeduck.entitlements, Extension/ViaductExtension.entitlements -> Extension/VibeduckExtension.entitlements (staged, not committed).
- Old project removed with git rm and rm -rf: Viaduct.xcodeproj.
- Old pbxproj uncommitted diff backed up to /private/tmp/claude-501/-Users-merlindumbledore-Projects-viaduct-opengui/3914e373-bc00-47b4-b181-b5a7e9a45430/scratchpad/old-pbxproj.diff (51 lines).
- xcodegen generate produced /Users/merlindumbledore/Projects/viaduct-opengui/Vibeduck.xcodeproj (untracked; not added).

## Verification

- bash -n: build.sh, dmg/make-dmg.sh, scripts/re-sign.sh all OK.
- xcodebuild -project Vibeduck.xcodeproj -scheme Vibeduck -configuration Debug CODE_SIGNING_ALLOWED=NO: ** BUILD SUCCEEDED **
- Built app Info.plist: CFBundleIdentifier = com.magicelk235.viaduct; CFBundleDisplayName = Vibeduck
- Appex present: Vibeduck.app/Contents/PlugIns/VibeduckExtension.appex

## Remaining "Viaduct" hits (kept)

- Engine CLI and npm package: "Viaduct CLI" in SettingsView.swift:191, CLIUpdater.swift:11 (@magicelk235/viaduct), README engine credits and Viaduct-CLI links, appcast item text mentioning Viaduct-CLI.
- Swift type names and identifiers: ViaductApp, ViaductShortcuts, ViaductIntents.swift filename, ViaductApp.progressSnapshot, ViaductApp.bootstrap.
- Bundle IDs and URL scheme: com.magicelk235.viaduct(.Extension), viaduct:// URLs, CFBundleURLName, native-message IDs in background.js.
- Extension message types and internal helper names: viaduct-progress, viaduct-installed, installViaduct, removeViaduct.
- Application Support, Caches, and temp paths: CLIRunner.swift:23, ExtensionUpdater.swift:66, BrowserExtensionScanner.swift:58, ExtensionSettingsTransfer.swift:169, MigrationArchive.swift:90 ("Viaduct/..."), MigrationArchive.swift:46 (folder name inside the export zip).
- Export format names: viaduct-extensions.json manifest, viaduct-storage-seed.js. Kept so existing exports still import.
- Data dir: AdvancedConversionSettings.swift:35 (.viaduct/page-scripts). Fallback bundle-ID string at AdvancedConversionSettings.swift:175 is only used if the bundle ID is missing.
- Injected-runtime key prefix: ExtensionSettingsTransfer.swift:508 (/^__(c2s|viaduct)/) and the "Viaduct's runtime" comment at :505.
- Converter/engine comments: ExtensionSettingsTransfer.swift:257 ("Viaduct's converter"), SigningAccount comment (engine detectXcodeTeam), dmg/update-policy-selfcheck.swift:156.
- Repo URLs and names: SmithWinter/viaduct-opengui (SettingsView.swift:202, Updater.swift:5, README clone lines, appcast item URL).
- Old-app fallback: dmg/make-dmg.sh checks /Applications/Vibeduck.app then /Applications/Viaduct.app.
- Appcast item entries (<h2>Viaduct OpenGUI 1.4.0</h2>, Viaduct.dmg download URL): left unchanged per instructions.
- Icon/upstream credit and dmg comments referring to the "viaduct arch" motif (make-dmg-bg.swift:49, Theme.swift:196, Snappy.swift comment, background.js comments).
- Stale comments kept, not user-facing: ConversionHistory.swift, Snappy.swift, Updater.swift:44, App.swift:12-54 comments that refer to the engine, InstallProgressBridge.swift:15.

## "opengui" hits

- Repo URLs and names (SmithWinter/viaduct-opengui, viaduct-opengui/ clone directory): kept, the repository has not been renamed.
- Appcast item heading "Viaduct OpenGUI 1.4.0": kept (item entry).
- README "Formerly Viaduct OpenGUI." line: intentional.
- All other "Viaduct OpenGUI" app strings (window title, menu items, About card, Info.plist display name, extension display name, appcast channel title, comment in ConverterViewModel) were changed.

## Concerns

1. Icon files are modified in the working tree and were NOT touched by this task: AppIcon.icon/Assets/icon.png, Extension/Resources/icon.png, assets/icon.png, icon.png, assets/icon.svg, icon.svg. The PNG shrank from 355661 to 51208 bytes and the SVG was rewritten. These changes were not in the session-start git status, so they happened after the snapshot. Left as they are. Needs the user's review before commit.
2. "Add to Safari with Viaduct" phrase does not exist in the source. The closest hits were changed ("Viaduct adds an Add to Safari button" in UserModeView.swift and the Safari extension text).
3. Export names: the save dialog default name is now "Vibeduck extensions.zip", but the folder inside the archive and the manifest name stay "Viaduct extensions" and viaduct-extensions.json for import compatibility.
4. Vibeduck.xcodeproj is generated and untracked. Not gitignored, not added. Decide whether to track it, as Viaduct.xcodeproj was tracked before.
5. README tree line previously said ViaductExtension/ while the real folder is Extension/. It now says VibeduckExtension/ (pure rename, path still stale).
6. build.sh still only kills the running Vibeduck process. An old Viaduct.app in /Applications is not removed or killed.
7. Swift code comments and Vietnamese docs were updated only where they named this app.
8. Nothing was committed or pushed. Nothing was published. MARKETING_VERSION, appcast items, and the Sparkle key were not touched.

Status: DONE_WITH_CONCERNS
Summary: The app is renamed to Vibeduck across project.yml, UI strings, extension, scripts and docs, with engine, bundle and on-disk identifiers kept. The Debug build succeeds and the built app reports CFBundleIdentifier com.magicelk235.viaduct and CFBundleDisplayName Vibeduck.
Concerns/Blockers: Icon files are modified in the working tree and were not changed by this task; they need review before commit. Vibeduck.xcodeproj is untracked and needs a decision on whether to track it. Nothing was committed, pushed or published.
