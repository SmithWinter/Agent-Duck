---
phase: 08
title: Release and build supply chain
priority: P1
status: pending
effort: 0.5d
---

# Phase 08: Release and build supply chain

## Context
- H8: releases can quietly ship ad-hoc, and nothing is notarized.
- M8: node is downloaded without a checksum, and Node 20 is past end of life.
- L6: `build.sh` hardcodes the version.
- L7: the appcast replaces a same-version item, and the key file's permissions are not checked.

User decision 4: there is no paid membership, so releases stay on the free Apple Development certificate. This phase touches only scripts, so it can run in parallel with any other phase.

## Requirements
1. **`scripts/release.sh`:**
   - Exit with an error when no Apple Development identity is found, unless `--dry-run`. There is no ad-hoc fallback for real releases.
   - Exit with an error when the signed app's designated requirement is a cdhash, which means ad-hoc.
   - Check that `KEY_FILE` is mode 600 or stricter, and stop with a fix hint otherwise. Never print the key.
   - Refuse to overwrite an existing appcast item for the same version; a rebuild needs a new version.
2. **`Resources/bin/fetch-node.sh`:**
   - Move to the current Node LTS line.
   - Verify the download against `SHASUMS256.txt` from nodejs.org. Verify `SHASUMS256.txt.sig` with gpg when gpg is installed, and warn otherwise.
   - Pin the exact Node version in the script.
   - Run one real conversion with the new Node and the pinned engine before you accept the bump.
3. **`build.sh`:** read the version from `project.yml` (`MARKETING_VERSION`) instead of the hardcoded "v2.0.0".
4. **Developer ID path (documentation only).** Add a short section to the release notes in the README's build section, or to `docs/release.md` if a docs folder is created:
   - what changes when the paid membership exists: a Developer ID Application identity, `ENABLE_HARDENED_RUNTIME: YES`, node signed with the `allow-jit` and `allow-unsigned-executable-memory` entitlements, `notarytool submit --wait`, and `stapler staple`
   - that TCC grants reset once at that switch

   No code paths are added for it now.
5. **README:** add first-open instructions for a DMG signed with Apple Development:
   - right-click → Open on macOS 14
   - System Settings → Privacy & Security → Open Anyway on macOS 15 and later

## Files
`scripts/release.sh`, `Resources/bin/fetch-node.sh`, `build.sh`, `README.md`.

## Validation
- `scripts/release.sh --dry-run` on this machine passes.
- With the identity hidden (a temporary keychain search-list override), a non-dry run exits with an error before building.
- `fetch-node.sh` with a corrupted download fails the checksum.
- `build.sh` prints 2.0.0, read from `project.yml`.

## Risks and rollback
- Bumping Node can break viaduct. Keep the previous Node version noted in the script, so reverting is a one-line change.
- Rollback: revert the script commits.
