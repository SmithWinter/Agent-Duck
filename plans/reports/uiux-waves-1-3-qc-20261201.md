# QC verdict — UI/UX waves 1-3 (diff ff0a467..HEAD) — 2026-12-01

Role: GLM 5.3 QC, read-only. Scope: commits 41d34cf (motion), b61b81d
(shortcuts/menu/dock), f4e48fe (settings snapshot + carry diff), 7836a8d
(PM fix wiring the carry fold), against plans/261201-0000-uiux-waves-1-3/plan.md
and root AGENTS.md. No source file was edited; the working tree stayed clean.

**Verdict: SHIP** — no P0. One P1 (shortcut can report a stale batch's result
as its own success) that the PM should fix in the pre-publish pass; it does
not corrupt state, crash, or block this publish. All other findings are P2/info.

Verification method: full read of every changed file and both waves' diffs
against the base, plus `python3 -I scripts/gen-copy.py --check` (green,
533 keys — run by QC). The 921-test / 0-failure `scripts/test.sh` run is the
PM's reported evidence, not re-run by QC.

## 1. Wave 1 — animation

Note for the record: the animation review's F1/F2 and proposals 1-2 (row
transitions, count-badge roll, gated drop-placeholder spring) were already
shipped **before** this range, in 080723b (in base ff0a467). The in-range
Wave 1 delta is the origin-pill crossfade and the batch-card hover lift. All
checklist items were re-verified at HEAD:

- Row transitions on all ForEach bodies: `Sources/UserModeView.swift:969`
  and `:972` (`rowTransition`, UserModeView.swift:1157 — opacity under
  Reduce Motion, move+opacity otherwise); `Sources/SettingsView.swift:681`
  and `:687` (same pattern, animated on the section's id list).
- Drop-placeholder hover spring gated: `Sources/UserModeView.swift:1408`
  uses `Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion,
  reduced: nil)`. Verified.
- Numeric roll: `.contentTransition(.numericText())` at
  `Sources/UserModeView.swift:1048`, `:1126`, `:1230`;
  `Sources/SettingsView.swift:714`; `Sources/Design/Components.swift:185`.
  numericText is a crossfade — RM-safe.
- Hover lift on recent rows: `Sources/UserModeView.swift:1301-1305`
  (`pick(Theme.Motion.micro, ..., reduced: nil)`, background lift only).
  Batch cards: `Sources/Features/Main/WorkspaceGrid.swift:158-168` — the
  overlay lift is drawn inside the background so it stays under the content;
  gated with `reduced: nil`.
- Origin pill crossfade: `Sources/Features/Shared/OriginLabel.swift:32-34`
  — `.contentTransition(.opacity)` animated on `origin` with
  `pick(Theme.Motion.micro, reduceMotion:)` (default reduced = 150 ms fade),
  so Reduce Motion leaves a fade, as the commit claims.
- No new infinite loops: `grep repeatForever Sources/` finds nothing outside
  the pre-existing `Theme.swift` aurora and `DropGlyph` bob. All new
  animation is transform/opacity only.

Wave 1: PASS.

## 2. Wave 2 — intents, recent menu, dock progress

### App Intents — `Sources/Features/Shortcuts/VibeduckIntents.swift`

All four new intents present: `ConvertFromLinkIntent` (:86), `OpenSettingsIntent`
(:168), `ResignExtensionsIntent` (:127), `ShowConversionHistoryIntent` (:187).
Registration: `VibeduckShortcuts.appShortcuts` (:220-231) covers all six
intents with `\(.applicationName)` phrases. `openAppWhenRun = true` on the
three acting intents; the read-only history intent deliberately omits it —
correct. Gates: `requireIdle()` (:24) refuses while the queue or a run owns
the engine. Titles/descriptions use `LocalizedStringResource`/`IntentDescription`
literals localized through the single-variant pipeline — vi translations in
`Resources/Localization/vi.lproj/Localizable.strings` (20 keys added in
b61b81d; "Convert Extension from a Link", "Open Agent Duck Settings", etc.).
The repo has no en Localizable.strings at all — English key-as-source is the
existing convention, and `gen-copy.py --check` plus LocalizationParityTests
are green, so en+vi is satisfied.

**P1 — `convertAndWait` ignores `queue.start`'s refusal, and can return a
previous batch's result as this shortcut's success.**
`Sources/Features/Shortcuts/VibeduckIntents.swift:28` discards the
`@discardableResult` Bool of `ConversionQueue.start`
(`Sources/Features/BatchConvert/ConversionQueue.swift:236`, refuses when
`vm.canStartNewFlow` is false, a batch is parked, or a signing answer is
pending — states `requireIdle()` cannot see). `queue.items` persists after a
batch ends until `dismiss()` (`ConversionQueue.swift:319-324`), so when a
previous batch's results are still in the panel and `start` refuses (a
re-sign in flight, a store download, the ad-hoc warning up), the wait loop at
:30 exits instantly, `queue.items.first` at :33 is the *old* item with
`.done`, and the shortcut returns the old extension's `installedPath` as
this conversion's success. This behavior predates the range
(ConvertExtensionIntent had the same ignored return), but this diff factored
it into the shared helper and extended it to a second intent. Fix is two
lines: `guard queue.start([item], vm:) else { throw ShortcutsError.busy }`.
Non-blocking for this publish (narrow trigger, no state corruption), but
should go in before the version bump.

**P2 — the signing-question park makes a convert shortcut give up while the
conversion still proceeds.** When `asksSigningQuestion(vm)` is true,
`start` parks the batch in `pendingStart` awaiting the user
(`ConversionQueue.swift:244-260`), `isRunning` stays false, and
`convertAndWait` falls through to the "isn't ready yet" error — even though
the batch launches once the user answers. The shortcut reports failure while
the app converts. Acceptable as a design limit of "waits until it's done",
but the error text misleads. Non-blocking.

**P2 — `ResignExtensionsIntent` reimplements Fix All instead of calling
`BulkActions.fixAll()`.** `VibeduckIntents.swift:136-147` loops
`fixAllTargets` through `resignRecord` only. `BulkActions.fixAll()`
(`Sources/Features/Health/BulkActions.swift:325`) additionally re-registers
`.notRegistered` records — the intent instead codesigns those, which does not
fix registration, yet a successful codesign counts them in the reported
`fixed` total. The intent also never claims `bulkStatus`, so the window shows
no re-sign progress while it runs (the busy-claim race itself is mostly
covered: `resignBusy` is true via `resigningGenerations` from the first
record onward), and the certificate-renewal notice is not retired. The commit
message's "runs the same per-record re-sign the window's own Fix All does"
overstates the parity. Non-blocking; fix by delegating to `fixAll()` or by
handling `.notRegistered` through `registerRecord` and claiming `bulkStatus`.

### Recent Conversions submenu — `StatusItemController.swift`

- Last 5: `history.records.prefix(5)` at :171; `ConversionHistory` inserts at
  index 0 (`Sources/ConversionHistory.swift:178`), so prefix = newest first. OK.
- Opens detail sheet: rows post through `DetailSheetRequest.shared.request`
  (:298-300), adopted by `RecentConversions` on appear and on change
  (`Sources/UserModeView.swift:989-1008`), one-shot with clear-on-adopt so a
  click never re-opens. A record gone from history clears the request anyway
  (no retry loop). Verified, and covered by `Tests/DetailSheetRequestTests.swift`.
- Convert Again only when the source is on disk: `recent.filter
  { FileManager.default.fileExists(atPath: $0.sourcePath) }` (:181), rows
  enabled by `vm.canStartNewFlow` (:199), and `reconvert()` re-checks
  `canStartNewFlow` itself (`Sources/ConverterViewModel.swift:631-632`), so a
  stale-enabled row no-ops rather than racing. OK.
- Menu rebuild on mode change: `menuNeedsUpdate` rebuilds from `makeMenu()`
  (:263-265), so mode/language/deliveries refresh on every open. OK.
- Info: `row.isEnabled` (:199) is frozen at menu-build time; the menu stays
  open seconds at most and the action re-checks — no action needed.

### Dock progress — `Sources/Features/BatchConvert/DockProgress.swift`

- Observes `ConversionQueue` via Combine (`$items` + `$isRunning`,
  `combineLatest`), no timer. Singleton with injectable `init(queue:)`,
  idempotent `start()` (:48, guarded by `cancellables.isEmpty`), `TestHost`
  guard so a test run never touches the shared Dock.
- Clears both: `isRunning` false → `DockTileState.state` returns nil →
  `render(nil)` sets `badgeLabel = nil` and `contentView = nil` (:67-71), so
  the bar and badge go on every batch end including failure/cancel.
- No leaked observer: `[weak self]` in the sink, subscription lives in the
  singleton for the app's lifetime, render hops to MainActor via `Task`.
- `render` skips unchanged states; `DockTileState.state` clamps finished to
  0…total and refuses total 0 — the divide-by-zero case is pinned in
  `Tests/DockProgressTests.swift`. OK.

Wave 2: PASS with the P1/P2 above.

## 3. Wave 3 — settings snapshot + carry diff

### `Sources/Core/AppSettingsSnapshot.swift`

- Refuses newer-version files: `decode` throws `Failure.newerVersion` when
  `version > currentVersion` (:175-176); a file naming no version is read at
  this build's version (documented leniency). Verified plus tested.
- Partial file never blanks unknown settings: every field decodes
  `decodeIfPresent` and `apply` writes only carried keys (:106-133); the
  `booleanIfSet` helper (:209-212) avoids the `bool(forKey:)` false-trap —
  an unset key stays unset. Verified plus tested.
- Exports no cert/secrets: the keys are app mode, language, signing pick,
  auto-update, beta channel, ad-hoc ack, and three advanced flags. Note:
  `signingSelection` carries an Apple Developer **team id** when the user
  picked a team — an identifier, not a credential; no private key or
  certificate leaves the Mac. Info, deliberate.
- `apply` writes only the ten owned keys, all through `Key` constants, and
  returns what it changed so the confirmation is honest. OK.
- UI (`Sources/Features/Advanced/SettingsSnapshotSection.swift`): save/open
  panels, a confirmation sheet before applying, count of applied settings,
  restart hint when the file's language differs from the running one, and the
  two stores that keep their own copy (`ModeStore`, `Updater.betaChannel`)
  are synced after apply. Wired into `AdvancedSettingsPage.swift` in f4e48fe. OK.

### Carry diff

- `SettingsCarryReport` and `orderedKeys` (local-first, deduped across
  local/sync) in `Sources/Features/KeepSettings/SettingsCarryOver.swift`;
  over-cap outcome reports no kept keys plus the dropped set. OK.
- `StoreSnapshotReader` now records dropped keys with reasons
  (unreadableKey/unreadableValue/notJSON) instead of silently skipping
  (`Sources/Features/KeepSettings/StoreSnapshotReader.swift:120-150`). OK.
- PM fix 7836a8d **is genuinely wired**: `UserModeView` owns
  `@State showsCarryDetail` (:18), passes `$showsCarryDetail` into
  `DeliveredCard` (:382), and the `.done` action row gains the toggle button
  when a non-empty report exists (:447-453). The card itself is
  `.allowsHitTesting(false)` (`Sources/Features/Main/MainCards.swift:198`),
  so the row is the only control — the fold is reachable, which the
  executor's in-card button was not. Stale state across runs is handled:
  `showsCarryDetail` resets on every phase change (UserModeView.swift:96-97)
  and `settingsCarryReport` is cleared in `resetUserFlow`
  (ConverterViewModel.swift:758). Verified.

**P2/info — the fold lost its animation with the PM fix.** After 7836a8d,
`SettingsCarryDetail` keeps `.transition(.opacity)`
(`Sources/Features/Main/MainCards.swift:262`) but nothing animates on
`showsCarryDetail` anymore (the executor's version animated on `expanded`;
the fix removed the in-card control and its `.animation`). The list now pops
in/out for non-RM users. Cosmetic; not blocking.

Wave 3: PASS with the note above.

## 4. Cross-cutting

- **Layers**: new files all in the right layer — `Sources/Core/
  AppSettingsSnapshot.swift`, `Sources/Core/ExtensionDownload.swift` (disk
  I/O; imports only Foundation, references only Core types `AppPaths`,
  `SafeName`), `Sources/Features/Advanced/SettingsSnapshotSection.swift`,
  `Sources/Features/BatchConvert/DockProgress.swift`,
  `Sources/Features/ExtensionDetail/DetailSheetRequest.swift`. No new files
  at `Sources/` root; no reverse dependencies introduced. PASS.
- **Xcode project**: `project.pbxproj` regenerated and committed in b61b81d
  (DockProgress, ExtensionDownload, DetailSheetRequest + their 3 test files)
  and f4e48fe (AppSettingsSnapshot, SettingsSnapshotSection + their 2 test
  files). All 10 new files present. PASS.
- **Localization**: both pipelines respected — menu strings went through the
  copy pipeline (`copy-sheets.json` + generated Copy.strings/CopyAgent.strings
  en+vi, `gen-copy.py --check` green, 533 keys); intent/error strings through
  `String(localized:)` with vi Localizable.strings (+20). See the Wave 2 note
  on the en key-as-source convention. PASS.
- **Clean-room**: no competitor names, no `__viaduct*`, no `~/.viaduct`
  anywhere in the diff. PASS.
- **Secrets**: none in the diff (the only "secret" string hits are the plan
  document's constraint text). PASS.
- **Singletons**: `DockProgress` and `DetailSheetRequest` both have
  injectable `init`; no `.shared` reads in any view `body`
  (`RecentConversions` reads `DetailSheetRequest.shared` as a property
  initializer, same pattern as the pre-existing `ExtensionHealthMonitor.shared`
  in that view — info, consistent with existing practice). PASS.
- **Commits / push**: conventional, imperative, scoped, one idea each, no AI
  references; branch is `main...origin/main [ahead 5]` — nothing pushed. PASS.

## 5. Tests

Five new test files, one per unit, all with real assertions — none vacuous:

- `Tests/AppSettingsSnapshotTests.swift` — round-trip across two defaults
  suites (every one of the 10 keys), file round-trip, not-a-snapshot
  refusals with error-case checks, newer-version refusal (99), unknown-key
  ignoring, partial-file no-blank, no-op import reports nothing, unshipped
  language never written, the machine's own AppleLanguages list never
  exported as a choice.
- `Tests/SettingsCarryReportTests.swift` — local-first dedupe, kept+dropped
  report, over-cap report (kept empty, reason carried), empty-report rule.
- `Tests/DockProgressTests.swift` — the state rule's math including total-0
  and counts past both ends.
- `Tests/DetailSheetRequestTests.swift` — one-shot semantics, idempotent
  clear, a later request surviving a double clear.
- `Tests/ExtensionDownloadTests.swift` — scheme/host rules, zip/crx magic
  bytes, HTML/truncated/missing refusals, and file-name sanitization
  including a `../evil.zip` traversal attempt.

Note: `ExtensionDownload.download(from:)` itself (the network path) is
untested — only its pure helpers are. Acceptable for unit tests; the
integration risk is the P2 below. The `bash scripts/test.sh` green run
(921 tests, 0 failures) is the PM's reported result; QC re-ran only
`gen-copy.py --check`.

## 6. Bug hunt (things tests don't count)

Covered in the sections above; consolidated:

| # | Severity | Blocks | Finding |
|---|---|---|---|
| 1 | P1 | No (fix in PM pass) | `convertAndWait` ignores `queue.start` refusal → stale batch result can be returned as success ([VibeduckIntents.swift:28](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shortcuts/VibeduckIntents.swift), [ConversionQueue.swift:236](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueue.swift)) |
| 2 | P2 | No | Signing-question park: convert shortcut errors out while the conversion still proceeds after the user answers |
| 3 | P2 | No | `ResignExtensionsIntent` re-signs `.notRegistered` records instead of registering them and counts them fixed; no `bulkStatus` claim ([VibeduckIntents.swift:136](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shortcuts/VibeduckIntents.swift) vs [BulkActions.swift:325](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift)) |
| 4 | P2 | No | 512 MB download cap enforced only after the body is fully downloaded; no request timeout — a bad link can still fill Caches before being refused ([ExtensionDownload.swift:111](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ExtensionDownload.swift)) |
| 5 | P2 | No | Carry fold opens/closes without animation after the PM fix (`.transition(.opacity)` with no driving animation) |
| 6 | info | No | Menu-bar Convert Again enablement frozen at menu-build time; the action re-checks, so worst case is a no-op |
| 7 | info | No | `signingSelection` team id exported in the settings file — identifier, not credential |
| 8 | info | No | No en Localizable.strings table exists; English source text is the key (existing repo convention; parity checks green) |

No retain cycles, no timer/observer leaks, no MainActor violations, no
hit-testing problems (the PM fix resolved the one that existed), no stale
carry-fold state across runs, menu rebuilds on open.

## Remaining risks

1. The P1 in finding 1 until fixed: a shortcut invoked in the right
   (uncommon but real) state reports the wrong extension as converted.
2. `ExtensionDownload.download` has no timeout and downloads before the
   size check; a hostile link costs disk and time even though it is refused.
3. App Intents behavior under the signing-question park (finding 2) — the
   "Waits until it's done" promise does not hold on that path.
4. Executor report `plans/reports/uiux-waves-1-3-executor-20261201.md` was
   not found in plans/reports/ — the pipeline record of the executor pass is
   missing (this QC re-run audited the commits directly, so the verdict does
   not depend on it).

Status: DONE_WITH_CONCERNS
Summary: Verdict SHIP — waves 1-3 match the plan, respect layers, localization, clean-room and Reduce Motion, with one P1 (convertAndWait can return a stale batch's result as success when queue.start refuses) plus four P2s for the PM's pre-publish fix pass.
Concerns/Blockers: None blocking. Recommend the two-line `guard queue.start(...)` fix and delegating the re-sign intent to `BulkActions.fixAll()` before the version bump.
