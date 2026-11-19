# Vibeduck 1.6.0 — health check, cert expiry, release script, Vietnamese

Status: done (released 1.6.0) · Owner: controller session · Coding: Haiku subagents

## Outcome
1. Converted extensions are checked automatically (launch, after convert/re-sign, every 6 h). Problems (missing sandbox, ad-hoc, broken signature, not registered with Safari) raise a notification + menu bar badge; "Fix all" repairs them.
2. Apple Development certificate expiry: warn 30 days ahead (banner + notification, max once a day), stronger when expired; after renewal offer "Re-sign all".
3. `scripts/release.sh <version>`: build, DMG, update pkg, Sparkle sign, upload pkg + appcast to the Gist, verify unauthenticated download + signature, GitHub Release with notes from CHANGELOG. `--dry-run` publishes nothing.
4. Full Vietnamese UI (vi.lproj), InfoPlist strings, in-app language picker (System / English / Tiếng Việt), Vietnamese changelog shown in About when the app runs in Vietnamese.
5. Version 1.6.0 + CHANGELOG entry (EN + VI).
6. Added mid-task: author shown as "Agent Duck" (copyright, About); About drops the GitHub link and OPEN SOURCE badge (private repo); README rewritten in the Vibeduck voice; stays universal (arm64 + x86_64) — an arm64-only switch was requested and then reverted; an in-app introduction screen built from the README feature list (phase C).

## Constraints / non-goals
- No new dependencies; non-sandboxed app; existing bundle ids, feed URL and EdDSA key unchanged.
- Never print the Sparkle private key. No real publish during development (dry-run only).
- No iOS target, no other languages.

## Phases & file ownership
| Phase | Owner | Files |
|---|---|---|
| A. Health + cert | Haiku A | Sources/Features/Health/*, SigningAccount.swift, ExtensionResigner.swift, App.swift, SettingsView.swift, ConverterViewModel.swift (hooks only) |
| B. Release script | Haiku B (parallel with A) | scripts/release.sh, scripts/pkg/postinstall, .gitignore |
| C. Vietnamese | Haiku C (after A) | Resources/Localization/*, all Sources UI strings, project.yml, ChangelogView.swift |
| D. Version + changelog + review | controller | project.yml, build.sh, CHANGELOG.md, CHANGELOG.vi.md |

## Acceptance
- `verify-app.sh` → BUILD SUCCEEDED after each phase.
- `scripts/release.sh 1.6.0 --dry-run` runs end to end without publishing.
- Built app contains vi.lproj with every UI string translated; `plutil -lint` passes.
- Code review: no blocking findings.
