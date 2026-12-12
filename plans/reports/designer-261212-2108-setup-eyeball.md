NOT_SETUP_SCREEN

**VERDICT: NOT_SETUP_SCREEN**

Both `/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-4.png` and `/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-4b.png` show the **main converter UI** (identical across both frames), not the first-launch `SetupView` checklist or `SetupWelcome` screen defined in [SetupView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift) and [SetupFlow.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift).

## What Is Visible in Both Frames

- **Window & Header**: Dark-mode `Agent Duck` window (`880×632`) with macOS window controls, title `"Agent Duck"`, teal duck icon, `"Agent Duck"` heading, subtitle `"Convert Chrome extensions to Safari Web Extensions with Agent Duck Engine."`, and top-right Settings gear button.
- **Left Column (Converter Surface)**:
  - Dashed-border drop zone with a puzzle-piece icon, `"Choose or drop an extension"`, and `"Accepts .crx, .zip, .xpi, or an unpacked extension folder"`.
  - 2×2 button grid: `"Convert to Safari"` (disabled), `"Choose File..."`, `"Import from Browsers..."`, and `"Paste Web Store Link..."`.
- **Right Column (Recent Extensions — Key Diagnostic Clue)**:
  - Header `"Recent Extensions"` with badge `8` and top-right refresh button (`↻`).
  - Green pill `"8 healthy"`.
  - Focused `"Search"` input (green focus outline and caret at start), `"All"` filter dropdown, and `"Needs attention"` filter action.
  - Expanded `"Converted (8)"` list showing 5 visible rows (out of 8):
    1. `J2TEAM Cookies` (`3 hours ago`, `Converted`, green checkmark)
    2. `Close Du...ate Tabs` (`3 hours ago`, `Converted`, green checkmark)
    3. `Voz Next` (`2 days ago`, `Converted`, green checkmark)
    4. `Tab Board` (`2 days ago`, `Converted`, green checkmark)
    5. `Better Ly...e Music)` (`last week`, `Converted`, green checkmark)
- **Bottom Status Bar**: `"Engine 3.0.14-beta"`, green checkmark `"Xcode ready"`, and `"Apple team ready"`.

## Diagnostic Notes for PM

1. **Non-empty history is present in the captured window**: The right column renders **8** existing converted extensions with timestamps (`3 hours ago`, `2 days ago`, `last week`), rather than an empty history.
2. **Why `SetupView` did not appear**:
   - Even if all readiness/toolchain/store-button checks were already passing on this Mac, `SetupFlow.refreshNow()` ([SetupFlow.swift:221-229](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L221-L229)) would still keep `isActive = true` and render `SetupWelcome` inside `SetupView` — never the two-column converter UI.
   - Instead, `SetupFlow.isActive` is `false` here. Per `SetupFlow.startIfFreshInstall(history:)` ([SetupFlow.swift:113-121](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L113-L121)), setup is bypassed (and `setupDone` is set to `true`) whenever `history.records.isEmpty` is `false` or `setupDone` is already set.
   - Therefore, either window ID `11645` was captured from an already-running / non-fresh `Agent Duck` instance (not the clean `.dev` launch), or the `.dev` build read a shared/non-empty history location on disk rather than an isolated empty history.
