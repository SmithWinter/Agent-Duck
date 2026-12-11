# QC ruling — registration confirmation wave (65e1844, 0c0547a, 9dfd2af, a24d2b1)

Auditor: QC role (mistral-large-4-0), read-only. Base: `3ccb479`. Evidence read:
the full diff of all four commits, [Install.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Install.swift) end to end,
[ExtensionResigner.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift) (register/confirm/health paths),
both test files, the [developer report](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261210-1647-registration-fix.md),
the [tester report](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/tester-261210-1739-registration-verify.md),
and the [engine contract](/Users/merlindumbledore/Projects/Vibeduck/docs/specs/engine-contract.md) row. I re-ran
`cd Engine && swift test --filter InstallerTests` myself: **18 tests, 0 failures** (2026-12-11 20:28 local).
The recorded suite results (engine 340/3 skipped/0 fail; app ExtensionResignerTests 20/0) are trusted as given.

## RULING PER COMMIT

### 65e1844 — fix(engine): wait for PlugInKit to confirm the registration — PASS

Does what it claims, verified in code: `register` runs `lsregister -f` first, then per appex
`pluginkit -a`, then a read-back `pluginkit -mAvvv -i <id>` polled over an injectable
`RegistrationWait` (15 attempts x 1s, one re-add at the midpoint), and throws
`EngineError(.installFailed, …, "PlugInKit did not confirm the registration of <appex> within 15 seconds")`
when the window passes without proof. Minimal and contract-stable: public `register`/`install`
signatures unchanged (internal overload takes the wait), no new error code, and the
INSTALL_FAILED row in engine-contract.md was extended by one line to cover the new failure mode.
Comments are behavioral (they describe daemon behavior, not deliberation).

Tests genuinely pin the behavior: full command order (lsregister before first `-a`, read-back last),
first-read-back confirmation, retry with exactly one mid-window re-add, never-confirm failure with
code/message/appex-name asserted, failed add not read back, symlink + NFC/NFD path comparison
(`testTheReadBackComparesPathsTheWayTheAppDoes`), and a non-zero read-back exit mapped to
INSTALL_FAILED with the tool output — so a broken tool is never reported as "not confirmed".
That fail-loud choice is correct for a CLI install.

Named edges, all acceptable: worst case adds ~15s to a conversion (accepted tradeoff, flagged by
the Developer); the confirmation proves the daemon's record, not that Safari's settings UI has
picked the extension up (strictly better than before); `Verifier.bundleID` mapping a missing
CFBundleIdentifier to PACKAGER_NO_OUTPUT is a broken-bundle case either way.

### 0c0547a — fix(resign): confirm registration before a fix reports success — PASS

`registerBlocking` now does best-effort `lsregister -f` first, then `pluginkit -a` per appex, then
`confirmRegistration` per appex (3 attempts, 2s delay, injectable reads/sleep); an unconfirmed
appex throws the new `ResignError.registrationUnconfirmed(name)`, which `BulkActions.fixAll`
collects into `ResignReport.fixFailures`, so a no-op fix is reported as a failure naming the
extension. The health check `isRegistered` is folded onto the same helper with 2 attempts and keeps
its fail-open rule. The new app test pins the whole decision matrix: one read when listed, retry
on empty, unconfirmed after the last attempt with no trailing sleep, a listing for another path
proves nothing, and a failed tool (status 1) still counts as registered.

One deliberate asymmetry to name, not a defect: the engine fails loud on a broken read-back
tool, while the app's Fix path fails open on a broken tool (a tool failure never fails a working
extension — the pre-existing health-monitor rule, now shared). The two paths serve different
purposes (fresh install vs. recovery action) and the rule is documented and pinned by test.
Localization: one vi entry added, no `copy()` table touched, so `gen-copy.py` was correctly not
run.

### 9dfd2af — fix(engine): register over a stale record instead of trusting its path — PASS

Mechanism, verified in code: before touching each appex, `existingRecordUUIDs` queries the listing
and captures the UUIDs of records whose normalized path equals the appex's; `pluginkit -r`
(best-effort — exit ignored, which is correct since "nothing to remove" is the fresh-install
normal) removes the record; `pluginkit -a` re-adds; `confirm` accepts only a record at the wanted
path **whose UUID is not in the stale set**. The parser `registeredRecords` pairs each
`Path = ` block with its `UUID = ` line and keeps UUID-less blocks unable to confirm — the fail
is always in the closed direction.

Against the observed daemon behaviors this is sound: adds are async (polled read-back handles
it), `-a` on an existing record is a no-op (the `-r` first makes the add real once processed), and
a fresh add gets a fresh UUID (so the stale record can never satisfy the confirmation). The
case where the daemon processes the `-a` before the `-r` — add no-ops, then the record is
removed — is covered by the mid-window re-add, which then creates the fresh-UUID record.

Tests pin all of it: stale-record-never-confirms (with `removalDeferred` simulating exactly the
window the Tester's live run observed), stale-removed-then-fresh-confirms, removal-finds-
nothing ignored, listing-query failure fails INSTALL_FAILED before any add, and the parser's
Path/UUID pairing including a UUID-less block. I re-ran the suite: 18/0 green. Multi-appex
apps get a per-appex stale set; NFC/NFD and symlink handling come from the shared
`normalizedPath`.

Residual assumptions, both failing closed: "fresh add ⇒ fresh UUID" is observed behavior, not
Apple-documented, but if it ever failed the run fails INSTALL_FAILED, never a false success; and
the parser assumes `Path = ` precedes `UUID = ` within a listing block (true on macOS 27.3,
live-verified by the PM; a future reorder would fail closed, not open).

### a24d2b1 — docs(report) — PASS (documentation only, no code)

## TESTER OBJECTION RULING

**Closed.** The Tester's live run proved the 65e1844 read-back could be satisfied by the
previous registration at the same path after the in-place swap, with the daemon then dropping
that record. 9dfd2af removes precisely that satisfaction path: the pre-existing record's UUID is
captured before removal and excluded from confirmation, so the only record that can confirm is
one this run's add created. The capture → remove → add → fresh-UUID-confirm sequence matches the
daemon behaviors the Tester observed (async processing, no-op add on existing record, record
dropped after the swap). The PM's live re-verification with the fixed engine on the same
re-install scenario — exit 0, ok:true, fresh UUID listed at the installed path — is consistent
with the mechanism working, not with a stale match. The original user-visible failure mode
(success reported, Safari knows nothing) can no longer be produced by the re-install path; the
worst remaining outcome is a loud INSTALL_FAILED.

## RESIDUAL RISKS

- **Layer-3 overnight prune (daemon pruned a record without a reboot, possibly via Launch
  Services garbage):** leaving it out of this wave is the right call. The mechanism is still a
  leading hypothesis, not proven; the wave's scope was the engine's false success, which is now
  closed. The follow-up proposal is sound and correctly sequenced: first verify `lsregister -u`
  is path-scoped (not bundle-id-scoped, which would unregister the installed app), then reproduce
  the prune with/without the LS garbage present, then have the engine unregister its build-tree
  app+appex before deleting the workspace. Meanwhile the health monitor plus the now-confirming
  Fix button surface and recover a pruned registration instead of reporting a silent success, so
  the user-visible hole is closed even if the prune still occurs.
- **LS garbage records at dead engine temp paths:** same reasoning — real, but the causal link to
  the prune is unproven, and the cleanup belongs with the verified `lsregister -u` semantics
  above. Right to defer; should be named in the release notes as a known issue.
- **Out-of-scope old-order paths:** `SafariExtensionReinstaller.swift:42` (adds before
  `lsregister -f -R -trusted`, no read-back) and the `resignBlocking` tail
  ([ExtensionResigner.swift:186](ExtensionResigner.swift:186), adds before lsregister,
  best-effort, no confirmation) remain as documented. Acceptable as follow-ups: a re-sign can
  still land `.notRegistered` until the user presses Fix, but that Fix path is exactly what this
  wave fixed, so the state is surfaced and recoverable rather than silent. The reinstaller only
  registers Agent Duck's own app, lower blast radius.

## VERDICT

**SHIP.** All three fixes do what they claim, are minimal, keep public contracts stable, pin the
behavior (including fail-open/fail-loud rules) with tests I re-confirmed green, and the Tester's
re-install objection is closed by 9dfd2af both in code and in the PM's live re-verification.
Conditions for the release (belong to the PM, not blockers): run the full app gate
(`bash scripts/test.sh`) before publish, and list the layer-3 prune / LS garbage as a known
issue with the `lsregister -u` follow-up.

Status: DONE_WITH_CONCERNS
Summary: All three commits pass — engine and Fix path now register Launch Services first, confirm via PlugInKit read-back, and 9dfd2af's stale-UUID check closes the re-install hole the Tester reproduced live; engine InstallerTests re-run green (18/0). Ship, with the layer-3 daemon prune and LS garbage records documented as known issues for the follow-up.
Concerns/Blockers: The layer-3 overnight prune and the per-build LS garbage records are real but unproven as a cause and correctly deferred; the resignBlocking tail and SafariExtensionReinstaller still use the old order (surfaced and recoverable via the fixed Fix path).
