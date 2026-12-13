# Tester verification — menu-bar checking panel fix

Tester: Tester (independent run, this session). Date: 2026-12-09 15:55 ICT.
Tree verified: `main` at `8267756` (= `54fe1e5` + follow-up), working tree clean.
Reports read: `plans/reports/developer-261209-1552-checking-panel-fix.md`,
`plans/reports/designer-261209-1550-checking-panel-brief.md`,
`plans/reports/pm-261209-1550-menu-check-stall-diagnosis.md` (context).
All commands run by me in this session; `/Applications/Agent Duck.app` (pid 83109) was running the whole time and was not touched.

## A. Source assertions

### A1 — No `runModal` in the check entry, no `presentSheet` anywhere — PASS

`grep -n "runModal" Sources/UpdaterUserDriver.swift` returns exactly one hit, line 65, inside `activateAndRunModal(_:)` — which neither `showUserInitiatedUpdateCheck` nor `presentCheckProgress` calls (I read both function bodies; the no-window branch returns immediately after `presentCheckProgress`, and `presentCheckProgress` ends at `Announcer.say(...)`). `grep -rn "presentSheet" Sources/ Tests/` returns exactly one hit: `Tests/UpdaterCheckAlertTests.swift:44`, which is the test's own `XCTAssertFalse(source.contains("presentSheet"))` needle — no call site or definition survives in `Sources/`.

### A2 — Panel chrome, activation, centering, width clamp — PASS

`CheckProgressPanel` (private `final class`, subclass of `NSPanel`) in `Sources/UpdaterUserDriver.swift:631-654`: `styleMask: [.borderless]` (no `.titled`, no `.closable`, no `.nonactivatingPanel`), `override var canBecomeKey: Bool { true }`, `isReleasedWhenClosed = false`, `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = true`, `level = .floating`, `hidesOnDeactivate = false`, `isMovableByWindowBackground = true`. `presentCheckProgress` calls `NSApp.activate(ignoringOtherApps: true)` then `panel.center()` then `panel.makeKeyAndOrderFront(nil)`. Actual clamp values: `minimumCheckProgressWidth = 280`, `maximumCheckProgressWidth = 360`, applied as `min(max(ideal.width, 280), 360)`.

### A3 — Solid surface, no glass — PASS

`CheckProgressContent.background` is `RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous).fill(Theme.Colors.surface)` with `.strokeBorder(Theme.Colors.hairline, lineWidth: 1)`. `grep -n "liquidGlass\|ultraThinMaterial\|GlassEffect" Sources/UpdaterUserDriver.swift` returns zero hits (exit 1).

### A4 — Content, motion, dismissal — PASS

Spinner: `ProgressView().controlSize(.small).fixedSize().accessibilityHidden(true)`. Copy: `CopyText("updates.checking.title").font(Theme.Font.bodyStrong()).foregroundStyle(Theme.Colors.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)`. Cancel: `Button { CopyText("updates.checking.cancel") }.buttonStyle(.raycastTertiary).keyboardShortcut(.cancelAction)` (style defined in `Sources/Theme.swift:375,441`). Root: the hosting view's rootView is `CheckProgressContent(...).withAppMode()`. Appear: `.opacity(appeared ? 1 : 0)` animated with `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion, reduced: nil)` honoring `@Environment(\.accessibilityReduceMotion)`; `Theme.Motion.fade` is `easeInOut(duration: 0.15)` (`Sources/Design/Tokens.swift:22`). Dismissal: `dismissCheckAlert` uses plain `panel.orderOut(nil)` — no exit animation.

### A5 — Single-shot cancellation, terminal funnels — PASS

`cancelCheckProgress`: `guard let cancellation = checkCancellation` → `checkCancellation = nil` → `dismissCheckAlert()` → `cancellation()` — emptied before running, panel dismissed. The panel's `onCancel` closure is `{ [weak self] in self?.cancelCheckProgress() }`, so Cancel routes through the single-shot path. `dismissCheckAlert` sets `checkCancellation = nil` without calling it, orders out the panel, and ends a sheeted alert via `parent.endSheet(alert.window)`. All five terminal callbacks call `dismissCheckAlert()` first: `showUpdateFound`, `showUpdateNotFoundWithError`, `showUpdaterError`, `showUpdateInstalledAndRelaunched`, `dismissUpdateInstallation` — so each takes the panel down without cancelling the check.

### A6 — Windowed sheet path unchanged — PASS

The `keyWindow` branch builds the alert, claims `checkAlert = alert` with the comment "Claimed before presenting", then calls `alert.beginSheetModal(for: window)`. The completion guards `guard let self, self.checkAlert === alert else { return }` before calling `cancellation()`. No other change on this path.

### A7 — Commit footprint — PASS

`git show 54fe1e5 --stat`: exactly `Sources/UpdaterUserDriver.swift` (+191/-), `Tests/UpdaterCheckAlertTests.swift` (+117/-), `plans/reports/developer-261209-1552-checking-panel-fix.md`. No `Resources/Localization/**`, no `project.yml`, no pbxproj. The follow-up `8267756` touches only `Sources/Features/Shared/StatusItemController.swift` (the stale comment now reads "floats a non-modal panel when there is not" — accurate against the code). The `updates.checking.*` keys pre-exist in all four `.strings` tables (`en`/`vi`, `Copy`/`CopyAgent`, lines 504-505) and in `copy/copy-sheets.json` — no key changes.

## B. Test runs (commands executed this session)

### B8 — Focused suite — PASS

`xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -derivedDataPath .build/test-dd PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost -only-testing:VibeduckTests/UpdaterCheckAlertTests` (testhost id passed as an xcodebuild argument):

```
Test Suite 'UpdaterCheckAlertTests' passed
  Executed 6 tests, with 0 failures (0 unexpected) in 0.018 (0.020) seconds
** TEST SUCCEEDED **
```

### B9 — Update family together — PASS

Same command with `-only-testing` for all seven suites:

| Suite | Result |
|---|---|
| UpdateChannelTests | 9 tests, 0 failures |
| UpdateDeclineTests | 2 tests, 0 failures |
| UpdatePolicyTests | 10 tests, 0 failures |
| UpdateTerminalLogTests | 11 tests, 0 failures |
| UpdaterCheckAlertTests | 6 tests, 0 failures |
| UpdaterRelaunchWaitTests | 4 tests, 0 failures |
| UpdaterTerminationRetryTests | 10 tests, 0 failures |
| **Total** | **Executed 52 tests, with 0 failures (0 unexpected) — `** TEST SUCCEEDED **`** |

### B10 — Localization literal gate — PASS

`bash scripts/test-localization-literals.sh` (correct name, found in `scripts/`):

```
scanned 107 String(localized:) literals in 146 files; 373 vi keys
ok: every String(localized:) literal has a vi entry
```

### B11 — Test pins re-derived against current source — PASS

I read `Tests/UpdaterCheckAlertTests.swift` and re-derived each assertion against `Sources/UpdaterUserDriver.swift` as it stands now:

1. `testTheCheckingSceneDoesNotBlockTheMainThread`: neither body contains `runModal` (true — A1); `presentCheckProgress` contains `makeKeyAndOrderFront(nil)` (true); source contains no `presentSheet` (true). Holds.
2. `testTheCheckingPanelIsBorderlessAndKeyCapable`: `styleMask: [.borderless]`, `override var canBecomeKey: Bool { true }`, `level = .floating` all present (A2). Holds.
3. `testTheCheckingSceneIsClaimedBeforeItIsPresented`: `checkPanel = panel` precedes `makeKeyAndOrderFront(nil)` in `presentCheckProgress`, and `checkAlert = alert` precedes `beginSheetModal(` in `showUserInitiatedUpdateCheck` (A2/A6). Holds.
4. `testARetiredCheckingAlertCannotCancelTheCheck`: `self.checkAlert === alert` appears before `cancellation()` in the completion (A6). Holds.
5. `testTheCheckingCancellationIsSpentOnce`: in `cancelCheckProgress`, claim < drop < run, and `presentCheckProgress` contains both `checkCancellation = cancellation` and `cancelCheckProgress()` (A5). Holds.
6. `testTheCheckDismissalClosesThePanelAndTheSheet`: `dismissCheckAlert` contains `panel.orderOut(nil)`, `parent.endSheet(alert.window)`, `checkCancellation = nil`, and no `cancellation()` call (A5). Holds.

Every pin is true of the current source, not just green.

## C. Designer brief — acceptance criteria walk (criterion 12)

| Brief checkbox | Verdict | Proof (one line) |
|---|---|---|
| No-window check presents non-modal floating panel, returns immediately, fetch starts | PASS | `guard let window = NSApp.keyWindow else { presentCheckProgress(cancellation:); return }`; no modal session in either function (A1) |
| Borderless NSPanel subclass, `canBecomeKey`, no titlebar/traffic lights, `hasShadow`, `.floating`, `center()`, width 280...360 | PASS | A2; clamp constants are exactly 280/360 |
| Solid `Theme.Colors.surface` in `RoundedRectangle(Theme.Radius.lg)`, 1 pt `hairline` strokeBorder, no `liquidGlass` | PASS | A3; zero glass/material hits in the file |
| `ProgressView().controlSize(.small).fixedSize()` + `CopyText(title)` (`bodyStrong`, `ink`) + `CopyText(cancel)` (`.raycastTertiary`, `.cancelAction`) inside `.withAppMode()` | PASS | A4 |
| No new localization keys or tokens; en/vi render via `updates.checking.title`/`.cancel` | PASS | A7: keys pre-exist in 4 tables + sheet JSON; commit touches no localization/token file; gate B10 green |
| Cancel/Esc invokes `cancellation()` once and dismisses; terminal callbacks dismiss without cancelling | PASS | A5; `.keyboardShortcut(.cancelAction)` covers Esc (key-capable panel) |
| `Theme.Motion.fade` respects Reduce Motion, spinner `.accessibilityHidden`, `Announcer.say` + panel accessibility title wired, no `_NSGlassEffectWindow` warnings | PASS for source (warnings: runtime-only) | A4 covers fade/hidden/`Announcer.say`/`setAccessibilityTitle`; the warning check needs a live panel key window — not reproducible from tests, see D |
| Windowed sheet path unchanged, identical copy and invariants | PASS | A6; same `T()` keys on both paths; claim-before-present and identity guard intact |

### Reported deviations — confirmed behavior-preserving

- **Two-pass sizing**: measures the copy's single-line ideal, clamps to 280...360, then rebuilds content at that width so `fittingSize.height` is the wrapped height. Preserves the brief's intent (content-fitted panel within the clamp); strictly prevents clipping long copy.
- **`setAccessibilityTitle`** instead of the brief's `panel.accessibilityTitle(...)`: `NSWindow`'s accessibility title is set through `setAccessibilityTitle(_:)`; same behavior, correct API.
- **Private `presentCheckProgress` / `cancelCheckProgress`**: the no-window branch must return immediately and the single-shot guard needs the closure stored on the driver; the sheet path's behavior is otherwise unchanged. Confirmed by reading the code (A5/A6).

## D. Not covered by this run

- **Live menu-bar reproduction** (driving the real installed app's menu bar: click Check for Updates with all windows closed, watch the panel appear and the fetch complete, press Esc, look for `_NSGlassEffectWindow makeKeyWindow` console warnings). NOT COVERED — planned to be done by the user immediately after installing the next beta. Per constraints, I did not launch or touch the running app.
- `scripts/test.sh` full gate was not requested for this verification; B8/B9/B10 are the runs the task specified.

## Summary table

| # | Criterion | Verdict |
|---|---|---|
| A1 | No `runModal` in check entry; `presentSheet` gone | PASS |
| A2 | Panel chrome/activation/centering/clamp 280...360 | PASS |
| A3 | Solid surface, hairline, no glass | PASS |
| A4 | Content, motion, plain dismissal | PASS |
| A5 | Single-shot cancel, terminal funnels | PASS |
| A6 | Windowed path unchanged | PASS |
| A7 | Commit footprint: 3 files only | PASS |
| B8 | UpdaterCheckAlertTests: 6/6 green | PASS |
| B9 | Update family: 52/52 green | PASS |
| B10 | Localization literal gate green | PASS |
| B11 | Every test pin true of current source | PASS |
| C12 | All 8 brief checkboxes (warnings item runtime-only) | PASS |
| D | Live menu-bar reproduction | NOT COVERED (user, after next beta) |

## Unresolved questions

None blocking. The single open item is the live reproduction in D, which was explicitly out of scope for this run.

Status: DONE
Summary: All 12 verifiable criteria pass — the non-modal checking panel matches the designer brief and the developer report, 6/6 focused and 52/52 update-family tests plus the localization gate are green, and every test pin re-derives true against the current source.
Concerns/Blockers: The `_NSGlassEffectWindow` warning check and the live menu-bar behavior are runtime-only and remain for the user's post-install reproduction; nothing in the source evidence suggests a problem.
