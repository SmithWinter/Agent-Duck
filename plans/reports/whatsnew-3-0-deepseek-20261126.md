---
title: "What's New 3.0 — rewrite the upgrader notes and add the 3.0.0 changelog sections (DeepSeek executor report)"
status: done
created: 2026-11-26
plan: plans/261125-2356-v30-workspace-command-palette/plan.md
---

# What's New 3.0

The notes shown to an upgrader still described 2.0: the header said "What's new
in 2.0" and the five rows covered the 2.0 rewrite. Version 3.0.0 is already the
bundle version (0c5d32e), so an upgrader from 2.x saw 2.0's notes under a 3.0
app. This rewrites the window and adds the missing `## 3.0.0` section to the four
changelogs the About page and Sparkle notes read.

## The three notes

| # | Standard | Agent | Symbol |
|---|---|---|---|
| 1 | Drop everything at once — several extensions land as cards and convert one after another | A whole convoy at once | `square.grid.2x2.fill` |
| 2 | The queue stays in the window — batch runs inline, results panel offers Retry Failed / Open Safari / Close | No more pop-up drawer | `list.bullet.rectangle.portrait.fill` |
| 3 | ⌘K does the rest — command palette holds every task, type to filter, Settings deep-links | Mission Console on ⌘K | `command.square.fill` |

Header standard: "What's new in 3.0" / "Có gì mới trong 3.0", subtitle "Agent
Duck 3.0 is a big update. Here's what changed since 2.0." Header agent: "New
gear for the field" / "Đồ nghề mới cho hiện trường", subtitle in the persona's
first person.

Agent wording reuses the vocabulary already in the copy tables rather than
inventing a new one: crate for extension (as in `whatsnew` 2.0 and
`queue.finish.delivered` "Every crate delivered"), convoy for the batch,
Mission Console for the palette (`palette.title`), order for command
(`palette.placeholder`), and the panel's own button labels ("Retry the Failed
Crates", "Open Safari", "Close").

Kept as-is: `whatsnew.window.title`, `whatsnew.action.changelog`,
`whatsnew.action.cta`, `help.menu.whats_new`. `whatsnew.item1..3` keep their key
names with new content; `whatsnew.item4.*` and `whatsnew.item5.*` are deleted
and nothing references them any more (`grep` returns nothing across `Sources/`,
`Tests/`, `Resources/`, `docs/`).

## Key count

| | Keys |
|---|---|
| Before | 481 |
| After | 477 |

The four removed keys are item4's title and desc and item5's title and desc. Both
mode tables and both languages were regenerated:
`python3 -I scripts/gen-copy.py` wrote 477 keys into each of the four
`.strings` files, `--check` passes.

## Changelogs

`## 3.0.0 — 2026-11-26` now heads all four files, formatted for the line parser
in `ChangelogView.swift` (a summary paragraph under the heading, then `###`
sections of `- ` bullets): `### Added` / `### Changed` in the two standard files,
`### Added` / `### Changed` / `### Tests` in the two field-notes files. Content
covers the multi-drop grid, the inline batch queue with its result panel, and the
Command-K palette. Both files still open with their own intro before the first
`## `, which the parser ignores.

`Tests/ChangelogBundleTests` was red on the 3.0.0 bump and is green again: every
changelog now has the heading matching `CFBundleShortVersionString`.

## Docs updated (drift the change created)

- `docs/features/intro.md`: the What's New bullet said "năm mục về 2.0" with the
  2.0 title; it now describes the three 3.0 notes, and the line refs it cites
  moved (`WhatsNewView.swift:6-49`, `:58`; `copy-whatsnew.json:102` for
  `whatsnew.action.cta`). The verification block's expected key count is 477.
- `docs/features/about.md`: the verification block asserted the newest heading in
  all four changelogs is `## 2.0.19`; it now asserts `## 3.0.0 — 2026-11-26`.

Every command in both verification blocks was re-run and prints what the
comments now say.

## Files changed

| File | Change |
|---|---|
| `Resources/Localization/copy/copy-whatsnew.json` | rewritten: 3 items, both modes, en + vi |
| `Resources/Localization/{en,vi}.lproj/Copy{,Agent}.strings` | regenerated (477 keys) |
| `Sources/Features/Intro/WhatsNewView.swift` | 5 `IntroItem`s → 3, new symbols, comment now "upgraders from 2.x: three notes on 3.0" |
| `CHANGELOG.md`, `CHANGELOG.vi.md`, `CHANGELOG.agent.md`, `CHANGELOG.agent.vi.md` | `## 3.0.0` section at the top |
| `docs/features/intro.md`, `docs/features/about.md` | drift fixed |

`WhatsNewView` keeps the existing pattern: `IntroHeader` / `IntroItemCard` /
`IntroCloseButton`, stagger indices computed from `items.count` (`+2` and `+3`),
so a three-item list re-staggers by itself; the scroll view, Reduce Motion and
both modes are untouched. Symbols were checked against
`NSImage(systemSymbolName:)` on this machine and are all from SF Symbols 1–3,
below the macOS 14 set, so they resolve on the 13.5 deployment target.

## Validation (run and read)

`/Applications/Agent Duck.app` was not running (only its Safari-hosted appex), so
`bash scripts/test.sh` ran unmodified — no `PRODUCT_BUNDLE_IDENTIFIER` override
was needed. Run twice: once after the rewrite, and once more after tightening one
agent-mode line of copy (both the JSON and the regenerated tables changed).

```
$ bash scripts/test.sh
** TEST SUCCEEDED **
Executed 782 tests, with 0 failures (0 unexpected) in 35.888 (36.280) seconds

$ bash scripts/test-appcast-insert.sh
ok: appcast writer

$ bash scripts/test-release-dry-run.sh
ok: a dry run publishes nothing

$ python3 -I scripts/gen-copy.py --check
ok copy tables match the JSON (477 keys)
```

782 app tests is the unchanged baseline (no new test was needed: the window has
no logic test, and the changelog heading is already covered by
`ChangelogBundleTests`). Engine tests were not touched — this change ships no
engine or conversion code. 481 → 477 copy keys.

No GUI launch, no Xcode project regeneration (no source file was added or
removed), version in `project.yml` untouched.

## Commits (local only, not pushed)

```
b4971a0 docs(changelog): add 3.0.0 release notes
e2f51b9 feat(i18n): rewrite what's new notes for the 3.0 big update
```

Branch `main` is 31 commits ahead of `origin/main` after the two work commits
(29 before them; 32 once this report is committed). Nothing was pushed and no PR
exists.

## Remaining manual check

The window itself was not opened (the brief forbids launching the GUI). The
layout risk for the shorter list is low — three rows plus the scrolling card
cannot overflow 560×680 — but the four visual combinations (standard/agent ×
light/dark) and Vietnamese text wrapping are still unverified by eye, alongside
the F3/N6 checks the plan already lists.

Status: DONE
Summary: What's New now describes 3.0 with three notes (multi-drop grid, inline queue, ⌘K palette) in both modes and languages, all four changelogs carry a 3.0.0 section, and the full suite is green at 782 tests / 477 copy keys.
Concerns/Blockers: None blocking. The window was not visually checked in either mode (GUI launch forbidden); Vietnamese line lengths and the agent-mode stamp spacing are worth one manual look during the release check.
