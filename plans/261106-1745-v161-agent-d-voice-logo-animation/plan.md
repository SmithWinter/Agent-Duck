# Vibeduck 1.6.1 — Agent D voice, hat logo, animation

Status: done (released 1.6.1, re-released with DMG updates) · Owner: controller session

## Outcome
1. In-app copy and update notes (CHANGELOG EN/VI, appcast) rewritten in a natural, human voice around the Agent Duck story; the agent is called "Agent D" in running text. Technical/error texts stay plain and accurate.
2. New logo by Gemini: the current duck (arch window, teal on charcoal) wearing a spy hat (fedora). Replaces every icon: app icon layer, icon.png/svg, README assets, Safari extension icons 16–128, menu bar template (18/36), DMG watermark.
3. App animations: drop zone, conversion run (crate travelling Chromium City → Safari Zone), delivered stamp, Mission Briefing entrance, health badge pulse. Respects Reduce Motion.
4. Version 1.6.1, changelog, release via scripts/release.sh (GitHub + Sparkle Gist).

## Phases
| Phase | Owner | Files |
|---|---|---|
| Logo | Gemini (parallel) | scratchpad/logo-hat/ only |
| Animation | Haiku (parallel) | Sources UI views, new Sources/Features/Animation/* |
| Copy | controller, applied after Animation | string literals, vi translations, CHANGELOG*, extension _locales |
| Icons swap, version, review, release | controller | assets, AppIcon.icon, Extension icons, Resources/MenuBar |

## Acceptance
- Build succeeds (universal); 100% vi coverage via compiler-extracted keys.
- Logo legible as a 16 px template; no fill artefacts.
- Animations off with Reduce Motion; no main-thread work added.
- release.sh dry run then publish; unauthenticated Gist download verified.
