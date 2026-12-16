<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Agent Duck">
</p>

<h1 align="center">Agent Duck 🦆</h1>

<p align="center">
  <strong>Special Agent D smuggles Chrome extensions from Chromium City into the Safari Operations Base.</strong><br>
  A native macOS app that turns a Google Chrome extension into a Safari Web Extension, powered by the Agent Duck Engine.
</p>

<p align="center">
  <a href="README.md">🇻🇳 Tiếng Việt</a> · 🇬🇧 English
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-1d252a" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-Universal-1d252a" alt="Universal">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-21AF9F" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Auto--update-Sparkle%202-21AF9F" alt="Sparkle 2">
  <a href="https://github.com/SmithWinter/Agent-Duck/actions/workflows/ci.yml"><img src="https://github.com/SmithWinter/Agent-Duck/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

---

## Mission brief 🕶️

You keep your favorite extensions in Chromium City, but you would rather settle down in the Safari Operations Base. Special Agent D takes the delivery, runs it through the Agent Duck Engine, stamps it with your own Apple certificate, and hands it straight to Safari. No toll booths, no limit on trips, no self-destruct after seven days.

## What the agent can do 🦆

**Convert**
- 🪺 **Drop it and done**: `.crx`, `.zip`, `.xpi`, an unpacked folder, or paste a Chrome Web Store link.
- 🌊 **Raid Chromium City**: Chrome, Brave, Arc, Edge, Vivaldi, Opera. Scan and smuggle in bulk.
- 🧳 **Brings the settings along**: `chrome.storage.local` / `storage.sync` carries over to Safari.
- 🧩 **An "Add to Safari" button right on the Chrome Web Store**, courtesy of the Safari extension bundled with the app.
- 🔬 **Compatibility check** before converting, with a pointer to the official Safari build when one already exists.

**On-site security**
- 🩺 **Self-examining extensions**: detects a lost sandbox, an ad-hoc signature, a broken signature, or an extension Safari has "forgotten". Reported as a notification and a red mark on the menu bar, all fixed with one **Fix All** button.
- ✍️ **Re-sign** with your Apple Development certificate, falling back to ad-hoc only when the Mac has none. Entitlements are preserved so Safari keeps loading the extension.
- ⏰ **Certificate expiry reminder** 30 days ahead. After renewal, Agent Duck offers to re-sign everything.
- 🔁 **Reinstall the bundled extension for Safari** when the "Add to Safari" button goes missing.
- 🗑️ **Clean uninstall** from inside the app: removes the installed .app, archives and history, and clears the login items older builds left behind.

**For tinkerers**
- 🐞 Debug builds ship a log viewer, a side-panel query editor, and per-extension page scripts (`~/.vibeduck/page-scripts/<chrome-id>.js`).

**Comforts**
- 🌐 Vietnamese and English interface, switchable right in Settings.
- 🕶️ **Agent Mode**: a second skin for the whole interface — copy, accent colors and decorations follow Special Agent D's storyline, with the duck keeping you company from drop-off to delivery. One toggle in Settings; every animation respects Reduce Motion.
- ⌨️ **Four Shortcuts actions** (App Intents): convert a file, convert from a link, list installed extensions, re-sign the failing ones.
- 🖥️ **A Desktop widget** reporting the latest conversion result.
- 📦 The conversion engine is native Swift and bundled with the app — no Node.js, nothing extra to install for the first conversion, and it works offline.
- 🔄 The app updates itself through Sparkle 2 with Ed25519 signatures. The **Beta** channel in Settings also picks up beta builds from a separate feed.

---

## Install 🪺

1. Download `Agent-Duck-<version>.dmg` from [AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases/releases/latest). Runs on both Intel and Apple Silicon Macs, needs macOS 15 or later.
2. Open the DMG and drag **Agent Duck** into **Applications**.
3. Open Agent Duck and drop your first extension into it.

Converting **does not need Xcode**: the app ships with a prebuilt host template and signs with the `codesign` tool that comes with macOS. Xcode is needed once, during setup, to create an Apple Development certificate if you want a paid signature — sign in with your Apple ID under **Xcode → Settings → Accounts**. Without Xcode you can still convert; the extension just gets an ad-hoc signature and Safari needs "Allow unsigned extensions" enabled.

Running Agent Duck 1.5 or newer? **Check for Updates** is all it takes; the update is the same DMG as above. On 1.4.0 or older, that build's Sparkle announces the new version with a download link: install once by hand, the app carries your settings and conversion history over, then enable the extension in **Safari → Settings → Extensions**.

### First launch: macOS says it "cannot verify"

Agent Duck is currently signed with a free Apple Development certificate and has not been notarized by Apple, so Gatekeeper blocks the first launch after you download the DMG. It is a one-time step:

- **macOS 15 or later:** double-click Agent Duck. Once it is blocked, open **System Settings → Privacy & Security**, scroll to the security section, click **Open Anyway**, and confirm with your password or Touch ID. The button only appears after a blocked launch attempt.

---

## Build from source 🛠️

You need macOS 15+, Xcode 26+, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/SmithWinter/Agent-Duck.git
cd Agent-Duck
./build.sh
```

`build.sh` generates the project with XcodeGen, builds the Swift engine and a universal Release app (Apple Silicon + Intel), signs inside-out, installs to `/Applications/Agent Duck.app`, and opens it.

To package a DMG yourself: `./dmg/make-dmg.sh`. The background is rendered at both @1x and @2x, so it stays sharp on every screen.

**Hardened runtime: on.** `ENABLE_HARDENED_RUNTIME: YES` for both the app and the appex. `build.sh` and `scripts/release.sh` sign with `--options runtime`, and `release.sh` reads back `codesign -d --verbose=2` to confirm the `flags=0x10000(runtime)` flag is really there. Hardened runtime keeps `DYLD_INSERT_LIBRARIES` out of the app — the biggest worry for a non-sandboxed app that runs an engine with your permissions.

**Notarization: not yet.** It needs the paid Apple Developer Program. With one, release builds move from an Apple Development certificate to **Developer ID Application**, then `xcrun notarytool submit --wait` and `xcrun stapler staple`. That switch resets granted TCC permissions once (Full Disk Access, data access, login items) and users will need to grant them again. This part is not in the code yet.

## Running the tests

```bash
bash scripts/test.sh
```

One command runs all four steps and stops at the first red one: the app's XCTest suite, the appcast writer tests, the test proving `--dry-run` publishes nothing, and the copy table check. Set `DD=/path` to reuse a DerivedData folder.

The test bundle shares the app's 15.0 deployment target, so **running the tests needs macOS 15+**. The first run takes a few minutes; later runs about 25 seconds.

`scripts/release.sh` calls this same suite in its `preflight()`, both for real and in `--dry-run`, so a red test means no release.

CI on GitHub Actions runs exactly `scripts/test.sh` for every push to `main` and every pull request. The job downloads nothing: the engine is built from `Engine/` in the checkout, so it needs no secrets and a fork's pull request is as green as a push to `main`.

---

## Releasing a new version 🚀

One command does it all: build, sign, DMG, Sparkle signature, publish the public release with its appcast to the releases repo.

1. Add a `## <version> — <date>` entry to all four files — `CHANGELOG.md`, `CHANGELOG.vi.md`, `CHANGELOG.agent.md`, and `CHANGELOG.agent.vi.md` — bump `MARKETING_VERSION` in `project.yml`, and commit on `main`.
2. Rehearse, publishing nothing:
   ```bash
   scripts/release.sh <version> --dry-run
   ```
3. Release for real:
   ```bash
   scripts/release.sh <version>
   ```

Builds and update feeds live in the public [SmithWinter/AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases) repo: the DMG is each release's asset, while `appcast.xml` and `appcast-beta.xml` sit on its `main` branch (that has been the `SUFeedURL` since 1.6.3; the Beta channel in Settings reads `appcast-beta.xml`). The script also mirrors the appcast to the legacy Gist over the API, because builds 1.4.0 through 1.6.2 still read the feed there. After publishing, the script downloads the DMG and both feeds **without signing in**, to be sure users can get them. You need `sparkle-private-key.txt` (never committed) and `gh auth login` with write access to the releases repo and the Gist. Add `--skip-github` when you do not need a release entry in the source repo.

The code repo keeps no release tags or GitHub releases — the entire release history lives in AgentDuck-releases.

---

## Inside the base 🗂️

```
Agent-Duck/
├── Sources/
│   ├── App.swift                 # App entry point, menu bar, migration from old builds
│   ├── ConverterViewModel.swift  # Conversion flow, drives the native engine
│   ├── SettingsView.swift        # Settings: General, Extensions, Advanced, About
│   ├── Core/                     # Process running, disk I/O, input validation, locking
│   ├── Conversion/               # Convert pipeline, code signing, logging
│   ├── Design/                   # Tokens, components, copy, contrast
│   └── Features/                 # 22 features: Health, Resign, ChromeImport, KeepSettings, …
├── Engine/                       # The Swift conversion engine (SPM package, built with the app)
├── Extension/                    # The bundled Safari extension ("Add to Safari")
├── Widget/                       # Desktop widget reporting the latest conversion
├── HostTemplate/                 # Host template project bundled into the app
├── Tests/                        # The app's test suite, run by scripts/test.sh
├── Resources/                    # Bundled engine, menu bar icons, translations
├── dmg/                          # DMG backgrounds and packaging script
├── scripts/                      # release.sh, test.sh, batch-test.sh, gen-copy.py, …
├── plans/                        # Decision records: plans, reviews, design system
├── docs/                         # Architecture, engine contracts, ADRs, constraints, risks
├── documentation/                # Documentation hub + 7 mermaid diagrams for humans and agents
├── project.yml                   # XcodeGen configuration (generates Vibeduck.xcodeproj)
├── AGENTS.md                     # Working conventions for the repo
├── CHANGELOG.md · CHANGELOG.vi.md · CHANGELOG.agent.md · CHANGELOG.agent.vi.md
└── appcast.xml · appcast-beta.xml  # Sparkle feeds (the master copies of the appcast in AgentDuck-releases)
```

The architecture docs live in [`docs/`](docs/README.md): how the app is layered, the JSONL contract
between the app and the native engine, and the live constraints and risks. Every document ends
with the commands that verify it is still true.

The hub for both users and agents is [`documentation/`](documentation/README.md), with 7 mermaid
diagrams covering the architecture and the main flows. End users read
[`docs/user-guide/`](docs/user-guide/README.md); per-feature documentation sits in
[`docs/features/`](docs/features/README.md).

---

## Thanks 🙏

- Agent Duck © 2026.

<p align="center"><sub>This document will self-destruct after reading. Just kidding. 🦆🕶️</sub></p>
