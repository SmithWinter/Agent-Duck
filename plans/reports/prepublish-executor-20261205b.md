# Pre-publish deep-review executor report — v3.0.8-beta..HEAD (2026-12-05)

Range reviewed: `v3.0.8-beta..HEAD`, ten commits (`f6ffee6`, `bef16f4`, `978e0a5`,
`24050a3`, `93a19c4`, `2b40ab3`, `d32c019`, `7c6f00a`, `2137986`, `0a9e79c`).
Base of this work: `0a9e79c` (main). Everything below is local on `main`; nothing
pushed, no PR, no tag moved.

## Commits

| Fix | SHA | Subject |
|---|---|---|
| 1 | `bd51ae8` | fix(batch): play the batch celebration the panel can actually see |
| 2 | `809164e` | fix(localization): key the fix count the way Swift looks it up |
| 3 | `34e1e5a` | fix(updater): keep the download cancel armed while its panel is up |
| report | (this commit) | docs(reports): pre-publish deep-review executor report |

No file added or removed, so `Vibeduck.xcodeproj` needed no regeneration
(`xcodegen generate` leaves the tree clean). No new singleton, no new string
outside the two localization pipelines, no secret, no competitor name.

## FINDINGS

### 1. The batch celebration could never play, and it hid the batch's title (high)

`0a9e79c` keys the burst on `.onChange(of: celebrates)` in the panel, with the
stated intent "fires only on the flip to fully delivered, not on appear". The
panel is not live at that flip: while a batch runs, the window shows the grid
and the panel branch is not instantiated at all.

- `Sources/UserModeView.swift:220` — `if queue.showsWorkspaceGrid { WorkspaceGrid } else { ConversionQueueView }`.
- `Sources/Features/BatchConvert/ConversionQueue.swift:162` — `showsWorkspaceGrid` is `isRunning && itemCount > 0`, i.e. true for the whole run.
- `Sources/UserModeView.swift:225` — the only construction site of the panel.

So the panel is created *after* `finish()` has flipped the batch to fully
delivered. A first render establishes `celebrates == true` as the baseline;
`.onChange` never sees a change, so neither the burst nor the stamp ever ran.

The stamp made it worse than a missing animation. `StampIn` renders nothing at
`shown == false` (`Sources/Features/Animation/Motion.swift:90`,
`.opacity(shown ? 1 : 0)`), the title was gated on the same flag (`StampIn(shown:
celebrated || reduceMotion)` in the base commit), and `celebrated` was false for the
life of that panel instance. A batch that delivered every item therefore lost
its closing title while its subtitle stayed visible.

Fix: the one-shot belongs to the batch, not to a view that is not there yet.
`ConversionQueue` records the completed-batch celebration
(`ConversionQueue.swift:148`, set at `:481`, cleared by `launch` at `:359` and
`dismiss` at `:344`) and hands it to exactly one panel
(`takeCelebration()`, `ConversionQueue.swift:152`). The panel takes it on appear
(`ConversionQueueView.swift:64`) and the header stamp is released by the same
hand-off (`ConversionQueueView.swift:30`), so the title is visible in every
other case and the burst is one per batch by construction.

### 2. The new Vietnamese fix-count entry was keyed `%d` and never resolved (medium)

`String(localized:)` spells an `Int` interpolation `%lld` in the table key, and
the table entry added by `0a9e79c` was keyed `%d`
(`Resources/Localization/vi.lproj/Localizable.strings:375` in the base commit).
The lookup key is `Fixed %lld extensions.`, so the entry was dead and Vietnamese
users read the clause in English.

Verified rather than assumed, with the toolchain:

```
$ swift -e 'print(String(describing: LocalizedStringResource("Fixed \(3) extensions.")))'
KEY: LocalizedStringResource(key: "Fixed %lld extensions.", …
```

Every other `Int` count in that table is `%lld` (`:13`, `:64`, `:89`, `:105`), so
this was also inconsistent with the file. The literals gate could not catch it:
it deliberately compares keys by shape and strips format specifiers
(`scripts/test-localization-literals.sh:8`), and it passed both before and
after the fix.

Fix: key and value are `%lld` (`Localizable.strings:375`), and
`Tests/LocalizationParityTests.swift:54` now pins the exact key. A bare `%d` is
*not* banned there: `Sources/Core/ProcessSupervisor.swift:24` and
`SafariExtensionReinstaller.swift:84` really do interpolate `Int32`, for which
`%d` is correct.

### 3. The download panel's Cancel button was inert (medium, pre-existing `e6514b2`, in the code `bef16f4` tightened)

`bef16f4` moved the cancel rule into `UpdateTerminalLog.canOfferCancel` and
pinned it with a test whose comment says the panel "must not keep offering a
live-looking cancel button". The button it offers during a download did nothing:

- `Sources/UpdaterUserDriver.swift:120` — `logCancellation = cancellation`, then
  `:121` `presentLogPanel()`.
- `Sources/UpdaterUserDriver.swift:252` — `presentLogPanel` starts with
  `dismissLogPanel()`.
- `Sources/UpdaterUserDriver.swift:278-289` (base `275-282`) — `dismissLogPanel()` ended
  with `logCancellation = nil`, so the closure set one line earlier was wiped.
- `Sources/UpdaterUserDriver.swift:255` — `onCancel` reads
  `self?.logCancellation?()` at click time, i.e. nil.

The button was therefore visible (`canCancel` is true after `reset()`) and inert.
Fix: the cancellation belongs to the download, not to the panel that offers it.
The panel teardown no longer drops it (`UpdaterUserDriver.swift:278`); it is
dropped where the download ends (extraction `:141`, install `:164`), when the
user closes the floating panel (`:322`), and when the whole update session ends
(`dismissUpdateInstallation`, `:224`). No headless regression test: the defect is
in panel wiring and driving it needs a real `NSPanel` and Sparkle's delegate
cycle, which is exactly the flakiness this gate must not acquire — it is listed
under manual checks below.

### Reviewed and sound (no change)

- `f6ffee6` right-aligns origin pills by filling the row (`UserModeView.swift:1193`,
  `:1323`, `:1332`). The `contentShape` sits after the width fill, so the
  hit area covers the full row; the button's own frame grows too, so hover and
  click stay aligned with the pill.
- `bef16f4`'s panel sizing cannot produce a runaway window: `TerminalLogPanel`
  caps the log at 260 pt and forces 600 pt width
  (`Sources/Features/Shared/TerminalLogView.swift:144`, `:157`), so
  `hosting.fittingSize` is ~312 pt whatever the log length, and
  `max(fitting.height, 300)` keeps the old floor.
- `2137986` removes only branches that were unreachable at the 15.0 floor:
  `BusyMark`/`DoneMark` (`ConversionQueueView.swift:313`, `:345`), the symbol
  helpers (`MainMotion.swift:18`, `:24`), `removingSidebarToggle`
  (`SettingsWindowController.swift:174`), the VoiceOver toggle trait
  (`Theme.swift:484`). `DoneMark` dropping its `accessibilityReduceMotion`
  environment keeps behaviour: SF Symbol effects already honour Reduce Motion,
  which is what the macOS 14 branch relied on.
- `978e0a5`/`24050a3`/`2b40ab3`/`d32c019`/`7c6f00a` are CI-only. The xcresult
  upload path `.build/test-dd/Logs/Test/*.xcresult` matches the gate's default
  `DD` (`scripts/test.sh:12`), so the artifact is not an empty glob.
- `0a9e79c`'s intent change: `Outcome`/`summary` are pure and pinned
  (`Tests/ResignShortcutOutcomeTests.swift`), `ProvidesDialog` composes with
  `ReturnsValue<Int>`, and `FixAllPathParityTests` was updated at every call site
  (no other caller of `ResignShortcut.run` exists in `Sources/`).

## TESTS

Run on `main` after the three fixes, all from the repo root:

| Gate | Result |
|---|---|
| `bash scripts/test.sh` | `all green`, exit 0 — **984 tests, 0 failures** (37.9 s), then appcast writer, release dry run, re-sign refusal sweep, copy tables (550 keys), localization literals (107 literals / 373 vi keys), batch-test picker |
| `swift test --package-path Engine` | **316 tests, 0 failures**, 3 skipped |
| `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (550 keys)` |
| `xcodegen generate` | tree clean afterwards (no `.xcodeproj` diff) |

New tests, all inside the gate run above:

- `Tests/ConversionQueueFlowTests.swift` — `testAFullyDeliveredBatchLeavesOneCelebrationToTake`,
  `testAPartialBatchLeavesNoCelebrationToTake`,
  `testARetryThatDeliversTheRestEarnsTheCelebration`,
  `testDismissingABatchDropsItsCelebration`. These drive a real batch through the
  existing fake harness, so they cover the flag's whole life: set on a clean
  finish, absent on a partial one, earned again where a Retry Failed delivers the
  rest, and dropped when the rows are dismissed.
- `Tests/LocalizationParityTests.swift` — `testTheFixAllResultIsKeyedAsSwiftLooksItUp`.

Two attempts at the "second batch" angle were dropped rather than kept green by
accident: a fresh batch re-asks the signing question and takes the queue only
after that answer lands, so the assertion (not the code) was wrong twice. The
retry path covers the same re-arm contract through a flow that does not park.

## OBJECTIONS

1. **`7c6f00a` silently dropped `VERBOSE=1` from CI's Test step** (added two
   commits earlier by `2b40ab3`), and removed the mirrored engine-phase command
   block. Not restored: the root cause is fixed in `project.yml`, and `-verbose`
   on every green CI run is noise. `VERBOSE=1` still works locally
   (`scripts/test.sh:24-30`).
2. **`env -i` in the Build Engine phase drops `DEVELOPER_DIR`/`TOOLCHAINS`**, so
   the phase resolves the toolchain through `xcode-select` rather than the Xcode
   running the build. Left alone: CI is green and both agree in a normal setup,
   while re-adding `DEVELOPER_DIR` with `:?` would fail where Xcode does not
   export it. It would only diverge for a developer who overrides the toolchain
   per project.
3. **A delivered batch's burst waits if something else owns the column.** If the
   batch finishes while, say, a store download is in flight,
   `panelTakesColumn` keeps the panel away and the celebration plays when it
   finally appears. That is deliberate — the alternative is firing into a panel
   nobody can see, which loses it entirely — but the burst can then be minutes
   late.
4. **`String(localized:)`'s `%lld`/`%d` mismatch is still not gated.** The
   literals gate strips format specifiers on purpose, and a shape-aware rule
   would need the argument type per interpolation (`Int` → `%lld`, `Int32` → `%d`),
   which a regex over 107 literals cannot know. One pinned key plus this report
   is the cheap half; a type-aware gate would be its own change.
5. **`"Fixed 1 extensions."` is ungrammatical.** Not changed: the same pattern
   ships in `"Exported %lld extensions."`, and fixing plurality means new copy
   variants in both tables for every count string — out of scope for a bugfix.
6. **Failure clauses are joined with a space and carry no trailing period**
   (`"OneTab failed: not registered"`). Left as authored and as tested, since the
   intents-speech wording was an explicit decision in `0a9e79c`.
7. **`DoneMark`'s rewritten comment** ("Reduce Motion skips the bounce") reads as
   if the code checked `reduceMotion`; it does not, because SF Symbol effects
   already honour it. Accurate as written, so untouched.
8. **`2137986`'s README edit** drops the hard-coded test counts. Kept: this report
   would otherwise make them stale on every run.

## Manual checks a human still has to do

Headless runs cannot see any of these.

1. **Batch celebration.** Convert a batch that delivers every item and watch the
   header: the title should stamp in and the confetti play once. Then confirm the
   reverse for a batch with one failure (no burst, title normal), and that
   re-opening the panel after the burst (start a single conversion, let it end,
   come back to the batch rows) does **not** replay it.
2. **Reduce Motion.** With Reduce Motion on, the burst must not appear at all and
   the header title must be visible immediately, on both a clean and a partial
   batch.
3. **Sparkle cycle.** Check an update: Cancel during the download must actually
   cancel (`logCancellation` now survives presentation); the button must vanish at
   "extracting" and "installing"; Done and the panel's close button must behave.
   This is finding 3, which has no automated test.
4. **Shortcuts dialog.** Run "Re-sign Extensions That Need Attention" with at
   least one extension that cannot be repaired: the spoken dialog must name each
   failed extension with its error, and the Vietnamese rendering must say
   "Đã sửa N tiện ích." with the real count (finding 2).
5. **Pill alignment** from `f6ffee6`: rows with long and short names, and native
   rows, must share one right edge in the recent list.
