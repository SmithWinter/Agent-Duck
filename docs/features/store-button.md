# StoreButton — nút "Add to Safari" trên Chrome Web Store

App đi kèm một extension Safari nhỏ chỉ để đặt nút **"Add to Safari"** lên các
trang Chrome Web Store. Safari ship extension này ở trạng thái tắt, nên app phải
hỏi người dùng bật nó một lần trong Cài đặt Safari, và có thể cài lại
(re-register) extension nếu Safari quên nó. Code ở `Sources/Features/StoreButton/`
cùng với `Sources/StoreButton.swift` ở gốc `Sources/`.

## Người dùng thấy gì

1. Ở màn hình chính, khi extension chưa bật (không có heartbeat tươi), một sheet
   hiện **một lần** với tiêu đề "Kích hoạt Agent Duck trong extension Safari"
   (`Resources/Localization/copy/copy.json:1272`), thân bài giải thích phải bật
   extension trong Cài đặt Safari (`copy-sheets.json:362`), ba bước "Mở Cài đặt
   Safari (⌘,)" / "Chọn thẻ Phần mở rộng" / "Tích vào ô bên cạnh Agent Duck
   Extension", và hai nút "Mở Cài đặt Safari" (mở thẳng hàng của extension trong
   Cài đặt Safari) và "Đã hiểu" (`StoreButtonPromptSheet.swift:17-69`). Bấm "Đã
   hiểu" ghi cờ `storeButtonPromptSeen` để không hiện lại
   (`Sources/UserModeView.swift:37`, `:147`); nếu heartbeat đến trong lúc sheet
   đang mở (người dùng vừa bật trong Safari) thì sheet tự đóng
   (`UserModeView.swift:142-143`). Khi một lần convert bắt đầu, sheet cũng tự ẩn
   nhưng **không** bị đánh dấu đã xem (`:131`).
2. Trong Cài đặt, hàng "Tích hợp Chrome Web Store"
   (`Resources/Localization/copy/copy.json:402`) cho biết "Đang bật" / "Đã tắt"
   (`copy.json:932` và mục `status_off` lân cận), với các nút "Bật trong Safari",
   "Mở Chrome Web Store" và "Cài lại Extension Safari" (`copy.json:422`, giải thích
   `settings.extensions.store_button.reinstall_hint` ở `copy-settings.json:182`).
   Nút "Cài lại Extension Safari" ở `Sources/SettingsView.swift:562` gọi
   `BulkActions.reinstallSafariExtension` (`Sources/Features/Health/BulkActions.swift:508`),
   nơi chạy `SafariExtensionReinstaller.reinstall` (`:512`) rồi mở Cài đặt Safari;
   nếu có bước lỗi thì hiện alert "Không thể cài lại extension Safari"
   (`Localizable.strings:67`, `SafariExtensionReinstaller.swift:115`).
   điều kiện hiện sheet lần đầu: `!storePromptSeen && !StoreButton.isEnabled &&
   vm.phase == .idle` (`UserModeView.swift:81`).
3. Ở luồng setup lần đầu, bước "Extension cho Safari" có nút "Bật trong Safari"
   mở thẳng Cài đặt Safari (`Sources/Features/Setup/SetupView.swift:352`, `:521-522`)
   — xem thêm [setup.md](setup.md).

Cách phát hiện extension đang bật là **heartbeat**, không phải
`SFSafariExtensionManager`: API đó trả `SFErrorNoExtensionFound` cho đúng appex
web extension này dù Safari chạy tốt, nên worker của appex gửi một tin "hello"
qua distributed notification mỗi lần Safari khởi động nó (chỉ khi extension đang
bật), app stamp `storeButtonLastSeen` và coi là bật nếu heartbeat tươi trong 7
ngày (`Sources/StoreButton.swift:25`, `:38`, `:43`, `:35`; comment giải thích ở
`:8-13`). App lắng nghe và stamp ở `Sources/ConverterViewModel.swift:244-248`, đọc
lại khi nhân viên không bận ở `Sources/ConverterViewModel+Lifecycle.swift:28-30`.

## File chính

| File | Vai trò |
|---|---|
| `Sources/StoreButton.swift:17` | `identifier` (bundle id của appex = bundle id app + `.Extension`), `aliveNote` ở `:25`, `markAlive()` ở `:38`, `isEnabled` ở `:43`, `freshness` 7 ngày ở `:35`, `openSafariSettings()` ở `:50` (mở hàng extension trong Cài đặt Safari), `openWebStore()` ở `:57` (mở Chrome Web Store bằng Safari, không phải trình duyệt mặc định) |
| `Sources/Features/StoreButton/StoreButtonPromptSheet.swift:10` | Sheet một lần: `body` ở `:17` dựng headline/body/3 bước/2 nút từ các key `store.prompt.*`; `dismiss` do caller ghi cờ không hiện lại |
| `Sources/Features/StoreButton/SafariExtensionReinstaller.swift:18` | `reinstall(appPath:)` chạy off-main: `reinstallBlocking` ở `:25` liệt kê `.appex` trong `Contents/PlugIns`, `pluginkit -r` rồi `-a` từng cái, `pluginkit -e use`, `lsregister -f -R -trusted` cho app, rồi dọn đăng ký cũ của bản cũ (`legacyIdentifier` ở `:14`, best-effort, bỏ qua đường dẫn trùng appex vừa add ở `:65-67`); trả về danh sách lỗi, `showFailures` ở `:115` hiện alert |

## Trạng thái hiện tại

- Xong: heartbeat, sheet một lần, hàng trong Cài đặt, và reinstall đều đang chạy
  trong app. Không có phần nào bị tắt.
- `SafariExtensionReinstaller` dọn đăng ký extension của bản cũ 1.4.0 (xem
  [migration.md](migration.md)) nhưng chỉ best-effort: một bản đăng ký cũ không
  gỡ được không làm reinstall báo lỗi (`SafariExtensionReinstaller.swift:65-67`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 2 file của feature, cộng file StoreButton ở gốc Sources/.
ls Sources/Features/StoreButton    # SafariExtensionReinstaller.swift, StoreButtonPromptSheet.swift
ls Sources/StoreButton.swift       # tồn tại

# 2. Các mốc chính của StoreButton.
grep -n "static var identifier\|static var aliveNote\|static func markAlive\|static var isEnabled\|static func openSafariSettings" Sources/StoreButton.swift
# kỳ vọng lần lượt: :17, :25, :38, :43, :50

# 3. Caller của sheet và của reinstall.
grep -n "StoreButtonPromptSheet" Sources/UserModeView.swift          # :146
grep -n "SafariExtensionReinstaller.reinstall" Sources/Features/Health/BulkActions.swift   # :512

# 4. Lắng nghe heartbeat trong ConverterViewModel.
grep -n "StoreButton.aliveNote\|StoreButton.markAlive" Sources/ConverterViewModel.swift   # :264, :267

# 5. Chuỗi giao diện khớp với bảng copy.
grep -n '"store.prompt.headline"' Resources/Localization/copy/copy.json        # :1272
grep -n '"store.prompt.body"' Resources/Localization/copy/copy-sheets.json     # :642
grep -n '"settings.extensions.store_button.title"' Resources/Localization/copy/copy.json    # :402
grep -n '"settings.extensions.store_button.reinstall"' Resources/Localization/copy/copy.json # :422
grep -n "Couldn't reinstall the Safari extension" Resources/Localization/vi.lproj/Localizable.strings   # :67
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (586 keys)"

# 6. Reinstaller vẫn dùng pluginkit và lsregister với timeout 60 giây.
grep -n "pluginkit\|lsregister\|commandTimeout" Sources/Features/StoreButton/SafariExtensionReinstaller.swift
# kỳ vọng có các dòng khai báo ở :8-9 và :96
```

Nếu bất kỳ lệnh nào ở mục 1–6 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
