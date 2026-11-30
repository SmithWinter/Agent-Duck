# Review pass 2 — 2026-11-30 (post origin-classification + animation commits)

Scope: commits `f42a9a8` (four-way origin classification), `f64d47c` (list/badge/hover
animation), `ebdc716` (report), plus a repo-wide sweep for clean-room, force-unwraps,
TODOs and cache correctness. Read-only; no code changed.

Status: DONE
Summary: All gates green; the two feature commits hold up under re-read. No new
critical or medium findings. Two pre-existing low notes confirmed unchanged.
Concerns/Blockers: none.

## Gates

| Gate | Result |
|---|---|
| `bash scripts/test.sh` | TEST SUCCEEDED, 876 tests 0 failures, all six script gates green |
| `cd Engine && swift test` | all suites passed |
| `python3 -I scripts/gen-copy.py --check` | ok, 484 keys |
| `git status` | clean (report file committed as `ebdc716`) |

## Clean-room

- Zero `__viaduct*` identifiers in `Sources/` and `Engine/`.
- `viaduct` string occurrences are the app's own legacy bundle id / folder
  (`LegacyMigration.swift`, `SafariExtensionReinstaller.swift`, `LogRedactor`,
  `CompatibilityCheck`, `AdvancedConversionSettings`) and the engine's legacy
  `com.viaduct.` prefix — self-migration, not competitor references.
- `sparkle-private-key.txt` exists at repo root but is untracked (gitignored);
  not in history.

## Re-read of `f42a9a8` (origin classification)

- `ExtensionOrigin.classify` order is correct and total: own id (guarded against
  empty `ownBundleID`) → converted prefixes → MAS receipt → native. Empty bundle
  id falls back to `.converted`, matching `isNative`'s "never refuse an unnamed
  bundle" rule.
- `readHost` classifies once at scan time with `Bundle.main.bundleIdentifier`;
  rows never re-read the bundle on the main thread. `installedOrigin` stays cheap
  (Info.plist + receipt existence) and cached per path.
- Cache invalidation: `clearOriginCache()` is called from all three scan paths
  and from `ConverterViewModel` right after a conversion installs over a path —
  the stale-`.native` concern from the previous review is covered.
- `OriginFilter.apply` answers records to `.converted` only (`.all` passes); a
  record whose app was replaced keeps its row but its pill follows
  `installedOrigin` — documented in the code, tested in
  `ExtensionListFilterTests.testOriginFilterNarrowsNativeHostsByGroup`.
- Sort `($0.origin.sortRank, $1.date) < ($1.origin.sortRank, $0.date)` — group
  asc, recency desc within group; tuple comparison is valid Swift, compiled and
  covered by build.
- New copy keys (`origin.own`, `origin.appstore`, `search.extensions.origin.all`)
  exist in all four `Copy*.strings`; `gen-copy --check` confirms.

## Re-read of `f64d47c` (animation)

- Row transitions on both lists use the same pattern as the pre-existing
  `extensionRow` transition; Reduce Motion degrades to `.opacity`. Reorder
  animation works via `.animation(value: ids)` on the `ForEach`s.
- `contentTransition(.numericText())` on the three count badges is RM-safe
  (crossfade) and degrades to instant swap at worst.
- Hover: row background and the drop placeholder now go through
  `Theme.Motion.pick(..., reduced: nil)` — F2 from the UI/UX report is fixed;
  `ExtensionIcon` and `RecentConversions` got the `accessibilityReduceMotion`
  environment they needed (build proves it).
- No new un-gated motion: the remaining raw animations re-checked
  (`SettingsView:843` pill fade, `isTargeted` fade, `RouteRun` visibility fade)
  are opacity-only, which is the accepted Reduce Motion fallback.

## Repo-wide sweep

- No TODO/FIXME/HACK left in `Sources/`.
- `try!` occurrences are all static regex literals (`BackgroundHookPatcher`,
  `LogRedactor`) — compile-time safe by construction. `fatalError("init(coder:)")`
  is the standard SwiftUI representable boilerplate. No new force unwraps in the
  two feature commits.

## Notes (no action)

- `installedOrigin` caches forever until a scan/install clears it: if the user
  manually replaces an app in Finder, the pill updates on the next refresh scan.
  Acceptable — the refresh button and monitor scans are the app's own invalidation
  points.
- Sound cues (`SoundPlayer`) are intentionally not tied to Reduce Motion; they are
  a separate accessibility axis.

## Verdict

Ship-shape. Nothing blocks a release build from this state.
