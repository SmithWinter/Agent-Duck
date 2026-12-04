# Pre-publish QC audit — GLM 5.3 (2026-12-04)

Range audited: executor's new diff `6490c0a..HEAD` (four commits), spot-checks over
`v3.0.6-beta..6490c0a`. Executor report:
[prepublish-executor-20261204.md](prepublish-executor-20261204.md).
Role per `AGENTS.md` §Điều phối đa agent: read-only audit of the executor's fixes,
ruling on objections, SHIP/NO-SHIP verdict.

Method: every line of `c114b25` read against the whole
`StatusItemController.swift` and the animation lifecycle; the pre-fix behaviour
traced back through `e62b009`; the test suite, both docs commits, and the
executor's wider "clean" claims re-verified with cheap read-only checks
(`git diff`/`grep`, `gen-copy.py --check`, an independent test-method count).
No builds were run by QC; the executor's green suite runs are cited, not
re-executed.

## Per-finding verdicts

### F1 — an interrupted cross-fade left the menu-bar icon at 25 % opacity. Verdict: PASS

`c114b25`, [StatusItemController.swift](../../Sources/Features/Shared/StatusItemController.swift).

**Mechanism claim verified.** `e62b009` made a look arriving mid-fade bump
`fadeGeneration` on the direct path but left the opacity alone: the abandoned
fade-out's layer animation (key `"opacity"`) kept driving the presentation to
the trough, its completion now returned before the fade-in, and the animator
proxy had already written the *model* `alphaValue` to `0.25` the moment the
fade-out started. Nothing on any later path restored it. The executor's probe
transcript is consistent with AppKit's documented behaviour (animator proxy sets
the model value immediately; the implicit animation only shapes presentation),
so the bug was real and reached roughly one state change in eight during a
conversion, plus deterministically via Reduce Motion toggled mid-fade.

**Every restore path walked through against the code:**

- State-change fade completes: `claimForFade` owes the dip, `complete` matches
  the generation, writes the image, fades back in, debt settled. Correct.
- State-change fade superseded by another crossfade: the older `complete`
  mismatches, writes neither image nor a competing fade-in; the newer fade owns
  the dip. Correct — this is also why a stale fade-in can never fight a
  successor's fade-out.
- Pulse tick during fade-out: `claimForSwap` inherits, `restoreOpacity` drops the
  `"opacity"` animation and sets `alphaValue = 1`, then the newest look's image
  lands. Correct.
- Pulse tick during fade-in (post-trough): the completed fade already cleared
  `dipOwed`, so the swap writes the image and leaves the running fade-in to
  settle at 1 — no double restore. Correct.
- Reduce Motion toggled mid-fade: the next look takes the direct path, inherits,
  restores; if no further look ever arrives, the fade's own completion still
  restores. Correct both ways.
- First install: the sink's first publish is not a state change, nothing is
  owed, no restore fires. Correct.
- TestHost: `crossfade` never runs under tests, so `dipOwed` is never true and
  `restoreOpacity` never executes; the bookkeeping calls are pure value-type
  mutations. Correct.

**New-race check.** All `fade` mutations happen on the main thread (Combine
sink, AppKit completion under `assumeIsolated`, `@MainActor` controller), so
there is no interleaving window. A superseded fade writes no image and no alpha
(pinned by `testASupersededFadeWritesNothingAndPaysNothing`); a second restore
is impossible because `claimForSwap` clears the debt it returns (pinned);
`restoreOpacity` removes only the `"opacity"` key, so it cannot kill the update
bounce (`"updateBounce"`, transform-only). No new race found.

Cosmetic note, not a defect: an interrupted dip now snaps opacity to 1 instead
of settling — within an 80 ms window that reads as the swap itself.

### F2 — widget comments described an app group that does not exist. Verdict: PASS

`2c0da92`. Both comment fixes (project.yml target header,
[ConversionWidget.swift](../../Widget/ConversionWidget.swift)) now describe the
widget's own sandbox container, which is exactly what
[WidgetSnapshot.swift](../../Sources/Core/WidgetSnapshot.swift) and
[docs/features/widget.md](../../docs/features/widget.md) already documented,
and what the sandbox-only entitlements 25 lines below the target enforce.
Comment-only; no behaviour change; the corrected text matches the code.

### F3 — README test count was wrong. Verdict: PASS

`136cf9f`. Independently counted: `grep -rc "func test" Tests/` sums to **954**
test methods across 89 files — the README's new number is exact, not just taken
from the executor's run log. The engine's 316 is the executor's reported figure
(not re-run by QC).

## Spot-checks on the wider range `v3.0.6-beta..6490c0a`

- **Clean-room (shipped artifacts): PASS.** Nothing added in the range mentions
  the competitor in `Sources/`, `Extension/`, `Widget/`, `Resources/`,
  `scripts/`, `README.md`, `docs/`; no `__viaduct*` identifier exists in
  `Extension/`; no `~/.viaduct` path exists in `docs/`. The `viaduct` tokens
  that do exist in shipped code (bundle-prefix migration in
  `ConversionRequest`/`ExtensionRecovery`/`LegacyMigration`, legacy identifier in
  `SafariExtensionReinstaller`, log parsing in `LogRedactor`/`CompatibilityCheck`)
  all exist verbatim at the tag and are this app's own legacy/migration story,
  not range additions.
- **Secrets: PASS.** No key, token, credential or private-key pattern appears
  in the range's added lines.
- **Localization parity: PASS.** `python3 -I scripts/gen-copy.py --check` →
  `ok copy tables match the JSON (533 keys)`, run by QC directly.
- **Layering: PASS.** The range's new `Core/` files (`AppSettingsSnapshot`,
  `ExtensionDownload`, `WidgetSnapshot`) import Foundation only; no line added
  under `Sources/Core` or `Sources/Conversion` references a `Features/` type.
- **Sources root: PASS_WITH_NOTE.** 22 files, none added in the range. The
  count drift versus `AGENTS.md`'s 21 is Objection 5, pre-existing at the tag.
- **XcodeGen drift: PASS.** Every `PBXFileReference`/`PBXBuildFile` change in the
  range's `project.pbxproj` maps one-to-one onto the range's added files (17
  Swift files plus the widget target); no orphan entries, consistent with a
  clean regeneration. QC did not re-run `xcodegen generate` (it writes into the
  tree); the executor's empty-`git status` claim is consistent with this diff
  shape.
- **F-01 spot-check: PASS.** In `BulkActions`, `bulkStatus` — the sole source of
  `resignBusy` — is set synchronously before `Task { … }` in both `resignAll`
  and `fixAll`, so a second click in the same turn reads the run as claimed.
  Matches the executor's reasoning.

## Objection rulings

1. **The visual half of F1 has no test — ACCEPT.** `apply` short-circuits under
   `TestHost`, so the restore is AppKit animation behaviour the suite cannot
   observe; the probe plus the lifecycle reading is the right verification, and
   the suggested manual check (switch agent mode several times during a
   conversion and watch for a washed-out phase) should be done before release.
2. **`plans/` needs its pre-public scrub — ACCEPT.** Confirmed, and broader
   than the three mockups named: at least ten `plans/` files carry the token
   (also `261108-2316-engine-flow/*` JSON/HTML). Out of the shipped range, so
   no effect on this verdict; it gates going public, not this release.
3. **Orphaned package in `Caches/Links` on a lost busy race — ACCEPT.**
   Mechanism verified: a validated package is moved into place and only an
   invalid body is cleaned up; a start refused after a successful download
   leaves the file. Caches is purgeable and the failure is reported; LOW, and
   adding an unrequested cleanup path in a pre-publish pass would be scope
   creep.
4. **`DiagnosticsExportTests` fixture defaults `macOS: "14.5"` — ACCEPT.**
   Fixture-only, the test asserts the export's shape, and nothing under test
   claims a support floor. Not changed, correctly.
5. **`AGENTS.md` says 21 root files, there are 22 — ACCEPT.** Verified:
   `UpdaterUserDriver.swift` exists at the tag and is missing from the list.
   Maintainer-doc drift, pre-existing; fix in a docs pass, not a ship blocker.
6. **The README count will drift again — ACCEPT.** 954 is exact today (QC
   counted it); a hard-coded count is guaranteed to rot. Describing the gate
   without a number — or deriving the number from the suite — is the right
   next docs change, and does not gate this release.

## New QC findings

- **QC-N1 (INFO, pre-existing):** if Reduce Motion is switched on mid-fade and
  no further look arrives, the in-flight completion still runs its 120 ms
  fade-in — a residual opacity ease under Reduce Motion. The sequence started
  while RM was off and is opacity-only; defensible, and `c114b25` neither
  introduced nor worsened it.
- **QC-N2 (INFO):** `restoreOpacity` snaps mid-dip opacity to full instead of
  settling — a sub-80 ms visual pop on interrupt, consistent with the "one
  shot" design comment. No action.
- **QC-N3 (LOW, pre-existing):** `Sources/Features/Advanced/AdvancedConversionSettings.swift:53`
  defaults `pageScriptsPath` to `~/.viaduct/page-scripts` in shipped code. It
  is engine interop, not a guide, so the AGENTS.md rule as written does not
  forbid it — but the pre-public clean-room sweep should consciously pass over
  it and confirm it stays, so the scrub decision is recorded rather than
  discovered later.

## Verdict

The fix is correct on every path QC could construct, introduces no race, and
is pinned where pinning is possible; the two docs fixes say what the code says;
the range's invariant sweep holds under independent re-checking. The executor's
test evidence (954 app + 316 engine, green; clean tree) is consistent with
QC's independent counts where re-verified.

Status: DONE
Verdict: SHIP
Summary: The interrupted-cross-fade fix is sound on all paths with no new races, both docs corrections match the code (QC independently recounted 954 tests), and every clean-room, localization, layering and drift spot-check on the range passed; the six objections are all accepted as residual, non-blocking risks.
Remaining risks:
- The visual restore is verified by probe and reading, not by a suite test — run the manual icon check from Objection 1 before release.
- `plans/` still needs its clean-room scrub before the repository goes public (Objection 2, plus QC-N3's in-code `~/.viaduct` default to consciously confirm).
- `AGENTS.md`'s root-file list (21 vs 22) and the README's hard-coded test count are both guaranteed to drift again (Objections 5 and 6).
- QC did not re-run the app or engine suites; the green results are the executor's runs, cross-checked by an independent method count.
