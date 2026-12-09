# QC ruling — wave "menu-bar update check stalls when no window is open"

QC: mistral-large-4-0 (read-only). Tree audited: `main` at `0093705`, working tree clean.
Scope of audit: `git show 2c61e35`, `git show 0093705`, current `Sources/UpdaterUserDriver.swift`
(719 lines, read end to end), `Tests/UpdaterCheckAlertTests.swift` (133 lines), current
`Sources/Features/Shared/StatusItemController.swift:376-380`, and the four wave reports.
Every load-bearing claim below was re-derived from the source, not taken from a report.

## Verdict: SHIP 3.0.14-beta with this wave

Condition attached: the daily user's live menu-bar reproduction (all windows closed →
Check for Updates → panel appears, fetch completes in ~1 s, result alert follows; Esc
cancels once; no `_NSGlassEffectWindow` console warnings) must be run within minutes of
install and its outcome reported back. Static + test evidence is green, but the previous
beta shipped this exact blind spot and the user's report is the only reason it was found.

## Score table

| Commit | Score | Notes |
|---|---|---|
| `2c61e35` fix(updates) | OK-WITH-NOTES | Cause-aligned, behavior-preserving on the sheet path; notes = no live verification (deferred to user, accepted below) and deliberate focus steal on activate |
| `0093705` docs(updates) | OK | Comment-only, now accurate against the code |

## Rulings (evidence re-derived)

1. **No blocking presentation on the checking path — CONFIRMED.** `runModal` appears exactly
   once in the file, `Sources/UpdaterUserDriver.swift:65` inside `activateAndRunModal`; its only
   callers are the permission/found/not-found/error/ready/installed alerts (lines 77, 165, 193,
   203, 259, 437). `showUserInitiatedUpdateCheck` and `presentCheckProgress` never reach it;
   the no-window branch ends in `presentCheckProgress(cancellation:); return` (line ~88).
2. **Claim-before-present on both paths — CONFIRMED.** Panel: `checkPanel = panel` precedes
   `makeKeyAndOrderFront(nil)` in `presentCheckProgress`. Sheet: `checkAlert = alert` precedes
   `alert.beginSheetModal(for: window)`.
3. **Single-shot cancellation — CONFIRMED.** `cancelCheckProgress` does
   `guard let` → `checkCancellation = nil` → `dismissCheckAlert()` → `cancellation()`; the panel's
   `onCancel` routes through it, not the raw closure. `dismissCheckAlert` drops
   `checkCancellation = nil` without running it, so terminal callbacks never cancel a finished
   check. Sheet completion keeps the `checkAlert === alert` identity guard before `cancellation()`.
4. **Panel matches the brief — CONFIRMED.** `CheckProgressPanel`: `styleMask: [.borderless]`,
   `canBecomeKey == true`, `level = .floating`, `hasShadow`, `isReleasedWhenClosed = false`,
   `hidesOnDeactivate = false`; content is solid `Theme.Colors.surface` + 1 pt `hairline` stroke,
   no glass/material anywhere in the file (grep: zero hits), width clamped 280...360, centered,
   activated before `makeKeyAndOrderFront`, `Announcer.say` + `setAccessibilityTitle` wired,
   fade honors Reduce Motion, spinner `accessibilityHidden`.
5. **Windowed sheet path behavior-equivalent — CONFIRMED.** Same `T()` keys, same claim/guard/
   cancel semantics; only change is calling `beginSheetModal` directly because `presentSheet`
   (whose only caller this was) is deleted — grep confirms no `presentSheet` remains in `Sources/`.
6. **Stale comment — RESOLVED.** `0093705` rewrote `StatusItemController.swift:377-380`; current
   text ("floats a non-modal panel when there is not") matches the code.
7. **Cause alignment — CONFIRMED.** The fix removes exactly the blocking presentation the
   diagnosis blamed (`runModal` in the no-window branch → fetch queued behind the modal, per
   Sparkle's start-fetch-after-return), not a symptom patch. The unified-log pattern (task
   created-and-canceled milliseconds after each Cancel click) is explained and eliminated by
   the same change.
8. **No regressions elsewhere in the file — CONFIRMED.** The diff has 5 hunks (lines 13, 72, 88,
   389, 511 of the driver diff); zero changed lines touch `presentLogPanel`, `dismissLogPanel`,
   `TerminationRetryBudget`, `scheduleTerminationRetry`, `showRelaunchPostponed`,
   `showRelaunchDeferredToQuit`, or `windowWillClose`. Log panel, termination retry, and relaunch
   postpone paths are byte-untouched.
9. **Clean-room and stable-artifact rules — CONFIRMED.** No competitor names anywhere in either
   diff (the single "smithwinter" hit is the app's own testhost bundle id inside the developer's
   report markdown, not code). No plan IDs, wave numbers, or finding codes in code comments, test
   names, or commit messages — the only `261209` hits are the report filename itself.
10. **Localization — CONFIRMED.** `updates.checking.title` / `.cancel` pre-exist in all four
    tables (`en`/`vi` × `Copy`/`CopyAgent`, lines 504-505); the wave adds no keys, and the literal
    gate is green per the Tester's run.

## Developer deviations — ruled behavior-preserving

- **Two-pass sizing**: measures single-line ideal, clamps 280...360, rebuilds at that width so the
  height is the wrapped height. Prevents clipping long copy; preserves the brief's intent.
- **`setAccessibilityTitle(_:)`**: that is `NSWindow`'s actual setter for the accessibility title
  the brief named; same behavior, correct API.
- **Private `presentCheckProgress` / `cancelCheckProgress`**: required — the branch must return
  at once and the single-shot guard needs the closure stored on the driver. Sheet path unchanged.

## Developer concerns — ruled

- **Stale comment**: resolved by PM in `0093705` (ruling 6). Closed.
- **No live verification**: accepted as a process matter, not a code defect — see ruling 12.
- **Deliberate focus steal** (`NSApp.activate` + key window on the menu-bar path): spec'd in the
  brief, correct for Esc/VoiceOver on a borderless key-capable panel; worth one line in release
  notes. Accepted.

## Tester's NOT-COVERED item — ruled acceptable to ship

Shipping 3.0.14-beta without a live menu-bar reproduction is **acceptable with one condition**:
the user runs that exact path within minutes of installing (it is how they found the bug) and
reports the outcome. Rationale: (i) all 12 verifiable criteria are green and every test pin
re-derives true against current source (6/6 focused, 52/52 update family, localization gate);
(ii) the residual risk is confined to runtime-only surfaces — pixel rendering of the panel, Esc
handling on a key window, `_NSGlassEffectWindow` warnings — none of which source pins can see;
(iii) the previous beta shipped the same gap and only the user's report surfaced it, so the
post-install check is mandatory, not optional. **Residual risk**: if the panel fails to appear or
the fetch still stalls live, 3.0.14-beta is no better than 3.0.13-beta on this bug and needs an
immediate hotfix; the condition converts that from silent to reported within minutes.

## Remaining risks for the wave-4 backlog

1. Live menu-bar reproduction result (panel appears, fetch ~1 s, Esc single-shot, no glass
   warnings) — user, post-install; block on it for 3.0.14 final.
2. Focus steal on menu-bar check may surprise users in fullscreen Spaces — release-note line,
   watch feedback.
3. Source-pinning tests cannot see main-thread blocking or window-key runtime warnings; consider
   a lightweight runtime assertion (e.g. panel visible + fetch task exists) if this class of bug
   recurs.
4. One fresh `NSPanel` per check (no reuse) — fine at check frequency, revisit only if checks
   become frequent.

Status: DONE
Summary: Both commits audited from source — the fix removes exactly the modal block the diagnosis blamed, all load-bearing claims re-derive true, no regressions or clean-room violations. Verdict SHIP 3.0.14-beta, conditioned on the user's live menu-bar reproduction within minutes of install.
Concerns/Blockers: Live runtime behavior (panel pixels, Esc, glass warnings) remains unverified until the user's post-install check; that is the one attached condition.
