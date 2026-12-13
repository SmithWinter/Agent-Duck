# Final independent review — 8 local commits on top of the 3.0.2 tag

**Date:** 2026-11-30
**Reviewer:** independent review sub-agent (read-only)
**Scope:** `git diff 10ffa1e..HEAD` — `98d79de`, `4529f71`, `8941411`, `881f821`, `c8942d4`, `b439e93`, `509c9b2`, `4363820`, `c9c3340`
**Branch:** main (nothing pushed; worktree clean before and after this review)

Status: DONE_WITH_CONCERNS
Summary: All three gates are green (engine 310 tests, app 867 tests, copy tables 479 keys) and the R-05 Xcode gate, the deadline/generation rework and the origin cache are sound in their main paths. One critical defect blocks publish: the native-messaging shim is inserted at the directive-prologue end without a separating semicolon, so any file whose `'use strict'` has no trailing `;` is rewritten into `'use strict'(function(){…})()` and dies with a `TypeError` before its first statement — silent, since the transform's three post-conditions all still pass. Four medium findings follow (a re-sign spinner that can stick forever, an invalidation hole in the new origin cache, duplicate degradation ids, and a report spec example that does not match emitted output).

## Findings

### 1. CRITICAL — shim prepend loses ASI safety when the directive prologue ends at a line terminator

`Engine/Sources/EngineCore/Transforms.swift:429-430` inserts `NativeMessagingShim.source + "\n"` at `directivePrologueEnd(input.bytes)`. `Engine/Sources/EngineCore/Transform.swift:414-441` ends the prologue at the *line terminator* when the directive has no semicolon:

```swift
i = skipSpaceAndComments(bytes, from: i + 1, crossingLines: false)
if i < bytes.count, bytes[i] == UInt8(ascii: ";") { end = i + 1 }
else if i >= bytes.count || bytes[i] == 0x0A || bytes[i] == 0x0D { end = i }   // ← insertion point is the newline
```

The insertion lands *between* the string literal and its newline, so the shim's first line glues onto the directive. There is no semicolon between them, and the shim's first statement is `(function () {…})();` — a leading `(` continues the directive, so ASI does not fire.

Proven end-to-end through the real engine binary (`Engine/.build/debug/vibeduck-engine`), not by inspection:

```
input : 'use strict'\nchrome.runtime.connectNative("com.example.host");\n
output: 'use strict'/* vibeduck-native-messaging-shim v1 */\n(function () {\n    'use strict';\n…
node  : THROWS: TypeError: "use strict" is not a function
```

Same result for the two other shapes on the same code path:
- CRLF directive (`'use strict'\r\n…`) → identical output shape, throws.
- block comment before the directive (`/* c */\n'use strict'\n…`) → identical output shape, throws.

Consequences: the file's first statement throws, so nothing in that script runs (background worker, popup, options page, content script all equally), **and** strict mode is silently lost. This is strictly worse than the bug the commit set out to fix (R-11): a throwing `connectNative` call at least let the statements before it run. It is also invisible downstream — `TransformRunner` checks diff budget (`range.count == 0` for an insertion, so 0 bytes), parse check (the merged text still parses), and idempotency (all three pass), and the run reports `ok: true`. Trigger frequency is low in minified bundles (they emit `";`), so this is a narrow trigger with total impact; I rate it critical because the output is a dead script that ships silently.

Suggested fix: emit a separator when the byte before the insertion point is not `;`.

```swift
let prologueEnd = directivePrologueEnd(input.bytes)
let needsSemicolon = prologueEnd > 0 && input.bytes[prologueEnd - 1] != UInt8(ascii: ";")
    && input.bytes[prologueEnd - 1] != 0x0A && input.bytes[prologueEnd - 1] != 0x0D
edits.replace(prologueEnd..<prologueEnd,
              with: (needsSemicolon ? ";\n" : "") + NativeMessagingShim.source + "\n")
```

Simplest robust alternative that needs no reasoning about the previous byte: always insert `";\n" + shim` when `prologueEnd > 0` (a leading empty statement is harmless at offset 0 too). Add three regression tests: no-semicolon directive, no-semicolon directive with CRLF, and a block comment before a no-semicolon directive; each must assert the output contains `'use strict';` or at least that the file evaluates. A cheap, high-value extra assertion: `ParseCheck` cannot see this class of bug, so consider asserting the merged prefix does not start with a directive immediately followed by `(`.

Related, pre-existing, same class (not introduced here, worth fixing in the same pass): `Sources/Features/KeepSettings/BackgroundHookPatcher.swift:61-66` also inserts at `directivePrologueEnd` and only prefixes `"\n"`, which does not prevent the join when the inserted text starts with `(`.

### 2. MEDIUM — a re-sign row can stay in "resigning" for good (fix-all, `.notRegistered`, no installed path)

`Sources/Features/Health/BulkActions.swift:341-345` pre-claims the generation for the fix-all branch, then calls `registerRecord` through the deadline. `registerRecord` (`:376-380`) does:

```swift
guard let path = rec.installedPath else { return }   // ← returns before the defer is installed
let gen = generation ?? UUID()
resigningGenerations[rec.id] = gen
defer { resigningGenerations.removeValue(forKey: rec.id) }
```

An early return therefore leaves the caller's pre-claimed generation in the dictionary, and the loop's `.completed(.success)` branch (`:349-350`) only moves `resignProgress`; it never clears the generation. The row spins forever and `resignBusy` (`:40`) stays true, which blocks every later bulk run, the store rebuild, the auto-update and the quit guard until relaunch — exactly the failure the `abandon` doc comment (`:170-180`) exists to prevent.

Reachability: `issues[rec.id] == .notRegistered` normally implies a non-nil installed path (`ExtensionHealthMonitor.swift:141-148` only scans records with a readable path), but `installedPath` is optional and `ConversionHistory.markUpdated(... installedPath: String? ...)` can set it to nil while a stale badge is still on screen, so a narrow TOCTOU window exists. Not covered by any test.

Suggested fix: move the `defer`/generation install above the guard, or drop the loop-level pre-claim for the `notRegistered` branch and let `registerRecord` own the claim:

```swift
func registerRecord(_ rec: ConversionRecord, generation: UUID? = nil) async throws {
    let gen = generation ?? UUID()
    resigningGenerations[rec.id] = gen
    defer { if resigningGenerations[rec.id] == gen { resigningGenerations.removeValue(forKey: rec.id) } }
    guard let path = rec.installedPath else { return }
    …
}
```

That also removes the asymmetry with `resignRecord` (`:163-166`), which deliberately removes only when it still owns the row; `registerRecord` currently removes unconditionally.

### 3. MEDIUM — the origin cache is not invalidated by the mutation that most often changes an origin

`Sources/Features/Shared/ExtensionRecovery.swift:265-291` caches `ExtensionOrigin` per path, and `clearOriginCache()` (`:294-297`) is called from exactly three places: `run` (`:105`), `scan` (`:121`), `scanNative` (`:141`).

Reads and writes are correctly under `originCacheLock`, and no read happens outside it — thread safety is fine. The hole is invalidation: the post-conversion path (`Sources/ConverterViewModel.swift:552-569`) does `history.add(...)` then `ExtensionHealthMonitor.shared.scanSoon()`, and neither goes through `clearOriginCache`. So if a path was classified `.native` before (an App Store build of the same name at `/Applications/<name>.app`), and a conversion then installs over that same path, the row keeps reading `.native` from the cache until some unrelated scan clears it. Consequences: the row shows the wrong origin label and `resignTargets` skips the app, so the freshly converted extension cannot be re-signed.

Suggested fix: call `ConversionRecord.clearOriginCache()` in `recordFinishedRun` after `history.add`, and in whatever path the updater rebuilds an app in place; or key the cache on `(path, mtime)` so replacement invalidates it without a global flush.

### 4. MEDIUM — two degradations share one id, so the caveat list and `counts.degraded` disagree

`Engine/Sources/EngineCore/Transforms.swift:441-452` appends `NATIVE_MESSAGING_CALL_UNSUPPORTED` in addition to `NATIVE_MESSAGING_CALL_NOT_REWRITABLE`, and both become report entries keyed by the quirk (`ReportStage.swift:87-99`: `id: quirk?.rawValue ?? id.rawValue`). A file with one destructured *and* one member-form call therefore emits two entries with the same id:

```
caveatCount: 2
 - degraded.NATIVE_MESSAGING_CALL | 1 call site(s) are destructured or bracket-accessed
 - degraded.NATIVE_MESSAGING_CALL | 1 native-messaging call site(s) redirected to stubs …
degradation ids: ['NATIVE_MESSAGING_CALL', 'NATIVE_MESSAGING_CALL']
```

This also breaks the spec invariant at `docs/specs/report-format.md:402` (`counts.degraded == number of degradations with state == degraded`): `ReportStage.swift:98-99` increments `counts.degraded` once per *transform*, while `Report.swift:534` counts *degradations*. Any consumer keyed by degradation id collapses or double-counts.

Suggested fix: keep one degradation per quirk id — fold both reasons into one entry (detail lists both counts), or give the second reason its own id.

### 5. MEDIUM — the updated report spec example does not match what the engine emits

`docs/specs/report-format.md:330-340` now documents the native-messaging degradation as:

```json
{ "id": "native-messaging-call", "capability": "chrome.runtime.connectNative / sendNativeMessage",
  "userImpact": "Tính năng native messaging không hoạt động." }
```

A real run emits (`~/Library/Application Support/Vibeduck/reports/20261130-063813/CONVERSION_REPORT.json`):

```json
{ "id": "NATIVE_MESSAGING_CALL", "capability": "quirk.native-messaging-call",
  "userImpact": "Chưa xác định." }
```

Three mismatches: id casing/shape, capability text, and `userImpact` falling through to the `default` placeholder in `ReportStage.userImpact(forReason:)` (`ReportStage.swift:276-289`). The doc is the report contract and the vietnamese placeholder is the string a user actually reads, so the doc currently promises behaviour the code does not implement. Suggested fix: add `NATIVE_MESSAGING_CALL_UNSUPPORTED` to `userImpact(forReason:)` with the consequence the spec states, and make the spec example match the emitted id (`degraded.NATIVE_MESSAGING_CALL`), or state explicitly that the example is illustrative.

### 6. LOW — `DeadlineGate` reads `timerTask` outside its lock

`Sources/Features/Health/BulkActions.swift:437-447` builds `let waiting = continuation` under the lock, then reads `timerTask` after `unlock()` (`:444`), while `setTimer` (`:426-431`) writes it under the lock. I traced every interleaving: no timer leaks (if `decide` misses the assignment, `setTimer` sees `continuation == nil` and cancels the timer itself), and the continuation is resumed exactly once. So this is a formally unsafe read rather than a behavioural bug — but it is the kind of thing ThreadSanitizer flags. Suggested fix: capture `let timer = timerTask` inside the critical section and cancel outside it.

### 7. LOW — dead branch in `withDeadline`

`Sources/Features/Health/BulkActions.swift:231`: `if gate.decide(.completed(value)) { }` — an empty body that exists only to document the cancellation. `decide` is already `@discardableResult`; write `_ = gate.decide(.completed(value))` or drop the statement and keep the comment.

### 8. LOW — R-05 verification command in the runbook points at a path that does not exist

`docs/risk-register.md:77` adds `grep -n "minimumXcodeVersion" Sources/Core/CLIRunner.swift`, but the file is `Sources/CLIRunner.swift` (root); `Sources/Core/CLIRunner.swift` is absent. The command fails, so the documented check cannot pass. The R-05 mitigation text also names the same wrong path.

### 9. LOW — the too-old-Xcode surfaces offer "get" / "reinstall", not "update"

For `.tooOld`, `Sources/Features/Setup/SetupView.swift:296` maps the action name to `setup.action.xcode.get` ("Fetch Xcode" / "Tải Xcode") and `:330-332` calls `openXcodeInstall()`; `Sources/UserModeView.swift:630-645` labels its primary button `main.xcode.reinstall.button` ("Reinstall Xcode" / "Cài lại Xcode"). A user whose Xcode is 15.x needs to *update*, not fetch or reinstall. Low severity, but it is the sentence a blocked user reads first.

### 10. LOW — the new generation test does not exercise production code

`Tests/BulkActionsTests.swift:168-206` re-implements the generation guard inside the test's own closure and then asserts the guard works. It passes even if the real guard in `resignRecord` (`BulkActions.swift:154`) is deleted. Suggested fix: drive `resignRecord` with a progress callback and assert that a callback from a superseded generation does not move `resignProgress`.

### 11. LOW — marker check is a raw byte scan, so a mention inside a string disables the shim

`Engine/Sources/EngineCore/Transforms.swift:428` skips the prepend when the file *contains* `vibeduck-native-messaging-shim v1` anywhere, including inside a string literal or an unrelated comment. The inverse case (a previously converted, then re-converted file) is handled correctly — the marker is real there. Unlikely, and fails in the direction of a thrown call rather than broken output.

### 12. LOW — the minimum-version rationale comment is factually wrong

`Sources/CLIRunner.swift:115-118` justifies `minimumXcodeVersion = (16, 0)` with "it ships `safari-web-extension-packager`", but that tool has shipped since Xcode 12/13; the floor is a support decision, not a capability boundary. Code and docs agree on 16.0, so this is a comment fix only — but a future maintainer will use that sentence to decide whether lowering the floor is safe.

### 13. INFO — `parseXcodeVersion` fails open, and CRLF has no regression test

`Sources/CLIRunner.swift:144-157`: the first-line split plus `trimmingCharacters(in: .whitespacesAndNewlines)` does handle CRLF correctly (the `\r` is trimmed before parsing), and the tests cover the two-line real output, beta/RC suffixes, garbage and a reversed line order. Behaviour on `nil` is fail-open (`:214-217` → `.ready`), which I agree with — but a parse failure on an Xcode that genuinely cannot build will now silently skip the gate. Consider recording it as a report caveat rather than returning `.ready` with no trace. Worth adding one CRLF assertion while the tests are being touched.

## Answers to the eight checks

1. **Shim injection edge cases.** BOM: correct (insertion starts at offset 3, BOM preserved) — verified by the existing test and by reading the scanner. ES modules: correct, a statement before `import`/`export` is legal at module top level. Empty files/HTML-style comments: offset 0, shim first, harmless (and `<!--` was already Annex-B legal only in classic scripts). Rewritten call site at offset 0: correct, covered by `testShimPrependedWithSingleCallSite`. CRLF: insertion point is derived correctly, but it reproduces finding 1. **A directive with no trailing semicolon breaks the file — finding 1, critical.** Marker-inside-a-string: finding 11.
2. **EditList ordering / overlap.** Insertion at the same offset as a rewrite is deterministic now (tie-break on `upperBound`, `Transform.swift:367-372`, covered by `testInsertionAtSameOffsetAppliesBeforeRewrite`). A *partial* overlap throws `TransformContractViolation.overlappingEdits` (`:377-380`) — the run fails loudly; it does not corrupt output or silently drop. That is the right contract, and `apply` is correct as written.
3. **`parseXcodeVersion` / fail-open.** CRLF-safe, real-output-safe (second line dropped before `Int` parsing). Fail-open on `nil` is the right default for R-05 (a false block is worse than a late build failure); see finding 13.
4. **`DeadlineGate`.** No double resume: `continuation` is nil'd under the lock by the first `decide`, so a second caller gets `false`; the first `decide` also cancels the loser. No hang: both tasks always reach `decide` (`try? await Task.sleep` swallows cancellation and falls through). `setTimer` after `decide` is handled and cancels the timer rather than leaking it. Remaining nit: finding 6.
5. **`resigningGenerations`.** No double-resume and no backwards-progress path I could construct: the progress callback runs on the main actor inside `Task { @MainActor in … }`, `resignProgress` is only assigned from a slice's own `lowerBound`/`upperBound`, and `abandon` moves it to the slice end. Rows at risk of sticking: finding 2 (fix-all). Late completion of a cancelled attempt cannot delete a newer attempt's generation — `resignRecord` guards on equality, which is the right call.
6. **`originCache`.** Thread-safe (all writes under `NSLock`, reads copied out). Invalidation is incomplete: finding 3.
7. **Clean room / secrets.** `grep -ic viaduct` over the full diff: **0**. Identifiers beginning with `__viaduct`: **0**. `~/.viaduct` paths: **0**. The new shim only uses the `__vibeduck*` prefix. `git diff --name-only 10ffa1e..HEAD | grep -i sparkle-private-key` → none; worktree clean. Compliant.
8. **Localization.** `main.xcode.too_old.title` is present with `standard` + `agent` variants in `copy-main.json` and in all four generated `Copy*.strings` (en/vi × standard/agent); the new interpolated literal has its `vi` entry in `Localizable.strings` (`"Xcode %@ is too old; …" = "Xcode %@ quá cũ; …"`, two `%@` in the same order). `python3 -I scripts/gen-copy.py --check` → ok, 479 keys. No missing string. Finding 9 is a copy-wording issue, not a missing key.

## TestsRun

| Command | Result |
|---|---|
| `cd Engine && swift test` | `Executed 310 tests, with 3 tests skipped and 0 failures` (11.8s) |
| `bash scripts/test.sh` | `Executed 867 tests, with 0 failures`; then `ok: appcast writer`, `ok: a dry run publishes nothing`, `ok: re-sign sweep continues past refusals and exits non-zero`, `ok copy tables match the JSON (479 keys)`, `ok: every String(localized:) literal has a vi entry`, `ok: batch test picker + stats + reports + store id parser`, final line `all green` |
| `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (479 keys)` |
| `Engine/.build/debug/vibeduck-engine` on crafted archives | 3 conversions, all reported `ok: true`; findings 1 and 4 reproduced from the produced files and the emitted report JSON |

All three gates pass. The critical finding is invisible to all of them, which is why it needed an end-to-end conversion to surface.

## Objections

- **Insertion consumes no diff budget.** Agreed, and verified: `TransformRunner.swift:67` sums `range.count`, so an insertion is 0 bytes. But this is exactly why the budget cannot catch finding 1 — the shim can turn a working file into a dead one and still show `diffBytes: small`. The post-condition set has no "the merged file still starts the same way" check. I would not add a fourth mandatory post-condition for this, but I would add the three regression tests in finding 1 rather than relying on the contract.
- **One degradation per quirk is a design assumption, not an invariant.** Two reasons for one quirk is legitimate (destructured + rewritten are genuinely different user-facing consequences). The fix should be in the report layer — a stable per-entry id — not in suppressing the second reason.
- **`minimumXcodeVersion = 16.0`** is a product/support call, not mine to change; code and docs agree, so I am only flagging the rationale comment (finding 12).
- **Fail-open in `xcodeStatus()`** is the right call for R-05 and I am not asking for it to change — only for the unparsed case to leave a trace (finding 13).
- **Shim semantics.** `onDisconnect` firing via `setTimeout` with listeners captured at execution time (not at fire time) is correct: a listener attached synchronously after `connectNative` returns still runs, and the `fired` guard keeps `disconnect()` from firing handlers twice. `sendNativeMessage` sets `lastError` slightly earlier than Chrome does (before the callback, rather than only inside it), which can be observed by code that reads `lastError` synchronously right after the call — acceptable for a stub, not worth changing.
- **Process note.** `tools.process.start` was unavailable in this environment, so the two suites had to run in the foreground; detached `nohup` jobs are reaped when the shell call returns. Anyone re-running this should use `bash` with a 300s timeout rather than trying to background the suites.

---

## PM resolution (2026-11-30, commit 9b67440)

| # | Severity | Resolution |
|---|---|---|
| 1 | critical | FIXED — insertion is now semicolon-aware (`;\n` when the byte before the insertion point is not `;`/EOL), 3 regression tests (no-`;` directive, CRLF, comment+directive). Verified at language level: `'use strict'\n(function(){})()` throws, with `;` runs. BackgroundHookPatcher needed no change — its seed already starts with `;`. |
| 2 | medium | FIXED — `registerRecord` claims the generation and installs the ownership-checked `defer` before the `installedPath` guard, so an early return releases the row. |
| 3 | medium | FIXED — `ConversionRecord.clearOriginCache()` after `history.add` in `recordFinishedRun`. |
| 4 | medium | FIXED — one degradation entry per file; both facts folded into `detail`. `testBothDegradationsWhenSeenGreaterThanRewritten` updated to assert the folded entry. |
| 5 | medium | FIXED — `userImpact(forReason:)` has real vi strings for both reasons; spec example now matches emitted shape (`NATIVE_MESSAGING_CALL` / `quirk.native-messaging-call`). |
| 6 | low | FIXED — `timerTask` captured under the lock, cancelled outside it. |
| 7 | low | FIXED — empty `if` body replaced with a plain `gate.decide(...)` call. |
| 8 | low | FIXED — risk-register verification command now points at `Sources/CLIRunner.swift`. |
| 9 | low | FIXED — new copy keys `main.xcode.update.button` / `setup.action.xcode.update` ("Update Xcode" / "Cập nhật Xcode", agent variants included), used by UserModeView and SetupView for `.tooOld`. |
| 10 | low | NOTED — the generation test still drives the guard directly; `resignRecord` needs a signer seam to drive end-to-end. The ownership guard itself is covered by the abandon test. |
| 11 | low | ACCEPTED — marker inside a string literal skips the shim, which fails toward the pre-fix TypeError, not toward corrupted output. |
| 12 | low | FIXED — comment now says 16.0 is a support floor, not a capability boundary. |
| 13 | info | FIXED (CRLF) — parser splits on `\.isNewline` (covers `\r\n`) and a CRLF assertion was added; the earlier `split(separator: "\n")` left a trailing `\r` that broke `Int` parsing. Fail-open on nil kept deliberately. |

Gates after fixes: engine 313 tests / 0 failures; app 867 tests / 0 failures (`all green`); `gen-copy.py --check` ok (481 keys).
