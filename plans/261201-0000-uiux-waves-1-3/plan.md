---
title: "UI/UX waves 1-3 — animation quick wins, intents+menu+dock, carry-over diff + settings export/import"
status: ALL DONE — waves shipped in 8b3e1d3 + 38aea9e + 1775cb0, PM fixes c0ed2f9/4772414/730515d, QC verdict SHIP (plans/reports/uiux-waves-1-3-qc-20261201.md), full test.sh green (all green, incl. 921+ tests). Not pushed; PM owns release.
created: 2026-12-01
---

## Outcome

Ship the three waves agreed with the user on 2026-12-01, in one executor branch with one commit per wave:

- **Wave 1 — animation quick wins** (from `plans/reports/ui-ux-animation-review-20261130.md`, proposals 1-4 + findings F1/F2, not yet shipped).
- **Wave 2 — App Intents mở rộng + menu bar "Recent conversions" + Dock progress/badge khi batch chạy.**
- **Wave 3 — KeepSettings diff view ở kết quả convert + export/import app settings.**

Wave 3 deliberately excludes the Notification Center widget (needs a new target in `project.yml`; app targets macOS 13.5 so it would need availability gates) — out of scope unless the user asks.

## Constraints (all from root AGENTS.md, binding)

- Four layers, one-way: `Features → Conversion → Core`. New files go in the right layer; **no new files at `Sources/` root**. Disk I/O / process / validation → `Sources/Core/`; UI feature → `Sources/Features/<Name>/`; one test file per unit in `Tests/`.
- After adding files run `xcodegen generate` (project.yml uses folder paths; never edit `Vibeduck.xcodeproj` or `Info.plist` by hand).
- Localization: agent-mode-variant strings → `Resources/Localization/copy/*.json` + run `python3 -I scripts/gen-copy.py`; single-variant strings → `String(localized:)` in `Resources/Localization/<lang>.lproj/Localizable.strings` (en + vi both). `LocalizationParityTests` and `gen-copy.py --check` must pass.
- Every animation respects Reduce Motion via `Theme.Motion.pick(_:reduceMotion:reduced:)`; transform/opacity only; no infinite loops beyond the existing aurora/bob.
- Singletons need injectable `init`; views get dependencies via `@EnvironmentObject`/`init`, never `.shared` in `body`.
- Clean-room: no competitor names, no `__viaduct*` identifiers, no `~/.viaduct` paths in shipped artifacts.
- No secrets committed. Conventional commits, one idea per commit, no AI references in messages.
- Tests: `bash scripts/test.sh` all green (it passes `PRODUCT_BUNDLE_IDENTIFIER=...` itself when the app is installed). Do not weaken tests.
- Executor commits **locally only, never pushes**. Report at `plans/reports/` with the Status block (`Status: DONE | DONE_WITH_CONCERNS | BLOCKED | NEEDS_CONTEXT`, Summary, Concerns) plus FINDINGS/TESTS/OBJECTIONS.

## Phase 1 — animation quick wins

Files: `Sources/UserModeView.swift`, `Sources/SettingsView.swift`, `Sources/Features/Main/MainMotion.swift`, `Sources/Features/Main/MainDashboard.swift`, `Sources/Features/Main/WorkspaceGrid.swift`, `Sources/Features/Shared/OriginLabel.swift` (only touch `Sources/Design/Tokens.swift` if a new token is genuinely needed).

1. Row transitions: apply `.transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))` (same pattern as the existing `extensionRow` in `SettingsView.swift:676`) to the `ForEach` bodies at `UserModeView.swift:935` and `:1051` and the native rows in `SettingsView.swift` — fixes F1.
2. Gate the drop-placeholder hover spring at `UserModeView.swift:1297` with `Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion, reduced: nil)` — fixes F2.
3. Numeric roll on count badges: `.contentTransition(.numericText)` + `.animation(pick(gentle), value: count)` on the panel header count, summary chips, native-section count and the health badge. `MainMotion.swift:22` already uses `symbolEffect`, so this matches the existing language. numericText is RM-safe (crossfade).
4. Hover lift on recent-panel rows in `WorkspaceGrid.swift`: subtle background lift via `onHover` + `pick(..., reduced: nil)`.
5. Origin pill crossfade: wrap `OriginLabel` in `.contentTransition(.opacity)` animated on `installedOrigin`.

## Phase 2 — intents + menu bar recent + dock progress

Files: `Sources/Features/Shortcuts/VibeduckIntents.swift`, `Sources/App.swift`, new `Sources/Features/BatchConvert/DockProgress.swift`, possibly `Sources/Features/Shared/StatusItemController.swift`; one new test file per unit under `Tests/`.

1. New App Intents alongside the existing `ConvertExtensionIntent` / `ListConvertedExtensionsIntent`: open Settings, re-sign extensions needing attention, convert from URL (download `.zip`/`.crx` then run the normal convert pipeline — reuse the Web Store download machinery where it fits), show conversion history. Register them in `appShortcuts`. Titles/descriptions follow the localization pipeline (App Intents use `LocalizedStringResource` — keep en+vi).
2. Menu bar / app menu: a "Recent conversions" submenu (last 5 records from `ConversionHistory`) — clicking opens the extension detail sheet; if the original source file still exists, offer "convert again".
3. Dock progress: `DockProgress` (injectable init, observes `ConversionQueue.shared`) driving `NSApp.dockTile` progress + badge count while items are queued/running, cleared when empty; started from `App.swift`. No new Xcode target.

## Phase 3 — KeepSettings diff + settings export/import

Files: `Sources/Features/KeepSettings/SettingsCarryOver.swift` + the result UI (`Sources/Features/Main/MainCards.swift` delivered state and/or `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift`), new `Sources/Core/AppSettingsSnapshot.swift` (disk I/O belongs to Core), settings UI in `Sources/SettingsView.swift` or `Sources/Features/Advanced/AdvancedSettingsPage.swift`; tests under `Tests/`.

1. Carry-over diff: after a conversion that carried settings over, show kept/dropped keys with reasons (from `SettingsCarry.Outcome`) as a collapsible list in the delivered card / detail sheet.
2. Export/import app settings: `AppSettingsSnapshot` encodes the app's own settings (agent mode, language, sound, update policy, etc.) to JSON; Settings UI gets Export (save panel) and Import (open panel + confirmation) buttons.

## Validation (executor must run all)

- `bash scripts/test.sh` — all four steps green.
- `python3 -I scripts/gen-copy.py --check` green.
- `xcodegen generate` after any new file; build succeeds.
- Manual smoke: drop one `.zip` (watch row transitions + hover + numeric roll), run a batch of 3 (watch Dock progress + badge), export then import settings.
- Report: `plans/reports/uiux-waves-1-3-executor-20261201.md` with Status block + FINDINGS/TESTS/OBJECTIONS.

## Risk & rollback

- `UserModeView.swift` (1408 lines) and `SettingsView.swift` (1254 lines) are god views: keep edits surgical inside the touched regions; a structural refactor is explicitly out of scope.
- Each wave is its own commit → rollback is `git revert <sha>` per wave. No shared-system or release changes in this plan; PM owns version bump and release.
