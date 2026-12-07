# Origin/health label audit — 2026-12-07 (post-3.0.11-beta bugfix)

Trigger: user report after 3.0.11-beta — the two App Store records (2FAS, Inline)
showed Safari's "Bản gốc" compass mark in the main list and the "Bản gốc" pill in
Settings, on rows whose origin pill already says "Tải từ App Store", and only on
those rows of a mixed section (ragged right edge). Root cause: a MAS receipt makes
`ExtensionResigner.health` read `.native` ("not built by this app"), and the UI
rendered that health as the "Bản gốc" label — a different axis (origin) than the
row's classification.

## Bug class

Any UI that labels a row from `health` (or from a health-timing-dependent state)
instead of from `origin` can contradict the row's own origin pill whenever the two
axes disagree — which they do exactly for App Store apps (origin `.appStore`,
health `.native`).

## Fix in `63425b6` + this audit's follow-ups

1. `UserModeView.row`: removed the `isForeign → safari mark` branch; foreign rows
   keep the reserved 16pt slot empty unless they have a real problem.
2. `ExtensionOrigin.showsHealthMark`: foreign origins show a mark only for real
   problems — `health != .ok && health != .native`. This aligns the Settings row
   pill with the main list. `isForeign` removed (was only used by the deleted
   branch); test `testNativeHealthOnForeignAppShowsNoMark` pins the rule.
3. Dossier (`ExtensionDetailSheet`) header: health pill now gated by the same
   `showsHealthMark(origin:health:)` rule, and an `OriginLabel` was added so the
   dossier classifies like the row. The "can't re-sign" note now picks copy by
   origin: new key `settings.extensions.row.resign_foreign` for App Store rows
   (the old `resign_native` copy says "Safari's own extension", wrong for store
   apps).
4. Settings row menu: resign availability now decided by
   `ExtensionOrigin.signedByThisApp(origin:)` instead of `state == .native` —
   previously an App Store record whose health had not been sampled yet (state
   `.ok`) got an enabled "Ký lại" that would fail on the MAS receipt.

## Verified safe (same axes checked, no change needed)

- `ExtensionHealthMonitor.isIssue` already excludes `.native` — menu-bar badge,
  status line, health banner and "needs attention" filters never count foreign
  apps as problems.
- `BulkActions.resignTargets` excludes every non-converted app from bulk re-sign;
  `fixPlan` reads monitor issues only.
- `ExtensionListFilter` classifies records by installed origin; `onlyProblems`
  reads monitor issues only.
- Both mixed lists (UserModeView, SettingsView) share one trailing-cluster shape:
  record `[OriginLabel][pill?][menu 28pt]` vs native `[OriginLabel][placeholder
  28pt]` in Settings, `[OriginLabel][16pt slot]` vs `[OriginLabel][16pt slot]` in
  the main list — pinned by `ListRowLayoutTests` (slot = 28pt click target).
- Copy tables regenerated (`gen-copy.py`), 554 keys, parity + literals green.

## Invariant to keep

Rows are classified by `origin`; `health` only decides whether a *problem* mark
shows. `showsHealthMark(origin:health:)` is the single gate for both lists and the
dossier — new row UI must go through it.

Tests: app 994 / 0 fail (`scripts/test.sh` all green, engine included).
