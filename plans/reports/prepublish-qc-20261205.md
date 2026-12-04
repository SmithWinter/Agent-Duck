# Pre-publish QC report — v3.0.7-beta..HEAD (2026-12-05)

QC pass over the executor round (`plans/reports/prepublish-executor-20261205.md`).
Read-only audit: no source file was modified; the only write is this report. Test
and build numbers quoted from the executor's run were not re-executed (out of
read-only scope); every code-level claim below was re-derived from
`git show`/`git diff` of the range and from HEAD sources.

Range re-verified: 6 commits — `3ca35ae`, `6828744`, `8938ad2`, `cadcce9`,
`6aebc87`, plus the executor's report commit `c37c7a0`.

```text
Status: DONE_WITH_CONCERNS
Summary: All four executor fixes are re-derived from pre-fix code and confirmed correct on the paths I can check statically; the new tests fail against the pre-fix tables (progress/placeholder tests) and do not compile against pre-fix sources (owesLines). Finding 5's product-decision framing is accepted, with a concrete cheap improvement offered for the PM. The sweep found one unreported behavioural edge (a "Cancel download" button that outlives the download on the automatic-install path) and one cosmetic sizing mismatch; neither blocks.
```

## VERDICT per finding

1. **ACCEPT — the percent never rendered.** Re-derived: pre-fix
   `copy-sheets.json` had `"$ Downloaded {0}%`" in all four variants of
   `updates.log.progress`; `copy(_:mode:args:)` (`Sources/Design/Copy.swift`)
   applies `String(format:)`, so `{0}` is literal and the argument is dropped.
   The fix (`%@%%` in all four variants, call site passes
   `NSString(string: String(percent))`) matches how the neighbouring
   `settings.extensions.log.*` lines pass theirs. The generator's blind spot is
   real and now understood precisely: `scripts/gen-copy.py` collects
   `PLACEHOLDER.findall` per variant and only fails when the sets *differ*
   (`gen-copy.py:101-106`), so "no specifiers in any variant" passes. The
   executor's gen-copy blind-spot claim: verified. Tests
   `testProgressLineNamesThePercentInEveryMode`,
   `testSetProgressWritesThePercentIntoTheRenderedLine`, and
   `testNoCopyTableUsesBracePlaceholders` read the checked-in tables and fail on
   the pre-fix tables, pass on HEAD's (executor's green run; table contents
   re-verified by me).

2. **ACCEPT — the deferred-to-quit path lied and stuck, with one mechanism
   correction.** Re-derived: pre-fix `Updater.shouldPostponeRelaunchForUpdate`
   timeout branch only reset the poll (`git diff v3.0.7-beta..HEAD --
   Sources/Updater.swift` shows the added `showRelaunchDeferredToQuit()` call);
   the log's last line stayed "…then relaunching…" and `isRunning` stayed true.
   The fix is correct on all paths: success branch calls
   `showRelaunchPostponed(false)` (resets `postponedLogged`) then the install
   handler; timeout branch appends the `updates.log.installs_on_quit` line and
   `finish()`es, which also re-enables the panel's buttons where a panel is up.
   Correction to the executor's mechanism note: in the *update* panel the done
   button was **not** disabled during the stuck state — `UpdateLogSheet` passes
   `onCancel: log.isRunning ? onCancel : nil`, and that closure is never nil,
   so `.disabled(isRunning && onCancel == nil)` is false there. The
   disabled-while-running state exists only where cancel is absent (the
   Settings log sheet). The lying last line was the real symptom; the fix
   remains correct and needed.

3. **ACCEPT — closing the floated panel left the driver believing it was up.**
   Re-derived: pre-fix `presentLogPanel` set no delegate and had no
   `windowWillClose`; `logPanel` stayed non-nil after a user close, and
   `showInstallingUpdate`'s `guard logPanel == nil else { return }` would then
   skip the install scene's only UI. The fix (delegate + identity-guarded
   `windowWillClose` clearing `logPanel`/`logCancellation`, deliberately not
   cancelling) is correct, and the "programmatic dismissal never reaches this
   path" claim checks out: `dismissLogPanel` uses `orderOut`, not `close`.
   Not cancelling the download on close matches the app's stated philosophy
   (closing hides the scene, not the work). No headless test exists for this
   (AppKit-bound); accepted as manually verifiable.

4. **ACCEPT — the reveal task never stopped.** Re-derived: pre-fix
   `startRevealing` ran `while !Task.isCancelled` re-reading the buffer every
   50 ms, so it exited only when `isRunning` flipped — which, before fix 2, on
   the postpone-timeout path was never. The fix exits on
   `TerminalReveal.owesLines` and re-enters through
   `onChange(of: lines.count)`. Edge cases checked at HEAD: the `visible > total`
   clamp, the Reduce Motion / finished path setting `visible = total` directly,
   and in-place progress-line replacement (same line count) needing no
   re-reveal. The new test pins the helper's arithmetic; on pre-fix sources
   `TerminalReveal.owesLines` does not exist, so the test target fails to
   compile against the old code — "fails on old code" in the compile-failure
   sense.

5. **ACCEPT the framing — the product-decision read is right, and there is a
   cheap safe improvement.** Verified from HEAD: `showReady` calls
   `dismissProgress()` before its modal, so on a manual install the panel is
   gone before Sparkle can postpone; both the "waiting" line *and* the
   deferred-to-quit line from fix 2 land in an off-screen log (the executor
   scoped finding 5 to the waiting line; the deferred line shares the
   limitation). The user is not left with nothing — `showInstallingUpdate`
   falls back to the plain installing alert — but the advertised scene is
   invisible on the manual path. Re-presenting the panel inside
   `showRelaunchPostponed` does require a cancel-semantics decision, exactly as
   the executor says: `UpdateLogSheet` derives the cancel button from
   `log.isRunning` alone, so a naively re-presented panel would show a
   live-looking "Cancel download" wired to the already-spent download
   cancellation. Cheap safe improvement for the PM: add an install-stage flag
   on the driver (set in `showInstallingUpdate`, cleared on
   `dismissUpdateInstallation`/`showDownloadInitiated`), have `UpdateLogSheet`
   suppress the cancel button when it is set, and then re-present — floated,
   not sheeted, since the plain installing alert may already be sheeted on the
   key window. Still a product decision; not a QC blocker.

6. **ACCEPT (cosmetic).** The per-line `Task { @MainActor in log.append(line) }`
   hops are not order-guaranteed against the awaiting `rebuild` body's
   continuation on the main actor, so trailing markers can precede the last
   engine lines. Confirmed as a real but cosmetic ordering artefact in a debug
   sheet; agree the churn is not worth it pre-ship.

7. **ACCEPT (decision, not oversight).** `showsHealthMark` hides the mark
   *and* its `.help`/`.accessibilityLabel` on healthy foreign rows in
   `UserModeView`, so VoiceOver reads only the origin pill. The rule itself is
   defensible and the executor was right to surface it. If the PM wants the
   accessibility angle closed cheaply: keep an
   `.accessibilityLabel(status)` on the row even when the visual mark is
   hidden — spoken status without the misleading tick.

## NEW FINDINGS

**N1 — MEDIUM (unverified behaviour, needs manual check): the "Cancel download"
button outlives the download on the automatic-install path.** On
`SUAutomaticallyUpdate: true` (confirmed in `project.yml:105`) the panel stays
up through extracting/installing/postpone-waiting, and `UpdateLogSheet` derives
`cancelTitle`/`onCancel` from `log.isRunning` alone while the driver never
clears `logCancellation` after the download completes. Clicking "Cancel
download" during install/waiting then invokes Sparkle's download-stage
cancellation closure after the download has finished — behaviour unverified
(plausibly aborts the session, plausibly inert). Introduced by `6828744`,
adjacent to finding 5's product decision; suggest the PM settle it together
with the finding-5 improvement rather than shipping another blind button.
Evidence: [UpdaterUserDriver.swift:224-278](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift)
(`UpdateLogSheet` + `presentLogPanel`).

**N2 — LOW (cosmetic): `TerminalLogPanel`'s fixed 560 pt width vs the 600×420
`NSPanel`.** `presentLogPanel` creates a 600×420 panel; the SwiftUI root is
`.frame(width: 560)` and roughly 340 pt tall, so the content centres with dead
margins (~20 pt per side, more vertically). Only the sheeted/floated update
panel is affected — the Settings `.sheet` usage sizes to content. One-line fix
(560 → 600, or size the panel to fit) if the PM cares. Evidence:
[TerminalLogView.swift:151-183](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift).

**N3 — INFO: finding 2's done-button mechanism note is inaccurate for the
update panel.** See the correction under VERDICT 2. The fix itself is
unaffected.

**N4 — INFO: driver-level fixes have no headless tests.**
`showRelaunchDeferredToQuit` wiring, the `windowWillClose` cleanup, and panel
presentation are AppKit/Sparkle-bound; the new tests pin the log buffer, the
reveal arithmetic, and the copy tables. Acceptable given the manual gate, and
the executor disclosed the same blind spots.

**N5 — INFO (verified sound): thread-safety of `ConversionLog` usage.**
`ConversionLog` is `@MainActor`; every `append`/`beginAttempt` from
`ExtensionUpdater` runs in its `@MainActor` methods, and the engine's off-main
`onLine` hops via `Task { @MainActor in log.append(line) }` before touching
state. `onPublish` mutates `@Published logLines` on the main actor only. The
sweep is sequential (`for rec in due { await update(rec) }`,
`ExtensionUpdater.swift:342-345`), so `beginAttempt()` cannot clear another
record's lines mid-flight, and the ring-wrap `attemptStart` arithmetic is
sound. The only ordering weakness is the accepted finding 6.

**N6 — INFO (verified clean): sweep results.**
- `python3 -I scripts/gen-copy.py --check` re-run by QC: ok, 550 keys.
- LocalizationParityTests cover en↔vi key parity per generated table; the 10
  new keys (`updates.log.installs_on_quit`, `updates.log.progress`,
  `updates.log.waiting`, the `settings.extensions.log.*` set) are present in
  all four generated tables (10 hits each, re-grepped). No new vi string names
  the old product.
- Clean-room: no competitor name/identifier/path added to any ship artifact;
  the only occurrence in the diff is the executor report's own prose (a
  stateful record under `plans/`, not shipped). Pre-existing
  `com.viaduct.`/`~/.viaduct` interop untouched.
- Layering: `TerminalLogView.swift` in `Sources/Features/Shared/` matches the
  existing shared-component pattern there (`OriginLabel`,
  `ExternalRequestDialog`, …); no `Core/`→`Features/` or
  `Conversion/`→`Features/` reference was added; the `project.pbxproj` diff is
  XcodeGen regeneration noise (new file references only; executor's
  `xcodegen generate` → clean-tree check stands, not re-run by QC).
- Reduce Motion: `TerminalLogView` renders every buffered line, rests the
  cursor solid, and skips the reveal task entirely; `Theme.Motion.pick` is used
  for the scroll animation. No other new motion.
- No `print(`/TODO/secret tokens added in the range.

## OBJECTIONS ruling

- **"The feature claim in 6828744 is only half delivered" (executor objection
  on finding 5):** SUSTAINED, as refined above — on the manual path both the
  waiting line and the deferred-to-quit line are invisible, and the plain
  installing alert is the only UI. The executor is right that this needs a PM
  product decision, not a QC-forced patch; the cheap improvement sketched under
  VERDICT 5 (install-stage flag + floated re-present) is the smallest change
  that would deliver the claim honestly.
- **Headless-unverifiable list (rendering, sheet sizing vs 560 pt width,
  traffic-light sheet vs float, real Sparkle cycle):** SUSTAINED — QC widened
  it with N1 (cancel button past the download phase) and N2 (sizing), both of
  which need the same manual pass.
- **No version bump / changelog / release-script change:** SUSTAINED — correct
  per the brief; those belong to the PM round after this verdict.

## Remaining risks

1. Manual-verify before publish: terminal rendering and reveal pacing, sheet
   vs floated panel behaviour (incl. N2 sizing), a real Sparkle
   download/install/postpone cycle on the beta feed, and N1's cancel-past-
   download behaviour.
2. Finding 5 (+ fix 2's visibility) on the manual-install path remains an
   accepted product gap; decide before or right after publish.
3. The driver-level fixes (windowWillClose, deferred-to-quit wiring) are
   pinned only by manual verification, not tests (N4).
4. The executor's green gate numbers (972 app tests, 316 engine tests,
   xcodegen clean tree) are quoted, not re-run, per read-only scope.

Status: DONE_WITH_CONCERNS
Verdict: SHIP
