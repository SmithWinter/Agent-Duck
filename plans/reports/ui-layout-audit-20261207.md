# UI/UX layout audit — 2026-12-07 (after the Settings extensions fix)

Trigger: user screenshot of Settings → Extensions showing record rows with pills
stacked under the name while native/own rows kept theirs on the right — a mixed,
"broken-looking" list. Request: re-audit the layout app-wide for the same class.

## Method

Scouted every fixed-width / layout-flipping construct in `Sources/`:

- `minWidth:`/`idealWidth:` on text columns: `SettingsView`, `SetupView`,
  `ChromeImportView`, `HealthBanner` (+ main window 360 pt columns).
- `ViewThatFits(in: .horizontal)`: 8 sites.
- Fixed column caps (`frame(maxWidth: NNN)`) and window/panel sizes
  (`NSWindow(contentRect:)`, `minSize`, `defaultSize`, sheet `frame(width:)`).

## Findings

### Fixed in `2bfa184` (Settings extensions list)

- Content column was capped at 560 pt while a record row (icon 28 + name column
  `minWidth/idealWidth` 280 + origin pill + health pill + 28 pt menu slot) needs
  ~600 pt, so `ViewThatFits` in `extensionRow` flipped record rows to the stacked
  variant at typical window widths while `nativeRow` (no `ViewThatFits`) stayed on
  one line → ragged, inconsistent list.
- Fix: both row kinds now always use the single-line HStack (name truncates, pills
  right-aligned via `maxWidth: .infinity`, same as the main window's rows); content
  column 560 → 640 pt; window default 720 → 820 pt, min 680 → 720 pt.

### Reviewed, OK by design (no change)

- `SettingsRow` (14 uses), `HealthBanner`, `SetupView.row`, `ChromeImportView.row`:
  `ViewThatFits` with a deliberate stacked fallback — controls move under the text
  when narrow. Consistent because every row kind in those lists flips the same way.
- `OriginFilterBar`, `ExtensionDetailSheet.actionButtons`,
  `ConversionQueueView.footer`, `UserModeView.summary`: intentional wrap/menu
  fallbacks for narrow containers.
- Main window: min 800 × 600; columns 360 (flexible) + 360 (fixed) + spacing/padding
  = 768 pt ≤ 800 — fits; rows use Spacer + fixed 16/28 pt slots, so they never
  overflow. Default 880 × 600.
- Fixed-width sheets/panels (detail 520, feedback 480, cert dialog 460, store
  prompt 460/380, queue panel 420, undo 360, import 520, update log 600) all host
  flexible text that truncates — no clipped controls at their widths.

## Rule of thumb recorded

A list must not mix row kinds that flip layout at different width thresholds —
either every row kind wraps (with the same trigger width) or none does (name
truncates, pills pinned right via Spacer/`maxWidth: .infinity`). Fixed
`minWidth` on the text column is the usual culprit: it forces the wide variant's
ideal width up and makes `ViewThatFits` pick the stacked one.
