# Review 3 — engine scope (the posix_spawn rewrite, and the review-2 fixes verified)

Date: 2026-11-27. Reviewer: `deepseek-v4-1-flash-1017` (provider `acpRegistry_mistral_vibe`), review sub-agent, **read-only**.
Scope: `Engine/` — `EngineCore` (Subprocess, Emit, Packaging, Install, XcodeProject, ExtensionModel), `EngineArchive` (Inflate), `EngineManifest` (ReferencedPaths), `EngineCLI` (Runner), `EngineCLITests`, `Package.swift`; plus the two call sites outside `Engine/` that the rewrite changes the behaviour of (`Sources/Core/ProcessSupervisor.swift`, `Sources/Core/SafeUnzip.swift`).
Diff: `git diff v3.0.0..HEAD` — 46 commits, 16 files and +564/−75 lines under `Engine/`. Only one commit touches `Engine/Sources/` since review 2: **`657fd81`** (Subprocess rewrite, +108/−30).

Read first: `plans/reports/review2-engine-20261127.md` (E-1…E-10, U1…U7), `plans/reports/unknown-unknowns-engine-core-deepseek-20261126.md`, `plans/reports/prepublish-qc-20261126.md`.

Read-only compliance: no repo file created, modified or deleted except this report. No commit, tag, push, `scripts/release.sh`, no CRX download, no PR. Probes are throwaways under `/tmp/duckrev3/` (listed in the appendix). Filtered engine suites only:

```
cd Engine && swift test --filter 'SubprocessTests'
  Executed 7 tests, with 0 failures (0 unexpected) in 5.049 s      [11:13]
cd Engine && swift test --filter 'ArchiveTests|EmitTests|XcodeProjectTests|InstallerTests|RunnerTests'
  Executed 63 tests, with 0 failures (0 unexpected) in 1.409 s     [11:15]
cd Engine && swift test --filter 'PackagingTests'
  Executed 27 tests, with 0 failures (0 unexpected) in 0.135 s     [11:19]
```

Note on the working tree: at review time 15 files were modified but uncommitted by another session (`Sources/Features/Resign/*`, several `Resources/Localization/*`, and a `let`/`var` tidy at `Subprocess.swift:100-102`). None of it is mine and none of it is reviewed here; every line reference in this report is against committed `HEAD` = `657fd81`.

---

## FINDINGS

### F-1 — MEDIUM (blocking): the app's cancel / timeout / quit no longer stops the engine's tools — `POSIX_SPAWN_SETPGROUP` moved the tool tree *out* of the group every app-side kill signals

`Engine/Sources/EngineCore/Subprocess.swift:87-88`

```swift
posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP))
posix_spawnattr_setpgroup(&attr, 0)          // the tool leads ITS OWN group
```

The app stops a run with `killpg(enginePid, …)`, in four places, all of which name *the engine's* group:

| app site | intent |
|---|---|
| [ProcessSupervisor.swift:452](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:452) `stop()` | cancel and timeout: `killpg(pid, SIGTERM)` |
| [ProcessSupervisor.swift:455](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:455) `stop()` | grace over: `killpg(pid, SIGKILL)` |
| [ProcessSupervisor.swift:545](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:545) `finish()` | "must not leave members of its group behind" |
| [ProcessSupervisor.swift:413](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:413) `forceKill()` | app quitting: `killpg(pid, SIGKILL)` |
| [ProcessSupervisor.swift:317](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:317) `spawn()` | context: the engine itself is a group leader, so `pid` *is* its pgid |

Before `657fd81` the engine spawned tools with `Process.run()`, which does **not** set a group, so `xcodebuild`/`codesign` inherited the engine's process group and died with `killpg(enginePid, …)`. After `657fd81` each tool is its own group leader, so all four app-side signals reach the engine and stop there. The engine installs no `SIGTERM`/`SIGINT` handler anywhere in `Engine/Sources` (grep for `sigaction`, `signal(` and `makeSignalSource` returns nothing), so it dies without forwarding anything.

Evidence — `killpg(engine, SIGTERM)` with a tool spawned exactly as `Subprocess` now does it (`/tmp/duckrev3/main`, appendix):

```
engine pid 80918 (pgid 80918), tool pid 80919 (pgid 80919)
same group? false
after killpg(engine, SIGTERM): engine dead, tool still alive? true
```

What a user gets: press Cancel (or hit the new 20-minute `ConversionPipeline.userRunTimeout`) mid-build and the `safari-web-extension-packager`/`xcodebuild`/`codesign` tree keeps running for the rest of its build — 20-50 s of CPU on a machine the user just told to stop, into a workspace whose cleanup `defer` never runs (only the 24 h sweep on a *later* run removes it, [Runner.swift:107-111](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCLI/Runner.swift:107)), and a keychain prompt from `codesign` can appear *after* the cancel. On quit ([ProcessSupervisor.swift:545](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:545)) the same thing happens while the app is closing. No test can see it: `SubprocessTests` runs in-process, and every app-side test uses a `ToolLauncher` fake.

Suggested fix (pick one; the first is the one I would ship):

1. Engine forwards the stop: install a `DispatchSource.makeSignalSource(signal: SIGTERM)` (plus `SIGINT`) in `Runner`, and have `Subprocess` keep the in-flight child's pid in a small registry so the handler can `signalGroup(child, SIGTERM)`, wait for the tool, then `exit(2)`. Preserves "the app kills one group" as the contract and keeps the watchdog working.
2. Keep the rewrite, and make the app stop the *tree*: `killpg` plus a `proc_listchildpids`/`pkill -P` walk on the engine (fragile, and it still misses a tool that has re-parented to `launchd`).
3. Do not set a group for the tools, and have the engine's watchdog signal `kill(pid)` only — i.e. give up the grandchildren kill. Cheapest, but drops the property `657fd81` was written for and `testTimeoutKillsTheWholeGroupNotJustTheChild` asserts.

Whatever is chosen, the invariant to write down is: *the engine's process group must contain every process whose death belongs to that run.*

### F-2 — MEDIUM-LOW: a timeout throws away every byte the tool printed, which is the one case where the output matters

`Engine/Sources/EngineCore/Subprocess.swift:158-171`

```swift
DispatchQueue.global().async {
    buffer.setStandard(stdoutPipe.fileHandleForReading.readDataToEndOfFile())   // :158
    drained.leave()
}
…
_ = waitpid(pid, &st, 0)                                                        // :164
_ = drained.wait(timeout: .now() + 2)                                           // :169
```

`buffer` is published only **after** `readDataToEndOfFile()` returns, i.e. after EOF. When the 2 s deadline wins, both channels are still `Data()` and `ToolResult` goes out with empty `stdout`/`stderr` — the code does not snapshot what was captured. Measured with a faithful copy of this shape (`/tmp/duckrev3/drain`, child prints on both streams, then hangs while a grandchild in its own group keeps the pipes open):

```
exit: … elapsed: 3.01
stdout: <EMPTY>
stderr: <EMPTY>
```

Before `093a3a6` this could not happen (the drain was unbounded), so this is new. The only thing the caller sees is the appended line `vibeduck-engine: <tool> timed out after Ns and was killed` (`:187`), and "and was killed" is itself inaccurate whenever a descendant escaped the group (F-1's probe shows one that did). For a wedged packager this is the worst possible moment to have no output: the failure card's advice is "copy the log", and the log now holds one synthetic line.

Fix: read in chunks (`availableData` until empty) and append into `OutputBuffer` as bytes arrive, so the buffer always holds what was captured; then the timeout path returns partial output instead of nothing, and the timeout line can say `(output cut at the deadline)`.

### F-3 — LOW: the SIGKILL escalation is uncancellable and treats `kill(pid, 0)` as proof of identity, so it can signal a recycled pid's whole group

`Engine/Sources/EngineCore/Subprocess.swift:135-141`, `:164-171`, `:200-204`

```swift
DispatchQueue.global().asyncAfter(deadline: .now() + 5) {           // :138 — not cancellable
    if kill(childPid, 0) == 0 { signalGroup(childPid, SIGKILL) }    // :139
}
```

Sequence: the timer fires at `T`, SIGTERM lands, the child exits, `waitpid` at `:164` **reaps** it — from that moment the pid (and its pgid) are free for reuse — then `watchdog?.cancel()` runs, but the `asyncAfter` block above is a plain queue block and cannot be cancelled, so at `T+5` it re-checks `kill(childPid, 0)`. On a reaped pid that check is true for a *stranger* that received the pid, and `signalGroup` then does `kill(-pid, SIGKILL)` on a stranger's process group.

The repo states this invariant explicitly, ten lines of code away, in the other spawn implementation — [ProcessSupervisor.swift:258-262](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:258):

```
/// Blocks until `pid` has exited, without reaping it. The zombie keeps the pid,
/// and with it the process-group id, reserved until `reapExitCode` runs.
```

So the app layer deliberately defers the reap; the engine reaps first and then keeps a pid-keyed timer armed for another 5 s. Reachability needs ~100k pid allocations inside that 5 s window, so this is a latent defect rather than a live one — but the blast radius is now a whole group, and the fix is two lines: keep the escalation in a `DispatchWorkItem` and `cancel()` it with the timer (the pattern [ProcessSupervisor.swift:413](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:413) already uses), and/or guard on a `finished` flag set before `waitpid` returns.

### F-4 — LOW: `POSIX_SPAWN_CLOEXEC_DEFAULT` is missing, so every tool now inherits the engine's whole fd table (the old `Process` path did not)

`Engine/Sources/EngineCore/Subprocess.swift:87` sets only `POSIX_SPAWN_SETPGROUP`. `Process` (Darwin `NSTask`) sets close-on-exec-by-default on its `posix_spawn` path, so before this commit a child received only the fds the task configured. Measured, same code shape, with one harmless extra fd open in the parent (`/tmp/duckrev3/fdprobe2`, `cloexec`):

```
no CLOEXEC        -> child fds: 0 1 2 3 4 5 6 7      # includes the parent's stray fd 3
CLOEXEC_DEFAULT   -> child fds: 0 1 2 3              # stdout still works through dup2
Process           -> child fds: 0 1 2 3 4            # no stray fd
```

Consequences are hygiene-level rather than a bug today (the engine holds few fds, and fd 1/2 are replaced by `dup2`), but it is a property the app's other spawner deliberately keeps — [ProcessSupervisor.swift:289-291](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:289): "Close-on-exec keeps these ends out of unrelated children". Every file the engine holds open (report, log, workspace, the input archive) is now visible to `xcodebuild` and its whole tree; a build script from a converted extension can write to them.

Fix, verified above: `posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))`. The `dup2`/`addopen` actions survive the flag. Worth a regression test: spawn `/bin/sh -c "ls /dev/fd"` with a sentinel fd open and assert it is absent.

### F-5 — LOW (fail-open): an interrupted `waitpid` reports the tool as having succeeded

`Engine/Sources/EngineCore/Subprocess.swift:164`

```swift
var rawStatus: Int32 = 0
_ = waitpid(pid, &rawStatus, 0)      // one shot, no EINTR retry
```

If the wait returns `-1` for any reason (`EINTR` from a signal the engine does not ignore; `ECHILD` if a future second waiter appears), `rawStatus` stays `0`, which decodes at `:175-182` as **exit code 0** — "the packager succeeded". The app's implementation retries (`while waitid(…) == -1, errno == EINTR {}`, [ProcessSupervisor.swift:259](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:259)) and returns `-1` when the wait fails ([`:264-273`](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:264)). Today the engine installs no handler and the app kills it outright, so this is latent — but it is the one place where a wrong answer silently means "built fine".

Fix: loop on `EINTR`; on any other failure return a non-zero code and append `could not wait for <tool>` to stderr.

### F-6 — LOW: a run that dies mid-install leaves a hidden `.vibeduck-install-<uuid>` folder in `/Applications`

`Engine/Sources/EngineCore/Packaging.swift:396-400`, `Engine/Sources/EngineCore/Install.swift:84-88`

Both copies of the staging-swap remove the staging folder in their `catch`, which covers a failed copy or a refused swap. Nothing covers the process being killed between `copyItem`/`ditto` and the swap — and that window is exactly when a user cancels (F-1). The leftover is a hidden directory in `/Applications` holding a full `.app` (tens of MB), invisible in Finder, never cleaned. The same release added a sweep for abandoned `vibeduck-engine-*` workspaces ([Runner.swift:151-173](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCLI/Runner.swift:151)); the install staging has no equivalent.

Fix: before creating a new staging folder, remove `.vibeduck-install-*` entries in `installDirectory` older than a few minutes (same shape and injectable parameters as `removeStaleWorkspaces`). Severity is low only because the folder is dot-prefixed and `lsregister` is never pointed at it.

### F-7 — LOW (test gap): the new warn cap and the install-swap failure path are untested

- `Emit.swift:230-252` — the cap (`warnCap = 20`) and its "+N more" summary row have no test. Nothing fails if someone changes `prefix` to something else or drops the summary; the shape is also the guard that keeps a sloppy manifest from pushing the log ring ([`ConversionLog.swift:15`](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionLog.swift:15)) past capacity now that warnings are logged (`f35ae11`). One fixture with 25 missing WAR entries asserting 21 warning lines, the 21st naming "5 more", covers it.
- `Packaging.swift:401-418` — `InstallerTests.testACopyFailureKeepsThePreviouslyInstalledCopy` covers the `ditto` install, but `PackagingStage`'s `copyItem`-then-`replaceItemAt` swap has only the success path (`testInstallCopiesTheAppAndClaimsTheInstallingPhase`). The two implementations of the same idea are not gated together, and the one with an `xcodebuild`-built product is the one a full disk hits.

### F-8 — LOW: the listing capture cap and `maxEntries` disagree by ~4×, so a legitimate large archive is refused as "too long to check"

`Sources/Core/SafeUnzip.swift:87-88`, `:102-108`, and the cap at `Sources/Core/ProcessSupervisor.swift:471-480` (256 KB head + 256 KB tail = 512 KB, one `truncated` flag for the run).

`listingFailure` now refuses any listing the cap cut (`guard !truncated else { return .listingTooLong }`) — correct and well tested (`Tests/SafeUnzipTests.swift:391-437`). But the limits still allow 20,000 entries, while `unzip -l` lines are ~40 bytes + path: a 6,000-file archive (~600 KB of listing) is refused for a reason that has nothing to do with the archive and everything to do with our capture size. Fail-closed, so the direction is safe; the message ("The archive's file list is too long to check") is at least honest. Either raise the cap for the listing run, or lower `maxEntries` to something the cap can actually hold (~5,000) so the two numbers cannot contradict each other. No real extension in `.build/batch-test` comes close; noted for the next store-compat report.

---

## Prior findings — status (verified at the code sites)

| id | review-2 verdict | now | evidence |
|---|---|---|---|
| **E-1** blocking gate lost for a path that is both required and WAR | NO-SHIP | **FIXED** (`5ed3e99`) | `ReferencedPaths.collectRequired` ([:33-73](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineManifest/ReferencedPaths.swift:33)) has no WAR block; the gate is `collectRequired(...).filter { !exists($0) }` ([Emit.swift:255](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Emit.swift:255)); warn-only is `WAR − required` ([:227-229](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Emit.swift:227)). Regression test `testRequiredPathAlsoListedAsWebAccessibleStillBlocks` ([EmitTests.swift:214-232](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/EmitTests.swift:214)) uses the exact `bg.js`-in-both fixture, so the shape E-1 described now blocks. |
| **E-3** over-long inflate invisible at a declared size ≥ 64 | LOW | **FIXED** (`f4b2271`) | `capacity = max(expectedSize, 64) + 1` ([Inflate.swift:28](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineArchive/Inflate.swift:28)), `written == expectedSize` now disambiguates exact fit from both truncation and overrun; `testDeflatedEntryOverrunningALargeDeclaredSizeIsRefused` (declared 100, stream 5000 → "101 of 100") is the case review 2 said the test could not see. |
| **E-4** zip names decoded as UTF-8 unconditionally | LOW | **OPEN (carried)** | [Zip.swift:143](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineArchive/Zip.swift:143) unchanged; flag bit 11 and the `0x7075` extra field are still not read. Not touched by any commit in this range — a decision is still owed (one comment in `docs/specs/transform-contract.md` would cost nothing). |
| **E-5** WAR warnings iterated a `Set` | LOW | **FIXED** | warn-only is a `filter` over the **sorted** `collectWebAccessible` ([Emit.swift:227-229](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Emit.swift:227)); both collectors end in `.sorted()`. |
| **E-6** two comments claim Verify re-runs the path check | LOW | **FIXED** | the false sentence is gone from [Emit.swift:209-218](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Emit.swift:209); [Verify.swift:9-11](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Verify.swift:9) is now the only statement, and it is the true one. |
| **E-7** `missingReferencedPaths()` documented as the gate | LOW | **FIXED** | [ExtensionModel.swift:36-40](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/ExtensionModel.swift:36) now says WAR is included and points at `collectRequired`. |
| **E-8** `add` duplicated in the two collectors | LOW | **FIXED** | one `private static func normalise` ([ReferencedPaths.swift:112-124](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineManifest/ReferencedPaths.swift:112)); the subtraction at `Emit.swift:228` now depends on a single spelling. |
| **E-9** descent prefetched `.isDirectoryKey` and ignored it | LOW | **FIXED** (`d662efd`) | [XcodeProject.swift:128-133](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/XcodeProject.swift:128) reads the prefetched value via `resourceValues`; `testProjectIsFoundInsideAnAppFolderWhoseNameContainsADot` covers the `Raindrop.io` case the old `.pathExtension.isEmpty` filter missed. |
| **E-10** unbounded issue + report rows per missing WAR entry | LOW | **FIXED** | cap 20 + one "N more" summary ([Emit.swift:230-252](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Emit.swift:230)). Untested — see F-7. |
| **U6 / E-2** grandchild holding the pipes; group kill inert | PARTIAL | **FIXED** (`657fd81`) | the group is armed at spawn, and `testTimeoutKillsTheWholeGroupNotJustTheChild` now asserts it: `kill(-pgid, 0) != 0` one second after the timeout (7/7 SubprocessTests green). Costs F-1, below. |
| **U2** installer removed the working app before copying | FIXED | **still FIXED** | both copies moved to staging+swap; `InstallerTests.testACopyFailureKeepsThePreviouslyInstalledCopy` proves the old bundle survives and no staging folder is left. |

---

## NON-ISSUES (checked, with the reason)

1. **The E-1 fix does not re-break store compatibility.** `.build/batch-test/STATS.md` (2026-11-27 11:10) covers 38 real conversions with `blocking 0`; `CONVERSION_INCOMPLETE` appears only for the synthetic `E2E Alpha` fixture. The required-path gate has not rejected a real Chrome Web Store extension since `5ed3e99`.
2. **The warn-only path reaches the user now.** `f35ae11` turns a non-error `issue` into a log line ([ConversionPipeline.swift:255-259](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift:255)), so review 2's "warnings have no user-facing surface" no longer holds, and the cap in F-7 bounds what can reach the ring.
3. **`Inflate` accepts the real-CRX empty deflated entry and still refuses garbage.** `03 00` → `written 0 == expectedSize 0` → `[]`; a corrupt payload on a zero-length entry → `written 0`, also accepted (review 2's fourth probe line). Harmless: the entry is empty either way and the directory CRC of 0 matches.
4. **The spawn-failure path closes both write ends and throws with the errno text** ([Subprocess.swift:108-120](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Subprocess.swift:108)); no fd is leaked on that branch (the `Pipe` read ends are released by ARC).
5. **All production tool paths are absolute** (`SystemTool.*`, `Installer.ditto`, `Installer.lsregister`), so `posix_spawn`'s lack of `PATH` search changes nothing. Confirmed by grep: 6 call sites, all constants.
6. **stdin on `/dev/null` is not a behaviour change.** `Process`'s default inherited the engine's stdin, which the app already sets to `/dev/null` ([ProcessSupervisor.swift:303](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:303)).
7. **Exit-code decoding matches `Process.terminationStatus`.** `(rawStatus & 0x7f) == 0` → `(>>8) & 0xff`; signalled → the signal number (15 for the watchdog's SIGTERM, so callers treat a timeout as a failure); `0x7f` (stopped) is unreachable because `waitpid` is called without `WUNTRACED`. A core-dumped child still yields its signal, since the core flag sits outside the `0x7f` mask.
8. **The `envp` array's arbitrary order is harmless** — `posix_spawn` reads it as a flat list and `xcodebuild` does not care; duplicates cannot occur from a `[String: String]`.
9. **`testChildLeadsItsOwnProcessGroup` is not flaky by construction**: `$$` is the shell's pid and, as leader, its pgid, so the two lines agree deterministically; `bin/sh` is real (`/bin/sh`), not a fake.
10. **The install swap cannot lose the app.** `copyItem`/`ditto` completes into the staging folder before `replaceItemAt` runs ([Packaging.swift:401-410](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Packaging.swift:401), [Install.swift:104-112](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Install.swift:104)); the staging folder is a sibling of the target, so the rename stays on one volume; the `catch` removes it. The old bundle is never removed before the new one exists.
11. **`replaceItemAt`'s ignored return value is fine here** — the new item lands at the original path, `register` is called with `target`, and a returned alternate URL would only matter for backups, which this code does not use.
12. **The Runner sweep cannot delete a live run's workspace.** It keys on the top-level directory's mtime, which is set when `Pipeline` creates the workspace and is not touched by writes deeper in `derived/`; the 24 h guard leaves anything a peer could be using, and `try?` makes a concurrent sweep by two engines idempotent. Tested (`RunnerTests.testStaleWorkspacesAreSweptAndFreshOnesKept`), and `unrelated-folder` proves the prefix filter.
13. **`SafeUnzip`'s two new refusals are pure strengthening.** `toleratedExit2` refuses a cut complaint stream ([`SafeUnzip.swift:202-207`](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/SafeUnzip.swift:202)); `listingFailure` refuses a cut listing ([:102-108](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/SafeUnzip.swift:102)); `case 0, 1` still returns before any of it, so a clean extraction is untouched. Both are unit-tested.
14. **No localization gap** in the new strings. `.listingTooLong` has a vi entry ([vi.lproj/Localizable.strings:253](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/vi.lproj/Localizable.strings:253)), added by `4de1349` together with the other nine, and `scripts/test-localization-literals.sh` (added in `5d14519`) gates `String(localized:)` literals against the vi table from now on.
15. **`Package.swift` is unchanged** in the range and needs nothing: no new module, no new dependency; `posix_spawn`/`posix_spawnattr_*` come from the imported Darwin overlay through Foundation.
16. **Nothing in `Engine/Sources` references a `Features/` type**, and the clean-room rule (ADR-0005) holds: no `__viaduct*`, `~/.viaduct` or Viaduct-CLI reference appears in the engine diff.

---

## OBJECTIONS

1. **`657fd81`'s commit message undersells its cost.** "spawn tools with posix_spawn SETPGROUP so the watchdog kills the whole tree" is true *inside* the engine and false *outside* it: the app's four `killpg(enginePid, …)` sites now stop at the engine (F-1). The rewrite should land with a forwarding handler, or with the message and the `Subprocess` doc block naming the consequence — a reader who trusts the current comment will assume a cancel still kills the build.
2. **The comment added at [Subprocess.swift:129-133](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Subprocess.swift:129) presents `kill(pid, 0)` as a liveness probe.** It is a "does this pid exist" probe, and after the reap at `:164` the answer can belong to a different process (F-3). The app's supervisor states the correct version of this idea 100 lines away ([`:258-262`](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift:258)); the two files should agree.
3. **On review 2's E-2 the fix chose the harder, correct mechanism** (group armed at spawn, tests asserting the group is gone). That closes E-2 and U6; my objection is only to shipping it without the forwarding half of the same property.
4. **No previously *verified* decision is reversed.** WAR warn-only stays (with the blocking gate restored around it, which is what review 2's E-1 asked for), the staging swap stays, the sweep stays, the review-2 "no user-facing warnings" premise is superseded by `f35ae11` rather than contradicted.

---

## Verdict — engine scope

**NO-SHIP on F-1; SHIP on everything else in this scope once F-2 rides with it.**

F-1 is a behaviour regression that silently disables four paths the app layer implements and comments about, on the most common interruption (Cancel), and no test in either layer can currently see it. It is also cheap: the default outcome should be "the engine forwards SIGTERM to the in-flight tool's group", and the property worth writing down is "the engine's group contains everything whose death belongs to the run". F-2 is a two-line change in a buffer helper and decides whether the next wedged-build report contains any evidence at all — ship them together.

F-3 to F-8 are follow-ups. F-3 is latent (needs pid churn inside a 5 s window) but its blast radius grew with this commit; F-4 is a one-flag fix with a probe attached; F-5 is a fail-open that only needs an `EINTR` loop; F-6, F-7 and F-8 are hygiene, coverage and a numbers mismatch that no real extension reaches today. E-4 remains the one carried-forward decision (UTF-8-only entry names) and does not block: it fails loudly, and the store batch shows no archive that would hit it.

---

## Appendix — probes (throwaways under `/tmp/duckrev3/`, not in the repo)

| probe | what it establishes |
|---|---|
| `engine.swift` + `main.swift` | Engine spawned with `POSIX_SPAWN_SETPGROUP` (as `ProcessSupervisor.spawn` does), engine spawns its tool with `SETPGROUP` (as `Subprocess` now does), parent `killpg(engine, SIGTERM)`: `same group? false`, `tool still alive? true`. **F-1.** |
| `drain.swift` | Verbatim copy of the spawn + `waitpid` + `drained.wait(2 s)` shape against a child that prints on both streams and hangs while a grandchild in its own group holds the pipes: `stdout: <EMPTY>`, `stderr: <EMPTY>` at 3.01 s. **F-2.** |
| `fdprobe2.swift` | The commit's file-action set versus `Process`: child fds `0 1 2 3 4 5 6 7` (parent's stray fd included) versus `0 1 2 3 4` (none). **F-4.** |
| `cloexec.swift` | Adding `POSIX_SPAWN_CLOEXEC_DEFAULT` yields `0 1 2 3` with stdout still working through `dup2` — the recommended fix, verified. **F-4.** |
