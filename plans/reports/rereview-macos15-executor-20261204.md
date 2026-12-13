# Re-review after the minimum deployment target returned to macOS 15 — executor report (2026-12-04)

Range: `2b711db..HEAD` (4 commits) at HEAD `752fbab`; branch `main`, clean tree at the
start. Role: DeepSeek executor per `AGENTS.md` §Điều phối đa agent — re-review the
delta that lowered the floor from macOS 27.0 back to 15.0, fix a real defect if one
exists, commit locally only, report FINDINGS / TESTS / OBJECTIONS.

The delta is docs and configuration only — no `Sources/`, `Widget/` or `Tests/` line
changed:

```
.github/workflows/ci.yml |  6 +++---
AGENTS.md                | 10 +++++-----
CHANGELOG*.md            |  8 +++---
Extension/Info.plist     |  2 +-
Info.plist               |  2 +-
README.md                | 12 ++++++------
Vibeduck.xcodeproj/...   | 12 ++++++------
Widget/Info.plist        |  2 +-
docs/**                  | 34 +++++++++++++++---------------
project.yml              | 18 +++++++++---------
plans/**                 | 14 +++++++-------
```

So the review question is not "what does the new code do" but "does the code that
already existed behave and compile correctly at the new floor, and is everything that
states the floor consistent". Method: enumerate every availability branch and read
its fallback, establish what toolchain the CI runner really provides, then sweep every
surface that states a floor (plists, `project.yml`, `project.pbxproj`, build settings,
`scripts/release.sh`, docs self-check greps, tests).

## FINDINGS

### F1 — fixed: the CI job could not compile, because the runner's default Xcode predates the macOS 26 SDK

`.github/workflows/ci.yml:19` (`runs-on: macos-15`), step list at `:24`.

`752fbab` moved the runner `macos-27` → `macos-15` and justified it only from the
deployment target ("the test host would refuse to launch on an older OS"). That is
true but it is not the binding constraint. The sources name **macOS 26 SDK types**:

- `Sources/Theme.swift:196` `self.glassEffect(Self.buildGlass(…), in: shape)`
- `Sources/Theme.swift:211-212` `private static func buildGlass(…) -> Glass` /
  `var glass: Glass = .regular`
- `Sources/SettingsWindowController.swift:187` `scrollEdgeEffectStyle(.soft, for: .all)`

`#available` is a **runtime** check. It cannot make a symbol that is absent from the
compiling SDK compile: with a pre-26 SDK, `Glass` is not in the SwiftUI module
interface and the build fails with "cannot find 'Glass' in scope" no matter how the
call is guarded. The `#available(macOS 26.0, *)` guards in this repo select behaviour;
they do not provide the types.

What the image actually provides (from `actions/runner-images`,
`images/macos/macos-15-Readme.md`):

```
| 26.3           | 17C529   | /Applications/Xcode_26.3.app   | … |
| 26.2           | 17C52    | /Applications/Xcode_26.2.app   | … |
| 26.1.1         | 17B100   | /Applications/Xcode_26.1.1.app | … |
| 26.0.1         | 17A400   | /Applications/Xcode_26.0.1.app | … |
| 16.4 (default) | 16F6     | /Applications/Xcode_16.4.app   | /Applications/Xcode_16.4.0.app<br>/Applications/Xcode.app |
```

Xcode 26.x is **installed** but Xcode 16.4 is the **default**, and `/Applications/
Xcode.app` points at 16.4 — so an unqualified `xcodebuild` uses a macOS 15.x SDK and
the job fails. `macos-14` (the label before `ba4f361`) has the same shape of default,
so the claim that this gate "previously ran green on macos-14 with the same
glassEffect code" does not hold: `glassEffect` landed in `ef0c575` (2026-10-27), before
CI existed (`68eead2`, 2026-11-19), and no macos-14/macos-15 image default can compile
it. The `macos-14` and `macos-27` readmes both 404 today, so neither label can be
checked as a working baseline; what is checkable is that the *default toolchain* is the
thing that breaks, not the OS label.

Fix (`.github/workflows/ci.yml`): keep `runs-on: macos-15` and add a step that selects
the newest installed Xcode 26 before anything builds.

```yaml
      - name: Select Xcode
        run: |
          xcode="$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"
          sudo xcode-select -s "$xcode"
          xcodebuild -version
```

Why keep `macos-15` rather than move to `macos-26` (whose default Xcode 26.6 would also
compile): the runner is the **oldest OS the app supports**, so it exercises the
fallback path that actually ships to most users — `.ultraThinMaterial` glass, the flat
primary fill, the no-op scroll-edge. A `macos-26` runner would compile the code and
then test only the Liquid Glass branch, leaving the new floor's real path untested.
`macos-15` is therefore the stronger choice now that its toolchain is selected
explicitly. Verified: `macos-15` is a current label, `Xcode_26.3.app` is in its
inventory, and the selection expression resolves `Xcode_26.0.1 … 26.3` → `Xcode_26.3`
(simulated against the exact names above).

### Corrected conclusion carried over from the previous QC report

`plans/reports/prepublish-qc-20261204.md` and `prepublish-executor-20261204.md` both
concluded, for the macOS 27 floor: *"No `#available` guard in `Sources/` changes
behaviour at the new floor — the `macOS 14`/`macOS 26` branches are now
unconditionally taken, which is what each one supplies when available."* That was
right at floor 27 and is **wrong at floor 15**: the three `#available(macOS 26.0, *)`
gates are conditional again, and on macOS 15–25 the `else` branch is what runs. The
behaviour on the new floor therefore changes by design. I re-validated each fallback
(see below) and it is correct, but the sentence must not be reused as-is.

### Verified clean, with the reasoning the reviewer can audit

**The three live macOS 26 fallbacks** — every one supplies a sane result on 15–25:

- `Theme.swift:191-206` `liquidGlass(radius:tint:interactive:)`: falls back to
  `.ultraThinMaterial` in the same `RoundedRectangle`, plus the `tint` at 0.45 and a
  white-to-clear top-edge `strokeBorder` standing in for refraction. Callers
  (`UserModeView`, `SetupView`, `PhaseStepper`, `WorkspaceGrid`, `DropGlyph`,
  `ChromeImportView`, and the style helpers at `Theme.swift:295/320/346/392/461`) all
  ask only for "a glass surface of this radius", which the material satisfies; no
  caller reads a `Glass`-specific property, so nothing degrades beyond appearance.
- `Theme.swift:319-324` `RaycastPrimaryButtonStyle`: on 26+ the background is
  `Color.clear.liquidGlass(tint: .primary, interactive: true)`; on 15–25 it is
  `shape.fill(configuration.isPressed ? primaryPressed : primary)`. The pressed state
  survives on both paths (interactivity above 26, the colour below), and `shape`
  declared before the `if` is consumed by the `else`, so no unused-value warning.
- `SettingsWindowController.swift:184-190` `softScrollEdges()`: `else { self }`. A
  no-op is the correct fallback — the API only softens the toolbar edge.

`@available(macOS 26.0, *)` on `buildGlass` (`Theme.swift:210`) is called **only**
inside the 26 branch, so the guarded declaration and its use agree; `Glass` never
reaches a 15.0 type-check.

**Warning state at floor 15.** A clean build at deployment target 15.0 emits **zero**
`unnecessary check` warnings. The eight `#available(macOS 14.0, *)` sites
(`MainMotion.swift:21/32/46/61`, `SettingsView.swift:1244/1255`,
`SettingsWindowController.swift:176`, `ConversionQueueView.swift:272/311`,
`Theme.swift:485`) do not warn, and the project sets no
`SWIFT_TREAT_WARNINGS_AS_ERRORS`, so the floor does not turn the pre-existing warning
set into failures. Remaining warnings are pre-existing and floor-independent:
`onChange(of:perform:)` deprecations (28), AppIntent initializer deprecations (16),
`main actor-isolated … 'shared'` in Swift 6 mode (10), one unused `firstCert`, and the
SwiftPM `x86_64 … deprecated` note.

**The floor change cannot break compilation by availability.** Higher floor = strictly
more permissive. The sources already lived at 14.5 for the whole `e9bb4c5..d2a163b`
span (widget included), so 15.0 is a floor they have been built at or above; and no
macOS 27-only API exists in the tree — the only availability gates are `14` and `26`.

**The bundled engine is not held to the new floor.** `Engine/Package.swift:12` is
`platforms: [.macOS(.v13)]`, and the built `Resources/engine/vibeduck-engine` carries
`minos 13.0` on both `arm64` and `x86_64`. The SwiftPM note "The x86_64 architecture is
deprecated for your deployment target (macOS 27.2)" names the **host OS** in a cosmetic
message; it is not a deployment target and does not travel into the shipped binary.
Checked specifically because a mismatched engine floor would have made the app refuse
to run its own converter on macOS 15.

**Every surface that states the floor agrees on 15.0.**

| Surface | Value |
|---|---|
| `project.yml:9` `deploymentTarget.macOS` | `"15.0"` |
| `project.yml:107/218/281` `LSMinimumSystemVersion` (app, extension, widget) | `"15.0"` |
| `project.yml:310` test bundle `deploymentTarget` | `"15.0"` |
| `Info.plist`, `Extension/Info.plist`, `Widget/Info.plist` `LSMinimumSystemVersion` | `15.0` / `15.0` / `15.0` |
| `project.pbxproj` `MACOSX_DEPLOYMENT_TARGET` (6 build configs) | `15.0` |
| `xcodebuild -showBuildSettings` | `MACOSX_DEPLOYMENT_TARGET = 15.0` |
| `scripts/release.sh:596` | reads `LSMinimumSystemVersion` from the built app |
| `scripts/release.sh:698` | writes that value into the appcast |

`release.sh` hard-codes nothing: the appcast's `sparkle:minimumSystemVersion` is taken
from the app it just built, so the floor cannot drift between the binary and the feed.

**Docs self-check greps match the project.** `docs/user-guide/cai-dat-va-lan-chay-dau.md`
instructs `grep -n 'macOS: "15.0"' project.yml`; the file answers at `project.yml:9`.
The same file's Gatekeeper line no longer claims a 27.0 minimum. A repo-wide grep
(excluding `plans/` and `.build/`) finds no stale macOS-27 deployment reference; the
only `27` hits are `Sources/CLIRunner.swift:325`, a doc comment about parsing *Xcode's*
version string, and Sparkle's own vendored sources.

**Drift.** `xcodegen generate` rewrites `Vibeduck.xcodeproj` and leaves the tree clean,
so the tracked project matches `project.yml`.

### Observation, deliberately not "fixed"

At floor 15 every `#available(macOS 14.0, *)` is always true, so eight `else` branches
are now unreachable and some comments still describe a macOS 13 app that can no longer
run: `Theme.swift:181-182` ("falls back … on macOS 13–15", when the fallback now covers
15–25), `Theme.swift:482`, `MainMotion.swift:4`, `ConversionQueueView.swift:266` and
`:303`. No warning, no behavioural bug — dead code and stale prose. Removing it is a
refactor outside a re-review of a floor change, and doing it now would put `Sources/`
churn into a release candidate; left for a follow-up that also corrects "13–15" to
"15–25".

## TESTS

| Gate | Command | Result |
|---|---|---|
| App suite + scripts | `bash scripts/test.sh` | exit 0, **954 tests, 0 failures**, all 8 steps green (`xcodegen`, `xcodebuild test`, appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals, batch-test picker) |
| Warning census | `xcodebuild … clean build` | 0 errors, **0 `unnecessary check`**, 61 pre-existing deprecation/concurrency warnings |
| Engine | `swift test --package-path Engine` | **316 tests, 0 failures**, 3 skipped |
| Copy parity | `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (533 keys)` |
| Project drift | `xcodegen generate && git status --porcelain` | empty — no `project.pbxproj` drift |
| CI workflow syntax | `ruby -ryaml … YAML.load_file` | parses; `runs-on=macos-15`; steps `[checkout, Select Xcode, Install XcodeGen, Generate project, Test]` |
| Xcode selection | simulated against the image's installed names | `Xcode_26.0.1 … 26.3` → `/Applications/Xcode_26.3.app` |

The suite was run before the CI edit and re-run at the committed tree; the numbers above
are the final clean-tree run. `scripts/test.sh` does not read `ci.yml`, so the fix
cannot affect them.

## OBJECTIONS

1. **The macOS 26 SDK compile is inferred, not observed here.** This host has only
   Xcode 27.2, so I could compile at deployment target 15.0 (which proves the *floor* is
   clean) but not against the macOS 26 SDK that `macos-15` will select. The inference is
   that no macOS 27-only API is used — the tree has no `#available(macOS 27 …)` gate at
   all and every gate is `14` or `26`. The first run of the fixed workflow is the real
   proof; if it fails, the failure will name the missing symbol directly.
2. **The macOS 15 fallbacks cannot be exercised on this machine.** The host is macOS
   27.3, so `liquidGlass` always takes the `glassEffect` branch here. I verified the
   fallbacks by reading them, which is weaker than running them on 15. Keeping the CI
   runner on `macos-15` is what closes this gap — the test host will run on Sequoia and
   take the material path there, so the gate becomes the regression test for exactly
   the risk this re-review is about.
3. **`macos-15` is tracked to its installed Xcode 26.x.** If GitHub drops 26.x from the
   image in favour of a GA 27, the `Select Xcode` step fails loudly rather than silently
   building with 16.4. That is the intended behaviour, but it needs a one-line bump at
   that point.
4. **Dead macOS-13/14 branches and stale comments remain** (see the observation
   above). No behaviour or warning risk; it is the remaining accuracy debt from two
   floor changes in two days.

Status: DONE_WITH_CONCERNS
Summary: The delta itself is consistent — every plist, `project.yml`, `project.pbxproj`, build setting, `release.sh` path and doc grep agrees on 15.0, `xcodegen` produces no drift, and all four gates are green (954 app tests, 316 engine tests) — but the CI runner as committed could not compile, because `macos-15`'s default Xcode 16.4 predates the macOS 26 SDK that `Glass`/`.glassEffect`/`scrollEdgeEffectStyle` require, now fixed by selecting the installed Xcode 26 while keeping the runner on the oldest supported OS.
Concerns/Blockers: No Xcode 26 SDK is installed on this host, so the macOS 26 build is inferred from the absence of any macOS 27-only API and must be confirmed by the first CI run; the macOS 15 fallback path also cannot be executed here (host is macOS 27.3) and is covered only by reading, plus eight now-dead macOS 13/14 branches and their stale comments are left as documented debt.
