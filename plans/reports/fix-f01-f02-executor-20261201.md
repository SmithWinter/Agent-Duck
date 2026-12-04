# Executor report — F-01 (re-sign intent) + F-02 (download cap/timeout)

Date: 2026-12-01 (run on 2026-12-04 local clock)
Plan: [plans/261201-0000-fix-f01-f02/plan.md](../261201-0000-fix-f01-f02/plan.md)
Follow-ups index: [plans/261201-0000-post-waves-followups/plan.md](../261201-0000-post-waves-followups/plan.md)
QC source: [plans/reports/uiux-waves-1-3-qc-20261201.md](uiux-waves-1-3-qc-20261201.md) findings 3 and 4

Commits (local only, not pushed):

- `4922171` `fix(shortcuts): repair flagged extensions through the Fix all path`
- `9bf4320` `fix(download): refuse an oversized package before the body is written`

## FINDINGS

### F-01 — the shortcut had its own repair loop

Confirmed at `Sources/Features/Shortcuts/VibeduckIntents.swift:127-150`: the intent
looped `bulk.fixAllTargets` through `resignRecord` only. A record flagged
`.notRegistered` was codesigned, which does not restore the registration, and a
successful codesign counted it in `fixed`. The intent never claimed `bulkStatus`,
so the window showed no progress, and the certificate-renewal notice was never
retired. QC finding 3 is accurate on all four points.

What changed:

- `BulkActions.fixPlan(records:issues:)` is now the only place that decides what a
  flagged record needs: `.notRegistered` → `.register`, every other finding →
  `.resign`. Pure and nonisolated, so a test pins it without a machine.
- `BulkActions.runFixPlan(_:)` is the one runner: claims `bulkStatus` before its
  first `await` (so a click or a shortcut in the same turn sees the run as busy),
  applies the existing per-record `recordDeadline`, counts `.signed`/`.adHoc`/
  `.registered` as fixed, collects only failures, clears `bulkStatus`, and
  retires the renewal notice.
- `fixAll()` (the window) and `ResignShortcut.run(bulk:plan:)` (what the intent
  calls) both go through those two functions. The intent still throws
  `ShortcutsError.busy` when the run cannot be claimed and still returns the fixed
  count — now the count the shared runner produced, not the size of the target
  list.
- `fixAllTargets` was the intent's other consumer and is gone; the button and the
  busy guard read `canFixAll` → `canRunFix(fixPlan)`. `records` is exposed for the
  intent's planning call.

Two behaviour details worth the PM's eye:

- **Renewal notice.** The plan says "retire the certificate-renewal notice like Fix
  All does", but `fixAll()` did not do it either (`renewalResigned()` existed only
  in `resignAll()`). The shared runner now retires it for both paths under
  `resignAll()`'s rule, narrowed: no failures, no ad-hoc signature, and at least
  one record actually re-signed. A run that only registered extensions says
  nothing about the certificate, so it leaves the notice alone.
- **Ad-hoc counts as fixed.** `.adHoc` is a signature, so a target that came out
  ad-hoc is counted fixed (the previous intent did the same, and Fix All treated it
  as "not a failure"). A test pins that reading.

### F-02 — the size cap ran after the whole body landed

Confirmed at the old `Sources/Core/ExtensionDownload.swift:92-124`: `download(from:)`
used `session.download(from:)`, so the body was on disk before the
`size <= maxBytes` guard at :111 could refuse it, and no timeout existed on the
request. A link serving a 5 GB body cost 5 GB in Caches and the whole wait.

What changed:

- The response is streamed into a `.part` file in `Caches/Links` by a
  `URLSessionDataDelegate`; `didReceive response` refuses on
  `refusesDeclaredSize(expectedContentLength)` **before** the body is read, and
  `didReceive data` aborts on `exceedsCap(bytesWritten)` for a body with no
  declared length.
- `requestTimeout` (60 s), `resourceTimeout` (300 s) and the session
  `configuration(_:)` that carries them sit beside `maxBytes` in one place.
- The pure helpers are untouched: scheme/host rules, magic bytes, and the
  file-name sanitize (including the `../` case) behave exactly as before, and the
  final `kind`/`empty`/`tooLarge` checks still run on what actually landed.
- No new user-facing string: the failure cases and their messages are unchanged,
  so neither localization pipeline needed a key. `gen-copy.py --check` and
  `test-localization-literals.sh` are green.

## TESTS

Added:

- `Tests/FixAllPathParityTests.swift` (7 tests) — a new file for the unit. The
  parity test drives the window's path (`fixPlan` + `runFixPlan`) and the
  shortcut's path (`ResignShortcut.run`) over the same records and findings,
  including one `.notRegistered` record, and asserts the same target order, the
  same steps (`[.resign, .register, .resign]`), and the same fixed count. Others
  cover the plan mapping, the failed-target count, ad-hoc counting, the busy
  throw (`ShortcutsError.busy`, nothing repaired), and an empty plan answering 0
  without clearing another run's status.
- `Tests/ExtensionDownloadTests.swift` extended (3 tests) — declared length over
  the cap refused (exactly at the cap accepted), the byte-count cap for an
  unlabelled body, and the two timeouts defined once and reaching the session
  configuration.

Commands run:

```
xcodebuild test -only-testing:VibeduckTests/FixAllPathParityTests \
                -only-testing:VibeduckTests/ExtensionDownloadTests
  → Executed 22 tests, with 0 failures (0 unexpected) — TEST SUCCEEDED

bash scripts/test.sh
  → xcodegen project: ok (committed project matches)
  → xcodebuild test: Executed 931 tests, with 0 failures (0 unexpected) — TEST SUCCEEDED
  → appcast writer: ok
  → release dry run: ok
  → re-sign refusal sweep: ok
  → copy tables: ok
  → localization literals: ok
  → batch test picker: ok: batch test picker + stats + reports + store id parser
  → all green
```

`python3 -I scripts/gen-copy.py --check` is one of the gate's steps ("copy
tables") and is green.

## OBJECTIONS

1. **`Resources/engine` had to be re-created before `xcodegen generate`.** The
   cache cleanup left it absent; `project.yml` declares it as a folder reference,
   so XcodeGen stops with `Target "Vibeduck" has a missing source directory`.
   `scripts/release.sh:608` guards this with `mkdir -p`; `scripts/test.sh` does
   not, so on a machine whose `Resources/engine` was cleaned the gate now fails at
   its first step. I created the empty folder by hand (it is gitignored, no repo
   change) and did **not** touch `scripts/test.sh` — that is a gate change outside
   this plan. Suggest one line in `scripts/test.sh` before `xcodegen generate`.
2. **`download(from:)` no longer takes a `session:` parameter.** The caps need a
   per-fetch delegate, so each fetch builds its own ephemeral session from
   `configuration(_:)`. The only caller (`ConvertFromLinkIntent`) never passed a
   session, so no contract was dropped; the timeouts it used to lack now come from
   that configuration.
3. **The streaming plumbing itself is not network-tested.** The plan asked for the
   decisions (refuse on declared length, abort on byte count, timeouts in one
   place) and those are pinned. The delegate wiring — early refusal and abort on a
   real redirect/chunked response — is exercised only by reading the code, not by
   a test, because a URLProtocol stub would fake the very writes the test is
   meant to prove. Worth one manual check with a large link (and a `Content-Length`
   that lies) before shipping.
4. **The report file is not committed.** The task requires exactly two new
   commits, one per fix, and both are code-only; this report sits in the working
   tree for the PM to commit with the docs pass.
5. **`fixAllTargets` removed.** Leaving it would have kept a second, duplicated
   definition of "the targets of Fix all" next to `fixPlan`. Nothing else read it.

Status: DONE
Summary: Both fixes are in as two local commits — the re-sign shortcut now runs the window's own Fix all path (register a `.notRegistered` record instead of re-signing it, claim `bulkStatus`, answer the run's own count, throw busy when it cannot claim), and `ExtensionDownload` refuses an oversized body before reading it, aborts a lengthless body past the cap while writing, and carries both timeouts in one place; `bash scripts/test.sh` is green with 931 tests and 0 failures.
Concerns/Blockers: None blocking. Two notes for the PM: `scripts/test.sh` fails at `xcodegen generate` on a machine where the gitignored `Resources/engine` folder was cleaned (needs `mkdir -p`, I did it by hand), and the new streaming path is verified by its decision tests only — one manual run against a large/lying `Content-Length` link is worth it before the version bump.
