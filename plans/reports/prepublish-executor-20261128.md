# 3.0.2 pre-publish executor pass — DeepSeek V4.1 Flash (2026-11-28)

Scope: deep review of `git diff v3.0.1..HEAD` (12 commits at review start) as the QC gate
for the 3.0.2 release. Review-and-fix pass, not a redesign. Executor worked on main in the
shared checkout, committed locally, never pushed, never touched versions/changelogs/release.

## FINDINGS (3 defects, all fixed)

1. **`withDeadline` never abandoned anything (high).** It raced its two tasks through
   `withTaskGroup`, but a group waits for every child it started before returning. The child
   that matters is the one that cannot be cancelled — a blocked off-pool thread, a call parked
   in an uninterruptible syscall — so the wait lasted the whole wedge: exactly the freeze the
   15-minute ceiling was added to end. Measured: work that should be abandoned at 0.2 s
   returned at 3.00 s.
2. **Abandoned-record state leak (high).** A record the ceiling gives up on may never return,
   so nothing would remove its row from `resigningIDs`: that reads as a re-sign in flight for
   good, blocking every later bulk run, the store rebuild, the auto-update and the quit guard
   behind a run that already reported its failure. Late progress callbacks from the abandoned
   record could also pull the progress bar backwards.
3. **Unclamped `Task.sleep` nanoseconds (medium).** A negative, infinite or absurd ceiling
   would trap the conversion or overflow the multiply.
4. **Settings native list ignored the search/attention filter (medium).** The Settings
   extension list filtered converted rows but listed every native host regardless: a query
   matching nothing showed "no matches" beside a full native list, and the "needs attention"
   view listed extensions this app explicitly cannot touch. The recent-conversions panel
   already narrowed them.

## FIXES (2 commits)

- `f47a300` fix(health): abandon a bulk record past its ceiling instead of waiting for it —
  the race now resolves through a one-shot continuation gate (`DeadlineGate`, NSLock +
  `CheckedContinuation`: attach precedes both spawns, `decide` nils the continuation under the
  lock so exactly one racer resumes the caller), so the deadline resumes the caller itself and
  the work's own task is cancelled and left behind. The loop settles the abandoned record via
  `abandon(rec:progressRange:)` (removes the id from `resigningIDs`, moves the bar past the
  slice), and `resignRecord`'s progress callback ignores records no longer in `resigningIDs`.
  `sleepNanoseconds` clamps at both ends. Tests: completion, timeout, uncancellable-abandon,
  clamp, abandon — in `Tests/BulkActionsTests.swift`.
- `4c12bbd` fix(extensions): narrow the native list with the same search as the rows above —
  one shared `ExtensionListFilter.native(entries:query:onlyProblems:)` used by both
  `SettingsView` and `UserModeView.RecentConversions`; empty states account for native rows
  before claiming nothing to show. Tests in `Tests/ExtensionListFilterTests.swift`.

## OBJECTIONS

None raised.

## TESTS

- `bash scripts/test.sh` — all green: 851 app tests, 0 failures, plus every gate (xcodegen,
  appcast writer, release dry run, re-sign refusal sweep, copy tables 478 keys, localization
  literals 348 vi keys, batch-test picker).
- `cd Engine && swift test` — 298 tests, 0 failures, 3 skipped.

## COMMITS

- `f47a300` fix(health): abandon a bulk record past its ceiling instead of waiting for it
- `4c12bbd` fix(extensions): narrow the native list with the same search as the rows above
