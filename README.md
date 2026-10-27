<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Viaduct OpenGUI Icon">
</p>

<h1 align="center">Viaduct OpenGUI</h1>

<p align="center">
  <strong>100% Free & Open-Source native macOS GUI for <a href="https://github.com/magicelk235/Viaduct-CLI">Viaduct-CLI</a></strong><br>
  Convert Google Chrome extensions into native Safari Web Extensions (macOS / iOS) with zero paywalls.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2013%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-6.0-orange" alt="Swift 6.0">
  <img src="https://img.shields.io/badge/Architecture-Universal%20(Apple%20Silicon%20%2B%20Intel)-purple" alt="Universal">
  <img src="https://img.shields.io/badge/License-MIT%20%2F%20Open%20Source-green" alt="Open Source">
</p>

---

## ✨ Điểm nổi bật (Key Features)

* 🔓 **100% Miễn phí & Mã nguồn mở**: Loại bỏ hoàn toàn hạn chế của bản thương mại (không giới hạn số lượt convert, **không tự xoá extension sau 7 ngày**, không yêu cầu Gumroad key).
* 🌉 **Sức mạnh từ Viaduct-CLI**: Tận dụng engine chuyển đổi manifest MV2/MV3, tự động chèn runtime shim cho các API Chrome mà Safari chưa hỗ trợ.
* 📦 **Tự mang Node Runtime**: Ứng dụng tự động tải và đóng gói binary Node độc lập (`Resources/bin/node`), người dùng cuối tải app về là chạy ngay mà không cần cài Node.js.
* 📥 **Import trực tiếp từ Chromium Browsers**: Quét và chuyển đổi tiện ích đang cài trên **Chrome, Brave, Arc, Edge, Vivaldi, Opera** chỉ với 1 cú click.
* ⚙️ **Đồng bộ Settings**: Tự động chuyển `chrome.storage.local` và `storage.sync` sang Safari.
* 🚀 **Kéo - Thả đa định dạng**: Chấp nhận `.crx`, `.zip`, `.xpi`, thư mục unpacked, hoặc dán trực tiếp đường link Chrome Web Store.
* 🧩 **Nút "Add to Safari" trên Chrome Web Store**: Tích hợp extension Safari nhỏ gọn giúp bạn duyệt Chrome Web Store và cài thẳng vào Safari.
* 🔄 **Tự động cập nhật Engine**: Tự động kiểm tra và cập nhật bản mới nhất của `@magicelk235/viaduct` từ npm.

---

## 🛠 Yêu cầu hệ thống (Requirements)

1. **macOS 13.0 (Ventura) trở lên** (Hỗ trợ cả Apple Silicon `arm64` và Intel `x86_64`).
2. **Xcode đầy đủ**: Cần thiết vì Apple chỉ phân phối công cụ `safari-web-extension-packager` và `xcodebuild` đi kèm Xcode.
3. **XcodeGen**: Dùng để sinh project Xcode từ file cấu hình `project.yml`.

---

## 🚀 Hướng dẫn Build từ Source

```bash
# 1. Cài đặt xcodegen (nếu chưa có)
brew install xcodegen

# 2. Clone repository
git clone https://github.com/SmithWinter/viaduct-opengui.git
cd viaduct-opengui

# 3. Sinh Xcode Project và Build
./build.sh
```

Hoặc mở trực tiếp file `ViaductOpenGUI.xcodeproj` bằng Xcode sau khi chạy `xcodegen generate`.

---

## 🤝 Ghi nhận & Lời cảm ơn (Attribution)

- Engine chuyển đổi cốt lõi bởi [magicelk235/Viaduct-CLI](https://github.com/magicelk235/Viaduct-CLI).
- Giao diện được phát triển lại hoàn toàn mở bởi cộng đồng **Viaduct OpenGUI**.
