# Pre-publish deep review 3.0.1 — QC supervisor

Date: 2026-11-26. QC: GLM 5.3 (`zai-glm-5-3`, provider `acpRegistry_mistral_vibe`), read-only, spawned from the PM thread.
Scope: only the executor's commits on top of the release candidate `692ef21` — `db1ed7e`, `dbd29c6`, `ae7d9c5` (`git diff 692ef21..HEAD`), plus the executor's report `prepublish-executor-20261126.md` and its rulings on `audit-3-0-1-engine-gui-20261126.md`.
No code edited, nothing committed, nothing pushed, `scripts/release.sh` not run. this file is the only write. A throwaway worktree at `692ef21` under `/tmp` was used for the pre-fix test check and removed afterwards; the main tree was never touched (verified clean after removal).

## 1. Fix grading

### F1 — host with no bundle id adopted into the history: **CORRECT**

- Root cause verified against `git show 692ef21:Sources/Features/Shared/ExtensionRecovery.swift`: `read(appAt:)` guarded only `!ExtensionOrigin.isNative(bundleID:)`, and `isNative(bundleID:)` documents and implements false-for-empty (`!bundleID.isEmpty && …`), so a host with a Safari appex and **no** `CFBundleIdentifier` passed the guard and came back `Found` with an empty bundle id.
- The consequence claim holds: matching to the app is by bundle id (the `Found.bundleID` doc says it is "what a record matches on when its app has moved"), while `scan` skips only by `standardized(installedPath)`; a moved re-install would therefore re-adopt under a new record every time.
- Fix verified at the current `ExtensionRecovery.swift:133-137`: `guard !bundleID.isEmpty, !ExtensionOrigin.isNative(bundleID: bundleID)` now agrees with `ExtensionOrigin.of`, which already required the id. Minimal, cause-aligned, no contract changed for named bundles.
- Regression test proved real: in the `692ef21` worktree with only `testIgnoresAHostWithNoBundleID` added, the class ran 23 tests with exactly 1 failure — that test (`ExtensionRecovery.read` returned a nameless host). It passes on HEAD as part of the 818-green window.

### F2 — capture cap truncated the listing SafeUnzip parses: **CORRECT**

- Root cause verified: at `692ef21`, `SafeUnzip.checkListing` parsed `names.stdout` from the very buffer `ProcessRun.appendCapped` caps (256 KiB head + 256 KiB tail, cut past 512 KiB, pre-fix with no signal), so past the cap the count check (`maxEntries = 20 000`, confirmed `SafeUnzip.swift:22`) and `isUnsafeEntryName` only saw part of the list. The ≈13 000 × 40-byte-names ≈ 512 KiB figure is arithmetically right: real archives can cross it while under the declared 20 000-entry limit.
- Fix verified: per-run `truncated` on `ProcessResult` (`ProcessSupervisor.swift:31-40`) set inside `appendCapped`, forwarded through `SafeUnzip.ToolResult` (`SafeUnzip.swift:324-327`), and consumed by the pure `SafeUnzip.listingFailure(entries:truncated:limits:)` (`SafeUnzip.swift:99-109`), which refuses a cut list with the new `.listingTooLong`. The extraction into a pure check matches the file's existing shape (`declaredUncompressedBytes`) and is what the four new tests pin.
- Isolation checked: `appendCapped` runs only from `readAvailable` on the run's single `queue` (both pipe sources attach on it), so `truncated` is queue-confined exactly like `output` — no new data race. `ProcessResult` has one construction site (`ProcessSupervisor.swift:549`) and the build is green, so all initializers are covered.
- Coverage checked: the second parsed capture, `zipinfo -t` totals, is not truncation-guarded, but it emits one summary line and `declaredUncompressedBytes` returns nil on garbage → throws `.unreadable` — fail-closed, and tested (`SafeUnzipTests` `testDeclaredUncompressedBytes…` asserts nil on "nothing useful"). The flag is per-run (set by any stream), so a stderr flood could refuse an intact listing — a conservative over-refusal, never an under-refusal. Both are acceptable; noted as residual nuance, not defects.

### F3 — duplicated version keys in project.yml: **CORRECT**

- Verified: `git show 692ef21:project.yml` carries `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` twice (both "3.0.1"), while `scripts/release.sh:353` extracts with `sed … | head -1` (first occurrence) and YAML semantics keep the last — the hazard was real for any future bump that edits only one pair.
- The fix removes the second pair; the remaining first pair is what both readers now see. The committed `project.pbxproj` carries a single `MARKETING_VERSION = 3.0.1` at all three config slots, consistent with the post-fix file, which corroborates the executor's "xcodegen generate is a no-op" claim (I did not run xcodegen myself, staying within the read-only mandate).
- At HEAD both pairs were equal, so this changes no behavior today — it is hazard removal only, sized right for a pre-publish pass.

## 2. Rulings on the executor's lower-severity observations

- `appendCapped` re-copies ~512 KiB per 64 KiB read past the cap — **accept, defer.** Confirmed by the implementation (prefix+suffix rebuild on every past-cap append). Memory stays bounded, which was the cap's purpose; changing the hysteresis moves a threshold an existing test pins. Follow-up if a flooding child ever shows in a profile.
- `HistoryStore.open` "read-only; nothing will be written this launch" log over-promises — **accept, defer.** Confirmed: `open`'s early return writes nothing, but a later `write()` still replaces the file, after `keepUnreadableCopy()` (`HistoryStore.swift:348`, called from the write path at `:131`). No bytes are lost, the sentence is a cosmetic over-promise.
- `UserModeView.statusMark` `.native` branch unreachable — **accept, reject the implied change.** Confirmed: rows get health via `healthMonitor.issues[rec.id] ?? (adHoc ? .adHoc : .ok)` (`UserModeView.swift:1114-1116`), the monitor keeps only `isIssue` findings (`ExtensionHealthMonitor.swift:99-104`), so `.native` never reaches the switch. Harmless completeness; feeding per-row health into the view is not worth it.
- `BulkActions.resignAllTargets` parses one `Info.plist` per record on the main thread per SwiftUI read — **accept, defer.** Confirmed: computed property → `resignTargets` does `fileExists` + `ExtensionOrigin.isNative(appAt:)` (an Info.plist read, `BulkActions.swift:43-50`) on each evaluation. Fine at realistic record counts; revisit if the list grows.

## 3. Hunt: what the executor introduced or missed in its own diff

- **Layer rules:** clean. All source changes sit in `Core/` and `Features/Shared/`; no upper-layer reference added. `SafeUnzip` (Core) gained no upward edge.
- **Localization:** consistent. The new `.listingTooLong` string is a single-variant string and went only into `Resources/Localization/vi.lproj/Localizable.strings` — which is the pipeline's design (`Localizable.strings` exists only for vi; en is the development language, keys self-resolve there), in the correct sorted slot. `python3 -I scripts/gen-copy.py --check` run by me: `ok copy tables match the JSON (472 keys)`. The copy-table pipeline is untouched by the diff.
- **Tests:** the new tests pin the pure logic and the public contract (`read`, listing refusal), not implementation detail; the `truncated` assertions attach meaning to two existing behavior tests rather than pinning buffer internals.
- **Actor isolation:** no new surface beyond `truncated`, verified queue-confined above. `ToolResult` remains a private struct of a `@unchecked Sendable`-free path.
- **Missed-by-executioner candidates, checked and dismissed:** the `zipinfo -t` totals parse (fail-closed `.unreadable`, one line of output); the per-run semantics of `truncated` (over-refusal only); other captured-output parsers (`CLIRunner` probes, `SigningAccount.swift:497`, `ExtensionResigner` codesign outputs) all parse short single-answer commands that cannot reach the 512 KiB cap.
- No plan IDs, finding codes, or audit labels found in the new code artifacts; comments explain behavior.

## 4. Gate, re-run by the supervisor on HEAD (`d172f45`)

```
bash scripts/test.sh
  xcodebuild test … → Executed 818 tests, with 0 failures (0 unexpected)
  appcast writer      → ok
  release dry run     → ok
  re-sign refusal      → ok
  copy tables          → ok (472 keys)
  all green

cd Engine && swift test
  Executed 279 tests, with 3 tests skipped and 0 failures (0 unexpected)
```

Matches the executor's evidence exactly. Working tree clean before this report file was written; no `plans/reports/` file other than this one touched.

## Verdict

**SHIP.** All three fixes are CORRECT, cause-aligned and minimally scoped; the one regression test that can run against pre-fix code was proven to fail there; both gates are green under my own runs.

## Remaining risks

1. Over-refusal cliff from F2, accepted: an archive whose listing exceeds ~512 KiB (≈13 000+ entries) is now refused with "list too long" even though the declared limit is 20 000 entries. Real Chrome extensions stay far under it; the alternative was parsing a list known to be incomplete.
2. Deferred arch debt unchanged and still open: E7a (`ToolchainProbe` on legacy `CLIRunner` types), E7b (`ConversionPipeline → Design` `T()` edge), E7c (test-only `ConversionRequest.arguments(cliVersion:)`), E8 (no in-app signal after a newer-schema history was moved aside), plus the four observations accepted-and-deferred above. None is made worse by this pass.
3. Behavior of `statusMark`'s `.native` branch stays unreachable by design; if per-row health ever feeds `UserModeView`, it will light up correctly, but until then it is dead code.
4. Per AGENTS.md the app is still not notarized — assemble release notes without claiming Apple verification.
5. I did not run `xcodegen generate` myself (write-averse under the read-only mandate); the pbxproj-vs-project.yml consistency was verified by inspection and the executor's no-op claim.

## PM addendum (2026-11-26, after the verdict)

The QC pass above audited the tree at `d172f45`. After it, the PM investigated and fixed the user-reported "extension on but pill says not turned on in Safari" (`investigation-not-turned-on-pill-20261126.md`) in `a3aec36` + `046d1c3` (+ docs `0271fc8`): `isRegistered` now requires a clean exit plus a 2 s retry before an empty `pluginkit -m -i` listing counts, and a first-pass `notRegistered` finding is confirmed by a second scan before it is applied. Gate re-run by the PM on the post-fix tree: `bash scripts/test.sh` fully green — 819 tests / 0 failures, appcast ok, dry-run ok, re-sign sweep ok, copy tables ok (472 keys). Engine untouched since the QC's own green `swift test` run (279 tests, 0 failures). Publish remains paused at the user's request.
