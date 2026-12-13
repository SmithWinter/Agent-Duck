# Registration confirmation — developer report

## WHAT CHANGED

**Engine: `Installer.register`** — [Install.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Install.swift:196)

- Launch Services (`lsregister -f <app>`) now runs before any `pluginkit -a`, because the daemon resolves an appex through the app's own Launch Services record; announcing the appex first queued an add it could not complete while every tool still exited 0.
- After the adds, each appex is read back with `pluginkit -mAvvv -i <CFBundleIdentifier>` and the installed copy counts as registered only when its own path appears among the `Path = ` lines. Comparison mirrors the app's `normalizedPath`: symlinks resolved, NFD canonical decomposition. The identifier is read with `plutil` through the existing `Verifier.bundleID(of:kind:)`, so no second plist parser was added.
- The read-back polls over a 15-second window (15 attempts, 1s apart) and re-runs the add once halfway through. When the window passes without proof the run throws `EngineError(code: .installFailed, message: "the app was copied but not registered", detail: "PlugInKit did not confirm the registration of <appex> within 15 seconds", phase: .installing)` — same contract code, no new code, no new flag.
- `install(...)` and `register(...)` keep their public signatures. The pacing lives in an internal `RegistrationWait` value that the public entry points pass as `.default`; an internal overload takes it injected, which is how the tests run the retry path with no wall clock.
- A tool that cannot spawn or exits non-zero keeps the existing mapping: `INSTALL_FAILED` with that tool's name and stderr tail. A non-zero read-back exit is reported the same way rather than treated as "not confirmed", so a broken tool is never reported as a missing registration.

**App: `ExtensionResigner.registerBlocking`** — [ExtensionResigner.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift:513)

- Same reorder: best-effort `lsregister -f`, then `pluginkit -a` per appex, then a read-back of each appex.
- The polling is extracted as `confirmRegistration(appexPath:attempts:delay:sleep:read:)` ([ExtensionResigner.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift:486)), which reuses the existing `isRegisteredCopy` path comparison and its fail-open rule (a status that proves nothing counts as registered, so a tool failure never fails a working extension). The clinic's health check `isRegistered` was folded onto the same helper with 2 attempts, so both paths share one decision.
- An appex that never confirms throws the new `ResignError.registrationUnconfirmed(name)`, so `BulkActions.fixAll` collects it into `ResignReport.fixFailures` ("Couldn't fix N extensions: <name>: <reason>") instead of reporting a silent success.

**Localization** — [vi.lproj/Localizable.strings](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/vi.lproj/Localizable.strings:225) gained the vi entry for `"Safari didn't confirm the registration of %@. Try Fix again."`. No `copy()` table changed, so `gen-copy.py` was not run.

**Contract doc** — [engine-contract.md](/Users/merlindumbledore/Projects/Vibeduck/docs/specs/engine-contract.md:305): the `INSTALL_FAILED` row now covers the copy failing *or* PlugInKit not confirming the registration, with both default messages. One line, nothing else in the table touched.

**Tests**

- [InstallerTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/InstallerTests.swift): the scripted launcher now answers `plutil` (from a real fixture `Info.plist`) and both `pluginkit` verbs, with a `Listing` mode (`confirmed`, `confirmedAfter(empties:)`, `never`). Pinned: Launch Services before the first add and the full command sequence; confirm on the first read-back; confirm after empty answers with one extra add; never confirms → `INSTALL_FAILED` with the appex named; path comparison across symlink and NFC/NFD spellings. The failure-path test now asserts an add that failed is not read back.
- [ExtensionResignerTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ExtensionResignerTests.swift): `testRegistrationIsConfirmedOnlyByAReadBackThatNamesTheCopy` pins the pure decision — one read when listed, a retry when empty, unconfirmed after the last attempt with no trailing sleep, a listing for a copy elsewhere proves nothing, and a failed tool fails open. Scripted reads: no pluginkit, no delays.
- [ScriptedToolchain.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/ScriptedToolchain.swift) had to learn `pluginkit` (queue on `-a`, list on `-mAvvv`): the `--install` end-to-end session reaches the new read-back, and without an answer it failed after the full window. It was the only way to keep `testSectionNineArgvRunsTheFullSession` green without weakening it.

## COMMITS

| Hash | Subject |
|---|---|
| `166db38` | fix(engine): wait for PlugInKit to confirm the registration |
| `49d805f` | fix(resign): confirm registration before a fix reports success |

No push.

## TESTS RUN

| Command | Result |
|---|---|
| `cd Engine && swift test --filter InstallerTests` | PASS — 13 tests, 0 failures |
| `cd Engine && swift test --filter "EndToEndTests|InstallerTests"` | PASS — 21 tests, 0 failures, 0.2s (no real waiting) |
| `cd Engine && swift test` (full) | PASS — 335 tests, 3 skipped, 0 failures |
| `xcodebuild test … -only-testing:VibeduckTests/ExtensionResignerTests PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` | PASS — 20 tests, 0 failures (includes the new registration test) |
| `bash scripts/test-localization-literals.sh` | PASS — 108 literals in 146 files, every one has a vi entry |

The app-side run used `-derivedDataPath .build/test-dd` and the installed-app testhost argument from `scripts/test.sh`. Comment-only edits landed after that run; no app code changed after it. The full app gate (`bash scripts/test.sh`) was not run — that is the Tester's and PM's step.

## FINDINGS

- [SafariExtensionReinstaller.swift:42](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/StoreButton/SafariExtensionReinstaller.swift:42) runs `pluginkit -r`/`-a` per appex and only then `lsregister -f -R -trusted` at `:52` — the same stale-Launch-Services order, on a path that also never reads the registration back. Deliberately out of scope.
- [ExtensionResigner.swift:186](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift:186): the registration at the end of a *re-sign* (`resignBlocking`) still adds each appex before `lsregister` at `:188`, and is best-effort. A freshly re-signed app can therefore still land on `.notRegistered` until the user presses Fix; that Fix path is the one fixed here, so the row is now recoverable, but the order in the re-sign path was left alone as out of scope.
- `Installer.install(...)` has no production caller in the engine: the pipeline installs through `PackagingStage.installSwap` and then calls `Installer.register` ([Pipeline.swift:145](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Pipeline.swift:145)). Its behaviour is only exercised by the tests. Kept as-is; it now shares the same registration.
- `Verifier.bundleID(of:kind:)` reports a missing `CFBundleIdentifier` as `PACKAGER_NO_OUTPUT`. Through the new read-back that means an installed appex without an id fails as a packager problem rather than as `INSTALL_FAILED`. It is a broken bundle either way, so the code was reused rather than duplicated.

## OBJECTIONS

- The engine now blocks for up to 15 seconds inside `register`. That is the point of the fix (the CLI may wait), but it means a conversion with `--install` can take ~15s longer in the worst case, and the app's progress ring sits at `installing` for that time. If the PM wants that visible, the fix is a progress ping, not a shorter window.
- The read-back confirms the appex *path*, not that Safari has picked the extension up in its own settings. A registration can now be proven without the extension working; that is strictly better than before, not complete.
- A re-add at the midpoint is a guess at the daemon's timing. It costs one extra `pluginkit -a` in the retry path only, and the tests pin that it happens at most once.

Status: DONE_WITH_CONCERNS
Summary: The engine and the app's Fix path now register Launch Services first, read the appex back from PlugInKit over a bounded window, and fail loudly when the daemon never confirms; engine tests and the app's registration test are green.
Concerns/Blockers: The re-sign path and `SafariExtensionReinstaller` still use the old order with no read-back (out of scope, listed above). The full app gate (`bash scripts/test.sh`) was not run here — only the narrow `ExtensionResignerTests` suite.
