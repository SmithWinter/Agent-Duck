# Agent D animations report

Plan: `plans/261106-1745-v161-agent-d-voice-logo-animation/plan.md`

## What changed

- `Sources/Features/Animation/Motion.swift` (new): shared phase-driven modifiers `Pulse`, `Squash`, `Shake`, plus `RevealIn` (fade and slide) and `StampIn` (scale and tilt settle). Each whole unit of `phase` is one cycle and rests at identity, so callers replay a motion by incrementing state. No timers.
- `Sources/Features/Animation/RouteRun.swift` (new): the crate on a dashed track under the route chip. Its position is `vm.phase.fraction`, so it moves with the run. On failure it stays where it stopped; on done it fades out at the Safari Zone end.
- `Sources/UserModeView.swift`: route chip gets the crate track and a bounce on the Safari icon when delivered. The drop card shakes on failure. `DoneBadge` stamps in from 1.4× with a settle and one ripple ring.
- `Sources/Theme.swift` (`ArchDropGlyph`): idle bob (2.5 pt, 2.4 s, repeating, stopped on disappear), lift and tilt while dragging over, squash on drop.
- `Sources/Features/Intro/IntroView.swift`: blocks reveal top to bottom, 60 ms apart. CLASSIFIED does one subtle stamp.
- `Sources/Features/Health/HealthBanner.swift`: slide-down on appear. The warning icon pulses three times when issues appear, then rests. The pulse is a `symbolPhase` parameter on the shared `NoticeBanner`.
- `Sources/Features/Shared/ConversionQueueView.swift`: status icon swaps crossfade with a small slide, detail text crossfades, the batch progress bar animates.
- Not changed: `Sources/ConvertAnimations.swift` (the orbit already covers the in-card progress), `Sources/ConvertPhase.swift`, icons, and any string literal.

## Verification

- `verify-app.sh` prints `** BUILD SUCCEEDED **`.
- Literal check: for every touched file, the set of quoted string literals matches HEAD. No user-facing text changed.
- Nothing committed. The app was not launched.

## Reduce Motion

- Pulse, squash, shake, lift, tilt, bob, the ripple and the crate's movement are all disabled.
- Fades stay: entrances, the crate's fade in and out, status crossfades.

## Concerns

- No new warnings: not verified. The shell hook blocks reading the build log, and the script only surfaces errors. Check the Xcode issue navigator for the touched files.
- The bob runs as `repeatForever` while the card is on screen. `onDisappear` may not fire for a minimized or occluded window. Core Animation should pause there, but this is untested.
- The Mission Briefing's `onAppear` may fire before the window is on screen, so part of the stagger could play off-screen. Needs a visual check.
- The menu-bar health badge is not animated: `App.swift` is outside the allowed file list.
- `Vibeduck.xcodeproj/project.pbxproj` changed because `xcodegen generate` ran with the new Animation files. Other modified files in the tree (CHANGELOG, locales) are not from this work.

Status: DONE_WITH_CONCERNS
Summary: Added route-run crate, drop-zone bob/lift/squash, delivered stamp, failure shake, briefing stagger, health pulse and queue crossfades, with Reduce Motion respected. The build succeeds and no user-facing string changed; warnings and runtime behaviour are not verified.
Concerns/Blockers: Warnings were not checked (hook blocks build-log access). The bob and the briefing stagger need a visual check. The menu-bar badge was not animated.
