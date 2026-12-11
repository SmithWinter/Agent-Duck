# Cài đặt và lần chạy đầu

Chương này hướng dẫn tải, cài và mở app Agent Duck lần đầu tiên: xử lý cảnh báo
Gatekeeper của macOS, chuẩn bị chứng chỉ ký (Xcode chỉ cần cho bước này), và nâng
cấp từ một bản cũ đã cài.

## 1. Tải và cài đặt

1. Tải file DMG mới nhất tại trang releases công khai:
   `https://github.com/SmithWinter/Vibeduck-releases/releases/latest` — file có dạng
   `Agent-Duck-<phiên-bản>.dmg`.
2. Mở DMG vừa tải, kéo **Vibeduck** vào thư mục **Applications**.
3. Mở Vibeduck từ Applications (hoặc Spotlight). Lần mở đầu sẽ hỏi và hướng dẫn
   các bước chuẩn bị ở mục 3 bên dưới.

App chạy trên **macOS 15 trở lên**, cả Apple Silicon lẫn Intel (bản universal).
App hiện được ký bằng chứng chỉ **Apple Development** và bật hardened runtime,
nhưng **chưa được Apple notarize** — vì vậy macOS sẽ chặn lần mở đầu tiên; xử lý
ngay ở mục 2.

## 2. macOS báo không thể xác minh (Gatekeeper)

Vì app chưa qua notarize, Gatekeeper chặn lần mở đầu tiên sau khi tải DMG. Làm
**một lần** là xong:

- **macOS 15 trở lên:** bấm đúp Vibeduck. Khi bị chặn, vào
  **System Settings → Privacy & Security**, kéo xuống mục bảo mật, bấm
  **Open Anyway** và xác nhận bằng mật khẩu hoặc Touch ID. Nút này chỉ hiện sau
  khi bạn đã thử mở app một lần và bị chặn.

## 3. Chuẩn bị Apple ID và Xcode (tuỳ chọn — chỉ để ký paid)

Convert **không cần Xcode**: app đóng gói sẵn một host template đã build, rồi ký
bằng `codesign` có sẵn trong macOS. Xcode chỉ cần một lần, cho bước tạo chứng chỉ
**Apple Development**: có chứng chỉ thì extension được ký bằng team của bạn, không
có thì app ký ad-hoc và Safari chỉ tải extension khi bạn bật **Cho phép phần mở
rộng chưa xác thực**. Máy chưa có Xcode vẫn chuyển đổi được ngay, bỏ qua mục này.

Lần đầu mở app (khi chưa có lịch sử chuyển đổi nào), app tự hiện màn hình thiết
lập **"Chào mừng đến với Agent Duck"** với bốn bước
(`Sources/Features/Setup/SetupFlow.swift:12-16`):

1. **Công cụ lập trình Xcode** — chỉ cần khi bạn muốn tạo chứng chỉ ký. Nếu máy
   chưa có Xcode, bấm **"Tải Xcode"** (mở trang App Store) hoặc **"Cài Xcode
   khác"** (tải từ trang developer của Apple). Nếu Xcode đã có nhưng macOS đang
   trỏ vào Command Line Tools, bấm **"Trỏ macOS tới Xcode"** (hỏi mật khẩu quản
   trị). Nếu Xcode chưa chạy lần đầu, bấm **"Hoàn tất thiết lập Xcode"**. Không
   làm bước này cũng chuyển đổi được, chỉ là ký ad-hoc.
2. **Tài khoản Apple (miễn phí)** — đăng nhập trong **Xcode → Settings →
   Accounts** bằng bất kỳ Apple ID miễn phí nào. Đây không phải đăng nhập
   System Settings. Xcode chỉ cấp chứng chỉ ký **Apple Development** khi bạn tự
   yêu cầu: chọn Apple ID → **Manage Certificates** → **+** → **Apple Development**.
   Nên làm bước này để extension được ký đàng hoàng thay vì ad-hoc (xem mục 5
   của [suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md)).
3. **Quyền truy cập toàn bộ ổ đĩa** — chỉ hiện khi máy có trình duyệt Chromium;
   cần để app đọc danh sách extension và cài đặt đã lưu của trình duyệt (bật
   trong System Settings → Privacy & Security → Full Disk Access).
4. **Extension cho Safari** — bật **Agent Duck Extension** trong
   **Safari → Settings → Extensions** để có nút "Add to Safari" trên Chrome Web
   Store (xem [convert-extension.md](convert-extension.md) mục 3).

Bạn có thể chạy lại màn hình này bất kỳ lúc nào qua
**Settings → Chung → "Thiết lập & Cấu hình" → "Chạy lại thiết lập…"**.

Sau khi xong các bước, app hiện màn hình chào **"Sẵn sàng khi bạn cần"**. Người
cài mới sẽ thấy thêm cửa sổ **"Hướng dẫn sử dụng…"**; người nâng cấp từ bản cũ
thấy **"Có gì mới trong Agent Duck"** (mỗi major một lần)
(`Sources/Features/Intro/IntroDecision.swift:30-75`). Cả hai đều mở lại được từ
menu của app trong thanh menu.

## 4. Lần chạy đầu tiên

- App sống trên **thanh menu** (icon vịt ở góc phải màn hình); bấm vào đó để mở
  menu, chọn **"Mở Agent Duck"** để hiện cửa sổ chính. Đóng cửa sổ không tắt
  app — app vẫn chạy nền để theo dõi sức khoẻ extension.
- Cửa sổ chính có một thẻ lớn ở giữa: **"Chọn hoặc kéo thả extension"**, hỗ trợ
  tệp `.crx`, `.zip`, `.xpi` hoặc thư mục extension đã giải nén. Thả extension
  đầu tiên vào đó để bắt đầu (xem [convert-extension.md](convert-extension.md)).
- Thanh dưới cùng của cửa sổ cho biết engine (`Engine <phiên-bản>`), trạng
  thái Xcode (**"Xcode sẵn sàng"** / **"Xcode cần chú ý"**) và team ký
  (**"Đã có team Apple"** / **"Chưa có tài khoản Apple"**)
  (`Sources/Features/Main/MainDashboard.swift:44-68`).

## 5. Nâng cấp từ bản cũ

- **Đang dùng Agent Duck 1.5 trở lên:** mở app, chọn **"Kiểm tra cập nhật…"**
  trong menu ứng dụng (hoặc menu ở thanh menu). App tự kiểm tra, tải và cài bản
  mới qua Sparkle; bản cập nhật chính là file DMG ở trang releases. App không
  tự relaunch giữa một lượt chuyển đổi đang chạy.
- **Đang dùng bản cũ 1.4.0 (Viaduct OpenGUI):** Sparkle của bản cũ sẽ báo có bản
  mới kèm link tải DMG. Tải DMG về **cài tay một lần** (kéo vào Applications,
  rồi mở theo mục 2 nếu bị Gatekeeper chặn). Khi chạy lần đầu, app tự mang
  toàn bộ cài đặt và lịch sử chuyển đổi từ bản cũ sang
  (`LegacyMigration.run()` chạy trước khi đọc bất kỳ cài đặt nào,
  `Sources/App.swift177`, chi tiết ở `Sources/Features/Migration/LegacyMigration.swift:19`),
  dọn bản app cũ vào Thùng rác và gỡ đăng ký extension cũ với Safari. Sau đó
  bật **Agent Duck Extension** trong **Safari → Settings → Extensions**.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong thư mục gốc của repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Trang tải DMG và yêu cầu macOS 15 trong README gốc vẫn đúng như đã trích dẫn.
grep -n "Vibeduck-releases/releases/latest" README.md
grep -n 'macOS: "15.0"' project.yml

# 2. Ở gốc repo khẳng định trạng thái thật: app chỉ bật hardened runtime, chưa qua notarize.
grep -n "ENABLE_HARDENED_RUNTIME" project.yml            # kỳ vọng: YES cho app và appex
grep -n "Notarize: chưa" README.md                        # khẳng định trạng thái thật

# 3. Bốn bước thiết lập đầu đúng như mô tả.
sed -n '12,16p' Sources/Features/Setup/SetupFlow.swift    # enum Step: xcode, appleAccount, diskAccess, storeButton

# 4. Migration từ bản cũ chạy trước mọi đọc cài đặt, ở đúng chỗ đã trích dẫn.
sed -n '175p' Sources/App.swift                           # LegacyMigration.run()
sed -n '19,21p' Sources/Features/Migration/LegacyMigration.swift   # static func run()

# 5. Chuỗi giao diện trích dẫn ("Kiểm tra cập nhật…", thẻ thả, thanh trạng thái) có trong bảng copy tiếng Việt.
grep -c '"menubar.menu.check_updates"' Resources/Localization/copy/copy.json      # kỳ vọng: 1
grep -c '"main.drop.idle.title"' Resources/Localization/copy/copy.json           # kỳ vọng: 1
grep -c '"main.status.xcode_ready"' Resources/Localization/copy/copy-main.json   # kỳ vọng: 1
python3 -I scripts/gen-copy.py --check                    # hai bảng ngôn ngữ khớp nhau, exit 0

# 6. Link menu App Store của Xcode đúng như trong code.
grep -n "id497799835" Sources/ConverterViewModel+Xcode.swift
```
