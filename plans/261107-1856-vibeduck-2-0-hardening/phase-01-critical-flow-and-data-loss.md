---
phase: 01
title: Critical flow and data-loss fixes, plus a test target
priority: P0
status: implemented, pending controller review
effort: 0.5d
---

# Phase 01: Critical flow and data-loss fixes

## Context
The four findings re-checked against the source in the review session: a conversion stuck on Finishing (UX#1), reconvert deleting its archived source (H1), history deleting user files (H2), and Try Again clearing the input (UX#3). Also the reconvert guard and store id (M5).

## Requirements
1. **The visible window reaches Delivered.** `finishUserPhase` (`ConverterViewModel.swift:709-739`) sets `.finishing` and then schedules `completeFinishing()` once the stepper's final-step animation has run: the motion token duration, or 0 s under Reduce Motion. Remove the hidden-only special case at `App.swift:273-279`, so there is one scheduled call for both paths. The `guard phase == .finishing` already prevents a double completion. Also guard against stale runs with `runGeneration`.
2. **`archiveSource` never deletes its own source** (`ExtensionUpdater.swift:71-85`).
   - Resolve symlinks and standardize both paths.
   - If the source is already inside `archiveDir`, return it unchanged.
   - Otherwise copy into a temp item inside `archiveDir`, then `replaceItemAt(dest, withItemAt: temp)`, so a failed copy leaves the old slot intact.
3. **History deletes only files the app owns** (`ConversionHistory.swift:145`, `:159`). Add one helper, `ExtensionUpdater.discardArchivedSource(_ path:)`. It acts only when the resolved path has the prefix `archiveDir.path + "/"`, and it uses `trashItem` instead of `removeItem`. Both `pruneDeleted` and `remove` go through it.
4. **Reconvert** (`ConverterViewModel.swift:560-569`) returns early while `isBusy` or a batch is running. It carries the record's `storeId` (as `pendingStoreId`) and its `chromeId` into the new run, so auto-update keeps working.
5. **Try Again retries.** Add `retry()`, which keeps `options.inputPath`, `extInfo` and `appName` and resets only the phase, log and failure state, then calls `userConvert()`. Wire it to the failed card (`UserModeView.swift:276-281`). Cancel also keeps the selection (`UserModeView.swift:298`).
6. **Safe archive file names.** Add `Sources/Core/SafeName.swift` with `SafeName.fileName(_:) -> String`:
   - Strip `/`, `:`, NUL and other control characters, and leading dots.
   - Collapse runs of whitespace, and cap the name at 120 UTF-8 bytes.
   - Fall back to `"extension"` when nothing is left.

   `archiveSource` uses it. Phase 02 reuses it at the input boundary.
7. **Test target.**
   - Add `VibeduckTests` (`bundle.unit-test`, hosted by the app) to `project.yml`.
   - When `XCTestConfigurationFilePath` is in the environment, the app skips its startup side effects: the menu bar, migration, timers, engine install and the intro.
   - `archiveDir` becomes injectable (a static `var root` override used only by the tests).

## Files
- Modify: `Sources/ConverterViewModel.swift`, `Sources/ExtensionUpdater.swift`, `Sources/ConversionHistory.swift`, `Sources/UserModeView.swift`, `Sources/App.swift` (finishing path, startup guard), `project.yml`.
- Create: `Sources/Core/SafeName.swift`, `Tests/ArchiveLifecycleTests.swift`, `Tests/SafeNameTests.swift`.

## Tests
- Archiving a path that is already the slot returns the same path, and the file still exists.
- A failed copy (unreadable source) keeps the previous slot.
- `discardArchivedSource` on a path outside the archive, including `../` tricks and symlinks into home, leaves the file. On a path inside the archive, it moves the file to the Trash.
- `SafeName` handles traversal, empty, emoji and over-long input.

## Validation
- Build with zero warnings, and `xcodebuild test` passes.
- On the Dev build, a single conversion with the window visible reaches Delivered, plays the chime and opens the host app.
- Reconverting from history twice in a row keeps the archived file.
- Try Again after a forced failure (Xcode moved aside) reruns the same file.

## Risks and rollback
- Removing the hidden-only completion could change the timing of the store-page progress bar. Check it with a store install from Safari.
- Rollback: revert this phase's commit. No data migration is involved.
