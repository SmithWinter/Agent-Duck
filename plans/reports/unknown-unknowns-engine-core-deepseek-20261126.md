# Unknown unknowns — engine + Core/Conversion (adversarial pass)

Date: 2026-11-26. Reviewer: `deepseek-v4-1-flash-1017` (provider `acpRegistry_mistral_vibe`), review sub-agent, read-only.
Scope: `git diff v3.0.0..HEAD` for `Sources/Core/`, `Sources/Conversion/`, `Engine/` (the engine tree has **no** diff since the tag — `git diff v3.0.0..HEAD --stat -- Sources/Core Sources/Conversion Engine/` reports only `ConversionPipeline.swift`, `CommandRegistry.swift` (deleted), `HistoryStore.swift`, `ProcessSupervisor.swift`, `SafeUnzip.swift`), plus every file each hunk reaches: all readers of `ProcessResult.stdout/stderrText/output`, `SafeUnzip`'s callers, the re-sign/health/update paths that touch the same bundles, and the engine's install/subprocess/signing stages.

Mandate: hunt bug-shaped risks that appear in **no** existing report. Prior findings E1–E8, G1–G8, F1–F3 were read first and are **not** repeated here; where a finding is adjacent to one of them the difference is stated explicitly.

Read-only compliance: no repo file was created, modified or deleted except this report. `scripts/release.sh`, `git commit`, `git tag`, push: not run. Two throwaway archives were built under `/tmp/duckprobe/` to measure real `unzip` behaviour and then removed (see §Appendix). I did **not** re-run `scripts/test.sh` or `swift test` — the PM's gates are green and nothing here depends on re-running them; every claim below is either read from source or measured with the system tools the code itself calls.

---

## Findings

### U1 — MEDIUM (in-diff): the `truncated` flag was threaded into `zipinfo` but not into the `unzip` exit-2 tolerance check, so a gapped stderr can wave an extraction through

`SafeUnzip.checkListing` now refuses a cut listing (F2's fix, `SafeUnzip.swift:87`, `:102-107`). The **second** parser of captured output in the **same file** still reads a buffer the cap may have cut:

```swift
case 2 where result.stderrText.split(separator: "\n", omittingEmptySubsequences: false)
    .map(String.init).allSatisfy(isToleratedUnzipComplaint):   // SafeUnzip.swift:185-186
```

`result.stderrText` is `stderr.captured`, which `appendCapped` rewrites to `prefix(256 KiB) + suffix(256 KiB)` once it passes 512 KiB (`ProcessSupervisor.swift:471-484`). `ProcessResult.truncated` is `true` on that result and is never consulted on this path — `ToolResult.truncated` (`SafeUnzip.swift:295`, `:328`) is only read by `listingFailure`.

Why this is reachable while both pre-checks pass (measured, not argued — see §Appendix):

| quantity | value |
|---|---|
| `Limits.standard.maxEntries` | 20,000 (`SafeUnzip.swift:19`) |
| capture cap (2 × 256 KiB) | 524,288 B (`ProcessSupervisor.swift:471`) |
| `zipinfo -1` listing, 16,000 entries | 212,902 B — passes count **and** truncation check |
| `unzip -o -qq` stderr, same archive | **528,000 B**, exit code **2** |
| stderr bytes per complaint line | 33 (`symlink error: Permission denied`) |

So for archives of roughly 15,900–20,000 entries, the listing pre-check passes comfortably while the complaint stream is truncated. In the all-symlink case the verdict is unchanged (every surviving line is still tolerated), but `allSatisfy` is now a veto evaluated over a buffer that silently lost its middle: one non-tolerated complaint (`cannot create`, an `error …` line, anything outside the four tolerated prefixes, `SafeUnzip.swift:200-205`) that lands between byte 256 KiB and `total − 256 KiB` is invisible, the run is accepted, and `extract` returns as if the tree were complete. `checkExtractedSize` and `removeEscapingSymlinks` still run, but neither notices *missing* files.

This is the exact class F2 fixed one call site away: a fail-open on an integrity/security veto caused by the new cap. A crafted archive is what SafeUnzip exists for, so "crafted" is not a mitigation.

Fix (three lines, same shape as `listingFailure`):

```swift
guard let result = box.result else { throw Failure.extractionFailed }
if box.exceeded { throw Failure.tooLarge }
// A complaint list the cap cut is not a complete list, so no exit status can be
// read as "only tolerated complaints".
case 2 where !result.truncated && result.stderrText.split(...).allSatisfy(isToleratedUnzipComplaint):
```

…with the `default:` arm already covering the refusal. Cheap regression test: `SafeUnzip`'s listing tests are pure; for this one, a stub `ProcessResult(stderr:…, truncated: true)` fed to a small extracted predicate would pin it without a 16,000-entry archive.

---

### U2 — HIGH (pre-existing, unknown): the shipping install path deletes the working app before it copies the new one, with no rollback

`Engine/Sources/EngineCore/Packaging.swift:384-409` is the live installer for every conversion (`--install` is always passed — `ConversionRequest.swift:75`):

```swift
if fileManager.fileExists(atPath: destination.path) {
    try fileManager.removeItem(at: destination)      // Packaging.swift:397
}
try fileManager.copyItem(at: app, to: destination)   // Packaging.swift:399
```

`removeItem` runs first. If `copyItem` then fails — ENOSPC is the realistic one, copying a 10–40 MB bundle on a nearly full disk, and the converter is itself the biggest consumer of that disk moments earlier — the user's **previously working** extension is gone, the run throws `INSTALL_FAILED`, and the history record still points at a path that no longer exists. `ExtensionRecovery` cannot help: it rebuilds records *from apps on disk*, and this app is no longer on disk. The user must re-convert (5+ minutes, on the same full disk). The identical ordering exists in the engine's `Installer.install` (`Install.swift:77-95`, currently only reached by `InstallerTests`), so the pattern is in two places.

The project's own standard for this exact operation is the opposite, and says why: the re-signer refuses to sign in place because "Signing in place left a failure halfway through with extensions carrying one signature and the app another, which is worse than not signing at all" (`ExtensionResigner.swift:111-118`), and then swaps atomically with `replaceItemAt` (`ExtensionResigner.swift:148`). The installer does not.

Fix: copy into a sibling staging folder and `replaceItemAt(destination, withItemAt: staged)`; on any failure the previous app survives untouched. `ditto` instead of `copyItem` if xattrs matter (`Install.swift:44-47` says they do).

---

### U3 — MEDIUM (in-diff): the new 20-minute user deadline is invisible — a timeout is reported as a generic "stopped partway"

`ConversionPipeline.userRunTimeout` (`ConversionPipeline.swift:64`, `:139`) makes a timed-out user run reachable for the first time in this release. Nothing on that path can say "timed out":

- `NativeEngine` starts the run and forwards only the status: `onExit(result.exitCode)` (`NativeEngine.swift:113-120`). It never calls `ProcessSupervisor.settle`, so `ProcessError.timedOut` — whose localized sentence *is* written (`ProcessSupervisor.swift:55-57`, "The process didn't finish within N seconds.") — is unreachable on the engine path.
- A timed-out engine is SIGTERMed, so `reapExitCode` reports `128 + 15` = **143** (`ProcessSupervisor.swift:266-274`). A user cancel produces the same 143; the only reason the two do not collide is that a cancel bumps `generation` and suppresses the event (`ConversionPipeline.swift:153-157`, `:252`).
- `finishUserPhase(code: 143, failure: nil)` (`ConverterViewModel.swift:790-791`) falls to the catch-all copy: "The conversion stopped partway through. Copy the log to see what failed, or report it." (`:835-836`). The user waited 20 minutes and is told to copy a log whose last line may be a phase, not a cause.
- The same run is written to `stats.json` as `outcome: .failed` with `failureKind: nil` (`ConverterViewModel.swift:570`), while `ConversionStat.failureKind` documents exactly the opposite for this case: "nil when the run succeeded or never reached the engine; `unknown` when a failed run's reason was one the failure table doesn't know" (`ConversionStats.swift:42-47`). A deadline failure is a failed run with an unknown reason; it is recorded as "no failure information", so the one table that would show "timeouts are happening" cannot.

The deadline itself is right (it is what stops a wedged engine holding `CLILease`). What is missing is the diagnosis. Fix, smallest viable: let the completion carry the outcome — `NativeEngine`'s completion already has the whole `ProcessResult`, so pass `result.outcome == .timedOut` into `onExit` (or resume through `settle`) and have `finishRun` build a `FailureReason(raw: "…timed out after 20 minutes")` with its own cause/fix keys; record `failureKind: "timeout"`. Note `ExtensionUpdater` has the same blind spot on its `rebuildTimeout` (`ExtensionUpdater.swift:447-449` → `.failed` at `:463`), so one change covers both.

---

### U4 — MEDIUM (pre-existing, but newly reachable): a re-sign and a store auto-update rebuild can write the same bundle at once, and the re-sign can put the pre-update app back

Three facts, none of which knows about the other two:

1. `BulkActions.noFlowRunning` gates every re-sign on "no user conversion and no batch" (`BulkActions.swift:53-55`, used by `canResignAll:57-59`, `canResignOne:64-66`, `canFixAll:74-76`). It does **not** look at `ExtensionUpdater`.
2. `ExtensionUpdater.updateIfNeeded` gates only on its own `isRunning` (`ExtensionUpdater.swift:301-313`); it does not look at `BulkActions`. A rebuild takes the engine lease and the engine installs over the same `~/Applications/<name>.app` (`ExtensionUpdater.swift:420-462` → `Packaging.swift:384-409`).
3. A re-sign takes **no lease at all** — `ExtensionResigner.resign` is `offPool` only (`ExtensionResigner.swift:83-88`), so the two are not serialized by `CLILease` either.

Interleaving: the re-signer `ditto`s the app into `.vibeduck-resign-<uuid>/` (`:115-120`), signs it (seconds to minutes), then `replaceItemAt(appURL, withItemAt: staged)` (`:148`). If an update's install lands in that window, `replaceItemAt` **deletes the freshly installed bundle** and puts the pre-update copy back — signed, healthy-looking, and disagreeing with the record, which `markUpdated` has already stamped with the new version (`ExtensionUpdater.swift:374-379`). The reverse order makes the re-sign fail with "could not replace" after all its signing work. Neither outcome is reported anywhere as what happened.

Cheap fix: add `&& !ExtensionUpdater.isAnyRunning` to `noFlowRunning` (the updater is `@Published isRunning`, `ExtensionUpdater.swift:72`), and refuse a rebuild for a record whose bundle is currently being re-signed. Making the re-signer take the lease with `owner: .query` would serialize them structurally, since the slot is what "one job at a time" already means (`CLILease.swift:3-15`).

---

### U5 — MEDIUM (pre-existing; the new deadline makes it routine): a cancelled or timed-out conversion leaks its whole build workspace, DerivedData included, and nothing ever sweeps it

The engine creates its workspace under the temp directory and relies on a `defer` to remove it (`Engine/Sources/EngineCLI/Runner.swift:107-109`). A `defer` does not run when the process is signalled, and every stop path for a conversion is `killpg` SIGTERM → SIGKILL (`NativeEngine.swift:124-133`, `ProcessSupervisor.swift:437-449`). The workspace contains a full Xcode build directory: `-derivedDataPath` points inside it (`Packaging.swift:162-169`, `:280`), so one leaked folder is the staged extension plus build products plus DerivedData — hundreds of megabytes to a couple of gigabytes per abandoned run.

Nothing cleans them: no code in `Sources/` or `Engine/Sources/` matches `vibeduck-engine-*` or sweeps `temporaryDirectory` at launch (grep: the only `temporaryDirectory` users are unrelated single-file scratch dirs). Before this release the leak needed a user cancel; with `userRunTimeout` (`ConversionPipeline.swift:64`) a run the user walked away from now leaks the same thing unattended. `/var/folders` is only reaped by the periodic job, so a user who cancels two or three heavy conversions can lose gigabytes for days.

Fix: sweep at engine start (or app launch): remove `vibeduck-engine-*` whose owning pid is gone or that is older than 24 h. The engine already knows the prefix; a one-line `mtime` check per entry is enough.

---

### U6 — MEDIUM-LOW (pre-existing): a tool killed by the engine's own watchdog can hang the engine forever on its pipes; the app's new deadline turns that into a 20-minute stall instead of a permanent one

`Subprocess.runProcess` drains stdout and stderr on two global queues and then `process.waitUntilExit(); drained.wait()` (`Engine/Sources/EngineCore/Subprocess.swift:116-129`). The watchdog kills only the **direct** child: `process.terminate()`, then `kill(process.processIdentifier, SIGKILL)` (`:98-105`). A grandchild that inherited the pipe write ends keeps them open after the direct child dies, so `readDataToEndOfFile` never returns and `drained.wait()` blocks with no deadline. The watchdog has already fired and is done; nothing else has a timer.

Realistic trigger: `safari-web-extension-packager`/`xcodebuild` timing out on a stuck keychain or a wedged simulator — exactly the case the watchdog exists for (`:88-92`). The engine then hangs instead of failing, keeping whatever it held. Previously that meant the engine slot was held for the life of the app; since 3.0.1 `ConversionPipeline.userRunTimeout` kills it at 20 minutes, so the failure is now bounded — but a 20-minute stall with no diagnosis (see U3) is still the user-visible outcome, and `ExtensionUpdater`'s path has the same 20-minute bound.

Fix: kill the group, not the pid (`setpgid` in the child, then `kill(-pid, …)`), or give the post-exit wait a deadline (`drained.wait(timeout: .now() + 2)`) and report what was captured, as `ProcessSupervisor` already does with `eofGrace` (`ProcessSupervisor.swift:73-76`, `:409-418`).

---

### U7 — LOW (pre-existing): the 5,000-line log ring can rotate the attempt marker out, after which "this attempt's lines" becomes "every line still in the buffer"

`ConversionLog.attemptLines` returns everything after the last `"$ attempt"` marker, and **all** lines when the marker is gone (`ConversionLog.swift:59-70`, capacity 5,000 at `:15`). The marker is a line in the same ring, so after 5,000 lines it is overwritten and previous attempts' lines come back into a reader that assumes it is reading one attempt.

Readers that act on it: `CompatibilityCheck.refusal(inLog:)` / `verdict(fromLog:)` (`ConverterViewModel.swift:782-791`, `:830`), the forced `--force` re-run branch (`:782-787`), and the failure excerpt. Reachability needs one attempt to emit 5,000 `onLine` events — one per phase, issue, transform and failure (`ConversionPipeline.swift:165-245`), so this needs a pathological extension producing thousands of per-file issues/transforms. I could not show a reachable case in the shipped engine, hence LOW; the note belongs here because the buffer's invariant is what keeps the readers honest.

Fix: keep the attempt start as an index outside the ring (`attemptStart: Int` alongside a monotonically increasing counter), or seed a fresh ring in `beginAttempt()`.

---

## Non-issues (checked, one line each)

1. **`collectLines` drops a long line's head without setting `truncated`** (`ProcessSupervisor.swift:501-508`) — unreachable for the shipped producer: engine stdout is one small JSON object per event (`EngineEvent.swift:192-220`, largest field is a message/path), and nothing inlines a report; prose on that channel is gone (`NativeEngine` is the only engine).
2. **stderr lines reach the JSONL dispatcher on the same callback** (`NativeEngine.swift:112` passes `{ _, line in }`) — the engine prefixes every stderr line with `vibeduck-engine: ` (`Runner.swift:48,51,90`) and never forwards child output verbatim (`Subprocess` captures it), so `ConversionPipeline.swift:168`'s `hasPrefix("{")` test cannot misfire.
3. **`StagedFolder.makeOwnerWritable` walks symlinks** (`StagedFolder.swift:7-18`) — only entries whose owner-write bit is *unset* are touched, and `setAttributes` on such a target needs rights the app lacks; `SafeUnzip` has already removed links that leave the folder before this runs.
4. **A `.vibeduck-resign-<uuid>` staging folder leaked beside the user's app** on a crash is not adopted as a phantom extension: `ExtensionRecovery.scan` enumerates one level and requires `hasSuffix(".app")` (`ExtensionRecovery.swift:113-118`), which a dot-folder fails.
5. **Hardened-runtime parity between the engine's codesign and the re-signer's** — both pass `--force --sign` with no `--options runtime` (`Packaging.swift:349`, `ExtensionResigner.swift:191`, `scripts/re-sign.sh:69,71`), so the three agree; the converted app is consistently not hardened, which is a notarization question, not a divergence.
6. **Two app instances racing on `history.json`** — the cross-process `O_EXLOCK` on `engine.lock` is taken by the only lease that mutates history from a job (`CLILease.swift:134-144`); a Dev build is isolated by `AppPaths.folderName` by design (`AppPaths.swift:21-23`).
7. **`ProcessSupervisor.runSync`'s `preconditionFailure`** (`ProcessSupervisor.swift:170-172`) cannot fire: `finish()` is the only completion path and it signals before returning (`:527-556`).
8. **`unzip`'s watchdog touching the destination while `extract` deletes it** (`SafeUnzip.swift:160-186`) — the watchdog exits on `box.isFinished` and `directorySize` returns 0 for a missing tree.
9. **`stats.json` / `history.json` read-modify-write races** — every writer is main-actor and the engine slot serializes the only producers of entries.

---

## Appendix — the measurement behind U1

Both archives were built under `/tmp/duckprobe/` (symlink entries via `zip -ry`), run through the same tools and flags the code uses (`/usr/bin/zipinfo -1`, `/usr/bin/unzip -o -qq`), then deleted.

```
6,000 symlink entries (target /etc/passwd, outside the folder):
  zipinfo -1   → 82,899 B
  unzip        → exit 2, stderr 198,000 B (33 B/line, 6,000 lines)

16,000 symlink entries:
  zipinfo -1   → 212,902 B          (maxEntries 20,000 ✔, cap 524,288 ✔)
  unzip        → exit 2, stderr 528,000 B  (> 524,288 → ProcessResult.truncated == true)
```

Both runs land in `SafeUnzip.swift:185`'s `case 2` arm, which reads `result.stderrText` — the head-and-tail buffer — and never looks at `result.truncated`.

---

## Release relevance (publish is paused, so this is a decision list, not a gate)

- **U1** is caused by this diff's cap and sits in the same function F2 hardened. Two-line guard + one pure test. My only real "should land before publish" item.
- **U3** is caused by this diff's deadline. Diagnosis + stats kind; touches `NativeEngine`'s completion signature, `finishUserStep`'s fallback copy, and `ExtensionUpdater`'s identical path.
- **U4** is pre-existing but its worst interleaving now includes a run that a 20-minute deadline can end mid-install; one boolean on `noFlowRunning` closes most of it.
- **U2**, **U5**, **U6**, **U7** are pre-existing and independent of this diff. U2 is the one with a data-loss shape and the cheapest known-good pattern already in the repo.
