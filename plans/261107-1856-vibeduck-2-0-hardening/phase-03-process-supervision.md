---
phase: 03
title: Process supervision, CLI lease, async probes
priority: P0
status: pending
effort: 1.5d
---

# Phase 03: Process supervision, CLI lease, async probes

## Context
- H4: an output race drops the `Installed →` and `✗` lines.
- H5: cancel and quit kill only node, and Cancel can kill a background rebuild.
- H7: Convert blocks the main thread.
- L1: pipe helpers can deadlock.
- L2: `zsh -lc` runs with no timeout.
- L4: the log churns.
- The deferred engine update is drained only after user runs (the drain half of M6).

There are 14 `Process()` call sites across `CLIRunner`, `CLIUpdater`, `SigningAccount`, `ExtensionResigner`, `ExtensionInfo`, `ExtensionIdentity`, `CompatibilityCheck`, `MigrationArchive`, `LegacyMigration`, `SafariExtensionReinstaller` and `ExtensionSettingsTransfer`.

## Requirements
1. **`ProcessSupervisor`** (`Sources/Core/ProcessSupervisor.swift`): one API for every child process.
   - **Interface:** `run(_ exe: URL, args: [String], env: [String:String]?, cwd: URL?, timeout: TimeInterval?, onLine: ((Stream, String) -> Void)?) async throws -> ProcessResult` (exit code, stdout, stderr).
   - **Process group:** launch with `posix_spawn` and `POSIX_SPAWN_SETPGROUP`, so the child gets its own process group.
   - **Draining:** drain stdout and stderr concurrently on one private serial queue, reading until EOF.
   - **Completion:** complete only after both EOF and exit have happened (a DispatchGroup). Allow a 2 s grace for EOF after exit, for grandchildren that keep the pipe open.
   - **Cancellation:** a cancel token sends `kill(-pgid, SIGTERM)`, then SIGKILL after 5 s. Task cancellation does the same.
   - **Quit:** a registry of live groups, so `applicationWillTerminate` can SIGTERM all of them and wait up to 2 s.
2. **Migrate every `Process()` call site** to the supervisor. `whichViaShell` gets a 5 s timeout. `ExtensionResigner.run` no longer reads stdout to EOF before stderr.
3. **`CLILease`** (an actor, `Sources/Core/CLILease.swift`). It is the single owner of the engine slot.
   - Callers: user runs, auto-update rebuilds, `runOnce` queries and engine swaps (phase 04).
   - `acquire(owner:) async -> LeaseToken`; `release(token)`.
   - `cancel(token)` cancels only the run that owns that token.
   - It replaces the `runner.isRunning` polling and the scattered `isBusy` checks for the engine slot.
   - On release, any pending engine update is applied (`updatePendingAfterRun`).
4. **`ToolchainProbe`** (`Sources/Core/ToolchainProbe.swift`, async):
   - It runs `xcodeStatus` and `SigningAccount.availableTeams` (with the `defaults` and keychain reads) off the main actor.
   - Results are cached and invalidated on `NSApplication.didBecomeActiveNotification`.
   - When the user clicks Convert, a short "Checking Xcode…" state shows, using the existing finding copy or a new key.
   - Remove the synchronous calls at `ConverterViewModel.swift:320,333,339,524,532`.
5. **Log batching:** `appendLog` buffers lines and publishes every 100 ms. It uses a fixed-capacity ring buffer (5,000 lines) instead of `removeFirst`.

## Files
- Create: `Sources/Core/ProcessSupervisor.swift`, `Sources/Core/CLILease.swift`, `Sources/Core/ToolchainProbe.swift`, `Tests/ProcessSupervisorTests.swift`, `Tests/Fixtures/fake-cli/*.sh`.
- Modify: `Sources/CLIRunner.swift`, `Sources/ConverterViewModel.swift`, `Sources/ExtensionUpdater.swift`, `Sources/SigningAccount.swift`, `Sources/Features/Resign/ExtensionResigner.swift`, `Sources/CLIUpdater.swift` (tar extraction), `Sources/ExtensionInfo.swift`, `Sources/Features/Shared/ExtensionIdentity.swift`, `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift`, `Sources/Features/Migration/{MigrationArchive,LegacyMigration}.swift`, `Sources/Features/StoreButton/SafariExtensionReinstaller.swift`, `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift`, `Sources/App.swift` (quit hook), `Sources/Features/Advanced/AdvancedSettingsPage.swift` (busy state from the lease).

## Tests (fake CLI scripts)
- A script prints 10,000 lines and exits at once: all lines arrive, and the last line is `Installed → /tmp/x`.
- A script traps SIGTERM and spawns `sleep 600`: after cancel, no process from its group remains (check with `pgrep -g`).
- 64 KB of stderr written before stdout does not deadlock.
- Cancelling a user run leaves a concurrent rebuild token untouched. Test the lease with two owners.
- A timeout fires and kills the process.

## Validation
- On the Dev build, clicking Convert causes no beachball. Check with a sampled main-thread hang or by hand.
- The store-page poll stays reachable during the check.
- Cancel during the xcodebuild step: `pgrep xcodebuild` is empty within 6 s.
- Quitting during a conversion leaves no `node` or `xcodebuild` processes.

## Risks and rollback
- `posix_spawn` with pipes is more code than `Process`. Keep it in this one file with tests.
- If viaduct needs a TTY or a particular signal behaviour, compare with a real conversion before migrating the other call sites. Migrate `CLIRunner` first and verify it, then the rest.
- Rollback: revert the commit. The supervisor is additive, and the call-site migration can be reverted file by file.
