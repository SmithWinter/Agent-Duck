---
phase: 07
title: UX polish, copy and design-doc refresh
priority: P2
status: pending
effort: 1d
---

# Phase 07: UX polish, copy and design-doc refresh

## Context
The Medium and Low items in sections 1–6 of the UX report that phase 06 did not cover.

## Requirements

### Flow and states
- **Converting:** show a live elapsed timer, and after 20 s add "This is the slow part, a minute or two" (that copy already exists for the snapshot).
- **Phase labels** follow the CLI's real phases (`PhaseStepper.swift:10-17`, `ConvertPhase.swift:10`). The signing label says ad-hoc when there is no team.
- **The failure card** maps known raw `✗` reasons to plain causes and fixes through a small table in `ConverterViewModel.errorReason`. It adds "Show Details", which expands the last 20 log lines, next to "Copy Log". Add unit tests for the mapping.
- **The Xcode gate** plays no error sound and no shake, because it is an expected step. The error cue plays once per failure and not when the card is re-created (`MainCards.swift:194-197`).
- **While converting,** the drag-hover highlight and scale are off (`UserModeView.swift:174-183`).
- **Batch:** add "Retry Failed", and let the user open each failed row's log (`ConversionQueueView.swift:147-185`).
- **The import button** says "Import from Browsers…" (`Copy.strings:78`).

### Settings and health
- **Extension rows** get "Details…" and "Check Store Update" actions (`SettingsView.swift:465-544`).
- **The certificate notice** shows either the banner or the sheet. It does not show both on every open (`SettingsView.swift:107-141,572-585`).
- **The weekly store updates row** has a caption saying it adds a login item.
- **Language** keeps relaunch-to-apply. The relaunch prompt explains this, and `ia.md` is updated to match (a decision: live switching would not cover the legacy `String(localized:)` strings).
- **"Check for Updates…"** is added to the application menu.
- **The main menu** gets "Convert Extension… ⌘O" and a Help item that links to the README troubleshooting section.

### Copy (through the JSON and `gen-copy.py`)
- **Jargon:** "Safari Unregistered", "Ad-Hoc Signature", "Lost sandbox entitlement", "Team ABC123", "Safari PlugInKit" and the "Viaduct OpenGUI" hint all get plain wording. The technical term moves into a tooltip or the detail sheet.
- **Setup Apple account step** (`Copy.strings:288-294`, `SetupView.swift:145-153,243-249`):
  - Title it "Apple Account (free)".
  - Split the instructions into "sign in" and "create a certificate".
  - Show why the button is disabled.
  - "Later" states what the user gives up.
- **Welcome:** remove the "auto-repairs sandbox flaws" claim (`Copy.strings:9`, vi `:9`).
- **Agent mode** errors and status keep the clear Standard wording; the Agent voice applies only to non-error copy (`CopyAgent.strings:95-100`).
- **Grammar and case:** fix the singular and plural ("1 needs attention") and use consistent title case on buttons.
- **The reveal greeting** depends on the time of day (morning, afternoon, evening).
- **Vietnamese overflow:** "Chuyển đổi extension khác" and the Agent-VI converting pill fit at 760 pt. Shorten the string, or allow two lines with `minimumScaleFactor` no lower than 0.9.

### Visual and motion
- **Drop glyph:** Standard uses a puzzle-piece glyph; Agent keeps the crate (`DropGlyph.swift:26`).
- **Agent-mode Settings sidebar:** add the accent line and badge (design-system §6.2).
- **Route row:** Standard mode no longer reserves the empty 26 pt row (`AgentChrome.swift:33-52`).
- **Reduce Motion:**
  - gate the setup springs (`SetupView.swift:39-42`)
  - `bounceSymbol` and `pulseSymbol` (`MainMotion.swift:10-26`)
  - the legacy press scale (`Theme.swift:247,267`)
- **Reveal overlay:** Esc skips it, it does not swallow clicks after it ends, and it is announced to VoiceOver. The duration stays as decided.
- **DuckMark blinking** pauses while the window is minimized or occluded (`DuckMark.swift:214-216,294-303`).
- **Mode switching:** `T()` lookups in view bodies re-render when the mode changes. Read the mode from the environment at the listed sites: `SetupView`, `UserModeView:112`, `App.swift:123-168`, `ChromeImportView:32`.

### Design docs
- **`plan.md`, `ia.md` and `design-system.md`** of the redesign plan describe:
  - the always-visible Agent toggle
  - the plain duck in Standard mode
  - the two-column main window
  - ⌘Q quitting
  - the reveal at about 4.5 s
  - the correct sound key `com.apple.sound.uiaudio.enabled`
  - the five sounds
- **The single-column mockups** are marked superseded.
- **New reference:** Dev build screenshots (Standard-EN, Standard-VI, Agent-VI, light and dark) go in `plans/261106-2105-v170-ui-ux-redesign/design/reference-2.0/`.

### Accepted, not fixed (record in the ledger)
- Fixed font sizes (macOS has no system Dynamic Type for custom fonts).
- The custom button styles (an intentional brand choice).

## Files
UI and copy files listed above, `Sources/ConverterViewModel.swift` (error mapping), `Tests/ErrorMappingTests.swift`, and the redesign plan's design docs.

## Validation
- `gen-copy.py` parity passes.
- Screenshots of every state in three variants, with no truncation at 760 pt in VI.
- Turn on Reduce Motion and step through setup, convert and the reveal.

## Risks and rollback
These are wide but shallow changes. Commit in small groups (flow, settings, copy, visual, docs) so any group can be reverted on its own.
