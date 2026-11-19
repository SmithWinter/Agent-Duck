# Vibeduck 2.0 core review (non-UI)

Date: 2026-11-07 (Asia/Saigon). Read-only review of the working tree (uncommitted 2.0.0 redesign). No source file was modified.

## Scope

- Files read in full: Sources/CLIRunner.swift, ConverterViewModel.swift, ConvertOptions.swift, Features/KeepSettings/* (ExtensionSettingsTransfer, LevelDBReader, Snappy, SettingsCarryOver), SigningAccount.swift, Features/Resign/ExtensionResigner.swift, Updater.swift, CLIUpdater.swift, ExtensionUpdater.swift, ConversionHistory.swift, Features/Health/*Monitor.swift, Features/Migration/*, Features/Shared/ConversionQueue.swift, Features/ChromeImport/BrowserExtensionScanner.swift, InstallProgressBridge.swift, App.swift, Extension/SafariWebExtensionHandler.swift + manifest + entitlements, build.sh, scripts/release.sh, Resources/bin/fetch-node.sh, project.yml, Vibeduck.entitlements.
- Spot-checked call sites: UserModeView.swift (cancel, reconvert), AdvancedSettingsPage.swift (Update Now), OfficialVersionNotice.swift (store-install prompt), ExtensionInfo.swift / ExtensionIdentity.swift (unzip use).
- About 7,300 lines analysed. No plan file was given, so no plan was updated.
- Not verified: the viaduct CLI's own behaviour (signal handling, `--app-name` sanitisation, symlink handling). Claims that depend on it are marked PLAUSIBLE.

## Overall assessment

The low-level parsers are the strongest part of the codebase. LevelDBReader, Snappy and the seed-script JSON re-emitter bounds-check everything, and the JS escaping closes injection into the generated seed. The serious problems sit around them. File-lifecycle code deletes or overwrites paths it does not own. The `vibeduck://` entry point trusts whatever any web page sends. Process supervision loses output and leaves child processes behind. The conversion engine is downloaded unpinned from npm and runs with full user rights. Two of the findings below destroy user data under ordinary use (H1, H2). Both are small fixes.

There are zero tests, but the code already has several pure seams (listed at the end) that could be covered within a day.

---

## Findings (ranked)

### High

**H1. Reconverting an extension deletes its only archived source** (verified)
- Code: `ConverterViewModel.swift:560-568` (reconvert), `:396` (recordConversion → archiveSource), `ExtensionUpdater.swift:79-82`.
- How it happens: a record's `sourcePath` is the archive slot `…/Vibeduck/sources/<appName>.<ext>`. `reconvert` calls `resetUserFlow()`, which empties `appName`. `selectInput` then sets `appName` back to the file name, which is `<appName>`. After the conversion succeeds, `archiveSource(path, appName:)` computes `dest == path`, runs `removeItem(dest)` (deleting the source), and `copyItem` from the now-missing file fails, returning nil. `history.add` then stores the deleted path. From then on, Reconvert is disabled, migration export skips the record unless it has a storeId, and the durable copy is gone.
- Fix: in `archiveSource`, return early when the standardized source path equals `dest`, or is already inside `archiveDir`. Better still, key archive slots by record UUID (see A5). Copy to a temp file and then `replaceItemAt` so that a failed copy never deletes the old slot.

**H2. Removing or pruning history deletes files outside the app's archive** (verified)
- Code: `ConversionHistory.swift:145` (`pruneDeleted`) and `:159` (`remove`) call `removeItem(atPath: rec.sourcePath)` without checking where the path is.
- How it happens: `sourcePath` falls back to the user's original input whenever archiving fails (`ConverterViewModel.swift:401`, `archived ?? options.inputPath`). It also does so for records written before archiving existed. `MigrationArchive.swift:139-140` acknowledges that this case occurs. Example: a user converts `~/Code/my-ext` while the archive copy fails (an unreadable file in the folder, or a full disk). Later they delete the .app in Finder. On the next launch, `pruneDeleted` permanently deletes `~/Code/my-ext`, bypassing the Trash.
- Fix: delete only when the resolved path is inside `ExtensionUpdater.archiveDir` (check the standardized prefix after resolving symlinks). Use `trashItem` rather than `removeItem`.

**H3. `vibeduck://` install and remove run for any caller, with no confirmation and no validation** (verified)
- Code: `App.swift:204-239`, `:227` (`NSApp.hide`), `ExtensionUpdater.swift:28,40`.
- How it happens: any web page or local app can open `vibeduck://install?id=X&name=Y`. The browser shows a one-time "open Vibeduck?" prompt, and that is the only gate. The app then hides itself and downloads, converts and installs any Chrome Web Store id without asking. If a team is signed in, or the ad-hoc warning was silenced, nothing else appears. Safari still needs the user to enable the extension, which limits the damage. `vibeduck://remove?id=X` deletes the matching installed app, its archived source and its record, also without asking. Neither `id` nor `name` is validated. `id` is interpolated raw into the Google query string and into the cache path `Caches/<id>.crx`. `name` becomes `--app-name` and the archive file name (see M1).
- Fix: validate `id` against `^[a-p]{32}$`. Sanitize `name` with the same rules as `folderName`. Require in-app confirmation for `remove` always. For `install`, require it unless the request carries a nonce the app gave the bundled extension over the progress bridge.

**H4. CLI output handling races and drops the last lines of a run** (race verified; how often lines are lost is PLAUSIBLE)
- Code: `CLIRunner.swift:399-418`.
- How it happens: `buffer` is mutated in `readabilityHandler` (a FileHandle queue) and read in `terminationHandler` (a different queue) with no synchronization. `terminationHandler` also clears the readability handler as soon as the process exits, so bytes still in the pipe are never read. The lost lines are exactly the ones that matter: `Installed → /path` and the final `✗ reason`. The visible effects are an `installedAppPath` of nil (no history path, no ad-hoc inspection, nothing to open after finishing) or the generic failure text instead of the CLI's reason.
- Fix: serialize everything on one private queue. Read until EOF (`availableData.isEmpty`) and call `onExit` only once both EOF and termination have happened (a DispatchGroup). Add a short EOF timeout after exit in case a grandchild keeps the pipe open.

**H5. Cancel and quit only SIGTERM node, and Cancel can kill someone else's run** (child survival PLAUSIBLE; the cancel interaction is verified)
- Code: `CLIRunner.swift:468-470`, `App.swift:50`, `ConverterViewModel.swift:628-641, 767-772`.
- How it happens: `Process.terminate()` signals only the node pid. Unless viaduct forwards SIGTERM, `xcodebuild` and `codesign` keep running as orphans. They can finish installing an app the user cancelled, and they can collide with the next run's DerivedData or output. There is a second, verified problem. While a user conversion waits for a background store rebuild (`runner.isRunning`), pressing Cancel calls `runner.cancel()`. That kills the background rebuild, which then reports itself failed and posts the "Couldn't update" notification. `runOnce` processes are not tracked at all at quit.
- Fix: launch node in its own process group (posix_spawn with `POSIX_SPAWN_SETPGROUP`). On cancel, send `kill(-pgid, SIGTERM)` and escalate to SIGKILL after a grace period. Have `cancel()` act only on a process the caller owns (pass a run token).

**H6. The conversion engine is unpinned npm "latest", auto-installed at launch and run with full user rights** (verified by design)
- Code: `CLIUpdater.swift:59-145`, `ConverterViewModel.swift:177-181, 779-797`.
- Supply chain: whoever can publish `@magicelk235/viaduct` gets code execution on every Vibeduck install at its next launch. The integrity hash comes from the same registry document, so it guards only against a swapped tarball. The app has no sandbox and no hardened runtime.
- Compatibility: there is no upper version bound. A viaduct 2.x that renames a flag or the `Installed →` / `✗` markers would silently break every conversion, and there is no rollback.
- Swap safety: the swap is `removeItem(target)` followed by `moveItem(staging)` (`:141-142`). A crash between the two leaves no engine at all. The fixed `cli.new` staging directory (`:129-133`) is shared by concurrent updates. "Update Now" is disabled only on `vm.isRunning` (`AdvancedSettingsPage.swift:70`), and `applyUpdate` (`ConverterViewModel.swift:800`) does not check `isBusy`. That means a background rebuild or `runOnce` can have the engine swapped out from under it.
- Fix: compile an allowed range into the app (for example `>=1.18 <2`). Verify a signed engine manifest, ideally EdDSA with the Sparkle key, published next to the appcast. Keep the last-known-good copy. Swap with an atomic rename (`replaceItemAt`), and do it only while holding the CLI lease (A1/A3).

**H7. Convert blocks the main thread for seconds, and store-page polls time out** (verified)
- Code: `ConverterViewModel.swift:320` (`CLIRunner.xcodeStatus()`), `:333` (`SigningAccount.availableTeams()`), `:339`, `:524`, `:532`.
- How it happens: each Convert click synchronously runs `xcrun --find` (which includes a license check), `xcodebuild -checkFirstLaunchStatus`, often `mdfind` and LaunchServices queries, four `defaults` processes, a keychain scan and a provisioning-profile read, all on the MainActor. The comment at `:119-121` itself says this is too costly for the UI. During the beachball, `InstallProgressBridge` cannot answer, so the appex's 2-second timeout (`SafariWebExtensionHandler.swift`) reports "unreachable" on the store page.
- Fix: make the gate `async`. Run the probes in a detached task while showing a "checking" phase, and cache the results with focus-regain invalidation.

**H8. Releases can silently ship ad-hoc and are never notarized** (verified)
- Code: `scripts/release.sh:172-178` (only warns, then signs with `-`), `:184-189` (`--timestamp=none`, no `--options runtime`), `project.yml:107,164` (`ENABLE_HARDENED_RUNTIME: false`).
- How it happens: if a real (non-dry-run) release is cut on a machine without the Apple Development certificate, it publishes an ad-hoc build. Sparkle accepts it because the EdDSA signature is valid. An ad-hoc designated requirement is a cdhash, so every user's TCC grants reset on update: Full Disk Access (which settings carry-over needs, see `SettingsCarryOver.swift:13-15`), App Data access and the login item. Separately, a DMG signed with Apple Development is blocked by Gatekeeper on first download.
- Fix: `die` on a missing identity unless `--dry-run`. For 2.0, move to Developer ID with hardened runtime and notarization. That means signing `Resources/bin/node` separately with the JIT entitlements node needs.

### Medium

**M1. App names are used unsanitized as file paths, and two extensions with the same name collide** (verified for the archive; PLAUSIBLE for the CLI)
- Code: `ExtensionUpdater.swift:79-82`, `ConversionHistory.swift:77`.
- `appName` comes from the URL `name=` parameter (`App.swift:322-324`), the migration manifest (`MigrationArchive.swift:127`), queue items (`ConversionQueue.swift:170`) or the manifest name. The archive slot is `archiveDir/<appName>.<ext>`, preceded by `removeItem`. A name like `../../../../Desktop/Report` overwrites or deletes `~/Desktop/Report.crx`. The same string reaches `--app-name`; whether viaduct confines it is PLAUSIBLE.
- Two different extensions with the same display name share one record (`add` deduplicates by appName) and one archive slot. The first extension's record and source are silently replaced, so it loses health monitoring and auto-update.
- Fix: sanitize app names at the boundary. Key records and archive slots by UUID or chromeId.

**M2. Migration import trusts the manifest it is given** (verified)
- Code: `MigrationArchive.swift:126` (`root.appendingPathComponent(entry.source)` accepts `../`), `:127-131` (`appName` and `storeId` are not validated before `downloadCRX`).
- A crafted export can point a queue item at any path on the Mac and feed traversal names into M1.
- Fix: confine `source` to `root` (prefix check after resolving symlinks), validate the id format, and sanitize names.

**M3. Carried-over Chrome settings, including tokens, persist in plaintext** (verified)
- Code: `ExtensionSettingsTransfer.swift:166-197` stages the seed under `Caches/Vibeduck/seeded/<name>`. That folder becomes `inputPath`, so `archiveSource` (`ConverterViewModel.swift:396`) copies the seed, holding every `chrome.storage` value, into `Application Support/Vibeduck/sources`. `MigrationArchive.export:61` then zips it unencrypted.
- The seeded folder is never cleaned up, and `dataLiteral` (`:679`) has no size cap. An extension with tens of megabytes of `storage.local` gets inlined into its service worker.
- Fix: archive the unseeded source and keep the snapshot out of the archive, or re-read it at rebuild time. Delete the seeded folder after the run. Cap the snapshot size (for example 5 MB) and tell the user when settings are skipped.

**M4. The progress bridge broadcasts paths and tool output on an unauthenticated bus, contrary to its own rule** (verified)
- Code: `App.swift:268-271` puts `vm.failureSummary` in the snapshot. That text can include `Input path does not exist: /Users/…` (`ConvertOptions.swift:58`), `…It was at <sourcePath>` (`ConverterViewModel.swift:562`), raw `Xcode said:` output (`:507`) and CLI `✗` lines.
- `InstallProgressBridge.swift:12-16` requires that nothing in the snapshot contains paths.
- Fix: send a failure code plus a fixed localized message on the bus, and keep details inside the app.

**M5. Reconvert has no busy guard and drops the store id** (verified)
- Code: `ConverterViewModel.swift:560-569`. During a running conversion, `resetUserFlow` and `selectInput` overwrite `options`, so the in-flight run records the wrong name and source.
- Reconvert also never sets `pendingStoreId`. The new record then replaces the old one by appName with `storeId == nil`, and auto-update silently stops for that extension (`:406`, `ConversionHistory.swift:77`).
- Fix: guard on `isRunning`, and carry `storeId` and `chromeId` from the record.

**M6. The auto-update rebuild differs from a user conversion, and deferred engine updates can wait a long time** (verified)
- Code: `ExtensionUpdater.swift:146-167`. The rebuild drops `AdvancedConversionSettings`, `--background-launch`, settings carry-over and the CLI's reported install path; `markUpdated` reuses the stale `rec.installedPath` (`:133-135`).
- `updatePendingAfterRun` is drained only after a user run (`ConverterViewModel.swift:675`). An engine update deferred because a background rebuild was busy (`:791-793`) therefore waits for the next user conversion or launch.
- Fix: build the arguments through one shared `ConversionRequest` builder, and drain pending updates whenever the CLI lease is released.

**M7. History lives in UserDefaults with up to 200 embedded PNGs** (verified)
- Code: `ConversionHistory.swift:59-60, 79, 214-217`.
- The history can reach several megabytes in cfprefsd, it is decoded synchronously at launch, and there is no schema version. `save()` swallows encode failures.
- Fix: store it as a JSON file in Application Support with a schema version, keep icons as files, and write atomically.

**M8. Build supply chain: node is not checksummed and its version is past end of life** (verified)
- Code: `Resources/bin/fetch-node.sh:19, 39`. `curl` with no SHASUMS256 or GPG check. v20.18.1 belongs to the Node 20 line, whose end of life was April 2026.
- Fix: verify against SHASUMS256.txt (signature checked) and move to the current LTS.

**M9. Untrusted archives keep their symlinks** (PLAUSIBLE)
- Code: `ExtensionSettingsTransfer.swift:223-236`. `unzip -o` restores symlink entries from a .crx or .zip. The seed writes are safe (`fileInside` plus atomic rename), but the staged folder passed to viaduct can contain `x -> ~/.ssh/id_rsa`. If the converter dereferences links when copying resources, the target file ends up inside the built extension. There are also no size or entry-count limits (zip bomb).
- Fix: after unpacking, reject or strip symlinks that point outside the root, and cap the total uncompressed size.

### Low

- **L1.** Pipe helpers can deadlock. `CLIRunner.runCapturing` (`CLIRunner.swift:336-347`) waits before draining. `runCapturing`, `whichViaShell` and `SigningAccount.shellOutput` (`SigningAccount.swift:449`) never drain stderr. `ExtensionResigner.run` reads stdout to EOF before stderr (`:279-280`), so a child that fills stderr first hangs, despite the comment saying otherwise. Outputs are small today. Fix this in the shared runner (A1).
- **L2.** `whichViaShell` runs `zsh -lc` with no timeout (`CLIRunner.swift:349-362`), so a slow dotfile hangs node resolution. It only matters when the bundled node is missing.
- **L3.** `semverLess` drops prerelease tags (`CLIUpdater.swift:165-178`), so an installed `x.y.z-beta` is never moved to `x.y.z`. The `--background-launch` gate is hardcoded at `ConverterViewModel.swift:368` instead of living in `CLIRunner.Feature`.
- **L4.** `appendLog` publishes once per line and does an O(n) `removeFirst` once the log reaches 5,000 lines (`ConverterViewModel.swift:293-298`). That causes SwiftUI churn on noisy xcodebuild output. Batch the appends, or use a ring buffer.
- **L5.** Re-signing with a different team may leave `embedded.provisionprofile` or team-prefixed app-group entitlements mismatched (`ExtensionResigner.swift:106-118`). PLAUSIBLE: it depends on what the CLI embeds.
- **L6.** `build.sh` overwrites `/Applications/Vibeduck.app` with a Release build that uses the production bundle id, and kills the running app. It also hardcodes "v2.0.0" in its messages (`build.sh:17, 60-71`). Read the version from project.yml, and consider installing the Dev configuration instead.
- **L7.** Sparkle versioning: `CFBundleVersion == MARKETING_VERSION` has been consistent since project.yml was first written (checked in history), so update ordering is correct. The costs are that a rebuild cannot ship under the same version, and `write_appcast` replaces the existing item for that version (`release.sh:284-302`), so users already on it never receive the rebuild. `KEY_FILE` permissions are not checked (`:128`). Note that the key is read via stdin and never printed, which is correct.
- **L8.** Any local process can post `aliveNote` or fake `stateNote` replies. This is cosmetic only, and the code already documents it.
- **L9.** The project uses Swift 5 language mode with no strict-concurrency checking (`project.yml:15`), which is why H4-class races compile silently.

---

## Positive observations

- `LevelDBReader` and `Snappy` are defensive and correct as far as I could check. Every length is bounds-checked, CRCs are verified, the MANIFEST-or-all fallback is sound, and the copy order in `copyStore` handles concurrent compaction.
- The seed generator's `jsString`/`jsLiteral` re-validates strict JSON and escapes every ASCII non-alphanumeric character. That closes both script injection and the converter's text-pattern rewrites.
- `fileInside` confines manifest-named paths and refuses symlinks, and all writes use atomic rename.
- All tool invocations pass argv arrays rather than shell strings. The only shell use, `runAdmin`, single-quotes the path and escapes it for AppleScript.
- `SigningAccount.merge/pick` and `CertificateExpiryMonitor.status` were already written as pure functions for testing.
- `runGeneration` guards stale CLI callbacks, and `ConversionQueue.batchID` guards stale prepare tasks.
- The release script is careful: preflight gates, verification before any feed points at the DMG, and appcast rollback on failure.

## Highest-value test seams (no tests exist today)

1. **Pure, test today** (make the `private` ones `internal`): `SigningAccount.teams(inTeamDump:)`, `merge`, `pick`, `account(profileSpan:)`; `CLIUpdater.semverLess`, `verifyIntegrity`; `ConverterViewModel.errorReason`, `xcodeMessage`; `ConvertPhase.detect`; `CompatibilityCheck.refusal(inLog:)`; `ConvertOptions.conversionArgs` (version gating); `CertificateExpiryMonitor.status(expires:now:)`; `BrowserExtensionScanner.versionKey`, `isEnabled`.
2. **Settings transfer**: `jsLiteral`/`jsString` (property test: the output evaluates back to the same JSON in JavaScriptCore), `stripJSONComments`, `directivePrologueEnd`, `insertingSeedTag`, and `hookSeed` against fixture extensions (MV2 scripts, MV2 page, MV3 classic, MV3 module, MV3 with importScripts).
3. **Parsers with fixtures and fuzzing**: `LevelDBReader.entries` on captured Chrome stores (log only, table only, mid-compaction copy), and `Snappy.decompress` under a fuzz loop that asserts it throws and never traps.
4. **File lifecycle (would have caught H1, H2, M1)**: inject the roots (`archiveDir`, `cliDir`, Caches) through a `Paths` struct, and inject `UserDefaults(suiteName:)` into `ConversionHistory`. Then test reconvert-from-archive, prune with an outside path, same-name collisions and migration round-trips.
5. **Process seam (H4, H5)**: put a `ProcessRunning` protocol behind `CLIRunner` and drive it with a fake CLI script that prints N lines and exits immediately, or ignores SIGTERM and spawns a child. Assert that every line arrives and no child survives cancel.

## Architectural enhancements for 2.0 (ranked, max 8)

1. **One process-supervision actor** to replace the seven ad-hoc `Process` helpers. It would provide process groups, joined EOF and exit, timeouts, cancellation tokens and AsyncStream output. This fixes H4, H5 and L1 in one place.
2. **A CLI lease and update coordinator.** A single owner of the engine slot (an async mutex) used by user runs, rebuilds, `runOnce` and engine swaps. It replaces the `isRunning` polling loops and the scattered `isBusy` checks (H6 swap safety, M6, H5's cancel cross-talk).
3. **A pinned, signed engine channel**: allowed range compiled in, a manifest signed with the EdDSA key, atomic rename swap and last-known-good rollback (H6).
4. **Split ConverterViewModel (~900 lines)** into a `ConversionPipeline` (a state machine that emits events), an async `ToolchainProbe` (Xcode status, cached), a cached async `SigningService`, and a thin `@MainActor` view model. This removes H7 and makes the pipeline testable without SwiftUI.
5. **A SourceArchive and HistoryStore with clear ownership**: slots keyed by UUID, confinement checks, trash rather than delete, and history as a versioned JSON file with icons as files (H1, H2, M1, M7).
6. **An input-boundary module**: types for `ChromeExtensionID` and `SafeAppName`, plus validators for URL-scheme requests (with confirmation or nonce) and migration manifests (H3, M1, M2).
7. **Split ExtensionSettingsTransfer (~900 lines)** into `StoreSnapshotReader` (LevelDB), `SeedScriptBuilder` (pure), `BackgroundHookPatcher` (pure on bytes) and `Stager` (file system, symlink and size checks), with snapshot privacy handling (M3, M9).
8. **Distribution and quality gates**: Developer ID with hardened runtime and notarization, a release script that fails on ad-hoc signing, node checksum verification and an LTS bump (H8, M8). Add a unit-test target in project.yml, run `xcodebuild test` in CI, and turn on strict concurrency (targeted, then complete) (L9).

## Unresolved questions

1. Does viaduct forward SIGTERM to its xcodebuild and codesign children, and does it sanitize `--app-name` (path separators, `..`)? This decides how severe H5 and M1's CLI half are.
2. Does viaduct dereference symlinks when it copies extension resources into the Xcode project (M9)?
3. Is Apple Development signing for public releases a deliberate decision, or would Developer ID and notarization be accepted for 2.0? H8's fix depends on this.
4. Should settings carry-over persist the snapshot so a later rebuild keeps the settings, or is re-reading Chrome at rebuild time acceptable (M3)?
