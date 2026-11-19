# Vibeduck 2.0: third full review

Date: 2026-11-08 (Asia/Saigon). Branch `feat/2-0-hardening` at `424bc8b`. Scope: the whole 2.0 diff (`2d6fe87..HEAD`, 158 files), with focus on the 33 commits since the second review (`6a570cd..HEAD`).
Method: three independent read-only reviewers (core and security, UI/UX and copy, tests and release). The controller re-checked the top finding in code.

## Verdict
- **Tests and checks:** all 423 tests passed in each of 3 runs, the clean build has 0 Swift warnings, and copy parity holds (423 keys). The version, macOS 13.5 minimum, changelog headings and Sparkle notes are consistent.
- **Not ready to release yet:**
  - One confirmed High bug can stall conversions offline.
  - A group of entry points can overwrite a running conversion.
  - ⌘V can wipe the current result.
  - Copy around the new Web Store feature contradicts it.
  - Two release-script gaps can leave a release half-published.
- **Size of the work:** none of this is a design problem. The fixes are about one day.

## High
1. **Endless engine-install loop (confirmed in code).** `ConverterViewModel.swift:971-988` together with `installPinnedEngine` (`:319-347`).
   - When the pinned install fails but an older engine is on disk, `installPinnedEngine` returns `updater.isInstalled == true`.
   - `runCLI` then sees `!isPinnedInstalled` and installs again, forever.
   - **Who hits it:** someone upgrading from 1.6.3 who presses Convert while offline. They see an endless "Downloading…" loop, and batches stall.
   - **Second case:** while a rebuild holds the engine, a deferred swap re-downloads the tarball on every pass.
   - **Fix:** install at most once per attempt, then run on whatever engine is installed.
2. **Entry points without busy checks overwrite a running flow.**
   - **Which entry points:**
     - `ConversionQueue.start` (and its `launch` calls `vm.cancel()`).
     - File → Import from Browsers.
     - `reconvert` during a store download.
     - The download completion (`App.swift:331-349`), which calls `resetUserFlow()` and `selectInput()` mid-run.
   - **Effect:** a running conversion is cancelled silently. In the worst case, history records extension Y's name and store id with extension X's installed path, so removing Y deletes X's app.
3. **A stray ⌘V wipes the Delivered screen or the picked file.** Any pasted text containing "/" that is not a store link calls `refuseDrop`, which runs `resetUserFlow()` (`UserModeView.swift:634-653`). The Open Safari Settings result disappears.
4. **The Web Store link sheet and the official-version question can collide (PLAUSIBLE).** `WebStoreLinkSheet` starts the install before closing, and the official-version sheet tries to present on the same window. If SwiftUI drops it, `question` stays set, and drop, paste, ⌘O and store installs stay blocked until relaunch.
5. **Refusal copy contradicts the feature.** `drop.rejected.web_url` says "use Add to Safari on the store page". It is shown in the link sheet and for pasted, dropped and batch web links.
6. **The left column may overflow at the 600 pt minimum height (PLAUSIBLE, estimated).** The case is Delivered + ad-hoc note + Import + the new "Paste Web Store Link" button, especially Agent + Vietnamese.

## Medium
- **Input locked by background work.** Since `b1424bf`, `canPickInput` uses `isBusy`, which includes background auto-update and engine queries. Input is blocked for the whole weekly update pass, and `ExtensionUpdater.running` isn't published, so the lock can go stale. The pipeline already queues behind a rebuild, so gate input only on an active attempt, a download, an engine install or the prompt.
- **Archive migration deletes a shared file (rare).** Copy-then-delete can remove a flat file that another record still points to, when its copy failed and two records shared the file. Skip files any saved record still uses.
- **Language relaunch vs quit-cancel (PLAUSIBLE).** A second quit prompt can appear, two instances can stay up, and `stopping` never resets.
- **File → Convert from Web Store Link… is never disabled,** even during setup or busy states.
- **A failed store download shows the previous run's log,** because there is no attempt marker before the download.
- **One click on the Delivered card throws away the result.** The card is clickable when done, so a click resets the flow and opens the picker.
- **The Web Store download has no Cancel and no VoiceOver feedback,** because the phase stays idle.
- **Agent changelogs quote Standard UI names.**
  - EN: "File → Convert from Web Store Link…" (Agent UI: "Fetch from the Web Store…"); "Advanced, About" (Agent: "Gadgets", "Cover Story"); "Retry Failed" (Agent: "Retry the Failed Crates").
  - VI: "Tệp → Chuyển đổi từ liên kết Web Store…" (Agent: "Tuồn từ Web Store…"); "Nâng cao, Giới thiệu" (Agent: "Đồ nghề", "Vỏ bọc"); "Thử lại mục lỗi" (Agent: "Thử lại các thùng lỗi").
- **Vietnamese term mismatches:**
  - "Thử lại phần lỗi" vs the button "Thử lại mục lỗi".
  - "phần Extension" / "mục Extensions" should be Safari's real tab name, "Phần mở rộng".
  - The Agent changelog says "Đặc vụ Duck", but the UI says "Đặc vụ D".
- **What's New window is a fixed 560×780,** so Got It may fall off-screen on 1280×800 displays.
- **Release script:**
  - A failure after step 7 (push, public repo, Gist) cannot be fixed by re-running: the appcast item and tag already exist. Add an `origin/main` sync check and a resume mode.
  - Preflight doesn't check GitHub permissions (gist scope, push access to the releases repo).
- **Tests write to the real app's preferences:** window frames and saved state in `com.smithwinter.vibeduck`, because the test host uses the production bundle id.
- **The Web Store download-to-convert path has no test.**
- **README release step 1** lists only 2 changelogs, but the script requires 4.

## Low (selected)
- **Cancel while a finished run is being recorded:** the app is installed and the record is added, but the batch counts it as cancelled.
- **⌘V with a bare id** starts an install with no confirmation.
- **Same-id downloads:** concurrent downloads of one id share `Caches/<id>.crx` (PLAUSIBLE, self-heals).
- **Spurious "Waiting for a background update" line** on the forced re-run.
- **Link sheet:** an empty field + Return shows an error, and sheet errors aren't announced.
- **Esc:** it doesn't close the ad-hoc guide or the official-version sheet.
- **Edit → Paste** does nothing: paste is caught only from the keyboard.
- **Retry Failed** retries rows that can never succeed.
- **What's New item 1** says "choose Standard or Agent", but Settings has one Agent switch.
- **Vietnamese wording:** "liên kết", "link", "store" and "cửa hàng" are mixed. Standard VI changelog has a little slang ("hàng chính chủ").
- **Process cancel timing:** cancel often waits the 2 s EOF grace (bimodal timing in the test).
- **Fixed sleeps in two tests** can let them pass when they shouldn't.
- **Untested glue:** the quit-before-rebuild path and the What's New glue.
- **What's New frequency:** it shows once ever, not once per major release (decision).
- **Release tooling nits:**
  - `python3` isn't listed in the release tool check.
  - `--dry-run` still requires `main`.
  - The DMG isn't mounted and checked before upload.
  - `build.sh` uses `killall Vibeduck`, which also kills the Dev build.
- **Changelog date:** 2.0.0 is dated 2026-11-06; update it on release day.

## Decision for the owner: Agent D vs the franchise
The UI reviewer flagged that several elements together match one well-known cartoon character:
- a single-letter code name ("Agent D", like "Agent P");
- a fedora on a plain-looking water pet;
- the "check nobody's watching, put on the fedora" beat in the changelog and the reveal;
- a commander and a titled villain.

The invented names (Commander Heron, Baron Tollgate, Pond Station) are original. "Safari Zone" is also a well-known Pokémon location name. A parody of the trope is fine, but these pieces combined make it read as that specific character.
- **Suggested:** drop the "nobody's watching" beat, and consider a code name and route name that don't echo existing works (VI already says "Vùng hoạt động Safari").
- **The fedora** is part of the logo, so it is the owner's call.

## Verified as sound
- **Processes:** reaping and kill ordering (no signal to a recycled process group), lease tokens.
- **Conversion flow:** every `userConvert` path reports exactly one end.
- **History:** lossy decoding and a guarded 1.x import.
- **Input handling:** the Web Store parser rejects tricky hosts and ids.
- **What's New:** shown once, never for fresh installs.
- **Changelog:** follows the mode live.
- **Release script:** DMG-first publish order, the Node minos gate, the 4-changelog preflight, Node pins with GPG, key handling.

## Proposed fix order
1. Fix the High items: install loop, busy checks on all entry points, paste behaviour, sheet sequencing, refusal copy, left-column layout.
2. Fix the Medium items: input gating, migration guard, relaunch, menu disabling, log marker, Delivered click, download cancel and announce, copy and term fixes, What's New size, release resume and permission checks, test-host isolation, the Web Store path test, the README.
3. Fix the Low items worth doing. Then run the full suite and a Dev-build check, and merge into `main`.

## Open questions
1. Agent D resemblance: keep it as is, or tone it down (drop the beat, rename the code name or route)?
2. What's New: once ever, or once per major release (2.1, 3.0…)?
3. ⌘V with a bare extension id: install straight away, or ask first?
