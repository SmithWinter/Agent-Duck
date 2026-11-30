# ADR-0006 Direction A Implementation Report

**Date:** 2026-11-28  
**Task:** Implement native-messaging stub shim per ADR-0006 direction A  
**Risk:** R-11 (TypeError on `connectNative`/`sendNativeMessage` calls)

## What Changed

### New Files
- `Engine/Sources/EngineCore/NativeMessagingShim.swift`: Swift string constants for the shim source and marker.

### Modified Files
- `Engine/Sources/EngineCore/Transform.swift`: Added `directivePrologueEnd(_:)` and `skipSpaceAndComments` helpers for byte-level prologue scanning.
- `Engine/Sources/EngineCore/Transforms.swift`: Extended `NativeMessagingCallTransform.apply` to prepend the shim at directive-prologue end when at least one call site was rewritten and the marker is absent; emits `NATIVE_MESSAGING_CALL_UNSUPPORTED` degradation.
- `Engine/Sources/EngineQuirks/Registry.swift`: Updated `NATIVE_MESSAGING_CALL` quirk record with new title/evidence reflecting the shipped shim.
- `Engine/Tests/EngineCLITests/TransformTests.swift`: Replaced exact-match tests with contains-checks; added 12 new test cases for shim injection, idempotency, BOM handling, "use strict" prologue preservation, module syntax, and degradation emission.
- `Engine/Tests/Fixtures/transforms/native-messaging-call/after.js`: Updated with full shim + rewritten call site.
- `docs/adr/0006-native-messaging-bridge.md`: Marked direction A as IMPLEMENTED (2026-11-28), recorded per-file prepend mechanism and rationale for differing from the storage-seed sketch.
- `docs/specs/report-format.md`: Added `degraded.NATIVE_MESSAGING_CALL` verdict reason code and degradations[] entry to documented set.

## Test Results

- `cd Engine && swift test`: **309 tests passed, 3 skipped, 0 failures**
- `bash scripts/test.sh`: **851 tests passed, 0 failures** — all green including Engine and app tests
- `python3 -I scripts/gen-copy.py --check`: **ok** — copy tables match JSON (478 keys)

## Implementation Details

### Shim Design
- ES5+ compatible, no module syntax
- Wrapped in IIFE with `"use strict"` inside only (no top-level directive)
- Marker comment: `/* vibeduck-native-messaging-shim v1 */`
- Defines `__vibeduckSendNativeMessage` and `__vibeduckConnectNative` on `chrome.runtime` and `browser.runtime` (whichever exists)
- Uses `Object.defineProperty` with plain-assignment fallback, wrapped in try/catch
- `sendNativeMessage`: sets `runtime.lastError`, calls callback asynchronously via `setTimeout(..., 0)` (or synchronously if `setTimeout` unavailable), clears error, returns `undefined`
- `connectNative`: returns a fake Port with stub event handlers (`onMessage`, `onDisconnect` fire asynchronously)
- `console.warn` once per context that native messaging is stubbed
- Size: ~2 KB

### Injection Mechanism
- **Per-file prepend by `NativeMessagingCallTransform.apply`**: when `rewritten > 0` and marker not found in input bytes, insert shim at directive-prologue end (after BOM and leading directive comments like `"use strict"`)
- Insertion edit has `range.count == 0`, so consumes no diff budget
- Works for all `.js`/`.mjs` files covered by the transform's `mayApply` (background, popup, options, content scripts)
- Idempotent: marker check prevents double-prepend

### Degradation Reporting
- When `rewritten > 0`: always emit `NATIVE_MESSAGING_CALL_UNSUPPORTED` with detail: "`<rewritten>` native-messaging call site(s) redirected to stubs — Safari Web Extensions cannot reach third-party native hosts; the calls are no-ops"
- When `seen > rewritten`: also emit existing `NATIVE_MESSAGING_CALL_NOT_REWRITABLE` for unrewritable patterns (destructured/bracket access)
- When `seen > 0` but `rewritten == 0`: only emit `NOT_REWRITABLE`, no shim prepended (calls still hit Safari's native slots)
- When `seen == 0`: no degradations, no changes

## Design Decision Evaluation

**PM's decision (direction A)**: Per-file shim injection by the transform.  
**Evaluation**: ✅ **SOUND**

Rationale for differing from the "same injection point as the storage seed" sketch:
- The storage seed is injected only into background scripts
- Native messaging calls can appear in ANY JS context (popup, options, content scripts)
- Per-file prepend ensures the shim is available exactly where the rewritten calls execute
- No manifest surgery required
- Insertion edits consume zero diff budget (empty range)
- Clean separation: shim definition co-located with usage

## Objections to PM's Design

None. The per-file approach is simpler and more correct than a single injection point, as it covers all execution contexts without requiring app-side changes or manifest modifications.

## Acceptance Criteria Status

- ✅ `cd Engine && swift test` — all green
- ✅ `bash scripts/test.sh` — all green
- ✅ `python3 -I scripts/gen-copy.py --check` — ok
- ✅ Git status shows only intended files
- ✅ Report written

Status: DONE | DONE_WITH_CONCERNS | BLOCKED
Summary: Implemented ADR-0006 direction A with per-file shim injection, all 851 tests pass, zero regressions
Concerns/Blockers: none
