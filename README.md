<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Agent Duck">
</p>

<h1 align="center">Agent Duck 🦆</h1>

<p align="center">
  <strong>Đặc vụ D tuồn extension Chrome từ Thành phố Chromium về Căn cứ Tác chiến Safari.</strong><br>
  App macOS native để chuyển Google Chrome extension thành Safari Web Extension, chạy bằng Agent Duck Engine.
</p>

<p align="center">
  🇻🇳 Tiếng Việt · <a href="README.en.md">🇬🇧 English</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-1d252a" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-Universal-1d252a" alt="Universal">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-21AF9F" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Auto--update-Sparkle%202-21AF9F" alt="Sparkle 2">
  <a href="https://github.com/SmithWinter/Agent-Duck/actions/workflows/ci.yml"><img src="https://github.com/SmithWinter/Agent-Duck/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

---

## Hồ sơ nhiệm vụ 🕶️

Bạn có cả kho extension quen tay ở Thành phố Chromium, nhưng muốn dọn về sống ở Căn cứ Tác chiến Safari. Đặc vụ D nhận hàng, đi qua Agent Duck Engine, đóng dấu bằng chứng chỉ Apple của bạn rồi giao thẳng vào Safari. Không trạm thu phí, không giới hạn số chuyến, không tự huỷ sau 7 ngày.

## Đặc vụ làm được gì 🦆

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

---

## Cài đặt 🪺

1. Tải `Agent-Duck-<phiên bản>.dmg` ở [AgentDuck-releases](https://github.com/SmithWinter/AgentDuck-releases/releases/latest). Chạy được trên cả Mac Intel lẫn Mac chip M, cần macOS 15 trở lên.
2. Mở DMG, kéo **Agent Duck** vào **Applications**.
3. Mở Agent Duck và thả extension đầu tiên vào.

Convert **không cần Xcode**: app đóng gói sẵn một host template đã build, rồi ký bằng `codesign` có sẵn trong macOS. Xcode chỉ cần một lần ở bước thiết lập, để tạo chứng chỉ Apple Development nếu bạn muốn ký paid — đăng nhập Apple ID trong **Xcode → Settings → Accounts**. Không cài Xcode thì vẫn convert được, chỉ là extension được ký ad-hoc và Safari cần bật "Cho phép phần mở rộng chưa xác thực".

Đang dùng Agent Duck 1.5 trở lên? **Check for Updates** là xong, bản cập nhật chính là file DMG ở trên. Còn đang dùng bản 1.4.0 trở về trước thì Sparkle của bản đó sẽ báo có bản mới kèm link tải DMG: cài tay một lần, app tự mang settings và lịch sử convert sang, rồi bật extension trong **Safari → Settings → Extensions**.

### Mở lần đầu: macOS báo "không thể xác minh"

Agent Duck hiện được ký bằng chứng chỉ Apple Development miễn phí và chưa được Apple notarize, nên Gatekeeper sẽ chặn lần mở đầu tiên sau khi tải DMG. Làm một lần là xong:

- **macOS 15 trở lên:** bấm đúp Agent Duck. Khi bị chặn, vào **System Settings → Privacy & Security**, kéo xuống mục bảo mật, bấm **Open Anyway** và xác nhận bằng mật khẩu hoặc Touch ID. Nút này chỉ hiện sau lần thử mở bị chặn.

---

## Build từ source 🛠️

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

## Chạy test

```bash
bash scripts/test.sh
```

Một lệnh chạy hết bốn bước và dừng ở bước đỏ đầu tiên: bộ XCTest của app, test của bộ ghi appcast, test chứng minh `--dry-run` không đăng gì, và kiểm tra bảng copy. Đặt `DD=/đường/dẫn` để dùng lại một thư mục DerivedData.

Test bundle đặt ở cùng deployment target 15.0 với app, nên **chạy test cần macOS 15+**. Lần chạy đầu build mất vài phút; các lần sau khoảng 25 giây.

`scripts/release.sh` gọi chính bộ test này trong `preflight()`, ở cả đường thật lẫn `--dry-run`, nên test đỏ thì không phát hành được.

CI trên GitHub Actions chạy đúng `scripts/test.sh` cho mọi push vào `main` và mọi pull request. Job không tải gì từ mạng: engine được dựng từ `Engine/` ngay trong checkout, nên không cần secret nào và pull request từ fork cũng xanh như push vào `main`.

---

## Phát hành bản mới 🚀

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

---

## Bên trong căn cứ 🗂️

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

---

## Cảm ơn 🙏

- Agent Duck © 2026.

<p align="center"><sub>Tài liệu này sẽ tự huỷ sau khi đọc. Đùa thôi. 🦆🕶️</sub></p>
