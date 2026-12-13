# Hỏi đáp và sự cố thường gặp

Chương này gom các câu hỏi và lỗi hay gặp khi dùng Agent Duck, và chỉ rõ chỗ
xem chi tiết trong app khi có sự cố.

## 1. Máy thiếu hoặc chưa cấu hình xong Xcode

Convert **không cần Xcode** — app đóng gói sẵn host template và ký bằng `codesign`
có sẵn trong macOS. Xcode chỉ còn một việc: tạo chứng chỉ **Apple Development**.
Vì vậy thẻ Xcode không chặn chuyển đổi; nó chỉ hiện khi bạn đi tạo chứng chỉ (bấm
**"Open Xcode"** ở cảnh báo ký ad-hoc) mà Xcode chưa dùng được
(`showXcodeForCertificate`, `Sources/ConverterViewModel+Xcode.swift:167`; thông điệp
từng trạng thái ở `xcodeMessage` cùng file), với các nút đúng với từng trường hợp
(`main.xcode.*`):

| Trạng thái Xcode | Thẻ lỗi | Nút chính |
|---|---|---|
| Chưa cài (`notInstalled`) | **"Xcode chỉ cần cho chứng chỉ ký"** | **"Cài Xcode (miễn phí)"** (mở App Store) + **"Cài Xcode khác"** (tải từ Apple) |
| Đã cài nhưng macOS đang trỏ Command Line Tools (`notSelected`) | **"macOS chưa được trỏ tới Xcode"** | **"Trỏ macOS tới Xcode"** (hỏi mật khẩu quản trị) |
| Chưa chạy lần đầu / chưa chấp nhận license (`setupIncomplete`) | **"Thiết lập Xcode chưa hoàn tất"** | **"Hoàn tất thiết lập Xcode"** + **"Mở Xcode"** |
| Thiếu thành phần (`installIncomplete`) | **"Bản cài Xcode này chưa đầy đủ"** | **"Cài lại Xcode"** + **"Kiểm tra lại"** |

Các trạng thái đọc từ `CLIRunner.XcodeStatus`
(`Sources/CLIRunner.swift:195-202`). App tự kiểm tra lại mỗi khi bạn chuyển lại
vào app (`recheckXcode`), nên sau khi cài/sửa Xcode chỉ cần bấm lại hoặc focus
vào app. Muốn tạo chứng chỉ mà máy chưa có Xcode, app dẫn bạn qua màn hình **Thiết
lập** bốn bước (xem [cai-dat-va-lan-chay-dau.md](cai-dat-va-lan-chay-dau.md) mục 3);
bạn cũng có thể mở lại màn hình đó bằng **Settings → Chung → "Chạy lại thiết
lập…"**.

## 2. macOS chặn app khi mở lần đầu (Gatekeeper)

Xem hướng dẫn chi tiết ở
[cai-dat-va-lan-chay-dau.md](cai-dat-va-lan-chay-dau.md) mục 2: vào
**System Settings → Privacy & Security → Open Anyway** sau lần mở bị chặn. App hiện được ký bằng chứng chỉ Apple Development, bật hardened
runtime, chưa được Apple notarize — đây là lý do Gatekeeper chặn, và chỉ cần
làm một lần.

## 3. Không ký được extension (lỗi signing)

- **"Chưa có tài khoản Apple trong Xcode"** / **"Xcode chưa cấp chứng chỉ
  ký"**: đăng nhập **Xcode → Settings → Accounts** bằng Apple ID miễn phí, rồi
  tạo chứng chỉ: chọn Apple ID → **Manage Certificates** → **+** → **Apple
  Development**. Đăng nhập System Settings không có tác dụng. Sau đó bấm lại
  trong app. (Copy: `signing.alert.account.*`, `signing.alert.cert.*`;
  `Sources/App.swift` `SigningWarningAlert`.)
- Engine báo `SIGNING_NO_IDENTITY` hoặc `SIGNING_FAILED` (bảng mã lỗi ở
  [docs/specs/engine-contract.md](../specs/engine-contract.md) mục 5): mở Xcode,
  kiểm tra team và chứng chỉ như trên, rồi **"Thử lại"**.
- Nếu app chỉ ký được **ad-hoc**: Safari sẽ tắt extension mỗi khi thoát. Cách
  bật tạm thời (Cài đặt Safari → Nâng cao → Hiển thị tính năng nhà phát triển
  web; Cài đặt → Nhà phát triển → Cho phép phần mở rộng chưa xác thực; rồi
  bật extension ở Cài đặt → Phần mở rộng) nằm trong nút **"Cách bật trong
  Safari"** trên thẻ kết quả. Cách bền vững là tạo chứng chỉ Apple Development
  như trên rồi **"Ký lại"** extension (xem
  [suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md)).

## 4. Safari không nhận extension đã convert

Dấu hiệu: extension không xuất hiện trong **Safari → Settings → Extensions**,
hoặc có dòng **"Chưa bật trong Safari"** trong Settings → Extensions của app.
Cách xử lý:

1. Bật extension trong **Safari → Settings → Extensions** (app đã cài sẵn
   không tự bật; nút **"Mở Cài đặt Safari"** trên thẻ kết quả mở đúng chỗ đó).
2. Nếu vẫn không thấy, mở **Settings → Extensions** trong app, tìm banner
   **"Có extension cần chú ý"** và bấm **"Sửa tất cả"** — app đăng ký lại
   extension với PlugInKit (`pluginkit -a`) và đọc lại Launch Services.
3. Kiểm tra trong sheet **"Chi tiết…"** của extension: mục "PlugInKit" phải là
   **"Đã đăng ký"**.
4. Nếu là nút "Add to Safari" trên Chrome Web Store bị mất: dùng nút cài lại
   trong **Settings → Extensions → "Tích hợp Chrome Web Store"** (xem
   [suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md) mục 4).

## 5. Engine báo lỗi thì đọc ở đâu

Mỗi lượt chuyển đổi, engine (`vibeduck-engine` trong bundle) nói chuyện với app
bằng JSONL và kết thúc bằng một **exit code** và (khi lỗi) một **error code**:

- Exit code: `0` thành công, `1` lỗi engine, `2` lỗi tham số / sai contract,
  `130` bị hủy (`docs/specs/engine-contract.md` mục 6;
  `Engine/Sources/EngineCLI/Runner.swift:5-9`).
- Error code thường gặp (`XCODE_NOT_READY`, `BUILD_FAILED`, `SIGNING_NO_IDENTITY`,
  `SIGNING_FAILED`, `INPUT_NOT_FOUND`, `INPUT_UNREADABLE`, `INPUT_UNSUPPORTED`,
  `MANIFEST_INVALID`, `COMPAT_BLOCKING`, `INSTALL_FAILED`, …): bảng đầy đủ ở
  `docs/specs/engine-contract.md` mục 5 và giải thích theo stage ở
  [docs/runbook/engine.md](../runbook/engine.md) mục 7.

Trong app: ở thẻ **"Chuyển đổi thất bại"** bấm **"Xem chi tiết"** để xem log
của lượt chạy, **"Sao chép nhật ký"** để copy toàn bộ log, và **"Gửi báo lỗi"**
(hoặc **"Báo lỗi"**) để gửi báo cáo — nếu không gửi được, app lưu báo cáo ra
file và cho biết đường dẫn (`report.send.*`). Log của engine in trực tiếp vào
log trong app; app không tự parse prose của engine nữa mà đọc event JSONL
(`Sources/Conversion/EngineEvent.swift`).

## 6. Log, report và dữ liệu của app nằm ở đâu

- **Report của mỗi lượt chuyển đổi**: `~/Library/Application Support/Vibeduck/reports/<yyyyMMdd-HHmmss>-<id>/`
  (file `CONVERSION_REPORT.json`, đường dẫn do engine tính —
  `Engine/Sources/EngineCLI/Runner.swift`). `<id>` là sáu ký tự riêng của lượt chạy:
  convert nhiều extension cùng lúc thì mỗi lượt vẫn có thư mục riêng, không đè lên nhau.
- **Lịch sử chuyển đổi và bản lưu trữ nguồn**: `~/Library/Application
  Support/Vibeduck/` (thư mục con `sources/` lưu source archive của từng
  extension — `Sources/ExtensionUpdater.swift:134`), icon và dữ liệu khác cùng
  thư mục (`AppPaths.supportRoot`, `Sources/Core/AppPaths.swift:37-40`).
- **Thư mục tạm (cache)**: `~/Library/Caches/Vibeduck/` — bản sao tạm khi nhập
  từ trình duyệt, file tải từ store; macOS có thể xóa mục này bất kỳ lúc nào.
- **Xuất gói chẩn đoán**: menu **Help → "Xuất chẩn đoán…"** ghi một file text
  (bạn chọn chỗ lưu) gồm phiên bản app/engine, trạng thái Xcode, team ký, danh
  sách extension + vấn đề, và log đã **khử thông tin cá nhân** (đường dẫn,
  tên tài khoản được thay bằng `<path>`/`<user>` — `LogRedactor`,
  `Sources/Features/Health/DiagnosticsExport.swift`, `LogRedactor.swift`). Menu
  **"Xuất thống kê chuyển đổi…"** xuất số liệu tổng hợp. Cả hai không gửi đi
  đâu cả — chỉ ghi file trên máy bạn.

## 7. Cập nhật (appcast/Sparkle) bị lỗi

- App tự cập nhật qua **Sparkle 2** (chữ ký Ed25519). Feed ở
  `https://raw.githubusercontent.com/SmithWinter/Vibeduck-releases/main/appcast.xml`
  (`SUFeedURL`, `project.yml:100`); DMG của từng bản ở trang releases của repo
  `SmithWinter/Vibeduck-releases`.
- Nếu tự động cập nhật lỗi, bấm **"Kiểm tra cập nhật…"** trong menu ứng dụng
  để kiểm tra tay. Nếu đang bật **"Kênh thử nghiệm"** mà muốn về bản chính
  thức, tắt kênh đó rồi kiểm tra lại.
- App không tự khởi động lại giữa một lượt chuyển đổi đang chạy; bản cập nhật
  đã tải sẽ cài khi app rảnh (hoặc khi thoát).
- Bản **Dev** (bundle id có hậu tố `.dev`) không kiểm tra cập nhật — nếu bấm
  "Kiểm tra cập nhật…" app sẽ báo **"Đã tắt cập nhật trong Agent Duck Dev"**
  (`Sources/Updater.swift`).
- Nếu Sparkle báo lỗi xác minh chữ ký hoặc feed: tải DMG thủ công từ trang
  releases và cài đè vào Applications (mục 1 của
  [cai-dat-va-lan-chay-dau.md](cai-dat-va-lan-chay-dau.md)).

## 8. Câu hỏi nhanh

**Hỏi: Extension của tôi dùng `chrome.storage.sync`, có mang sang không?**
Có — cả `storage.local` và `storage.sync` được đọc từ profile trình duyệt và
mang sang bản Safari, trừ khi bản chụp quá 5 MB (xem
[convert-extension.md](convert-extension.md) mục 2).

**Hỏi: Convert có cần mạng không?**
Không, trừ khi bạn dán link/tải từ Chrome Web Store. Engine chạy offline.

**Hỏi: Tôi có thể chuyển extension nạp dạng unpacked (Load unpacked)?**
Có — khi nhập từ trình duyệt, các extension dạng thư mục được nhận diện và
chuyển như thường.

**Hỏi: Extension từ Edge/Opera có nút "Add to Safari" không?**
Không — hai trình duyệt này dùng store riêng, mã extension có thể không tồn tại
trên Chrome Web Store. Dùng **"Nhập từ trình duyệt…"** để chuyển chúng.

**Hỏi: Xóa app Agent Duck thì extension đã chuyển đổi có bị xóa không?**
Không — các app extension đã cài nằm trong `/Applications` và vẫn trong Safari.
Muốn gỡ từng extension, dùng **"Gỡ bỏ"** trong Settings → Extensions (xem
[suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md) mục 5). Nếu bạn xóa app
rồi cài lại mà lịch sử bị mất, app tự nhận diện lại các extension đang cài từ
`/Applications` và `~/Applications` (`ExtensionRecovery`,
`Sources/Features/Shared/ExtensionRecovery.swift:60-66`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong thư mục gốc của repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Bảng exit code của engine đúng như đã trích dẫn.
sed -n '5,10p' Engine/Sources/EngineCLI/Runner.swift    # 0/1/2/130 (case cancelled = 130)
grep -n "SIGNING_NO_IDENTITY\|SIGNING_FAILED\|XCODE_NOT_READY\|COMPAT_BLOCKING" docs/specs/engine-contract.md | head -4

# 2. Bảng error code và runbook tồn tại ở đúng đường dẫn đã liên kết.
ls docs/specs/engine-contract.md docs/runbook/engine.md

# 3. Feed cập nhật (appcast) đúng như trích dẫn.
grep -n "SUFeedURL" project.yml   # 100

# 4. Vị trí report/lịch sử đúng như mô tả.
grep -n 'appendingPathComponent("reports"' Engine/Sources/EngineCLI/Runner.swift
sed -n '37,40p' Sources/Core/AppPaths.swift    # supportRoot: ~/Library/Application Support/<folder>
grep -n 'appendingPathComponent("sources"' Sources/ExtensionUpdater.swift   # 134

# 5. Các nút/ô của thẻ chứng chỉ Xcode và menu Help đúng như đã trích dẫn.
for k in main.xcode.required.title main.xcode.install.button main.xcode.point.button \
         main.xcode.finish.button main.xcode.reinstall.button main.xcode.recheck.button \
         signing.alert.account.title signing.alert.cert.title signing.alert.convert_anyway \
         main.failed.details.show main.failed.copy_log report.send.button \
         help.menu.export_diagnostics help.menu.export_stats help.menu.troubleshooting \
         updates.dev_off.title; do
  grep -rq "\"$k\"" Resources/Localization/copy/ || echo "THIẾU: $k"
done; echo "đã kiểm các key"
grep -n "enum XcodeStatus" Sources/CLIRunner.swift   # 195
python3 -I scripts/gen-copy.py --check   # exit 0

# 6. Localizable.strings có bản dịch các câu trích dẫn từ String(localized:).
grep -n '"This extension won'"'"'t work in Safari"' Resources/Localization/vi.lproj/Localizable.strings
```
