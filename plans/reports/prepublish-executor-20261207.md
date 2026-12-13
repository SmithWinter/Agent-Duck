# Pre-publish executor report — v3.0.9-beta..HEAD (2026-12-07)

Deep-review of the diff since tag `v3.0.9-beta` before cutting `3.0.10-beta`.
Model: DeepSeek v4.1 Flash. Executor commits: `a4ff821`, `fe18461`, `2529e49`,
`18be674`, `bb6a87b` (on top of the PM's `857a64f`, `a15d492`). Local only, never
pushed. Final state: engine 322 tests / 0 failures, app 990 tests / 0 failures,
`scripts/test.sh` all green EXIT=0.

## Findings

| # | Location | Finding | Severity | Disposition |
|---|---|---|---|---|
| 1 | `Engine/Sources/EngineArchive/Archive.swift` (copyTree) | Limits were applied in a second pass after the whole tree was listed and held, so an over-limit folder cost the full walk before rejection, and an unreadable subfolder met during that walk replaced the real reason with `corrupt("cannot read …")`. | medium | Fixed in `a4ff821`: both limits counted as each entry is discovered; the walk stops at the limit and nothing is written until it passes. Test `testExtractDirectoryDecidesTheLimitBeforeItVisitsASubfolder` fails on the old code. |
| 2 | `Sources/Conversion/ConversionPipeline.swift:325` | Stale comment claimed `knownCodes` mirrors the prose table one-for-one; `857a64f` added `INPUT_UNREADABLE` (no prose heading). | low | Fixed in `2529e49`. |
| 3 | `Archive.swift` `inspect` doc | Advertised `inspect` as a preflight for "whether an input is usable", but `inspect` reads archives only and reports a staged folder corrupt — the exact bug `857a64f` fixed. | low | Fixed in `fe18461`: doc now says which entry point owns which input. |
| 4 | `Tests/ConversionPipelineTests.swift` | No test drove a contract error with `detail` through the pipeline — the release's headline behaviour (error detail surfacing) was untested end to end. | medium | Fixed in `18be674` (`testAContractFailureKeepsAndLogsItsDetail` + `DetailFailureEngine`). |
| 5 | `Tests/ConversionQueueFlowTests.swift` | The `!exit.contract` guard on the `--force` retry (`ConverterViewModel.swift:867`) had no test. | medium | Fixed in `bb6a87b` (`testAContractRunIsNotRerunWithTheForcedFlag`). |
| 6 | `Archive.swift` write loop | `data.write` failure escapes as a raw Cocoa error, not an `ArchiveError`, so `Pipeline.run`'s `catch let error as ArchiveError` cannot map it. | low | NOT fixed: pre-existing in both paths, not reachable from this diff, needs a new error-mapping decision. Deferred. |

## Objections (carried to QC/PM)

1. `retryAction` shows "Try again" for `INPUT_UNREADABLE` on an existing-but-corrupt input while the card copy says "pick it again" — UX decision, flagged for PM.
2. The noun "archive" in `Pipeline.failure` messages and card copy is wrong for folder inputs — cosmetic, touches the contract message table + 2 languages of copy.
3. `CompatibilityCheck.refusal`'s `"$ viaduct"` banner prefix never matches the app's log line (`"$ vibeduct-engine …"`), so the "latest run only" guard degrades to the whole log; the whole `--force` route is dead with the native engine. Latent; legacy identifiers are a verified decision.
4. The `--force` guard is defensive (unreachable with the shipped engine), not a live fix — but encodes a real invariant.

Status: DONE_WITH_CONCERNS.
