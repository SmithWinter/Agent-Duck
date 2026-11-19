---
title: "Vibeduck 1.6.0: rename, Sparkle across a bundle-id change, Vietnamese, release script"
date: 2026-11-06
summary: Shipped Vibeduck 1.5.0–1.6.0; updates cross the bundle-id change as a Gist-hosted .pkg because the repo is private
---

# Vibeduck 1.6.0: rename, Sparkle across a bundle-id change, Vietnamese, release script

## What happened
- Renamed Viaduct OpenGUI to Vibeduck, including the bundle id (`com.smithwinter.vibeduck`), URL scheme and data folders, with a first-launch migration of defaults, history and Application Support.
- Sparkle locates the new app by the host's file name or bundle id, so a renamed app with a new id is not found. Updates from 1.4.0 ship as an installer package (`sparkle:installationType="package"`), which Sparkle validates by EdDSA signature only. Its postinstall removes the old `Viaduct.app`.
- The GitHub repo is private, so release assets return 404 without a login and Sparkle cannot download them. Update packages are hosted on the public appcast Gist instead.
- 1.6.0 added: an extension health check (notifications, a menu bar badge, Fix all), Apple Development certificate expiry warnings, the Vietnamese UI with a language picker, the Agent Duck "Mission Briefing", and the Chromium City → Safari Zone theme. It also removed the unreachable paywall/Pro code.
- Localization coverage uses `SWIFT_EMIT_LOC_STRINGS=YES` and the compiler's `.stringsdata` as the authoritative key list (326/326 translated). A regex extractor proved unreliable.

## Root causes found
- `scripts/re-sign.sh` ran `codesign --force` without entitlements and stripped `app-sandbox`, so Safari dropped three extensions. It now preserves or restores entitlements, and the same logic is in-app Re-sign.
- A local test `SUFeedURL` override on the old domain was copied by the migration, so the new app checked a dead feed. Now the migration skips `SUFeedURL`, and the updater delegate always returns the Info.plist feed.
- A commit and tag were folded together by a concurrent edit. They were split again with a soft reset, and the remote `v1.5.1` tag was force-moved before any release relied on it.

## Decision
- Keep a universal build (arm64 + x86_64). An arm64-only switch was requested and then reverted.
- Releases go through `scripts/release.sh <version>`. It publishes only after an unauthenticated download of the Gist pkg matches the local bytes.

## Next steps
- Watch Gist size: each release adds about 65 MB, and GitHub's per-file limit is 100 MB. A public releases repo is the fallback.
- Runtime checks still owed: health-check notifications, the menu bar badge in light and dark mode, and the Vietnamese layout in Settings and the intro.
- `ConvertExtensionIntent` was flagged as possibly unused, but it is a Shortcuts action, so it was left in place.

> Historical work record — not durable authority. Prefer docs/specs/ADRs for current decisions.
