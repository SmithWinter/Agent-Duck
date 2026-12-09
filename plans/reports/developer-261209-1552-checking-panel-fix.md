# Developer report — menu-bar update check no longer blocks

## Outcome

`showUserInitiatedUpdateCheck` no longer runs anything modally. With a key window
the checking alert is still a sheet; without one it is now a floating,
key-capable, borderless panel that is presented and returned from immediately, so
Sparkle's appcast fetch — which starts on the line after the callback returns —
can actually begin. The check's own terminal callback dismisses whichever scene
is up.

Files changed (only these two):

- `Sources/UpdaterUserDriver.swift`
- `Tests/UpdaterCheckAlertTests.swift`

## What changed in the driver

- **No-window branch of `showUserInitiatedUpdateCheck`.** It now reads
  `guard let window = NSApp.keyWindow else { presentCheckProgress(cancellation:); return }`
  and the windowed tail is the old sheet path verbatim: claim `checkAlert`, then
  `alert.beginSheetModal`. `presentSheet` is deleted — `showUserInitiatedUpdateCheck`
  was its only caller (the only other mention in the tree is a comment in
  `StatusItemController.swift`), so its logic folded into the two branches and the
  `alert.runModal()` / `NSApp.stopModal` pair went with it.
- **`presentCheckProgress(cancellation:)`** builds `CheckProgressPanel`, sizes it
  from its content (280...360 pt), sets the accessibility title, stores the
  panel and the cancellation, activates, centers, shows and returns.
  `Announcer.say(T("updates.checking.title"))` runs after the panel is on screen.
- **`CheckProgressPanel`** — private `NSPanel` subclass: `styleMask: [.borderless]`,
  `canBecomeKey == true`, `isReleasedWhenClosed = false`, `isOpaque = false`,
  clear background, `hasShadow`, `level = .floating`, `hidesOnDeactivate = false`,
  `isMovableByWindowBackground = true`. No titlebar, no traffic lights.
- **`CheckProgressContent`** — the panel's SwiftUI root, wrapped in
  `.withAppMode()`: `HStack` of a `ProgressView().controlSize(.small)`
  (`.accessibilityHidden(true)`) + `CopyText("updates.checking.title")`
  (`bodyStrong`, ink, 2-line limit) and a `CopyText("updates.checking.cancel")`
  button in `.raycastTertiary` with `.keyboardShortcut(.cancelAction)`. Solid
  `Theme.Colors.surface` inside `RoundedRectangle(cornerRadius: Theme.Radius.lg)`
  with a 1 pt `Theme.Colors.hairline` `strokeBorder`. Appears with
  `Theme.Motion.pick(Theme.Motion.fade, reduceMotion:reduce:)`, which is a 0.15 s
  fade, or instant under Reduce Motion.
- **Cancellation is single-shot.** `cancelCheckProgress()` takes
  `checkCancellation`, empties it, dismisses the panel, then calls Sparkle's
  closure — so a second click, or a click after the check ended, finds nothing to
  run.
- **`dismissCheckAlert()`** closes both scenes: it orders out the panel, drops the
  stored cancellation without running it (a terminal callback means the check
  finished, not that it was declined), and ends the sheet through its parent.
  Every terminal callback already funnels here, so found / not found / error /
  installed / `dismissUpdateInstallation` all take the panel down without
  cancelling.
- No new localization keys, no new tokens, no new files, no `project.yml` change.

## Tests

`Tests/UpdaterCheckAlertTests.swift` keeps the source-pinning style and now pins:

1. neither `showUserInitiatedUpdateCheck` nor `presentCheckProgress` contains
   `runModal`, the panel is shown with `makeKeyAndOrderFront(nil)`, and
   `presentSheet` no longer exists anywhere (the regression pin is named for the
   invariant: the checking scene never blocks the main thread);
2. the panel is borderless, `canBecomeKey`, and `.floating`;
3. the scene is claimed before it is presented on both paths;
4. the identity guard still sits between the sheet's click and `cancellation()`;
5. `cancelCheckProgress` claims → empties → runs the cancellation, and the panel
   routes its Cancel through it rather than the raw closure;
6. `dismissCheckAlert` takes the panel down, ends the sheet, drops the
   cancellation and never calls it.

The old `testTheCheckAlertDismissalEndsTheModalSessionToo` was replaced, because
`NSApp.stopModal` is gone with the modal branch it existed for.

### Real results

```
xcodebuild test -only-testing:VibeduckTests/UpdaterCheckAlertTests
  Executed 6 tests, with 0 failures (0 unexpected) in 0.011 s — TEST SUCCEEDED
```

```
xcodebuild test (UpdaterCheckAlertTests, UpdaterTerminationRetryTests,
                  UpdateTerminalLogTests, UpdateDeclineTests, UpdateChannelTests)
  Executed 38 tests, with 0 failures (0 unexpected) in 0.049 s — TEST SUCCEEDED
```

A wider sweep that also included `UpdaterRelaunchWaitTests` and
`UpdatePolicyTests` ran 46 tests with 0 failures.

`bash scripts/test-localization-literals.sh`: scanned 107 `String(localized:)`
literals in 146 files, 373 vi keys, every literal has a vi entry.

All runs used
`PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` as an xcodebuild
argument; `/Applications/Agent Duck.app` was left running, untouched.

## Deviations from the brief

- The brief writes `panel.accessibilityTitle(T(...))`. `NSWindow` exposes the
  accessibility title through `setAccessibilityTitle(_:)`, which is what the code
  calls.
- Sizing is two passes rather than one: the copy's ideal single-line width is
  measured first, clamped to 280...360, and the content is then rebuilt at that
  width so the measured height is the *wrapped* height. A single pass would have
  sized the panel to an unwrapped line and clipped a long copy.
- The panel presentation and the panel's Cancel live in their own private methods
  (`presentCheckProgress`, `cancelCheckProgress`) instead of inline in
  `showUserInitiatedUpdateCheck`. The panel branch has to return immediately, and
  the single-shot guard needs the cancellation stored on the driver, which the
  sheet path's inline closure cannot provide without also changing that path. The
  sheet path itself is byte-for-byte the old behaviour apart from calling
  `beginSheetModal` directly instead of through the removed helper.

## Objections and concerns

- **Stale comment in an out-of-scope file.**
  `Sources/Features/Shared/StatusItemController.swift:377` still says
  `UpdaterUserDriver.presentSheet` shows the check's alerts "on the key window
  when there is one and runs them modally on an activated app when there is not".
  The helper is gone and the no-window path is no longer modal. I left the file
  untouched because the delegation limited edits to the driver and its tests;
  suggested replacement for that comment:

  ```
  // No window is raised first: `UpdaterUserDriver` sheets the check on the key
        // window when there is one and floats a non-modal panel when there is not,
        // so a check started from the menu bar stays a menu-bar check instead of
        // pulling the user out of the app or Space they were in.
  ```

- **No live verification from me.** I did not launch a build to watch the panel
  appear, press Esc, or check for `_NSGlassEffectWindow makeKeyWindow` warnings,
  because the installed app is running and the live menu-bar reproduction belongs
  to the Tester. The source pins prove the shape of the fix, not the pixels.
- **The menu-bar path activates the app and takes key**, as the brief specifies,
  so the checking panel can receive Esc. That is a deliberate focus steal on a
  check the user just started from the menu bar, but it is scope-visible
  behaviour worth a line in the release notes if anyone asks why the app came
  forward.
- **`NSPanel` reuse.** The panel object is not cached across checks (each check
  builds a fresh one and `isReleasedWhenClosed = false` keeps it alive while the
  driver holds it). That is one short-lived panel per check, matching the way the
  log panel is built rather than the way `UndoRemovalWindow` reuses its singleton.

## Unresolved questions

None for the fix itself. The only open item is the comment in
`StatusItemController.swift` above, which needs a one-line edit outside the files
I was allowed to touch.
