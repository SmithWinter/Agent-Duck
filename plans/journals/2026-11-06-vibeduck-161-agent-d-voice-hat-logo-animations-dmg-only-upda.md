---
title: "Vibeduck 1.6.1: Agent D voice, hat logo, animations, DMG-only updates"
date: 2026-11-06
summary: 1.6.1 shipped twice; the re-release moved Sparkle updates from .pkg to the signed DMG and localized release notes
---

# Vibeduck 1.6.1: Agent D voice, hat logo, animations, DMG-only updates

## What happened
- 1.6.1 added Agent D's voice (copy table applied with an interpolation-aware rewriter, 326/326 vi strings), a Gemini fedora logo across every icon, animations (route crate tied to conversion progress, stamp, shake, bob, staggered briefing, pulse), and a mission-map DMG background.
- The user saw English release notes in a Vietnamese app and off-vibe Settings copy, so 1.6.1 was re-released. The old v1.6.1 release and tag were deleted and the script re-run.

## Decisions
- Sparkle updates ship as the same signed DMG as manual installs. From 1.5.0 every host is Vibeduck.app with the new bundle id, so Sparkle finds the app in the DMG. The .pkg only existed for 1.4.0 hosts, which now get `<sparkle:informationalUpdate><sparkle:belowVersion>1.5.0`, plus a `<link>` to the Gist DMG.
- Localized notes: a second `<description xml:lang="vi">` from CHANGELOG.vi.md. Sparkle picks the node matching the app language and defaults to the untagged English one.

## Gotchas
- Icon Composer layer scale must be re-tuned when the glyph's bounds change. 1.17 clipped the hat logo, and 0.98 fits.
- The drop-zone glyph kept an x-offset meant for the puzzle-piece SF Symbol after the switch to shippingbox.
- A privacy hook blocks any command line containing the dotenv filename, even in a grep filter.

## Next steps
- Anyone who already installed the first 1.6.1 (pkg) won't be offered the re-release, since it has the same version. 1.6.2 would reach them.
- Old pkgs (1.5.1, 1.6.0) remain on the Gist for their appcast items.

> Historical work record — not durable authority. Prefer docs/specs/ADRs for current decisions.
