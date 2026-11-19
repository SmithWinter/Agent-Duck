# Vibeduck 1.7.0 — UI/UX redesign (design phase)

Status: complete (2026-11-19) · Owner: controller session · Code: shipped in 1.7.0

## Outcome
A complete, reviewed design before any code changes:
1. **Standard UI** — the default. Clear, professional, native macOS. Plain copy ("Convert", "Converted extensions"), no story.
2. **Agent mode** — a hidden skin over the same layout. It uses Agent D's voice and story details: Chromium City → Safari Zone route, crates, stamps, CLASSIFIED badges, mission-map texture. It is an always-visible toggle in Settings → General. There is no secret gesture.
3. **Alive UI**: rich, purposeful animation and animated icons in both modes. This covers transitions, drop zone, phase stepper, success and failure, list changes, banners, menu-bar icon states, micro-interactions, and the Agent D duck mark (blink, hat tip, working). Standard mode stays elegant and restrained; Agent mode is more playful but still short. Every animation has a Reduce Motion fallback and nothing redraws at idle.
4. **Two languages only**: English and Tiếng Việt. There is no "System" option. On first launch the choice is made from the macOS language and then saved.

## Constraints
- One information architecture and one set of components; Agent mode only changes copy, accent visuals and a few decorations, so implementation cost stays low.
- macOS 13+, SwiftUI, light and dark appearance, Reduce Motion respected, VoiceOver labels.
- Settings consolidated from ~12 stacked cards into a small set of clear sections.
- Logo: the Agent D fedora duck (assets/icon.svg). Teal #2CD5C4 → #16A094 → #0C625B on charcoal #1d252a.
- Engine credit (Viaduct-CLI) stays; no open-source/repository claims (private repo).

## Screens to design (both modes)
Main window (idle, drag-hover, converting, delivered, failed), onboarding/setup, Settings (all sections), welcome/Mission Briefing, menu bar menu, Raid/import-from-browsers sheet, batch queue sheet, health/certificate banners.

## Deliverables (in ./design/)
- `design-system.md`: tokens (color, type, spacing, radius, elevation, motion), components, and the Agent-mode deltas.
- `ia.md`: navigation and Settings structure, plus the Agent toggle and reveal flow.
- `copy.json`: every UI string as `{key: {standard: {en, vi}, agent: {en, vi}}}`.
- HTML mockups per screen, rendered to PNG: Standard (EN) and Agent (VI), plus a light-mode sample.
- `review.png`: an overview board.

## Decisions recorded for 2.0.0
- **Agent toggle:** always visible in Settings → General. No secret gesture, no unlock code. Switching it on plays the reveal.
- **Duck:** the plain duck in Standard mode and the fedora duck in Agent mode.
- **Main window:** two columns with a 760 × 600 pt minimum. The single-column mockups are superseded (`design/review.md`, `design/ia.md`).
- **Quit:** ⌘Q quits the app completely. Closing the window leaves the app in the menu bar.
- **Reveal:** about 4.5 s, approved. It replaces the 600 ms animation first specified.
- **Sounds:** five cues, gated by `com.apple.sound.uiaudio.enabled` (`design/design-system.md` §5.5).
- **Language:** a change applies after a relaunch.

## Open decisions (user)
- Version number of the redesign (1.7.0 vs 2.0.0) and whether to renumber history. Recommendation: keep the shipped numbers and apply semver from now on.

## Next
Review the design with the user, then implement screen by screen. Each screen is verified by running the app and comparing a screenshot against the mockup.
