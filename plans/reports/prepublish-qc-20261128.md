# 3.0.2 pre-publish QC pass — GLM 5.3 (2026-11-28)

Read-only audit of `git diff v3.0.1..HEAD` (12 commits, including the executor's two fix
commits). No edits, no commits, no release script, no push.

## VERDICT: SHIP

## GRADES

- `2c66bfd` A — reaped-pid guard correct (group-only signal behind `kill(-pid,0)`, FinishFlag
  registered with the pid); forwardingTargets and registry pinned by tests.
- `89b33e9` A — pure perf refactor, one TCC-gated plist read per health check; semantics
  preserved, pinned with fixed bytes.
- `d199a03` A — installSwap extraction behavior-identical, injectable seam, failure-path tests.
- `ac3e2ec` B+ — feature complete with localization and off-main scans, but needed two
  same-diff follow-ups (private(set) scope, costly origin check in row bodies).
- `6cb6c8c` B — minimal correct fix; widening @Published is looser than routed writes, but
  consistent with the view model's style.
- `01be0a7` A — force-finish, WNOHANG reap, zombie-reaper thread, bounded runSync wait all
  queue-safe, tested with a SIGTERM-ignoring fixture.
- `193b44f` A — one-plist origin check matches the resignTargets/health classifiers; tested.
- `bac932f` A — docs-only, correct placement.
- `c0968b3` A — off-main scan with a `found`-injection seam, behavior preserved; pinned.
- `b5a4599` B — right intent, flawed mechanism (`withTaskGroup` waits for the non-cancellable
  child, so the ceiling did not bound the wedge); superseded by `9d7f37b` in the same diff.
- `9d7f37b` A — gate race-free (single resume, always resumed, attach precedes both decides),
  abandon settles IDs/progress/quit-guard, clamp correct; all tested.
- `04b59a3` A — exact filter parity in both views via one shared helper; empty states correct;
  folding/toggle/empty-query tested.

## FINDINGS

1. Medium — `resignOne` had no deadline: a wedged in-process step left `resigningIDs` set
   forever, blocking later bulk runs, auto-update and the quit guard until restart.
   Pre-existing scope, not a regression. **Fixed by the PM after this pass** (`4ed9573`:
   wrap the single re-sign in `withDeadline` + `abandon` on timeout, same as the bulk loops).
2. Low — when work wins the `withDeadline` race, the losing timer task is never cancelled; one
   suspended `Task.sleep` per record lingers up to 15 min, then harmlessly calls `decide`.
3. Low — the late-progress guard keys on `rec.id`; a re-signed record whose abandoned work
   later un-wedges can fire a stale callback. Improbable; next-patch candidate.
4. Low — `installedOrigin` does a synchronous Info.plist read per row body on the main thread;
   cheap per read, nonzero under bulk progress re-renders.
5. Low — one zombie-reaper thread per force-finished live child, held until the child dies.
   Bounded and documented.

## OBJECTION_RULINGS

Executor raised none. Two of QC's own suspicions checked and rejected: (1) "DeadlineGate can
double-resume or leak" — rejected, `decide` is one-shot under the lock and both racers always
call it; (2) "forceFinish can block the supervisor queue via awaitExit" — rejected, `awaitExit`
runs on the spawn-time reaper thread and `finish()` only does a WNOHANG reap.

## REMAINING_RISKS

1. Abandoned bulk work keeps running unobserved; if it un-wedges it can `replaceItemAt` a
   bundle concurrently with a later flow on the same record — narrow window, bounded by the
   supervisor force-finish and per-tool timeouts.
2. (Resolved post-pass by `4ed9573`) A wedged single re-sign used to freeze `resignBusy` until
   restart.
3. No direct test pins the late-progress-ignore guard itself (abandon test covers ID removal).

None are blockers for 3.0.2; all are candidates for the next patch.

## TESTS (run read-only by QC)

- `bash scripts/test.sh` — all green: 851 app tests, 0 failures, all gates pass (copy tables
  478 keys, localization literals 348 vi keys, appcast writer, release dry run, re-sign sweep,
  batch-test picker).
- `cd Engine && swift test` — 298 tests, 0 failures, 3 skipped.
- `python3 -I scripts/gen-copy.py --check` — ok, 478 keys match.
