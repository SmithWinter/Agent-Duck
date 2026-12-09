# PM diagnosis — menu-bar update check stalls when no window is open

Reported live by the daily user on 3.0.13-beta (2026-12-09, ~15:36): "Khi đóng hết
cửa sổ và check for updates ở menu bar thì chạy quá lâu."

## Outcome (expected repaired behavior)

A menu-bar "Check for Updates" with no window open must behave exactly like the
windowed path: the checking UI appears, the appcast is fetched within a second, and
the check's own result (found / not found / error) dismisses the checking UI and
shows the outcome. Nothing in the checking state may block the main thread.

## Evidence

### 1. The unified log of the user's session (pid 83109, 3.0.13-beta)

- 15:36:04.142 — menu item action #1 ("Check for Updates"). Checking alert shows
  at 15:36:04.218. **No network task is created.**
- 15:36:10.823 — a button mouseUp (the user clicks the alert's Cancel). At
  15:36:10.845 a CFNetwork task is created **and canceled 4 ms later** (-999).
- 15:36:15.441 / 15:36:27.471 / 15:36:33.658 — the user picks the menu item three
  more times. Same pattern on the last attempt: alert up at 15:36:33.724, mouseUp
  at 15:36:37.990, task created at 15:36:38.012 and canceled 3 ms later.
- The only successful feed fetches from this pid outside that window were the
  launch-time automatic check (15:31:51.663 → 200 in 186 ms). `SULastCheckTime`
  was written at 15:36:37 — the end of the last aborted cycle.
- The feed itself fetches in 0.52 s / 122 KB from this machine (curl), so network
  latency is not the cause.

So during every modal checking alert, zero bytes moved. The check only began at
the moment the modal returned, and was then instantly aborted by the queued
cancellation.

### 2. Sparkle 2.10.1 source (the checkout the app builds against)

`SPUUserInitiatedUpdateDriver.checkForUpdatesAtAppcastURL:` calls the host's user
driver **synchronously on the main thread**, and starts the appcast fetch on the
line right after it returns:

```objc
[_userDriver showUserInitiatedUpdateCheckWithCancellation:...];
[_uiDriver checkForUpdatesAtAppcastURL:... inBackground:NO];
```

(Sparkle/SPUUserInitiatedUpdateDriver.m:59-74. The caller chain is
SPUUpdater.checkForUpdates → probe → dispatch_async(main) →
checkForUpdatesWithDriver → this method, all on main.)

The stock driver does not block there: it shows a small **non-modal** status
window and returns (Sparkle/SPUStandardUserDriver.m:537-560).

### 3. Our driver

`showUserInitiatedUpdateCheck` (Sources/UpdaterUserDriver.swift) presents through
`presentSheet`, whose no-window branch ends in `alert.runModal()` — which does not
return until the user answers. Therefore the appcast fetch that Sparkle starts
after the call returns can never begin while the checking alert is on screen.
The F1 fix (claim-before-present, identity guard, dismiss-on-terminal) repaired
the alert's lifecycle but kept the blocking presentation, so on this path a
terminal callback can never arrive: the check itself is queued behind the modal.

The `-spks` XPC bootstrap failures in the log are Sparkle probing for an in-flight
installer (`SPUProbeInstallStatus`) — expected when no install is running, not
part of this bug.

## Why the wave-3 gates missed it

The pinning tests for this path (`Tests/UpdaterCheckAlertTests.swift`) assert
source-text ordering (claim before present, guard before cancellation,
stopModal/endSheet in the dismissal). None of them can see "this method blocks
the main thread", and a live menu-bar reproduction was explicitly listed by QC as
a post-tag manual check. The user's report is that reproduction.

## Fix direction (delegated as wave 4)

On the no-window path, present the checking state as a floating **non-modal**
panel (same NSPanel pattern the driver already uses for the update log) so
`showUserInitiatedUpdateCheck` returns immediately and Sparkle's fetch starts
at once. Terminal callbacks dismiss the panel; Cancel still calls Sparkle's
cancellation. The windowed sheet path stays as is. Designer briefs the panel,
Developer implements, Tester verifies, QC rules; then a 3.0.14-beta ship.
