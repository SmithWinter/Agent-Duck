---
title: "Vibeduck 2.0 hardening: fix every review finding, critical first"
description: "Fix the data-loss, flow-blocking, security, process, engine, release and UX findings of the 2.0 review before 2.0.0 ships."
status: pending
priority: P1
effort: 6-8d
branch: feat/2-0-hardening
tags: [macos, swiftui, security, reliability, ux, release]
blockedBy: []
blocks: []
created: 2026-11-07
---

# Vibeduck 2.0 hardening

## Outcome
2.0.0 ships with no known data-loss, flow-blocking or untrusted-input bugs. Process handling, the engine and releases are made deterministic, and every High or Medium UX finding is fixed. Low findings are either fixed or recorded as accepted.

Sources:
- `plans/reports/review-261107-1852-vibeduck-2-0-enhancement-roadmap.md` (summary)
- `plans/reports/code-reviewer-261107-1836-core-review-2-0.md` (core, IDs H1–H8, M1–M9, L1–L9)
- `plans/reports/ui-ux-designer-261107-1836-ux-review-2-0.md` (UX, IDs UX#1–UX#10 plus sections 1–6)

## User decisions (2026-11-07)
1. **Keep the two-column main window** (760 pt minimum). The single-column mockups are superseded. Screenshots of the fixed Dev build become the new visual reference.
2. **⌘Q quits completely.** Dock → Quit and menu-bar Quit do the same. The app stays in the menu bar only after its last window is closed. The IA "keep running" toggle is dropped.
3. **Keep the Agent-mode reveal at its current length** (about 4.5 s). The design docs are updated to match; the code is not changed.
4. **Signing:** there is no paid Apple Developer Program membership, so Developer ID and notarization are not available yet. Releases keep the free Apple Development certificate, and the release script refuses ad-hoc. The switch to Developer ID is documented for later. See open question Q1.
5. **Pin the engine version.** The exact Viaduct-CLI version and its sha512 integrity are compiled into the app, and it never installs npm "latest".

## Constraints
- macOS 13+, SwiftUI, Swift 5 mode (strict concurrency is targeted in phase 09 only), XcodeGen.
- Coding goes to Haiku subagents, one phase at a time where files overlap. The controller reviews each phase diff before the next one starts.
- UI copy changes go through `Resources/Localization/copy/*.json` and `scripts/gen-copy.py`. All four tables keep key and placeholder parity.
- No mocks or fake data in product code. Test doubles live only in the test target.
- Back up user data before any history or archive migration (phase 05).
- Nothing is published. The release in phase 08 is a dry run unless the user asks.
- Code comments and test names must not contain plan IDs (H1, UX#3 and so on).

## Non-goals
- New features from the review's idea list (library view, Safari on/off state, CWS link paste, Update all, report-a-problem bundle, menu-bar submenus, "What's new" moment). They are listed in the Backlog below.
- Developer ID signing, notarization and the hardened runtime, until the paid membership exists.
- A single-column main window, or a shorter reveal.

## Phases (run in this order)
| # | Phase | Pri | Effort | Depends on | Status |
|---|-------|-----|--------|-----------|--------|
| 01 | [Critical flow and data-loss fixes, plus a test target](phase-01-critical-flow-and-data-loss.md) | P0 | 0.5d | – | pending |
| 02 | [Untrusted input boundary](phase-02-untrusted-input-boundary.md) | P0 | 0.75d | 01 | pending |
| 03 | [Process supervision, CLI lease, async probes](phase-03-process-supervision.md) | P0 | 1.5d | 02 | pending |
| 04 | [Pinned engine](phase-04-pinned-engine.md) | P1 | 0.5d | 03 | pending |
| 05 | [History store, archive slots, settings privacy](phase-05-history-archive-privacy.md) | P1 | 1d | 04 | pending |
| 06 | [UX: High findings](phase-06-ux-high.md) | P1 | 1d | 05 | pending |
| 07 | [UX polish, copy and design-doc refresh](phase-07-ux-polish-and-docs.md) | P2 | 1d | 06 | pending |
| 08 | [Release and build supply chain](phase-08-release-supply-chain.md) | P1 | 0.5d | – (scripts only, can run in parallel) | pending |
| 09 | [Refactor splits, broader tests, strict concurrency](phase-09-refactor-tests-concurrency.md) | P2 | 1.5d | 07 | pending |

Phases 01–07 and 09 run in sequence because they share `ConverterViewModel.swift`, `App.swift`, `UserModeView.swift` and `ConversionHistory.swift`. Phase 08 touches only `scripts/`, `build.sh` and `Resources/bin/`, so it can run at any time.

## Phase 00: baseline (before phase 01)
The 2.0 redesign is still uncommitted on `main`. Before any fix, the user commits it (or approves a commit) on `feat/2-0-hardening`, so each phase diff can be reviewed on its own. **This needs user approval.**

## Global acceptance criteria
- `xcodebuild -scheme Vibeduck -configuration Debug build` succeeds with zero Swift warnings.
- `xcodebuild test -scheme Vibeduck` passes. The test target is created in phase 01 and every later phase adds tests for its own fixes.
- `python3 scripts/gen-copy.py` reports parity for all four tables.
- The Dev build is checked by hand with screenshots kept under this plan's `reports/` folder. The flows covered are: a single conversion reaching "Delivered" with the window visible, a batch of 3 with the ad-hoc question, Try Again, ⌘Q, reconvert from history, and `vibeduck://install` from a web page showing a confirmation.
- Every finding in the two source reports is marked fixed, or accepted with a reason, in `reports/finding-ledger.md`. The ledger is written during phase 09.

## Backlog (not in this plan)
1. Paste or drop a Chrome Web Store link or ID into the main window.
2. "On in Safari" state with one-click enable.
3. Searchable library.
4. Visible updates with "Update all".
5. Non-blocking batch view.
6. Completion notifications.
7. Report-a-problem bundle.
8. Per-extension menu-bar submenus.
9. A "What's new in 2.0" intro (bump `IntroWindow.introducedIn`).

## Open questions
- **Q1 (signing):** Decision 4 says "Developer ID first", but Developer ID certificates need the paid program ($99/year). This plan uses the free Apple Development certificate now. Confirm that this is what you meant. With Apple Development, Gatekeeper still blocks the first open of a downloaded DMG, so the README will explain right-click → Open (macOS 14) or System Settings → Privacy & Security → Open Anyway (macOS 15+).
- **Q2:** Which Viaduct-CLI version should be pinned? The default is the version installed on the release machine today (`~/Library/Application Support/Vibeduck/cli/version.txt`).
- **Q3:** Should an auto-update rebuild re-read the Chrome settings (no snapshot kept on disk), or skip carry-over? The default is to skip it on rebuilds, so the Safari-side changes the user made are never overwritten.
