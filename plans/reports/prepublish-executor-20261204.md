# Pre-publish deep review — executor report (2026-12-04)

Range: `v3.0.6-beta..HEAD` (34 commits, 79 files, +4984/-182) at HEAD `ac9363a`.
Role: DeepSeek executor per `AGENTS.md` §Điều phối đa agent — deep-review the diff
since the previous release tag, hunt bugs no test counts, fix + add a test, commit
locally only, report FINDINGS / TESTS / OBJECTIONS.

Method: every commit read with its surrounding code, in this order — download cap
(F-02), fix-all / re-sign / shortcut parity (F-01), menu-bar status item, widget
snapshot, settings export/import, UI/UX waves 1–4 motion, macOS 27 target bump,
then the invariant sweep (layering, injectable singletons, `.shared` in `body`,
localization parity, clean-room, secrets, files at `Sources/` root).

## FINDINGS

### F1 — fixed: an interrupted cross-fade left the menu-bar icon at 25 % opacity

`Sources/Features/Shared/StatusItemController.swift:86` (`apply`), `:110` (`crossfade`).

The status button cross-fades a look change by animating its opacity down to
`dipOpacity` (0.25), swapping the image in the completion handler, and animating
back. Commit `11ec994` (wave 4, QC finding F1) made a look that arrives mid-fade
take the *direct* path and bump `fadeGeneration`, so the fade's completion no
longer overwrites the newer image at the trough. That fixed the image and left the
opacity: the completion now returned **before** the fade-in, while the fade-out
animation it had already started went on driving the button to 0.25.

I verified the mechanism with a standalone AppKit probe (an `NSButton` with
`wantsLayer`, animated through `NSAnimationContext`, mid-fade interruption):

```
after starting fade-out: alpha=0.25 keys=["opacity"]
mid-fade:                alpha=0.25 keys=["opacity"]
removeAnimation("opacity"): keys=nil alpha=0.25
interrupted completion ran, but its fade-in never runs → final alpha=0.25
```

Two things that decided the fix: the layer animation is keyed `"opacity"`, and
`alphaValue` is the **model** value — it reads 0.25 the instant the fade-out
starts, not when the animation ends. So an abandoned fade leaves a real, visible
state, not a transient one.

Reachability, since this is the part that matters:

- `apply` runs on every `$look` publication. While a conversion runs,
  `MenuBarIconState` flips `pulsePhase` every 0.6 s
  (`MenuBarIconState.swift:113`), and a phase flip changes `dimmed` without
  changing `mode` or `badge` — the direct path, by design.
- A state change (mode switch, update badge appearing, `needsAttention` flipping
  after a health scan) starts an 80 ms fade-out. A pulse tick landing inside that
  window takes the direct path and inherits the abandonment. Roughly one state
  change in eight during a conversion, and the icon then stays washed out until a
  later whole fade finishes.
- Deterministic variant: Reduce Motion switched on mid-fade. The next look takes
  the direct path because of the Reduce Motion guard, the in-flight fade is
  abandoned with no animation left to restore the opacity, and nothing later does
  either.

Fix: the dip became a debt that moves to whichever look takes the button over.
`MenuBarFadeState` owns the generation and the outstanding dip; a swap that
inherits one drops the `"opacity"` animation and sets the button back to 1, and a
superseded fade writes neither the image nor a second restore (a second one would
fight the successor's fade-out). Regression test:
`Tests/MenuBarFadeStateTests.swift` (6 cases: a fade owes the dip back, a completed
fade owes nothing, a swap inherits it exactly once, a superseded fade pays
nothing, a swap after a finished fade inherits nothing, only the newest fade owns
the button). Committed as `23ae296`.

### F2 — fixed (docs): the widget target described its storage as an app group

`project.yml:262` and `Widget/ConversionWidget.swift:7`.

Both said the snapshot is "a file the app writes into the shared app group" /
"when the app group container is unreachable". There is no app group: 25 lines
below in the same target, the entitlements deliberately ship only
`com.apple.security.app-sandbox`, and `Sources/Core/WidgetSnapshot.swift:52` and
`docs/features/widget.md:32` both explain why (a group needs a provisioning
profile; the project builds unsigned and ad-hoc). A maintainer reading the target
comment would add an app group and break the signing path. Comments corrected to
the container the code actually uses. Committed as `d2a163b`.

### F3 — fixed (docs): the README's test count was wrong

`README.md:97` said "bộ XCTest (760 test)" for a gate that executes **954** test
cases (and 316 in the engine). The paragraph was rewritten in `d579ede` without
updating the number. Corrected to 954. Committed as `ffbacaf`.

### Checked and found clean (no bug, with the reasoning QC can audit)

**F-01, fix-all / re-sign claim.** The claim in `fixAll`, `resignAll` and
`runFixPlan` happens on the main actor before the first `await`, so a second click
or a shortcut landing in the same turn reads `resignBusy` true. The generation
cleanup after a timeout is right: `abandon` removes the entry and the
post-switch `==generation` guard is then a no-op, so a `timedOut` record cannot
either keep or steal a row. `withDeadline` resolves its continuation exactly once
in all four interleavings I worked through (work wins before `setTimer`, work wins
after `setTimer`, deadline wins before the work returns, deadline's sleep
cancelled by the winner); `DeadlineGate.decide` returning false on the loser is
what stops a double resume and stops the stale work task from cancelling the
timer's decision. `resignAll`'s missing `signed > 0` (which `runFixPlan` has) is
equivalent, not a gap: with a non-empty target list, `failures.isEmpty && adHoc
== 0` implies `signed > 0`.

**F-02, download cap and timeouts.** A declared length over the cap is refused in
`didReceive response` before `completionHandler(.allow)`, so no byte is written; a
body with no declared length is counted in `didReceive data` and cancelled at the
first byte past the cap; the landed file is measured again before it is moved into
place, so a chunk that slips past the counter cannot. `maxBytes` is the same
bound in all three places (`refusesDeclaredSize`, `exceedsCap`, `size <= maxBytes`)
and the tests pin both edges (`maxBytes` accepted, `maxBytes + 1` refused). Both
timeouts are sourced from the two constants and asserted to reach the
`URLSessionConfiguration`. The scratch `.part` file is removed on every failure
path, including the "turned out not to be a package" one. The continuation cannot
be resumed twice (`finished` under the lock) and cannot be lost, because a task
cancelled in the same turn answers through `answer` and the resource timeout
bounds the rest.

**Widget snapshot.** `.atomic` write plus a `read()` that returns nil on a
half-written or wrong-shaped file, so a read cannot observe a partial file and a
corrupt file cannot stop the widget drawing. The bundle-id derivation matches both
build configurations (`…vibeduck.widget`, `…vibeduck.dev.widget` — the Dev value
in `project.yml` and the Release value agree with the container names
`WidgetSnapshotStore.forWidget` builds). `noteFinishedRun` is called **after**
`history.add`, so `totalCount` can never lag the app by one on a delivered run; a
failed run writes the unchanged count with `status: .failed`, and `refreshed`
keeps that status across launches rather than turning it into a delivered one. A
launch and a finished run are both main-actor, so the two writers cannot interleave
into a lost update.

**Deployment-target bump.** Four `LSMinimumSystemVersion` entries (`Info.plist`,
`Extension/Info.plist`, and both `project.yml` properties) all say 27.0; the test
bundle is pinned to 27.0 and CI moved to `macos-27` with the comment explaining
why. No `#available` guard in `Sources/` changes behaviour at the new floor — the
`macOS 14`/`macOS 26` branches are now unconditionally taken, which is what each
one supplies when available, so leaving them is harmless rather than dead-wrong.
`scripts/release.sh` signs the widget `.appex` before the app and asserts its
sandbox entitlement survived, so the nested-bundle ordering that `--verify
--strict` needs is right.

**Invariants.** New `Core/` files use Foundation plus Core help (`AppPaths`,
`SafeName`) and reference no `Features/` type. Both new singletons
(`DockProgress`, `DetailSheetRequest`) have injectable inits; no `.shared` is read
from a `body`. No new file at `Sources/` root. `gen-copy.py --check` green (533
keys) and `test-localization-literals.sh` (in the gate) green, so the new
`String(localized:)` strings and copy keys have their vi entries. Clean-room: the
range mentions no competitor name, adds no `__viaduct*` identifier and no
`~/.viaduct` path in shipped artifacts; no secret, token or key appears.
Reduce Motion gates every new motion I found (`FailedMark`, carry fold, origin
pill, hover lift, sidebar accent line, sheet/banner/form fade, `playPulse`).

**Non-issues, deliberately not "fixed".** An imported settings file carrying a
bogus `appMode` or `signingSelection` is benign: `ModeStore` falls back to
standard for an unknown value and `SigningSelection(raw:)` reads an unknown string
as a team id that `teamArgument` then checks against the Mac's real teams, so it
resolves to a valid choice or to auto. A `pageScriptPath` from a file is the same
thing the user can type in Settings.

## TESTS

| Gate | Command | Result |
|---|---|---|
| App suite + scripts | `bash scripts/test.sh` | exit 0, **954 tests, 0 failures**, all 8 steps green (`xcodegen`, `xcodebuild test`, appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals, batch-test picker) |
| Engine | `swift test --package-path Engine` | **316 tests, 0 failures**, 3 skipped |
| Copy parity | `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (533 keys)` |
| Project drift | `xcodegen generate && git status --porcelain` | empty — no `project.pbxproj` drift after the commits |
| New suite | `MenuBarFadeStateTests` in the run above | 6 tests, 0 failures |

Both suites were run once after `23ae296` and again after the two docs commits;
the numbers above are from the final, clean-tree run.

## OBJECTIONS

1. **The visual half of F1 is not covered by a test.** `MenuBarFadeState` pins the
   hand-over, but "the button actually comes back to full opacity" is AppKit
   animation behaviour the test bundle cannot observe (`apply` short-circuits under
   `TestHost.isRunning`). I verified it with the standalone probe and by reading
   the animation lifecycle, not inside the suite. Suggested manual check before
   release: run a conversion, switch agent mode four or five times during it, and
   watch the icon for a washed-out phase.
2. **`plans/` still must be scrubbed before the repository goes public.** Out of
   this range, but it lives next to it: `plans/261106-2105-v170-ui-ux-redesign/`
   still contains `~/.viaduct/page-scripts` in three mockups and an `ia.md` line.
   `AGENTS.md` already requires the sweep; this report is the reminder.
3. **A convert-from-link that loses the busy race orphans its package.** The
   download lands in `Caches/Links`; if the queue then refuses the start, nothing
   removes it. Caches, so the system may purge it, and the failure is reported to
   the user. Left alone rather than adding a cleanup path nobody asked for.
4. **`Tests/DiagnosticsExportTests.swift:115` still defaults a fixture to
   `macOS: "14.5"`.** Fixture only, asserts the export's shape rather than a
   support claim, so it was not changed.
5. **`AGENTS.md` counts `Sources/` as 21 files; it holds 22** (`UpdaterUserDriver.swift`
   is not named in the list). Pre-existing drift at the tag too, so not from this
   range.
6. **The README's test count will drift again** with the next suite. Consider
   describing the gate without a number.

Status: DONE_WITH_CONCERNS
Summary: The range holds one real bug — an interrupted menu-bar cross-fade left the icon at 25 % opacity — now fixed with a pinned hand-over and a regression suite; two misleading widget comments and a wrong README test count were corrected, and both app (954) and engine (316) suites are green with a clean tree.
Concerns/Blockers: The fix's visible effect is AppKit animation behaviour no unit test observes (manual check suggested in OBJECTIONS 1); `plans/` still needs its pre-public clean-room scrub.
