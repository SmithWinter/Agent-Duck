---
phase: 09
title: Refactor splits, broader tests, strict concurrency
priority: P2
status: complete
effort: 1.5d
---

# Phase 09: Refactor splits, broader tests, strict concurrency

## Context
The review's architecture items 4, 7 and 8, the test seams, L5 and L9. This runs last, so the earlier fixes are already covered by tests when the large files are split.

## Requirements
1. **Write the tests before the splits.** Make the listed `private` pure functions `internal`, then test them:
   - `SigningAccount.teams(inTeamDump:)`, `merge`, `pick`, `account(profileSpan:)`
   - `CLIUpdater.semverLess` and `verifyIntegrity`
   - `ConverterViewModel.errorReason` and `xcodeMessage`
   - `ConvertPhase.detect`
   - `CompatibilityCheck.refusal(inLog:)`
   - `ConvertOptions.conversionArgs` (version gating)
   - `CertificateExpiryMonitor.status`
   - `BrowserExtensionScanner.versionKey` and `isEnabled`
2. **Settings-transfer tests:**
   - `jsLiteral` and `jsString` as a property test: the output, evaluated in JavaScriptCore, gives back the same JSON.
   - `stripJSONComments`, `directivePrologueEnd`, `insertingSeedTag`.
   - `hookSeed` on fixture extensions: MV2 scripts, MV2 page, MV3 classic, MV3 module, MV3 with importScripts.
3. **Parser tests:**
   - `LevelDBReader.entries` on captured fixture stores: log only, table only, and a copy made mid-compaction.
   - `Snappy.decompress` in a fuzz loop of 10k random inputs; it must throw and never trap.
4. **Split `ConverterViewModel`** (about 900 lines) into:
   - `ConversionPipeline`: a state machine that emits events, with no SwiftUI.
   - `ToolchainProbe` (from phase 03).
   - `SigningService` (async, cached).
   - A thin `@MainActor` view model.

   Behaviour does not change, and the tests from steps 1 and 3 stay green.
5. **Split `ExtensionSettingsTransfer`** (about 900 lines) into `StoreSnapshotReader`, `SeedScriptBuilder` (pure), `BackgroundHookPatcher` (pure on bytes) and `Stager` (file system, using `SafeUnzip` from phase 02).
6. **Strict concurrency.** Set `SWIFT_STRICT_CONCURRENCY: targeted` in `project.yml` and fix every warning, so the build stays at zero warnings. `complete` is attempted and recorded in the ledger as either done or deferred, with the count of what remains.
7. **Re-sign with a different team (L5):** check whether the CLI embeds `embedded.provisionprofile` or team-prefixed app groups. If it does, strip or regenerate them in `ExtensionResigner`, and add a test that uses a fixture .app. If it doesn't, record this as a non-issue.
8. **Finding ledger.** Create `reports/finding-ledger.md` in this plan folder. It has one row for each ID from the two source reports, with its status (fixed in phase N, or accepted with a reason) and the commit.
9. **CHANGELOG.md and CHANGELOG.vi.md** 2.0.0 entries list the fixes that users will notice:
   - conversions finishing reliably
   - safer history
   - store install confirmation
   - ⌘Q quits
   - Open Safari Settings
   - the pinned engine
   - accessibility

## Files
`Sources/ConverterViewModel.swift` and the new `Sources/Conversion/*`, `Sources/Features/KeepSettings/*`, `Sources/Features/Resign/ExtensionResigner.swift`, `Tests/**`, `Tests/Fixtures/**`, `project.yml`, `CHANGELOG*.md`.

## Validation
- `xcodebuild test` passes, and the build has zero warnings with targeted strict concurrency.
- One real conversion, one batch, one store install and one rebuild work end to end on the Dev build.
- The ledger has no open rows.

## Risks and rollback
- The splits are large. Do one split per commit, with the full test run and a Dev build conversion after each.
- Rollback: revert the split commit. The tests are kept.
