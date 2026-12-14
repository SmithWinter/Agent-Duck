# Sức khoẻ, ký lại và gỡ cài

Chương này giải thích cách app tự phát hiện extension đã chuyển đổi bị lỗi trong
Safari (mất sandbox, hỏng chữ ký, Safari "quên"), cách sửa bằng một nút, cách ký
lại (re-sign) bằng chứng chỉ Apple, và cách gỡ sạch một extension.

## 1. App tự khám sức khoẻ extension

App quét lại mọi extension đã cài vào lúc mở app (trễ 20 giây cho cửa sổ kịp
lên) và **mỗi 6 giờ** một lần (`ExtensionHealthMonitor`,
`Sources/Features/Health/ExtensionHealthMonitor.swift:61-63,137-176`). Mỗi app `.app`
đã chuyển đổi được kiểm theo các trạng thái sau:

| Trạng thái | Ý nghĩa | Pill trong Settings |
|---|---|---|
| `ok` | Đã ký bằng team Apple, đủ sandbox, Safari biết đến | **"Đạt chuẩn"** |
| `adHoc` | Ký ad-hoc (không có chứng chỉ Apple) — Safari **tắt mỗi khi thoát** | **"Chưa ký bằng tài khoản Apple"** |
| `missingSandbox` | Chữ ký bị mất entitlement sandbox — Safari ẩn extension | **"Cần ký lại"** |
| `invalidSignature` / `unsigned` | Chữ ký không còn khớp hoặc mất hẳn | **"Cần ký lại"** |
| `notRegistered` | Chữ ký tốt nhưng Safari không liệt kê (đăng ký PlugInKit bị mất) | **"Chưa bật trong Safari"** |
| `native` | Extension gốc của Safari (bundle id không phải `com.agentduck.`/`com.vibeduck.`/`com.viaduct.`) — không phải lỗi, không ký lại được | **"Bản gốc"** |

Bảng trên khớp với enum `ExtensionResigner.Health`
(`Sources/Features/Resign/ExtensionResigner.swift:11-30`) và các pill
`settings.extensions.status.*`.

App cũng tự nhận ra khi bạn xoá một `.app` đã chuyển đổi **bằng tay ngoài app**
(ví dụ kéo vào Thùng rác trong Finder). Đây không phải lỗi nên không nằm trong
bảng trên: record **ở lại** lịch sử với pill trung tính **"Đã gỡ ngoài app"**
(`settings.extensions.status.removed`), dòng phụ **"Không còn trên máy"** ở
Settings và **"Đã gỡ ngoài app · <thời gian>"** ở danh sách gần đây; mở
**Chi tiết…** vẫn thấy đường dẫn cũ của app. App đăng một thông báo riêng
("1 extension đã bị gỡ" / "%d extension đã bị gỡ"), bấm vào mở Settings →
Extensions. Không có chấm đỏ trên thanh menu, không có banner "Có extension cần
chú ý", và extension đó không vào "Sửa tất cả": không còn gì trên đĩa để sửa.
Ba mốc phát hiện là watcher thư mục cài (khoảng 1–2 giây), quét khi app được
kích hoạt lại (tối đa 10 giây một lần) và chu kỳ 6 giờ; lần quét đầu chỉ giữ lại
chờ xác nhận, nên app vừa được kéo từ `~/Applications` sang `/Applications`
không bị báo nhầm là đã xoá. Record **không** tự biến mất: bạn chọn **Chuyển
đổi lại** (nếu bản nguồn còn) hoặc **Gỡ bỏ** để dọn khỏi lịch sử. Tự cập nhật
Chrome Web Store cũng bỏ qua record đã mất app, nên app đã xoá không bị build
lại sau lưng bạn (`ExtensionUpdater.dueForUpdateCheck`).

Khi phát hiện vấn đề **mới**, app báo ba cách cùng lúc: một **thông báo** của
hệ thống ("1 extension cần chú ý" / "%d extension cần chú ý"), một **chấm đỏ**
trên icon ở thanh menu (dòng trạng thái chuyển thành **"Có extension cần chú
ý"**), và một **banner trên Settings → Extensions**: **"Có extension cần chú
ý (%d)"** kèm nút **"Sửa tất cả"**. Bấm vào mục cần chú ý trong menu thanh
menu cũng mở thẳng trang Extensions (`StatusItemController.makeMenu`,
`Sources/Features/Shared/StatusItemController.swift:85-105`).

## 2. Sửa tất cả (Fix All) và ký lại từng extension

- **"Sửa tất cả"** sửa lần lượt từng extension bị gắn cờ: loại `notRegistered`
  thì **đăng ký lại** với Safari (`pluginkit -a` + đọc lại Launch Services), các
  loại còn lại thì **ký lại** (`fixAll`, `Sources/Features/Health/BulkActions.swift:196-224`).
- **"Ký lại"** ở menu ba chấm của từng dòng, hoặc **"Ký lại extension"** trong
  sheet **"Chi tiết…"** (`Sources/SettingsView.swift:143`), hoặc **"Ký lại tất cả"**
  ở đầu danh sách (`resignAll`, `Sources/SettingsView.swift:616`).

Quá trình ký lại (`ExtensionResigner.resign`,
`Sources/Features/Resign/ExtensionResigner.swift:83-163`): app sao chép cả `.app`
ra chỗ tạm, gỡ thuộc tính mở rộng, ký **từng `.appex` trước rồi mới tới app**
(theo thứ tự inside-out), **giữ nguyên entitlements** (nếu thiếu sandbox thì bổ
sung bộ entitlements Safari cần), verify sâu, rồi thay nguyên khối app cũ bằng
app mới và đăng ký lại với PlugInKit. Ký bằng **chứng chỉ Apple Development**
trong keychain; nếu máy không có chứng chỉ nào thì ký **ad-hoc** và app sẽ nói
rõ: **"Signed ad-hoc: no Apple Development certificate found…"** (bản Việt trong
`ResignReport.adHocNotice`).

> **Vì sao ad-hoc lại phiền:** Safari tắt mọi extension ad-hoc mỗi khi thoát.
  Muốn Safari tải bản ad-hoc, cần bật trong Safari: **Cài đặt → Nâng cao →
  "Hiển thị các tính năng cho nhà phát triển web"** và **Cài đặt → Nhà phát
  triển → "Cho phép phần mở rộng chưa xác thực"**, rồi bật extension ở **Cài
  đặt → Phần mở rộng**. Hướng dẫn này cũng có sẵn trong app qua nút **"Cách
  bật trong Safari"** trên thẻ kết quả khi bản chuyển đổi ra ad-hoc
  (`Sources/Features/Main/AdHocGuideSheet.swift:6`).

## 3. Cảnh báo chứng chỉ sắp hết hạn

App theo dõi chứng chỉ **Apple Development** trong keychain và cảnh báo khi
còn **30 ngày** (`warningWindow`,
`Sources/Features/Health/CertificateExpiryMonitor.swift:25`): một thông báo mỗi
ngày ("Chứng chỉ Apple Development của bạn hết hạn sau %d ngày"), một banner ở
Settings → Chung, và một sheet khi vào Settings với nút mở Xcode để gia hạn.
Khi hết hạn: **"Chứng chỉ Apple Development của bạn đã hết hạn ngày %@"** — lúc
này ký lại sẽ ra ad-hoc. Khi phát hiện một **chứng chỉ mới** (đã gia hạn), app
báo **"Đã tìm thấy chứng chỉ mới"** và đề nghị **"Ký lại tất cả"** để toàn bộ
extension mang chữ ký mới (`cert.renewed.*`,
`CertificateExpiryMonitor.rememberCertificate`).

## 4. Safari "quên" extension đã chuyển đổi

Nếu Safari không liệt kê một extension đã cài (trạng thái `notRegistered`), dùng
**"Sửa tất cả"** hoặc đăng ký lại từng extension. Riêng **extension của chính
app** (nút "Add to Safari" trên Chrome Web Store) có cách cài lại riêng: trong
**Settings → Extensions → "Tích hợp Chrome Web Store"**, dùng nút **quay lại**
(cạnh dòng "Dùng khi nút Add to Safari biến mất…") — app đăng ký lại `.appex`
đi kèm app bằng PlugInKit, dọn đăng ký cũ, rồi mở **Cài đặt Safari → Phần mở
rộng** để bạn bật lại (`SafariExtensionReinstaller.reinstall`,
`Sources/Features/StoreButton/SafariExtensionReinstaller.swift:18-21`, và nút ở
`Sources/SettingsView.swift:572`, gọi `bulk.reinstallSafariExtension()`).

## 5. Gỡ sạch một extension

Trong **Settings → Extensions**, menu ba chấm của một dòng → **"Gỡ bỏ"**, xác
nhận ở sheet **"Gỡ bỏ '%@'?"**. Sau một cửa sổ có thể **Hoàn tác** (undo), app sẽ:

- chuyển file `.app` đã cài của extension vào **Thùng rác** (app biến mất khỏi thư mục
  cài ngay, vẫn lấy lại được từ Thùng rác),
- xóa **bản lưu trữ nguồn** (source archive) trong
  `~/Library/Application Support/Vibeduck/sources`, để tính năng tự cập nhật
  không build lại app đã gỡ,
- xóa bản ghi khỏi lịch sử và icon của nó
  (`ConversionHistory.remove` / `removeImmediately`,
  `Sources/ConversionHistory.swift:527,753`).

Mục đăng nhập (login item) của app tự được thêm hoặc gỡ theo trạng thái bật
tắt **"Hàng tuần kiểm tra Chrome Web Store xem có bản mới không"**
(`syncLoginItem`, `Sources/ConverterViewModel+Lifecycle.swift:99-112`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong thư mục gốc của repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Năm trạng thái sức khoẻ đúng enum trong code.
sed -n '11,18p' Sources/Features/Resign/ExtensionResigner.swift

# 2. Chu kỳ quét: lúc launch trễ 20s, lặp mỗi 6h; watcher 1,5s; kích hoạt tối đa 10s/lần.
sed -n '61,78p' Sources/Features/Health/ExtensionHealthMonitor.swift
# interval = 6*3600, launchDelay = 20s, watcherDelay = 1.5s, activationThrottle = 10
grep -n "func scanOnActivation\|final class InstallFolderWatcher" Sources/Features/Health/ExtensionHealthMonitor.swift Sources/Features/Health/InstallFolderWatcher.swift

# 3. Cửa sổ cảnh báo chứng chỉ là 30 ngày.
grep -n "warningWindow" Sources/Features/Health/CertificateExpiryMonitor.swift   # 30 * 86_400

# 4. Các hàm hành động loạt đã trích dẫn có trong BulkActions.
grep -n "func fixAll\|func resignAll\|func resignOne\|func reinstallSafariExtension" Sources/Features/Health/BulkActions.swift
# phải ra lần lượt theo thứ tự trong file: :305 (resignOne), :345 (resignAll), :390 (fixAll), :508 (reinstallSafariExtension)

# 5. Gỡ cài trong app đưa app vào Thùng rác, bỏ bản lưu trữ và bản ghi lịch sử; app bị
#    xoá ngoài app thì record ở lại (recoverMoved chỉ trỏ lại đường dẫn khi app được di chuyển).
sed -n '566,583p' Sources/ConversionHistory.swift
grep -n "func recoverMoved" Sources/ConversionHistory.swift   # :396
grep -n "@Published private(set) var removed" Sources/Features/Health/ExtensionHealthMonitor.swift   # :51

# 6. Chuỗi giao diện đã trích dẫn có trong bảng copy tiếng Việt.
for k in settings.extensions.health.fix_all settings.extensions.health.banner.count \
         settings.extensions.status.healthy settings.extensions.status.needs_resign \
         settings.extensions.status.unregistered settings.extensions.status.adhoc \
         settings.extensions.list.resign_all health.notify.headline_many \
         cert.expiry.headline_days cert.renewed.headline menubar.status.needs_attention \
         settings.uninstall.headline adhoc.guide.step2 \
         settings.extensions.status.removed settings.extensions.row.removed \
         extension.detail.removed_note main.recent.removed_short \
         health.notify.removed.headline_one health.notify.removed.headline_many \
         health.notify.removed.body_one; do
  grep -rq "\"$k\"" Resources/Localization/copy/ || echo "THIẾU: $k"
done; echo "đã kiểm các key"
python3 -I scripts/gen-copy.py --check   # exit 0

# 7. Đăng ký lại extension của app bằng pluginkit, đúng như mô tả.
grep -n 'pluginkit, \["-r", appex\]\|pluginkit, \["-a", appex\]' Sources/Features/StoreButton/SafariExtensionReinstaller.swift   # kỳ vọng: thấy cả -r và -a (dòng 41-42)
```
