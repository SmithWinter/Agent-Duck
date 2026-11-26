# Native vs converted classification — execution report

Plan: `plans/261126-1127-native-vs-converted-classification/plan.md` (phases 1–5).
Branch: `main`, base `d5f11de` (v3.0.0 published). Nothing pushed, no PR.

## What changed

### Phase 1 — one classifier

| File | Change |
|---|---|
| `Sources/Features/Shared/ExtensionRecovery.swift:14` | `enum ExtensionOrigin { case converted, native }` — the one place that decides what an installed host app is |
| `:24` | `static func of(appAt:) -> ExtensionOrigin?` — host `Contents/Info.plist` + a `com.apple.Safari.web-extension` appex; `nil` when the app is not an extension host at all |
| `:36` | `static func isNative(bundleID:)` — empty id answers `false`, so an unreadable bundle id never turns this app's app into a native one |
| `:44` | `static func isNative(appAt:)` — one plist read, no PlugIns walk, for the main-thread callers |
| `:133` | `read(appAt:)` now skips a native host through `ExtensionOrigin.isNative(bundleID:)` instead of re-deriving the prefix check; the scan therefore classifies every app it walks and adopts only converted ones |
| `:158`, `:164` | `hostBundleID(in:)` added; `safariAppex(in:)` narrowed from `private` to `fileprivate` so the classifier in the same file can share it |

Design choice: `ExtensionOrigin` lives in `ExtensionRecovery.swift` rather than a new
file. It is the same unit (what an installed app is), it keeps the prefixes and the
appex rule in one place, and it avoided adding a file for a single enum. The
classifier is the public way scanners use: I did **not** add a `classifyAll(folders:)`
that nothing calls — that would have been dead code; instead every scanner classifies
the paths it actually walks (`read`, `health`, `resignTargets`, the Settings row).

### Phase 2 — `Health.native`

| File | Change |
|---|---|
| `Sources/Features/Resign/ExtensionResigner.swift:29` | `case native` with its doc comment: a host this app didn't build, signed by its own developer |
| `:288` | `health(appPath:)` classifies **first**, before any signature read |
| `Sources/Features/Health/ExtensionHealthMonitor.swift:15` | `problem` sentence for `.native` (vi added to `Localizable.strings`) |
| `:22` | `var isIssue: Bool { self != .ok && self != .native }` |
| `:99` | the scan records an issue only when `health.isIssue` — so no banner, no menu-bar badge, no notification for a native host |
| `Sources/Features/Health/HealthBanner.swift:83` | pill key `settings.extensions.status.native` |
| `:95` | symbol `safari` (SF Symbols 1.0, available on macOS 11+, so fine on the 13.5 target) |
| `:108`, `:121` | `mute` fill / `body` label — the ad-hoc informational pair, not a warning colour |
| `:130` | `issueText` empty for native |
| `Sources/UserModeView.swift:1129` | the recent-list glyph switch gained `.native` (`safari`, mute) — it is exhaustive, so the enum case forced it |

### Phase 3 — refuse native, everywhere

| File | Change |
|---|---|
| `Sources/Features/Resign/ExtensionResigner.swift:100` | `resignBlocking` throws `.notConverted` when the host bundle id is a foreign one, **before** the `Contents/PlugIns` guard, `ditto`, `xattr` and `codesign`. Because it sits before the copy, a refused run creates no staging directory and changes nothing on disk |
| `:39` | `ResignError.notConverted` text is now "…is not a converted extension host app, so Agent Duck can't re-sign it." — the old "(no Contents/PlugIns)" was a lie for a native app (vi string updated) |
| `Sources/Features/Health/BulkActions.swift:37` | `resignAllTargets` delegates to the new rule |
| `:45` | `static func resignTargets(_:)` — app on disk **and** `!ExtensionOrigin.isNative(appAt:)`; static so it has a seam to test without the singleton |
| `:71` | `fixAllTargets` needs no change: it is driven by `issues`, which never holds `.native` (phase 2) |
| `Sources/SettingsView.swift:731` | the row menu takes the row's health; `:743` shows a disabled item carrying the reason (`settings.extensions.row.resign_native`) instead of a Re-sign button for a native row |
| `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:36` | `isNative` from the sheet's own inspection |
| `:75` | the reason line above the buttons |
| `:105`, `:117` | both button layouts disable Re-sign for a native host |
| `:180`, `:190` | sandbox and PlugInKit read "—" for a native host: those measurements are its developer's, not this app's |

### Phase 4 — tests

| File | Change |
|---|---|
| `Tests/ExtensionRecoveryTests.swift` | new "Classifying origin" section (7 tests: converted, engine prefix, native, non-extension, missing app, cheap-vs-full agreement, unreadable id) and `testScanLeavesAnotherDevelopersExtensionOut`. 14 → 22 tests |
| `Tests/ExtensionResignerTests.swift` | `AppFixture.makeApp` gained a `bundleID:` parameter whose default is now `com.vibeduck.fixture.<uuid>` — the fixture stands for a converted app, which it must, since `health` now classifies first. New: native health, "our app is not native", and the refusal test (`.notConverted`, tree digest unchanged, no new entry beside the app). 10 → 13 tests |
| `Tests/ExtensionHealthMonitorTests.swift` | `.native` in the case list, `testANativeHostIsNotAnIssue`, problem count 5 → 6 |
| `Tests/BulkActionsTests.swift` (new) | `resignTargets`: converted kept, native excluded, missing app / nil path excluded, mixed list order preserved |

### Phase 5 — copy + docs

- `Resources/Localization/copy/copy-settings.json`: `settings.extensions.status.native`
  (Native / Bản gốc) and `settings.extensions.row.resign_native`. Table 477 → **479**
  keys; `python3 -I scripts/gen-copy.py` regenerated all four `Copy*.strings`.
- `Resources/Localization/vi.lproj/Localizable.strings`: new native `problem`
  sentence; `%@ is not a converted…` entry replaced with the new wording.
- `docs/features/health.md`: `native` in the state list with the "classified before
  the signature, not an issue" rule, the `Bản gốc` pill, file anchors, test counts.
- `docs/features/resign.md`: new step 0 (the refusal, and why before the copy), the
  `.native` paragraph after the health ordering, updated anchors, and a stated
  limitation: `scripts/re-sign.sh` still guards on `Contents/PlugIns` only.
- `docs/features/shared.md`: recovery section + new item 9 on `ExtensionOrigin`, table
  anchors, test count, two new verification commands.
- `docs/features/extension-detail.md`, `docs/user-guide/suc-khoe-ky-lai-go-cai.md`:
  the sheet's native behaviour and the pill table row; stale anchors in those files
  corrected against source.
- `477` → `479` in the seven other docs that quote the copy-key count
  (language, keep-settings, setup, intro, migration, store-button, command-palette).
- `Vibeduck.xcodeproj/project.pbxproj` regenerated by
  `/opt/homebrew/bin/xcodegen generate` (only the new test file added).

`scripts/re-sign.sh` was **not** changed: the plan makes it a non-goal unless the
guard must be mirrored, and the gap is now documented in `resign.md` instead.

## Design choices worth knowing

- **Native needs the appex, foreign bundle id needs only the plist.** `of(appAt:)` is
  the full classification (appex required, so a plain app is `nil`); the checks that
  decide *refusal* use the bundle id alone, because a host that Safari lists always
  has the appex and the extra PlugIns walk is wasted on the main thread.
- **Unreadable → converted.** `isNative(bundleID:)` answers `false` for an empty id,
  per the plan's "app không đọc được bundle id → xử như converted".
- **`.native` has a `problem` sentence but no `isIssue`.** The sentence exists so the
  switch is honest and the copy contract test stays meaningful; `isIssue` is what the
  monitor, the banner and the badge read.
- **`resignTargets` reads one `Info.plist` per record on the main thread.** Same shape
  as the old `fileExists` check it replaces; for a typical list (< 20 records) that is
  well under a millisecond, and the refusal guard behind it is the hard stop.
- **`Health.native` is not reachable in `UserModeView`'s recent list today** (issues
  never holds it) — the case exists because the switch must be exhaustive.

## Verification

All commands run in `/Users/merlindumbledore/Projects/Vibeduck`.
`/Applications/Agent Duck.app` was running (pid 38653), so the test host bundle id
was passed as an xcodebuild **argument**, not an env var:

```bash
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
# ** TEST SUCCEEDED **
# Test Suite 'All tests' passed — Executed 811 tests, with 0 failures
# BulkActionsTests 4, ExtensionHealthMonitorTests 4,
# ExtensionRecoveryTests 22, ExtensionResignerTests 13 — all passed

bash scripts/test-appcast-insert.sh     # ok: appcast writer
bash scripts/test-release-dry-run.sh    # ok: a dry run publishes nothing
python3 -I scripts/gen-copy.py --check   # ok copy tables match the JSON (479 keys)
```

One intermediate build failed and was fixed: `Sources/UserModeView.swift` had a second
exhaustive `switch` over `Health` (`statusMark`), which the new case broke.

Docs were re-checked against source: every anchor quoted in `health.md`, `resign.md`
and `shared.md` was re-grepped after the edit (e.g. `enum ExtensionResigner` at `:10`,
`resignBlocking` at `:90`, the refusal at `:100`, `health` at `:282`,
`convertedBundleIDPrefixes` at `:78`, `ExtensionOrigin` at `:14`), and
`ls Sources/Features/Shared | wc -l` is still 16 (no new source file).

Status: DONE
Summary: Scans now classify every installed Safari host as converted or native, health reports native as an informational `.native` that never becomes an issue, re-sign refuses native before it copies anything, and both Settings and the detail sheet state why; 811 tests plus the appcast, release-dry-run and copy-key checks are green, committed locally on main.
Concerns/Blockers: `scripts/re-sign.sh` still guards on `Contents/PlugIns` only, so the manual script would attempt a native app in `~/Applications` — documented in `docs/features/resign.md` rather than changed, per the plan's non-goal. Nothing pushed; version bump and release left to the PM.
