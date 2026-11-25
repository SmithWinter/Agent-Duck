# Advanced (tab Nâng cao trong Settings)

Trang Cài đặt thứ ba (`SettingsTab.advanced`, tiêu đề "Nâng cao" ở standard mode,
"Đồ nghề" ở agent mode — key `settings.tab.advanced`), được mở từ
`Sources/SettingsView.swift:221`. Gồm bốn nhóm: engine, tuỳ chọn nhà phát triển,
side-panel và page script, và phần chuyển máy Mac (thuộc feature Migration, chỉ
được nhắc tên ở đây).

## Người dùng thấy gì

- **Hàng engine** (`AdvancedSettingsPage.swift:43-58`): chỉ đọc. Hiện
  "Engine %@ (đi kèm app)" với version đọc từ `NativeEngine.version`
  (`Sources/Conversion/NativeEngine.swift:43`), hoặc "Thiếu engine trong app" nếu
  bundle không có binary — không có nút cài/sửa engine nào.
- **Bản dựng gỡ lỗi (Debug)** (`debugRow`, `:60-70`): một toggle lưu
  `advanced.debugBuild`. Mô tả standard: "Chèn log gỡ lỗi chi tiết vào extension đã
  chuyển đổi để kiểm tra lỗi."
- **Cảnh báo chữ ký** (`warningsRow`, `:72-84`): toggle `adhocAcknowledged` của
  `ConverterViewModel` (`Sources/ConverterViewModel.swift:75`), mô tả "Không cảnh
  báo khi chuyển đổi extension mà không có chữ ký Apple".
- **Ghi đè truy vấn Side-Panel** (`panelQueryRows`, `:86-107`): toggle
  `advanced.overridePanelQuery` và một ô text (placeholder `?view=sidebar`, chỉ bật
  khi toggle bật) lưu `advanced.panelQuery`.
- **Tập lệnh trang tùy chỉnh** (`pageScriptRows`, `:109-130`): nút "Mở thư mục
  script trang" mở `~/.vibeduck/page-scripts` trong Finder (`:154-158`), hàng
  "Script trang của extension" với hai nút "Chọn…" (mở panel chọn file `.js`,
  `:144-152`) và "Xóa"; nhãn hiện "Không có", tên file đã chọn, hoặc
  "%@ (không tìm thấy tệp)" nếu file không còn (`pageScriptLabel` `:136-142`).
- **Chuyển sang máy Mac khác**: `MigrationSection` nhúng nguyên trang
  (`AdvancedSettingsPage.swift:32`), xem tài liệu feature Migration.

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Advanced/AdvancedSettingsPage.swift:9` | Toàn bộ trang: bốn `SettingsCard` và các hàng ở trên |
| `Sources/Features/Advanced/AdvancedConversionSettings.swift:8-50` | Model đọc/ghi bốn key `advanced.*` vào UserDefaults (`Key` `:8-13`, `current` `:22-30`); `pageScriptsDirectory` / `resolvedPageScriptsDirectory(home:)` (`:32-48`) quyết định thư mục page script — nếu thư mục mới `~/.vibeduck/page-scripts` chưa có mà một thư mục kế thừa ở home vẫn còn thì dùng thư mục cũ (chi tiết và tên đường dẫn xem trong code, test ở `Tests/PageScriptsDirectoryTests.swift`) |
| `Sources/Core/ConversionRequest.swift:73-80` | `nativeArguments()` — argv thật gửi cho engine native |
| `Sources/Core/ConversionRequest.swift:110-127` | `advancedArguments(cliVersion:)` — nhánh legacy của engine cũ, nơi duy nhất các flag `--debug` / `--panel-query` / `--page-script` còn được ghép |
| `Sources/Features/Advanced/AdvancedConversionSettings.swift:59-115` | `DebugLog` — đọc log của bản `--debug` qua `--logs` và mở trong Finder |

## Trạng thái hiện tại

- **Xong:** toàn bộ UI của trang hoạt động; giá trị được đọc vào `ConvertOptions`
  khi một conversion bắt đầu (`Sources/ConverterViewModel.swift:451`,
  `Sources/ExtensionUpdater.swift:409`) để thay đổi ở Settings áp dụng cho lần
  chạy tiếp theo.
- **Chưa — các toggle advanced không tới được engine native:** engine native
  (`vibeduck-engine`) từ chối flag lạ, nên `nativeArguments()`
  (`Sources/Core/ConversionRequest.swift:73-80`) chỉ gửi input, `--install`,
  `--team`, `--app-name`, `--bundle-id`; comment trong code ghi rõ các tuỳ chọn
  page-script/panel-query/debug "để ở mặc định của engine cho tới khi engine có
  flag". Nói cách khác: bật "Bản dựng gỡ lỗi" hay đổi query side panel ở trang
  này **hiện chưa thay đổi gì** ở đầu ra của engine native. Các flag đó chỉ
  còn trong nhánh legacy `advancedArguments()` (`:110-127`), không có đường live
  nào gọi.
- **Code chết — xem log debug:** `DebugLog.isAvailable = false`
  (`AdvancedConversionSettings.swift:65`), nên menu "Xem nhật ký gỡ lỗi"
  (`settings.extensions.row.debug_log`) không bao giờ hiện ở cả hai chỗ chèn nó
  (`Sources/UserModeView.swift:1057`, `Sources/SettingsView.swift:752`). Ngoài ra
  `runUsedDebug = args.contains("--debug")` (`Sources/ConverterViewModel.swift:735`)
  luôn `false` trên đường native vì `--debug` không bao giờ được gửi, nên
  `record.debug` không bao giờ thành `true`. Bản thân `DebugLog.open` đi qua
  `CLIRunner.runOnce(args: ["--logs", ...])` — đường engine cũ đã ra khỏi bundle.
- **Copy còn sót:** subtitle của hàng engine (`settings.advanced.engine.subtitle`,
  `Resources/Localization/copy/copy.json:552`) vẫn nói "môi trường Node tích hợp
  sẵn" trong khi engine native không còn bundle Node — cần cập nhật copy.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root.

```bash
# 1. Các chuỗi giao diện của trang Advanced có trong cả hai biến thể mode.
grep -c 'settings.advanced' Resources/Localization/copy/copy.json Resources/Localization/copy/copy-settings.json
grep '"settings.advanced.engine.bundled"' -A 6 Resources/Localization/copy/copy-settings.json | grep '"vi"'
# kỳ vọng: có hàng "vi": "Engine %@ (đi kèm app)"

# 2. nativeArguments() không gửi flag advanced nào.
sed -n '73,80p' Sources/Core/ConversionRequest.swift
# kỳ vọng: chỉ có input, --install, --team, --app-name, --bundle-id

# 3. Debug log đang tắt và không có menu nào hiện.
grep -n 'static let isAvailable' Sources/Features/Advanced/AdvancedConversionSettings.swift   # 65: false
grep -n 'DebugLog.isAvailable' Sources/UserModeView.swift Sources/SettingsView.swift
grep -n 'runUsedDebug = ' Sources/ConverterViewModel.swift                                   # 735: args.contains("--debug")

# 4. Thư mục page-scripts: 3 test, 0 fail.
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/PageScriptsDirectoryTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost 2>&1 \
  | grep -E 'Executed [0-9]+ tests|TEST SUCCEEDED'
# kỳ vọng: "Executed 3 tests, with 0 failures" và "TEST SUCCEEDED"

grep -c 'func test' Tests/PageScriptsDirectoryTests.swift    # 3
```

Nếu lệnh 2 cho thấy `nativeArguments()` đã gửi thêm flag, hoặc lệnh 3 cho thấy
`isAvailable = true`, trạng thái "chưa / code chết" ở trên đã đổi và phải viết lại.
