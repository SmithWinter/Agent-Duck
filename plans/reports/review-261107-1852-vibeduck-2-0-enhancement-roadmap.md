# Vibeduck 2.0: review findings and enhancement roadmap

Date: 2026-11-07. Scope: the whole codebase plus the uncommitted 2.0.0 redesign. Read-only review.
Detail reports:
- Core: `code-reviewer-261107-1836-core-review-2-0.md`
- UI/UX: `ui-ux-designer-261107-1836-ux-review-2-0.md`

Build: Debug builds with zero compiler warnings. The repo has no tests.

## P0: fix before shipping 2.0 (blockers)

1. **A conversion gets stuck on "Finishing" whenever the window is visible.** The only caller of `completeFinishing()` was the deleted `ConvertAnimations.swift`. The only call left is `App.swift:278`, which runs only while the app is hidden. Re-checked against the source in this session.
2. **Converting an extension again deletes its archived source.** `ExtensionUpdater.archiveSource` removes the destination and then copies onto it, and on a reconvert the source and destination are the same file (`ExtensionUpdater.swift:81`, `ConverterViewModel.swift:396`). Re-checked against the source.
3. **History cleanup deletes the user's original files.** When archiving failed, a record keeps the original path, and `pruneDeleted` and `remove` delete that path for good (`ConversionHistory.swift:145`, `:159`). Fix: only delete paths inside the archive folder, and move them to the Trash. Re-checked against the source.
4. **The `vibeduck://install` and `vibeduck://remove` links run without confirmation or input validation** (`App.swift:204-239`). Re-checked against the source.
5. **A batch hangs on the signing question.** The alert belongs to the main window, which the batch sheet covers (`App.swift:123`, `:524`, `ConversionQueue.swift:179`).
6. **"Try Again" clears the picked file instead of retrying** (`UserModeView.swift:276`).
7. **Clicking Convert blocks the main thread** with synchronous xcrun, xcodebuild, mdfind, defaults and keychain calls (`ConverterViewModel.swift:320-339`).
8. **The CLI output pipe races and can drop the last lines**, which include the installed path and the failure reason (`CLIRunner.swift:399-418`).

## P1: quality for 2.0

- Cancel and Quit only stop node; xcodebuild and codesign keep running. Process supervision should use a process group.
- The success screen needs an "Open Safari Settings" button (the code already exists in `ConversionQueue.swift:263`).
- The Settings toggles have no accessibility label and can't be used from the keyboard (`Theme.swift:318-351`).
- Light-mode status colours fall below 4.5:1 contrast.
- ⌘Q doesn't quit. Either add the "Keep running in the menu bar" option from the design, or make ⌘Q quit.
- The path for users without an Apple ID needs guided steps, using Safari menu names in the user's language (Vietnamese Safari shows "Phát triển").
- The health chip in the main window should open the fix action.
- Dropping a file that isn't an extension or a Chrome Web Store link needs a clear error.
- The release script should refuse ad-hoc builds, and releases should move to Developer ID signing, notarization and the hardened runtime.
- Pin the engine: a built-in allowed version range, an atomic swap and a rollback, instead of installing npm "latest" at every launch.

## P2: architecture (2.x)

1. One process-supervision layer to replace the seven ad-hoc `Process` helpers.
2. A single owner for the CLI slot, shared by user runs, rebuilds, queries and engine swaps.
3. Split `ConverterViewModel` (about 900 lines) into a pipeline, an async Xcode check, an async signing service and a thin view model.
4. An archive and history store keyed by UUID, using JSON instead of UserDefaults with embedded icons.
5. One place that validates outside input: ids, app names, URL scheme requests and migration manifests.
6. Split `ExtensionSettingsTransfer` (about 900 lines).
7. A test target: pure functions, LevelDB and manifest parsers, archive and history using an injected root folder, and a fake CLI process.
8. Node 20 reached end of life; `fetch-node.sh` should verify a checksum.

## Feature ideas for 2.x (ranked by impact against effort)

1. Paste or drop a Chrome Web Store link or ID straight into the main window.
2. Show whether each extension is on in Safari, with a one-click "Turn on".
3. Turn Recent into a searchable library, with a Details action per extension.
4. Make extension updates visible, with an "Update all".
5. A guided walkthrough for users without an Apple ID.

## Decisions for the user

- Accept the two-column main window (760 pt), or go back to the single-column mockup (540 pt)?
- Should ⌘Q quit, or stay in the menu bar behind a toggle?
- Keep the 4.5 s Agent mode reveal, or shorten it to the 600 ms in the spec?
- Developer ID and notarization for public releases?
- Pin the engine version, or keep automatic "latest"?
