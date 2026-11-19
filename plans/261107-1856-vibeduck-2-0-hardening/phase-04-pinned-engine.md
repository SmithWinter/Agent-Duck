---
phase: 04
title: Pinned engine
priority: P1
status: pending
effort: 0.5d
---

# Phase 04: Pinned engine

## Context
H6: the engine is npm "latest", installed at every launch, with integrity taken from the same registry document, and a non-atomic swap. L3: `semverLess` ignores prerelease tags. User decision: pin the version.

## Requirements
1. **The pin is compiled in.** `Sources/Core/EnginePin.swift` holds `static let version = "x.y.z"` and `static let integrity = "sha512-…"` (npm SRI). This is the only source of the engine version. For the value to use, see open question Q2 in `plan.md`.
2. **`scripts/pin-engine.sh <version>`** reads the tarball's `dist.integrity` from the npm registry, downloads the tarball, checks the integrity locally, and rewrites `EnginePin.swift`. It prints the diff. It never runs at build or launch time.
3. **CLIUpdater installs only the pin.**
   - Remove `latestVersion()` and the dist-tags logic.
   - Download the pinned version's tarball and verify its sha512 against `EnginePin.integrity`, not against the registry.
   - At launch, install when the installed version differs from the pin, whether that means upgrading or downgrading.
4. **The swap is atomic and can roll back.**
   - Stage into a unique temp directory under `Vibeduck/` (on the same volume).
   - Rename `cli` → `cli.previous`, then `staging` → `cli`.
   - Run a smoke check: `node <cli> --version` must equal the pin. If it doesn't, restore `cli.previous`.
   - Keep `cli.previous` as the last known good copy.
   - The swap runs only while holding the `CLILease` (phase 03).
5. **UI:**
   - The Advanced engine row shows "Engine x.y.z (pinned)".
   - "Update Now" becomes "Repair Engine", which reinstalls the pin.
   - Remove the engine auto-update toggle and copy if they exist.
   - Update the copy JSON and run `gen-copy.py`.
6. **Housekeeping:** move the `--background-launch` version gate into `CLIRunner.Feature` (L3). `semverLess` handles prerelease (`1.2.0-beta < 1.2.0`).
7. **README** (EN and VI sections): replace "the engine updates itself from npm" with "the engine version is pinned and updates come with app updates".

## Files
- Create: `Sources/Core/EnginePin.swift`, `scripts/pin-engine.sh`, `Tests/EngineInstallTests.swift`.
- Modify: `Sources/CLIUpdater.swift`, `Sources/CLIRunner.swift`, `Sources/ConverterViewModel.swift` (launch install path), `Sources/Features/Advanced/AdvancedSettingsPage.swift`, the copy JSON, `README.md`.

## Tests
- An integrity mismatch throws, and the current `cli` is untouched.
- A failed smoke check restores `cli.previous`.
- The installed version equals the pin, so no network call is made. Inject the downloader.
- `semverLess` prerelease ordering.

## Validation
- With the network off and the pin already installed, the app launches with no errors.
- Changing `version.txt` to another version, then relaunching, reinstalls the pin.

## Risks and rollback
- If the pinned version is unpublished from npm, a fresh install fails. Mitigation: the error message names the pinned version, and Repair retries.
- Rollback: revert the commit. The `cli` on users' machines stays usable.
