# Re-sign in app: report

## What changed

- `Sources/Features/Resign/ExtensionResigner.swift` (new): port of `scripts/re-sign.sh`.
  - `resign(appPath:) async throws -> SigningAccount.ArtifactSignature?` runs off the main thread. It signs inside-out (appex, then app), keeps entitlements that contain the sandbox key or restores the Safari set, runs `xattr -cr`, `codesign --verify --deep`, the per-appex sandbox check, `pluginkit -a` and `lsregister -f`.
  - Identity: the Apple Development identity whose certificate OU matches `SigningAccount.signingTeam()`, otherwise the first valid one. When none exists it falls back to ad-hoc (`-`). The returned signature says which way it went.
  - `health(appPath:) -> Health` (`ok`, `adHoc`, `missingSandbox`, `unsigned`) reads signatures in-process through Security.framework.
  - `ResignReport` (MainActor): NSAlert for failure, ad-hoc notice, and the summary.
- `Sources/ConversionHistory.swift`: `resign(_:) async throws -> Bool` re-signs a record and sets `adHoc` from the bundle read back. Returns true when signed ad-hoc.
- `Sources/SettingsView.swift`: "Re-sign all" in the "Converted extensions" header (sequential, "Re-signing N of M…", summary alert). Per-row health status (computed in `.task(id:)`, cached in `@State`, refreshed after re-sign), per-row `signature` button with spinner while busy.
- `Sources/UserModeView.swift`: "Re-sign" button in `HistoryDetailSheet`.
- `Sources/SigningAccount.swift`: `subjectOrganizationalUnit` made internal (was private).
- `scripts/re-sign.sh`: with no Apple Development identity, prints a warning and uses `SIGN_ID="-"` instead of exiting.

## Verification

- `verify-app.sh`: `** BUILD SUCCEEDED **`. Re-run after the ad-hoc change: succeeded. Touched files built with no warnings.
- `bash -n scripts/re-sign.sh`: OK.
- Functional test on a scratch copy of VozNext.app (not the real app), before the ad-hoc change:
  - team-signed copy: health `ok`.
  - appex re-signed without entitlements: health `missingSandbox`; re-sign restored the sandbox, health `ok`, team `DVCPG68JM5`.
  - ad-hoc signed with sandbox: health `adHoc`; re-sign gave team-signed, health `ok`.
- Test copy removed; `pluginkit -r` and `lsregister -u` run on it first.

## Concerns

- The ad-hoc fallback path was not run functionally after the last change (no Apple Development identity exercised with `-`). It was only compiled.
- The Settings UI and sheet were not run visually.
- The copy's `lsregister -f` ran on the scratch path; I unregistered it, but the `pluginkit` registration was removed with `pluginkit -r` only after the copy had already been signed.

Status: DONE_WITH_CONCERNS
Summary: Re-sign is implemented in the app (Settings "Re-sign all", per-row health and re-sign, detail-sheet re-sign) with an ad-hoc fallback when no Apple Development certificate exists, and `scripts/re-sign.sh` falls back the same way. The verify build succeeds, and the health and re-sign logic were exercised on a scratch copy before the final ad-hoc change.
Concerns/Blockers: The ad-hoc fallback path and the UI were not exercised at runtime; see above.
