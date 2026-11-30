# R-05 Minimum Xcode Version Check Implementation

## Changes

### Core
- **Sources/CLIRunner.swift**:
  - Added `xcodeVersion() -> (Int, Int)?` using existing `runCapturing` seam
  - Added pure `parseXcodeVersion(_:)` for testability (handles "Xcode 16.2", "Xcode 26.0 beta 1", etc.)
  - Added `minimumXcodeVersion = (16, 0)` constant with justification in comment
  - Added `XcodeStatus.tooOld(version: String, minimum: String)` case
  - Updated `xcodeStatus()` to check version after `xcodeReady()`, checking major/minor independently

### UI
- **Sources/ConverterViewModel+Xcode.swift**: Added `.tooOld` case to `xcodeMessage(for:)` with localized string "Xcode %@ is too old; Agent Duck needs Xcode %@ or newer."
- **Sources/Features/Main/MainCards.swift**: Added `.tooOld` case to `xcodeHeadlineKey` returning "main.xcode.too_old.title" copy key
- **Sources/Features/Setup/SetupView.swift**: Added `.tooOld` case to `actionTitle` and `performAction` (routes to Xcode install/update same as `installIncomplete`)
- **Sources/UserModeView.swift**: Added `.tooOld` case to `xcodeGateActions` switch

### Localization
- **Resources/Localization/copy/copy-main.json**: Added `main.xcode.too_old.title` key with agent/standard variants in en/vi
- **Resources/Localization/vi.lproj/Localizable.strings**: Added Vietnamese translation for tooOld message
- **Resources/Localization/*/Copy*.strings**: Regenerated from copy JSON via `gen-copy.py`

### Tests
- **Tests/LegacyCLIRunnerTests.swift**:
  - Added version parsing tests (normal, beta, RC, empty, whitespace, no prefix, wrong prefix, single number, too many parts, garbage)
  - Added minimum version constant test
- **Tests/XcodeGateMessageTests.swift**:
  - Added `testTooOldMessageNamesBothVersions` and `testTooOldMessageMentionsAgentDuck`
  - Updated `testEveryBlockedStateHasItsOwnNonEmptyGuidance` to include `.tooOld`

## Chosen Minimum: Xcode 16.0

Rationale: Xcode 16 is the conservative floor because it ships `safari-web-extension-packager` and supports the modern extension build pipeline the app requires. The app's macOS 13.5 deployment target is separate; the packager requirement is what matters here.

## Test Results
- ✅ `bash scripts/test.sh` — all green (865 tests, copy tables match, localization literals ok)
- ✅ `python3 -I scripts/gen-copy.py --check` — ok
- ✅ `cd Engine && swift test` — 310 tests pass (3 skipped)

Status: DONE
Summary: Implemented R-05 minimum Xcode version check with Xcode 16.0 as the floor, added tooOld case throughout the codebase, UI, localization, and tests. All tests pass.
Concerns/Blockers: None
