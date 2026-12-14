# Wave 15 — Developer implementation report (v3.0.19)

Role: Developer. Checkout: `/Users/merlindumbledore/Projects/Vibeduck` (shared, `main`).
Brief implemented: `plans/reports/designer-261214-1605-wave15-brief.md`, concept A "Agent D Gear Bay".
Commits are **local only** — nothing pushed, no tag, no PR. No `CHANGELOG*`, no `project.yml` version bump, no appcast change.

## Scope delivered

The upgrade no longer reports as a terminal log. It is told as a scene: Agent Duck on the left,
a supply crate on the right, and the gear that travels between them, at two sizes and in seven
steps, with the log folded away under "Technical details".

Commits (oldest first):

| Commit | Subject |
|---|---|
| `acc7790f` | feat(updates): name every upgrade step in the copy tables |
| `e20d3ec2` | feat(updates): draw the upgrade as the gear-bay scene |
| `f6f31825` | feat(updates): drive the upgrade sheet from the installer callbacks |
| `83ab5901` | test(updates): pin the upgrade phases, scene and sheet |
| `eee2f3e3` | docs(updates): document the upgrade sheet and its anchors |

New files: `Sources/Features/Updates/UpdateUpgradePhase.swift`, `UpdateUpgradeScene.swift`,
`UpdateUpgradeSheet.swift`, `Tests/UpdateUpgradePhaseTests.swift`, `docs/features/updates.md`.
`Vibeduck.xcodeproj/project.pbxproj` was regenerated with `xcodegen generate` and committed with
the feature commit, so `scripts/test.sh` does not revert it.

## FINDINGS

### 1. The scene is composed from the existing mark, not redrawn

The duck is `DuckArt(pose:)` on the mark's own 768 canvas (`DuckShapes.swift` / `DuckMark.swift`),
scaled to 88 pt on the stage and 36 pt in the checking panel. Gear is drawn on that same canvas so
it scales with the duck: the visor lands on the eye at canvas (500, 294), the chevron badge on the
belly at (227, 541), the ground ring on the feet at (384, 646).

Two rounds of pixel inspection against real renders (`light`/`dark`, every phase) corrected four
things the brief alone would not have caught:

- **Crate lid hinge.** Rotating the lid about its bottom-trailing corner threw the plate *down and
  left*, across the crate, so it read as a diagonal stripe rather than an opening. The hinge is now
  the crate's top-left corner (`anchor: .bottomLeading`), so a negative angle lifts the right end up
  and away from the duck — the mouth opens and the inside stays visible at −28° (download) and
  −42° (extract).
- **Crate legibility.** At 7% wash the box vanished into the stage tile. It now carries a 10% teal
  wash, a 22% strap across the top, a 28% floor band, one rib and a 1.3 pt rim.
- **Gear landing spots.** The chevron previously landed on the mark's white arch doorway, where the
  disc disappeared and the chevron read as a keyhole; it now sits 18 pt left of centre. The third
  piece is a ground ring under the feet instead of a floating circle, and it is worn after the
  install rather than only during the extraction.
- **Visor colour.** A teal lens on a teal head is invisible at 20 × 6 pt. The lens is drawn in the
  mark's own ink (`DuckGeometry.ink` at 90%) with a white scan line, which reads at both sizes.

Also corrected: the assembly ring was centred on the duck's *box* centre instead of the head, and
the radar ping drew trimmed arcs that swept outside the stage tile; it now draws full rings that
expand from 0.45 to the frame's edge and never leave it (so the 36 pt checking badge keeps its
corners).

### 2. Choreography, as implemented (stage 168 pt)

Every item below is in `UpdateUpgradeScene.swift`; nothing from the brief was dropped.

- **checking** — two radar rings, 1.4 s easeOut each, fading 0.65 → 0; duck leans 2°; compact 36 pt
  runs the same scene, so `CheckProgressContent` no longer shows a `ProgressView`.
- **downloading** — lid opens in step with the bytes (0.2 → 1 of the −28° arc), the crate rocks 1.5°
  on the 1.1 s beat, three teal capsules ride a parabola from the crate mouth to the visor, and the
  measured bar carries the comet. `progress == nil` switches to the 32% shuttle on the same 4 pt
  track, so the block never prints a false 0% and never changes height.
- **extracting** — lid at −42°; visor, chevron and ring snap into their slots at 0.05 / 0.35 / 0.70
  of the fraction on `Theme.Motion.bouncy`; the dashed `DuckRingShape` ring turns once per 8 s.
- **installing** — hat and visor drop onto the head on
  `.timingCurve(0.175, 0.885, 0.32, 1.275, duration: 0.22)`, the body squashes to 1.05 / 0.94 and
  springs back, one 0.45 s shine crosses the mark, one ring bursts out, then the rim breathes
  0.35 ↔ 0.75 over 1.6 s while the relaunch is pending.
- **retryingQuit** — the crate wears `clock.arrow.2.circlepath` and takes one `Theme.Motion.snappy`
  tap per entry. It is a tap, not a shake: a repeated report re-enters the phase only through a
  real phase change, and `setPhase` ignores repeats.
- **waitingForWork** — `clock.fill` on a surface disc with a 15% amber tint and a hairline, breathing
  0.6 ↔ 1.0 over 1.8 s.
- **installsOnQuit** — crate shut and locked with `checkmark.circle.fill`, "ON QUIT" stamped in.
- **done** — green halo bursts once (easeOut 0.6 s) and "READY" stamps in, both one-shot.
- Under Reduce Motion: `TimelineView(paused:)`, no capsules, no ring spin, no breathing, no lean, no
  drop, no halo — every phase change is the shared 150 ms cross-fade, and `PercentLoader` still
  counts.
- VoiceOver: the whole scene is `.accessibilityHidden(true)`; `Announcer.say` fires per phase (never
  per percent); the measured bar carries `updates.progress.accessibility_label`; Done answers Return
  when it is enabled.

### 3. State and driver mapping

`UpdateTerminalLog` keeps every existing method and signature; three published values are added
(`phase`, `progressFraction`, `targetVersion`) with `setPhase` / `setProgress` / `setTargetVersion`.
`setPhase` is a no-op on a repeat and clears the measured fraction, so a step never inherits the
previous step's percentage. The driver maps every callback the brief names, plus:

- `showRelaunchPostponed(false)` returns the scene to `.installing` (the install resumes).
- `scheduleTerminationRetry` spending its budget lands on `.installsOnQuit`, matching
  `showRelaunchDeferredToQuit`: the download installs at quit, so the run is over.
- `targetVersion` is set when the user chooses install in `showUpdateFound`, cleared on decline and
  in `dismissUpdateInstallation`.

`UpdateLogSheet` is gone; `presentLogPanel` builds `UpdateUpgradeSheet` in the same
`.titled`/`.closable` panel, at the same width rule (`minimumLogPanelWidth` 420,
`logPanelWidth(content:host:)`, `max(fitting.height, 300)` floor), with the new title. The panel is
re-fitted through `onHeightChange` whenever the details fold opens or closes.

## TESTS

All run on this checkout, macOS 15 host, English-pinned test bundle.

- `xcodebuild build` — succeeds.
- Narrow: `UpdateUpgradePhaseTests` 20, `ContrastTests` 24, `UpdateTerminalLogTests` 11,
  `UpdaterCheckAlertTests` 6, `UpdaterTerminationRetryTests` 10 — **71 passed, 0 failures**.
- Full gate `bash scripts/test.sh` — **all green**:
  - `xcodebuild test`: **1219 tests, 0 failures** (the three older updater suites pass unmodified;
    `UpdaterCheckAlertTests` still pins the key-window check as a plain `NSAlert` with no
    `accessoryView`).
  - appcast writer, release dry run, re-sign refusal sweep: ok.
  - copy tables: 638 keys (610 + 28), `gen-copy.py --check` ok.
  - localization literals: 108 `String(localized:)` + 462 `copy()` literals resolve.
  - docs anchors: 640 anchors in 51 docs, 2 warnings — both pre-existing
    (`docs/adr/0001-native-engine.md:42`, `docs/specs/compatibility-model.md:17` quote
    `Sources/Core/EnginePin.swift`, a file that no longer exists; the checker already treats a
    historical record as a warning).
  - batch test picker: ok.
- New coverage in `Tests/UpdateUpgradePhaseTests.swift`: copy parity for all seven steps and the
  sheet chrome in both tables; `isSettled` / `wearsGear` / symbol / tint / `stampKey` per phase; the
  fraction clamp and the NaN/infinity guard; a step start clearing the fraction; a repeat phase not
  being a change; `reset()` starting a download with nothing measured; the target-version lifecycle;
  a source-scan of every driver callback to its phase; the panel presenting `UpdateUpgradeSheet`;
  the Cancel/Done rules and Esc; the details fold closed at 96 pt in the mono face; the Reduce Motion
  pins; the VoiceOver pins; and a layout test that hosts the sheet at every phase and asserts a
  height above the 300 pt panel floor.
- `ContrastTests` gained the pill/stamp pin: an opaque surface goes down before the 15% accent, and
  no ash or non-`...Text` accent is used as a foreground.

## OBJECTIONS

1. **Done is `.disabled(log.isRunning)`, not the old panel's rule.** The previous panel disabled Done
   only while running *and* cancel was spent. The brief specifies the simpler rule, so at
   `.installing` / `.waitingForWork` the panel has no enabled button and is closed with the window's
   close button. Flagging it because it is a behaviour change beyond the visual one.
2. **Three copy keys beyond the brief's table**: `updates.upgrade.version` ("v%@"),
   `updates.upgrade.stamp.ready` ("READY") and `updates.upgrade.stamp.on_quit` ("ON QUIT"). The
   stamps need words and the brief only names the phase block. All three follow the same rule —
   `agent` is byte-identical to `standard`.
3. **`.retryingQuit` taps once per phase entry**, not once per app session. Sparkle 2.10.1 reports
   once per install; if a future re-resolve reports twice, the second report re-enters the phase and
   taps again rather than staying silent.
4. **Snapshot limitation, not a product defect.** A windowless `NSHostingView` cannot advance
   SwiftUI animations, so the entrance state of the READY / ON QUIT stamp cannot be photographed in
   a test host; with `shown: true` the stamp renders correctly (verified visually in both schemes).
   The stamp is set on `.onAppear`, the same pattern `MainCards` and `ConversionQueueView` use in
   shipping code, and `testTheSheetLaysOutInEveryPhase` proves the sheet has real height at every
   phase including both settled ones.
5. **Batch test not run** (`docs/constraints.md` C11 does not apply): the change touches no
   transform, packaging, signing, install or register path — the engine's output is untouched. If
   the Tester judges otherwise, stop and re-route to batch-test before shipping.
6. `plans/reports/designer-261214-1605-wave15-brief.md` is still untracked. It is the Designer's
   artifact, so I left the commit to the PM rather than folding someone else's report into my
   feature commits.

Status: DONE_WITH_CONCERNS
Summary: The gear-bay upgrade scene, sheet, phase state and driver mapping are implemented as briefed, committed locally in five focused commits, with the full gate green at 1219 tests plus the copy, literals, anchors and release-script checks.
Concerns/Blockers: Done now follows the brief's simpler `.disabled(log.isRunning)` rule rather than the old panel's rule; three stamp/version copy keys were added beyond the brief's table; the READY / ON QUIT stamp's entrance cannot be photographed in a windowless test host (composition verified instead); batch-test deliberately not run because no engine output path changed.
