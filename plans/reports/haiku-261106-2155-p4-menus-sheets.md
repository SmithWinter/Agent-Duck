# P4 report: menu bar, sheets, Dev isolation (Vibeduck 2.0.0)

Date: 2026-11-06 (Asia/Saigon). Nothing committed. The app was built, not launched.

## Done

- **Menu bar dropdown** (`Sources/App.swift`, `StatusMenu`) follows `menubar-*` mockups in both modes. Order: uppercase status header, health item (only when issues exist), Open, Convert (⌘O), Import (⇧⌘I), Converted Extensions submenu (last 8, "…and N more", update-failed prefix), Settings (⌘,), Welcome Tour / Mission Briefing, Check for Updates, Quit (⌘Q). All text goes through `ModeCopy` (view body) or `T()`.
- **Menu-bar icon** is built only by `MenuBarMark.image(mode:needsAttention:)` in `Sources/Features/Shared/MenuBarMark.swift`. The red attention dot is part of that image. `VibeduckApp.menubarIcon` now forwards to it, because `Sources/Features/Health/HealthBanner.swift` (not mine) still references it.
- **Icon states** (`MenuBarLabel` in App.swift): working = opacity breathing every 0.6 s, driven by a `TimelineView` that runs only while `vm.isRunning` and not under Reduce Motion; update available = teal dot (new `Updater.updateAvailable`, set from Sparkle's `didFindValidUpdate`, cleared by `updaterDidNotFindUpdate`); needs attention = red dot.
- **Import sheet** (`Sources/Features/ChromeImport/ChromeImportView.swift`) rebuilt to the mockup: title and subtitle, list card with checkbox, glyph, name, "Browser • version", reason line, "Settings found" badge, Safari-version link, Cancel and "Convert Selected (N)". Selection defaults, blocked-browser notice, and the hand-off to `ConversionQueue` are unchanged.
- **Batch queue sheet** (`Sources/Features/Shared/ConversionQueueView.swift`) rebuilt: "Converting Batch (n of N)", progress bar, rows with active-row highlight, Cancel Batch, and Close / Open Safari Settings when finished. Motion: row fade and slide, status crossfade, a symbol bounce on done and a turning gear while busy (macOS 14+; macOS 13 falls back to a spring pop and a spinner).
- **Official-version prompt** (`Sources/Features/SafariAlternatives/OfficialVersionNotice.swift`) is now a sheet (`OfficialVersionSheet`) on the main window instead of an alert. "Convert Chrome Version Anyway" converts; the store button opens the listing and does not convert. The App Store subtitle is "Mac App Store"; other hosts show the host name. I did not use the mockup's "Mac App Store Verified" because nothing in the code verifies that claim.
- **Store first-run prompt**: new `Sources/Features/StoreButton/StoreButtonPromptSheet.swift` matches the mockup (icon, headline, body, three steps, Got It / Open Safari Settings). **It is not yet shown anywhere**; see Concerns.
- **Copy**: `Resources/Localization/copy/copy-sheets.json` (new, my file) has 51 keys with 4 variants each. `python3 -I scripts/gen-copy.py` passes; all four tables now hold 322 keys. A scan found every key used by my files in the generated tables. Existing `copy.json` keys were reused where they fit.
- **Dev isolation (a), Swift**: `InstallProgressBridge` request/state names and `StoreButton.aliveNote` are derived from `Bundle.main.bundleIdentifier`. The appex (`Extension/SafariWebExtensionHandler.swift`) derives the same prefix from its own id minus `.Extension`. Release names are byte-identical (`com.smithwinter.vibeduck.progress.request` and so on); Dev names carry `.dev`.
- **Dev isolation (b), Updater**: bundle id ending in `.dev` → `SPUStandardUpdaterController(startingUpdater: false)`, so no automatic checks run. `checkForUpdates()` in a Dev build shows an NSAlert: "Updates are off in Vibeduck Dev". Release behaviour is unchanged.
- **Other copy moved off `String(localized:)`**: ConversionQueue's reason strings and the signing alerts and instructions in App.swift.

## Verification

- `verify-p4.sh` (Debug, `dd-p4`): `** BUILD SUCCEEDED **`, id `com.smithwinter.vibeduck`.
- `verify-p4dev.sh` (`-configuration Dev`, `dd-p4dev`): `** BUILD SUCCEEDED **`, id `com.smithwinter.vibeduck.dev`, name "Vibeduck Dev", appex `com.smithwinter.vibeduck.dev.Extension`.
- Warnings: a forced recompile of all owned files (touched, then rebuilt with the full log) gave zero warnings from them. The only warnings in the log are in `Sources/ExtensionUpdater.swift` (`UNUserNotificationCenter` Sendable), which is not mine. The Dev build's log was not inspected separately; it compiles the same sources.
- Build history: the first attempts failed on errors in files owned by other agents (SettingsView, SettingsWindowController, then SetupView). They cleared on retry, and the final builds were clean.
- The app was not launched, so the menus, sheets and animations have not been seen on screen against the mockups.

## Concerns

1. **Store first-run prompt is not wired.** The live prompt is `StoreButtonPrompt` in `Sources/UserModeView.swift`, owned by the main-window agent. To switch it, replace `StoreButtonPrompt { ... }` with `StoreButtonPromptSheet { ... }` (same single `dismiss` closure) and delete the old struct there. Until then the mockup prompt does not appear.
2. **Dev Safari extension JS still uses the release id.** `Extension/Resources/background.js` sends native messages to `com.smithwinter.vibeduck.Extension` (three call sites). JS cannot read the bundle id at runtime, and the file is outside my ownership to stamp, so I left it unchanged to keep release identical. Suggested fix in `project.yml` (owned elsewhere), in the `VibeduckExtension` `postBuildScripts`, next to the existing manifest stamp:
   ```sh
   /usr/bin/sed -i '' "s/com.smithwinter.vibeduck.Extension/$PRODUCT_BUNDLE_IDENTIFIER/g" "$BUILT_PRODUCTS_DIR/$CONTENTS_FOLDER_PATH/Resources/background.js"
   ```
   This leaves the release string identical and gives Dev its own `.dev.Extension`. It is unverified whether Safari routes by that argument at all. Safari may ignore it, which would make this unnecessary.
3. **Store-page progress strings stay `String(localized:)`** (App.swift `baseSnapshot`). They are payload read by the Safari extension and shown on the Chrome Web Store page, so I did not move them into copy.
4. **`MenuBarBadge`** in `Sources/Features/Health/HealthBanner.swift` is now unused by App.swift. Its owner can delete it.
5. **Uninstall confirmation** (`uninstall.confirm.*`) is in the plan's P4 table but not in this brief, so it is not built.
6. **Layout nits**: the official-version and store-prompt sheets use the P0 button styles at natural width. The mockup's full-width buttons are not reproduced, because a `ButtonStyle` background sits on the label, not the frame.
7. **`xcodegen generate` ran during verification**, so `Vibeduck.xcodeproj` was regenerated from the current `project.yml`. Other agents' edits to the project file are unaffected.

## Files

Changed (mine): `Sources/App.swift`, `Sources/Features/ChromeImport/ChromeImportView.swift`, `Sources/Features/Shared/ConversionQueue.swift`, `Sources/Features/Shared/ConversionQueueView.swift`, `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift`, `Sources/StoreButton.swift`, `Sources/InstallProgressBridge.swift`, `Sources/Updater.swift`, `Extension/SafariWebExtensionHandler.swift`, `Resources/Localization/copy/copy-sheets.json`.

New (mine): `Sources/Features/Shared/MenuBarMark.swift`, `Sources/Features/Shared/ModeCopy.swift`, `Sources/Features/Shared/ExtensionGlyph.swift`, `Sources/Features/StoreButton/StoreButtonPromptSheet.swift`.

Regenerated (shared, by `gen-copy.py`): `Resources/Localization/{en,vi}.lproj/Copy.strings` and `CopyAgent.strings`.

Scratchpad: `/private/tmp/claude-501/-Users-merlindumbledore-Projects-viaduct-opengui/3914e373-bc00-47b4-b181-b5a7e9a45430/scratchpad/verify-p4.sh`, `.../verify-p4dev.sh`, `.../p4-dev.log`.

Status: DONE_WITH_CONCERNS
Summary: The menu bar, import sheet, batch queue, official-version sheet and store-prompt sheet are rebuilt to the mockups in both modes, with copy, motion and the Dev-build isolation for the app, Updater and appex. Debug and Dev both build, with zero warnings in my files.
Concerns/Blockers: The store first-run prompt is not wired until UserModeView switches to `StoreButtonPromptSheet`, and the Dev Safari extension JS still sends to the release id, which needs a project.yml build stamp that I could not make. The app has not been launched, so nothing is verified visually.
