# UI/UX + animation review — post-3.0.10-beta (2026-12-07)

Scope: the extension-list rows around the `3a0f5af` alignment fix, the shared
origin/health presentation (`OriginLabel`, `ExtensionOrigin`, `ExtensionHealthCopy`),
and the motion system (`Theme.Motion`, `Sources/Features/Animation/Motion.swift`)
across `UserModeView` and `SettingsView`. Read-only review; the only edit is a
comment correction in `UserModeView.row` (no behavior change). Suite re-run after
the edit: see TESTS.

## Findings

### F1 — Settings list has the same pill misalignment the main list just got fixed (open)
`SettingsView` mixes record rows and native rows inside one origin section
(`sectionBlock`, SettingsView.swift:697-720). Record rows compose
`[identity: icon, name, OriginLabel][trailing: status pill?, ellipsis menu]`
(`extensionRow`/`extensionIdentity`/`extensionTrailing`, :855-940) — the pill
sits at the identity's right edge, i.e. `rowRight − trailingWidth`. Native rows
compose `[text fills][OriginLabel]` (`nativeRow`, :779-801) — the pill sits at
`rowRight`. In a mixed section (e.g. "Tải từ App Store (5)": 2 records + 3 native
hosts) the native pills therefore sit one trailing-cluster width (~pill + menu)
to the right of the record pills — the same "lệch hàng" the user reported for the
main view, still present in Settings.

Recommended fix (proposal P1 below): move `OriginLabel` into the trailing cluster
for both row kinds (`trailing = [OriginLabel][status pill?][menu]`) and give
native rows an invisible ellipsis placeholder. Healthy rows then align exactly;
only rows with a problem (status pill shown) shift left, which reads as a signal.

### F2 — Status mark swaps instantly in the main list (cosmetic)
`UserModeView.row` (:1308-1332) swaps the 16pt status icon with no transition when
health or origin changes (e.g. a converted extension is replaced by the App Store
build → check becomes Safari mark). `OriginLabel` already crossfades
(`.contentTransition(.opacity)` + micro animation on `origin`), the mark does not.

### F3 — Origin pill width snaps on origin change (cosmetic)
`OriginLabel.chip` is `.fixedSize()`, so when the origin text changes
("Đã chuyển đổi" → "Tải từ App Store") the capsule width jumps while the text
crossfades. Same cross-fade/snap split as F2.

### F4 — New "Bản gốc" mark appears with no entrance (cosmetic)
The Safari mark added for healthy foreign rows in `3a0f5af` pops in with the row.
A one-shot micro entrance (respecting Reduce Motion) would match the rest of the
list's choreography.

### Verified OK
- Reduce Motion is honored across the motion helpers (`Pulse`, `Squash`, `Shake`,
  `StampIn`, `Drift` in Motion.swift) and via `Theme.Motion.pick(_:reduceMotion:)`
  at every call site checked; row entrances, section collapse, drop squash,
  confetti, summary-chip counts (`.contentTransition(.numericText)`) all have
  fallbacks.
- Main-list alignment fix from `3a0f5af` is coherent: record and native rows both
  end `[OriginLabel][16pt slot]`, so pills right-align across row kinds.
- `showsHealthMark` semantics unchanged (foreign healthy = no green check);
  `isForeign` pinned by `testForeignOriginsAreExactlyAppStoreAndNative`.
- No hardcoded colors/fonts/spacings introduced; everything goes through
  `Theme.Colors`/`Theme.Font`/`Theme.Space`.

## Proposals

Animation/motion:
- **P2.** Animate the status-mark swap with `.contentTransition(.symbolEffect(.replace))`
  (macOS 14+, already used in `SettingsView`/`ConversionQueueView`), gated so
  Reduce Motion keeps a plain opacity swap. Fixes F2.
- **P3.** Animate the origin capsule's width on origin change: add
  `.animation(Theme.Motion.pick(.micro, reduceMotion:), value: text)` inside
  `OriginLabel.chip` so the crossfade also eases the width instead of snapping. Fixes F3.
- **P4.** One-shot entrance for the Safari mark on foreign rows: `StampIn`-style
  micro scale/fade on first appear, disabled under Reduce Motion. Fixes F4.
- **P5.** Cap a small per-index stagger on row entrances within a section
  (`.transition(rowTransition.delay(min(idx, 10) * 0.02))`) so a 5-row App Store
  section cascades in gently; Reduce Motion already reduces the transition to a fade.

UI/UX:
- **P1.** Fix the Settings misalignment as described in F1 (move `OriginLabel` to
  the shared trailing cluster; invisible ellipsis placeholder on native rows).
- **P6.** Make native rows tappable: today they are "informational only — no
  actions" (`nativeRow` comment). Tapping one could open System Settings →
  Extensions (`x-apple.systempreferences:com.apple.Extensions`) so the user can
  enable/disable that extension without leaving the app's context. Small,
  high-value for the App Store/native groups.
- **P7.** On wide windows, the origin filter is currently a menu-only
  `OriginFilterPicker`; a segmented chip row with per-origin counts (the counts
  already exist via `originSections`) would make the groups scannable at a glance.
  Keep the menu as the narrow-window fallback via `ViewThatFits`.

## TESTS
`bash scripts/test.sh` re-run after the comment-only edit: all green (see session
log); app suite count unchanged in behavior, 0 failures.
