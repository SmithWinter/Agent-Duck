# Team audit 3.0.1 — engine (DeepSeek) + GUI (GLM QC, read-only)

Date: 2026-11-26. Reviewers: `engine-audit-deepseek` (deepseek-v4-1-flash-1017, provider `acpRegistry_mistral_vibe`) and `gui-audit-glm-qc` (zai-glm-5-3, same provider), both read-only delegates spawned from the PM thread.
Scope: full repo read + diff since tag `v3.0.0`. The 7 QoL commits (`93bb78d..5ed121b`) touch `Features/`, `Design/`, root views, localization, docs; the engine-side diff since v3.0.0 touches only `Sources/Core/CommandRegistry.swift` (deleted, palette removal) and `scripts/re-sign.sh`.
Nothing pushed, no PR, delegates edited nothing. PM re-ran the full gate on the committed tree: 808 tests / 0 failures, appcast + dry-run + gen-copy checks green (`.build/qol-test-run5-committed.log`).

## Verdicts

- Engine (DeepSeek): **DONE_WITH_CONCERNS** — no high-severity defect; 3 medium + 5 low findings.
- GUI (GLM QC): **SHIP** for v3.0.1 — the 7 commits do what they claim, no provable regression; 8 low/medium polish findings, all pre-existing.

## Engine findings (DeepSeek)

1. **MEDIUM** `scripts/test.sh:25` omits `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`, so the documented gate is red whenever `/Applications/Agent Duck.app` is running. Reproduced both ways by the delegate (without arg: `Could not launch "VibeduckTests"` / TEST FAILED; with arg: 808/0 TEST SUCCEEDED). Fix: add the argument to the script.
2. **MEDIUM** A user conversion has no deadline: `ConversionPipeline.swift:127` calls the untimed 3-arg `engine.run`, `NativeEngine.swift:98` forwards `timeout: nil`. The auto-updater path bounds the same work (`ExtensionUpdater.swift:83`, `rebuildTimeout = 20*60`). A wedged run (e.g. xcodebuild stuck on a keychain prompt) holds the `CLILease` slot forever (`CLILease.swift:85`, waiters have no timeout) — stalls next conversion, whole batch queue, store auto-update. Fix: pass a generous timeout for user conversions.
3. **MEDIUM** `HistoryStore.open()` (`HistoryStore.swift:186-213`) can write an empty history over a file it failed to read when `moveAside` also fails (`HistoryStore.swift:300` just logs): `settle(existing)` then writes `{records: [], legacyImported: true}` on top of the unreadable-but-present file. `write()` got copy-before-replace (`HistoryStore.swift:118-131`); `open()` did not. Fix: when move-aside fails, skip the import/settle write for that launch and open read-only.
4. **MEDIUM-LOW** `re-sign.sh:95-98` `exit 1`s from inside `resign_app` under `set -euo pipefail`, so one refused native extension abandons the rest of the batch sweep (`re-sign.sh:143-148`). The refusal is intended (commit `f8c65fa`); aborting remaining work is not. Fix: count refusals, `continue`, exit non-zero at the end.
5. **LOW** `ProcessSupervisor.swift:307-317` appends every captured byte to both `reader.captured` and `output` with no cap (`LogRingBuffer` caps only the UI view). Combined with finding 2, a print-loop child grows memory for the whole run. Fix: cap per stream, keep head+tail.
6. **LOW** Untested reachable paths: `NativeEngine.RunError.alreadyRunning` (`NativeEngine.swift:96`, guards `activeRun`) and `OffPoolJob.cancel()/cancelledEarly` (`ProcessSupervisor.swift:605-625`). Cheap to pin with tests.
7. **LOW (arch)** `ToolchainProbe.swift:12-23` types its snapshot on legacy root types (`CLIRunner.XcodeStatus`, `SigningAccount.Team`) — Core keyed on a runner that no longer ships. `ConversionPipeline.swift:266` calls `T(...)` from `Design/Copy.swift:51` (leaf, no cycle, but an edge outside the stated `Features → Conversion → Core` chain). `ConversionRequest.arguments(cliVersion:)` (`ConversionRequest.swift:96-133`) is kept alive only for tests on a path its own comment says no live run reaches.
8. **LOW** `HistoryStore.swift:186-196`: a newer-schema history is moved aside and replaced; after downgrade-then-upgrade the newer records sit outside the live path with no in-app signal.

Verified non-issues (engine): zip-slip via symlink empirically blocked by macOS `unzip` (`SafeUnzip.swift:86-89` fails closed); `ConversionQueue.cancel()` ordering sound (`ConverterViewModel.swift:879-892` resets synchronously); `CLILease` incl. cross-process flock well covered (`ProcessSupervisorTests.swift:334-440`); no Core/Conversion reference to Features; ToolchainProbe epoch cache correct.

## GUI findings (GLM QC)

1. **medium** `Theme.swift:276-301` `RaycastPrimaryButtonStyle` ignores `\.isEnabled` — no disabled visual. Victim: "Restart Now" `.disabled(vm.isRunning)` (`SettingsView.swift:312-315`) looks clickable while running. Fix: `@Environment(\.isEnabled)` + opacity dim, 2 lines.
2. **medium-low** `Theme.swift:405` `GlassToggleStyle` hardcodes VoiceOver value `"On"/"Off"` — unlocalized for VI users on every toggle. Fix: copy-table pair or `String(localized:)`.
3. **low-medium** a11y labels: `ChromeImportView.swift:219-221` checkbox has no `accessibilityLabel` (row name is a sibling `Text`, tap via `onTapGesture`); `AdvancedSettingsPage.swift:88-93` query field empty label; on macOS 13 the toggle label is zero-sized with no `.isToggle` trait (`Theme.swift:394-398`).
4. **low** The token-cleanup commit (`ce9a6c6`) missed two dead tokens: `Theme.Motion.durationFast`, `durationDeliberate` (`Tokens.swift:15-16`, zero consumers). Fix: delete.
5. **low** Duplicated button-style families (`Components.swift:52-113` vs `Theme.swift:276-343`) already drifted — the drift IS finding 1. Fix: collapse to one family.
6. **low** Stale "batch sheet" comments after the sheet→inline-panel move: `DropRejection.swift:40,55`, `ConversionQueue.swift:127`, `ChromeImportView.swift:341` (the 0.35 s `asyncAfter` is guarded both ends but its comment describes a sheet).
7. **low** `IntroView.swift:209-214` reads `window.screen` before the window is on screen (multi-display clamp measures the primary); separately the Welcome window (560×620, no ScrollView) can still clip its CTA on visible frames < ~640 pt — only What's New scrolls (`WhatsNewView.swift:44-48`).
8. **low** `App.swift:96-115` `confirmQuitIfRunning` does not guard an in-flight store download (`WebStoreDownloadState.isDownloading` before any attempt starts) — quit mid-download skips the confirm and kills the download silently.

QC confirmed the 7 commits themselves are correct: `BatchConvert.accept` re-checks after off-pool (`BatchConvert.swift:27-44`), footer ViewThatFits/Spacer + Safari `.defaultAction` (`ConversionQueueView.swift:194-243`), intro clamp (`IntroView.swift:209-227`), caption renders the real tilde-abbreviated folder, copy key present in JSON + both strings tables, cancel protocol coherent (`ConversionQueue.swift:309`), no main-actor violations in the batch/queue path, footer stacks correctly at minimum width, Esc still works on Close.

## Deferred arch debt (both audits agree, unchanged by the 7 commits)

God objects `ConverterViewModel` (~963 ln), `UserModeView` (~1219), `SettingsView` (~1061) — risk is breadth of responsibilities, not line count; duplicate button-style families; ~21 legacy files at `Sources/` root; `ToolchainProbe` on legacy `CLIRunner` types; `ConversionPipeline → Design` edge; `ConversionRequest.arguments` test-only path; legacy `~/.viaduct/page-scripts` path still rendered for pre-rename installs (`AdvancedConversionSettings.swift:40-52`) — needs a one-time folder migration decision before any public-docs push.

## PM gate result (committed tree `5ed121b`)

`xcodebuild test … PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` → 808 tests, 0 failures; `test-appcast-insert.sh` ok; `test-release-dry-run.sh` ok; `gen-copy.py --check` ok (472 keys). Working tree clean after commit.

## Follow-up (2026-11-26, same day)

PM patched the medium findings (local only, not pushed; pre-squash commits `36570af..6a5c7b4`, since consolidated into the single 3.0.1 release): E1 → `fix(scripts): test.sh passes the test-host bundle id…`, E2 → `fix(conversion): bound user conversions with a deadline`, E3 → `fix(history): open read-only when an unreadable history can't be moved aside`, E4 → `fix(scripts): re-sign sweeps past refusals…`, G1 → `fix(theme): dim the primary button style when disabled`, plus G4 dead tokens (`3a18391`). Gate on the patched tree: `bash scripts/test.sh` fully green — 810 tests / 0 failures, appcast ok, dry-run ok, re-sign refusal sweep ok, copy tables ok (472 keys). Remaining open from this audit: E5 (uncapped captured output), E6 (two untested paths), E7/E8 (arch edges), G2 (unlocalized toggle VoiceOver value), G3 (a11y labels), G5-G8 (button-style duplication, stale comments, intro screen edge cases, quit-during-download guard).

## Follow-up (2026-11-26, later same day — LOW findings patched, consolidated into 3.0.1)

All eight LOW findings are now fixed locally (not pushed; since consolidated into the single 3.0.1 release):

- **E5** uncapped captured output → `ProcessSupervisor` caps captured child output at 256 KiB keeping head and tail (`appendCapped`); pinned by `testCapturedOutputIsCappedKeepingHeadAndTail`.
- **E6** untested paths → `testSecondRunWhileOneIsActiveThrowsAlreadyRunning` (bundled engine `alreadyRunning`) and `testOffPoolCancelDropsTheAnswerButLetsTheWorkFinish` (off-pool cancel semantics) added.
- **G2** hardcoded "On"/"Off" VoiceOver value → `GlassToggleStyle` reads the localized "On"/"Off" keys (vi table already maps them to "Bật"/"Tắt").
- **G3** missing a11y labels → Chrome-import extension toggle carries the extension name; Advanced page-script field carries its title.
- **G5** duplicate button-style families → `PrimaryButtonStyle`/`SecondaryButtonStyle` are now typealiases of the single Raycast family; duplicated structs deleted.
- **G6** stale "batch sheet" comments → reworded to panel in `DropRejection.swift`, `ConversionQueue.swift`, `ChromeImportView.swift`.
- **G7** Welcome window clip → `IntroView` card now scrolls (ScrollView + `maxHeight: .infinity`, same pattern as `WhatsNewView`); the G7 window-screen edge is covered by the 3.0.1 visible-frame clamp.
- **G8** quit guard → `applicationShouldTerminate` also checks `WebStoreDownloadState.shared.isDownloading` and quit cancels the in-flight download.

Gate on the patched tree: `bash scripts/test.sh` fully green — 813 tests / 0 failures, appcast ok, dry-run ok, re-sign refusal sweep ok, copy tables ok (472 keys).

Still deferred, with reasons: **E7a** `ToolchainProbe` typed on `CLIRunner.XcodeStatus`/`SigningAccount.Team` (entangled — `Team.account` references the `SigningAccount` class itself, needs a dedicated refactor); **E7b** `ConversionPipeline → Design` `T()` edge (behavior risk, needs its own change); **E7c** `ConversionRequest.arguments(cliVersion:)` has no live caller — live path is `ConverterViewModel.makeArgs()` — but tests pin it, so removal is a product decision; **E8** newer-schema history has no in-app signal after downgrade-then-upgrade — product decision.

## Consolidation (2026-11-26, final)

All 38 local commits since the `v3.0.0` tag were squashed into a single release commit for **3.0.1** (local only, not pushed); the intermediate 3.0.1/3.0.2/3.0.3 labels used during the session were local-only working labels and are now one release. All four changelogs carry a single merged `## 3.0.1` section. Commit hashes quoted above (`5ed121b`, `36570af..6a5c7b4`) refer to the pre-squash local history, recoverable from the reflog. Gate on the consolidated tree: `bash scripts/test.sh` fully green — 813 tests / 0 failures, appcast ok, dry-run ok, re-sign refusal sweep ok, copy tables ok (472 keys).
