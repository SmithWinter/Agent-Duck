---
phase: 06
title: "UX: High findings"
priority: P1
status: pending
effort: 1d
---

# Phase 06: UX High findings

## Context
The UX report findings #2 and #4–#10. The two-column window stays (decision 1), and ⌘Q quits (decision 2).

## Requirements
1. **Delivered enables Safari (UX#4).**
   - Extract `SafariSettings.open(extensionId:)` from `ConversionQueue.swift:263-277` and `StoreButton.swift:55`.
   - On Delivered (`MainCards.swift:96-168`, `UserModeView.swift:252-268`), the primary button is "Open Safari Settings" and the secondary is "Open extension". Add the build health pill: signed with team, or ad-hoc.
2. **Batch signing question (UX#2).**
   - Ask the ad-hoc signing question once, in the queue start flow (`ConversionQueue.start`, `:95`), before the sheet locks the window. The answer applies to every item.
   - Remove the per-item wait on the window alert (`ConversionQueue.swift:179-182`, `App.swift:123-147`).
3. **⌘Q quits (UX#5).**
   - `applicationShouldTerminate` (`App.swift:33-45`) returns `.terminateNow`. Remove `allowRealQuit`.
   - If a conversion or batch is running, ask "A conversion is running. Quit anyway?" and cancel the work through the supervisor before quitting.
   - Closing the last window still keeps the menu-bar item.
   - Remove or update the copy that says Quit only lives in the menu bar.
4. **Toggles are accessible (UX#6).**
   - Replace `GlassToggleStyle`'s `onTapGesture` (`Theme.swift:318-351`) with a style built on `configuration.isOn` that keeps keyboard focus and Space, or use the native `.switch` style with the teal tint.
   - Each call site passes its real label, and keeps the visual label hidden where the row already shows the title. Clicking the row title toggles the switch.
5. **Contrast (UX#7).**
   - Add light-mode text variants for yellow, green, red and ash that reach ≥ 4.5:1 on white and on the 15% tint.
   - Use them for every status text listed in the report.
   - Add a unit test that computes the WCAG contrast of each token pair.
6. **Ad-hoc guidance (UX#8).** A sheet reachable from the Delivered card and the setup "Later" path, with numbered steps and an "Open Safari" button:
   - show the developer features
   - Develop menu → Allow Unsigned Extensions
   - a note that Safari resets this on every quit

   The VI copy uses Apple's Vietnamese Safari labels. Verify the exact strings on Safari with the macOS language set to Tiếng Việt before finalizing, and record them in the phase report. Fix the "Thêm vào Safari" string to "Add to Safari".
7. **Health chip (UX#9).** The main window's "N need attention" chip (`UserModeView.swift:524-546`) is a button that opens Settings → Extensions with the problem rows first, and offers Fix All.
8. **Invalid drops (UX#10).**
   - `handleDrop` validates through `ExtensionInfo`. A file that isn't an extension shows a failed-style card, "This isn't a Chrome extension (.crx, .zip, .xpi or an unpacked folder)", with Convert disabled.
   - A dropped web URL shows "To install from the Chrome Web Store, use Add to Safari on the store page."
9. **Accessibility basics (UX report §4):**
   - The tap-only drop card, the Recent rows and the Settings identity become `Button`s.
   - Post VoiceOver announcements for phase changes, completion, failure and batch progress.
   - The main CTA gets `.keyboardShortcut(.defaultAction)`.
   - The icon-only toolbar and row controls get labels.
   - The ⋯ hit target is at least 28 pt.

## Files
- Modify: `Sources/Features/Main/MainCards.swift`, `Sources/UserModeView.swift`, `Sources/Features/Shared/ConversionQueue.swift`, `Sources/Features/Shared/ConversionQueueView.swift`, `Sources/App.swift`, `Sources/Theme.swift`, `Sources/SettingsView.swift`, `Sources/Features/Advanced/AdvancedSettingsPage.swift`, `Sources/StoreButton.swift`, `Sources/Features/Health/HealthBanner.swift`, `Sources/Design/Components.swift`, the copy JSON.
- Create: `Sources/Features/Main/AdHocGuideSheet.swift`, `Sources/Core/SafariSettings.swift`, `Tests/ContrastTests.swift`.

## Validation (Dev build, screenshots in Standard-EN, Standard-VI and Agent-VI)
- Delivered → Open Safari Settings opens the right extension pane.
- A batch of 3 on a machine without a team asks once and finishes.
- ⌘Q with no work quits (no process left). ⌘Q while converting asks first.
- With Full Keyboard Access on, tabbing reaches every Settings switch, and Space toggles it. VoiceOver reads each switch's name.
- An invalid file and a URL drop each show their message.

## Risks and rollback
- Changing the toggle style touches every Settings page. Compare screenshots before and after.
- Rollback: revert the commit.
