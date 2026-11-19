# Vibeduck 1.7.0 — Information Architecture (IA) Specification
**Date:** 2026-11-06  
**Status:** Approved for Implementation  
**Target:** macOS 13+ (Universal: Apple Silicon & Intel)

> **2.0.0 decisions.** The main window is two columns with a 760 × 600 pt minimum, not the single centred column in the mockups; the single-column mockups and `review.md` are superseded. Agent mode is always visible in Settings → General, with no secret gesture. ⌘Q quits the app completely. The reveal runs about 4.5 s (approved). Language changes apply after a relaunch. The sound set has five cues, and the sound gate reads `com.apple.sound.uiaudio.enabled`. Where this file disagrees with the code, the code and these notes win.

---

## 1. Window & Screen Hierarchy

```
Vibeduck Application
│
├── Menu Bar Extra (Persistent Resident Daemon)
│   ├── Status / Current Activity Header
│   ├── Converted Extensions Submenu (Last 8 + Count)
│   ├── Action: Convert to Safari… (Smuggle into Safari…)
│   ├── Action: Import from Browsers… (Raid Chromium City…)
│   ├── Separator
│   ├── Action: Open Vibeduck (Main Window)
│   ├── Action: Settings… (⌘,)
│   ├── Action: Welcome Tour / Mission Briefing…
│   ├── Action: Check for Updates…
│   └── Action: Quit Vibeduck (⌘Q)
│
├── Main Window (ID: "main", Min: 760 × 600 pt, two columns)
│   ├── Header Bar (Brand Lockup + Subtitle + Settings gear)
│   ├── Left Column (actions)
│   │   ├── Route Chip (Agent Mode only; Standard reserves no space)
│   │   ├── Central Dynamic Card (Drop Zone / Phase Stepper / Success Badge / Error Card)
│   │   ├── Primary CTA (Convert / Open Safari / Retry / Reselect)
│   │   └── Import from Browsers (Idle / Done states only)
│   ├── Right Column (300 pt): Recent Conversions List
│   └── Status Bar
│
├── Settings Window (ID: "settings", Min: 680 × 520 pt, NavigationSplitView)
│   ├── Sidebar (General, Extensions, Advanced, About)
│   └── Detail Panels:
│       ├── General (Language, Updates, Menu Bar, Onboarding Reset, [Agent Mode Toggle])
│       ├── Extensions (Health Banner, Converted Table, Batch Fix/Re-sign, Safari Store Button)
│       ├── Advanced (Debug builds, Side Panel query, Page scripts, Engine, Mac Migration, Warnings)
│       └── About (Version info, Viaduct-CLI Engine, What's New changelog)
│
├── Modal Sheets & Sub-windows
│   ├── Setup / Onboarding Window (First launch or explicit rerun)
│   ├── Browser Import Sheet ("Raid Chromium City" / Multi-browser scan & picker)
│   ├── Batch Conversion Queue Sheet (Active item progress, batch controls)
│   └── Welcome Tour / Mission Briefing Modal (Self-contained scrollable brief)
```

---

## 2. Consolidated Settings Architecture

### Current Problem Analysis:
In Vibeduck 1.6.x, the Settings window suffered from:
1. A disjointed vertical stack of ~12 fragmented cards with inconsistent padding and styling.
2. The language selector was an AppKit popup menu that clipped and overlapped its parent card boundary.
3. Advanced flags (side-panel query, page scripts, debug builds) were placed awkwardly across General and Extensions without logical separation.
4. No clear hierarchy between app preferences, converted extension management, and developer settings.

### Redesigned 4-Section Architecture:

```
┌──────────────────────┬────────────────────────────────────────────────────────┐
│  Sidebar             │  Detail View: Consolidated Sections                   │
├──────────────────────┼────────────────────────────────────────────────────────┤
│                      │                                                        │
│  ⚙️  General          │  • Certificate Notice (Conditional Warning Banner)    │
│  🧩  Extensions       │  • App Updates (Sparkle auto-check, manual check)      │
│  🔧  Advanced         │  • Language (English / Tiếng Việt inline segment/card)│
│  ℹ️  About            │  • Menu Bar Preferences (keep running on close)        │
│                      │  • Setup & Permissions (re-run onboarding)             │
│                      │  • [AGENT MODE] (always visible toggle)                  │
│                      │                                                        │
└──────────────────────┴────────────────────────────────────────────────────────┘
```

### Detailed Tab Specifications:

#### Tab 1: General (`SettingsTab.general`)
- **Certificate Expiry Banner (Conditional):** If certificate expires in < 30 days or is expired, shows prominent amber/red banner with direct action to re-sign and Xcode instructions.
- **Language Selection:**
  - Distinct segmented control or inline radio group (English vs Tiếng Việt).
  - Explicitly eliminates the confusing "System" option.
  - Selecting a language saves it and offers Relaunch. The change applies at the next launch, because the legacy `String(localized:)` strings are read only at launch and a live switch would leave them in the old language.
- **App Updates:**
  - Sparkle 2 integration.
  - "Automatically check for updates" toggle.
  - "Check for Updates Now" button with last-checked timestamp and current version.
- **Menu Bar Behavior:**
  - Toggle: "Keep Vibeduck running in the menu bar when the main window is closed".
  - Quit: ⌘Q and Dock → Quit quit the app completely, after a confirmation when a conversion or batch is running. Closing the window leaves the app in the menu bar.
- **Setup & Onboarding:**
  - "Run Setup Again…" button to re-verify Xcode, Apple ID, Full Disk Access, and Safari extension.
- **Agent Mode Toggle (Always Visible):**
  - Toggle: "Agent Mode (Chế độ Đặc vụ)".
  - Subtitle: "Enable Agent D's story voice, route track, and crate visuals."
  - When switched off, the app seamlessly reverts to Standard Mode instantly.

#### Tab 2: Extensions (`SettingsTab.extensions`)
- **Health & Signature Banner (Conditional):**
  - Displayed if any installed extension is missing sandbox entitlements, signed ad-hoc, or lost from Safari's registry.
  - Prominent "Fix All" / "Sửa tất cả" primary action button.
- **Safari Extension Integration Card:**
  - Status indicator: "Add to Safari button on Chrome Web Store: Active / Inactive".
  - "Reinstall Safari Extension" button to repair missing toolbar or store button hooks.
  - "Weekly Store Updates" toggle: "Check Chrome Web Store weekly for extension updates".
- **Converted Extensions Management Table:**
  - Clean unified list with columns: Icon, Name, Version, Health Status Pill, Last Signed Date, Actions.
  - Health Status Pills:
    - `Healthy` (Green check): Properly signed with active Apple Development certificate.
    - `Ad-Hoc` (Muted shield): Unsigned/ad-hoc build; requires Allow Unsigned Extensions.
    - `Needs Re-sign` (Amber wrench): Certificate renewed or sandbox lost.
    - `Safari Unregistered` (Red exclamation): AppKit/PlugInKit registration missing.
  - Row Actions (hover menu or context menu):
    - `Re-sign`: Immediate re-sign of single extension.
    - `Reveal in Finder`: Jumps to `~/Applications/Vibeduck/<Extension>.app`.
    - `Check Store Update`: Checks Chrome Web Store for new version.
    - `Remove`: Clean uninstall without leftover login items.
  - Table Header Batch Actions:
    - "Re-sign All" button.

#### Tab 3: Advanced (`SettingsTab.advanced`)
- **Engine Room (Viaduct-CLI):**
  - Shows installed Viaduct-CLI version (e.g. `1.18.2`) and Node runtime status.
  - "Check Engine Update" button.
- **Developer & Debug Options:**
  - "Debug builds" toggle: Injects readable console logging into converted extensions.
  - "Signing warnings" toggle: "Don't warn about runs without an Apple signature".
- **Side Panel & Page Scripts:**
  - "Override side-panel query" toggle + input field (defines query parameters for Safari popovers).
  - "Extension Page Script": Select custom `<chrome-id>.js` script to inject into extension pages.
  - "Open Page Scripts Folder" shortcut button (`~/.viaduct/page-scripts`).
- **Mac-to-Mac Migration:**
  - "Export Converted Extensions…": Packages sources and manifests into a `.vibeduck-export` zip.
  - "Import Extensions Archive…": Restores extensions onto a new Mac and batch converts them.

#### Tab 4: About (`SettingsTab.about`)
- **App Identity:**
  - Agent D / Vibeduck logo mark (72 × 72 pt).
  - Version: `1.7.0 (Build 261106)`.
  - Author: `Agent Duck`.
  - Engine: Powered by `Viaduct-CLI` (credits preserved, link to documentation).
  - Copyright: `© 2026 Vibeduck. All rights reserved.`
- **Clean Presentation:**
  - Standard version info, engine credits, and What's New changelog reader (no secret codes or easter egg click targets).
- **What's New (Field Notes):**
  - Embedded clean Markdown changelog viewer showing release history with version pills.

---

## 3. Main Window State Machine

```
                                  ┌────────────────────────┐
                                  │      1. IDLE STATE     │
                                  │ Drop zone inviting drop│
                                  │ or Browse File button  │
                                  └───────────┬────────────┘
                                              │
                      ┌───────────────────────┴───────────────────────┐
                      │ File Dragged Over                             │ File Chosen / Dropped
                      ▼                                               ▼
         ┌────────────────────────┐                      ┌────────────────────────┐
         │  2. DRAG-HOVER STATE   │                      │  3. CONVERTING STATE   │
         │ Glowing border & pulse │                      │ 6-phase active stepper │
         │ Scale 1.02 lift        │                      │ Live elapsed timer     │
         └────────────┬───────────┘                      └───────────┬────────────┘
                      │ Drop accepted                                │
                      └──────────────────────────────────────────────┘
                                                                     │
                                    ┌────────────────────────────────┴────────────────────────────────┐
                                    │ Conversion succeeds                                             │ Conversion fails
                                    ▼                                                                 ▼
                       ┌────────────────────────┐                                        ┌────────────────────────┐
                       │   4. DELIVERED STATE   │                                        │    5. FAILED STATE     │
                       │ Green checkmark/stamp  │                                        │ Red warning card       │
                       │ "Turn on in Safari" CTA│                                        │ Human error summary    │
                       │ Convert Another button │                                        │ "Copy Log" & "Retry"   │
                       └────────────────────────┘                                        └────────────────────────┘
```

### Detailed Phase Stepper Progression:
While converting, the central card expands smoothly from `230pt` to `300pt` (`Motion.Spring.gentle`), displaying the 6-phase atomic stepper:

1. **Unpacking:** Extracting `.crx`, `.zip`, or reading unpacked folder.
2. **Inspecting Manifest:** Validating Manifest V2/V3 schema, permissions, and icons.
3. **Swapping Parts:** Translating Chrome APIs to Safari Web Extension APIs.
4. **Xcode Project Generation:** Creating native Xcode project and extension bundle.
5. **Signing & Packaging:** Applying Apple Development certificate and verifying sandbox entitlements.
6. **Registering in Safari:** Executing `pluginkit` registration and notifying Safari.

---

## 4. Onboarding Checklist Flow (Setup)

Designed for users launching Vibeduck for the first time:

```
┌────────────────────────────────────────────────────────────────────────┐
│                        Before We Roll / Thiết lập                      │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│  [1]  🔨  Xcode Developer Tools                     [ Status: Ready ]  │
│           Apple's compiler required to build extensions                │
│                                                                        │
│  [2]  👤  Apple Development Certificate             [ Action: Sign in] │
│           Keeps extensions active after Safari restarts                │
│           (Xcode → Settings → Accounts → Manage Certificates)          │
│                                                                        │
│  [3]  🔓  Full Disk Access                          [ Action: Allow ]  │
│           Allows Vibeduck to read installed extensions & settings      │
│           from Chrome, Brave, Arc, Edge, Vivaldi, Opera                │
│                                                                        │
│  [4]  🧭  Safari Extension (Store Button)           [ Action: Turn on] │
│           Enables one-click "Add to Safari" on Chrome Web Store        │
│                                                                        │
├────────────────────────────────────────────────────────────────────────┤
│  [ Primary Action Button: "Continue" or "Open System Settings" ]       │
│  [ Secondary Action: "Skip / Do this later" ]                          │
└────────────────────────────────────────────────────────────────────────┘
```

### Step State Progression:
- Each row can be: `Pending` (grey circle), `Active / Open` (teal ring with detailed guide), `In-Progress` (spinning wheel), `Completed` (emerald checkmark with bouncy animation).
- After Step 4 completes, the view transitions with a cross-fade to the **Welcome Tour (Standard) / Mission Briefing (Agent)**.

---

## 5. Agent Mode Toggle & The Reveal Moment

Agent mode is a normal, always-visible toggle located in **Settings → General**, labeled **"Agent mode"** with a clear one-line description in each mode and language. There is NO secret unlock code, no 5-click gesture, and no typed sequence.

### 5.1 The Reveal Moment (Switching ON):
When the user flips the Agent Mode toggle **ON**, the reveal plays over the Settings window for about **4.5 s**. This duration is approved and replaces the 600 ms compound animation first specified:
- **Timeline:** the duck runs in and suits up. The reveal sound starts at 1.61 s so its thunk lands with the hat at 2.16 s. The `CLASSIFIED` stamp lands at 2.91 s, and the moment holds 1.6 s after that.
- **Visuals:** The window dims behind a teal glow. The greeting fades in just before the stamp, which lands at `-12°` with a spring overshoot.
- **Greeting:** Chosen by the local hour, as *"Good morning, Agent D."* (05:00–11:59), *"Good afternoon, Agent D."* (12:00–17:59) or *"Good evening, Agent D."* (all other hours). Copy keys: `reveal.greeting.morning`, `reveal.greeting.afternoon`, `reveal.greeting.evening`. The earlier "Welcome back to HQ, boss" line is not used.
- **Dismissal:** A click or Esc skips the moment. Clicks pass through as soon as it ends, so its fade-out never blocks the window.
- **Accessibility:** VoiceOver announces the greeting when the moment appears. Reduce Motion replaces the movement with a 150 ms cross-fade and the stamp sound, then holds the same 1.6 s.
- **Audio:** `reveal.caf` and `stamp.caf` play only when macOS "Play user interface sound effects" is on (see `design-system.md` §5.5).
- **Persistence:** The mode is stored as `appMode` (`standard` or `agent`) in the app's defaults, through `ModeStore`.

### 5.2 Switching OFF:
When the user flips the toggle **OFF**:
- **Visuals:** The duck lifts the hat, looks around and runs off to the left, about 1.9 s in all, with `suit-down.caf` as it goes. Reduce Motion gives a 150 ms cross-fade, then the sound, then about 1 s on screen.
- **Zero Friction:** No restart required, no lingering story tokens or stamps.
- **Persistence:** The mode is stored as `appMode` = `standard`.

---

### 5.3 Dynamic Logo Transformation:
The brand logo reflects the current mode across all surfaces:
- **Standard Mode:** Plain duck with no hat.
- **Agent Mode:** Agent D wearing the signature fedora.
- **Transition:** Plain duck ↔ hat duck suit-up/suit-down, spec in `design/logo-transform/` (with interactive demo at `design/logo-transform/demo.html`). Under Reduce Motion, a clean cross-fade is used.

## 6. Language Selection & Localization Rules

### 6.1 Two Languages Only:
- Supported: **English (`en`)** and **Tiếng Việt (`vi`)**.
- The redundant `"System"` option is **permanently eliminated** to prevent confusion and locale-mismatch bugs.

### 6.2 First Launch Detection:
- On initial launch, Vibeduck inspects `Locale.preferredLanguages.first`:
  - If the identifier starts with `"vi"`, default to `vi`.
  - Otherwise, default to `en`.
- This preference is written directly to `UserDefaults.standard.set(code, forKey: "appLanguage")`.

### 6.3 In-App Language Switching:
- Located prominently in **Settings → General**.
- Two-option segmented picker: `[ English | Tiếng Việt ]`.
- Switching language saves the choice and offers Relaunch. The new language applies at the next launch; there is no live switch (see §2, Tab 1).

---

## 7. Additional In-Depth Sheets & Dialogs

### 7.1 Extension Dossier (Inspector Sheet)
- **Path:** Triggered by double-clicking an extension row or choosing `Details…` in Settings → Extensions.
- **Data Displayed:** Extension Name, Chrome Web Store ID, Manifest version (V2/V3), App Bundle Path (`~/Applications/Vibeduck/<Name>.app`), Signing Identity, Certificate Expiry status, Sandbox entitlement verification, Safari PlugInKit status, and Local Storage / LevelDB migration summary.
- **Actions:** Reveal in Finder, Check Store Updates, Re-sign single extension.

### 7.2 Certificate Expiry Warning Modal
- **Trigger:** Certificate expiry countdown reaches ≤ 30 days or is already expired.
- **Content:** Prominent warning symbol, expiration date countdown, and the exact step-by-step breadcrumb:
  `Xcode → Settings → Accounts → Select Apple ID → Manage Certificates → + → Apple Development`.
- **Actions:** "Open Xcode" primary button and "Remind Me Later" secondary button.

### 7.3 Chrome Web Store "Add to Safari" First-Run Prompt
- **Trigger:** Shown once when Safari reports the bundled extension is disabled.
- **Content:** Step-by-step visual guidance to enable the Vibeduck extension under Safari Settings → Extensions.
- **Persistence:** `storeButtonPromptSeen` prevents recurring nagging.

### 7.4 Official Version Detection Sheet
- **Trigger:** Converting an extension known to have an official Safari release (e.g. 1Password, Bitwarden, AdGuard).
- **Content:** Comparison dialog offering to open the official Mac App Store listing or proceed with converting the Chrome version anyway.

### 7.5 Uninstall & Clean Traces Confirmation
- **Trigger:** Selecting "Remove" on an installed extension row.
- **Content:** Destructive confirmation specifying complete deletion of the app bundle, Safari extension registration, and archived settings with zero residual login items.

