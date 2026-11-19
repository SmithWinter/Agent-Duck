# P3 report: onboarding, Welcome / Mission Briefing, Agent mode reveal

Scope: `plans/261106-2105-v170-ui-ux-redesign/implementation.md`, phase P3. Not committed. Not launched.
Build: `scratchpad/verify-p3.sh` → `** BUILD SUCCEEDED **`, zero warnings in the whole build (P3 files force-recompiled and checked).

## Files

| Area | File | State |
|---|---|---|
| Marks | `Resources/Marks/mark-plain.pdf`, `mark-hat.pdf` | new (vector, rendered from icon-plain.svg and a static hat variant of icon-layered.svg) |
| Marks | `Resources/Marks/menubar-{plain,hat}@{1x,2x}.png` | new (copied from the design silhouettes: 18x15/36x30 plain, 18x18/36x36 hat, template black+alpha) |
| Marks | `Resources/Marks/dock-{plain,hat}-1024.png` | new (duck composed on a dark squircle tile) |
| App icon | `AppIcon.icon/Assets/icon.png` | replaced: plain duck, 768x768, transparent |
| Mark view | `Sources/Features/AgentMode/DuckShapes.swift` | new: SVG path parser and the layer shapes |
| Mark view | `Sources/Features/AgentMode/DuckMark.swift` | new: `DuckMark`, `DuckArt`, `DuckPose`, `DuckLook`, `DuckPlay`, `DuckTransition` |
| Coordinator | `Sources/Features/AgentMode/AgentModeCoordinator.swift` | new: `AgentModeCoordinator`, `AgentMarks` |
| Overlay | `Sources/Features/AgentMode/TransformationOverlay.swift` | new |
| Setup | `Sources/Features/Setup/SetupView.swift` | rewritten to the setup mockups; same checks, order, and actions |
| Setup | `Sources/Features/Setup/SetupFlow.swift` | only `SetupAgainSection` changed (no longer uses `SettingsSection`) |
| Intro | `Sources/Features/Intro/IntroView.swift` | rewritten to the briefing mockups; `IntroWindow` keeps its API and fixed size |
| Copy | `Resources/Localization/copy/copy-onboarding.json` | new: 29 keys x 4 variants; `scripts/gen-copy.py` ran (322 keys in each table) |

## Entry points for the controller

### 1. Launch: `Sources/App.swift`, in `VibeduckApp.bootstrap()`

```swift
AgentModeCoordinator.shared.start()
```

Call it once on the main actor, before the first window is shown. It applies the saved mode's Dock icon without animation and then follows `ModeStore`.

### 2. Settings toggle (Settings owner)

Flipping the toggle is all that is needed. The coordinator observes `ModeStore.shared` and plays the moment over the key window (the Settings window), with sounds and the Dock icon.

```swift
Toggle(isOn: Binding(
    get: { ModeStore.shared.mode == .agent },
    set: { ModeStore.shared.set($0 ? .agent : .standard) })) { ... }
```

`AgentModeCoordinator.shared.present(in: window)` is available if a caller needs to show the moment for the current mode without a change. It is not needed for the toggle.

### 3. Menu bar (`MenuBarMark`, P4 owner)

```swift
AgentModeCoordinator.shared.menuBarImage(needsAttention: Bool) -> NSImage
```

It returns a template image: the plain silhouette in Standard, the hat silhouette in Agent mode, with a dot when `needsAttention` is true. The menu-bar label must re-read it when the mode changes, so observe `ModeStore.shared` there (for example `@ObservedObject private var modes = ModeStore.shared`). The current `VibeduckApp.menubarIcon` is static and will not update.

### 4. In-app marks (`BrandMark`, `AboutMark`, P1/P2 owners)

```swift
DuckMark(look: .followMode, size: 72)   // or any size from 16 to 256
```

`.followMode` takes the hat from `\.appMode`, so the mark follows the mode with no extra code. Use `.plain` or `.hat` to pin it. Use `play:` to animate it:

```swift
DuckMark(look: .plain, size: 200, play: DuckPlay(transition: .suitUp))
```

The `DuckMark` accessibility label is `T("mark.label")`. It has no tap target of its own.

### 5. `project.yml` (not mine: needs the folder reference)

Add under `targets.Vibeduck.sources`, next to `Resources/Sounds`:

```yaml
      - path: Resources/Marks
        type: folder
        buildPhase: resources
```

Without it, `AgentMarks` finds no files: the Dock icon falls back to the bundled plain icon, and the menu-bar silhouette is blank in both modes. Nothing else in the build is affected.

## Behaviour

- **Suit-up (ON):** `.reveal` sound at 0 s, the landing `.stamp` at 0.65 s, Dock icon swap and the `.chime` at 1.4 s. The overlay shows the greeting at about 0.5 s and the CLASSIFIED stamp at 1.4 s, and dismisses after 1.6 s more, or on tap.
- **Suit-down (OFF):** `.suitDown` at 0 s, Dock icon back to the bundled plain icon at 0.8 s, overlay dismissed.
- **Reduce Motion:** 150 ms cross-fade, no spatial moves, no blink. The sounds still play.
- **Blink:** every 6 s, 120 ms. The loop is a `.task`, so it stops when the mark leaves the view. It does not stop for a minimized or occluded window.
- **Animation:** macOS 14+ suit-up uses one `KeyframeAnimator` timeline with the spec's track times. macOS 13 uses the chained `withAnimation` sequence from spec section 8.2. Suit-down uses the chained sequence on every OS.
- **Overlay placement:** added as a subview of the key window's content, so it covers that window only. With no window, it is a borderless floating panel.

## Decisions to confirm

1. **Suit-down is not a `KeyframeAnimator` timeline.** The keyframe closure cannot branch by direction, so the single typed timeline is suit-up only. Suit-down is the same 0.8 s sequence as spec section 5, run through `withAnimation`. Tell me if you want a second animator for it.
2. **Sound mapping.** The spec has a landing thud at 0.65 s and a stamp slam at 1.4 s, but only `stamp.caf` and `chime.caf` are bundled. I used `.stamp` for the thud and `.chime` for the slam.
3. **Standard mark.** `design/mockups/briefing-welcome-std-en` draws the hat duck, but the spec says Standard shows the plain duck. The code follows the spec.
4. **Dock images.** `design/logo-transform/preview-{plain,hat}.png` are empty dark tiles with no duck, so I composed the 1024 images from the SVG marks instead. The files are worth checking against the intended look.
5. **Setup copy.** Step titles use the fixed copy keys from the mockups (for example "Apple Developer Certificate"), not the 1.6 status-dependent titles such as "Xcode is ready". The statuses are now shown as pills.

## Copy

- New keys are all in `copy-onboarding.json`: `mark.label`, `reveal.greeting.short`, `reveal.off.line`, `setup.badge.agent`, `setup.row.*`, `setup.code.account`, `setup.action.*` (xcode, account, disk, store, checking), `setup.welcome.*`, `setup.again.subtitle`.
- Reused from `copy.json`: `setup.header.*`, `setup.step.*`, `setup.action.continue`, `setup.action.skip`, `briefing.*`, `reveal.stamp.text`, `reveal.greeting.speech`, `settings.general.setup.*`.
- Regenerated with `python3 -I scripts/gen-copy.py`.

## Not touched

`Sources/App.swift`, `Sources/SettingsView.swift`, `Sources/Design/*`, `Sources/Features/Sound/*`, `project.yml`, `BrandMark`, `AboutMark`, and `MenuBarMark` were not edited, as instructed.

Status: DONE_WITH_CONCERNS
Summary: P3 builds with zero warnings. It delivers the DuckMark layers and suit-up/suit-down, the AgentModeCoordinator with its overlay, Dock icon and menu-bar silhouette, and the rebuilt setup checklist and briefing window.
Concerns/Blockers: `project.yml` needs the `Resources/Marks` folder entry (without it, the Dock and menu-bar images are missing at runtime). The mark is not run in the app (no launch was allowed), so the animation timings and the KeyframeAnimator track values were checked by reading only. The decisions above need confirming.
