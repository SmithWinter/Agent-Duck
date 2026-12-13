# Pre-publish QC report — v3.0.8-beta..HEAD (2026-12-05)

Read-only audit of the executor pass (`plans/reports/prepublish-executor-20261205b.md`).
Everything below was re-derived from git (`git show` of the base and fix commits) and
the HEAD sources, not from the executor's prose. No source, test, or CI file was
touched; the only artifact of this pass is this report.

Range: `v3.0.8-beta..HEAD`, 14 commits, 4 of them local/unpushed
(`bd51ae8`, `809164e`, `34e1e5a`, `699c05e`). `origin/main` sits at `0a9e79c`.

## Per-finding verdicts

| # | Finding (executor claim) | Verdict | Evidence (independently checked) |
|---|---|---|---|
| 1 | Batch celebration could never play and hid the batch's closing title (high) | **PASS** | Defect re-derived: pre-fix (`0a9e79c`), the burst keyed on `.onChange(of: celebrates)` inside `ConversionQueueView`, but the panel is the *else* branch of `showsWorkspaceGrid` (`Sources/UserModeView.swift:220-227`), and `showsWorkspaceGrid` is `isRunning && itemCount > 0` (`Sources/Features/BatchConvert/ConversionQueue.swift:162`, pure rule at `:169-171`) — true for the whole run, so the view is first built only after `finish()` already flipped the batch, `.onChange` sees a baseline of `true`, never fires. `StampIn` really renders nothing at `shown == false` (`.opacity(shown ? 1 : 0)`, `Sources/Features/Animation/Motion.swift:90`), so the title gated on the same flag was lost while the subtitle stayed. Fix verified at HEAD: `isCelebrationPending` set only in `finish()` from the pure rule (`ConversionQueue.swift:481`), cleared by `dismiss()` (`:344`) and `launch()` (`:359`), consumed exactly once by `takeCelebration()` (`:152-155`); the panel takes it in `onAppear` before the Reduce Motion guard (`ConversionQueueView.swift:63-65`) and the stamp is released by the same hand-off (`stampShown = !queue.isCelebrationPending`, `:30`). All statically checkable lifecycle paths hold: partial batch → not set; retry re-arm via `launch` + `finish` (`retryFailed` at `:314-326` routes through `launch`); dismiss drops it; Reduce Motion consumes without burst (and cannot replay when toggled later). |
| 2 | Vietnamese fix-count entry keyed `%d` never resolved (medium) | **PASS** | Defect re-derived: `0a9e79c` added `"Fixed %d extensions."` (confirmed via `git show 0a9e79c:Resources/Localization/vi.lproj/Localizable.strings`, line 375 at the time); the caller interpolates `fixed: Int` (`Sources/Features/Shortcuts/VibeduckIntents.swift:148`). Independently verified with the toolchain, not assumed: `LocalizedStringResource("Fixed \(n) extensions.")` with `n: Int` reports key `Fixed %lld extensions.`, while an `Int32` interpolation reports `exit status %d` — so the entry was dead and the bare-`%d` ban would have been wrong. Fix at HEAD keys and values `%lld` (`Resources/Localization/vi.lproj/Localizable.strings:375`); the legit `Int32` entries (`"exit status %d"` `:327`, `"ditto exited with %d."` `:326` — both fed from `ProcessResult.exitCode: Int32`, `Sources/Core/ProcessSupervisor.swift:24`) are correctly untouched. |
| 3 | Download panel's Cancel button was inert (medium, pre-existing) | **PASS** (static) | Defect re-derived in the parent commit (`809164e`): `showDownloadInitiated` stored the closure (`:120`) then called `presentLogPanel()`, whose first line is `dismissLogPanel()`, which ended with `logCancellation = nil` (`:278-281`); the button reads `self?.logCancellation?()` at click time (`:252`) — nil, so a visible button did nothing. Fix at HEAD: the panel teardown no longer drops the closure (`Sources/UpdaterUserDriver.swift:278-288`); it is cleared where the download ends (extraction `:141`, install `:164`), when the floating panel is closed (`windowWillClose`, `:322`), and at session teardown (`dismissUpdateInstallation`, `:224`). Gating cross-check: the sheet only offers cancel while `canOfferCancel = isRunning && canCancel` (`:345`), and every `setCanCancel(false)` transition coincides with a closure drop, so no panel can present a cancel wired to a spent closure. No automated regression test — panel wiring needs a real `NSPanel` + Sparkle cycle; correctly listed as a manual check. |

## New tests — do they exercise the fixed behavior?

- `Tests/ConversionQueueFlowTests.swift` (added in `bd51ae8`): four flows drive real
  batches through the existing fake harness and pin the flag's whole lifecycle —
  set on a clean finish (`:486-504`), absent on a partial one (`:508-518`), re-earned
  when Retry Failed delivers the rest (`:522-546`), dropped on dismiss
  (`:550-561`). They would catch any regression in that lifecycle. They cannot run
  against the pre-fix code (the API is new — that is inherent to "the signal has to
  live in the queue"), and the *view-side* wiring (`onAppear` take, stamp release)
  remains untested; that gap is the manual check below.
- `Tests/LocalizationParityTests.swift:49-59` (added in `809164e`): pins the exact
  `%lld` key and that the value spells the same specifier. This is the right cheap
  gate for the one entry; a type-aware rule for the whole table would be its own
  change (executor objection 4 — agreed).
- `Tests/ResignShortcutOutcomeTests.swift` (added in `0a9e79c`, in range): pure
  wording pins for the spoken dialog; `Tests/FixAllPathParityTests.swift` was
  updated at every call site of `ResignShortcut.run` (grep confirms no other caller
  in `Sources/`).

## Sweep of the whole range

Checked every commit `v3.0.8-beta..HEAD`, not just the executor's four.

- **Layering (Features → Conversion → Core, one-way):** no `Sources/Core/`,
  `Sources/Conversion/`, or `Sources/Design/` file is touched in the range. All
  source changes live in `Features/` and the pre-existing root files
  (`UserModeView.swift`, `SettingsView.swift`, `Theme.swift`,
  `SettingsWindowController.swift`, `UpdaterUserDriver.swift`), which already
  reference `Features` types. No new reverse reference introduced. PASS.
- **Singletons:** no new `static let shared` / `.shared` definition anywhere in the
  diff (`ExtensionHealthMonitor.shared` / `BulkActions.shared` uses are pre-existing
  call sites in unchanged lines). PASS.
- **Secrets:** diff scan for key/token/secret/password/private-key patterns finds
  nothing (only a `celebrateToken: UUID` view-state variable and report prose).
  `sparkle-private-key.txt` remains untracked. PASS.
- **Clean-room (Viaduct):** `git diff v3.0.8-beta..HEAD` contains zero Viaduct
  mentions. The pre-existing mentions (README, vi `Localizable.strings`,
  `CHANGELOG*`, `LegacyMigration` etc.) are the app's own former-identity/migration
  strings, all present verbatim at the tag — out of range and unchanged. No
  `__viaduct*` identifier, `~/.viaduct` path, or `SmithWinter/Viaduct-CLI` hook is
  added. PASS for this range.
- **Localization pipelines:** the range's new user-facing strings
  (`Fixed %lld extensions.`, `Nothing needed fixing.`, `%@ failed: %@`) all go
  through `String(localized:)` + `vi.lproj/Localizable.strings` — the correct
  single-variant pipeline; no new `copy()` key was added, so no `gen-copy.py` run
  was owed. Gates at HEAD: `python3 -I scripts/gen-copy.py --check` →
  `ok copy tables match the JSON (550 keys)`; `bash scripts/test-localization-literals.sh`
  → `107 literals / 373 vi keys, ok`. Latent-mismatch scan: the only remaining
  bare-`%d` vi keys (`:326`, `:327`) are fed by `Int32` (`ProcessResult.exitCode`),
  and `"The download failed with status %lld."` is fed by `status(Int)`
  (`Sources/Core/ExtensionDownload.swift:21`, `:34`) — the `%d`-vs-`%lld` class is
  otherwise clean in the current table. PASS.
- **Reduce Motion for the new animation:** the burst is double-gated (overlay
  renders only `!reduceMotion` with `celebration > 0`, `ConversionQueueView.swift:47`;
  `onAppear` returns after consuming but before animating under Reduce Motion,
  `:64-65`), and the stamp shows unconditionally under Reduce Motion
  (`StampIn(shown: stampShown || reduceMotion)`, `:38`). `2137986`'s `DoneMark` /
  symbol-effect simplifications rely on SF Symbol effects honouring Reduce Motion
  system-wide — plausible and behavior-preserving at the 15.0 floor
  (`project.yml:316`), but visual confirmation stays manual.
- **Swift 6 concurrency:** project is Swift 5 mode with
  `SWIFT_STRICT_CONCURRENCY: targeted` (`project.yml:22`, `:25`). Nothing in the
  range adds actor-hopping: `ConversionQueue` is `@MainActor` (`:78-79`), the view's
  cleanup task is `Task { @MainActor in }`, `ResignShortcut.summary` is `nonisolated`
  and pure. `UpdaterUserDriver` remains unannotated but is driven by `SPUUserDriver`
  callbacks (pre-existing pattern, unchanged isolation in range). PASS.
- **CI-only commits** (`978e0a5`, `24050a3`, `2b40ab3`, `d32c019`, `7c6f00a`):
  verified against live state — GitHub Actions is green on the pushed head
  (`0a9e79c`, run 47517024707, 4m38s) after the three red debugging runs
  (`93a19c4`, `2b40ab3`, `d32c019`) were superseded. The xcresult upload path
  `.build/test-dd/Logs/Test/*.xcresult` matches the gate's default
  `DD=$ROOT/.build/test-dd` (`scripts/test.sh:12`). The `env -i` scrub in the Build
  Engine phase (executor objection 2) is confirmed as authored; CI green is the
  empirical evidence it resolves the duplicate-output failure.
- **Test coverage gaps for behavior changes:** the two acknowledged ones stand —
  updater panel wiring (finding 3) and batch-panel view wiring (finding 1's
  `onAppear` hand-off) have no headless tests. Both are manual checks.

## Remaining risks / manual checks

1. **The 4 executor commits are unpushed and have not run CI.** `origin/main` is at
   `0a9e79c`; CI is green there, but `bd51ae8`, `809164e`, `34e1e5a` have only the
   executor's local full-suite claim (`984 tests, 0 failures`), which a read-only QC
   cannot re-verify. The PM must run `bash scripts/test.sh` (and
   `swift test --package-path Engine`) on the final tree before bumping the version.
2. **Sparkle update cycle (finding 3):** Cancel during download must actually cancel;
   the button must vanish at extracting/installing; Done and the floating panel's
   close must behave. No automated test exists by design.
3. **Celebration visuals:** a fully delivered batch must stamp the title in and play
   the burst once; a partial batch must not; a re-opened panel must stay quiet; with
   Reduce Motion the burst must be absent and the title immediate.
4. **Shortcuts dialog:** run the re-sign shortcut against at least one unrepairable
   extension — the spoken dialog must name each failure with its error, and the
   Vietnamese rendering must say "Đã sửa N tiện ích." with the real count.
5. **Pill alignment** (`f6ffee6`): long/short names and native rows must share one
   right edge in the recent list.
6. **Accepted design trade-off** (executor objection 3): a delivered batch's burst
   waits while something else owns the column (e.g. a store download), so it can
   fire late. Deliberate; a human should find the delay acceptable in practice.

## Verdict

All three executor findings are real defects, correctly diagnosed and correctly
fixed on every path a headless review can check. The sweep found no new bug, no
layering violation, no new singleton, no secret, no clean-room breach, and no
localization-pipeline violation in the range. What remains is exactly what a
read-only pass cannot close: the unpushed commits' full suite (PM step) and the
panel/animation/visual manual checks above.

Status: DONE
Summary: All three executor fixes verified PASS against independently re-derived defects (git shows of `0a9e79c`/`809164e` parents plus HEAD sources); the whole-range sweep (14 commits) found no new bugs, layering/singletons/secrets/clean-room/localization/concurrency all clean, and both read-only gates pass at HEAD (copy tables 550 keys, literals 107/373). Remaining exposure is the unpushed commits' full test suite plus the panel and animation manual checks.
Concerns/Blockers: none blocking; the four local commits have not run CI (PM must run the full suite before release), and findings 1 and 3 have view/panel wiring that only manual checks can confirm.
Verdict: SHIP
