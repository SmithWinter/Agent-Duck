# Vibeduck 2.0: review before the new features

Date: 2026-11-08 (Asia/Saigon). Branch `feat/2-0-hardening`, commits `7257d50..9a90b8a` (55 commits, 134 files).
Method: three independent read-only reviewers (core and security, UI/UX, tests and release). The controller re-checked the top findings in code.
Core detail: `code-reviewer-261108-1055-core-2-0-review.md`. The UI and tests reviewers returned their findings inline; they are summarized here.

## Verdict
2.0 is not ready to ship yet. Two blockers were confirmed in code. Neither is a design problem, and both can be fixed in a day together with the High items. Build and tests are healthy: 342 tests passed in 3 of 3 runs, and copy parity holds (392 keys).

## Blockers (confirmed)
1. **Batch conversion is broken.**
   - Since conversions start with an async "Checking Xcode…" step, `userConvert()` returns before the run starts.
   - The queue checks `vm.isRunning` straight away (`ConversionQueue.swift:251-262`), sees false, marks the item "not started" and moves on.
   - Every item fails, while one stray conversion runs on the last-selected input.
   - This affects Import from Browsers and migration import.
2. **Node 26 needs macOS 13.5, but the app claims 13.0.**
   - `otool` shows `minos 13.5` on the bundled node. `project.yml` deploymentTarget, the appcast `minimumSystemVersion` and the README all say 13.0.
   - Macs on 13.0–13.4 would auto-update to 2.0, and every conversion would then fail.

## High
3. **The "checking" phase is not treated as busy.** A store-page install, Reconvert or ⌘Q during the check can swap the input under the run (`isBusy`, `App.swift:51,217`).
4. **Try Again re-runs whatever is selected,** even when that cannot work: after a failed reconvert it converts the previous extension, after a store download failure it says "Pick an extension first", and it also retries a missing file or an incompatible extension.
5. **Retry Failed in the batch sheet can get stuck.** The signing question is asked again, and the alert cannot show under the open sheet (PLAUSIBLE; needs a manual run).

## Medium
- **History, upgrade path:**
  - Replacing records by store id or Chrome id can drop another install's record from the list. This conflicts with "list every previously converted extension".
  - One malformed record moves all of `history.json` aside.
  - The archive slot migration moves files before the new paths are saved.
  - Two records can share one archive folder (PLAUSIBLE).
- **Logs:** "Show Details" and "Copy Log" can show an older run's log.
- **URL drop:** the web-address drop message never appears, because only file URLs are accepted.
- **VoiceOver:**
  - Refused drops are not announced.
  - Step announcements flood VoiceOver.
  - The batch end says "All extensions converted" even when items failed.
- **Signing step label:** it can say ad-hoc while the build signs with a team (`adhocDespiteAccount` is never reset).
- **Settings:** three General switches have no VoiceOver name (`Toggle { EmptyView() }`).
- **Release script:**
  - `--skip-github` still needs `gh` and fails after pushing.
  - There is no way to recover after a partial release: the appcast and tag are pushed before the DMG release.
- **Tests:**
  - The process-group cancel test passes even if SIGTERM never reaches the group.
  - Three tests write to the real `~/.Trash`. This is the likely cause of the one-off failure, since it fails in write-sandboxed shells.

## Low (selected)
- **Main thread:** archive unpacking runs on the main thread during auto-update and when recording a conversion.
- **Rebuilds:** an auto-update rebuild cannot be cancelled, and ⌘Q during one does not ask.
- **First conversion after engine install:** its arguments are built before the install.
- **Copy:**
  - Agent-mode engine message names the wrong button.
  - VI: "hết hạn trong %d ngày" should be "hết hạn sau %d ngày".
  - VI: "Cửa hàng Chrome Web Store" says "store" twice.
  - Agent VI: "Không convert được" mixes in an English verb.
- **Reduce Motion:** toggle and row springs ignore it.
- **Slow-step note:** "This is the slow part" shows on any step after 20 s.
- **Test hygiene:** `InputValidationTests` leaks temp folders (181 left). Shared test-host state is never cleaned.
- **Stale script:** `scripts/sign-release.sh` should be removed or redirected.
- **Node checksum:** it is trusted from the same server; pin the tarball SHA-256 in the script.
- **ProcessSupervisor:** a late kill may hit a reused process-group id (PLAUSIBLE).

## Needs a person on a real Mac
- **Safari unsigned-extensions setting:** where it lives on current Safari. A reviewer believes Safari 17+ moved it to Settings → Developer, which would make the ad-hoc guide wrong. Also check the Vietnamese labels.
- **Drop card clicks:** whether clicking the glyph or title opens the picker.
- **Layout:** Agent + VI + ad-hoc Delivered fits in 600 pt height.

## Already verified as sound
- **Concurrency and processes:** ProcessSupervisor completion and process groups, the CLILease hand-off, the CLIRunner lock.
- **Input handling:** SafeUnzip, the `vibeduck://` token, Dev/production isolation.
- **Data and engine:** the 1.x import format, the engine install with rollback.
- **Release script refusal paths:** ad-hoc, key mode, duplicate version.
- **Versions:** the scheme and the changelog claims.

## Proposed order
1. Fix the blockers and the High items, plus the Medium history, log, VoiceOver and release-script items: about one day.
2. Run the full suite, then a Dev-build check: a batch of 3, Try Again, Retry Failed.
3. Then feature B: paste or drop a Chrome Web Store link to convert, and the "What's new in 2.0" screen. B extends the URL-drop path from Medium above, so the drop fix is done once.

## Open questions for the user
1. **Node vs macOS:** should the minimum be raised to macOS 13.5, or should Node be pinned to a line that still runs on 13.0?
2. **Non-store settings copies:** permanently deleting 1.x settings copies for non-store records means those extensions cannot be rebuilt. Confirm this is accepted (it was the earlier "xoá hết" decision).
