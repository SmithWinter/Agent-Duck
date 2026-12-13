# Pre-publish deep review 3.0.1 — executor

Date: 2026-11-26. Executor: deepseek-v4-1-flash-1017 (provider `acpRegistry_mistral_vibe`), spawned from the PM thread.
Scope: full `git diff v3.0.0..HEAD` (one squashed release commit `9269be6`, 97 files, +1822/−1045) plus the surrounding files each hunk touches. Budget: hunt bugs no existing test counts, fix with a regression test, keep the gate green.
Nothing pushed, no tag, no remote touched, `scripts/release.sh` not run. Local commits only.

## Method

Read `AGENTS.md`, this file's predecessor `plans/reports/audit-3-0-1-engine-gui-20261126.md`, `docs/architecture/overview.md`, `scripts/test.sh`, then the diff by area: `Core/` (HistoryStore, ProcessSupervisor), `Conversion/` (ConversionPipeline), `Design/` (Components, Tokens), `Features/` (Shared recovery, BatchConvert, Health, Resign, Advanced, Intro, ExtensionDetail, Main), root views (`App.swift`, `SettingsView`, `UserModeView`, `Theme.swift`), both localization pipelines, `project.yml`, `scripts/`. For each hunk I asked what the change makes reachable that no test exercises, not whether the change does what its comment says.

## Findings — fixed

### F1 (medium) A recovered host with no bundle id was adopted into the history

`ExtensionRecovery.read(appAt:)` replaced the prefix guard with `!ExtensionOrigin.isNative(bundleID:)`. That predicate answers **false** for an empty id — deliberately, so a failed read never makes this app's own bundle into one it refuses to re-sign (`ExtensionRecovery.swift:28-42`). Reusing it as the negative of "converted" therefore inverted the contract of `read(appAt:)`: a host whose `Info.plist` has no `CFBundleIdentifier` but does carry a `com.apple.Safari.web-extension` appex passed the guard and was returned as a `Found` with an empty bundle id. The old guard (`convertedBundleIDPrefixes.contains(where: bundleID.hasPrefix)`) rejected it.

Consequence: `ExtensionRecovery.scan`/`adopt` writes a history record with no id, which no later scan can match to its app (matching is by bundle id, `ExtensionRecovery.swift:66-70`), so the same app would be adopted again under a new record on every recovery.

Fix: require the id — `guard !bundleID.isEmpty, !ExtensionOrigin.isNative(bundleID:)` (`ExtensionRecovery.swift:137`), with the reason in a comment. `ExtensionOrigin.of(appAt:)` already required it, so `read` now agrees with the classifier instead of disagreeing with it. Regression test `testIgnoresAHostWithNoBundleID` builds a host app then rewrites its `Info.plist` without the key.

### F2 (medium) The capture cap silently truncated the buffers SafeUnzip parses

`ProcessRun.appendCapped` (`Sources/Core/ProcessSupervisor.swift:471-484`, added by the E5 memory fix) keeps the head and tail of each captured stream past 512 KiB. The same buffers are the *data* a few callers parse, and the important one is the archive pre-check: `SafeUnzip.checkListing` reads the entry list out of `zipinfo -1` (`Sources/Core/SafeUnzip.swift:82-94`).

Past the cap, the count check and the path-shape check (`isUnsafeEntryName`) only see the entries the cap kept. A `zipinfo -1` listing of ~13 000 entries with ordinary 40-byte names already exceeds 512 KiB, so an archive with more than `Limits.standard.maxEntries` (20 000) files reports a count under the limit, and an entry whose path leaves the folder can sit in the dropped middle. The extraction itself stays bounded (the on-disk watchdog, `removeEscapingSymlinks`, `checkExtractedSize`), but the documented "refused outright before anything is written" layer had quietly stopped covering the whole archive. A real Chrome extension with many bundled files reaches the cap; nothing in the suite noticed.

Fix, in the shape the file already uses for testable checks:
- `ProcessResult` carries `truncated` (`ProcessSupervisor.swift:31-36`), set by `appendCapped` when it drops bytes, documented as "for reading, not for parsing".
- `SafeUnzip.ToolResult` forwards it, and the listing checks moved into the pure `SafeUnzip.listingFailure(entries:truncated:limits:)` (`SafeUnzip.swift:99-109`), which refuses a cut list with the new `Failure.listingTooLong` — "The archive's file list is too long to check, so it wasn't unpacked." Vietnamese added to `vi.lproj/Localizable.strings`.
- Bytes the cap drops are still bounded: memory behaviour is unchanged for a flooding child.

Regression tests: `testACleanListingPassesBothChecks`, `testMoreEntriesThanTheLimitIsRefused`, `testANameThatLeavesTheFolderIsRefused`, `testAListingCutShortByTheCaptureCapIsRefused` (fast, no 20 000-entry archive), plus `truncated` asserted true in `testCapturedOutputIsCappedKeepingHeadAndTail` and false in `testStderrFillingBeforeStdoutDoesNotDeadlock`.

### F3 (low, release-blocking shape) `project.yml` declared both version keys twice

`settings.base` carried `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` twice, four lines apart. It predates the diff, but the 3.0.1 bump edited all four of those lines, so it is inside this change's blast radius. `scripts/release.sh:353` verifies the version with `sed … | head -1`, while any YAML parser keeps the **last** occurrence: a bump that edits only the pair the release check reads would pass the check and build the previous version, with nothing to catch it.

Fix: the duplicate pair is gone. `xcodegen generate` on the result produces no change to `Vibeduck.xcodeproj` or `Info.plist`, so the generated project is in sync with the file.

## Verified as non-issues

- **`.native` propagation.** Adding `ExtensionResigner.Health.native` could have left "not ok" checks counting a native host as a problem. Every consumer was followed: `issues` filters through `isIssue` (`ExtensionHealthMonitor.swift:99`), `BulkActions.resignTargets` excludes native before any copy (`BulkActions.swift:41-50`), `ExtensionResigner.resign` refuses before touching the bundle (`ExtensionResigner.swift:95-100`), the Settings menu and the detail sheet disable the action instead of failing it, `fixAllTargets`/`attentionCount`/`DiagnosticsExport` read `issues` and so never see native.
- **Actor isolation.** `BatchConvert.accept` is `@MainActor`, awaits only `ProcessSupervisor.offPool`, and its two `canStartNewFlow` reads bracket that await with no suspension between the second read and `queue.start` — the reset happens only on acceptance, which is what the new `ConversionQueueFlowTests` pin.
- **`App.swift` quit guard.** `AppDelegate` is `@MainActor`, so the `WebStoreDownloadState.shared` reads are correctly isolated; the re-sign and conversion paths are cancelled through their own cancel functions, unchanged by the new condition.
- **Layer rules.** No new `Core/` or `Conversion/` reference to a `Features/` type. `ExtensionOrigin` lives in `Features/Shared` beside its only users (`Health/`, `Resign/`).
- **Localization.** The removed `palette.*` and `whatsnew.item3.*` keys have no remaining reference in `Sources/`, `Tests/`, `docs/` or `AGENTS.md`; the new `settings.advanced.page_script.subtitle` `%@` placeholder is filled on its only call path and pinned by `PageScriptsDirectoryTests`; `gen-copy.py --check` is green at 472 keys.
- **Palette removal.** No `CommandPalette`/`CommandRegistry` references survive in `Sources/`, `Tests/`, `docs/` or the generated `project.pbxproj`.
- **Deferred arch debt is untouched.** E7a (`ToolchainProbe` on legacy `CLIRunner` types), E7b (`ConversionPipeline → Design` `T()` edge), E7c (`ConversionRequest.arguments(cliVersion:)` with no live caller) and E8 (no in-app signal after a newer-schema history was moved aside) are out of scope for this pass, as instructed. None is made worse by the three fixes above.

## Lower-severity observations, not fixed

- `appendCapped` re-copies 512 KiB on every 64 KiB read once a stream is past the cap (≈8× memcpy amplification for a sustained flood). Memory stays bounded, which was the point of the cap, and changing the hysteresis would move the threshold the existing test pins. Worth a follow-up if a runaway child ever shows up in a profile.
- `HistoryStore.open` logs "opening history read-only; nothing will be written this launch" (`HistoryStore.swift:189-192`). Nothing is written by `open`, but a later `write()` still replaces the file — after `keepUnreadableCopy()` backs it up, so no bytes are lost. The sentence over-promises; the behaviour is right.
- `UserModeView.statusMark`'s `.native` branch (`UserModeView.swift:1126`) is unreachable, because `RecentConversions` reads `healthMonitor.issues`, which now excludes native. Harmless switch completeness; making it reachable would mean feeding per-row health into that view.
- `BulkActions.resignAllTargets` is a computed property, so each `body`/`canResignAll` read parses one `Info.plist` per record on the main thread (it already did one `fileExists` per record). Fine at realistic record counts; noted in case the list ever grows.

## Gate evidence

On the committed tree (`cc3503e`, tree clean):

```
bash scripts/test.sh
  xcodebuild test … → Executed 818 tests, with 0 failures (0 unexpected)   (813 before this pass)
  appcast writer      → ok
  release dry run     → ok: a dry run publishes nothing
  re-sign refusal     → ok: re-sign sweep continues past refusals and exits non-zero
  copy tables         → ok: 472 keys
  all green
```

```
cd Engine && swift test
  Executed 279 tests, with 3 tests skipped and 0 failures (0 unexpected)
```

`xcodegen generate` on the committed tree writes no change to `Vibeduck.xcodeproj` or `Info.plist`.

## Commits (local only, no trailers)

```
406c74d fix(recovery): keep a host with no bundle id out of the adopted list
73efc47 fix(supervisor): record a capture the cap cut, and refuse a cut listing
cc3503e chore(project): drop the duplicated version keys
```

Not modified: `scripts/release.sh`, `scripts/re-sign.sh`, any existing file under `plans/reports/`.
