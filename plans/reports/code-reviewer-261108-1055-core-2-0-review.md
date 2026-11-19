# Code review: 2.0 hardening, non-UI core (`2d6fe87..HEAD`)

Date: 2026-11-08 (Asia/Saigon). Branch `feat/2-0-hardening`. Read-only review; nothing was built, run or modified.

## Outcome

One high-severity regression breaks batch conversion outright, and three medium findings can drop or hide history records or archived sources on the 1.6.3 upgrade path. The hardening itself (ProcessSupervisor, CLILease, SafeUnzip, SafeName, the URL token, the AppPaths split, the 1.x import, and the seed hook's path confinement) is careful. I found no path traversal or injection in the reviewed code.

## Findings (most severe first)

### 1. HIGH (CONFIRMED): batch queue marks every item "not started" because `userConvert()` is now asynchronous
- `Sources/Features/Shared/ConversionQueue.swift:249-263`, `Sources/ConverterViewModel.swift:392-420`
- At `2d6fe87`, `userConvert()` ran the Xcode and signing checks synchronously and reached `runCLI`, so `vm.isRunning` was true when it returned. Now it only sets `phase = .checking` and starts the `convertCheck` Task, so `isRunning` is still false when it returns. `ConversionQueue.convert` then reads `!vm.isRunning`, marks the item `.failed("not started")` and calls `runNext()`. The next item calls `resetUserFlow()`/`selectInput()` and `userConvert()`. That call returns at once because `convertCheck != nil`, so it is failed too, and the failures cascade. The first check then finishes and converts whichever input is selected *now* (the last item), using a seeded copy of the *first* item's settings. Its `userRunEnded` is ignored because `expectingEnd` is false.
- Scenario: import a migration export with 3 entries, or drop 3 files. All 3 rows show failed, one stray conversion runs, and its history record mixes inputs.
- Fix: have the queue treat `.checking` as started. For example, the queue returns when `vm.phase == .checking || vm.isRunning`, and the VM calls `userRunEnded?(false)` on every early exit from `beginConversion` (the Xcode gate and the signing park). A cleaner fix is a `userConvert() async -> Started` API. Add a queue test: there are no ConversionQueue tests today.

### 2. MEDIUM (CONFIRMED): the async "checking" window is not counted as busy anywhere
- `Sources/App.swift:217` (store install guard), `Sources/App.swift:51` (quit confirm), `Sources/ConverterViewModel.swift:336` (`isBusy`, which gates `reconvert` at :707 and Sparkle relaunch)
- During `.checking`, which covers the toolchain probe plus a LevelDB read and copy in `carryPendingSettings`, a second `vibeduck://install` or a history Reconvert passes these guards. It calls `resetUserFlow()`/`selectInput()` and changes `options` and `pendingStoreId` under the in-flight check. `beginConversion` then converts `carried.input` (the old extension) under the new app name and store id, and `recordConversion` writes a record that mixes the two.
- Fix: add `convertCheck != nil` (or `phase == .checking`) to `isBusy` and to the guards at App.swift:51/217. Alternatively, snapshot `options` and the pending ids when the check starts and pass them through to `beginConversion`.

### 3. MEDIUM (CONFIRMED): identity-based replace drops a sibling install's record (upgrade path)
- `Sources/ConversionHistory.swift:102-128`
- 1.x deduplicated by `appName`, so one Chrome id installed under two names ("Foo", "Foo 2") gave two records and two .apps. 2.0 replaces the *first* record with the same `identityKey` (storeId ?? chromeId). Reconverting "Foo 2", or reinstalling from the store page, removes the "Foo" record even though `Foo.app` stays installed. That app then disappears from the listing, auto-update and Remove. Its archive slot and icon are orphaned rather than trashed, because only `dropFirst(capacity)` cleans up.
- This conflicts with "history listing must show every previously converted extension".
- Fix: when several records share the identity, replace the one whose `resolvedAppName`/`installedPath` matches the new run. Replace by identity only when no record has the same app name.

### 4. MEDIUM (CONFIRMED): one unreadable record hides every 2.0-era record
- `Sources/Core/HistoryStore.swift:146-157`, `:270-278`
- `readFile()` decodes `[ConversionRecord]` strictly. One malformed record, or a `schemaVersion` from a newer build after a downgrade, moves the whole `history.json` aside. The code then falls back to the 1.x blob, or to an empty settled history when there is no blob, and writes a fresh file. Nothing is deleted, but the listing silently loses everything converted since the upgrade, and nothing ever merges the moved-aside file back. A later upgrade moves the newer file aside again.
- Fix: decode records lossily, the same way `LossyLegacyElement` does for the 1.x blob, and move aside only a file that fails as a whole. On an unsupported version, open read-only and refuse to write, instead of replacing the file. Surface the event to the user (a log line in the Settings history card), not only through NSLog.

### 5. MEDIUM (CONFIRMED): flat-slot migration can't recover once the write fails
- `Sources/ConversionHistory.swift:84-90`, `Sources/ExtensionUpdater.swift:171-186`
- `migrateFlatSlots` moves `sources/<name>.<ext>` to `sources/<uuid>/...` *before* `store.write` persists the new paths. If the write fails (only logged) or the app dies in between, the next launch sees a flat path whose file is gone, with `moved` empty, so it `continue`s. The record keeps a dangling path and the copy sits unreferenced in `sources/<uuid>/`. Reconvert and auto-update then report "file moved" for an extension whose source still exists.
- Fix: when the flat file is missing, look for `sources/<record.id>/<SafeName>.<ext>` and repoint to it (which makes the step idempotent). Or copy, persist, and only then delete the flat file.

### 6. MEDIUM (PLAUSIBLE): records can end up sharing one archive slot, so removing one trashes the other's source
- `Sources/ConversionHistory.swift:107-110` with `Sources/ExtensionUpdater.swift:91`
- `archiveSource` returns any path already inside the archive unchanged, even when it belongs to a *different* record's slot. On Reconvert of record B, if the identity resolves to another record A, or to no record (a pre-`chromeId` 1.x record whose archived folder has a manifest `key`, so `ExtensionIdentity.chromeId(forSource:)` now yields an id), the new or replacing record points into B's slot. When B survives, both records reference one slot, and `remove`/`pruneDeleted`/`LegacySeedScrub.delete` on either one trashes the other's source.
- Fix: in `archiveSource`, treat "inside the archive" as "inside *this* record's slot" (`archivedSlot(containing:) == slot`). Otherwise copy it into the record's own slot.

### 7. LOW (CONFIRMED): the first conversion after an engine install drops the version-gated flags
- `Sources/ConverterViewModel.swift:496-497`, `:797-813`
- `args` is built from `updater.installedVersion` *before* `runCLI`. When the engine is missing or older, `runCLI` installs it and re-enters with the same `args`. With `cliVersion == nil` (fresh install), `--background-launch`, `--debug`, `--panel-query` and `--page-script` are all left out. A first-launch store install therefore pops the host app over the card and silently ignores the advanced settings. The run is also recorded with `debug = false`.
- Fix: keep the `ConversionRequest`, not `args`, and call `arguments(cliVersion:)` after `ensureCLIInstalled()` succeeds.

### 8. LOW (CONFIRMED): an auto-update rebuild can't be cancelled, and quit doesn't confirm it
- `Sources/ExtensionUpdater.swift:295-312`, `Sources/App.swift:51`
- The rebuild never calls `lease.attach`, so `CLILease.cancel` can't stop it. `confirmQuitIfRunning` checks only `vm.isRunning || queue.isRunning`, so ⌘Q mid-rebuild quits without asking, and `terminateAll` kills node or xcodebuild partway through an install into ~/Applications.
- Fix: attach `runner.cancel` to the token, and include `extensionUpdater.isRunning` in the quit confirmation.

### 9. LOW (CONFIRMED): SafeUnzip runs on the main thread
- `Sources/ExtensionUpdater.swift:255` (`inspectSync` inside a `@MainActor` method), `Sources/ConverterViewModel.swift:534-543` (`ExtensionIdentity.chromeId(forSource:)` in `recordConversion`)
- Both paths run two `zipinfo` calls, `unzip` and a full tree walk through blocking `runSync` on the main actor, with timeouts of 30 s and 300 s. A large CRX freezes the UI.
- Fix: wrap these calls in `ToolchainProbe.measureOffMain`.

### 10. LOW (PLAUSIBLE): `killpg` after the child is reaped can signal a reused pgid
- `Sources/Core/ProcessSupervisor.swift:400-403`, `:471`
- After `waitpid` reaps the child, `stop()` (a timeout or cancel landing while inherited pipes are still open) and `finish()` with `abandonedPipes` call `killpg(pid, …)`. If the group has emptied and the pid has been reused as a new group leader, an unrelated group gets the signal. The window is small.
- Fix: skip `killpg` once `exitCode != nil` and both pipes have hit EOF. Or check `getpgid` before signalling.

### 11. LOW (PLAUSIBLE): the scrub or remove deletes a shared 1.x nested slot
- `Sources/Features/KeepSettings/LegacySeedScrub.swift:105-110`, `Sources/ExtensionUpdater.swift:118-126`
- 1.x archived to `archiveDir.appendingPathComponent(appName)`, so an app name containing "/" ("Foo/Bar") produced `sources/Foo/Bar.src`. `archivedSlot` returns the top level `sources/Foo`, which can hold other records' sources ("Foo/Baz"). `removeItem` (scrub) or `trashItem` (remove) takes all of them.
- Fix: for paths that `migrateFlatSlots` didn't move, use the deepest path that belongs only to this record.

### 12. LOW (CONFIRMED): `clear()` leaks archive slots and icons
- `Sources/ConversionHistory.swift:188-191`
- `clear()` empties the record list but doesn't call `discardArchivedSource` or `removeIcon`, so `sources/` and `icons/` keep data that no record references, including any seeded copies.

## Checked and found sound
- ProcessSupervisor: the arm is queued before the reaper, the three-way `DispatchGroup` completes only after exit and both EOFs, the EOF grace period handles grandchildren, and the CLOEXEC pipes and group kill are correct. `runSync` is never called on the supervisor queue.
- CLILease: FIFO hand-off; a deferred swap runs before waiters; a stale-token cancel or release is a no-op. `holdChanges` has one consumer (ConverterViewModel:185).
- CLIRunner `activeRun`: `setActive(run)` runs on main before the completion's `main.async`, so it can't be overwritten by a later clear.
- SafeUnzip: refuses `..` and absolute names, checks declared and measured size, and strips escaping symlinks. Stager `fileInside` plus the patcher's `readFile` gating confine writes to the extension root, and the fallback writes only to fixed names inside the root.
- `vibeduck://` handling: the id is validated, the name goes through `SafeName`, a token mismatch means the user confirms, and remove always confirms. The snapshot keys are allow-listed in the appex.
- AppPaths: Dev and production are separate for support, caches, the archive, the engine, seeds and migration. `LegacyMigration` skips the Dev build. I found no hard-coded `Vibeduck` data path left in scope.
- 1.x import: same Codable shape and date strategy as 1.6.3, lossy per element, merge by id, idempotent until settled, read-back verification, and the blob is kept.
- CLIUpdater: pinned sha512, atomic `RENAME_SWAP`, rollback when the `--version` check fails, and recovery of `cli.previous`.

## Unresolved questions
1. Is the irreversible deletion of 1.x seeded sources for non-store records (LegacySeedScrub) an accepted product decision? An alternative is to strip the seed hook and keep the source, which preserves rebuilds.
2. `pruneDeleted()` at launch drops 1.x records whose `.app` path is missing, for example an app on an unmounted volume or one moved by the user, and trashes their archives. 1.x had the same behaviour. Should the first 2.0 launch skip pruning, given the upgrade requirement that every past conversion stays listed?
3. Compile, typecheck and tests were not run, because this review was read-only. Run the suite before acting on the fixes above.
