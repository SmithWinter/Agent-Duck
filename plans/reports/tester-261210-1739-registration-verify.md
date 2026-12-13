# Registration confirmation — tester verification (continuation run)

Verifier: Tester role, independent of the Developer. Sources of evidence: the two
commits read in full (`git show 166db38`, `git show 49d805f`), the test files, one
app-side xcodebuild run, and one live conversion on this machine (macOS 27.3,
real PlugInKit daemon). No source files were edited; nothing was committed.

## VERDICT PER CRITERION

### AC-1 — lsregister before the first add; success only after the read-back names the installed path — PASS (with one live-run caveat, see LIVE RUN)

[Install.swift:227](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Install.swift:227)
(`register(app:launcher:environment:fileManager:wait:)`) runs `lsregister -f
<app>` first, then `pluginkit -a` per appex via `add(_:)` (line 268), then
`confirm(_:)` (line 286) per appex before `register` returns. `confirm` reads
back with `pluginkit -mAvvv -i <CFBundleIdentifier>` (identifier via
`Verifier.bundleID(of:kind:)`) and accepts only a `Path = ` entry whose
`normalizedPath` equals the appex's — `normalizedPath` (line 336) resolves
symlinks and applies NFD decomposition, the same rule as the app's
`normalizedPath`. The public `register`/`install` signatures are unchanged; the
pacing lives in the internal `RegistrationWait` (line 160, 15 attempts x 1s,
one re-add at the midpoint).

Caveat: the live run showed the path-equality check can be satisfied by the
*previous* registration at the same path — see LIVE RUN.

### AC-2 — a never-confirmed registration fails with INSTALL_FAILED naming the appex — PASS

Code path: [Install.swift:316](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Install.swift:316)
throws `EngineError(code: .installFailed, message: "the app was copied but not
registered", detail: "PlugInKit did not confirm the registration of <appex>
within 15 seconds", phase: .installing)`. A non-zero read-back exit also throws
`INSTALL_FAILED` with the tool's output (line 301), so a broken tool is never
reported as "not confirmed". Pinned by
`testARegistrationTheDaemonNeverConfirmsIsInstallFailed`
([InstallerTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/InstallerTests.swift)):
asserts `.installFailed`, the message, the appex name in the detail, and the
read-back count.

### AC-3 — registerBlocking in the same order, per-appex confirmation, unconfirmed Fix throws, health check stays fail-open — PASS

[ExtensionResigner.swift:513](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift:513)
(`registerBlocking`): best-effort `lsregister -f` first, then `pluginkit -a`
per appex, then `confirmRegistration` per appex; an unconfirmed appex throws
the new `ResignError.registrationUnconfirmed(name)` (case added at line 40,
message at line 50). `BulkActions.fixAll` routes errors into
`ResignReport.fixFailures` ([BulkActions.swift:402](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift:402)),
so a failed fix surfaces as a failure instead of a silent success. The health
check `isRegistered` (line 461) is folded onto the same helper with 2 attempts
and keeps the fail-open rule: the app test asserts a failed tool (status 1)
still counts as registered, so a broken tool never reports "unregistered".

### AC-4 — engine tests pin order/confirm/retry/never-confirm; app test pins the decision logic — PASS

Engine ([InstallerTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/InstallerTests.swift),
all green in the given full-suite run and in the Developer's filtered runs):

- `testEveryAppexIsQueuedAfterLaunchServicesIsTold` — pins the full command
  order: lsregister `-f` before the first `-a`, read-back `-mAvvv -i` last
  (plutil calls excluded from the order assertion).
- `testTheFirstReadBackCanConfirmTheRegistration` — one read-back, done.
- `testTheRegistrationIsReadBackUntilTheDaemonListsIt` — confirms after empty
  answers, with exactly one extra `pluginkit -a` mid-window.
- `testARegistrationTheDaemonNeverConfirmsIsInstallFailed` — never-confirms
  path, error code/message/detail pinned.
- `testTheReadBackComparesPathsTheWayTheAppDoes` — symlink and NFC/NFD
  spellings of the same path match; a bare bundle-id line does not.

App ([ExtensionResignerTests.swift:293](/Users/merlindumbledore/Projects/Vibeduck/Tests/ExtensionResignerTests.swift:293),
`testRegistrationIsConfirmedOnlyByAReadBackThatNamesTheCopy`, scripted reads, no
real pluginkit, no real delays): pins one read when listed, a retry on an empty
answer, unconfirmed after the last attempt with no trailing sleep, a listing
for a copy at another path proving nothing, and a failed tool failing open.

### AC-5 — narrow suites green — PASS

Engine: full suite given as verified by the previous Tester run on 2026-12-10 —
`cd Engine && swift test` → 335 tests, 3 skipped, 0 failures. App-side: see
TESTS RUN below — 20 tests, 0 failures.

## TESTS RUN

| Command | Result |
|---|---|
| `cd Engine && swift test` (previous Tester run, 2026-12-10 — taken as given) | 335 tests, 3 skipped, 0 failures |
| `xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -derivedDataPath .build/test-dd PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost -only-testing:VibeduckTests/ExtensionResignerTests` (run in foreground-equivalent, waited to completion, exit 0, `** TEST SUCCEEDED **`) | **20 tests, 0 failures** — includes the new `testRegistrationIsConfirmedOnlyByAReadBackThatNamesTheCopy` |

Note on the count: the task brief expected 21 (20 existing + 1 new); the
actual suite executes 20 including the new test — the brief's arithmetic was
off by one, matching the Developer's report (20). No test is missing.

## LIVE RUN

One live conversion with the engine from source, replacing the existing record
(bundle id `com.vibeduck.CloseDuplicateTabsb63f1fba`, app name "Close Duplicate
Tabs", `--contract-version 1` — the current `Contract.version` is 1, not 2 as
the task text suggested).

- **Before:** `pluginkit -mAvvv -i com.vibeduck.CloseDuplicateTabsb63f1fba.appex`
  listed exactly one plug-in at `Path = /Applications/Close Duplicate
  Tabs.app/Contents/PlugIns/Close Duplicate Tabs Extension.appex` (timestamp
  07:01:42 UTC, from an earlier run).
- **Run:** `swift run vibeduck-engine … --install --team auto …` → exit 0;
  result line: `{"v":1,"seq":14,"type":"result","phase":"installing","ok":true,"appPath":"/Applications/Close Duplicate Tabs.app","bundleID":"com.vibeduck.CloseDuplicateTabsb63f1fba",…,"durationMs":18436,…}`.
- **After (immediately, +5s, +15s, and again minutes later):** the same query
  returned `(no matches)` every time, exit 0. The appex is intact on disk,
  validly signed (Apple Development, team DVCPG68JM5), `codesign -v --deep`
  passes. System log queries over the window surfaced no pluginkit entries for
  this bundle (diagnostic value limited).
- **Recovery probe:** a manual `pluginkit -a` on the appex was picked up by the
  daemon within ~2s; the record is back at the expected path with a fresh UUID.
  The machine is back in its pre-run state (one registered appex at the same
  path, no new apps left behind).

**Finding (for QC and the PM):** on a re-install over an existing registration
at the same path, the run exited 0 with `ok:true` yet ended with *no*
registration. The engine's read-back must have passed during the run — the only
record it could have matched was the previous registration at the identical
path (the install swaps the bundle in place via `replaceItemAt`, so the path
string is unchanged). The daemon then dropped that record when it processed the
swap, and the engine's queued add (one re-add at the midpoint at most) lost the
race. In other words: the fix closes the "exit 0 proves nothing" hole for a
fresh install, but the path-equality read-back cannot distinguish the new copy
from the previous registration at the same path, so the exact user-visible bug
— success reported, Safari knows nothing — can still occur on the
re-install-over-existing-record path, which is the normal re-convert case. The
scripted tests remain green because they script the daemon's answers; only a
real daemon exposes this. Suggested direction for the fix owner (not applied):
compare something that changes with the new bundle (e.g. the record's
timestamp/UUID freshness, or require the listing to appear only after a
post-swap first poll), or re-check after the window instead of trusting the
first match.

## RISKS

- The live-run finding above is the material one: re-converting an extension
  that is already installed and registered can still report success while
  ending unregistered. Fresh installs (no prior record at the path) are covered
  by the fix.
- The engine now blocks up to ~15s inside `register` (already flagged by the
  Developer); the live run's total was 18.4s including the whole pipeline.
- Pre-existing, out of scope, unchanged: the re-sign path
  (`resignBlocking`) and `SafariExtensionReinstaller` still use the old order
  with no read-back.
- The count discrepancy in the task brief (expected 21 app tests, actual 20)
  is a bookkeeping error in the brief, not a missing test.

Status: DONE_WITH_CONCERNS
Summary: All five criteria pass on code and tests — engine 335/0 failures (given) and the app-side ExtensionResignerTests 20/0 failures — but the one authorized live conversion reproduced the original user-visible failure on the re-install path: exit 0 with ok:true, yet the daemon's registration for the appex was gone afterward, because the read-back's path match was satisfied by the previous registration at the same path before the daemon dropped it. Machine state restored via a manual pluginkit -a.
Concerns/Blockers: The re-install-over-existing-record path needs a follow-up fix (see LIVE RUN finding); fresh installs are covered. The full app gate was not run here (PM's step).
