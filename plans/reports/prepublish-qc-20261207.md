# Pre-publish QC report — v3.0.9-beta..HEAD (2026-12-07)

Read-only audit of the executor pass (`plans/reports/prepublish-executor-20261207.md`)
plus a sweep of the whole range `v3.0.9-beta..HEAD` (8 commits at audit time, all local,
nothing pushed). Model: GLM 5.3. No file edited, nothing committed or pushed.

## Per-fix verdicts

| Commit | Verdict | Evidence |
|---|---|---|
| `23d4f8a` limits during the walk | **APPROVE** | Limits fire while walking; write loop and even `createDirectory(at: root)` run only after the walk passes. Entry-count semantics match `validate` on the archive path (directories count on both). The new test is deterministic: the limit trips on the 4th root child before the unreadable subfolder is popped, and asserts the destination was never created. Ran, passed. |
| `edabfb8` inspect doc | **APPROVE** | `inspect` has no production folder caller (engine tests only); the doc trap is removed. |
| `f79d5da` knownCodes comment | **APPROVE** | Comment now states the tables' real coverage instead of a false one-for-one count. |
| `96d2270` contract-failure detail test | **APPROVE** | Real-shaped JSONL `error` event with `detail`; asserts the log line, `exit.contract == true`, and `FailureReason.detail` on the exit. Ran, passed. |
| `04dcb44` forced-rerun guard test | **APPROVE_WITH_NOTE** | Non-vacuous: contract envelope makes `exit.contract` true, refusal prose matches, `engine.runs.count == 1` proves the block. Note: unreachable with the shipped native engine (defensive hardening, see O3/O4). |

## Objection rulings

| # | Ruling | PM action |
|---|---|---|
| O1 retry label vs card copy on corrupt input | AGREE — real disagreement between button and advice; low harm (transient TCC case wants rerun) | **defer**, note for post-beta UX pass (route `INPUT_UNREADABLE` → `.chooseFile`) |
| O2 "archive" noun for folder inputs | AGREE — ships in this release's headline flow | **fix-now** — PM reworded the two `input_unreadable` copy keys (en+vi, both modes) input-neutral in `93be06e`; engine's contract message string left alone (asserted by tests) |
| O3 refusal banner prefix never matches; `--force` route dead with native engine | AGREE — latent, unreachable; legacy identifiers are a verified decision, not reversed | **defer** with note; rewrite parser against contract events if the engine ever grows an analyzer |
| O4 `--force` guard defensive | AGREE with characterization; guard is correct, tested, and documents a real invariant | **reject** (no change, keep the guard) |

## New issues found in the range sweep

1. **Low — `copyTree` write loop trusted the walk-time snapshot** (`Archive.swift`): byte ceiling counted from walk-time `fileSize` with no re-check; a FIFO counted 0 bytes and blocked `Data(contentsOf:)` until the 20-minute `userRunTimeout`; symlink check was TOCTOU. **Fixed by the PM in `93be06e`**: read-time re-check (symlink refused again, non-regular files refused as corrupt, written-byte total re-enforced), pinned by `testExtractDirectoryRefusesANonRegularFile` (real `mkfifo`). Path traversal verified safe (names from `contentsOfDirectory` cannot be `.`/`..` or contain `/`; targets built under the destination root; symlinks refused). Limits parity holds (`Archive.Limits.standard` 20 000 / 500 MB mirrors `SafeUnzip.Limits.standard`). `ConversionPipeline` is `@MainActor`, per-run state reset in `start()`, JSONL handling lenient per contract §7 — no race found.
2. **Info — `docs/architecture/pipeline.md:60`**: stage-1 example error line uses `"stage":"ingest"` / `code:"archive.too_large"`, not the real wire format (`phase`, `INPUT_UNREADABLE`). Pre-existing example; docs pass, not blocking.

## Clean-room check

PASS — `git diff v3.0.9-beta..HEAD | grep -i viaduct` finds nothing. The only
competitor-name strings in the repo are pre-existing, deliberately kept legacy
identifiers outside the diff.

## Test verification (re-run by QC, read-only)

- `cd Engine && swift test` → 322 tests, 3 skipped, 0 failures (PM's later commit `93be06e` brings it to 323, 0 failures).
- `bash scripts/test.sh` → all green, EXIT=0: xcodegen staleness OK, app 990 tests 0 failures, appcast writer, release dry run, re-sign refusal sweep, copy tables 552 keys, localization literals, batch-test picker.
- Focused rerun of touched app test classes → 65 tests, 0 failures.
- No secrets in the diff; working tree clean before and after.

## Verdict

**SHIP**

Remaining risks:
- `copyTree` byte ceiling was walk-time only (now re-checked at read time in `93be06e`); TOCTOU window closed for the local-input threat model.
- The `--force`/refusal/compatibility-verdict route is dead code for the native engine, anchored on a legacy banner — latent, deliberately kept.
- App remains un-notarized (per AGENTS.md), unrelated to this diff.

Status: DONE.
