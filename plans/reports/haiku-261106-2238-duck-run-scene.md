# Duck run scene: Agent mode suit up and suit down

Scope: `Sources/Features/AgentMode/*` only (`DuckScene.swift` is new; `DuckMark.swift`, `TransformationOverlay.swift` and `AgentModeCoordinator.swift` changed). Nothing committed, app not launched.

## What changed

- **Timeline driver.** One `DuckScene` beat list per direction, applied by `DuckMark` from a single `ContinuousClock` origin. Each beat is a `withAnimation` step at its absolute time, so a late wake-up does not shift later beats. The macOS 14 `KeyframeAnimator` suit-up path is removed; the same timeline now runs on macOS 13 and later.
- **Container transform.** `DuckPose` gained `offsetX`, `offsetY` (points), `facing` (±1, mirrors the whole mark), `lean` (degrees, applied before mirroring so a forward lean stays forward) and `squashX`/`squashY` (from the feet on footfalls). The layer animation is unchanged.
- **Overlay.** The duck starts on the first frame, off the left edge. Its run distance comes from the overlay width (`GeometryReader`), so it follows the key window or the 520 pt fallback panel. Duck height is 160 pt.
- **Sound sync.** `reveal.caf` starts at `DuckScene.landing - 0.55 s` = 1.61 s, so its thunk falls on the 2.16 s hat landing. `.stamp` and the Dock swap happen at the stamp, 2.91 s. `.suitDown` plays at the hat lift, 0.15 s.
- **Cancel.** A cancelled moment stops at once. If it still owns the pose, the pose jumps to the moment's end state without animation. The coordinator's flip-again path already tears the old overlay down and builds a new one.
- **Reduce Motion.** No run, look or lift. A single 150 ms cross-fade between plain and hat, with no spatial change. The greeting and stamp fade in at 150 ms with no scale overshoot. Sounds fire at the end of the cross-fade (see concerns).

## Timeline, suit up (ms from the start of the moment)

| Time | Step |
| --- | --- |
| 0-120 | Lean forward 4 degrees |
| 0-900 | Run in from the left edge: five hops of 180 ms (up 90, down 90), each 5% of size (8 pt). Covered share per step 36, 64, 84, 96, 100% (ease-out). Squash 1.04/0.94 at each footfall (180, 360, 540, 720, 900) |
| 900-1000 | Skid: overshoot to +12 pt, lean -6 degrees |
| 1000-1100 | Settle to centre, lean 0 |
| 1100-1200 | Turn to face left (scaleX 1 to -1) |
| 1250-1310 | Blink (close 1250-1280, open 1280-1310) during the look left |
| 1420-1520 | Turn back to face right |
| 1520-1560 | Quick glance left, 1560-1600 hold, 1600-1640 back to right |
| 1640-1760 | Pause, facing right |
| 1760-1880 | Hat fades in |
| 1760-2160 | Hat drops (gravity curve, 400 ms); body rotation -2 degrees, back to 0 by 2160 |
| 1610 | Reveal sound starts (its thunk lands on 2160) |
| 1980 | Greeting fades in |
| 2160 | Landing: squash body 1.06/0.92, hat 1.08/0.88 (bouncy) |
| 2240 | Rebound to full size (snappy) |
| 2430-2550 | Brim tips 5.5 degrees (micro spring); round eye cross-fades to sly eye |
| 2560-2860 | Shine sweep (opacity 0 to 1 at 2560, 1 to 0 at 2800-2860, offset -400 to 650 over 300 ms) |
| 2610-2910 | Ring: opacity 0.8 at 2610, fades to 0 by 2910; scale 0.4 to 1.35 |
| 2910 | CLASSIFIED stamp, `.stamp` sound, Dock icon swap |
| 2910-4510 | Hold (1.6 s), then overlay dismissed |

Scene total 2.91 s, inside the 2.6-3.0 s target.

## Timeline, suit down (ms from the start of the moment)

| Time | Step |
| --- | --- |
| 0-150 | Eye relaxes (sly to round), brim levels to 0 |
| 150 | Hat lifts 42 pt, body 0.98/1.02 (snappy). `.suitDown` sound |
| 350-500 | Tip salute: hat +15 pt x, -70 pt y, 16 degrees (bouncy) |
| 500-800 | Hat flies up and out of frame (+50, -450 pt, 35 degrees, scale 0.65); opacity 0 at 500-720 |
| 800-900 | Look left (turn) |
| 900-1000 | Hold |
| 1000-1100 | Look right (turn) |
| 1100-1160 | Hold |
| 1160-1260 | Turn to face left (exit direction) |
| 1260-1900 | Run off to the left: four hops of 160 ms, accelerating (ease-in), lean forward |
| 1900 | Duck off stage. Dock icon swap to standard |
| 1900-2080 | Overlay fades (existing 180 ms dismiss) |

Scene total 1.90 s, plus the 0.18 s fade, so visible for about 2.08 s (target 1.8-2.2 s).

## Verification

- `verify-anim.sh` (copy of `verify-app.sh`, derived data `dd-anim`, full log at `scratchpad/anim-build.log`): `** BUILD SUCCEEDED **`.
- Warnings in `Sources/Features/AgentMode/*`: 0. Errors: 0. The only warning in the log is an AppIntents metadata note from outside these files.
- Not run: the app, and any visual or audio check. The animation, lean and mirror directions and the reveal thunk alignment still need a look on a real build.

## Concerns

- **Sound sync is approximate.** The coordinator's clock and the duck's clock start in the same turn of the main actor, but the duck's `.task` may run one or two frames later. Expect the thunk to be off by about 16-35 ms, not zero. Tightening it would mean moving the reveal sound into the overlay, which the brief keeps in the coordinator.
- **Reduce Motion sound change.** Previously the stamp was silenced under Reduce Motion. Per spec.md section 7.3, sounds now fire at the end of the 150 ms cross-fade (`.stamp` for suit up, `.suitDown` for suit down), subject to the macOS UI sound setting. Suit down under Reduce Motion stays up for 1.0 s after that.
- **Project file.** `verify-anim.sh` runs `xcodegen generate`, which can rewrite `Vibeduck.xcodeproj/project.pbxproj`. That file was already modified in the working tree before this work; I did not edit it by hand.

Status: DONE_WITH_CONCERNS
Summary: Suit up now runs a 2.91 s scene (run in, look around, then the existing hat drop and stamp), and suit down runs 1.90 s (hat off, look both ways, run off left). The Debug build succeeds with no warnings in the AgentMode files; the animation and sound sync still need a look on a real run.
Concerns/Blockers: Thunk sync may be off by one or two frames (about 16-35 ms). Reduce Motion now plays its sounds at the end of the cross-fade. The xcodegen step may rewrite the project file.
