# Phím tắt / App Intents (Features/Shortcuts)

App cung cấp bốn action cho Shortcuts qua App Intents, nằm trong target app
chính (không có extension target riêng): `import AppIntents` ở
`VibeduckIntents.swift:1`. Hai action đầu được mô tả dưới đây — convert một file
và liệt kê extension đã cài; hai action còn lại là `ConvertFromLinkIntent`
(`:104`, tải `.zip`/`.crx` từ một link rồi convert) và `ResignExtensionsIntent`
(`:178`, ký lại các extension Safari đang báo lỗi). Cả bốn đều mở app khi chạy
(`openAppWhenRun = true`, ví dụ `VibeduckIntents.swift:50` với intent convert).

## Người dùng thấy gì

1. **Convert Chrome Extension** — action nhận một file (`.zip`, `.crx` hoặc thư
   mục) từ một shortcut. App mở cửa sổ chính (`MainWindow.show()`), đưa file vào
   `ConversionQueue` như một batch một mục, rồi đợi đến khi hàng đợi chạy xong.
   Kết quả trả về cho shortcut là đường dẫn `.app` đã cài (hoặc tên mục nếu
   không có đường dẫn). Nếu app đang bận convert cái khác, shortcut báo lỗi
   "bận" thay vì huỷ việc đang chạy. Tiêu đề action là chuỗi Anh hardcode
   `Convert Chrome Extension` (`VibeduckIntents.swift:48`).
2. **List Converted Extensions** — action trả về danh sách tên các extension đã
   chuyển đổi và app vẫn còn trên đĩa (đọc từ history, lọc theo
   `installedPath` còn tồn tại). Tiêu đề hardcode `List Converted Extensions`
   (`VibeduckIntents.swift:253`). Đây là action được đăng làm app shortcut với
   phrase `List my \(.applicationName) extensions`
   (`VibeduckShortcuts.appShortcuts`, `VibeduckIntents.swift:267-269`).
3. **An toàn với file từ shortcut.** Shortcuts có thể chuyển bytes thay vì đường
   dẫn; app ghi ra thư mục tạm với tên đã được làm sạch — chỉ giữ thành phần
   cuối của tên file, nên một tên như `../../LaunchAgents/x.plist` không thể
   khiển việc ghi thoát ra khỏi thư mục tạm. Không có tên hợp lệ thì dùng
   `extension.zip` (`ShortcutFileName.sanitized`, `VibeduckIntents.swift:86`).

## File chính

| File | Vai trò | Neo đã kiểm tra |
|---|---|---|
| `Sources/Features/Shortcuts/VibeduckIntents.swift` | Bốn intent + `AppShortcutsProvider` + làm sạch tên file | `import AppIntents` `:1`, `ConvertExtensionIntent` `:47` (title `:48`, `openAppWhenRun` `:50`, `perform` `:56`), `ShortcutFileName` `:86`, `ListConvertedExtensionsIntent` `:252` (title `:253`), `VibeduckShortcuts` `:266` (`appShortcuts` `:267`), `ConvertFromLinkIntent` `:104`, `ResignExtensionsIntent` `:178` |

Liên quan: hàng đợi mà intent convert dùng là `ConversionQueue` — xem
[shared.md](shared.md); việc ký trong phiên shortcut đó hỏi một lần như mọi
batch khác.

## Trạng thái hiện tại

- **Xong.** Cả hai intent đều compile trong app chính và được đăng ký với
  Shortcuts qua `AppShortcutsProvider`. Intent convert đi qua đúng đường một
  convert tay (queue → `ConverterViewModel.userConvert()`), nên ký, history và
  report đều giống nhau.
- **Test:** `Tests/ShortcutFileNameTests.swift` có 5 test cho việc làm sạch tên
  file từ shortcut (chống path traversal, fallback `extension.zip`).
- **Chưa:** không có test chạy một intent end-to-end qua Shortcuts thật; phần
  `perform()` chỉ được kiểm gián tiếp qua `ConversionQueueFlowTests` (22 test).
- **Code chết:** không có.

## Cách kiểm chứng tài liệu này còn đúng

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Nhóm Shortcuts chỉ có một file, dùng App Intents của hệ thống.
ls Sources/Features/Shortcuts                  # kỳ vọng: VibeduckIntents.swift
head -1 Sources/Features/Shortcuts/VibeduckIntents.swift   # kỳ vọng: import AppIntents

# 2. Các neo dòng chốt.
grep -n "struct ConvertExtensionIntent\|struct ListConvertedExtensionsIntent\|struct VibeduckShortcuts\|enum ShortcutFileName\|static var appShortcuts\|static var openAppWhenRun" Sources/Features/Shortcuts/VibeduckIntents.swift
# kỳ vọng: 47, 50, 86, 107, 181, 220, 252, 266, 267

# 3. Intent convert đi qua hàng đợi chung (không có đường convert riêng).
grep -n "ConversionQueue.shared" Sources/Features/Shortcuts/VibeduckIntents.swift   # phải có, trong perform()

# 4. Số test của việc làm sạch tên file.
grep -c "func test" Tests/ShortcutFileNameTests.swift    # kỳ vọng: 5
```

Nếu lệnh nào ở mục 1-4 cho kết quả khác mô tả, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ.
