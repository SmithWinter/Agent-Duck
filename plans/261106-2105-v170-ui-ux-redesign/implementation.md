# Vibeduck 2.0.0 — implementation plan

Status: waiting for the design fix round · Version: **2.0.0** (user decision) · Ship: **internal test build first, no publish**

## Decisions
- Redesign ships as 2.0.0. History keeps its shipped numbers (1.4.0–1.6.3); semver applies from here.
- Two UIs over one layout: Standard (default) and Agent mode. **No unlock code**: Agent mode is an always-visible toggle in Settings → General. Switching it on plays the short reveal moment, and switching it off returns to Standard straight away.
- **Logo follows the mode (the transformation):** Standard mode shows the plain duck with no hat. Agent mode shows Agent D in the fedora.
  - Switching Agent mode ON plays a "suit up" transformation: the hat drops in from above, lands on the head with a squash and bounce, and the brim is tipped down; the eye narrows to a sly look; a teal flash or ring follows, then the CLASSIFIED stamp.
  - Switching it OFF reverses this: the duck lifts the hat off and it flies up and out, and the eye relaxes.
  - The logo swaps everywhere it is drawn live: in-app marks, the menu bar template icon (with and without hat), and the Dock icon via `NSApp.applicationIconImage`. The bundled app icon stays the plain duck, so Finder and Launchpad show the Standard look.
  - The motion takes its inspiration from the classic cartoon "pet becomes secret agent" moment, but the duck and hat are original art. No third-party character is named or imitated.
- **Sound is in scope**: a short reveal sound when Agent mode is switched on, and a light stamp/arrival cue. It plays only when macOS "Play user interface sound effects" is on, and the files are bundled, small and original.
- Languages: English and Tiếng Việt only. First launch picks from the macOS language and saves the choice. Existing "System" users migrate once to the language currently shown.
- The Extension detail (inspector) sheet is in scope.
- Design source of truth: `design/design-system.md`, `design/ia.md`, `design/copy.json`, `design/mockups/*`.

## Architecture
- **Mode**: `AppMode` (`standard`/`agent`), persisted in UserDefaults and published through the SwiftUI environment. Changing it re-renders live, with no relaunch.
- **Copy**: `copy.json` is generated into four string tables: `Localizable.strings` (standard) and `Agent.strings` (agent), each in `en.lproj` and `vi.lproj`. A single helper `T("key")` looks up the active mode's table and falls back to standard. The generator script lives in `scripts/` so copy edits stay one-file. Legacy strings not in copy.json keep their current keys.
- **Tokens and components**: `Theme.swift` is rebuilt from design-system.md (light and dark, motion tokens). Shared components (Section, Row, StatusPill, buttons, DropZone, PhaseStepper, Banner) are added, and each Agent-mode decoration is a modifier gated on mode.
- **Motion**: SF Symbols effects on macOS 14+ with macOS 13 fallbacks. A custom Agent D mark animation (blink, hat tip, working). Reduce Motion is respected everywhere, and nothing redraws at idle.
- **Isolation for internal tests**: a `Vibeduck Dev` build configuration with bundle id `com.smithwinter.vibeduck.dev`, so test runs never touch the installed app's defaults, migration or Safari registration.

## Phases (Haiku coders, sequential where files overlap)
| # | Scope | Main files |
|---|---|---|
| P0 | Mode + copy pipeline + 2-language picker + tokens/components + Dev config | Theme.swift, new Sources/Design/*, Features/Language, scripts/gen-copy.py, project.yml |
| P1 | Main window states + drop zone + phase stepper + Agent D mark animation | UserModeView.swift, ConvertAnimations.swift, Features/Animation |
| P2 | Settings 4 tabs, extension list + detail sheet, banners, cert dialog | SettingsView.swift, Features/Health, Features/Advanced, Features/Migration, new Features/ExtensionDetail |
| P3 | Onboarding, Welcome/Briefing, Agent-mode reveal on toggle | Features/Setup, Features/Intro, new Features/AgentMode |
| P4 | Menu bar, import sheet, batch queue, store prompt, official-version and uninstall dialogs | App.swift, Features/ChromeImport, Features/Shared, Features/SafariAlternatives |
| P5 | 2.0.0 version, changelog (EN/VI), internal build and screenshot verification | project.yml, CHANGELOG*, scratchpad scripts |

## Verification per phase
Build succeeds with zero warnings. 100% copy coverage (all four tables). The Dev build is launched and each screen is screenshotted in Standard-EN, Standard-VI and Agent-VI, then compared with its mockup. Nothing is published.
