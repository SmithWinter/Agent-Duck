VERDICT: SETUP_SCREEN

# Setup Screen Visual Audit — Round 3

**Frames inspected (880×632, window ID 11808):**
- `+2.0s`: [/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-5a.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-5a.png)
- `+4.5s`: [/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-5b.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-5b.png)
- `+8.5s`: [/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-5c.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-5c.png)

## 1. Frame & Step Identification

All **three** frames (`5a`, `5b`, `5c`) display the new-setup checklist (`SetupView` in [SetupView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L9-L187)) with all four `SetupFlow.Step` rows from [SetupFlow.swift:13-23](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L13-L23) visible (including `.diskAccess` because a Chromium browser is installed on this Mac):

1. **Ready to Convert** (`.engine`) — Passed (`Ready` pill + green checkmark).
2. **Full Disk Access** (`.diskAccess`) — **Currently open/active step** (`2` badge in teal, tinted row surface).
3. **Safari Extension** (`.storeButton`) — Pending optional step (`3` badge, `Optional` tag pill).
4. **Paid Signing** (`.signing`) — Passed (`Ready` pill + green checkmark).

## 2. Layout Audit (880×632)

- **Window & centering:** The `maxWidth: 480` checklist column with `Theme.Space.xl` (24pt) padding is cleanly centered horizontally and vertically inside the 880×632 window (`minWidth: 540, minHeight: 600` in [SetupView.swift:65-84](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L65-L84)). All content fits without scrollbars, clipping, or overlap.
- **Card geometry & spacing:** The `Theme.Radius.lg` (10pt) Liquid Glass card, `1pt` `Theme.Colors.hairline` border and row dividers, `Theme.Space.lg` / `Theme.Space.md` row padding, and `Theme.Space.lg` vertical spacing between header, card, and action bar look balanced and clean.
- **Layout finding in frame `5c` (`+8.5s`):**
  - When Row 2's trailing pill changes from `"Grant Access"` (`5a`, `5b`) to `"Open Full Disk Access"` (`5c`), `ViewThatFits(in: .horizontal)` ([SetupView.swift:168-183](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L168-L183)) can no longer fit `rowTextMinWidth` (`280pt`) + `12pt` spacing + the wider pill inside the `448pt` inner row width, so it switches to the `VStack` fallback and wraps `"Open Full Disk Access"` below the description.
  - **Polish issue 1 (misaligned wrap indent):** In the `VStack` fallback ([SetupView.swift:176-182](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L176-L182)), the wrapped `"Open Full Disk Access"` pill sits flush-left directly beneath the `28×28` `(2)` `StepBadge`, rather than indented (`40pt`: `28pt` badge + `12pt` `Theme.Space.md` gap) to align with the `"Full Disk Access"` title and description column.
  - **Polish issue 2 (duplicate CTA proximity):** Both the open row's pill and the full-width primary button immediately below the card display the exact same label (`"Grant Access"` in `5a`/`5b`, `"Open Full Disk Access"` in `5c`). When wrapped onto the left edge inside Row 2 in `5c`, it sits visually right above the full-width primary button with identical text and fill color.

## 3. Copy & Language Audit

- **Language & mode:** **English**, **Standard mode** (no `AGENT` badge shown beneath the header).
- **Key verification** (note: setup copy keys reside in [copy-onboarding.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json) and [copy.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json), rather than `copy-main.json`):
  - Header: `"Welcome to Agent Duck"` (`setup.header.title`) / `"Agent Duck turns Chrome extensions into Safari ones."` (`setup.header.subtitle`) — exact match.
  - Step 1 (`.engine`): `"Ready to Convert"` (`setup.step.engine.title`) / `"Checks the built-in conversion engine, Safari host template, and signing tool."` (`setup.step.engine.desc`) / `"Ready"` (`setup.row.ready`) — exact match.
  - Step 2 (`.diskAccess`): `"Full Disk Access"` (`setup.step.disk.title`) / `"Allows Agent Duck to scan installed extensions and bring their settings over."` (`setup.step.disk.desc`) / `"Grant Access"` in `5a`/`5b` (`setup.action.disk.allow`) and `"Open Full Disk Access"` in `5c` (`setup.action.disk.open`) — exact match.
  - Step 3 (`.storeButton`): `"Safari Extension"` (`setup.step.store.title`) / `"Enables the 'Add to Safari' button on Chrome Web Store pages."` (`setup.step.store.desc`) / `"Optional"` (`setup.row.optional`) — exact match.
  - Step 4 (`.signing`): `"Paid Signing"` (`setup.step.signing.title`) / `"Optional — ad-hoc extensions are turned off by Safari when it quits. Paid signing keeps them enabled using Xcode, an Apple ID, and a certificate (set up once)."` (`setup.step.signing.desc`) / `"Ready"` (`setup.row.ready`) — exact match.
  - Secondary CTA: `"Later"` (`setup.action.skip`) — exact match.
- **Integrity:** Zero raw keys, zero placeholders, zero missing strings, zero truncation.

## 4. Contrast, Color & Typography Audit

All visible elements resolve cleanly to the Dark Mode token palette in [Theme.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift) and [Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift):

- **Canvas & surface:** `AmbientBackground` (`#1A1A1C` canvas with soft teal/green radial glows) frames the Liquid Glass checklist card cleanly.
- **Typography:** Clear hierarchy from `displayLG()` (`"Welcome to Agent Duck"`, `30pt` semibold `#F5F5F7`) down to `bodyStrong()` / `body()` (`14pt` step titles and subtitle) and `caption()` (`12pt` step descriptions in `#A0A0A8` `mute`).
- **Open-row contrast:** Row 2 uses the `6%` `Theme.Colors.primary` teal tint with `Theme.Colors.primaryText` (`#3FCBBD`) for the title and `Theme.Colors.primary` (`#21AF9F`) + `12%` fill for the `StepBadge` — crisp and legible.
- **Status & tag pills:** `StatusPill` (`Ready`) uses `accentGreen` / `accentGreenText` (`#30D158`) on a 15% tint capsule, distinct from brand teal; `TagPill` (`Optional`) uses `accentYellowText` (`#FFC53D`) on a 12% tint capsule; primary CTA uses dark `#0A1A1E` (`onPrimary`) on `#21AF9F` (`primary`). Contrast is strong across all controls.

## 5. State & Expected-Step Check

- **`preparing` spinner:** Not visible in any frame; initial readiness and toolchain checks had already completed before `+2.0s` (`5a`).
- **Passed steps:** Steps 1 (`Ready to Convert`) and 4 (`Paid Signing`) both display green checkmarks and `Ready` pills.
- **Discrepancy vs. prompt expectation on `.engine`:**
  - The brief expected `.engine` to be the first step needing action on a fresh support folder (*"fresh support folder means no engine installed"*).
  - **Observed in all 3 frames:** Step 1 (`Ready to Convert`) is already **Ready** (green checkmark + `Ready` pill), and Step 4 (`Paid Signing`) is also **Ready** (since Xcode and a signing team/certificate exist on this Mac). Consequently, **Step 2 (`Full Disk Access`)** is the first step needing action and opens by default. (Note: `SetupView` checks `ConvertReadiness.shared.snapshot()` for the built-in conversion engine, Safari host template, and `/usr/bin/codesign`, which all reported ready on this build.)

## 6. Frame-to-Frame Differences (`+2.0s` → `+4.5s` → `+8.5s`)

| Transition | Observed Change |
|---|---|
| `5a` (`+2.0s`) → `5b` (`+4.5s`) | **No visible UI change.** Step 2 (`Full Disk Access`) remains open with `"Grant Access"` inline on the trailing side of Row 2 and `"Grant Access"` as the bottom primary button. |
| `5b` (`+4.5s`) → `5c` (`+8.5s`) | **Step 2 action transitioned from `"Grant Access"` (`blockedBrowsers == nil`) to `"Open Full Disk Access"` (`blockedBrowsers != nil`).** Row 2's `ViewThatFits` switched from horizontal (`HStack`) to vertical (`VStack`), wrapping `"Open Full Disk Access"` below the description (aligned flush-left under the `2` badge) and increasing Row 2's height slightly; the bottom primary button also updated to `"Open Full Disk Access"`. |
