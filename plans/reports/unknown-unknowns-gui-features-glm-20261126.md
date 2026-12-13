# Unknown-unknowns hunt 3.0.1 — GUI + features + conversion (delegate B)

Date: 2026-11-26. Reviewer: GLM 5.3 (`zai-glm-5-3`, provider `acpRegistry_mistral_vibe`), read-only, spawned from the PM thread.
Scope: hunt bug-shaped risks in `Sources/Features/**`, root views, `Sources/Conversion/**`, `Tests/**` that appear in **no** existing report — `audit-3-0-1-engine-gui-20261126.md` (E1-E8, G1-G8), `prepublish-executor-20261126.md` (F1-F3), `prepublish-qc-20261126.md`, `investigation-not-turned-on-pill-20261126.md`, `native-vs-converted-deepseek-20261126.md`. Review candidate: `git diff v3.0.0..HEAD` at `5f6ebe5`.
Nothing pushed, no commit, no tag, `scripts/release.sh` not run. This file is the only write. Static review only — I did not run the test suites (they were green at this tree per the QC's own runs); no finding below is caught by any existing test.

Method: for each hunk in the lens I asked what two features can now run over the same record/app at once, what state survives launches and goes stale, and what the 3.0.1 diff made reachable that nothing pins. Every finding cites file:line on the current tree.

## Findings

### 1. HIGH — a re-sign can swap the *old* bundle over an app the updater just rebuilt, and the history then says the new version is installed

Two features write `~/Applications/<App>.app` with no mutual exclusion:

- **Re-sign** copies the *current* installed app to a staging folder, codesigns it (tens of seconds to minutes), then `replaceItemAt` swaps it back: `Sources/Features/Resign/ExtensionResigner.swift:113-119` (staging + ditto of the app on disk), `:148` (the swap).
- **Engine rebuild** (auto-update or a manual row "Check for updates") converts a fresh source and installs over the same path, holding the engine slot: `Sources/ExtensionUpdater.swift:368-405`, install path recorded by `ConversionHistory.markUpdated` (`Sources/ConversionHistory.swift:246-258`).

Nothing serializes them. `BulkActions.noFlowRunning` gates re-signs only against user flows: `!vm.hasActiveAttempt && !ConversionQueue.shared.isBatchPendingOrRunning` (`Sources/Features/Health/BulkActions.swift:53-55`); it never reads `vm.isUpdatingExtensions` (`Sources/ConverterViewModel.swift:289`). So while a rebuild runs, "Re-sign all" (`BulkActions.swift:160`), a per-row re-sign (`:138`, via `SettingsView.swift:746-747` and the detail sheet `SettingsView.swift:142-144`) and "Fix all" (`:195`) are all enabled. The reverse direction is open too: the daily update tick guards only `!self.hasActiveAttempt, !self.batchActive` (`Sources/ConverterViewModel+Lifecycle.swift:49-50`) — it does not defer behind `BulkActions.shared.resignBusy`, and the row "Check for updates" is disabled only by `resignBusy || checkingStoreID != nil` (`SettingsView.swift:739-740`), not by a rebuild already running.

Worst-case interleaving: the re-sign dittoes the OLD app → the engine finishes and installs the NEW app → the re-sign's `replaceItemAt` swaps the signed OLD copy over the NEW one `ExtensionResigner.swift:148` → `markUpdated` stamps the record `version = latest` from the store (`ConversionHistory.swift:246-247`) while the disk holds the old build. The weekly update gate then reads `versionChanged(stored: latest, latest: latest) == false` and never rebuilds again — a **silently stale install** until the store ships a version newer than the one the record claims. The resign's `build` stamp is read from the rolled-back bundle, so nothing disagrees visibly. If the swaps land the other way round the codesign just fails or is wasted — annoying, not corrupting.

Reachability is realistic, not theoretical: `startAutoUpdate` fires at launch (`ConverterViewModel+Lifecycle.swift:47`), and the launch+20 s health scan is exactly the moment an invalid-signature banner pushes the user to "Fix all"/"Re-sign all".

Fix: add `!vm.isUpdatingExtensions` (and any manual-rebuild-in-flight flag, see finding 2) to `noFlowRunning`; make `ExtensionUpdater.updateIfNeeded`/`update` defer or skip while `BulkActions.shared.resignBusy`. A regression test can pin the guard logic (pure `noFlowRunning` seam) without spawning codesign.

### 2. MEDIUM — a manual "Check for updates" rebuild is invisible to the quit guard and to Sparkle

`extensionUpdater.isRunning` is set only by `updateIfNeeded` (`Sources/ExtensionUpdater.swift:301-306`); the per-row `checkNow` path goes straight to `update(rec)` and never sets it (`:335-338`). `checkNow` also bypasses `stopping`-aware admission beyond the record's own `storeId` check, and its rebuild does not touch `vm.hasActiveAttempt` (the updater path does not go through the view model) or `engineBusy` (set only by the user's `ConversionPipeline` at `Sources/ConverterViewModel.swift:254`).

Consequences, all reachable from Settings → Extensions → row menu while a user-requested rebuild is mid-flight:

- `confirmQuitIfRunning` sees `vm.hasActiveAttempt || queue.isRunning || vm.isUpdatingExtensions || isDownloading` all false (`Sources/App.swift:94-99`) — Cmd+Q kills the rebuild with **no confirmation**, the path G8 just taught users to expect confirmation on. Sparkle's `isBusy` hook (`Sources/App.swift:247`, `ConverterViewModel.swift:262-264`) is also blind to it, so an app update can relaunch the app over a running rebuild, the exact invariant the `isBusy` comment states ("an update never relaunches mid-conversion").
- Finding 1's race is reachable through this same hole.

A killed rebuild self-heals (no stamp, next launch re-checks), which is why this is MEDIUM and not HIGH: the damage is a silently wasted user action, not corrupted state.

Fix: set the same in-flight state (`isRunning`, or an `isRebuilding` flag read by quit + Sparkle + `noFlowRunning`) inside `update(rec:)`/`checkNow`, not just `updateIfNeeded`.

### 3. MEDIUM — the notRegistered confirm cycle defeats the announcement dedupe: a persistent problem re-notifies every launch and every scan, and the pill flaps

The new confirm flow in `scan(confirming:)` (`Sources/Features/Health/ExtensionHealthMonitor.swift:90-132`) holds a first-pass `.notRegistered` back from `apply`, and `announce` rewrites the persisted `announced` set **unconditionally from the applied pairs** (`:150` — `defaults.set(pairs.sorted(), forKey: Self.announcedKey)`) before comparing (`:151`).

Sequence for an extension whose notRegistered is real and persists (say, alongside a fixed `invalidSignature` "S"):

1. Any scan (launch+20 s, the 6-hour timer, after every conversion via `markUpdated`→`scanSoon`, after every re-sign/fix via `ExtensionHealthMonitor.shared.scan()`) finds `{R: notRegistered, S: invalidSignature}`; the pass filters R out and `apply({S})` runs with the suppression → `announced` set is **overwritten to `{S}` — R is dropped from it** → no notification this pass.
2. Five seconds later the confirming scan applies the full set → `announce` sees pairs `{R,S}` minus announced `{S}` = `{R}` → **posts the notification again**.

So the pre-fix "announce once" contract for a staying problem (`:37-39` — "so a problem that stays put is not announced again") is broken by the fix meant to protect it: a persistently unregistered extension now re-notifies on **every launch** and every scan cycle, plus after every conversion and re-sign — several alerts a day for a user who simply hasn't clicked Fix yet. Two aggravators from the same code:

- The pill/banner/badge/`fixAllTargets` all read `issues`, which loses the entry for the ~5 s window (`:124-128`, `:134-135`): the row pill off, the banner count drops, "Fix all" loses a target, then all flip back — a flap every scan.
- A confirming scan that arrives while another scan is still running is demoted to `rescanQueued`, and the queued replay is **non-confirming** (`:127-132`) — the same finding is suppressed a second time and a new confirm scheduled; with scanSoon traffic overlapping, the flap can repeat.

Nothing pins this flow: `Tests/ExtensionHealthMonitorTests.swift` covers only `problem` text and `isIssue`; the class header still says testing the monitor "needs those seams added".

Fix: have the suppression pass keep the held-back pairs in the persisted `announced` set (they were already announced and are still suspected) — e.g. write `announced = confirmedPairs ∪ heldBackPairs` when a confirmation is scheduled, and let the confirming pass rewrite normally; and skip stripping an entry from `issues` when the same record already shows the same held-back finding (only hide first-ever findings). Then add the seam (an injectable scan closure) and a test: persistent notRegistered → exactly one notification across a suppress/confirm/scan cycle.

### 4. MEDIUM-LOW — row pills read a stale fallback the confirm flow can contradict

The Settings row state is `healthMonitor.issues[rec.id] ?? bulk.health[rec.id] ?? .ok` (`Sources/SettingsView.swift:645`), and `bulk.health` only refreshes on `.task(id: rec.installedPath)` (`:669`) or after a re-sign (`BulkActions.resignRecord`). Two stale directions, both unreported:

- When the monitor *clears* an issue (user re-registers via Safari itself, or PlugInKit catches up), `issues` drops the entry but `bulk.health[rec.id]` still holds the old value, so the row keeps showing the cleared pill until the row view is recreated (usually a tab revisit) — a pill that sticks after the problem is gone, on the exact surface the user is watching.
- During the new confirm-delay suppression the monitor deliberately hides an unconfirmed notRegistered, but the stale fallback shows it anyway — the row does not honor the suppression the fix was written for.

Pre-existing chain, made more visible by the confirm flow and by the retry (`isRegistered` now takes ≥2 s per unregistered appex, `ExtensionResigner.swift:343-351`, so `refreshHealth` results are slower to arrive and staler in between).

Fix: after `apply`, ask rows to re-derive (e.g. refresh a record's health when `issues` gains/drops it), or make the row read a single merged source of truth.

### 5. LOW — quit during a re-sign is unguarded and leaks a staging folder beside the user's apps

`confirmQuitIfRunning` covers conversion, batch, auto-update, and store download (`Sources/App.swift:94-99`) — but not `BulkActions.resignBusy`. A single or bulk re-sign (minutes for "Re-sign all" over many extensions) dies silently on Cmd+Q. A killed `resignBlocking` cannot run its `defer`s, so its staging folder `.vibeduck-resign-<uuid>` stays in `~/Applications` (or `/Applications`) forever — `ExtensionResigner.swift:115-118` — and no launch-time sweep exists (grep: the only producer and the test fixture; no consumer). The installed app itself is safe (sign-in-staging, atomic swap), so this is debris plus a surprise, not corruption.

Fix: add `BulkActions.shared.resignBusy` to the quit guard (with a cancel path in `BulkActions`), and sweep stale `.vibeduck-resign-*` directories in the app-supplied install folders at launch.

### 6. LOW — `ConversionQueue.cancel()` does not stop the in-flight `prepare()` task

`runNext` wraps `item.prepare()` in an unstructured `Task` that nothing tracks (`Sources/Features/BatchConvert/ConversionQueue.swift:355-368`); `cancel()` (`:278-285`) flips state and finishes the batch, but a prepare currently downloading from the store keeps running until it finishes and its result is dropped by the `batchID` guard. State is safe (that guard is what the batch-ID design is for); the cost is a leaked download and a late file in Caches after "Stop". On quit the process dies, so it only matters for the Stop button.

Fix: hold the current item's task and cancel it in `cancel()`; `prepare` closures already tolerate cancellation where they await (`QueueItem.prepare` is `async throws`).

## Verified non-issues (in this pass, not already covered by prior reports)

- **`.native` cannot leak into any problem surface.** Every consumer re-checked: `issues` filters via `isIssue` (`ExtensionHealthMonitor.swift:99-104`), `resignTargets` excludes native before copy (`BulkActions.swift:41-50`), `resign` refuses before any copy (`ExtensionResigner.swift:95-100`), the Settings row menu and detail sheet replace the action with a disabled reason item (`SettingsView.swift:741-746`, `ExtensionDetailSheet.swift:105`), and `native` reaches `bulk.health`/the row pill by design. The executor's F-non-issue ruling stands.
- **`apply` drops findings for records deleted mid-scan** (`:137-139`), so no orphan badge.
- **`BatchConvert.accept`'s double `canStartNewFlow` read** is pinned by `ConversionQueueFlowTests` (`testAcceptResetsTheFlowOnceTheBatchIsAccepted`, `testAcceptRefusedByTheQueueKeepsTheFinishedFlow`).
- **`isUnregisteredListing` + retry** fail open on every non-clean answer and are pinned pure (`ExtensionResignerTests.testUnregisteredListingRequiresACleanEmptyAnswer`); the 2 s retry cost only slows the off-pool sweep.
- **ExtensionDetailSheet re-inspection is cancellation-safe**: a stopped `offPool` leaves `inspection` nil and renders "—" (`ExtensionDetailSheet.swift:213-226`), never a false verdict.
- **The G8 download guard is sound**: `WebStoreDownloadState.finish()` runs on every path inside the work (`Sources/App.swift:381-389`), so the flag cannot stick; `requestAuthorization` is first-call-only and posting replaces the fixed-identifier banner.
- **`conversionDelay` after conversions** (10 s) still applies post-rebuilds (`markUpdated` → `scanSoon()`), so a fresh engine install gets its grace window even under the new confirm flow.

## Test-coverage gaps the 3.0.1 diff leaves open

- The entire `ExtensionHealthMonitor` flow (scan/apply/announce/confirm/`rescanQueued`) has no seam and no test — findings 3 and 4 live there; the pure predicates are pinned but the state machine is not.
- `BulkActions.noFlowRunning` / `canFixAll` are UI-only; no test pins which flows block a re-sign (finding 1's fix will want one).
- `ExtensionUpdater.update`/`checkNow` in-flight state (finding 2) is untested; `updateIfNeeded`'s `isRunning` is only implicitly covered.
- `ConversionQueue` prepare-task cancellation (finding 6): the batch tests pin stop semantics for Xcode gates and delivered runs, not for a prepare in flight.

## Status

Status: DONE_WITH_CONCERNS
Summary: six unknown-unknowns found in the GUI/features/conversion lens — one HIGH (re-sign vs engine rebuild swap race with a silent stale-version outcome), two MEDIUM (manual store-check rebuild invisible to quit/Sparkle; notRegistered confirm cycle re-notifies every launch and flaps pills), three LOW. All evidenced with file:line; read-only; only this report written.
Concerns: findings 1-3 deserve fixes or explicit accept-before-publish decisions; none is caught by the current 819-test gate.
