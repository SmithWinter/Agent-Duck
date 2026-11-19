---
phase: 02
title: Untrusted input boundary
priority: P0
status: pending
effort: 0.75d
---

# Phase 02: Untrusted input boundary

## Context
The input points are the URL scheme (H3), migration import (M2), extension and app names used as paths (the CLI half of M1), the progress bridge leaking paths (M4), and zip archives with symlinks or bomb sizes (M9).

**Threat model:** web pages can open `vibeduck://` URLs but cannot read distributed notifications. Local processes already run as the user, so they are out of scope beyond not making things worse.

## Requirements
1. **`ChromeExtensionID`.** Add it to `Sources/Core/InputValidation.swift`: a value type that validates against `^[a-p]{32}$`. Use it in:
   - the URL handler (`App.swift:204-239`)
   - `downloadAndConvert` and `downloadCRX` (`ExtensionUpdater.swift:28,40`)
   - `removeByStoreId`
   - migration import

   An invalid id is ignored and logged.
2. **App names from outside** (the URL `name=`, the migration manifest, queue items) go through `SafeName.fileName` before they reach `--app-name` or any path.
3. **`vibeduck://remove`** always shows an in-app confirmation that names the extension found in history. With no match, it does nothing.
4. **`vibeduck://install` needs a token.**
   - `InstallProgressBridge` creates a random 128-bit token at launch and includes it in the state snapshot it sends to the appex.
   - The store-page script (in `Extension/`, the JS that builds the URL) appends `&token=…`.
   - When the token matches, the install runs headless as today. When it is missing or wrong, the app comes forward and asks "Install <name> from the Chrome Web Store?".
5. **Migration import** (`MigrationArchive.swift:126-131`): confine `entry.source` to the unpacked root (resolve symlinks, then a prefix check), validate the id, sanitize names, and reject the entry otherwise.
6. **The progress bridge sends no free text.** Replace `failureSummary` in the snapshot (`App.swift:268-271`) with a `failureCode` enum (`xcode`, `signing`, `network`, `incompatible`, `unknown`). The page shows a fixed message for each code. Details stay inside the app.
7. **Zip safety** (`ExtensionSettingsTransfer.swift:223-236` and any other `unzip` call):
   - Before extracting, read the listing (`zipinfo -1` or `unzip -Z`). Reject archives over 20,000 entries or 500 MB uncompressed.
   - After extracting, remove every symlink whose resolved target is outside the extraction root, and log each removal.
   - Put this in one helper, `SafeUnzip.extract(_:to:)`, and route all unzip call sites through it: `ExtensionInfo`, `ExtensionIdentity`, `CompatibilityCheck`, `MigrationArchive`, settings transfer.

## Files
- Create: `Sources/Core/InputValidation.swift`, `Sources/Core/SafeUnzip.swift`, `Tests/InputValidationTests.swift`, `Tests/SafeUnzipTests.swift`.
- Modify: `Sources/App.swift`, `Sources/ExtensionUpdater.swift`, `Sources/ConversionHistory.swift`, `Sources/Features/Migration/MigrationArchive.swift`, `Sources/InstallProgressBridge.swift`, `Extension/SafariWebExtensionHandler.swift`, the store-page JS under `Extension/`, `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift` (unzip only), `Sources/ExtensionInfo.swift`, `Sources/Features/Shared/ExtensionIdentity.swift`, `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift`.
- Copy: add keys for the two confirmation dialogs and the failure-code messages to the copy JSON, then run `gen-copy.py`.

## Tests
- Id validation: valid, uppercase, wrong length, path characters, and URL-encoded traversal.
- Fixture zips:
  - a symlink to `/etc/hosts` (it is removed)
  - an internal symlink (it is kept)
  - more than 20k entries (rejected)
  - a manifest whose source is `../../x` (rejected)
- URL parsing: a missing token goes to the confirm path, a matching token goes to the headless path. Test the pure decision function.

## Validation
- From Safari, open `vibeduck://install?id=<valid>` in a plain HTML file: the app asks first.
- The Add to Safari button on a real store page still installs without asking.
- `vibeduck://remove?id=…` from a page asks first.

## Risks and rollback
- Older store-page scripts (from an appex that hasn't been updated) send no token. They get a confirmation, not a failure, which is acceptable.
- Rollback: revert the commit. There is no data change.
