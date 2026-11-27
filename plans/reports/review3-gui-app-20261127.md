# Review 3 — GUI app (Sources/ + Tests/) — v3.0.0..HEAD

Date: 2026-11-27. Reviewer: GLM 5.3 (`zai-glm-5-3`), read-only, QC pass over the
fix round that followed review 2. Candidate: `git diff v3.0.0..HEAD` at
`657fd81`. The six app-tree commits since review 2's candidate (`cb34b17`):
`08db8bf` (R1 re-sign race), `c51987d` (R3 read-only history), `a19f4c4` (R5
confirming-pass hold-back), `1d218cc` (R4 stale signature pill), `f35ae11` (R6
warning logging), `c1ca85e` (dead-code removal), plus the localization pair
`1117513`/`4de1349` and the gate `5d14519`. Nothing modified, committed, pushed
or tagged; `scripts/release.sh` not run; no real CRX downloaded. Runs this
pass: `git log/diff`, `grep`, `scripts/test-localization-literals.sh` (ok, 94
literals / 347 vi keys), and the hermetic batch-test picker smoke from
`scripts/test.sh` (dry run, temp dirs only: picks 10/12 deterministically at
seed 42, empty Chrome root exits nonzero, empty `--ids` exits 2). The app test
suite was NOT re-run (xcodebuild out of bounds for this pass); test claims cite
the test files.

Prior reports read first: `review2-gui-app-20261127.md` (R1-R6),
`unknown-unknowns-gui-features-glm-20261126.md`,
`investigation-not-turned-on-pill-20261126.md`.

## FINDINGS

### F1 (HIGH) — a19f4c4 introduces an unbounded confirming-scan loop for any persistent `notRegistered` finding

`splitForConfirmation` holds back a `notRegistered` finding on a confirming
pass whenever it is not in `pendingConfirmation`
([ExtensionHealthMonitor.swift:183-194](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift)).
But `apply` removes every *visible* finding from `pendingConfirmation`
(`held.filter { current[$0.key] == nil }`,
[ExtensionHealthMonitor.swift:218](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift))
— an already-applied finding is visible, so it is never pending. The trace:

1. A non-confirming sweep (launch +20 s, post-conversion +10 s, or the 6 h
   timer) finds a persistent `notRegistered` that is already in `issues` (or in
   the persisted announced set). It is held back — correct, `apply` keeps it
   visible — and `scan` schedules a confirming scan
   ([ExtensionHealthMonitor.swift:158-165](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift)).
2. That confirming pass runs with `pendingConfirmation == []`, so
   `splitForConfirmation` holds the finding back **again** ("brand-new" is
   proxied by "not pending", which is false here), and the non-empty `heldBack`
   schedules *another* confirming scan.
3. Goto 2 — every ~5 s (`confirmDelay`) plus one full sweep, forever, for as
   long as the finding persists.

Each iteration runs the real sweep — one `pluginkit` spawn per installed
record (the unhealthy one costs the full 2×2 s retry window inside
`isRegistered`) — and reassigns the `@Published` `issues`/`pendingConfirmation`
([ExtensionHealthMonitor.swift:39-42](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift)),
firing `objectWillChange` every cycle. For a user with one genuinely
unregistered extension — the exact population this release targets — the loop
starts ~25 s after launch and runs for the whole session: near-continuous
process spawning and SwiftUI invalidation, silently (no log line per scan, so
nothing in a diagnostics export points at it). Relative to v3.0.0 this is a new
regression: pre-`a19f4c4` the confirming pass applied everything and never
rescheduled. The pill itself never flaps and no data is corrupted; the damage
is resource/energy and diagnosis. No test pins it — the new pure-split test
([Tests/ExtensionHealthMonitorTests.swift:159-175](/Users/merlindumbledore/Projects/Vibeduck/Tests/ExtensionHealthMonitorTests.swift))
covers the split only, and `testAPersistentFindingIsAnnouncedOnceAcrossScanCycles`
asserts notification counts, not sweep termination (its own monitor silently
loops at 20 ms in the test process).

Suggested fix: hold back on a confirming pass only findings that are neither
pending nor already visible — pass `issues` (or the announced pairs) into
`splitForConfirmation` and add `&& issues[$0.key] == nil` to the held-back
filter; equivalently, skip the reschedule when every held finding is already
visible. Pin it with a sweep-counting test: persistent finding → sweep →
confirm → third sweep must not schedule a fourth.

### F2 (LOW-MEDIUM) — the new `resignInFlight` input to `canPickInput` is not observed by the views that gate on it

`ConvertExtensionCommands` observes `modes`, `vm`, `storeDownload`,
`officialPrompt`, `setup`
([App.swift:555-560](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift))
but not `BulkActions.shared`, whose `resignBusy` `canPickInput` now reads; the
main card's picker/store buttons in `UserModeView` (observes `vm`,
`storeDownload`, `webStoreSheet`, `queue`,
[UserModeView.swift:37-41](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift))
don't observe it either. When a re-sign starts or ends, `BulkActions` publishes
but these views don't re-render, so their `.disabled(!vm.canPickInput)` state
is stale: File → Convert can look enabled during a re-sign, and the click is a
silent no-op (`pickInput`'s guard returns before the panel opens,
[ConverterViewModel.swift:976](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift))
— no panel, no message. The race R1 described stays closed (every action-time
guard re-reads the flag; see NON-ISSUES), so this is a UX/diagnosis gap, not a
corruption path. The comment at
[App.swift:556](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift)
("`canPickInput` reads these three") is also now wrong — it reads five inputs,
two of them unobserved (`ConversionQueue` pre-existing, `BulkActions` new).

Suggested fix: add `@ObservedObject private var bulk = BulkActions.shared` to
`ConvertExtensionCommands` (and to the UserModeView card if the stale enabled
look bothers), and fix the comment. Cheap, low risk.

### F3 (LOW) — f35ae11's warning logging is a behavior change with no test

`ConversionPipeline.receive` now turns non-error `.issue` events into
`warning [category]: message` log lines
([ConversionPipeline.swift:252-258](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift)),
but `ConversionPipelineTests` has no `.issue` case at all (grep: no test feeds
an issue event through the pipeline), so the filter (`severity != "error"`)
and the log format are unpinned. A regression here would silently drop
warnings again — the exact gap R6 existed to close.

Suggested fix: one pipeline test feeding `.issue(warning)` and
`.issue(error)` events, asserting the warning lands in the log and the error
does not duplicate the failure line.

### F4 (LOW, observation) — the 1d218cc refresh chain can ping-pong under a flapping `pluginkit`

The paired `onChange` handlers in SettingsView
([SettingsView.swift:594-621](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift))
re-derive rows in both directions. If `refreshHealth` samples alternate
`.ok`/`.notRegistered`, each alternation triggers one more refresh — a
slow oscillation bounded by the pluginkit sample time, with no debounce or
attempt cap. It cannot tight-loop (a refresh writing the same verdict does not
re-fire `onChange`), and it only runs while the Settings page is open.
Acceptable as-is; worth remembering if pill-flap reports come in from the
Settings page specifically.

## Verification of review 2's six findings

1. **R1 (MEDIUM, reconvert/store-install vs re-sign) — fixed by `08db8bf`.**
   `canPickInput` gates on `extensionResignInFlight()`
   ([ConverterViewModel.swift:290-298](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift)),
   `canStartNewFlow` composes it, and the hook is installed in `BulkActions.init`
   before any UI exists ([BulkActions.swift:19-20](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift)).
   Every entry point re-reads it at action time: `reconvert`/`retry` guard on
   `canStartNewFlow`, drops/paste on `canReselect`/`WebStoreLinkInstall.canStart`
   (which reads `isBusy`, also resign-aware, [ConverterViewModel.swift:268](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift)),
   the batch start on `canStartNewFlow`. Pinned by
   `testPickingNewInputIsBlockedWhileAResignRuns`. Residual: F2's stale
   *disabled look* only — the race is closed by construction.
2. **R2 (LOW-MEDIUM, missing vi strings) — fixed by `1117513` + `4de1349`, and
   gated by `5d14519`.** Both run-timeout strings and the ten engine/archive
   strings are in `vi.lproj/Localizable.strings`; translations read correct to
   a Vietnamese speaker (spot-checked all 12). The gate
   (`scripts/test-localization-literals.sh`) runs green here (94 literals, 347
   vi keys) and is wired into `scripts/test.sh` as the "localization literals"
   step, so the class can no longer recur silently.
3. **R3 (LOW, read-only history was a comment) — fixed by `c51987d`.**
   `readOnlyFlag` reference box set in `open`'s unmovable path, refused in
   `writeFile` ([HistoryStore.swift:29,45-56,156,211](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/HistoryStore.swift));
   `ConversionHistory.persist` catches the throw and logs, so adoption and
   later mutations degrade to log lines, not crashes
   ([ConversionHistory.swift:511-519](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift)).
   The test drives a later `write` in the same launch and asserts the file is
   untouched — the guarantee now holds by mechanism.
4. **R4 (LOW, stale signature pill) — fixed by `1d218cc`.** The reverse
   `onChange(of: bulk.health)` re-derives rows whose fallback shows a problem
   the monitor does not hold. Verified the loop-boundedness argument (same
   verdict written twice does not re-fire). Residual: F4.
5. **R5 (LOW, brand-new finding applied on confirming passes) — fixed by
   `a19f4c4`, but the fix itself has F1.** The pure split is correct and pinned
   (`testConfirmingPassHoldsBackOnlyBrandNewFindings`); the "brand-new" proxy
   (`!pendingConfirmation.contains`) is what misfires for already-visible
   findings.
6. **R6 (LOW, warnings invisible) — fixed by `f35ae11`.** Non-error `.issue`
   events append `warning [category]: message` to the run log through the same
   `onEvent(.line)` path the ring-buffer slicing covers. Residual: F3 (no
   test).

## NON-ISSUES (verified this pass)

- **Error-severity `.issue` events are not silently dropped**: the engine never
  constructs one (no `severity: .error` Issue in `EngineCore` — all literal
  constructions are `.warning`/`.info`), and blocking problems ride a thrown
  `EngineError` → `.error` JSONL event → app `.failure`, which the pipeline
  logs (`onEvent(.line(failure.message))`). The `!= "error"` filter in
  [ConversionPipeline.swift:255](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift)
  therefore excludes nothing that exists.
- **Warning lines cannot corrupt the attempt slicing**: they go through the
  same `onEvent(.line)` ring path as engine output; the instance
  `attemptLines` (used by `ConverterViewModel.swift:243`) is covered by
  `ConversionLogTests`.
- **Dead-code removal (`c1ca85e`) is complete and safe**: no remaining caller
  of `CompatibilityCheck.verdict(fromReport:)` or
  `ConversionLog.attemptLines(of:)` anywhere in Sources/ or Tests/ (grep); the
  removed tests tested only the removed code; `CompatibilityCheck.verdict(fromLog:)`
  and the instance `attemptLines` remain and keep their callers and tests.
- **Quit guard unaffected by the fix round**: it reads
  `BulkActions.shared.resignBusy` directly
  ([App.swift:94-113](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift)),
  not the vm hook, and still cancels queue/updater/download/bulk on confirm.
- **Localization gate soundness**: the scanner is per-line, but no
  multi-line `String(localized:` literal exists (grep `String(localized:\s*$`
  → none; 94 regex matches vs 93 grep lines = one line with two literals).
  Its tokenize direction fails *loud* (an unmatched interpolation reports a
  miss and exits 1), never silently.
- **Read-only launch and icons**: `writeIcon` is intentionally outside the
  `readOnly` guard — the guarantee is only that the unreadable `history.json`
  bytes are never replaced; icon files are additive and harmless. Recovery
  adoption in a read-only launch logs and moves on.
- **Batch-test picker** (the `scripts/test.sh` "batch test picker" step,
  hermetic dry run): selects 10 of 12 deterministically at seed 42, an empty
  Chrome root exits nonzero, and an empty `--ids` exits 2 (`feada51`).
  Uppercase `--ids` acceptance needs the store source, which downloads real
  CRXs — left to the scripts reviewer; no app code involved.
- **`SettingsView` observes `BulkActions.shared`**
  ([SettingsView.swift:47-48](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift)),
  so the re-sign row UI (spinners, progress, pills) re-renders correctly; F2
  is confined to the main window's card and the File menu.
- **`pendingConfirmation` reads in views stay consistent** through the F1
  loop state (pending is empty while the finding is visible), so no row
  fallback can flash during it.

## OBJECTIONS

None. Review 2's R1-R6 all verify as fixed at their code sites, and no
previously verified decision is contradicted. F1 is a defect *inside* the R5
fix, not a reversal of it: `apply`'s already-announced/still-shown exemption
works exactly as designed — the bug is only in which findings the confirming
pass holds back and reschedules.

## SHIP/NO-SHIP verdict

**NO-SHIP** for this scope — F1 is a new, silent, unbounded background
process-spawn loop that hits precisely the users this release is for, and the
fix is small and local (tighten the confirming-pass hold-back to truly
first-ever findings, plus a sweep-count pin); with F1 fixed, everything else
in the app tree — races, quit guards, history safety, localization, dead-code
removal — verifies green and ships.

Status: DONE_WITH_CONCERNS
Summary: five of review 2's six findings verify fixed and test-pinned; the
localization gate runs green and is wired into test.sh; new HIGH finding: the
a19f4c4 confirming-pass fix loops a full pluginkit sweep every ~5 s forever for
any persistent notRegistered finding, because already-visible findings are
never in pendingConfirmation and get re-held and re-scheduled on every
confirming pass. NO-SHIP until that one fix lands.
Concerns: F2 (stale menu/button enabled state during a re-sign, silent no-op
clicks) and F3 (untested warning logging) are cheap fast-follows; F4 is an
accepted observation.
