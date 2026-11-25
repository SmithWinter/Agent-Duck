<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Agent Duck">
</p>

<h1 align="center">Agent Duck 🦆</h1>

<p align="center">
  <strong>Đặc vụ D tuồn extension Chrome từ Thành phố Chromium về Căn cứ Tác chiến Safari.</strong><br>
  App macOS native để chuyển Google Chrome extension thành Safari Web Extension, chạy bằng Agent Duck Engine.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.5%2B-1d252a" alt="macOS 13.5+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-Universal-1d252a" alt="Universal">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-21AF9F" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Auto--update-Sparkle%202-21AF9F" alt="Sparkle 2">
  <a href="https://github.com/SmithWinter/Vibeduck/actions/workflows/ci.yml"><img src="https://github.com/SmithWinter/Vibeduck/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

<p align="center"><sub>Trước đây là Viaduct OpenGUI · by Agent Duck</sub></p>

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
- ⏰ **Nhắc chứng chỉ sắp hết hạn** trước 30 ngày. Gia hạn xong, Vibeduck đề nghị ký lại toàn bộ.
- 🔁 **Cài lại extension Vibeduck cho Safari** khi nút "Add to Safari" biến mất.
- 🗑️ **Gỡ sạch sẽ** ngay trong app: xoá bản .app đã cài, bản lưu trữ và lịch sử của extension, dọn cả login item mà các bản cũ để lại.

**Dành cho dân vọc**
- 🐞 Debug build kèm trình xem log, đổi query của side panel, nạp page script cho từng extension (`~/.vibeduck/page-scripts/<chrome-id>.js`).

**Tiện nghi**
- 🇻🇳 Giao diện tiếng Việt và tiếng Anh, đổi ngay trong Settings.
- 📦 Engine chuyển đổi viết bằng Swift native, đi kèm sẵn trong app — không cần cài Node.js hay tải thêm gì khi chuyển đổi lần đầu, và chạy được cả khi không có mạng.
- 🔄 App tự cập nhật qua Sparkle 2, chữ ký Ed25519.

---

## Cài đặt 🪺

1. Tải `Agent-Duck-<phiên bản>.dmg` ở [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases/releases/latest). Chạy được trên cả Mac Intel lẫn Mac chip M, cần macOS 13.5 trở lên.
2. Mở DMG, kéo **Vibeduck** vào **Applications**.
3. Mở Vibeduck và thả extension đầu tiên vào.

Để convert, máy cần **Xcode đầy đủ**: Apple chỉ phát hành `safari-web-extension-packager` và `xcodebuild` kèm theo Xcode. Vibeduck sẽ dẫn bạn qua phần thiết lập Xcode nếu còn thiếu. Nên đăng nhập Apple ID trong **Xcode → Settings → Accounts**, để extension được ký đàng hoàng thay vì ad-hoc.

Đang dùng Vibeduck 1.5 trở lên? **Check for Updates** là xong, bản cập nhật chính là file DMG ở trên. Còn đang dùng Viaduct OpenGUI 1.4.0 thì Sparkle sẽ báo có bản mới kèm link tải DMG: cài tay một lần, Vibeduck tự mang settings và lịch sử convert sang, rồi bật extension Vibeduck trong **Safari → Settings → Extensions**.

### Mở lần đầu: macOS báo "không thể xác minh"

Vibeduck hiện được ký bằng chứng chỉ Apple Development miễn phí và chưa được Apple notarize, nên Gatekeeper sẽ chặn lần mở đầu tiên sau khi tải DMG. Làm một lần là xong:

- **macOS 13.5 đến 13.x và macOS 14 (Sonoma):** trong **Applications**, bấm chuột phải (hoặc Control-click) vào **Vibeduck**, chọn **Open**, rồi bấm **Open** lần nữa trong hộp thoại.
- **macOS 15 trở lên:** bấm đúp Vibeduck. Khi bị chặn, vào **System Settings → Privacy & Security**, kéo xuống mục bảo mật, bấm **Open Anyway** và xác nhận bằng mật khẩu hoặc Touch ID. Nút này chỉ hiện sau lần thử mở bị chặn.

---

## Build từ source 🛠️

Cần macOS 13.5+, Xcode đầy đủ và [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/SmithWinter/Vibeduck.git   # repo private, cần quyền truy cập
cd Vibeduck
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

Một lệnh chạy hết bốn bước và dừng ở bước đỏ đầu tiên: bộ XCTest (760 test), test của bộ ghi appcast, test chứng minh `--dry-run` không đăng gì, và kiểm tra bảng copy. Đặt `DD=/đường/dẫn` để dùng lại một thư mục DerivedData.

Test bundle link XCTest của macOS 14, nên **chạy test cần macOS 14+** dù app chỉ cần 13.5. Lần chạy đầu build mất vài phút; các lần sau khoảng 25 giây.

`scripts/release.sh` gọi chính bộ test này trong `preflight()`, ở cả đường thật lẫn `--dry-run`, nên test đỏ thì không phát hành được.

CI trên GitHub Actions chạy đúng `scripts/test.sh` cho mọi push vào `main` và mọi pull request. Job không tải gì từ mạng: engine được dựng từ `Engine/` ngay trong checkout, nên không cần secret nào và pull request từ fork cũng xanh như push vào `main`.

---

## Phát hành bản mới 🚀

Một lệnh lo hết: build, ký, DMG, chữ ký Sparkle, release public, appcast và release trong repo nguồn.

1. Thêm mục `## <version> — <ngày>` vào cả bốn file `CHANGELOG.md`, `CHANGELOG.vi.md`, `CHANGELOG.agent.md` và `CHANGELOG.agent.vi.md`, đổi `MARKETING_VERSION` trong `project.yml`, rồi commit trên `main`.
2. Chạy thử, chưa đăng gì:
   ```bash
   scripts/release.sh <version> --dry-run
   ```
3. Phát hành thật:
   ```bash
   scripts/release.sh <version>
   ```

Repo này private, nên bản build và feed cập nhật nằm ở repo public [SmithWinter/Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases): DMG là asset của từng release, còn `appcast.xml` nằm trên nhánh `main` (đó là `SUFeedURL` từ 1.6.3). Script cũng đồng bộ appcast sang Gist cũ qua API, vì các bản 1.4.0 đến 1.6.2 vẫn đọc feed ở đó. Sau khi đăng, script tải lại DMG và cả hai feed **không đăng nhập** để chắc chắn người dùng nhận được. Cần có `sparkle-private-key.txt` (không bao giờ commit) và `gh auth login` có quyền ghi vào hai repo và Gist. Thêm `--skip-github` nếu không cần tạo release trong repo nguồn.

---

## Bên trong căn cứ 🗂️

```
Vibeduck/
├── Sources/
│   ├── App.swift                 # Điểm vào app, thanh menu, migration từ bản cũ
│   ├── ConverterViewModel.swift  # Luồng convert, gọi engine native
│   ├── SettingsView.swift        # Settings: General, Extensions, Advanced, About
│   ├── Core/                     # Chạy tiến trình, đọc/ghi đĩa, validate input, khoá
│   ├── Conversion/               # Pipeline convert, ký code, log
│   ├── Design/                   # Token, component, copy, contrast
│   └── Features/                 # Health, Resign, ChromeImport, KeepSettings, About, …
├── Tests/                        # 760 test, chạy bằng scripts/test.sh
├── Extension/                    # Extension Safari đi kèm ("Add to Safari")
├── Resources/                    # Engine đi kèm, icon thanh menu, bản dịch
├── dmg/                          # Hình nền và script đóng gói DMG
├── scripts/                      # release.sh, test.sh, re-sign.sh, gen-copy.py, …
├── plans/                        # Hồ sơ quyết định: plan, review, design system
├── docs/                         # Kiến trúc, hợp đồng engine, ADR, ràng buộc, rủi ro
├── documentation/                # Điểm tổng hợp tài liệu + 7 sơ đồ mermaid cho người và agent
├── project.yml                   # Cấu hình XcodeGen
├── AGENTS.md                     # Quy ước làm việc trong repo
├── CHANGELOG.md · CHANGELOG.vi.md
└── appcast.xml                   # Feed cập nhật Sparkle (bản gốc của appcast trong Vibeduck-releases)
```

Bộ tài liệu kiến trúc nằm ở [`docs/`](docs/README.md): bốn tầng và chỗ engine chen
vào, hợp đồng giữa app và engine, sáu giai đoạn thay engine, cùng mười ràng buộc
và mười rủi ro. Mỗi tài liệu kết thúc bằng các lệnh kiểm chứng nó còn đúng.

Điểm vào tổng hợp cho cả người dùng và agent nằm ở [`documentation/`](documentation/README.md)
kèm 7 sơ đồ mermaid minh hoạ kiến trúc và các luồng chính. Người dùng cuối đọc
[`docs/user-guide/`](docs/user-guide/README.md); tài liệu chi tiết cho từng tính năng
ở [`docs/features/`](docs/features/README.md).

---

## Cảm ơn 🙏

- Vibeduck © 2026 Agent Duck.

<p align="center"><sub>Tài liệu này sẽ tự huỷ sau khi đọc. Đùa thôi. 🦆🕶️</sub></p>
