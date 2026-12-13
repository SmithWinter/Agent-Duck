# Executor deep review — 3.0.11-beta fix wave (v3.0.11-beta..HEAD)

Scope: the seven commits `f061207`, `fa05741`, `5d61fc7`, `0c20ba6`, `aea90b5`,
`85622a6`, `0f06ed0` — origin/health labels, the Sparkle quit retry, the batch
term in `isBusy`, the native compass removal, the Settings row layout. Hunted for
bugs no existing test covers, fixed what I found, added tests.

Tests: `bash scripts/test.sh` exits 0 — 1002 XCTest cases / 0 failures, plus
xcodegen gate, appcast writer, release dry run, re-sign refusal sweep, copy
tables, localization literals, batch picker.

## FINDINGS

### F1 — the quit-retry budget reset itself, so a declined quit was re-sent forever (fixed)

`5d61fc7` added a bounded re-send of the quit for an install Sparkle can't start
because the app is still running. The bound was held in the callback:
`showInstallingUpdate(applicationTerminated:)` zeroed `terminationRetries` and
`terminationRetryScheduled` every time it saw `applicationTerminated == false`.

Sparkle reports the same install again after every quit it re-sends, so that
callback is not a one-off:

- `Sparkle/SPUUIBasedUpdateDriver.m:381` — the `retryTerminatingApplication` we
  are handed calls `[_coreDriver finishInstallationWithResponse:SPUUserUpdateChoiceInstall ...]`.
- `Sparkle/SPUCoreBasedUpdateDriver.m:307` — that runs
  `[_installerDriver installWithToolAndRelaunch:YES ...]`.
- `Sparkle/SPUInstallerDriver.m:509`, `:560` — that restarts the installer's
  stage 2 (`SPUResumeInstallationToStage2`).
- `Sparkle/SPUInstallerDriver.m:357` — stage 2 answers with
  `installerDidStartInstallingWithApplicationTerminated:`, which is
  `SPUUserDriver.showInstallingUpdate(withApplicationTerminated:...)` again.

Net effect with the shipped code: every re-sent quit came back as a fresh
callback, which restarted the count from zero and announced the retry again. A
user who keeps declining — or any path where `vm.isBusy` stays true — got a quit
prompt every 5 s indefinitely, with a duplicated
"Ứng dụng vẫn đang chạy — đang yêu cầu thoát lại…" line each round, instead of
three attempts and then "installs on quit". That is exactly the promise the
commit and its test made ("cannot loop forever"), so the test does not cover the
loop it claims to bound.

Fix (`Sources/UpdaterUserDriver.swift`): the budget belongs to the install, not to
the callback — new `TerminationRetryBudget` (pure, nested) with
`isFirstReport`, `takeAttempt() -> .resend | .spentNow | .alreadySpent`, `reset()`.
`showInstallingUpdate` only announces on the first report of a chain; the
scheduler spends one attempt per send and, on `.spentNow`, drops the retry closure
and closes the log with "installs on quit" (the panel's done button comes back,
matching `showRelaunchDeferredToQuit`). Only `showDownloadInitiated`,
`dismissUpdateInstallation` and a terminated app reset it, which are the only
points where a new install starts.

### F2 — the dossier still gated its re-sign action on the health sample (fixed)

`fa05741` moved the Settings row *menu* off `state == .native` and onto
`ExtensionOrigin.signedByThisApp(origin:)`, and the audit report records why: a
foreign record whose health has not been sampled yet reads `.ok` and gets an
enabled "Ký lại" that fails on the developer's signature. `ExtensionDetailSheet`
kept the health gate: `isNative` was `inspection?.health == .native`, which is
`false` until the async inspection lands, so the dossier's Re-sign button was
enabled for a foreign app in the window after opening the sheet. Clicking it ran
`bulk.resignOne` → `ExtensionResigner` → `notConverted` failure alert.

Fix: `isForeign` from `record.installedOrigin` (`!signedByThisApp(...)`), used for
the gate, the refusal note and its animation. The refusal copy key now comes from
one place, `ExtensionOrigin.resignRefusalKey(origin:)`, used by both the menu and
the sheet instead of two copies of the same ternary.

### F3 — `showsHealthMark` claimed behaviour that cannot happen (fixed, comment only)

The comment said "Real problems on a foreign app still show: a paused or broken
extension is worth flagging wherever it came from". `ExtensionResigner.health`
answers `.native` for any bundle this app didn't build *before* it reads a
signature (`Sources/Features/Resign/ExtensionResigner.swift:314-320`), so a
foreign origin never pairs with a problem sample: the `health != .ok && health !=
.native` clause is currently unreachable. The predicate stays (it is the rule for
the day health learns to report a foreign problem, and dropping it would hide one
silently); the comment now says what the code does.

## TESTS

`Tests/UpdaterTerminationRetryTests.swift` (same unit, extended):

- `testReportAfterEachResentQuitKeepsTheBudgetBounded` — ten Sparkle reports with
  one attempt spent per report: exactly one announcement, three re-sends, one
  installs-on-quit line. This is the F1 regression test.
- `testOnlyTheFirstReportAnnouncesTheRetry` — the announcement is per chain.
- `testANewInstallGetsItsOwnBudget` — a spent budget does not disable the retry
  for the next update in the same session.

Existing tests kept and still green: the attempt predicate, the budget bound, the
delay ceiling.

`Tests/ExtensionRecoveryTests.swift` (same unit, extended):

- `testResignRefusalCopyFollowsTheOrigin` — `resignRefusalKey` answers the
  App Store key for `.appStore` and the native key otherwise, only foreign origins
  reach it, and both keys resolve to distinct non-empty copy in both modes (an
  App Store row must not read as Safari's own extension).

No new files, so no `xcodegen generate` / pbxproj change was needed.

## OBJECTIONS / non-issues with evidence

1. **`queue.cancel()` does nothing for a parked or pending batch, which the new
   quit guard counts as work.** `ConversionQueue.cancel()` (`:330`) guards on
   `isRunning`; `parkedBatch`/`pendingStart` are cleared by `discardParkedBatch`
   and `launch` instead. No user-visible difference on quit — the confirmation
   returns `.terminateNow` and the process ends, taking the batch's in-memory
   state with it. The language relaunch keeps the same behaviour it had before
   the diff (a parked batch was already dropped by a relaunch, and before
   `0c20ba6` the prompt did not even appear). Not worth widening `cancel()` for.
2. **`engineBusy` in the quit guard could prompt when nothing is really running.**
   The engine slot is only held by a conversion and by `CLIRunner.runOnce`, whose
   single caller is the Advanced settings log view
   (`Sources/Features/Advanced/AdvancedConversionSettings.swift:82`). No routine
   path takes it, so no routine spurious prompt.
3. **A batch parked on the signing question now blocks the update relaunch.**
   `pendingStart` waits on `SigningService.answer(probe:)`; while it runs,
   `vm.isBusy` is true, so the quit guard asks once and Sparkle postpones. This is
   a prompt, not a lock: confirming returns `.terminateNow`, and the Sparkle path
   gives up after `relaunchWaitLimit` and defers to quit. Accepted: the
   alternative is relaunching over a batch the user just started.
4. **`showsHealthMark`'s foreign-problem branch is dead today** (F3) — kept
   deliberately; the full origin × health table is pinned by
   `testProblemOnForeignAppStillShowsMark` and `testNativeHealthOnForeignAppShowsNoMark`.
5. **`.own` + `.native` health still shows a mark.** Reachable only for own-origin
   rows, which both lists render through `nativeRow`/`NativeExtensionEntry` (label
   only, no health slot), so no row shows a dashed ring where a compass used to be.
6. **Remaining risk for QC:** F1 is reasoned from the vendored Sparkle 2 source
   and pinned by a state-machine test; the end-to-end path (three prompts then
   "installs on quit") can only be confirmed by a real appcast install on a
   machine, which this review did not run.
7. **Cosmetic, left alone:** an existing user's saved Settings frame may be
   narrower than the new 720 pt minimum; AppKit clamps it on the next show/resize,
   and the row layout no longer wraps at any width, so nothing breaks.
