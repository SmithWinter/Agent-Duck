<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Vibeduck Icon">
</p>

<h1 align="center">Vibeduck</h1>

<p align="center"><sub>Formerly Viaduct OpenGUI.</sub></p>

<p align="center">
  <strong>100% Free & Open-Source native macOS GUI for <a href="https://github.com/magicelk235/Viaduct-CLI">Viaduct-CLI</a></strong><br>
  Chuyển đổi Google Chrome extension sang native Safari Web Extension (macOS / iOS) mượt mà, không paywall, không giới hạn.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2013%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0">
  <img src="https://img.shields.io/badge/Architecture-Universal%20(Apple%20Silicon%20%2B%20Intel)-purple" alt="Universal">
  <img src="https://img.shields.io/badge/Auto--Update-Sparkle%202-brightgreen" alt="Sparkle 2">
  <img src="https://img.shields.io/badge/License-MIT%20%2F%20Open%20Source-green" alt="Open Source">
</p>

---

## ✨ Điểm nổi bật (Key Features)

* 🔓 **100% Miễn phí & Mã nguồn mở**: Loại bỏ hoàn toàn hạn chế của bản thương mại (không giới hạn số lượt convert, **không tự xoá extension sau 7 ngày**, không yêu cầu Gumroad key hay subscription).
* 🔄 **Tự động Cập nhật qua Sparkle 2**: Tích hợp framework **Sparkle 2** chuẩn macOS với chữ ký mã hóa **Ed25519** bảo mật cao. Kiểm tra và cập nhật phiên bản mới nhất hoàn toàn tự động chỉ với 1 click.
* 🌉 **Sức mạnh từ Viaduct-CLI**: Tận dụng engine chuyển đổi manifest MV2/MV3, tự động chèn runtime shim cho các API Chrome mà Safari chưa hỗ trợ đầy đủ.
* 📦 **Tự mang Node Runtime**: Ứng dụng tự động tải và đóng gói binary Node độc lập (`Resources/bin/node`), người dùng tải app về là chạy ngay mà không cần cài Node.js trên máy.
* 📥 **Import trực tiếp từ Chromium Browsers**: Tự động quét và chuyển đổi tiện ích đang cài trên **Chrome, Brave, Arc, Edge, Vivaldi, Opera** chỉ với 1 cú click.
* ⚙️ **Đồng bộ Settings**: Tự động chuyển đổi và di chuyển dữ liệu cấu hình `chrome.storage.local` và `storage.sync` sang Safari.
* 🚀 **Kéo - Thả đa định dạng**: Chấp nhận file `.crx`, `.zip`, `.xpi`, thư mục unpacked, hoặc dán trực tiếp đường link Chrome Web Store.
* 🧩 **Nút "Add to Safari" trên Chrome Web Store**: Tích hợp sẵn extension Safari nhỏ gọn giúp bạn duyệt Chrome Web Store và cài thẳng vào Safari.
* 🔄 **Tự động cập nhật Engine**: Tự động kiểm tra và nâng cấp bản mới nhất của `@magicelk235/viaduct` từ npm.

---

## 🛠 Yêu cầu hệ thống (Requirements)

1. **macOS 13.0 (Ventura) trở lên** (Hỗ trợ native cả Apple Silicon `arm64` và Intel `x86_64`).
2. **Xcode đầy đủ**: Cần thiết vì Apple phân phối công cụ `safari-web-extension-packager` và `xcodebuild` đi kèm Xcode.
3. **XcodeGen**: Dùng để sinh project Xcode từ file cấu hình `project.yml`.

---

## 📦 Cài đặt (Installation)

### Cách 1: Tải file `.dmg` đóng gói sẵn (Khuyến nghị)
1. Tải file `Vibeduck.dmg` từ mục Releases.
2. Mở file `.dmg` và kéo `Vibeduck.app` vào thư mục `Applications`.
   *(Giao diện installer được thiết kế với hình nền đồ họa vector / TIFF đa độ phân giải, tự động scale mượt mà và sắc nét trên cả màn hình thường 1x lẫn màn hình Retina 2x)*.
3. Mở **Vibeduck** và bắt đầu convert extension yêu thích sang Safari!

---

## 🚀 Hướng dẫn Build từ Source Code

```bash
# 1. Cài đặt xcodegen (nếu chưa có)
brew install xcodegen

# 2. Clone repository
git clone https://github.com/SmithWinter/viaduct-opengui.git
cd viaduct-opengui

# 3. Sinh Xcode Project, biên dịch và cài đặt vào /Applications
./build.sh
```

File script `./build.sh` sẽ tự động:
- Kiểm tra môi trường Xcode và XcodeGen.
- Tải binary `node` độc lập cho macOS (Universal binary).
- Cấu hình Sparkle 2 framework và mã ký inside-out.
- Build Release và copy ứng dụng vào `/Applications/Vibeduck.app`.

---

## 💿 Hướng dẫn Đóng gói DMG (Scalable HiDPI Background)

Vibeduck đi kèm công cụ tạo đĩa cài đặt DMG native macOS không phụ thuộc công cụ bên thứ ba:

```bash
# Đóng gói file Vibeduck.dmg
./dmg/make-dmg.sh
```

**Đặc điểm của DMG installer:**
- **Background tự scale (Scalable HiDPI Background)**: File `dmg/make-dmg-bg.swift` render cả hai tỉ lệ `@1x` (620x420 @ 72 DPI) và `@2x` (1240x840 @ 144 DPI), sau đó kết hợp thành tệp đa độ phân giải `bg.tiff` (chuẩn Apple resolution-independent bitmap). Finder sẽ tự động chọn độ phân giải tối ưu nhất theo màn hình của người dùng.
- Vị trí biểu tượng `Vibeduck.app` và thư mục `/Applications` được định vị chính xác theo tọa độ thiết kế.
- Tự động nén định dạng `UDZO` tối ưu dung lượng tải về.

---

## ✨ Hướng dẫn Ký và Phát hành Cập nhật (Sparkle Release)

Ứng dụng sử dụng **Sparkle 2** cùng cặp khóa **Ed25519** an toàn:

1. **Build DMG mới**:
   ```bash
   ./build.sh
   ./dmg/make-dmg.sh
   ```

2. **Ký file DMG bằng Ed25519**:
   ```bash
   ./scripts/sign-release.sh Vibeduck.dmg
   ```
   Script sẽ tự động dùng công cụ `sign_update` của Sparkle cùng khóa bí mật trong `sparkle-private-key.txt` để tạo chuỗi chữ ký Ed25519 và in ra cấu hình XML tương ứng.

3. **Cập nhật Feed XML (`appcast.xml`)**:
   - Cập nhật mục `<item>` trong file `appcast.xml` với thẻ `<enclosure>` chứa URL tải file `.dmg`, `sparkle:edSignature`, `length` và số version mới.
   - Đồng bộ nội dung lên GitHub Gist quản lý feed:
     ```
     https://gist.githubusercontent.com/SmithWinter/a1feb9c09b5c4ef563fed202b451f00f/raw/appcast.xml
     ```
   - Ứng dụng người dùng sẽ tự động nhận diện bản cập nhật mới nhất.

---

## 📁 Cấu trúc Thư mục (Project Structure)

```
viaduct-opengui/
├── Sources/                  # Mã nguồn chính của ứng dụng macOS (SwiftUI)
│   ├── App.swift             # App entry point, menu commands, Sparkle update trigger
│   ├── SettingsView.swift    # Giao diện cài đặt và cấu hình cập nhật
│   ├── UserModeView.swift    # Giao diện chính kéo thả và quản lý extensions
│   ├── BrowserImporter.swift # Quét và trích xuất extensions từ Chrome/Arc/Brave/...
│   └── ...
├── VibeduckExtension/        # Safari Web Extension companion ("Add to Safari")
├── dmg/                      # Kịch bản tạo hình nền và đóng gói .dmg
│   ├── make-dmg-bg.swift     # Render background 1x & 2x Retina ra multi-rep TIFF
│   └── make-dmg.sh           # Tạo và layout đĩa DMG với Finder AppleScript
├── scripts/                  # Kịch bản ký chữ ký số phát hành Sparkle
│   └── sign-release.sh
├── project.yml               # Cấu hình XcodeGen
├── build.sh                  # Script tự động hoá build và install
└── appcast.xml               # Sparkle Appcast feed mẫu
```

---

## 🤝 Ghi nhận & Lời cảm ơn (Attribution)

- Engine chuyển đổi cốt lõi bởi [magicelk235/Viaduct-CLI](https://github.com/magicelk235/Viaduct-CLI).
- Giao diện được phát triển và duy trì bởi cộng đồng **Vibeduck**.
