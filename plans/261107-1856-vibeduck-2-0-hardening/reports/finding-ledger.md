# Vibeduck 2.0 hardening: finding ledger

Date: 2026-11-07 (Asia/Saigon). Branch `feat/2-0-hardening`.

Sources:
- Core: `plans/reports/code-reviewer-261107-1836-core-review-2-0.md` (H1–H8, M1–M9, L1–L9)
- UX: `plans/reports/ui-ux-designer-261107-1836-ux-review-2-0.md`. Top findings are `UX-S0-n` (table in section 0). Issue lines in sections 1–6 are `UX-Sk-n`, numbered in the order they appear in each section.

Method: each status was checked against the code at HEAD (`2a0e937`). The working tree was clean when checked. Commit SHAs come from `git log --oneline 6ae56d6..HEAD`. Commit messages were not used as evidence on their own. Runtime behaviour was not exercised, so the items under "Pending manual verification" stay open until someone checks them on a live build.

Status key:
- **fixed**: the code does what the finding asks.
- **accepted**: deliberately not changed, for the reason given (user decision or accepted deviation).
- **partial**: some of the fix is in, and the note says what is missing.

## Core review

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| H1 | Reconvert deletes its only archived source | fixed | d5f5991, 0bf8f51 · `Sources/ExtensionUpdater.swift` | Archive slots are keyed by record UUID. A source already inside the archive is returned unchanged. The copy goes to a staging folder and is swapped in only when complete. |
| H2 | Removing or pruning history deletes files outside the archive | fixed | d5f5991, 0bf8f51 · `Sources/ExtensionUpdater.swift` (`archivedSlot`, `discardArchivedSource`), `Sources/ConversionHistory.swift` | Only paths that resolve inside the archive are touched, and they go to the Trash. The fallback in `remove` still deletes the Vibeduck-built `.app` with `removeItem`. That is app output, not user data. |
| H3 | `vibeduck://` install and remove run for any caller | fixed | cdcbeae · `Sources/Core/InputValidation.swift`, `Sources/App.swift` (`handleOpenURL`), `Sources/Features/Shared/ExternalRequestDialog.swift` | IDs must be 32 characters from a to p. `name` goes through `SafeName`. `remove` always asks. `install` asks unless it carries the token from the progress bridge. |
| H4 | CLI output races and drops the last lines | fixed | 7576f86, ccdf763 · `Sources/Core/ProcessSupervisor.swift` | Output is read serially. Exit is reported only after EOF on both pipes. A live conversion is still to be checked (see pending list). |
| H5 | Cancel and quit only SIGTERM node; cancel can stop another run | fixed | 7576f86, ccdf763, ed5bf68 · `Sources/Core/ProcessSupervisor.swift`, `Sources/Core/CLILease.swift`, `Sources/App.swift` | Each child gets its own process group. Stop is `killpg` SIGTERM, then SIGKILL after a grace period. Cancel acts on the caller's lease token. Quit calls `terminateAll`. Whether viaduct forwards signals is still open (Core review Q1). |
| H6 | Engine is unpinned npm "latest", auto-installed, unversioned | fixed | 692d3a9, 7576f86 · `Sources/Core/EnginePin.swift` (engine now bundled inside the app since 7dbb252; see `Tests/BundledEngineTests.swift`) | 17ec902: the engine swap is a single rename(RENAME_SWAP), so `cli` exists at every moment; an interrupted install is recovered at launch. |
| H7 | Convert blocks the main thread for seconds | fixed | 84642ff, 47954d2 · `Sources/Core/ToolchainProbe.swift`, `Sources/ConverterViewModel.swift` (around line 402) | Probes run off the main actor, are cached, and are dropped when the app becomes active. The card shows "Checking Xcode" while they run. |
| H8 | Releases can ship ad-hoc and are never notarized | accepted | 500541e · `scripts/release.sh` | Decision 4: no paid membership; real releases refuse ad-hoc, Developer ID/notarization documented for later. |
| M1 | App names used as paths, and same-name collisions | fixed | cdcbeae, d5f5991, 0bf8f51 · `Sources/Core/SafeName.swift`, `Sources/ExtensionUpdater.swift`, `Sources/ConversionHistory.swift` | 2f8f2ed, a5a0f2a: every --app-name goes through SafeName (incl. leading "-"); id-less local extensions with the same name map to the same .app at the engine level, so sharing a record is correct (accepted). |
| M2 | Migration import trusts manifest paths and ids | fixed | cdcbeae · `Sources/Features/Migration/MigrationArchive.swift` | `confinedSource` rejects absolute and `..` paths after resolving links. Store ids are validated. |
| M3 | Carried-over Chrome settings persist in plaintext | fixed | 0bf8f51, 3725716, 2d86146 · `Sources/Features/KeepSettings/SettingsCarryOver.swift`, `Stager.swift`, `LegacySeedScrub.swift` | The archive keeps the unseeded input. Each run deletes its seeded copy, and leftovers are removed at launch. Snapshots over 5 MB are skipped, and the log says so. Older archived seeded copies are scrubbed. |
| M4 | Progress bridge broadcasts paths and tool output | fixed | cdcbeae · `Sources/App.swift` (`baseSnapshot`, `FailureCode`) | The bus carries a failure code only. |
| M5 | Reconvert has no busy guard and drops the store id | fixed | d5f5991 · `Sources/ConverterViewModel.swift` (`reconvert`, around lines 700–716) | Reconvert is blocked while busy. Store and Chrome ids are carried over. |
| M6 | Rebuild differs from a user conversion; deferred updates wait | fixed | 0bf8f51, ccdf763 · `Sources/Core/ConversionRequest.swift`, `Sources/Core/CLILease.swift` | One request builder keeps advanced settings and background launch. Deferred engine work runs when the lease is released. |
| M7 | History kept in UserDefaults with embedded PNGs | fixed | 0bf8f51, 5222e73 · `Sources/Core/HistoryStore.swift` | `history.json` carries `schemaVersion` 1, icons are files, and writes are atomic. The phase 05 backup before migration was not checked. |
| M8 | Node is not checksummed, and its version is end-of-life | fixed | 500541e · `Resources/bin/fetch-node.sh` | Moved to v26.13.0 (current LTS). Each tarball is checked against `SHASUMS256.txt`. The signature on that file is checked when gpg is installed, and a warning is printed when it is not. |
| M9 | Untrusted archives keep symlinks and have no size limit | fixed | cdcbeae · `Sources/Core/SafeUnzip.swift` | Limits are 20,000 entries and 500 MB uncompressed. Symlinks pointing outside the tree are removed. How viaduct treats links is still open (Core review Q2). |
| L1 | Pipe helpers can deadlock | fixed | 7576f86, 4862fb5 · `Sources/Core/ProcessSupervisor.swift`, `Sources/Features/Resign/ExtensionResigner.swift` | Both stdout and stderr are drained. |
| L2 | `whichViaShell` has no timeout | fixed | 4862fb5 · `Sources/CLIRunner.swift` (around line 335) | 5 second timeout. |
| L3 | `semverLess` drops prerelease tags; flag gate is hard-coded | fixed | 692d3a9 · `Sources/Core/Semver.swift` (`Semver.isLess`, covered by `Tests/SemverTests.swift`), `Sources/Core/ConversionRequest.swift` | Prerelease ordering is handled. Flags are gated by engine version in `ConversionRequest.arguments`. |
| L4 | Log appends churn SwiftUI and removeFirst is O(n) | fixed | 657783e · `Sources/Conversion/LogRingBuffer.swift` | Fixed-capacity ring buffer. Batching of published updates was not separately checked. |
| L5 | Re-signing may leave a mismatched provisioning profile | accepted | – · `Sources/Features/Resign/ExtensionResigner.swift` | Non-issue for engine 1.18.0, which embeds no provisioning profile and no app groups (user decision). |
| L6 | `build.sh` hard-codes version and overwrites `/Applications` | accepted | 500541e · `build.sh` | build.sh reads the version; it still installs the Release build to /Applications by design. |
| L7 | Sparkle versioning, KEY_FILE permissions, same-version rebuilds | fixed | 500541e · `scripts/release.sh` (around lines 149, 175) | KEY_FILE mode is checked. A version already in the appcast is refused, so a same-version rebuild cannot ship. That cost is accepted. |
| L8 | Any local process can post bridge notes | accepted | – · `Sources/InstallProgressBridge.swift` | Cosmetic, and documented in code. The install token does not protect against local processes, because they can read the bus. It only stops web pages. |
| L9 | Swift 5 mode, no strict concurrency checking | fixed | – · `project.yml` (`SWIFT_VERSION` 5.0) | eea8796, 80dccda: targeted strict concurrency, clean build 0 warnings; complete mode has 70 warnings left (deferred to 2.x). |

## UX review, section 0 (top findings)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S0-1 | A single conversion never reaches Delivered while the window is visible | fixed | d5f5991, 7883891 · `Sources/ConverterViewModel.swift` (`finishUserPhase`, around lines 877–895) | Completion is scheduled once, whether the window is hidden or visible, after a short settle. |
| UX-S0-2 | Ad-hoc signing alert hidden behind the batch sheet | fixed | cdf6b69, 7883891 · `Sources/Features/Shared/ConversionQueue.swift` (`start`, `confirmParkedBatch`) | The signing question is asked once before the sheet opens and applies to the whole batch. Needs a live check (pending list). |
| UX-S0-3 | "Try Again" does not retry | fixed | d9ca15c · `Sources/ConverterViewModel.swift` (`retry()`) | `retry()` keeps the picked input. |
| UX-S0-4 | Delivered has no "Open Safari Settings" button | fixed | 7883891 · `Sources/UserModeView.swift` (around line 302), `Sources/Core/SafariSettings.swift` | The Delivered button calls `SafariSettings.open`. A build health pill is shown. |
| UX-S0-5 | ⌘Q and Dock → Quit do not quit | fixed | ed5bf68, 7883891 · `Sources/App.swift` (`applicationShouldTerminate`) | ⌘Q quits. Quit asks first only when work is running. The IA "keep running" toggle is dropped (decision 2). |
| UX-S0-6 | Settings switches are unnamed and not keyboard accessible | fixed | 0513745 · `Sources/Theme.swift` (`GlassToggleStyle`), `Sources/SettingsView.swift`, `Sources/Features/Advanced/AdvancedSettingsPage.swift` | The switch is a focusable Button with a value. Call sites pass real labels, and the label is hidden only where the row shows the same title. |
| UX-S0-7 | Status text fails WCAG AA in light mode | fixed | 0513745 · `Sources/Design/Contrast.swift`, `Sources/Theme.swift` | Light-mode text variants were added. `Tests/ContrastTests.swift` checks the pairs. |
| UX-S0-8 | No-Apple-ID dead end for ad-hoc builds | accepted | 7883891, 1eb2335 · `Sources/Features/Main/AdHocGuideSheet.swift`, `Sources/UserModeView.swift` (around line 321), `Sources/Features/Setup/SetupView.swift` | The guide sheet is reachable from Delivered and from setup. The Vietnamese copy uses "Phát triển" and "Tiện ích mở rộng". The exact-labels check only means something on a shipped build, so it moved to the 2.0.2 release checklist (owner decision, no code work remains). |
| UX-S0-9 | Health problems are only actionable inside Settings | fixed | 7883891 · `Sources/UserModeView.swift` (around line 655) | The "N need attention" chip is a button that opens Settings → Extensions, where Fix All lives. The main window has no inline banner. |
| UX-S0-10 | Invalid drops show a blank card, and web links are ignored | fixed | 7883891 · `Sources/Features/Main/DropRejection.swift`, `Sources/UserModeView.swift` | Non-extension files and web links are rejected with a message. Convert stays disabled. |

## UX review, section 1 (design versus implementation)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S1-1 | Delivered lacks Open Safari Settings CTA and health pill | fixed | 7883891 · `Sources/Features/Main/MainCards.swift` | Same fix as UX-S0-4. The pill shows the ad-hoc or team variant. |
| UX-S1-2 | General has no "Menu Bar: keep running" toggle | accepted | – · `Sources/SettingsView.swift` | Decision 2: ⌘Q quits and the toggle is dropped. |
| UX-S1-3 | Main window is two-column, not the mockup's single column | accepted | – · `Sources/UserModeView.swift` | Decision 1: two-column window kept. Screenshots of the Dev build become the new reference. |
| UX-S1-4 | Language switch needs relaunch, but IA asks for live switching | accepted | – · `Sources/Features/Language/AppLanguage.swift` | Relaunch is kept. The relaunch prompt explains it. `ia.md` still needs the matching update (phase 07). |
| UX-S1-5 | Extension rows lack "Details…" and "Check Store Update" | fixed | fe4d4c3 · `Sources/SettingsView.swift` (around lines 586–588) | Both actions are in the row menu. |
| UX-S1-6 | No live elapsed timer, no slow-part reassurance in the main window | fixed | d9ca15c · `Sources/Features/Main/PhaseStepper.swift`, `Sources/Features/Main/MainCards.swift` | The phase stepper shows run time. The building step says "This is the slow part. A minute or two is normal." |
| UX-S1-7 | Standard drop glyph is a crate, not a puzzle piece | fixed | 735e4a8 · `Sources/Features/Main/DropGlyph.swift` | Standard uses `puzzlepiece.extension`. Agent keeps the crate. |
| UX-S1-8 | Agent sidebar accent line and badge not built | fixed | b5f9d75 · `Sources/SettingsView.swift` (around lines 171–180) | Accent line and badge are drawn in agent mode. |
| UX-S1-9 | Standard reserves an empty 26 pt route row | fixed | 735e4a8 · `Sources/Features/Main/AgentChrome.swift` | `RouteRow` is shown in agent mode only. |
| UX-S1-10 | Reveal runs about 4.5 s instead of 600 ms | accepted | – · `Sources/Features/AgentMode/AgentModeCoordinator.swift` | Decision 3. The design docs need the matching refresh (phase 07). |
| UX-S1-11 | Design documents disagree with each other and with the code | fixed | – · `plans/261106-2105-v170-ui-ux-redesign/` | Design docs patched in plans/261106-2105-v170-ui-ux-redesign (gitignored folder, so no commit). |
| UX-S1-12 | Fifth and sixth sounds beyond the approved set | accepted | – · `Sources/Features/Sound/SoundCue.swift` | The five sounds are a deliberate design (phase 07 keeps them). The sound gate already uses the correct defaults key. |

## UX review, section 2 (user-flow friction)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S2-1 | Apple account step reads as the paid programme; no reason given when disabled | fixed | 1eb2335 · `Resources/Localization/en.lproj/Copy.strings`, `Sources/Features/Setup/SetupView.swift` | 918f374: the disabled-button reason shows whenever Xcode is not ready. |
| UX-S2-2 | "Later" does not say what the user gives up | fixed | 1eb2335 · `Resources/Localization/en.lproj/Copy.strings` (`setup.account.later_note`) | The note says Safari turns each extension off on quit without an account. |
| UX-S2-3 | Xcode gate plays the error sound and shakes | fixed | d9ca15c · `Sources/UserModeView.swift` (around lines 73–77) | The error cue and shake run only when `!vm.needsXcode`. They also run on the phase transition, so a re-created card does not replay them. |
| UX-S2-4 | Failure card has no next step | fixed | d9ca15c · `Sources/ConverterViewModel.swift` (error mapping), `Sources/Conversion/ConversionPipeline.swift`, `Sources/Features/Shared/LogExcerpt.swift` | Known reasons map to a cause and a fix. "Show Details" shows the last log lines. "Copy Log" stays. |
| UX-S2-5 | Phase labels promise Apple Development on ad-hoc runs and are misaligned | fixed | d9ca15c, 1eb2335 · `Sources/ConvertPhase.swift`, `Sources/Features/Main/PhaseStepper.swift` | 918f374: signing step chooses the ad-hoc label when no team will sign; unit-tested. |
| UX-S2-6 | Cancel clears the picked file | fixed | d9ca15c · `Sources/ConverterViewModel.swift` (`cancelKeepingSelection`), `Sources/UserModeView.swift` (around line 370) | Cancel keeps the selection. |
| UX-S2-7 | Drag highlight and scale stay on during converting | fixed | 7883891 · `Sources/UserModeView.swift` (lines 218, 228–234) | Hover highlight requires `canReselect`, which is false while converting. |
| UX-S2-8 | Return does not start the conversion | fixed | 7883891 · `Sources/UserModeView.swift` (around lines 275–308) | The main action button has `.keyboardShortcut(.defaultAction)`. |
| UX-S2-9 | Batch signing alert behind the queue sheet | fixed | cdf6b69, 7883891 · `Sources/Features/Shared/ConversionQueue.swift` | Same fix as UX-S0-2. |
| UX-S2-10 | Queue sheet blocks the window, no Retry Failed, no per-item log | accepted | d9ca15c · `Sources/Features/Shared/ConversionQueueView.swift` | Retry Failed and per-row logs added; non-blocking batch moved to the 2.1 backlog. |
| UX-S2-11 | Import button says "Import from Chrome…" but scans six browsers | fixed | 1eb2335 · `Resources/Localization/copy/copy-main.json` (`main.import.button`) | Now "Import from Browsers…". |
| UX-S2-12 | Non-actionable "N need attention" chip | fixed | 7883891 · `Sources/UserModeView.swift` (around line 655) | Same fix as UX-S0-9. |
| UX-S2-13 | Certificate notice shows banner and sheet on every open | fixed | fe4d4c3 · `Sources/SettingsView.swift` (around line 249) | The sheet is offered once per visit (`certificateSheetOffered`). |
| UX-S2-14 | Jargon shown to every user | fixed | 1eb2335 · `Resources/Localization/en.lproj/Copy.strings`, `Sources/Features/Main/MainDashboard.swift` | The listed terms are gone from both languages. The technical term is kept in the detail sheet. |
| UX-S2-15 | Welcome copy promises auto-repair of sandbox flaws | fixed | 1eb2335 · `Resources/Localization/en.lproj/Copy.strings`, `vi.lproj/Copy.strings` | The claim is gone. |
| UX-S2-16 | Weekly store updates silently add a login item | fixed | 7883891 · `Resources/Localization/copy/copy-settings.json` (`settings.extensions.store_updates.caption`) | The row has a caption that says so. |
| UX-S2-17 | App updates reachable only from Settings and the menu bar | fixed | fe4d4c3 · `Sources/App.swift` (around lines 423–424) | "Check for Updates" is in the application menu. |
| UX-S2-18 | Convert stuck at "all steps done" (Critical, in the convert flow) | fixed | d5f5991, 7883891 · `Sources/ConverterViewModel.swift` (`finishUserPhase`) | Same fix as UX-S0-1. |
| UX-S2-19 | "Try Again" does not retry (High, in the convert flow) | fixed | d9ca15c · `Sources/ConverterViewModel.swift` (`retry()`) | Same fix as UX-S0-3. |
| UX-S2-20 | Delivered has no way to enable the extension in Safari (High, in the convert flow) | fixed | 7883891 · `Sources/UserModeView.swift` (around line 302) | Same fix as UX-S0-4. |

## UX review, section 3 (native macOS)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S3-1 | ⌘Q hijacked, menu-bar item cannot be turned off | fixed | ed5bf68, 7883891 · `Sources/App.swift` | Same fix as UX-S0-5. |
| UX-S3-2 | No "Convert Extension… ⌘O" in the main menu | fixed | fe4d4c3 · `Sources/App.swift` (around lines 443–449) | File → Convert Extension… is in the main menu. |
| UX-S3-3 | Icon-only toolbar and row controls have no labels; ⋯ target about 16 pt | fixed | 0513745, d9ca15c · `Sources/SettingsView.swift`, `Sources/UserModeView.swift` | 918f374: icon-only controls labelled, ⋯ target 28×28 with tooltip. |
| UX-S3-4 | Help is only "Welcome Tour" | accepted | fe4d4c3 · `Sources/App.swift` (`help.menu.troubleshooting`, around line 436) | Help opens the public releases repository; the source repo is private. |
| UX-S3-5 | Custom `raycast*` button styles replace bezel buttons | accepted | – · `Sources/Theme.swift` | Intentional brand choice (phase 07 accepted list). |

## UX review, section 4 (accessibility)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S4-1 | Unnamed custom toggles, not reachable from the keyboard | fixed | 0513745 · `Sources/Theme.swift` | Same fix as UX-S0-6. |
| UX-S4-2 | Light-mode status contrast | fixed | 0513745 · `Sources/Design/Contrast.swift` | Same fix as UX-S0-7. |
| UX-S4-3 | Tap-only controls: drop card, Recent rows, Settings identity | fixed | 0513745 · `Sources/UserModeView.swift`, `Sources/SettingsView.swift` | `onTapGesture` removed from these views. They are buttons now. |
| UX-S4-4 | No VoiceOver announcements for phase, completion, failure or batch progress | fixed | d9ca15c · `Sources/Design/Components.swift` (`Announcer`), `Sources/UserModeView.swift` (around line 470), `Sources/Features/Shared/ConversionQueue.swift` (around line 322) | Announcements are posted for phase changes, completion, failure and batch progress. |
| UX-S4-5 | Reduce Motion gaps in setup, symbol helpers and button press | fixed | fd0fa74 · `Sources/Features/Setup/SetupView.swift`, `Sources/Features/Main/MainMotion.swift`, `Sources/Theme.swift` | Each named site checks the setting. |
| UX-S4-6 | Transformation overlay: no Esc, swallows clicks, not announced | fixed | 44e443c · `Sources/Features/AgentMode/TransformationOverlay.swift` | Esc skips it (coordinator), tap dismisses it, and the greeting is announced. Click handling after the overlay ends was not separately tested. |
| UX-S4-7 | Fixed font sizes do not follow the macOS text-size setting | accepted | – · `Sources/Theme.swift` | Custom fonts have no system Dynamic Type (phase 07 accepted list). |

## UX review, section 5 (localization)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S5-1 | Vietnamese instructions use English Safari labels | accepted | 1eb2335 · `Resources/Localization/vi.lproj/Copy.strings` | Now "Phát triển" and "Tiện ích mở rộng". Confirming Apple's exact Vietnamese labels only means something on a shipped build, so it moved to the 2.0.2 release checklist (owner decision, no code work remains). |
| UX-S5-2 | "Thêm vào Safari" differs from the real button label | fixed | 1eb2335 · `Resources/Localization/vi.lproj/Copy.strings` | The string is gone from `vi.lproj/Copy.strings`. Same bullet as UX-S5-1. |
| UX-S5-3 | `T()` in view bodies does not re-render on mode change | fixed | 415acf7 · `Sources/App.swift`, `Sources/Features/ChromeImport/ChromeImportView.swift` | 918f374: all T() calls inside view bodies use mode-aware copy. |
| UX-S5-4 | Vietnamese overflow at 760 pt | accepted | 1eb2335, d9ca15c · `Resources/Localization/vi.lproj/Copy.strings` | "Chuyển đổi extension khác" was replaced with a shorter string. The 760 pt visual check only means something on a shipped build, so it moved to the 2.0.2 release checklist (owner decision, no code work remains). |
| UX-S5-5 | EN plural "1 need attention" and mixed button case | fixed | 1eb2335 · `Resources/Localization/en.lproj/Copy.strings` | e3b851f: English button labels in title case. |
| UX-S5-6 | Agent status hides real problems ("Warehouse locked") | fixed | 1eb2335 · `Resources/Localization/en.lproj/CopyAgent.strings` | The vague wording is gone. |
| UX-S5-7 | Reveal always says "Good morning" | fixed | 44e443c · `Resources/Localization/copy/copy-onboarding.json` | Greeting depends on the time of day. |

## UX review, section 6 (motion and sound)

| ID | Finding | Status | Where | Note |
|----|---------|--------|-------|------|
| UX-S6-1 | DuckMark blink keeps running while the window is hidden | fixed | 8d5cd06 · `Sources/Design/WindowVisibilityReader.swift`, `Sources/Features/AgentMode/DuckMark.swift` | The blink pauses while the window is hidden or occluded. |
| UX-S6-2 | Error cue replays on card re-creation and on the Xcode gate | fixed | d9ca15c · `Sources/UserModeView.swift` (around lines 73–77) | Same fix as UX-S2-3. |

## Pending manual verification

These are the manual checks of the 2.0.2 release checklist: they have to run on the very build that ships, so they are re-checked per release rather than closed as code findings. No code work remains for any of them.

1. Real conversion with Node 26 and engine 1.18.0, including a cancel that leaves no `xcodebuild` or `codesign` process behind.
2. Safari store-page install token flow, end to end (H3, UX-S0-2 for batches).
3. Vietnamese Safari menu labels ("Phát triển", "Tiện ích mở rộng", "Cho phép tiện ích mở rộng chưa ký") against Safari with macOS set to Tiếng Việt (UX-S0-8, UX-S5-1).
4. VoiceOver and keyboard checks: Full Keyboard Access reaches every Settings switch, Space toggles it, and VoiceOver reads its name.
5. 760 pt layout in Vietnamese: "Chọn extension khác" and the Agent-VI converting pill (UX-S5-4).
6. Upgrade from 1.6.3 lists every previous extension (5222e73).

## Accepted decisions

- Two-column main window, 760 pt minimum (decision 1; UX-S1-3).
- ⌘Q quits, and the "keep running" toggle is dropped (decision 2; UX-S0-5, UX-S1-2).
- Agent-mode reveal of about 4.5 s is kept (decision 3; UX-S1-10).
- Developer ID, notarization and the hardened runtime are deferred because there is no paid membership. Release refuses ad-hoc builds instead (decision 4; H8).
- Engine pinned to 1.18.0. Engine updates arrive with app updates (decision 5; H6).
- L5 is a non-issue for engine 1.18.0, which has no provisioning profile or app groups (UX and core L5).
- Language switch keeps the relaunch (UX-S1-4).
- Fixed font sizes and custom button styles (UX-S4-7, UX-S3-5).


## Update 2026-11-08
- Verified on the Dev build: the 1.6.3 history (6 extensions) imports into history.json with icons; Quit exits fully with no leftover node or xcodebuild.
- Verified: real conversion with bundled Node 26.13.0 and engine 1.18.0 (ad-hoc and team-signed `--team auto`), no install.
- Fixed: the attention chip is hidden at zero (9a90b8a).
- Still manual: Safari store-page token flow, Vietnamese Safari menu labels (UX-S0-8, UX-S5-1), VoiceOver and keyboard pass, 760 pt Vietnamese layout (UX-S5-4), Try Again and invalid drop by hand.

## Update 2026-11-09
- ConverterViewModel split into ConverterViewModel, +Xcode, +Logging and +Lifecycle after phase-09's direction. The log buffer, debounced publish, daily update timer and history watch moved into private-state owners (ConversionLog, LifecycleWatches), so no internal mutable view-model state is exposed across files. No behaviour change; 463 tests pass.
