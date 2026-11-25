# Nhập extension từ trình duyệt Chromium (ChromeImport)

Sheet quét mọi extension người dùng đã cài trong các trình duyệt Chromium trên máy
(Chrome, Chrome Beta, Chrome Canary, Chromium, Brave, Edge, Arc, Vivaldi, Opera), cho
chọn bằng checkbox rồi convert một lô qua `ConversionQueue` (xem
[batch-convert.md](batch-convert.md)). Danh sách trình duyệt và đường dẫn profile nằm ở
`Sources/Features/Shared/ChromiumBrowsers.swift`, bộ quét ở
`Sources/Features/ChromeImport/BrowserExtensionScanner.swift`, sheet ở `ChromeImportView.swift`.

## Người dùng thấy gì

1. **Mở sheet.** Menu File → "Nhập từ trình duyệt…" (`menubar.menu.import_action`, phím
   ⌘⇧I, `ChromeImportCommands` ở `Sources/Features/ChromeImport/ChromeImportView.swift:42`)
   hoặc nút trên thẻ chính; `ChromeImport.present` (`:23`) mở cửa sổ chính trước, rồi
   chỉ mở sheet khi không có luồng nào đang bận (`ConverterViewModel.canStartNewFlow`).
2. **Đang quét.** "Đang tìm extension trong trình duyệt của bạn…" (`import.scouting`) cho
   tới khi có kết quả.
3. **Trình duyệt bị macOS chặn.** Nếu có trình duyệt có thư mục dữ liệu nhưng macOS
   không cho đọc (EPERM), sheet hiện thông báo "macOS đang chặn Agent Duck truy cập %@"
   (`import.blocked.title`) kèm giải thích (`import.blocked.body`) và nút "Mở Quyền riêng
   tư & Bảo mật" (`import.blocked.open_settings`) mở đúng trang Full Disk Access
   (`BrowserProfiles.privacySettingsURL`, `Sources/Features/Shared/ChromiumBrowsers.swift:103`);
   khi người dùng quay lại app, sheet tự quét lại
   (`didBecomeActiveNotification` ở `ChromeImportView.swift`, phần `.task`/`.onReceive`).
4. **Danh sách theo profile.** Mỗi hàng: checkbox, icon, tên extension, dòng phụ
   "<Browser> • <version>", trạng thái nếu có ("Đã có trong Safari" `import.status.in_safari`,
   "Đang tắt trong %@" `import.status.off`, "Nạp dạng thư mục" `import.status.unpacked` —
   `status(_:)` ở `ChromeImportView.swift:270`), và badge bên phải: "Có dữ liệu cài đặt"
   (`import.row.settings_found`) nếu extension có chrome.storage, "Bản Safari"
   (`import.row.safari_version`) nếu đã có bản chính thức (xem
   [safari-alternatives.md](safari-alternatives.md)).
5. **Tick mặc định.** Khi quét xong, các extension được tick sẵn nếu: đang bật trong
   trình duyệt, không phải nạp dạng thư mục, chưa có trong Safari và không có bản
   Safari chính thức (`load()` ở `ChromeImportView.swift:298-320`); tick của người dùng
   được giữ qua một lần quét lại (`ChromeImportSelection.merged`, `:34`).
6. **Chuyển đổi.** Footer có "Hủy" (`import.action.cancel`) và "Chuyển đổi mục đã chọn"
   hoặc "Chuyển đổi mục đã chọn (%d)" (`import.action.convert` / `import.action.convert_count`,
   `footer` ở `ChromeImportView.swift:279`). Bấm chuyển đổi: sheet đóng, mỗi extension được
   chọn được copy vào `Caches/import/<chromeId>/` qua `BrowserExtensionScanner.stage`
   (bỏ `_metadata/` và `verified_contents.json` của Chrome, `BrowserExtensionScanner.swift:52-76`),
   rồi vào queue sau 0,35 giây (`start()` ở `ChromeImportView.swift:322`). Nếu app đang bận,
   sheet giữ nguyên lựa chọn và chỉ mở cửa sổ chính lên.

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/ChromeImport/ChromeImportView.swift` | State mở sheet, menu command, view danh sách + footer | `ChromeImport` `:7`, `hasBrowsers` `:15`, `present` `:23`, `ChromeImportSelection` `:34`, `ChromeImportCommands` `:42`, `ChromeImportView` `:59`, `status` `:270`, `footer` `:279`, `load` `:298`, `start` `:322` |
| `Sources/Features/ChromeImport/BrowserExtensionScanner.swift` | Quét và dàn (stage) extension từ profile trình duyệt | `InstalledBrowserExtension` `:5`, `scan()` `:41`, `stage` `:52`, `scan(profile:)` `:97` |
| `Sources/Features/Shared/ChromiumBrowsers.swift` | Danh mục 9 trình duyệt Chromium, đường dẫn `Application Support`, profile, kiểm tra quyền | `ChromiumBrowser` `:5` (cases `:6`), `userDataDir` `:39`, `usesChromeWebStore` `:46`, `BrowserProfile` `:52`, `BrowserProfiles.all/installed/blocked` `:74/:80/:88`, `privacySettingsURL` `:103`, `profiles(of:)` `:105` |

## Trạng thái hiện tại

- **Xong.** Quét đọc `Preferences`/`Secure Preferences` và thư mục `Extensions/<id>/<version>`
  của từng profile, bỏ các extension built-in, cài mặc định, component, theme và app
  (`scan(profile:)` ở `BrowserExtensionScanner.swift:97`, lọc ở `makeExtension` `:118`).
  Edge và Opera không dùng Chrome Web Store nên cờ `fromWebStore` của extension từ hai
  trình duyệt này là false (`usesChromeWebStore`, `ChromiumBrowsers.swift:46`).
- **Đang chạy trên máy thật**, nhưng đọc dữ liệu trình duyệt cần quyền Full Disk Access
  của macOS — nếu thiếu, người dùng thấy khối `import.blocked.*` thay vì danh sách rỗng
  (`BrowserProfiles.blocked` `:88`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đúng 9 trình duyệt trong danh mục, đúng thứ tự khai báo.
grep -n "case chrome, chromeBeta" Sources/Features/Shared/ChromiumBrowsers.swift   # :6, 9 giá trị

# 2. Các điểm vào đã trích dẫn đúng chỗ.
grep -n "static var hasBrowsers\|static func present\|struct ChromeImportCommands\|struct ChromeImportView\|private func load\|private func start\|private func status\|private var footer" Sources/Features/ChromeImport/ChromeImportView.swift
# phải ra lần lượt: :15, :23, :42, :59, :298, :322, :270, :279
grep -n "static func scan()\|static func stage" Sources/Features/ChromeImport/BrowserExtensionScanner.swift   # :41 và :52
grep -n "static func all()\|static func installed()\|static func blocked()\|static let privacySettingsURL" Sources/Features/Shared/ChromiumBrowsers.swift
# phải ra lần lượt: :74, :80, :88, :103

# 3. stage() bỏ đúng các file của Chrome và đường đích là Caches/import/<id>.
grep -n "import\", isDirectory: true\|_metadata\|verified_contents.json" Sources/Features/ChromeImport/BrowserExtensionScanner.swift

# 4. Các chuỗi giao diện trích dẫn tồn tại đúng một lần trong bảng copy.
for k in menubar.menu.import_action import.title import.subtitle import.scouting \
         import.blocked.title import.blocked.body import.blocked.open_settings \
         import.status.in_safari import.status.off import.status.unpacked \
         import.row.settings_found import.row.safari_version \
         import.action.cancel import.action.convert import.action.convert_count; do
  echo -n "$k: "; grep -h "\"$k\"" Resources/Localization/copy/*.json | wc -l
done                                            # mỗi dòng phải là 1

# 5. start() vào queue qua ConversionQueue sau 0.35 giây.
grep -n "asyncAfter(deadline: .now() + 0.35)" Sources/Features/ChromeImport/ChromeImportView.swift
```
