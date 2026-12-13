# Re-review after the macOS 15 floor change — QC report (2026-12-04)

Range audited: `752fbab..HEAD` (`3fc7e1d` CI fix + `4be986d` executor report), at HEAD
`4be986d`, branch `main`, clean tree. Role: QC per `AGENTS.md` §Điều phối đa agent —
read-only audit of the executor's re-review, independent re-verification, objection
rulings, SHIP/NO-SHIP verdict. Executor report under review:
`plans/reports/rereview-macos15-executor-20261204.md`.

Method: every claim in the executor's report was re-derived from the tree or from
live sources — no executor number was carried over unverified. The runner-image
toolchain table was re-fetched live from `actions/runner-images`
(`images/macos/macos-15-Readme.md`, image `20260824.0482.1`), and the Xcode-selection
pipeline was executed against a local directory simulating the image's exact
installed names, including its `.0`-suffixed symlinks. The app/engine test suites were
NOT re-run (they write build artifacts; out of a read-only scope) — their green state
is the executor's run, and everything statically checkable about the floor was
re-verified here.

## Per-finding audit of `3fc7e1d` (.github/workflows/ci.yml)

### F1.1 — Xcode-selection step — PASS_WITH_NOTE

The step is correct:

- `sort -V` works on macOS: verified on this host (Apple sort `2.3-Apple (201)`, the
  same BSD lineage the `macos-15` image ships). Even in the hypothetical that it
  didn't, the failure is loud (see F1.2).
- The glob `Xcode_26*.app` resolves against the image's real inventory (verified
  live): `Xcode_26.0.app`, `Xcode_26.0.1.app`, `Xcode_26.1.app`, `Xcode_26.1.1.app`,
  `Xcode_26.2.app`, `Xcode_26.2.0.app`, `Xcode_26.3.app`, `Xcode_26.3.0.app` —
  `sort -V | tail -1` picks the highest version.
- NOTE (also NF1 below): executed locally with the exact names above, the pipeline
  selects `/Applications/Xcode_26.3.0.app` — the image's **symlink** — not
  `Xcode_26.3.app` as the executor's simulation claimed. Version sort ranks
  `26.3.0 > 26.3`. Harmless: the symlink points at the same Xcode 26.3 bundle, and
  `xcode-select -s` accepts symlinked paths (the image's own default
  `/Applications/Xcode.app` is itself a symlink). The executor's simulation was
  inexact in this detail; the fix is not.
- `sudo` is fine on GitHub runners (passwordless). `xcodebuild -version` at the end
  prints the selected toolchain into the log, which is the right verification.

### F1.2 — fails loudly when no Xcode 26 exists — PASS

Verified directly: `xcode-select -s ""` exits 1 with `error: invalid developer
directory ''`. In the no-match case `ls` errors visibly in the log, `tail` masks the
pipeline status (GH default `bash -e` sets no `pipefail`), but the subsequent
`sudo xcode-select -s "$xcode"` with the empty string exits non-zero and the step
fails at that line — loudly, before anything builds. No silent fallback to the 16.4
default is possible.

### F1.3 — keeping `runs-on: macos-15` — PASS

The executor's claim holds, and the premise is now independently verified:

- Live `actions/runner-images` macos-15 inventory matches the executor's table
  exactly: Xcode 26.3 / 26.2 / 26.1.1 / 26.0.1 installed; **16.4 (default)**;
  `/Applications/Xcode.app` → 16.4. An unqualified `xcodebuild` therefore uses a
  pre-26 SDK and the job fails — the fix is necessary, not cosmetic.
- `#available` is a runtime check and cannot make a symbol compile against a pre-26
  SDK: confirmed by reading the guarded sites — `Theme.swift:195` calls
  `glassEffect(_:in:)`, `Theme.swift:211-214` names `Glass`, and
  `SettingsWindowController.swift:187` calls `scrollEdgeEffectStyle(.soft, for: .all)`.
  These require an SDK ≥ 26 to type-check; the `#available(macOS 26.0, *)` guards
  select behaviour, they do not provide the types.
- Staying on `macos-15` is the stronger choice, as argued: the runner OS (15.7.9) sits
  at the shipped floor, so the test host executes the `else` branches
  (`.ultraThinMaterial` glass, flat primary fill, no-op scroll edges) — the path the
  majority of users get. A `macos-26` runner would compile fine and then exercise
  only the Liquid Glass branch. The header comment in `ci.yml` states this correctly.
- Runner-label history confirmed from git: `macos-14` (`68eead2`) → `macos-27`
  (`ba4f361`) → `macos-15` (`752fbab`).

### F1.4 — no macOS 27-only API — PASS

Grep of every `#available` / `@available` across `Sources/`, `Widget/`, `Engine/`
(19 hits): gates are `macOS 14` (10 sites), `macOS 26.0` (4 sites:
`Theme.swift:195/210/319`, `SettingsWindowController.swift:186`), and
`@available(*, unavailable)` (5 sites, irrelevant). **Zero** `macOS 27` gates exist.
The executor's objection-1 inference is backed by the tree.

## Independent re-verification of the consistency table

| Surface | Executor claim | Re-verified | Verdict |
|---|---|---|---|
| `project.yml:9` `deploymentTarget.macOS` | `"15.0"` | `macOS: "15.0"` at line 9 | PASS |
| `project.yml:107/218/281` `LSMinimumSystemVersion` | `"15.0"` × 3 (app, extension, widget) | confirmed at those lines | PASS |
| `project.yml:310` test bundle `deploymentTarget` | `"15.0"` | confirmed | PASS |
| `Info.plist` / `Extension/Info.plist` / `Widget/Info.plist` | `15.0` × 3 | `<string>15.0</string>` under `LSMinimumSystemVersion` in all three | PASS |
| `project.pbxproj` `MACOSX_DEPLOYMENT_TARGET` | 6 configs, `15.0` | exactly 6 occurrences, all `= 15.0;` — no stale 27.0 anywhere | PASS |
| `scripts/release.sh:596` | reads `LSMinimumSystemVersion` from the built app | `PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist"` into `MIN_OS` | PASS |
| `scripts/release.sh:698` | writes it into the appcast | `<sparkle:minimumSystemVersion>$MIN_OS</sparkle:minimumSystemVersion>` — sourced from the build, nothing hard-coded | PASS |
| Docs self-check grep | `docs/user-guide/cai-dat-va-lan-chay-dau.md` instructs `grep -n 'macOS: "15.0"' project.yml` | the instruction is at `:104` and `project.yml:9` answers it | PASS |
| Copy parity | `gen-copy.py --check` ok | re-run here: `ok copy tables match the JSON (533 keys)` | PASS |
| `xcodegen` drift | clean | not re-run here (writes the project file; read-only scope) — executor's clean result accepted | PASS (executor-attributed) |

The appcast floor cannot drift from the binary: `release.sh` derives
`sparkle:minimumSystemVersion` from the plist of the app it just built. Correct
construction.

## The three live macOS 26 fallbacks — all PASS

Read directly; all three are sane on macOS 15–25:

1. **`Theme.swift:181-206` `liquidGlass(radius:tint:interactive:)`** — else branch
   supplies `.ultraThinMaterial` in the same `RoundedRectangle`, plus the tint at
   0.45 opacity and a white→clear top-edge `strokeBorder` standing in for
   refraction. A real, legible glass surface; no caller reads a `Glass`-specific
   property. Sane.
2. **`Theme.swift:306-327` `RaycastPrimaryButtonStyle`** — else branch fills with
   `Theme.Colors.primary` / `primaryPressed` on press. The pressed state survives on
   both paths (interactive lensing above 26, the colour swap below), the
   `scaleEffect`/`opacity`/`animation` modifiers apply unconditionally, and `shape`
   declared before the `if` is consumed by the `else`, so no unused-value warning.
   Sane.
3. **`SettingsWindowController.swift:183-191` `softScrollEdges()`** — `else { self }`.
   The API only softens the toolbar edge; a no-op is the correct fallback. Sane.

Supporting check: `buildGlass` is `@available(macOS 26.0, *)`
(`Theme.swift:210`) and is called only inside the 26 branch of `liquidGlass`
(`Theme.swift:196`), so the guarded declaration and its only use agree; `Glass`
never reaches a floor-15 type-check outside the availability region.

## Objection rulings

1. **The macOS 26 SDK compile is inferred, not observed — ACCEPT.** The tree
   supports the inference completely (zero macOS 27 gates, all guards are 14/26),
   and the image inventory the fix targets is now verified live. The first CI run
   remains the real proof; if it fails, the error names the missing symbol. No
   further pre-verification is possible from this host (only Xcode 27.2 installed).
2. **Fallbacks verified by reading only — ACCEPT.** Confirmed by this audit's own
   reading (above); the `macos-15` runner is the correct compensating control and is
   exactly what the fix preserves. The residual gap closes on the first green CI run.
3. **`macos-15` is tracked to Xcode 26.x staying in the image — ACCEPT.** Fail-loud
   verified directly (F1.2). The image's own announcements already show "Xcode 27 is
   now available as a public preview", so a one-line glob bump will eventually be
   needed; the step will fail loudly at that point, not silently build with 16.4.
4. **Dead macOS 13/14 branches and stale comments remain — ACCEPT.** Confirmed
   (e.g. `Theme.swift:181` still says "macOS 13–15" while the fallback now covers
   15–25; `MainMotion.swift:4`, `ConversionQueueView.swift:266/303`). No behaviour
   or warning impact; keeping `Sources/` churn out of an RC is the right call.
   Follow-up refactor, not a release blocker.

## New findings

- **NF1 — severity: informational.** The selection pipeline resolves to
  `/Applications/Xcode_26.3.0.app` (the image's symlink), not `Xcode_26.3.app` as the
  executor's simulation stated. Same Xcode 26.3 bundle; `xcode-select` accepts
  symlinked paths; no action needed. Recorded because the executor's simulation
  method did not model the image's `.0`-suffixed symlinks.
- **NF2 — severity: informational.** `CHANGELOG.agent*.md` phrase the runner change
  as "`macos-14` → `macos-15`". That is the correct *net* delta for the release (the
  intermediate `macos-27` never shipped in a release), though the literal
  `752fbab` diff was `macos-27` → `macos-15`. No action needed.
- **NF3 — severity: low (maintenance).** When GitHub retires Xcode 26.x from the
  `macos-15` image (or retires the image), the `Select Xcode` step fails loudly by
  design and needs a one-line glob bump. Deliberate; documented here so the next
  maintainer recognises the failure mode.

## Anything missed — sweep results

- Repo-wide sweep (md/yml/yaml/sh/plist, excluding `plans/` and `.build/`) for
  `macos-27` / `macOS 27` / `27.0`: **no hits**. `AGENTS.md` and `README.md` state
  macOS 15+ consistently (badge, install, dev requirements, test note).
- Only one workflow exists (`.github/workflows/ci.yml`), so no other pipeline carries
  a stale runner or floor assumption.
- `scripts/` and `docs/` contain no other `xcode-select`/Xcode-version assumptions;
  `scripts/test.sh` does not read `ci.yml`.
- The engine is correctly not held to the app floor (`Engine/Package.swift`
  `.macOS(.v13)`), so macOS 15 users can run the bundled converter — consistent with
  the executor's `minos 13.0` check.
- Nothing else in the tree assumes floor 27 or a `macos-27` runner.

## Verdict rationale

The executor's core finding (the committed CI job could not compile on the macos-15
default toolchain) is real, the fix is correct and minimal, and the reasoning for
keeping `runs-on: macos-15` is sound and now backed by live image inventory. Every
floor surface agrees on 15.0. The one inaccuracy found (symlink vs primary path in the
selection simulation) is cosmetic. Residual risks are all of the "first CI run
confirms" class, with loud-failure behavior verified.

Status: DONE_WITH_CONCERNS
Verdict: SHIP
Summary: The CI fix is correct and verified against the live macos-15 image inventory, every floor surface independently re-confirms 15.0, all three fallbacks are sane, and all four executor objections are accepted; the only residual unknown — compiling against the macOS 26 SDK and executing the fallback path on Sequoia — is exactly what the first run of this workflow will prove, and it fails loudly if it can't.
Remaining risks:
- The first CI run on push is still the only real proof of the macOS 26 SDK compile (no Xcode 26 on the audit host); failure would be loud and would name the missing symbol.
- The macOS 15 fallback path is covered by code reading plus the future CI run, not by local execution (host is macOS 27.3).
- Dead macOS 13/14 branches and stale "13–15" comments are documented debt for a post-release cleanup.
- When GitHub drops Xcode 26.x from the macos-15 image (Xcode 27 is already in public preview there), the Select Xcode step needs a one-line glob bump — it fails loudly until then.
