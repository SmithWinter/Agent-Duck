<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Agent Duck">
</p>

<h1 align="center">Agent Duck 🦆</h1>

<p align="center">
  <strong>Đặc vụ D tuồn extension Chrome từ Thành phố Chromium về Căn cứ Tác chiến Safari.</strong><br>
  App macOS native để chuyển Google Chrome extension thành Safari Web Extension, chạy bằng Agent Duck Engine.
</p>

<p align="center">
  <a href="#-tiếng-việt">🇻🇳 Tiếng Việt</a> · <a href="#-english">🇬🇧 English</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-1d252a" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-Universal-1d252a" alt="Universal">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-21AF9F" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Auto--update-Sparkle%202-21AF9F" alt="Sparkle 2">
  <a href="https://github.com/SmithWinter/Agent-Duck/actions/workflows/ci.yml"><img src="https://github.com/SmithWinter/Agent-Duck/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/SmithWinter/AgentDuck-releases/releases/latest"><img src="https://img.shields.io/github/v/release/SmithWinter/AgentDuck-releases?color=21AF9F" alt="Release"></a>
</p>

---

## 🇻🇳 Tiếng Việt

### Hồ sơ nhiệm vụ 🕶️

Bạn có cả kho extension quen tay ở Thành phố Chromium, nhưng muốn dọn về sống ở Căn cứ Tác chiến Safari. Đặc vụ D nhận hàng, đi qua Agent Duck Engine, đóng dấu bằng chứng chỉ Apple của bạn rồi giao thẳng vào Safari. Không trạm thu phí, không giới hạn số chuyến, không tự huỷ sau 7 ngày.

### Đặc vụ làm được gì 🦆

**Convert**
- 🪺 **Kéo thả là xong**: `.crx`, `.zip`, `.xpi`, thư mục unpacked, hoặc dán link Chrome Web Store.
- 🌊 **Đột kích Thành phố Chromium**: Chrome, Brave, Arc, Edge, Vivaldi, Opera. Quét và tuồn hàng loạt.
- 🧳 **Mang theo settings**: `chrome.storage.local` / `storage.sync` được chuyển sang Safari.
- 🧩 **Nút "Add to Safari" ngay trên Chrome Web Store**, nhờ extension Safari đi kèm app.
- 🔬 **Kiểm tra tương thích** trước khi convert, và gợi ý bản Safari chính thức nếu extension đã có sẵn.

**An ninh hiện trường**
- 🩺 **Tự khám sức khoẻ extension**: phát hiện extension mất sandbox, bị ký ad-hoc, hỏng chữ ký hoặc Safari "quên" mất. Báo bằng thông báo và chấm đỏ trên thanh menu, sửa hết bằng một nút **Fix All**.
- ✍️ **Ký lại (Re-sign)** bằng chứng chỉ Apple Development, chỉ ký ad-hoc khi máy không có chứng chỉ. Entitlements được giữ nguyên để Safari vẫn tải extension.
- ⏰ **Nhắc chứng chỉ sắp hết hạn** trước 30 ngày. Gia hạn xong, Agent Duck đề nghị ký lại toàn bộ.
- 🔁 **Cài lại extension đi kèm cho Safari** khi nút "Add to Safari" biến mất.
- 🗑️ **Gỡ sạch sẽ** ngay trong app: xoá bản .app đã cài, bản lưu trữ và lịch sử của extension, dọn cả login item mà các bản cũ để lại.

**Dành cho dân vọc**
- 🐞 Debug build kèm trình xem log, đổi query của side panel, nạp page script cho từng extension (`~/.vibeduck/page-scripts/<chrome-id>.js`).

**Tiện nghi**
- 🇻🇳 Giao diện tiếng Việt và tiếng Anh, đổi ngay trong Settings.
- 🕶️ **Chế độ Đặc vụ**: skin thứ hai của toàn bộ giao diện — copy, màu nhấn và trang trí đổi theo mặt trận của Đặc vụ D, kèm con vịt đồng hành từ lúc thả file đến khi giao hàng. Bật/tắt bằng một toggle trong Settings; mọi hoạt ảnh tôn trọng Reduce Motion.
- ⌨️ **Bốn action cho Shortcuts** (App Intents): convert một file, convert từ link, liệt kê extension đã cài, ký lại extension đang lỗi.
- 🖥️ **Widget Desktop** báo kết quả lần convert gần nhất.
- 📦 Engine chuyển đổi viết bằng Swift native, đi kèm sẵn trong app — không cần cài Node.js hay tải thêm gì khi chuyển đổi lần đầu, và chạy được cả khi không có mạng.
- 🔄 App tự cập nhật qua Sparkle 2, chữ ký Ed25519. Kênh **Beta** trong Settings nhận thêm bản beta qua feed riêng.

### Cài đặt 🪺

1. Tải `Agent-Duck-<phiên bản>.dmg` ở [AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases/releases/latest). Chạy được trên cả Mac Intel lẫn Mac chip M, cần macOS 15 trở lên.
2. Mở DMG, kéo **Agent Duck** vào **Applications**.
3. Mở Agent Duck và thả extension đầu tiên vào.

Convert **không cần Xcode**: app đóng gói sẵn một host template đã build, rồi ký bằng `codesign` có sẵn trong macOS. Xcode chỉ cần một lần ở bước thiết lập, để tạo chứng chỉ Apple Development nếu bạn muốn ký paid — đăng nhập Apple ID trong **Xcode → Settings → Accounts**. Không cài Xcode thì vẫn convert được, chỉ là extension được ký ad-hoc và Safari cần bật "Cho phép phần mở rộng chưa xác thực".

Đang dùng Agent Duck 1.5 trở lên? **Check for Updates** là xong, bản cập nhật chính là file DMG ở trên. Còn đang dùng bản 1.4.0 trở về trước thì Sparkle của bản đó sẽ báo có bản mới kèm link tải DMG: cài tay một lần, app tự mang settings và lịch sử convert sang, rồi bật extension trong **Safari → Settings → Extensions**.

#### Mở lần đầu: macOS báo "không thể xác minh"

Agent Duck hiện được ký bằng chứng chỉ Apple Development miễn phí và chưa được Apple notarize, nên Gatekeeper sẽ chặn lần mở đầu tiên sau khi tải DMG. Làm một lần là xong:

- **macOS 15 trở lên:** bấm đúp Agent Duck. Khi bị chặn, vào **System Settings → Privacy & Security**, kéo xuống mục bảo mật, bấm **Open Anyway** và xác nhận bằng mật khẩu hoặc Touch ID. Nút này chỉ hiện sau lần thử mở bị chặn.

### Build từ source 🛠️

Cần macOS 15+, Xcode 26+ và [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/SmithWinter/Agent-Duck.git
cd Agent-Duck
./build.sh
```

`build.sh` sinh project bằng XcodeGen, build engine Swift và app Release universal (Apple Silicon + Intel), ký inside-out, cài vào `/Applications/Agent Duck.app` rồi mở app.

Muốn đóng gói DMG riêng: `./dmg/make-dmg.sh`. Hình nền được render ở cả @1x và @2x nên sắc nét trên mọi màn hình.

**Hardened runtime: đã bật.** `ENABLE_HARDENED_RUNTIME: YES` cho cả app và appex. `build.sh` và `scripts/release.sh` ký bằng `--options runtime`, và `release.sh` đọc lại `codesign -d --verbose=2` để chắc chắn cờ `flags=0x10000(runtime)` có thật. Hardened runtime chặn `DYLD_INSERT_LIBRARIES` chen vào app — thứ đáng lo nhất với một app không sandbox mà chạy engine bằng quyền của bạn.

**Notarize: chưa.** Cần Apple Developer Program (trả phí). Khi có, bản phát hành chuyển từ chứng chỉ Apple Development sang **Developer ID Application**, rồi `xcrun notarytool submit --wait` và `xcrun stapler staple`. Lần chuyển này làm reset một lần các quyền TCC đã cấp (Full Disk Access, quyền truy cập dữ liệu, mục đăng nhập), người dùng sẽ cần cấp lại. Phần này chưa có trong code.

### Chạy test

```bash
bash scripts/test.sh
```

Một lệnh chạy hết bốn bước và dừng ở bước đỏ đầu tiên: bộ XCTest của app, test của bộ ghi appcast, test chứng minh `--dry-run` không đăng gì, và kiểm tra bảng copy. Đặt `DD=/đường/dẫn` để dùng lại một thư mục DerivedData.

Test bundle đặt ở cùng deployment target 15.0 với app, nên **chạy test cần macOS 15+**. Lần chạy đầu build mất vài phút; các lần sau khoảng 25 giây.

`scripts/release.sh` gọi chính bộ test này trong `preflight()`, ở cả đường thật lẫn `--dry-run`, nên test đỏ thì không phát hành được.

CI trên GitHub Actions chạy đúng `scripts/test.sh` cho mọi push vào `main` và mọi pull request. Job không tải gì từ mạng: engine được dựng từ `Engine/` ngay trong checkout, nên không cần secret nào và pull request từ fork cũng xanh như push vào `main`.

### Phát hành bản mới 🚀

Một lệnh lo hết: build, ký, DMG, chữ ký Sparkle, đăng release public kèm appcast lên repo release.

1. Thêm mục `## <version> — <ngày>` vào cả bốn file `CHANGELOG.md`, `CHANGELOG.vi.md`, `CHANGELOG.agent.md` và `CHANGELOG.agent.vi.md`, đổi `MARKETING_VERSION` trong `project.yml`, rồi commit trên `main`.
2. Chạy thử, chưa đăng gì:
   ```bash
   scripts/release.sh <version> --dry-run
   ```
3. Phát hành thật:
   ```bash
   scripts/release.sh <version>
   ```

Bản build và feed cập nhật nằm ở repo public [SmithWinter/AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases): DMG là asset của từng release, còn `appcast.xml` và `appcast-beta.xml` nằm trên nhánh `main` (đó là `SUFeedURL` từ 1.6.3; kênh Beta trong Settings đọc `appcast-beta.xml`). Script cũng đồng bộ appcast sang Gist cũ qua API, vì các bản 1.4.0 đến 1.6.2 vẫn đọc feed ở đó. Sau khi đăng, script tải lại DMG và cả hai feed **không đăng nhập** để chắc chắn người dùng nhận được. Cần có `sparkle-private-key.txt` (không bao giờ commit) và `gh auth login` có quyền ghi vào repo release và Gist. Thêm `--skip-github` nếu không cần tạo release entry ở repo nguồn.

Repo code không giữ release tag hay GitHub release — toàn bộ lịch sử phát hành nằm ở AgentDuck-releases.

### Bên trong căn cứ 🗂️

```
Agent-Duck/
├── Sources/
│   ├── App.swift                 # Điểm vào app, thanh menu, migration từ bản cũ
│   ├── ConverterViewModel.swift  # Luồng convert, gọi engine native
│   ├── SettingsView.swift        # Settings: General, Extensions, Advanced, About
│   ├── Core/                     # Chạy tiến trình, đọc/ghi đĩa, validate input, khoá
│   ├── Conversion/               # Pipeline convert, ký code, log
│   ├── Design/                   # Token, component, copy, contrast
│   └── Features/                 # 22 feature: Health, Resign, ChromeImport, KeepSettings, …
├── Engine/                       # Engine convert Swift (SPM package, build cùng app)
├── Extension/                    # Extension Safari đi kèm ("Add to Safari")
├── Widget/                       # Widget Desktop báo kết quả convert gần nhất
├── HostTemplate/                 # Project host template đóng gói vào app
├── Tests/                        # bộ test của app, chạy bằng scripts/test.sh
├── Resources/                    # Engine đi kèm, icon thanh menu, bản dịch
├── dmg/                          # Hình nền và script đóng gói DMG
├── scripts/                      # release.sh, test.sh, batch-test.sh, gen-copy.py, …
├── plans/                        # Hồ sơ quyết định: plan, review, design system
├── docs/                         # Kiến trúc, hợp đồng engine, ADR, ràng buộc, rủi ro
├── documentation/                # Điểm tổng hợp tài liệu + 7 sơ đồ mermaid cho người và agent
├── project.yml                   # Cấu hình XcodeGen (Vibeduck.xcodeproj sinh từ đây)
├── AGENTS.md                     # Quy ước làm việc trong repo
├── CHANGELOG.md · CHANGELOG.vi.md · CHANGELOG.agent.md · CHANGELOG.agent.vi.md
└── appcast.xml · appcast-beta.xml  # Feed Sparkle (bản gốc của appcast ở AgentDuck-releases)
```

Bộ tài liệu kiến trúc nằm ở [`docs/`](docs/README.md): cách app xếp tầng, hợp đồng JSONL giữa app
và engine native, cùng các ràng buộc và rủi ro đang sống. Mỗi tài liệu kết thúc bằng các lệnh
kiểm chứng nó còn đúng.

Điểm vào tổng hợp cho cả người dùng và agent nằm ở [`documentation/`](documentation/README.md)
kèm 7 sơ đồ mermaid minh hoạ kiến trúc và các luồng chính. Người dùng cuối đọc
[`docs/user-guide/`](docs/user-guide/README.md); tài liệu chi tiết cho từng tính năng
ở [`docs/features/`](docs/features/README.md).

### Cảm ơn 🙏

- Agent Duck © 2026.

> Tài liệu này sẽ tự huỷ sau khi đọc. Đùa thôi. 🦆🕶️

---

## 🇬🇧 English

**Special Agent D smuggles Chrome extensions from Chromium City into the Safari Operations Base.**
Agent Duck is a native macOS app that turns a Google Chrome extension into a Safari Web Extension, powered by the bundled Agent Duck Engine. The section below walks the whole app in one sweep: what it does, how to install and build it, how it ships, and where everything lives.

### Mission brief 🕶️

You keep your favorite extensions in Chromium City, but you would rather settle down in the Safari Operations Base. Special Agent D takes the delivery, runs it through the Agent Duck Engine, stamps it with your own Apple certificate, and hands it straight to Safari. No toll booths, no limit on trips, no self-destruct after seven days.

### What the agent can do 🦆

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

### Install 🪺

1. Download `Agent-Duck-<version>.dmg` from [AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases/releases/latest). Runs on both Intel and Apple Silicon Macs, needs macOS 15 or later.
2. Open the DMG and drag **Agent Duck** into **Applications**.
3. Open Agent Duck and drop your first extension into it.

Converting **does not need Xcode**: the app ships with a prebuilt host template and signs with the `codesign` tool that comes with macOS. Xcode is needed once, during setup, to create an Apple Development certificate if you want a paid signature — sign in with your Apple ID under **Xcode → Settings → Accounts**. Without Xcode you can still convert; the extension just gets an ad-hoc signature and Safari needs "Allow unsigned extensions" enabled.

Running Agent Duck 1.5 or newer? **Check for Updates** is all it takes; the update is the same DMG as above. On 1.4.0 or older, the Sparkle of that build announces the new version with a download link: install once by hand, the app carries your settings and conversion history over, then enable the extension in **Safari → Settings → Extensions**.

#### First launch: macOS says it "cannot verify"

Agent Duck is currently signed with a free Apple Development certificate and has not been notarized by Apple, so Gatekeeper blocks the first launch after you download the DMG. It is a one-time step:

- **macOS 15 or later:** double-click Agent Duck. Once it is blocked, open **System Settings → Privacy & Security**, scroll to the security section, click **Open Anyway**, and confirm with your password or Touch ID. The button only appears after a blocked launch attempt.

### Build from source 🛠️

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

### Running the tests

```bash
bash scripts/test.sh
```

One command runs all four steps and stops at the first red one: the app's XCTest suite, the appcast writer tests, the test proving `--dry-run` publishes nothing, and the copy table check. Set `DD=/path` to reuse a DerivedData folder.

The test bundle shares the app's 15.0 deployment target, so **running the tests needs macOS 15+**. The first run takes a few minutes; later runs about 25 seconds.

`scripts/release.sh` calls this same suite in its `preflight()`, both for real and in `--dry-run`, so a red test means no release.

CI on GitHub Actions runs exactly `scripts/test.sh` for every push to `main` and every pull request. The job downloads nothing: the engine is built from `Engine/` in the checkout, so it needs no secrets and a pull request from a fork is as green as a push to `main`.

### Releasing a new version 🚀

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

Builds and update feeds live in the public [SmithWinter/AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases) repo: the DMG is an asset of each release, while `appcast.xml` and `appcast-beta.xml` sit on its `main` branch (that has been the `SUFeedURL` since 1.6.3; the Beta channel in Settings reads `appcast-beta.xml`). The script also mirrors the appcast to the legacy Gist over the API, because builds 1.4.0 through 1.6.2 still read the feed there. After publishing, the script downloads the DMG and both feeds **without signing in**, to be sure users can get them. You need `sparkle-private-key.txt` (never committed) and `gh auth login` with write access to the releases repo and the Gist. Add `--skip-github` when you do not need a release entry in the source repo.

The code repo keeps no release tags or GitHub releases — the entire release history lives in AgentDuck-releases.

### Inside the base 🗂️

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

### Thanks 🙏

- Agent Duck © 2026.

<p align="center"><sub>This document will self-destruct after reading. Just kidding. 🦆🕶️</sub></p>
