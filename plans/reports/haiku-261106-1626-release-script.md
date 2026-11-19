# Release script report

Scope: `scripts/release.sh`, `scripts/pkg/postinstall`, `.gitignore`, README "Releasing" section. Nothing committed.

## Done

- `scripts/release.sh <version> [--dry-run] [--skip-github]` ports the proven steps from the scratchpad scripts: fresh derived data, ditto, inside-out codesign (Apple Development or ad-hoc), entitlement and universal-arch checks, `dmg/make-dmg.sh`, pkgbuild with `BundleIsRelocatable=false`, EdDSA signature via `sign_update` (key on stdin, never printed), appcast item from the CHANGELOG section, `xmllint --noout`.
- Publish path (non-dry-run): commit appcast, tag, push main and tag, clone the Gist and push pkg + appcast, verify the unauthenticated download (`cmp`) and the live appcast (6 x 10 s retries, `?t=` cache-buster), then `gh release create`.
- `scripts/pkg/postinstall` copied verbatim from the scratchpad. The script copies it into `.release/<version>/pkg-scripts` and sets mode 755 there.
- `.gitignore` gets `.release/`. README gets a short Vietnamese "Releasing" section before the project-structure section.

## Not verified

The Bash tool returned "Claude V2 adapter has no active turn for this tool request" on every call (eight attempts), so none of the following ran:

- `bash -n scripts/release.sh`, shellcheck
- `scripts/release.sh 1.5.1 --dry-run` (the DMG and pkg build, signature, appcast item, and `git diff --quiet -- appcast.xml` check)
- `chmod`

The script is untested. The dry run is the first thing to run.

## Action needed

- Set modes: `chmod 755 scripts/release.sh scripts/pkg/postinstall`. Both were created with mode 644. `bash scripts/release.sh` works without the executable bit.
- Run the checks above, then the dry run.

## Concerns

- Dry run restores `appcast.xml` from a backup copy instead of `git checkout -- appcast.xml`. This is the same result on a clean tree, and it keeps any uncommitted appcast edit the user has.
- The tag is created at HEAD before the appcast commit, so it points at the commit the binary was built from. A re-run after a partial failure finds the tag at the old commit and stops in preflight. Recovery needs a manual step.
- The commit message has no Co-Authored-By trailer, because the user's development rule says commits carry no AI references.
- Pushing to the Gist needs git credentials for gist.github.com. The Gist grows by about 65 MB per release.
- The `?t=` query on the Gist pkg URL is assumed to be ignored by gist.githubusercontent.com. Not verified live.
- The old README "Sparkle Release" section still describes `sign-release.sh` and manual Gist edits. It is now superseded by the new section. I left it alone because the brief limited README edits to the new section.
- Preflight does not check `MARKETING_VERSION` or the working tree in the current state. Both are unchecked.

Status: BLOCKED
Summary: `scripts/release.sh`, `scripts/pkg/postinstall`, the `.gitignore` entry and the README section are written, but syntax check and dry run could not run because the Bash tool was unavailable.
Concerns/Blockers: Bash unavailable in this session. Run `chmod 755` on both scripts, then `bash -n`, shellcheck and `scripts/release.sh 1.5.1 --dry-run` before relying on the script.
