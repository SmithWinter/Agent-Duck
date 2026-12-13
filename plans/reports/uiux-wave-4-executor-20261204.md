# UI/UX wave 4 executor report — sheets, menu bar, sidebar, Reduce Motion sweep (2026-12-04)

Plan: `plans/261204-0000-uiux-wave-4/plan.md`, items 4.1-4.5.
Base: `f200a70` (main). All work is local on `main`; nothing pushed, no PR.

## Commits

| Item | SHA | Subject |
|---|---|---|
| 4.1 | `1dfda7e` | feat(ui): fade content swaps in the detail sheet, health banner and report form |
| 4.2 | `18a2a04` | feat(menubar): cross-fade the icon when its state changes |
| 4.3 | `27b1da7` | feat(settings): animate the sidebar's agent-mode accent line |
| 4.4 | `269eb01` | fix(motion): gate the remaining hard-coded animations through Reduce Motion |
| 4.5 | `eea8def` | feat(batch): shake a warning mark onto a row that failed |
| report | (this commit) | docs(reports): wave-4 executor report |

Nine source files touched, `+161 / -22`. No new source files, so
`Vibeduck.xcodeproj` needed no regeneration (checked: `xcodegen generate` leaves
the tree clean). No new user-facing strings, so both localization pipelines are
untouched. No new singleton, no new dependency-in-body, no competitor name, no
secret.

## FINDINGS

1. **4.1 — content transitions, where a swap actually exists.** The plan named
   seven surfaces; four of them have no dynamic content, so adding a transition
   there would have been dead code and I left them alone (see OBJECTIONS 1).
   Three do swap content in normal use, and each now enters with a fade plus a
   few points of travel, `reduceMotion ? .opacity : …`:
   - `ExtensionDetailSheet` — the health pill (inspection resolves off-thread),
     the re-sign `PercentLoader`, and the native-host note. Keyed on
     `inspection != nil`, `isBusy` and `isNative`; the sheet entrance
     (`SheetEntrance`) is untouched.
   - `HealthBanner` — the "Fixing n of m…" line and its loader appear when Fix
     all starts and leave when it ends; keyed on `progress != nil`.
   - `FeedbackSheet` — the reason line a failed send writes beside the buttons;
     keyed on `problem`.
   - `CertificateExpiryDialog` — the headline and detail cross-fade
     (`.contentTransition(.opacity)`) because the certificate can move from
     "expiring" to "expired" while the sheet is up; keyed on the headline text.
2. **4.2 — the status item is AppKit, not SwiftUI.** The plan suggested
   `contentTransition(.opacity)` / symbol replace "for image", but the menu-bar
   mark is an `NSImage` assigned to an `NSStatusBarButton`
   (`StatusItemController`, deliberately an `NSStatusItem` so AppKit presents
   the menu — see the file's header comment). There is no SwiftUI view to carry
   a content transition, so the cross-fade is an `NSAnimationContext` fade
   through 25 % opacity with the image swapped at the dimmest point: 80 ms out,
   120 ms in, one shot, opacity only. It applies only when the *state* changes
   (mode or badge); the working pulse's dim phase still swaps straight, so the
   breathing mark is exactly as it was. Skipped under Reduce Motion and in the
   test host. A generation counter makes a look arriving mid-fade win, so a
   rapid click of two badges cannot leave a stale image. First install sets the
   image directly, so the icon does not fade in at launch.
3. **4.3 — the sidebar accent line genuinely did not animate.** The teal line
   in agent mode was inside `if marked`, so it was inserted and removed whole.
   It is now always drawn and scaled away (`scaleEffect(y:)` + `opacity`),
   keyed on `marked`, so the line grows out of the row as the selection moves.
   Token unchanged (`Theme.Colors.primary`), standard mode still relies on the
   system's own selection highlight.
4. **4.4 — sweep result: 113 sites, no ungated movement left.** Every
   `withAnimation`, `.animation(` and `.transition(` in `Sources/` was read.
   Five were genuinely ungated and are fixed: the drop-targeting binding
   animation, the extension health pill's colour swap, `ReadyCard`'s
   `.scale(scale: 0.92)` transition (now `.opacity` under Reduce Motion), and
   the two failure/bounce replay counters in the main window; the health
   banner's pulse also skips its (inert) animation transaction now. The 19 sites
   that still carry no inline gate are each safe, and the reason is in the code:
   - guarded by an enclosing `guard !reduceMotion` / `if !reduceMotion`:
     `UserModeView:353,1263`, `DuckMark:314,316`, `SetupView:535`,
     `MainCards:223,225`, `DropGlyph:50`, `Theme:244,252,476`,
     `ConversionQueueView:297,325`;
   - `TransformationOverlay:106,111` sit behind the Reduce Motion early return;
   - `DuckMark:285` applies beats `DuckScene.beats(…, reduceMotion:)` already
     collapsed to a single fade;
   - `StampIn` (`Motion.swift:91`) resolves `settled = shown || reduceMotion`, so
     the spring animates nothing but opacity;
   - `RouteRun:53` animates `opacity` only — the Reduce Motion fallback itself;
   - `WorkspaceGrid:142` is a multi-line `Theme.Motion.pick(…)`;
   - six `.transition(.opacity)` sites are fade-only by construction.
5. **4.5 — the failed row was the one state with no motion, so I added one.**
   A finished batch row bounces a `DoneMark`; a failed row only changed colour
   and text, even though it is the state the user must act on. It now carries a
   red `FailedMark` that shakes once as it appears (the same one-wobble `Shake`
   the single-run failure card uses, amplitude 3), still under Reduce Motion.
   I did not shake the whole row: that needs per-row animation state and would
   have meant restructuring `row(_:)` into a subview for a cue the mark already
   gives.

## TESTS

```bash
bash scripts/test.sh
# => all green, exit 0
#    Executed 948 tests, with 0 failures (0 unexpected) in 44.997 s
#    ok copy tables match the JSON (533 keys)
#    scanned 104 String(localized:) literals in 145 files; 371 vi keys -> ok
#    appcast writer / release dry run / re-sign sweep / batch picker: ok

python3 -I scripts/gen-copy.py --check
# => ok copy tables match the JSON (533 keys)

xcodegen generate && git status --porcelain
# => clean: the regenerated project matches the committed one

# warnings vs main, both from a clean build with a fresh derived data folder
git worktree add --detach /tmp/vd-wave4-baseline f200a70   # baseline build
xcodebuild clean build … | grep warning: | sort -u
# => 37 lines on main, 37 on this branch; after normalising line numbers the
#    warning sets are identical (24 distinct warnings), i.e. no new warnings.
git worktree remove --force /tmp/vd-wave4-baseline
```

Manual gates not run here (require a human at the screen, the plan already lists
them): opening the detail sheet and watching the pill land, changing Settings
tabs to see the accent line move, flipping a menu-bar badge, and running a batch
with one failure under Reduce Motion on and off.

## OBJECTIONS

1. **I did not add a transition to `UninstallConfirmSheet`,
   `AdHocGuideSheet` or `StoreButtonPromptSheet`.** All three are static: no
   conditional content, no state that changes while they are up. A `.transition`
   in them would never fire, so it would be decoration in the source and a false
   claim in the review. Their entrances are already covered by `SheetEntrance`.
   If QC wants the plan's seven-name list honoured literally, the honest change
   is to amend the plan, not to add dead modifiers.
2. **The menu-bar cross-fade is a fade-through, not a true two-layer
   cross-fade.** With an `NSStatusItem` the only animatable handle is the button
   itself, so the icon dips to 25 % and swaps at the trough. At 200 ms total it
   reads as a cross-fade, but a replacement image and the outgoing one are never
   on screen together. Doing better means an overlay `NSImageView` inside the
   status button and manual sizing, which is more AppKit surface than this wave
   should add.
3. **No new tests.** The changes are view modifiers and one AppKit fade; the
   suite has no view-structure assertions and the status item is never installed
   in the test host, so a test here would assert that SwiftUI keeps accepting
   `.transition`. `RevealMotionTests` already pins the parts with real logic
   (`stampTilt`, `DropGlyph.symbolName`), and neither was touched.
4. **The failed-row cue is on the mark, not the row** (FINDINGS 5). If the feel
   turns out too small at 13 pt, the row-level shake is the follow-up and it
   needs the `row(_:)` split into a subview.
5. **Line numbers moved** in `SettingsView` and `UserModeView`, which re-orders
   nothing but makes the pre-existing `onChange(of:perform:)` deprecation
   warnings point at new lines. Those warnings are old and untouched by this
   wave.
6. Scope was kept to the five items: no god-view refactor, no new copy key, no
   widget change, no change to the convert flow or its state machine.

Status: DONE
Summary: All five wave-4 items landed in five local commits on main: four content-transition surfaces, an AppKit cross-fade for the menu-bar state change, an animated sidebar accent line, a full Reduce Motion sweep that fixed five ungated sites, and a shake on the batch panel's failed row. The gate is green (948 tests), the copy tables match, the project regenerates with no diff, and the build's warning set is identical to main.
Concerns/Blockers: three of the plan's seven sheet names have no dynamic content and got no transition (OBJECTIONS 1); the menu-bar cross-fade is a fade-through because the status item is AppKit (OBJECTIONS 2); runtime feel under Reduce Motion is still a manual check.
