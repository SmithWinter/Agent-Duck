# Pre-publish QC pass — 3.0.1 (round b)

Date: 2026-11-27. Reviewer: GLM 5.3 (`zai-glm-5-3`, provider `acpRegistry_mistral_vibe`), **read-only**.
Candidate: `git diff v3.0.0..HEAD` (~54 commits) at HEAD = `159684d`. Scope: verify the executor
pass (`e111823`, `3be025a`, `1faab00`, `7624cfb`, `b8f7b08`, `5afa3ef`, `55bce9f`, `159684d`)
at the code sites, sweep the full diff for release blockers, check the changelog against the
actual diff, and rule on the executor's objections.

Read first: `review3-{engine,gui-app,scripts-infra}-20261127.md`,
`prepublish-executor-20261127b.md`, `prepublish-qc-20261126.md`.

Read-only compliance: no repo file modified, committed, tagged or pushed; `scripts/release.sh`
never run; no CRX downloaded; the only file written is this report. Working tree was clean at
start and is clean now. Checks run: `git log/diff/show`, `grep`, `awk`;
`bash scripts/test-localization-literals.sh` (95 literals / 348 vi keys, ok);
`python3 -I scripts/gen-copy.py --check` (474 keys, ok);
`cd Engine && swift test --filter 'SubprocessTests'` (9 tests, 0 failures);
`cd Engine && swift test --filter 'EmitTests|RunnerTests|InstallerTests'` (32 tests, 0 failures).
The full `xcodebuild` suite was NOT re-run (out of bounds for this pass); the executor's
recorded 834-app/294-engine green runs at `159684d`'s parents are cited, not re-verified.

---

## FINDINGS

### Q-1 — LOW (open, follow-up): the stop-forwarding path lacks the finished-guard the SIGKILL escalation got

[Subprocess.swift:127-133](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Subprocess.swift)
registers the child at spawn and unregisters it in a `defer` at function scope — which runs only
after the drain-cap wait, up to ~2 s **after** `waitpid` has reaped the child
([Subprocess.swift:203-210](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Subprocess.swift)).
The forwarding handler
([Subprocess.swift:263-276](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Subprocess.swift))
signals every pid in the registry without asking whether that run has finished, so a SIGTERM
forwarded inside that post-reap window can `signalGroup` a pid that macOS has already recycled to
a stranger. This is the exact race class review 3's F-3 described and `1faab00` fixed for the
SIGKILL escalation with `FinishFlag`; the forwarding path has the same shape without the guard.

Why it does not block: reachability is even tighter than F-3's — it needs the pid recycled
inside a ≤2 s window **and** a cancel arriving in that same window, and the escalation half
(the 5 s, SIGKILL, whole-group one) is guarded. The reap-to-unregister gap is also load-bearing
on purpose: a grandchild that survived the child keeps the pipes open across it, and a cancel in
that gap should still reach it. A per-run `FinishFlag` consulted by the handler (unregister on
reap, keep a separate grandchild grace) would close it; that is more surface than a pre-publish
pass should add. Follow-up for 3.0.2.

### Q-2 — INFO (accepted): the new xcodegen gate silently reverts uncommitted hand edits to the project file

[scripts/test.sh:24-34](/Users/merlindumbledore/Projects/Vibeduck/scripts/test.sh):
on a stale-project failure it runs `git checkout -- Vibeduck.xcodeproj`, which restores the
**index** version — any uncommitted working-tree change to the project file is destroyed without
a warning. Not a defect in practice: `AGENTS.md` forbids hand-editing the generated project, the
file is machine-owned, and a developer who did edit it gets a loud `fail:` line immediately
after. Noted so nobody treats the gate as a stash.

### Q-3 — carried forward, unchanged status (not re-audited in depth, all verified fixed-or-accepted earlier)

- **E-2 (executor):** `.disabledInSafari` is dormant without an App Data TCC grant. Still true
  ([ExtensionResigner.swift:424-426](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift)
  re-reads the plist per appex, [:344](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift));
  fails open, and the changelog wording shipped in `159684d` now says "when Safari's own
  extension settings are readable", which is honest. PM call (a) effectively taken: ship as-is,
  document nothing more. Closed for this release.
- **E-4:** `PackagingStage`'s install-swap failure path still untested. LOW, follow-up.
- **E-5:** `isUnregisteredListing` and `missingReferencedPaths()` still test-only. Hygiene.
- **INF-5 / INF-9 / INF-10:** unchanged accepted follow-ups (dry-run xcodegen stub, untracked
  appcast-beta.xml, legacy `~/.viaduct/page-scripts` read for pre-rename installs — a
  backward-compat read plus a test asserting the caption never prints it, accepted in review 3
  and the executor pass).

No finding at blocker severity (data loss, secret exposure, crash path, misleading fail-open,
broken release tooling) exists in the diff.

---

## Verification of the executor's claims (at the code sites, not the commit messages)

| claim | site | verdict |
|---|---|---|
| E-1: ConversionLogTests compiled + fixed | `Tests/ConversionLogTests.swift` has 4 refs in the tracked [project.pbxproj](/Users/merlindumbledore/Projects/Vibeduck/Vibeduck.xcodeproj/project.pbxproj); the test asserts the reachable invariant (100 prior + marker + 5,000 attempt lines ⇒ exactly the attempt's 5,000) plus the marker-lookalike case ([ConversionLogTests.swift:22-33](/Users/merlindumbledore/Projects/Vibeduck/Tests/ConversionLogTests.swift)) | **VERIFIED** |
| F-1 forward SIGTERM/SIGINT | `installStopForwarding` signals every in-flight group and exits 128+sig; `PidRegistry` locked; installed only at [main.swift:11](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineMain/main.swift), so in-process tests are unaffected | **VERIFIED** (residual: Q-1) |
| F-2 partial output on timeout | chunked `drain` appends into a locked `OutputBuffer`; pinned by `testTimeoutKeepsTheOutputCapturedBeforeTheDeadline` (ran green) | **VERIFIED** |
| F-3 SIGKILL escalation | `DispatchWorkItem` + `FinishFlag`, cancelled after `waitpid` | **VERIFIED** |
| F-4 CLOEXEC | `POSIX_SPAWN_CLOEXEC_DEFAULT` alongside `SETPGROUP`; pinned by `testChildDoesNotInheritTheParentsOtherFileDescriptors` (ran green) | **VERIFIED** |
| F-5 waitpid EINTR | retry loop; failure → exitCode −1 + `could not wait` line, never decoded as 0 | **VERIFIED** |
| gui F1 confirm loop | `splitForConfirmation` takes `visible:` and holds back only findings neither pending nor already visible; traced both scenarios (first-ever and already-visible) to single-confirm termination; pinned by the third case of `testConfirmingPassHoldsBackOnlyBrandNewFindings` and `testAPersistentFindingIsAnnouncedOnceAcrossScanCycles` | **VERIFIED** |
| gui F2 BulkActions observation | `@ObservedObject private var bulk = BulkActions.shared` added to `ConvertExtensionCommands` with the corrected comment ([App.swift:562-564](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift)) | **VERIFIED** |
| gui F3 warning-logging test | `testEngineWarningsAreLoggedAndErrorIssuesAreNot` feeds one warning + one error issue and asserts both directions ([ConversionPipelineTests.swift:70-86](/Users/merlindumbledore/Projects/Vibeduck/Tests/ConversionPipelineTests.swift)) | **VERIFIED** |
| b8f7b08 path-based registration | `isRegisteredCopy` matches the appex's own symlink-resolved path among `Path = …` lines; a non-zero pluginkit exit counts as registered (tool failure never shows up as a problem) | **VERIFIED**, fail-open direction correct |
| b8f7b08 disabledInSafari | only an explicit `Enabled == false` counts; unknown ⇒ nil ⇒ treated as on | **VERIFIED** |
| 55bce9f warn cap | cap 20 + "N more" summary in [Emit.swift:230-252](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Emit.swift); `testWarningEmissionIsCappedWithASummaryLine` asserts 21 warning lines with "5 more" (ran green) | **VERIFIED** |
| xcodegen gate in test.sh | regenerates, diffs against the tracked project, restores + exits 1 on staleness — the gate now tests the same project the release builds. Fail-closed; deterministic XcodeGen UUIDs make a version-skew failure loud, not silent | **VERIFIED, sound** (Q-2 nit) |

## Changelog vs the actual diff

Every bullet `159684d` added to the 3.0.1 section of both `CHANGELOG.md` and `CHANGELOG.vi.md`
was traced to a code site above: registration-by-path + pill split (`b8f7b08`), confirm-loop fix
(`7624cfb`), process group + forwarding (`5afa3ef` + `1faab00`), partial output on timeout,
CLOEXEC + EINTR, engine warnings capped at 20 (`39b254e` + `55bce9f`), the vi literal gate
(`f36690d`, wired as the "localization literals" step of `scripts/test.sh`), dead-code removal
(`12be989` — zero remaining callers of `verdict(fromReport:)` / `attemptLines(of:)`, grep). The
"turned off in Safari" bullet is correctly qualified with "when Safari's own extension settings
are readable", which resolves the executor's objection 3. Nothing in the section claims a fix
the diff does not contain, and nothing material in the diff is missing from the section. All
four changelogs carry a non-empty `## 3.0.1` section (31/31/28/28 lines), so `release.sh`'s
preflight (`scripts/release.sh:437-441`) will pass; `project.yml` is at `MARKETING_VERSION:
3.0.1`; the executor's accidentally-reverted changelog work was re-applied by its author and
committed in `159684d` — nothing from that session note is still lost.

## NON-ISSUES (verified fine)

- **No secrets in the diff**: grep over `v3.0.0..HEAD` for key/password/token/PEM markers finds
  only false positives (design "tokens", a lease `token` variable, a pre-existing localised
  string about the Xcode-select password prompt). `sparkle-private-key.txt` untracked and
  gitignored.
- **Clean-room holds**: the only `viaduct` additions in the diff are the pre-existing
  `com.viaduct.` bundle-id prefix (classification of pre-rename installs), the legacy
  page-scripts **read**, and a test asserting the caption never prints that path. No
  `__viaduct*` JS identifier, no Viaduct-CLI hook.
- **Localization gates green on HEAD** (run this pass): 95 `String(localized:)` literals all
  have vi entries; copy tables match (474 keys).
- **Filtered engine suites green on HEAD** (run this pass): SubprocessTests 9/9,
  Emit+Runner+Installer 32/32 — the two new `1faab00` tests included.
- **The forwarding handler's `signal(sig, SIG_IGN)` + `DispatchSource` is the documented
  Darwin pattern**; the executable-only install point keeps `EngineCLITests` (which drive
  `Runner()` in-process) signal-disposition-neutral.
- **The confirming-pass replay flag** (`rescanConfirming`) preserves the confirming semantics of
  a scan that arrives mid-sweep, so the F1 fix cannot be undone by an interleaving.
- **The 2 s exit grace in the forwarding handler** outranks nothing that needs longer: the tools
  got the signal, the app's own supervisor escalates on the engine pid independently.

## OBJECTIONS

None. The executor's objection 1 (gate must test the regenerated project) is implemented in
`159684d` and is sound. Objection 2 (leave `maxEntries` at 20,000) stands on the E-3
measurements — verified reasonable, no new evidence against it. Objection 3 is resolved by the
changelog wording, not by code, which matches the executor's own recommendation. No previously
verified decision is reversed anywhere in the diff; the carried items (Q-3) keep the status the
prior rounds gave them.

## Verdict

**SHIP.**

Every fix the executor claims is present and correct at its code site, every new changelog
bullet traces to real diff behavior, both localization gates and the filtered engine suites run
green in this pass, and the one process-level hole the diff shipped with (review 3 F-1) is
closed end-to-end by `1faab00` and pinned by tests. The remaining findings are latent-hygiene
class only: Q-1 is the same recycled-pid race family review 3 already downgraded to LOW, with
tighter reachability than the case that was fixed, and Q-2/Q-3 are accepted nits and carried
follow-ups. Nothing in `v3.0.0..159684d` loses data, exposes a secret, crashes, misleads the
user by failing open, or breaks the release tooling — and the gate now provably tests the
project the release builds. Proceed to bump/changelog/`xcodegen generate`/`scripts/release.sh`
per the PM pipeline.

---

Status: DONE
Summary: executor claims verified at the code sites, changelog matches the diff, gates green — SHIP; one LOW follow-up (the stop-forwarding handler lacks the finished-guard the SIGKILL escalation got, same latent recycled-pid class, reachability tighter than the fixed case).
