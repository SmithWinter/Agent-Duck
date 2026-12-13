---
title: "Pre-publish deep review of 3.0 — DeepSeek executor (diff v2.0.19..HEAD)"
status: done_with_concerns
created: 2026-11-26
scope: git diff v2.0.19..b44ae3b (2.0.20 fixes + all of 3.0), then my fixes on top (1983623, b6fddb4, 23913c0)
plan: plans/261125-2356-v30-workspace-command-palette/plan.md
qc-audited: plans/reports/qc-phase2a-glm-20261126.md (F1–F6), plans/reports/qc-phase2b-glm-20261126.md (P1, N1–N6)
---

# Pre-publish deep review — Agent Duck 3.0

Review of the whole 2.0.20 + 3.0 diff, hunting bugs no test counts. Three of the four
findings below are real defects in shipped behavior; every one is now covered by a
test that fails on the pre-fix code (proved by mutation for D3, by measurement for D2,
by code path for D1). Version, CHANGELOG and `Vibeduck.xcodeproj` were not touched;
`xcodegen` was not needed because no file was added or removed.

## FINDINGS

### D1 — Medium — the palette ran a command whose row the app had greyed out

- **Evidence (pre-fix, b44ae3b):** `Sources/Features/CommandPalette/CommandPalette.swift:143-144`
  — `case 36, 76: if filtered.indices.contains(selection) { run(filtered[selection]) }`.
  No `isEnabled()` check, while the same row renders `.disabled(!enabled)` at `:118`.
  Keyboard and pointer disagreed. Reachable case: "Convert from Web Store Link" is
  gated `vm.canPickInput && !SetupFlow.shared.isActive` (`Sources/Core/CommandRegistry.swift:44`),
  so Return on that greyed row opened the sheet the registry deliberately disables.
- Secondary defect in the same handler: arrows could land on a disabled row
  (`(selection ± 1) % filtered.count`), leaving Return dead with no feedback.
- **Fix (1983623):** the rule is pure data on the registry —
  `CommandRegistry.runTarget(_:index:)` returns the command only when it is enabled and
  in range; `CommandRegistry.movedSelection(_:from:step:)` steps over greyed rows and
  wraps both ways, keeping the index when nothing else can run. The palette's key
  handler calls them; the unused `@Environment(\.dismiss)` in the same view is gone.
- **Tests:** `Tests/CommandPaletteTests.swift` +3 — `testReturnOnlyRunsAnEnabledCommand`,
  `testArrowsStepOverDisabledCommands`, `testArrowsKeepTheSelectionWhenNothingElseCanRun`.

### D2 — Low-Medium — search could not find accented Vietnamese titles typed without marks

- **Evidence (pre-fix):** `CommandRegistry.matches` used
  `title.localizedCaseInsensitiveContains(q)`. Measured on this machine with Foundation:
  `"Cài đặt".localizedCaseInsensitiveContains("cai dat")` → **false**,
  `"Đặt lại"` → **false**, `"Nhật ký".localizedCaseInsensitiveContains("nhat")` → **false**.
  In the Vietnamese localization — the primary market — a user typing `cai dat` got
  "no results" for a command visible on screen.
- **Fix (1983623):** fold both sides with
  `.caseInsensitive, .diacriticInsensitive, .widthInsensitive` and then `đ → d` by hand,
  because Unicode treats `đ` as its own letter: measured, `String.folding` leaves it as
  `"Đặt lại" → "đat lai"`, so the system folding alone is not enough.
- **Test:** `testMatchIgnoresVietnameseAccentsAndCase` (`cai dat`, `DAT`, `nhat ky`,
  `lien ket` match; `cai xep` does not).

### D3 — Medium (carry-over F1-2a / P1-2b) — the panel's column rule was untested, and its correctness rested on the `finish()` reset

- **Evidence (pre-fix):** `Sources/UserModeView.swift:225-237` held the only rule that
  decides whether the batch takes the action column (`queue.isPanelVisible`, `isRunning`,
  `vm.needsXcode`, `phase == .idle`, `inputPath.isEmpty`, `storeDownload.isDownloading`).
  `Tests/ConversionQueuePanelTests` pinned only the queue-level rule, so the coupling
  `finish() → vm.resetUserFlow()` (`ConversionQueue.swift:462`) was load-bearing and uncovered.
- **Proof the gap was real (mutation run):** I inverted the reset to
  `if reason == .needsXcode, !vm.isRunning { vm.resetUserFlow() }` and ran the flow tests
  that existed at b44ae3b plus mine. Result:
  `ConversionQueueFlowTests.swift:503: XCTAssertEqual failed: ("finishing") is not equal to ("idle")`
  and `:504: XCTAssertTrue failed - the finished batch's rows stay in the column`, while the
  pre-existing `testBatchPanelHoldsTheRowsUntilItIsDismissed` **stayed green**. That is
  exactly the blind spot QC described. Source restored byte-identically (`git status` clean
  before the docs commit) and the suite re-ran green afterwards.
- **Fix (b6fddb4):** `ConversionQueue.panelTakesColumn(isPanelVisible:isRunning:needsXcode:phase:inputPicked:storeDownloading:)`
  is a pure static next to `panelVisible`/`workspaceGridVisible`, with the finish contract
  written down; `UserModeView.showsQueuePanel` is now a one-expression read of it. The
  predicate is unchanged — the view's block stayed line-neutral, so no other citation moved.
- **Tests:** +5 rule tests in `Tests/ConversionQueuePanelTests.swift` (running, Xcode gate,
  finished batch, every phase that makes way for a single run, never without a batch) and
  +1 flow test in `Tests/ConversionQueueFlowTests.swift`
  (`testFinishedBatchKeepsTheColumnOnlyWhileTheFlowIsReset`) that reads the rule off a real
  finished batch.

### D4 — Info — doc anchors and counts this change made false

- **Fixed (23913c0):** `docs/features/batch-convert.md` cited `showsQueuePanel :233`
  (now `:230`) plus 16 `ConversionQueue.swift` anchors that shifted +21 (recomputed against
  HEAD, not by arithmetic — `openSafariExtensionSettings` had already drifted by 3 before
  this review). Its verification blocks were re-run and print what they now claim:
  `67, 82, 231, 291, 346, 374, 404` and `128, 131, 139, 144, 158`.
  `docs/features/shared.md:49` `:167-225` → `:231-282` (the old range was already wrong: 167
  was inside `closingTitle`); `docs/features/keep-settings.md:14,87` `:329` → `:392`;
  `docs/user-guide/convert-extension.md:125` `:210` → `:231`.
- `docs/features/command-palette.md` now describes accent-insensitive search and the
  disabled-row keyboard rule, names `runTarget`/`movedSelection` in the file table, and its
  verification block expects **477** keys instead of 478 — the What's New rewrite (e2f51b9)
  deleted `whatsnew.item4.*`/`item5.*` (4 keys), so 481 → 477 and the script has printed 477
  since that commit.

### No findings — checks that came back clean (negative results worth recording)

- **Localization:** 374 distinct copy keys are used in `Sources/` (grep for
  `T(`/`t(`/`copy(`/`CopyText(` with dotted literals); every one exists in the tables —
  no missing key in either mode or language. `gen-copy.py --check`: 477 keys, green.
  `whatsnew.item4/5` are fully deleted from the JSON and all four `.strings`.
- **Changelog parser with the new 3.0.0 section:** `Changelog.parse` reads
  `## 3.0.0 — 2026-11-26` as version `3.0.0` + date detail, the paragraph as the summary,
  and `### Added`/`### Changed` as sections. `ChangelogBundleTests` requires a section per
  bundle version (3.0.0 in `project.yml`) and all four files have one. The release script's
  `awk '$2 == $VERSION'` extraction (`scripts/release.sh:206`) returns 12/12/15/15 lines for
  3.0.0 across standard/vi/agent/agent.vi, so the "section is empty" preflight cannot trip.
- **Queue races / state:** `launch()` sets `items` before `isRunning`, so
  `isRunning && items.isEmpty` is unreachable from the batch path (`dismiss()` guards
  `!isRunning`); `cancel()` respects `vm.isRecordingRun` twice (model guard + disabled
  button); `runEnded` is gated by `expectingEnd`; `prepare()` tasks re-check `batchID`
  before touching `items`; `retryFailed` cannot double-launch.
- **Retain cycles / monitors:** palette and registry closures capture singletons only;
  `OffPoolJob`/`RunHandle`/`SignatureBox` are lock-guarded and resume exactly once;
  `KeyHandling.KeyView` removes its local monitor in `deinit` and its handler is
  `[weak self]`, so a leaked monitor cannot swallow keys app-wide.
- **The 2.0.20 off-pool work** (`ProcessSupervisor.offPool`, `readBack` timeout,
  `resignAll`/`fixAll` claiming the run synchronously) reads correct: `offPool` runs the
  blocking call on a thread it owns and drops the answer on cancel, `readBack` bounds the
  one interruptible-less step at 15 s, and the double-click races are closed by claiming
  `bulkStatus`/`resigningIDs` before the task's first hop.
- **Engine:** `NativeMessagingCallTransform` now emits `__vibeduckConnectNative`; nothing
  publishes it, which the transform's own doc comment and ADR-0006 state. No regression
  (the retired node runtime was the only publisher), no clean-room violation.

## TESTS

Run at HEAD `23913c0` (after all three commits; `/Applications/Agent Duck.app` was not
running at the time, the testhost argument was passed anyway as the brief requires).

```
$ xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
    -destination 'platform=macOS' -derivedDataPath .build/test-dd \
    PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost \
    -only-testing:VibeduckTests/CommandPaletteTests \
    -only-testing:VibeduckTests/ConversionQueuePanelTests \
    -only-testing:VibeduckTests/ConversionQueueFlowTests
** TEST SUCCEEDED **   Executed 46 tests, with 0 failures (0 unexpected) in 3.224 s

$ xcodebuild test ... (same arguments, whole suite)
** TEST SUCCEEDED **   Executed 792 tests, with 0 failures (0 unexpected) in 29.349 s

$ bash scripts/test-appcast-insert.sh      → ok: appcast writer
$ bash scripts/test-release-dry-run.sh     → ok: a dry run publishes nothing
$ python3 -I scripts/gen-copy.py --check   → ok copy tables match the JSON (477 keys)

$ cd Engine && swift test
** 279 tests, 3 skipped, 0 failures (0 unexpected) in 3.181 s
```

- **App: 792 pass, 0 fail.** 782 at b44ae3b + 10 new (5 panel rule, 3 palette keyboard,
  1 accent match, 1 column flow test).
- **Engine: 279 pass, 3 skipped, 0 fail** — unchanged, as expected.
- **Copy tables: 477 keys**, balanced across both modes and both languages. Note the brief
  and the plan's status line say 481; 477 is correct after the What's New rewrite.
- **Mutation check (not part of the suite):** inverting `finish()`'s reset failed exactly the
  new assertions quoted in D3, then the source was restored and the full suite re-ran green.

## OBJECTIONS

Not fixed here — each needs a product ruling, a by-hand check, or is out of scope.

1. **O1 (needs PM ruling, carry-over P2/F2-2a).** A batch that stops at the Xcode gate and
   is then Closed clears its rows, but `vm.needsXcode` and `phase == .failed` stay, so the
   gate card for the batch's last item reappears in the drop-card position. Logic is
   consistent (both paths retry that item), the surprise is real. Rule intended vs
   "Close always resets the flow".
2. **O2 (by hand, carry-over F3-2a).** The panel's Close carries
   `.keyboardShortcut(.cancelAction)` and now lives in the main window instead of a sheet.
   Whether Esc pressed under another open sheet (Feedback, palette) also dismisses the rows
   cannot be settled from code; it needs one manual pass on macOS 13.5 and 14+.
3. **O3 (new, by hand).** `RootView` now has two sibling `.sheet` modifiers (feedback,
   palette) plus the `Color.clear` chrome-import one. ⌘K while the report sheet is up will
   most likely do nothing — one sheet per host at a time — so the menu item is silently
   inert in that state. If that matters, the palette should move onto the same
   `background(Color.clear.sheet(...))` attachment the import sheet uses.
4. **O4 (info, performance).** `CommandPaletteView.titles` is read inside `row`, and
   `CommandRegistry.commands` rebuilds every command per access, so a render is O(n²) over
   ~13 rows. Invisible today; noted because the registry is the place a future command will
   do real work in `isEnabled`.
5. **O5 (info, convention).** `CommandRegistry.shared` and `CommandPaletteState.shared` use
   `private init()`, while AGENTS.md asks new singletons to have an injectable init
   (`BulkActions` complies). Testability is preserved through the pure statics, so I left it
   rather than ripple a view-model parameter through the palette.
6. **O6 (docs, pre-existing, out of scope).** Stale key counts elsewhere:
   `docs/features/language.md:104`, `keep-settings.md:109`, `setup.md:94`, `migration.md:88`,
   `store-button.md:89` say 473; `intro.md:96` says 477; `plan.md:3` says 481 keys and 782
   tests. Now 477 keys and 792 tests. The plan is a stateful record, so I did not edit it —
   the PM should refresh it when bumping the release notes.
7. **O7 (by hand, carry-over N6/F5).** The grid and panel at the 760×600 minimum, in both
   modes and both appearances, are still only reasoned about on paper. Nothing in this
   review changes their geometry.

## Commits (local only — nothing pushed, no PR)

- `1983623` `fix(palette): ignore accents in search and skip greyed rows on the keyboard`
- `b6fddb4` `refactor(queue): derive the panel's column rule on the queue so it is testable`
- `23913c0` `docs: keep the palette and batch notes true to the code`

---

Status: DONE_WITH_CONCERNS
Summary: Three real defects fixed and covered — the palette ran greyed-out commands from the keyboard and could not match accent-free Vietnamese queries, and the batch column rule was untested while resting on the `finish()` reset (mutation-proved); app suite 792 pass, engine 279 pass (3 skipped), copy tables 477 keys, release dry run and appcast writer green, all local and unpushed.
Concerns/Blockers: No blocker for shipping. Open rulings/checks: P2 gate-card reappearing after Close on an Xcode-gated batch (needs a PM decision), Esc routing while another sheet is open, ⌘K being inert while the report sheet is up, and the 760×600 visual pass in both modes and appearances — all recorded in OBJECTIONS with the pre-existing doc key-count drift (O6).
