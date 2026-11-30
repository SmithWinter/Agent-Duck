# UI/UX & Animation review — 2026-11-30

Scope: every `.animation` / `.transition` / `withAnimation` call site in `Sources/`
(66 outside `Features/Animation/`), the motion token system, and Reduce Motion
coverage. Read-only review; no code changed.

Status: DONE
Summary: The animation system is in good shape — a single token layer
(`Theme.Motion.pick(_:reduceMotion:)`) plus reusable animatable modifiers
(`Pulse`, `Shake`, `Squash`, `StampIn`, `Bob`) means nearly everything already
degrades correctly under Reduce Motion. Two low findings (list rows without
transitions, one un-gated hover spring) and four proposals.
Concerns/Blockers: none.

## What already animates (inventory)

| Surface | Motion | Reduce Motion |
|---|---|---|
| `Theme.swift` aurora background | two gradient blobs, 26 s/34 s `repeatForever` drift | gated (`if !reduceMotion`) |
| `Theme.swift` glass buttons | snappy spring on press | `pick(..., reduced: nil)` |
| `UserModeView` phase swap | `bouncy` spring on `vm.phase` | `pick` |
| `UserModeView` failure | `Shake` modifier + error sound | modifier zeroes itself |
| `UserModeView` drop / delivery | `Squash` on drop, bump on `RouteRow` | modifier zeroes itself |
| `UserModeView` route | `RouteRun` crate rides progress 0→1, dashed trail | spring → nil, fade only |
| `UserModeView` queue/workspace swap | `.transition(.opacity)` | opacity is RM-safe |
| `MainCards` done state | `StampIn` seal, halo easeOut, `ConfettiBurst` 1.1 s | confetti/halo `if !reduceMotion` |
| `MainCards` card land | `durationStandard` scale 0.8→1 | `pick` |
| `WorkspaceGrid` items | gentle on list change, snappy on `item.status`, move+opacity transitions | `pick` / ternary |
| `PhaseStepper` | snappy on current step and state | `pick` |
| `DropGlyph` | bouncy lift+tilt, squash on drop, 4.8 s bob loop | all gated |
| Agent mode (`DuckScene`/`DuckMark`/`TransformationOverlay`) | beat-driven pose, blink, stamp overlay | gated |
| `SettingsView` pages | `pageAnimation` on tab, banner transitions, row move+opacity | `pick` / ternary |
| `SettingsView` health pill | `easeInOut(0.2)` on state | fade — RM-safe |
| `HealthBanner` warning icon | `Pulse` ×3 then rest | modifier forces scale 1 |
| Menu bar icon | `MenuBarIconState` | gated |

## Findings

### F1 (low) — Extension list rows have no insert/remove transition
- `UserModeView.swift:935` `ForEach(filtered) { row($0) }`, `:1051` native rows:
  no `.transition`, so search / "needs attention" / the new origin picker make
  rows pop in and out with a jump cut.
- `SettingsView.swift:676` native rows: same. Only `extensionRow` carries
  `.transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))`.
- Fix: apply the same transition to all three `ForEach` bodies. With it, the
  origin-group sort (just added) animates as a reorder instead of a jump.

### F2 (low) — Hover spring on the drop placeholder ignores Reduce Motion
- `UserModeView.swift:1297` `.animation(.spring(0.22, 0.75), value: hovering)`
  scales to 1.06 on hover with no `reduceMotion` check.
- Fix: `Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion, reduced: nil)`.

### F3 (info, no action) — verified RM-safe raw animations
`SettingsView.swift:843` pill fade, `UserModeView.swift:79` `isTargeted` fade,
`RouteRun` visibility fade, `HealthBanner` pulse — all opacity/scale-1 under RM
via the modifiers themselves. OK.

## Proposals (priority order)

1. **Row transitions everywhere (fixes F1)** — one-line per `ForEach`, reuses the
   existing pattern. Highest feel-per-effort: search, filter and the new origin
   picker all become animated. Risk: none beyond the existing pattern.
2. **Numeric roll on count badges** — `.contentTransition(.numericText)` on the
   panel header count, summary chips, native-section count and the "ổn định"
   badge, plus `.animation(pick(gentle), value: count)`. Counts currently swap
   instantly. Cheap, RM-safe (numericText is a crossfade). `MainMotion.swift:22`
   already uses `symbolEffect` for icons, so this matches the existing language.
3. **Hover lift on recent-panel rows** — the rows are `Button`s but have no hover
   feedback; add a subtle background lift via `onHover` + `pick(..., reduced: nil)`
   (also fixes F2 in the same pass). Low risk.
4. **Origin pill crossfade** — when `installedOrigin` changes (app replaced),
   the pill text swaps instantly; wrapping `OriginLabel` in a
   `.contentTransition(.opacity)` or animating on the origin value would soften
   it. Nice-to-have; the change is rare.

Explicitly not proposed: custom sheet transitions (SwiftUI default is fine),
parallax on scroll (lists are short), more loops (aurora + bob already cover
ambient motion; avoid battery/attention cost).

## Verdict

Ship F1+F2 with proposal 1+2+3 in one small commit when wanted; the rest of the
surface is already animated and Reduce Motion is respected almost everywhere.
