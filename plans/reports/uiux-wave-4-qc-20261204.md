# UI/UX wave 4 QC report — sheets, menu bar, sidebar, Reduce Motion sweep (2026-12-04)

Auditor: GLM 5.3 (QC, read-only). Executor report:
`plans/reports/uiux-wave-4-executor-20261204.md`. Diff audited:
`git diff f200a70..9d122c9` (six commits, nine source files, +161/−22).

Verification actually run by this audit: full diff read; `git log` with bodies;
independent re-sweep of all 113 `withAnimation` / `.animation(` / `.transition(`
sites in `Sources/`; grep of the diff for clean-room tokens, secrets and new
copy keys (all clean); `python3 -I scripts/gen-copy.py --check` (green, 533
keys); spot-read of every "safe" site the executor claimed (list below);
read of `Theme.Motion.pick` (`Sources/Design/Tokens.swift:26`), `Shake`
(`Sources/Features/Animation/Motion.swift:57`), `MenuBarIconState` pulse
cadence, `StatusItemController` install/apply/crossfade, the queue rows'
hosting, and the three sheets named in OBJECTIONS 1. The full test suite was
not re-run by QC (outside this audit's permitted commands); the executor's
948-green run stands as executor evidence, corroborated by the copy-table
check re-run here.

## Per-item verdicts

### 4.1 Sheet content transitions — PASS

Four surfaces with a real content swap got a fade-with-travel keyed to a
specific value: `ExtensionDetailSheet` (pill keyed `inspection != nil`,
loader keyed `isBusy`, note keyed `isNative`), `HealthBanner` (run line and
loader keyed `progress != nil`), `FeedbackSheet` (reason line keyed
`problem`), `CertificateExpiryDialog` (`.contentTransition(.opacity)` keyed
`shown.headline`). All gates go through `Theme.Motion.pick`, all travel is
opacity + a few points of offset/scale, entrances (`SheetEntrance`) untouched.
Keying is by Bool/text identity, not by render — the continuously updating
"Fixing n of m…" text does not retrigger anything. The three static sheets
got nothing, which is correct (OBJECTION 1).

### 4.2 Menu-bar icon cross-fade — PASS_WITH_NOTE

Verified: the status item is a deliberate `NSStatusItem` (file header
documents the click-reliability history), so no SwiftUI `contentTransition`
exists to use; the fade-through via `NSAnimationContext` is the honest
AppKit shape. Opacity only, one shot, 80/120 ms, skipped under Reduce Motion
and in the test host, first install sets the image directly (previous look
is nil), and the generation counter correctly resolves races between two
state changes. The working pulse dims through a pre-baked image
(`MenuBarMark.dimmedOpacity`), not button alpha, so the cross-fade does not
fight the breathing mark.

Note (see F1 below): the pulse's *image* swap can be clobbered if a dim tick
lands inside the 200 ms fade window. Low, cosmetic.

### 4.3 Sidebar accent line — PASS

`marked` is `mode == .agent && selected`, so the accent stays agent-mode-only
and the token (`Theme.Colors.primary`) is unchanged. The Capsule is now always
drawn in an `.overlay` (no layout effect, no hit-test surface, plain shape)
and animated with `scaleEffect(y:)` + `opacity` keyed on `marked` through
`pick(snappy)`, `accessibilityHidden(true)` kept. Under Reduce Motion the
line still eases its small scale over the 150 ms `pick` fade — that is the
repo-wide `pick` convention, not a violation.

### 4.4 Reduce Motion sweep — PASS

Independently counted 113 sites; independently verified the five fixes
(drop-target binding, health-pill colour swap, `ReadyCard` scale transition,
the two replay counters with `reduced: nil` — valid, `pick`'s `reduced`
parameter is `Animation?` with `fade` default, `nil` = instant) and the
`playPulse` early return. Spot-checked every category of the "safe" list
and found each claim true in source: `UserModeView:353,1263`,
`DuckMark:314,316` (guard) and `DuckMark:285` (beats collapsed in
`DuckScene`, which returns `crossfade`/resting poses under Reduce Motion),
`TransformationOverlay:98,106,111` (Reduce Motion early return),
`SetupView:535`, `MainCards:223,225`, `DropGlyph:50`, `Theme:244,252`
(aurora inside `if !reduceMotion`, the pre-existing loop the plan allows),
`Theme:476`, `RouteRun:53` (opacity-only fallback), `Motion.swift:91`
(`StampIn`, `settled = shown || reduceMotion`, opacity-only under Reduce
Motion), `WorkspaceGrid:142` (multi-line `pick`), `pageAnimation` /
`setupAnimation` / `bannerTransition` / `rowTransition` (all `pick`/ternary
gated), and the six `.transition(.opacity)` sites. No ungated movement left
that this audit could find.

### 4.5 Failed-row shake — PASS

`FailedMark` shakes once on appear, double-gated (the `onAppear` guard plus
`Shake` collapsing to `x = 0` under Reduce Motion). The rows live in a
non-lazy `VStack` inside a `ScrollView`, so scrolling never re-fires
`onAppear`. Amplitude 3 (vs the failure card's default 7) is proportionate
to the 13 pt mark. Not shaking the whole row is a reasonable scope call
(OBJECTION 4).

## Rulings on the executor's objections

1. **ACCEPT.** Verified: `UninstallConfirmSheet`, `AdHocGuideSheet`,
   `StoreButtonPromptSheet` contain zero conditionals and zero `@State` — a
   `.transition` there could never fire; adding one would be dead code.
   Amending the plan is the honest route.
2. **ACCEPT.** The status item is AppKit by design (the header documents why
   SwiftUI's `MenuBarExtra` was abandoned); a fade-through at 200 ms is the
   best an `NSStatusItem` offers without adding an overlay `NSImageView` and
   manual sizing — more AppKit surface than this wave should carry.
3. **ACCEPT.** A test asserting a `.transition` modifier exists would pin
   SwiftUI trivia; the real logic in this wave (`Shake`, `pick`) was not
   changed and `RevealMotionTests` already pins it. The generation counter in
   `StatusItemController` is the only genuinely new logic, and unit-testing it
   needs a live status button — marginal value; acceptable without.
4. **ACCEPT.** Mark-level shake fits the wave's scale; the row-level shake is
   a documented follow-up gated on the manual check.
5. **ACCEPT.** Warning-set comparison against base was part of the executor's
   evidence and the deprecation warnings pre-date the wave; line-number moves
   are expected.
6. **ACCEPT.** Verified the diff touches display only — no convert-flow or
   state-machine change, no new copy key, no new file, no scope creep.

## New findings (not in the executor report)

- **F1 — LOW, cosmetic: pulse tick can be clobbered mid-cross-fade.**
  `StatusItemController.apply` takes the direct-swap path (pulse dim phase)
  without bumping `fadeGeneration`. If a dim tick lands inside the 200 ms
  cross-fade window — possible when a mode/badge change happens while a
  conversion runs, since the pulse ticks every 0.6 s — the pending fade
  completion still matches its generation and overwrites the dim image with
  the state-change image. Effect: one lost dim tick, self-correcting at the
  next tick (≤ 0.6 s). Not ship-blocking; fix opportunistically (e.g. have
  the direct path bump the generation too, or compare `lastLook` at the
  trough).
- **F2 — INFO: failed rows re-shake when the batch panel is closed and
  reopened** (`onAppear` per panel lifetime). `DoneMark`'s bounce behaves the
  same way, so this is consistent with the existing pattern and arguably
  useful (the panel re-flags what needs attention). No action needed.
- **F3 — INFO: `FailedMark` (like `DoneMark`) is an unlabeled SF-symbol
  image.** The adjacent red text carries the failure reason, and the shape
  matches the pre-existing `DoneMark` pattern; consistent, no action for this
  wave. Worth a labels pass if accessibility auditing ever targets the marks.

## Constraints check

Transform/opacity only: confirmed in all five items (the menu-bar fade is
alpha only; the sidebar line is scale+opacity; sheet travel is offset/scale
joined to opacity). Reduce Motion collapses to fade or instant: confirmed.
No infinite loops introduced: confirmed (aurora/bob are pre-existing and
gated). Nothing covers content or blocks hit-testing: confirmed (overlay
accent is a plain hidden shape; FailedMark sits in the row's status line).
No new files outside layers, no new copy keys (`--check` green, no `copy(`/`
String(localized:` additions in the diff), no clean-room tokens, no secrets,
conventional commits with the required trailers, one idea per commit.

## Manual gates still open (require a human at the screen)

Pill landing in the detail sheet, the accent line moving between Settings
tabs, a menu-bar state change with the pulse running, and a failed batch row
with Reduce Motion on and off. These are the same gates the executor listed;
none is automated by this repo.

Status: DONE_WITH_CONCERNS
Verdict: SHIP
Summary: All five wave-4 items conform to the plan's constraints and the executor's claims held up under independent re-verification (113-site sweep re-checked, gates green, no clean-room or localization drift); one low-severity cosmetic race (F1) and two informational notes were found, none ship-blocking.
Remaining risks:
- F1: a pulse dim tick landing inside the 200 ms menu-bar cross-fade is overwritten at the fade trough (one lost dim tick, self-corrects within 0.6 s).
- The 948-test green run is executor evidence; QC re-verified the copy-table gate but did not re-run the full suite.
- Runtime feel — pill, accent line, menu-bar fade, failed-row shake under Reduce Motion on and off — still needs the plan's manual pass before release.
- Failed-row shake is deliberately mark-level (OBJECTION 4); if the cue reads too small at 13 pt, the row-level shake is the follow-up.
