# Cài đặt và chế độ

Chương này đi qua toàn bộ cửa sổ **Cài đặt** (mở bằng nút bánh răng ở góc trên
cửa sổ chính, menu **"Cài đặt…"**, hoặc phím tắt ⌘,), bốn trang, và các phím tắt. Cửa sổ Cài đặt có bốn trang ở thanh bên:
**"Chung"**, **"Extensions"**, **"Nâng cao"**, **"Giới thiệu"**
(`SettingsTab`, `Sources/SettingsView.swift:5-22`).

## 1. Trang "Chung"

(`generalPage`, `Sources/SettingsView.swift:263`)

- **Ngôn ngữ**: hai lựa chọn **English** / **Tiếng Việt**, hiển thị ngay bằng
  chính ngôn ngữ đó để bạn luôn tìm ra ngôn ngữ của mình. Đổi ngôn ngữ cần
  **khởi động lại app** — app hiện dòng **"Ngôn ngữ sẽ đổi khi Agent Duck khởi
  động lại. Khởi động lại ngay để áp dụng."** kèm nút **"Khởi động lại ngay"**
  (`languageRow`, `Sources/SettingsView.swift:306-335`;
  `AppLanguage.apply()` ghi `AppleLanguages` cho app,
  `Sources/Features/Language/AppLanguage.swift:62-64`).
- **Cập nhật ứng dụng**: bật/tắt **"Tự động kiểm tra bản cập nhật"**, kênh
  **"Kênh thử nghiệm"** (bản beta; tắt là chỉ nhận bản chính thức, và bản chính
  thức kế tiếp sẽ thay bản beta đang chạy), dòng **"Phiên bản %@"** kèm nút
  **"Kiểm tra cập nhật…"** (`updatesRows`, `Sources/SettingsView.swift:383-431`).
  Cùng nút này có trong menu ứng dụng (**"Kiểm tra cập nhật…"**).
- **Thiết lập & Cấu hình**: nút **"Chạy lại thiết lập…"** mở lại màn hình 4 bước
  lần đầu (`setupRow`, `Sources/SettingsView.swift:433-446`).
- **Chữ ký**: chọn cách ký extension mới chuyển đổi — **"Tự động — team tốt
  nhất, ưu tiên trả phí"**, một **"Team <id>"** cụ thể (kèm nhãn **"Trả phí"**
  / **"Cá nhân"**), hoặc **"Ad-hoc (không có team)"**
  (`signingSection`, `Sources/SettingsView.swift:337-381`). Ghi chú dưới cùng giải
  thích: ký bằng team cần chứng chỉ trong keychain, còn ad-hoc thì Safari tắt
  mỗi khi thoát.
- **Chế độ Đặc vụ**: xem mục 4 bên dưới.
- **Phản hồi**: nút **"Báo lỗi…"** mở form báo lỗi trên cửa sổ chính
  (`feedbackRow`, `Sources/SettingsView.swift:291-304`).

Banner về chứng chỉ Apple Development (sắp hết hạn / đã hết hạn / vừa gia hạn)
cũng hiện ở đầu trang này — xem
[suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md) mục 3.

## 2. Trang "Extensions"

(`extensionsPage`, `Sources/SettingsView.swift:480`)

- **"Tích hợp Chrome Web Store"**: thẻ trạng thái nút "Add to Safari" — pill
  (bật/tắt) và nút **"Bật trong Safari"** (khi tắt) hoặc **"Mở Chrome Web Store"**
  (khi bật); dòng dưới là nút cài lại extension của app khi nút "Add to Safari"
  biến mất; dòng cuối là **"Hàng tuần kiểm tra Chrome Web Store xem có bản mới
  không"** — bật lên để app tự kiểm tra và cập nhật các extension cài từ store
  (mỗi extension tối đa một lần mỗi tuần, và app tự thêm mình vào mục đăng nhập
  để chạy nền; `storeCard`, `Sources/SettingsView.swift:498-556`, cơ chế ở
  `Sources/ExtensionUpdater.swift:286-298`, login item ở
  `Sources/ConverterViewModel+Lifecycle.swift:56-67`).
- **"Extension đã chuyển đổi (%d)"**: danh sách lịch sử. Ở đầu danh sách có nút
  **"Làm mới"** (quét lại các extension đang cài trên máy: khôi phục app đã chuyển đổi
  mà lịch sử không còn nhớ, và nhận diện các extension gốc của Safari) và nút
  **"Ký lại tất cả"**. Có ô **"Tìm extension"** và nút lọc **"Cần chú ý"**. Mỗi dòng:
  icon + tên + nhãn nguồn (**"Đã chuyển đổi"** cho app do Agent Duck build, **"Bản gốc"**
  cho extension của nhà phát triển khác) + phụ đề (phiên bản, và "Đã ký bằng team
  Apple" / "Không còn ứng dụng trong ~/Applications" / cảnh báo cập nhật lỗi), pill
  trạng thái sức khoẻ, và menu ba chấm với: **"Chi tiết…"**, **"Kiểm tra cập nhật từ
  Chrome Web Store"** (chỉ khi extension từ store), **"Ký lại"**, **"Hiện trong Finder"**,
  **"Gỡ bỏ"** (`extensionsCard`, `Sources/SettingsView.swift:558-...`, menu ở
  `extensionMenu`). Dòng của app đã bị **gỡ ngoài app** đổi **"Ký lại"** / **"Hiện
  trong Finder"** thành **"Chuyển đổi lại"** (`settings.extensions.row.reconvert`, chỉ
  bật khi bản lưu nguồn còn và không có lần ký/chuyển nào đang chạy). Bấm vào tên một
  dòng mở sheet **"Chi tiết extension"** với đường dẫn app, danh tính ký, ngày hết
  hạn, sandbox, PlugInKit và nút **"Ký lại extension"**
  (`Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:15`). Sheet của một
  app đã bị gỡ ngoài app thay cặp nút đó bằng **"Chuyển đổi lại"**
  (`extension.detail.action.reconvert`) và **"Gỡ khỏi lịch sử"**
  (`extension.detail.action.remove`, vẫn qua bước xác nhận và 15 giây hoàn tác).
  Dưới danh sách là nhóm **"Extension gốc của Safari (%d)"**: các extension native
  tìm thấy trên máy, chỉ hiển thị với nhãn "Bản gốc" — app không quản lý, không ký
  lại các extension này.
- Banner **"Có extension cần chú ý (%d)"** + **"Sửa tất cả"** hiện ở đầu trang
  khi có vấn đề — xem [suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md).

## 3. Trang "Nâng cao"

(`AdvancedSettingsPage`, `Sources/Features/Advanced/AdvancedSettingsPage.swift8`)

- **"Engine chuyển đổi"**: chỉ đọc — hiển thị **"Engine %@ (đi kèm app)"**; engine
  được build từ cùng repo và nằm trong bundle, không có gì để cài hay cập nhật
  riêng.
- **"Bản dựng gỡ lỗi (Debug)"**: bật để chèn log gỡ lỗi vào extension được chuyển
  đổi. **Trạng thái hiện tại:** engine native không còn cờ `--debug`/`--logs`,
  nên mục **"Xem nhật ký gỡ lỗi"** trong menu từng extension hiện **không hoạt
  động** (`DebugLog.isAvailable = false`,
  `Sources/Features/Advanced/AdvancedConversionSettings.swift:65`). Log của lượt
  chạy vẫn xem được trên thẻ lỗi của cửa sổ chính qua **"Xem chi tiết"** và
  **"Sao chép nhật ký"**.
- **"Cảnh báo chữ ký"**: bật để tắt vĩnh viễn cảnh báo trước khi chuyển đổi
  không có chữ ký Apple (mặc định là có cảnh báo; nút "Vẫn chuyển đổi" trên
  cảnh báo chỉ có tác dụng một lần).
- **"Ghi đè truy vấn Side-Panel"**: bật và nhập chuỗi truy vấn (ví dụ
  `?view=sidebar`) để truyền vào popover của Safari.
- **"Tập lệnh trang tùy chỉnh"**: chèn một file `<chrome-id>.js` vào mọi trang
  của extension — đặt file vào thư mục `~/.vibeduck/page-scripts/`
  (`pageScriptsDirectory`,
  `Sources/Features/Advanced/AdvancedConversionSettings.swift:32-47`; nếu thư mục
  page-scripts của bản cũ vẫn còn và thư mục mới chưa có, app dùng thư mục cũ;
  xem resolver trong file nguồn đã dẫn). Nút **"Mở thư mục script trang"**, **"Chọn…"**, **"Xóa"**.
- **"Chuyển sang máy Mac khác"**: **"Xuất bản sao lưu…"** / **"Nhập bản sao
  lưu…"** để đóng gói toàn bộ extension đã chuyển đổi (và cài đặt) rồi bung ra
  ở một máy Mac khác (`MigrationSection`,
  `Sources/Features/Migration/MigrationArchive.swift:274`).

## 4. Chế độ Đặc vụ (agent mode) và chế độ thường

App có hai chế độ hiển thị, đổi bằng công tắc **"Chế độ Đặc vụ"** ở
**Settings → Chung** (`agentModeRow`, `Sources/SettingsView.swift:448-470`).
Khác nhau ở ba điểm (`AppMode`, `Sources/Design/AppMode.swift:6-8`):

1. **Toàn bộ câu chữ trên giao diện** — mỗi chuỗi trong
   `Resources/Localization/copy/*.json` có hai biến thể `standard` và `agent`
   (ví dụ dòng trạng thái thanh menu: **"Sẵn sàng"** ở chế độ thường,
   **"Agent D, sẵn sàng nhận việc"** ở chế độ Đặc vụ). Đổi chế độ là đổi ngay
   trên màn hình, **không cần khởi động lại** app (khác với đổi ngôn ngữ).
2. **Hiệu ứng và hoạt ảnh** (chuyển động khi bật/tắt chế độ, nền lưới, icon
   Dock đổi theo chế độ — `AgentModeCoordinator`,
   `Sources/Features/AgentMode/AgentModeCoordinator.swift`).
3. **Biểu tượng ở Dock** đổi theo chế độ đang bật.

Nội dung và cách làm việc của app không đổi giữa hai chế độ — chỉ có cách app
nói và trang trí.

## 5. Trang "Giới thiệu"

Hiển thị tên app, **"Phiên bản %@ (Bản dựng %@)"**, dòng ghi công
**"phát triển bởi Agent Duck"** và **"Vận hành bởi Agent Duck Engine"**, và mục
**"Có gì mới"** với changelog của các bản (`AboutSettingsPage`,
`Sources/Features/About/AboutSettingsPage.swift:9-60`).

## 6. Phím tắt và Shortcuts

| Phím tắt | Lệnh |
|---|---|
| ⌘O | **"Chuyển đổi extension…"** (mở hộp chọn tệp, cho phép chọn nhiều) — `ConvertExtensionCommands`, `Sources/App.swift549-573` |
| ⌘⇧I | **"Nhập từ trình duyệt…"** — `ChromeImportCommands`, `Sources/Features/ChromeImport/ChromeImportView.swift45-58` |
| ⌘, | **"Cài đặt…"** — `AppMenuCommands`, `Sources/App.swift510-547` |
| ⌘Q | **"Thoát Agent Duck"** — nếu đang có lượt chuyển đổi, app hỏi **"Đang có một lần chuyển đổi. Vẫn thoát?"** |
| ⌘V (trong cửa sổ chính) | dán nhanh link Chrome Web Store hoặc ID extension |

Trong app **Shortcuts** của macOS có hai action của Agent Duck
(`Sources/Features/Shortcuts/VibeduckIntents.swift`):

- **"Convert Chrome Extension"** — nhận một file `.zip`/`.crx`/thư mục, chuyển
  đổi và trả về đường dẫn app đã cài (intent ở dòng 12).
- **"List Converted Extensions"** — trả về tên các extension đã cài trong
  Safari (intent ở dòng 79; có sẵn dưới dạng app shortcut với cụm "List my
  extensions", dòng 94).

## 7. Menu ở thanh menu

Icon của app trên thanh menu mở một menu dựng lại mỗi lần bấm: dòng trạng thái
(**"Sẵn sàng"** / **"Đang chuyển đổi…"** / **"Có extension cần chú ý"**, viết
hoa), mục cảnh báo nếu có, rồi **"Mở Agent Duck"**, **"Chuyển đổi
extension…"** (⌘O), **"Nhập từ trình duyệt…"** (⌘⇧I), **"Extension đã chuyển
đổi"** (danh sách tối đa 8 mục mới nhất), **"Cài đặt…"** (⌘,), **"Hướng dẫn sử
dụng…"**, **"Kiểm tra cập nhật…"**, **"Thoát Agent Duck"**
(`StatusItemController.makeMenu`,
`Sources/Features/Shared/StatusItemController.swift:85-164`). Icon còn có chấm
đỏ khi cần chú ý và chấm xanh khi có bản cập nhật (`MenuBarIconState`,
`Sources/Features/Shared/MenuBarIconState.swift`).

Menu Help của app có: **"Hướng dẫn sử dụng…"**, **"Có gì mới trong Agent
Duck"**, **"Trợ giúp Agent Duck"**, **"Xuất chẩn đoán…"**, **"Xuất thống kê
chuyển đổi…"**, **"Báo lỗi…"** (`AppMenuCommands`, `Sources/App.swift510-547`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong thư mục gốc của repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Bốn trang Settings đúng như đã liệt kê.
sed -n '5,9p' Sources/SettingsView.swift    # enum SettingsTab: general, extensions, advanced, about

# 2. Các cụm điều khiển ở trang Chung/Extensions đúng vị trí đã trích dẫn.
grep -n "private var generalPage\|private var languageRow\|private var updatesRows\|private var signingSection\|private var setupRow\|private var agentModeRow\|private var extensionsPage\|private var storeCard\|private var extensionsCard" Sources/SettingsView.swift

# 3. Hai chế độ và hai biến thể copy.
sed -n '6,8p' Sources/Design/AppMode.swift   # case standard / case agent
grep -c '"standard"' Resources/Localization/copy/copy-settings.json >/dev/null && grep -c '"agent"' Resources/Localization/copy/copy-settings.json >/dev/null && echo "cả hai biến thể đều có"

# 4. Trạng thái thật của tính năng xem log debug (đang tắt).
grep -n "static let isAvailable = false" Sources/Features/Advanced/AdvancedConversionSettings.swift   # 65

# 5. Thư mục page scripts là ~/.vibeduck/page-scripts (có fallback thư mục cũ).
sed -n '32,48p' Sources/Features/Advanced/AdvancedConversionSettings.swift

# 6. Phím tắt và hai intent của Shortcuts.
grep -n "keyboardShortcut(\"o\")\|keyboardShortcut(\"i\", modifiers: \\[.command, .shift\\])\|keyboardShortcut(\",\", modifiers: .command)" Sources/App.swift Sources/Features/ChromeImport/ChromeImportView.swift
grep -n "struct ConvertExtensionIntent\|struct ListConvertedExtensionsIntent\|static var appShortcuts" Sources/Features/Shortcuts/VibeduckIntents.swift

# 7. Chuỗi giao diện đã trích dẫn có trong bảng copy tiếng Việt.
for k in settings.tab.general settings.tab.extensions settings.tab.advanced settings.tab.about \
         settings.general.language.title settings.general.language.restart_now \
         settings.general.updates.check_now settings.general.setup.rerun \
         settings.signing.auto settings.signing.adhoc settings.general.agentmode.title \
         settings.extensions.store_button.title settings.extensions.store_updates.weekly \
         settings.extensions.list.count settings.extensions.row.remove \
         settings.advanced.debug.title settings.advanced.panel_query.title \
         settings.advanced.page_script.title settings.advanced.page_script.subtitle \
         settings.advanced.migration.title menubar.menu.open_app menubar.menu.deliveries \
         menubar.status.idle menubar.status.converting help.menu.export_diagnostics; do
  grep -rq "\"$k\"" Resources/Localization/copy/ || echo "THIẾU: $k"
done; echo "đã kiểm các key"
python3 -I scripts/gen-copy.py --check   # exit 0
```
