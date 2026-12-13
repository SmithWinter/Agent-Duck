# Review 2 — GUI app (Sources/) — v3.0.0..HEAD

Date: 2026-11-27. Reviewer: GLM 5.3 (`zai-glm-5-3`), read-only, spawned from the PM
thread as the review sub-agent for scope `gui-app`. Candidate: `git diff v3.0.0..HEAD`
at `d5fea3c` (the last 4 commits touch only `Engine/` and `scripts/`; the app diff is
everything up to `14cefc3`). Nothing modified, committed, pushed or tagged; no real
CRX downloaded; `scripts/release.sh` not run. The only runs: `git log/diff`, `grep`,
`python3 -I scripts/gen-copy.py --check` (ok, 473 keys) and one short filtered engine
suite (`cd Engine && swift test --filter EmitTests` → 9/9 green). The app test suite
was NOT run in this pass (machine under load); test claims below cite the test files,
not a fresh run.

Prior reports read first: `unknown-unknowns-gui-features-glm-20261126.md` (findings
1-6), `investigation-not-turned-on-pill-20261126.md`, `audit-3-0-1-engine-gui-20261126.md`
(E1-E8/G1-G8), `prepublish-executor-20261126.md` (F1-F3),
`unknown-unknowns-infra-docs-medium-20261126.md` (INF-1..INF-10).

## FINDINGS

### R1 (MEDIUM) — a user conversion/reconvert can still race a running re-sign over the same bundle

GUI finding 1 (HIGH, re-sign vs engine rebuild) was fixed by `14cefc3` in the
*updater* direction only: `BulkActions.noExternalFlow` now reads
`vm.isUpdatingExtensions` ([BulkActions.swift:59-75](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift)),
and `ExtensionUpdater.rebuildRecord` skips while a re-sign is in flight
([ExtensionUpdater.swift:400-405](/Users/merlindumbledore/Projects/Vibeduck/Sources/ExtensionUpdater.swift)).
The **user-conversion direction is still open**: `canStartNewFlow`/`canPickInput`
gate on the attempt, the batch, the download and the official-version question only
([ConverterViewModel.swift:268-290](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift))
— they never consult `extensionResignInFlight()`/`resignBusy`, and no view disables
the drop card, the picker, the store install, or a row's "Convert again" while a
re-sign runs (checked: every entry point gates on `canPickInput`, e.g.
[UserModeView.swift:252,338-350](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift)).

`reconvert` is the sharpest instance: its own comment says "Same app name as the
record, so the rebuild lands on the same .app"
([ConverterViewModel.swift:613-614](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift)).
Interleaving: `resignBlocking` dittoes the OLD app to staging, codesigns (tens of
seconds), then `replaceItemAt` swaps it back
([ExtensionResigner.swift:141-168](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift))
— if the engine delivers a fresh install to the same path between the ditto and the
swap, the re-sign rolls the OLD app back over the NEW one while `recordFinishedRun`
has already replaced the history record with the new build facts. Same silent
stale-install outcome as the HIGH it descended from; narrower reach (needs the user
to convert the very record being re-signed, or a store install of it, inside the
codesign window). Nothing pins it: `BulkActionsTests` covers only
`noExternalFlow`, which is one direction.

Suggested fix: include `extensionResignInFlight()` in `canStartNewFlow` (the hook is
installed by `BulkActions.init` before any UI exists, so it is safe to read), or —
less blunt — refuse `reconvert`/store-install for a record whose `installedPath` is
in the re-sign's current target. Either way, extend `BulkActionsTests` with the
reverse-direction pin.

### R2 (LOW-MEDIUM) — the new run-timeout message has no Vietnamese entry, and no gate can catch the class

The user-conversion deadline added by `f1b4ca2` prints
`String(localized: "The conversion didn't finish within \(minutes) minutes, so it was stopped. Nothing was installed — try again, and report it if it happens every time.")`
([ConverterViewModel.swift:848](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift)).
It is absent from `Resources/Localization/vi.lproj/Localizable.strings` (grep: no
"finish within"/"minutes, so it was stopped"), so Vietnamese users see raw English on
a prominent failure card. The copy tables are green (473 keys) because this is a
`Localizable` literal, not a `copy()` key — and `LocalizationParityTests` only
compares the en/vi *Copy*, *CopyAgent* and *InfoPlist* tables against each other; no
gate scans `String(localized:)` literals in source against the vi table, so this
class of miss is invisible to every check. (Pre-existing same miss, outside this
diff but same class: "The process didn't finish within \(Int(seconds)) seconds." at
[ProcessSupervisor.swift:56](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift).)

Suggested fix: add the vi entry (key with the `%lld` form the interpolation
produces); longer term, a test or `gen-copy.py` mode that greps `String(localized:)`
literals in `Sources/` and asserts each resolves in the vi table.

### R3 (LOW) — the history "read-only this launch" guarantee is a comment, not a mechanism

The E3 fix returns early when an unreadable history can't be moved aside and claims
"nothing will be written this launch"
([HistoryStore.swift:186-192](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/HistoryStore.swift))
— but the only thing it actually skips is the import/settle write inside `open`.
Later in the same launch, `ExtensionRecovery.run` adopts every installed extension
into the now-empty history and persists
([ConverterViewModel+Lifecycle.swift:15-17](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Lifecycle.swift)),
and `commitPendingRemoval` at init can persist too; `writeFile` is an unconditional
atomic write ([HistoryStore.swift:137-140](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/HistoryStore.swift)).
Today those writes fail for the same reason the move failed (both are renames in the
same folder), so the file survives in practice — but the invariant rests on that
coincidence, not on a guard, and nothing pins it.

Suggested fix: set a `readOnly` flag in `open` when the move-aside fails and refuse
in `writeFile`/`write` while it is set (log once), so the guarantee holds by
construction.

### R4 (LOW) — a stale signature fallback can keep a false red pill alive after a re-sign

The 538cbd6 fix refreshes a row's stale `bulk.health` only when the monitor's
`issues` dict *changes*
([SettingsView.swift:604-612](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift)).
If `refreshHealth` — which runs right after every re-sign
([BulkActions.swift:159-166](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift))
— samples `pluginkit` in a flake window and stores `.notRegistered` in
`bulk.health`, and the monitor's next scan finds everything healthy without changing
the `issues` dict, the row keeps showing the red pill from the fallback until the tab
is revisited (`.task(id: rec.installedPath)`), because no `onChange` fired.

Suggested fix: also re-derive a row when `bulk.health[rec.id]` gains a problem the
monitor does not have (an `onChange(of:)` on the row's derived state, or have
`refreshHealth` results flow through the monitor's single source of truth).

### R5 (LOW) — a confirming scan applies brand-new `notRegistered` findings without their own confirmation

`scan(confirming: true)` applies everything the sweep found, including a
`notRegistered` for a *different* record that was never seen before
([ExtensionHealthMonitor.swift:118-131](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift)):
the hold-back only runs on non-confirming passes. A pluginkit flake that lands inside
another record's 5-second confirm window therefore reaches `issues` (and the
announcement) on a single sweep's evidence, which is exactly what the confirm flow
was written to prevent. Narrow (needs the flake inside that window) and the
2×2 s retry inside `isRegistered` still applies, so three bad samples in ~9 s are
needed. Suggested fix: hold back first-ever `notRegistered` findings on confirming
passes too (the already-announced/still-shown exemption in `apply` keeps confirmed
findings from flapping).

### R6 (LOW, observation) — engine "emit" warnings have no user surface at all in the app

`8b40e65` turns missing `web_accessible_resources` entries into severity-`warning`
issues, but the app drops `.issue` events entirely
([ConversionPipeline.swift:252-255](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift))
without logging them, `CompatibilityCheck.verdict(fromReport:)` — the only reader of
the report's `issues` — has no live caller and filters `severity == "error"` anyway,
and the app never opens the `CONVERSION_REPORT.json` whose path the result event
carries. So a warnings-only conversion is a clean success everywhere in the GUI
(scope question 1 — answered NO, it cannot surface as failure; the issues count
feeds no pill, because the pills read the health monitor, a different "issues"), and
the warning is also invisible: the user who converted a WAR-sloppy store extension
gets zero signal, even in the log. If "report-only" was the intent, this is a
non-issue; if the user should ever see it, appending the issue message to the run
log in `receive` is the cheap surface.

## Verification of the six prior GUI findings (scope 3)

1. HIGH re-sign vs rebuild swap race — **fixed by `14cefc3`**, updater direction:
   `noExternalFlow` reads `isUpdatingExtensions`
   ([BulkActions.swift:59-75](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift),
   pinned by `testNoExternalFlowBlocksResignWhenAnyFlowRuns`), `rebuildRecord` skips
   behind `resignInFlight` ([ExtensionUpdater.swift:400-405](/Users/merlindumbledore/Projects/Vibeduck/Sources/ExtensionUpdater.swift)).
   Residual: the user-conversion direction — now R1.
2. MEDIUM manual check invisible to quit/Sparkle — **fixed by `14cefc3`**:
   `checkNow` wraps in `beginFlow`/`endFlow`
   ([ExtensionUpdater.swift:358-367](/Users/merlindumbledore/Projects/Vibeduck/Sources/ExtensionUpdater.swift)),
   so `isRunning` covers the quit guard (`vm.isUpdatingExtensions`) and Sparkle's
   `isBusy`.
3. MEDIUM confirm cycle re-notifies and flaps — **fixed by `538cbd6`**: held-back
   pairs stay in the persisted announced set
   ([ExtensionHealthMonitor.swift:199-209](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift)),
   a mid-scan confirming request replays as confirming (`rescanConfirming`), and the
   cycle is pinned by three new tests in
   [Tests/ExtensionHealthMonitorTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ExtensionHealthMonitorTests.swift)
   (`testAConfirmableFindingIsAnnouncedOnceAndDoesNotFlap`,
   `testTheScanCycleConfirmsOnceAndAClearedFindingIsForgotten`,
   `testAPersistentFindingIsAnnouncedOnceAcrossScanCycles`).
4. MEDIUM-LOW stale fallback pill — **mostly fixed by `538cbd6`**: the suppression
   window no longer leaks through the fallback
   ([SettingsView.swift:655-662](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift))
   and a cleared monitor finding re-derives the row. Residual: the refresh only
   fires when `issues` changes — now R4.
5. LOW quit during re-sign leaks staging — **fixed by `14cefc3`**: the quit guard
   includes `resignBusy` and cancels via `cancelRunning`
   ([App.swift:94-113](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift)),
   the loops honour `stopRequested`, and
   `ExtensionResigner.removeStaleStagingFolders` (`.vibeduck-resign-*` and
   `.vibeduck-install-*`) runs at launch
   ([ConverterViewModel+Lifecycle.swift:18-20](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Lifecycle.swift),
   [ExtensionResigner.swift:79-100](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift),
   pinned at Tests/ExtensionResignerTests.swift:362).
6. LOW Stop doesn't cancel the in-flight prepare — **fixed by `fa6024e`**:
   `prepareTask` is tracked and cancelled in `finish`
   ([ConversionQueue.swift:355-372,435-437](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueue.swift)).

## The false "Not turned on in Safari" pill (scope 2) — current false-positive paths

The reported symptom (enabled in Safari, red pill) had two mechanisms: a single
empty `pluginkit -m -i` sample trusted for up to 6 h, and the pill reading PlugInKit
registration rather than Safari's enabled state. On the current tree:

- A false pill now needs ~4 empty listings spanning ~9-11 s: two inside
  `isRegistered` (2 s apart, `isUnregisteredListing` requires a clean exit + empty,
  non-zero exits fail open —
  [ExtensionResigner.swift:343-365](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift),
  pinned by `testUnregisteredListingRequiresACleanEmptyAnswer`), then the first-pass
  hold-back, then a third sample in the 5 s confirming scan. A plugind rescan window
  no longer produces a sticking pill (except R5's narrow confirm-window case).
- First-ever findings are hidden until confirmed; already-announced findings stay
  visible through the window and are not re-announced; the row fallback cannot
  contradict the suppression (`pendingConfirmation`, pinned by the monitor tests).
- `14cefc3` + `538cbd6` plus `db8159f`/`de16bc0` therefore cover the reported
  mechanism. Residuals, in descending order: R4 (stale `bulk.health` from a
  post-resign flake), the multi-appex AND-aggregation (one leftover unregistered
  appex flags the whole app — documented in the investigation, unchanged), and the
  deliberate non-fixes: the pill text still says "Not turned on in Safari" for a
  registration problem, and `pluginkit -m -i` matches by bundle id at any copy.
  Both are recorded product calls in the investigation's resolution section, not
  regressions.

## NON-ISSUES (verified this pass)

- **A warnings-only run cannot surface as failure anywhere in the app.** Exit codes
  come only from throws
  ([EngineCLI/Runner.swift:6-10](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCLI/Runner.swift)),
  the pipeline drops `.issue`/`.transform`/`.result` without touching `lastFailure`,
  `recordFinishedRun` records success with no issue fields, and
  `CompatibilityCheck.verdict(fromLog:)` needs the legacy prose "blocking error(s)"
  which the native engine never prints (its failure wording is "the extension has
  blocking errors", and it rides a failure event, not a refusal line —
  Engine/Sources/EngineCore/Contract.swift:139). EmitTests 9/9 green on this tree.
- **The engine's issues count changes no pill.** Settings/UserMode pills, the
  banner, Fix-all and the badge all read `ExtensionHealthMonitor.issues`
  (registration/signature health), which never sees engine conversion warnings.
  Intended: the warning is report-only (see R6 for the flip side).
- **`counts`/`blockingIssues` from the result event are decoded but unused** —
  contract §3.5 lets the caller check them; not checking is tolerance, not a bug.
- **Native-vs-converted classification cannot raise the red pill**: `health`
  classifies native before anything else
  ([ExtensionResigner.swift:308-312](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift)),
  and the native row/pill/sheet now render the mute safari mark
  (HealthBanner/ExtensionDetailSheet diffs), never "needs attention".
- **RecentConversions cannot contradict the suppression**: it reads
  `healthMonitor.issues` with a record-`adHoc` fallback only
  ([UserModeView.swift:1113-1115](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift))
  — stale data, but no live signature read, so no flake can enter through it.
- **Quit during the post-exit history recording** loses the record but the app is
  installed; `ExtensionRecovery.run` re-adopts it at next launch. Self-healing.
- **A batch parked on the signing question at quit** is dropped with nothing
  installed; benign (the quit guard's `queue.isRunning` doesn't see it, and nothing
  is at risk).
- **`batch-test --ids` (d5fea3c) touches only `scripts/batch-test.sh`** — no app
  code, out of scope, nothing to review in Sources/.
- **Copy tables**: `gen-copy.py --check` ok (473 keys, +1 for the native pill keys);
  `settings.extensions.status.native` and `settings.extensions.row.resign_native`
  present in the JSON and both generated tables.

## OBJECTIONS

None. No prior verified decision is contradicted by this pass. Two remaining risks
stay flagged as *product calls, not defects*, consistent with the investigation's
resolution: the "Not turned on in Safari" wording for a registration check, and the
any-copy `pluginkit` matching (false "registered" from a stale copy elsewhere).

## SHIP/NO-SHIP opinion

**SHIP** for the gui-app scope, with two fast-follows recommended before the next
patch (not blockers for 3.0.1):

- R1 (MEDIUM): the reconvert/store-install-vs-resign race — same corruption class as
  the HIGH that `14cefc3` fixed, but needs a user conversion aimed at the exact
  record being re-signed inside a codesign window. A one-line gate in
  `canStartNewFlow` closes it.
- R2 (LOW-MEDIUM): one missing vi string on a failure card — one-line table fix, plus
  a gate so the class can't recur silently.

R3-R6 are LOW; none blocks. The health fixes that motivated this release verify
correct against their stated mechanisms and are pinned by the new monitor/bulk tests;
the app test suite itself was not re-run in this pass (last recorded gate: 813/0).

Status: DONE_WITH_CONCERNS
Summary: warnings-only engine runs cannot surface as failure in the GUI (they are
also invisible by design); the six prior GUI findings are fixed and test-pinned
(14cefc3, 538cbd6, fa6024e) with two narrow residuals (R1, R4); one new vi
localization miss found; verdict SHIP with two recommended fast-follows.
Concerns: R1 deserves the same treatment the HIGH it descended from got; nothing in
the current gate can catch R1 or R2.
