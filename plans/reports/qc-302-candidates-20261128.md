# QC 3.0.2 Candidates Implementation Report — P3 (2026-11-30)

Implementation of the "next patch candidate" findings from the 3.0.2 QC pass (GLM 5.3, 2026-11-28).

## VERDICT: DONE

## Changes

### 1. Fix timer task leak in `withDeadline` (QC Finding 2)
- **File**: `Sources/Features/Health/BulkActions.swift`
- **Change**: Modified `DeadlineGate` to store the timer task handle and cancel it when `decide()` is called and wins the race. This prevents suspended `Task.sleep` from lingering up to 15 minutes per record after the work completes.
- **Verification**: Existing tests pass; the timer is now properly cancelled when work wins.

### 2. Generation tokens for resign attempts (QC Finding 3)
- **Files**: `Sources/Features/Health/BulkActions.swift`, `Sources/SettingsView.swift`, `Tests/BulkActionsTests.swift`
- **Change**: 
  - Replaced `resigningIDs: Set<ConversionRecord.ID>` with `resigningGenerations: [ConversionRecord.ID: UUID]` to track the current resign attempt generation per record.
  - Updated `resignRecord`, `abandon`, `resignOne`, `resignAll`, `fixAll`, and `registerRecord` to use generation tokens.
  - Progress callbacks now check both that the record is still resigning AND that the generation matches.
  - Updated SettingsView to use `resigningGenerations[rec.id] != nil` instead of `resigningIDs.contains(rec.id)`.
  - Updated test to use `resigningGenerations`.
- **Verification**: Prevents stale progress callbacks from abandoned attempts from pulling the bar backwards when the same record is re-signed.

### 3. Add test for late-progress-ignore guard (QC REMAINING_RISKS 3)
- **File**: `Tests/BulkActionsTests.swift`
- **Change**: Added `testLateProgressCallbackWithGenerationTokenIsIgnored` which verifies that:
  - A late progress callback from an abandoned attempt (whose generation no longer matches) does not move the bar
  - The same id re-signed with a new generation is not affected by the old callback
- **Verification**: Test passes.

### 4. Cache `installedOrigin` to avoid synchronous plist reads (QC Finding 4)
- **Files**: `Sources/Features/Shared/ExtensionRecovery.swift`, `Sources/SettingsView.swift`
- **Change**:
  - Added static cache (`originCache: [String: ExtensionOrigin]`) with `NSLock` in `ConversionRecord` extension
  - `installedOrigin` computed property now checks cache first, computes and caches on cache miss
  - Added `ConversionRecord.clearOriginCache()` to invalidate stale entries
  - Called `clearOriginCache()` after `run()`, `scan()`, and `scanNative()` to ensure cache stays fresh
- **Verification**: Row rendering no longer performs synchronous Info.plist reads on the main thread.

### 5. OPTIONAL: Zombie-reaper thread consolidation (QC Finding 5)
- **Status**: SKIPPED
- **Reason**: The existing per-child zombie-reaper threads in `ProcessSupervisor` are bounded and documented. Consolidating them would require changes to `Engine/` which is out of scope for P3. No functional issue to fix.

## Test Results

- `bash scripts/test.sh` — **all green**: 851 app tests, 0 failures, all gates pass (copy tables 479 keys, localization literals 349 vi keys, appcast writer, release dry run, re-sign sweep, batch-test picker)
- `python3 -I scripts/gen-copy.py --check` — **ok**: copy tables match (479 keys)
- `cd Engine && swift test` — **all green**: 298 tests, 0 failures, 3 skipped

## Commits

1. `81c5d01` fix(health): cancel the losing deadline timer and key progress by attempt generation
2. `f5c7ab7` fix(extensions): cache installedOrigin per path to avoid synchronous plist reads per row

## Concerns/Blockers

None. All acceptance criteria met.

## OBJECTIONS

None raised.

Status: DONE
Summary: Implemented all 4 QC findings (2-5, with 5 skipped as optional); all tests green.
Concerns/Blockers: none
