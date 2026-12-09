# Design Brief: Non-Modal Floating Update-Checking Panel

## Context
When Agent Duck is menu-bar-only (`NSApp.keyWindow == nil`), `UpdaterUserDriver.showUserInitiatedUpdateCheck` blocks on `NSAlert.runModal()`, preventing Sparkle 2.10.1 from starting the appcast fetch until the user clicks Cancel. Replacing the modal alert on the no-window path with a compact, non-modal floating `NSPanel` lets `showUserInitiatedUpdateCheck` return immediately so the fetch starts, while keeping the windowed sheet path unchanged.

## Spec

- **Panel chrome**: Use a private `NSPanel` subclass overriding `override var canBecomeKey: Bool { true }` with `styleMask: [.borderless]` (no `.titled`, no `.closable`, no `.nonactivatingPanel`), `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = true`, `level = .floating`, `isReleasedWhenClosed = false`, `hidesOnDeactivate = false`, and `isMovableByWindowBackground = true`.
  - *Rationale*: No separate titlebar copy key exists, so omitting the titlebar and traffic lights avoids duplicating `updates.checking.title` and removes close-vs-cancel ambiguity — Cancel (click or Esc via `.keyboardShortcut(.cancelAction)`) is the single exit affordance.
- **Size + placement**: Fit content with `NSHostingView.fittingSize`, constrained to `minWidth: 280`, `maxWidth: 360` (matching `UndoRemovalWindow`), and center with `panel.center()`.
  - *Rationale*: Keeps short and localized copy balanced in a compact horizontal strip while aligning visually with centered `presentLogPanel` and follow-up result alerts.
- **Content layout + progress affordance**: Root SwiftUI view wrapped in `.withAppMode()`, using `HStack(spacing: Theme.Space.md)` with `.padding(Theme.Space.lg)`:
  - Leading: `HStack(spacing: Theme.Space.sm)` holding `ProgressView().controlSize(.small).fixedSize()` + `CopyText("updates.checking.title")` (`Theme.Font.bodyStrong()`, `Theme.Colors.ink`, `.lineLimit(2)`, `.fixedSize(horizontal: false, vertical: true)`).
  - Trailing: `Spacer(minLength: Theme.Space.sm)` + `Button` with `CopyText("updates.checking.cancel")`, `.buttonStyle(.raycastTertiary)`, `.keyboardShortcut(.cancelAction)`.
  - *Rationale*: `ProgressView().controlSize(.small)` is the app's standard inline-checking affordance (`SetupView`, `MainCards`, `ChromeImportView`), whereas `TerminalLogView`'s `Cursor` is scoped to monospaced shell output and would look like an unexplained rectangle (especially solid under Reduce Motion); `.raycastTertiary` matches `TerminalLogPanel`'s Cancel button.
- **Cancel behavior**: Clicking Cancel or pressing Esc invokes Sparkle's `cancellation()` at most once (single-shot guard cleared on cancel or terminal dismissal) and closes the panel immediately; terminal callbacks (`showUpdateFound`, `showUpdateNotFoundWithError`, `showUpdaterError`, `showUpdateInstalledAndRelaunched`, `dismissUpdateInstallation`) close the panel without invoking `cancellation()`.
  - *Rationale*: Guarantees a late click or teardown cannot fire a stale cancellation or leave an orphan panel on screen.
- **Surface + contrast**: Solid `Theme.Colors.surface` fill inside `RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)` with a 1 pt `Theme.Colors.hairline` `.strokeBorder`.
  - *Rationale*: Mirrors `SettingsCard` (`glass: false`) and `UndoRemovalWindow`, keeping Light-mode contrast deterministic over arbitrary desktop wallpapers on macOS 15–25 instead of darkening through `.ultraThinMaterial`.
- **Motion**: Appear uses an opacity fade (`0 -> 1`) with `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion, reduced: nil)` (`0.15s` easeInOut; instant when Reduce Motion is on); disappear is immediate (`orderOut(nil)` with no exit animation).
  - *Rationale*: Checks typically last 1–2s and end in a synchronous `activateAndRunModal` alert, so exit motion or springs would collide with the result dialog.
- **Focus + accessibility**: Activate via `NSApp.activate(ignoringOtherApps: true)` before `panel.makeKeyAndOrderFront(nil)`; hide the decorative spinner from VoiceOver (`ProgressView().accessibilityHidden(true)`), set `panel.accessibilityTitle(T("updates.checking.title"))`, call `Announcer.say(T("updates.checking.title"))` on present, and respect `@Environment(\.accessibilityReduceMotion)`.
  - *Rationale*: Making a borderless `canBecomeKey = true` solid-surface panel key after app activation ensures Esc/Tab/Space and VoiceOver work reliably while avoiding `_NSGlassEffectWindow` key-window warnings.
- **Windowed sheet consistency**: Keep `NSApp.keyWindow != nil` on `NSAlert.beginSheetModal`, sharing the exact copy keys (`updates.checking.title`, `updates.checking.cancel`), single-shot cancellation guard, and terminal dismissal paths.
  - *Rationale*: Both entry paths present identical copy, cancellation semantics, and lifecycle so they read as one feature.

## AA Contrast Table (Light Mode)

| Element | Foreground Token (`LightHex`) | Background Token (`LightHex`) | Light Ratio | WCAG AA (>= 4.5:1) |
|---|---|---|---|---|
| Checking message | `Theme.Colors.ink` (`0x1D1D1F`) | `Theme.Colors.surface` (`0xFFFFFF`) | **16.83:1** | Pass |
| Cancel label (resting) | `Theme.Colors.ink` (`0x1D1D1F`) | `Theme.Colors.surface` (`0xFFFFFF`) | **16.83:1** | Pass |
| Cancel label (glass ceiling) | `Theme.Colors.ink` (`0x1D1D1F`) | `Theme.Colors.surfaceCard` (`0xEAEAEC`) | **14.01:1** | Pass |

*(Border separation uses `Theme.Colors.hairline` over `Theme.Colors.surface` plus `panel.hasShadow = true`; `ProgressView` uses native Light/Dark system tint over solid `Theme.Colors.surface`.)*

## Acceptance Criteria for the Developer
- [ ] On no-window "Check for Updates", `showUserInitiatedUpdateCheck` presents the non-modal floating `NSPanel` and returns immediately so Sparkle starts the appcast fetch.
- [ ] Panel uses borderless `NSPanel` subclass (`canBecomeKey = true`, no titlebar/traffic lights, `hasShadow = true`, `level = .floating`), centered via `panel.center()`, width `280...360 pt`.
- [ ] Surface is solid `Theme.Colors.surface` with `Theme.Radius.lg` and 1 pt `Theme.Colors.hairline` border (no outer `liquidGlass`).
- [ ] Content renders `ProgressView().controlSize(.small).fixedSize()` + `CopyText("updates.checking.title")` (`Theme.Font.bodyStrong()`, `Theme.Colors.ink`) and `CopyText("updates.checking.cancel")` button (`.buttonStyle(.raycastTertiary)`, `.keyboardShortcut(.cancelAction)`) inside `.withAppMode()`.
- [ ] No new localization keys or design tokens added; standard & agent mode (`en`/`vi`) render via `updates.checking.title` and `updates.checking.cancel`.
- [ ] Clicking Cancel or pressing Esc invokes `cancellation()` once and dismisses the panel; terminal callbacks dismiss the panel without invoking `cancellation()`.
- [ ] `Theme.Motion.fade` appear respects `@Environment(\.accessibilityReduceMotion)`, `ProgressView` is `.accessibilityHidden(true)`, `Announcer.say` + `panel.accessibilityTitle` are wired, and no `_NSGlassEffectWindow makeKeyWindow` warnings appear.
- [ ] Windowed sheet path (`NSApp.keyWindow != nil`) remains unchanged with identical copy and cancellation/dismissal invariants.

## Out of Scope
- Replacing the windowed `NSAlert` sheet or post-check result alerts (`showUpdateFound`, `showUpdateNotFoundWithError`, `showUpdaterError`).
- Modifying `TerminalLogPanel` / `presentLogPanel` or adding new localization keys or `Theme` tokens.
