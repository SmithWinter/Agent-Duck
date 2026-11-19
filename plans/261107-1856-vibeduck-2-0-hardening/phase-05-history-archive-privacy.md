---
phase: 05
title: History store, archive slots, settings privacy
priority: P1
status: pending
effort: 1d
---

# Phase 05: History store, archive slots, settings privacy

## Context
- M1: two extensions with the same name share a record and an archive slot.
- M7: history lives in UserDefaults with up to 200 embedded PNGs.
- M3: chrome.storage seeds are archived and exported in plaintext, are never cleaned up, and have no size cap.
- M6: the rebuild path drops the advanced settings, `--background-launch` and the reported install path.
- M5 (remainder): records are deduplicated by appName.

## Requirements
1. **Back up first.** On the first 2.0 launch, before any migration:
   - Copy the UserDefaults history blob to `Application Support/Vibeduck/backup/history-<date>.plist`.
   - Copy the `sources/` listing to `sources-<date>.txt`.
   - Keep the old defaults key until the next minor release.
2. **`HistoryStore`:**
   - Write a JSON file `Vibeduck/history.json`, `{schemaVersion: 1, records: [...]}`, atomically.
   - Store icons as `Vibeduck/icons/<uuid>.png`.
   - Do a one-time migration from UserDefaults, verify it by reading the file back, and keep the defaults copy (see 1).
   - Surface encode and write failures in the log instead of swallowing them.
3. **Record identity:** the dedupe key is `storeId ?? chromeId ?? SafeName(appName)`. It is no longer appName alone.
4. **Archive slots keyed by UUID:**
   - The layout is `sources/<record-uuid>/<SafeName>.<ext>`.
   - Migrate existing slots at launch by moving each file and updating the record.
   - A slot that can't be moved stays where it is and is still recognized as archive-owned.
5. **Settings snapshot privacy:**
   - Archive the unseeded input: record the path from before seeding.
   - Delete `Caches/Vibeduck/seeded/<name>` after every run, whether it succeeded or failed.
   - Cap the snapshot at 5 MB. Above that, skip carry-over and show "Settings were too large to carry over" in the delivered card and in the log.
   - Migration export never contains seeded data.
6. **One shared `ConversionRequest` builder** for user conversions and auto-update rebuilds. Rebuilds include the advanced settings and `--background-launch`, but not settings carry-over (open question Q3). `markUpdated` stores the CLI-reported install path.
7. **Migration export/import:** add a `formatVersion` field. Import accepts the old and new formats.

## Files
- Create: `Sources/Core/HistoryStore.swift`, `Sources/Core/ConversionRequest.swift`, `Tests/HistoryStoreTests.swift`, `Tests/ArchiveSlotMigrationTests.swift`.
- Modify: `Sources/ConversionHistory.swift` (becomes a façade over HistoryStore, or is replaced by it), `Sources/ExtensionUpdater.swift`, `Sources/ConverterViewModel.swift`, `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift` (staging cleanup, cap), `Sources/Features/Migration/MigrationArchive.swift`, the copy JSON (the too-large notice).

## Tests
- A UserDefaults → JSON round trip keeps every field and icon.
- Two records named "Dark Reader" with different chromeIds stay separate.
- Slot migration moves files, and a failed move keeps the record valid.
- The seeded folder is gone after both a successful run and a failed run.
- A 6 MB snapshot is skipped and the notice is shown.
- Rebuild arguments include the advanced settings.

## Validation
- Copy a real 1.6.3 profile's defaults into the Dev build's domain, launch it, and check that history, icons, reconvert and auto-update eligibility match the original.

## Risks and rollback
- A data migration can only be rolled back from the backup. Restoring the plist and the old build brings back the 1.6.3 state, as long as the old defaults key is kept, which it is.
- Rollback: revert the commit. The defaults key is still present.
