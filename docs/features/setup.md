# Setup — luồng thiết lập lần đầu

`SetupFlow` (`Sources/Features/Setup/SetupFlow.swift`) là checklist ở lần chạy đầu
của một bản cài mới: đưa máy từ "chưa có gì" tới chỗ một lần convert có thể
thành công — quyền đọc trình duyệt, extension Safari cho nút "Add to Safari", và
phần tuỳ chọn để có chứng chỉ ký (Xcode + tài khoản Apple ID trong Xcode) — rồi
kết thúc bằng màn hình chào mừng. Thiếu Xcode không chặn convert: app đóng gói sẵn
host template và ký ad-hoc được (C1 trong [../constraints.md](../constraints.md)).
Giao diện là `SetupView` (`Sources/Features/Setup/SetupView.swift`).

## Người dùng thấy gì

1. App phát hiện là cài mới (chưa có `setupDone` trong UserDefaults và lịch sử
   convert rỗng) thì `startIfFreshInstall` mở setup
   (`SetupFlow.swift:55-66`, được gọi ở `Sources/App.swift:696`). Bản cài đã có
   lịch sử thì bị đánh dấu xong ngay, không bao giờ bị lôi vào setup
   (`SetupFlow.swift:59-61`). Khi setup active, cửa sổ chính hiện `SetupView` thay
   cho màn hình chính (`Sources/App.swift:684-686`).
2. Màn hình có tiêu đề "Chào mừng đến với Agent Duck", mô tả và một dòng nói rõ
   Xcode chỉ dùng cho chứng chỉ ký, kèm chi phí tải nếu chọn làm ("khoảng 4 GB,
   30–60 phút") (`copy.json` key `setup.header.cost`; vẽ ở `SetupView.swift:85-108`).
3. Checklist bốn bước, mỗi bước có tiêu đề, mô tả, pill "Sẵn sàng" khi xong và
   nút hành động (`SetupView.swift:110` cho thẻ, `:125` cho dòng, `:398`/`:407` cho tiêu đề và mô tả):
   - "Công cụ lập trình Xcode" (`setup.step.xcode.title`) — bước tuỳ chọn, chỉ để
     tạo chứng chỉ ký; nút "Tải Xcode" / "Trỏ macOS tới Xcode" / "Hoàn tất thiết
     lập Xcode" / "Cài lại Xcode" tuỳ trạng thái `CLIRunner.XcodeStatus`;
   - "Tài khoản Apple (miễn phí)" — nút "Đăng nhập Xcode" mở Xcode; có ghi chú
     "Không có tài khoản, Safari sẽ tắt mỗi extension đã chuyển đổi khi thoát"
     (`setup.account.later_note`) và sheet hướng dẫn ad-hoc khi bấm "Để sau"
     (`SetupView.swift:67-72`);
   - "Quyền truy cập toàn bộ ổ đĩa" — chỉ hiện khi máy có trình duyệt Chromium
     (`SetupFlow.swift:97`); nút "Cấp quyền truy cập" chính là phép đọc đầu
     tiên làm macOS hiện prompt, sau đó đổi thành "Mở Quyền truy cập toàn bộ ổ
     đĩa";
   - "Extension cho Safari" — nút "Bật trong Safari" mở thẳng Cài đặt Safari
     (`SetupView.swift:341`, `:374`), đánh dấu xong khi heartbeat của
     StoreButton tươi (xem [store-button.md](store-button.md)).
4. Mỗi khi app quay lại foreground (`SetupView.swift:54-56`) hoặc vừa sửa xong
   một bước, `refresh()` (`SetupFlow.swift:139`) kiểm tra lại các bước có thể
   kiểm tra ngầm (Xcode, tài khoản, store button) qua
   `ToolchainProbe.shared.snapshot()`; một bước vừa xong thì tự nhảy sang bước
   tiếp (`stepCompleted`, `:124-131`).
5. Hết các bước thì màn hình chào mừng với tiêu đề "Sẵn sàng khi bạn cần"
   (`copy-onboarding.json:192`), ba cách thêm extension ("Thả extension vào
   cửa sổ", "Add to Safari trên Chrome Web Store", "Nhập các extension đã có trong
   Chrome") và nút "Nhập từ trình duyệt" (mở luôn sheet import) hoặc "Bắt đầu"
   (`SetupView.swift:488`). Bấm xong thì `finish` ghi `setupDone`, đóng setup
   và hẹn `IntroWindow.showIfDue()` sau 0.6 giây (`SetupFlow.swift:78-84`) — xem
   [intro.md](intro.md).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Setup/SetupFlow.swift:12` | `Step` enum (xcode, appleAccount, diskAccess, storeButton) ở `:12`; `AccountState` ở `:17`; `startIfFreshInstall` ở `:55`; `start()` ở `:66` (cũng đánh dấu `storeButtonPromptSeen` ở `:69` để không hỏi hai lần về store button); `finish(openImport:)` ở `:78`; `steps`/`canImport` ở `:96-101`; `refresh()` ở `:139`; `checkDiskAccess()` ở `:192`; `isDone(_:)` ở `:205` |
| `Sources/Features/Setup/SetupView.swift:8` | View: `body` ở `:32` (checklist ↔ màn chào mừng, refresh khi app active ở `:54-56`); `header` ở `:85`; `card`/`row` ở `:110`, `:125`; `perform(_:)` ở `:341` (hành động của từng bước: mở App Store/Xcode, Cài đặt hệ thống, Cài đặt Safari); `titleKey`/`descriptionKey` ở `:398`/`:407`; `SetupWelcome` ở `:488` |

Phụ thuộc chính: `ToolchainProbe` (`Sources/Core/ToolchainProbe.swift`) cho
trạng thái Xcode/team; `CLIRunner.XcodeStatus` (`Sources/CLIRunner.swift:195`);
`ChromeImport.hasBrowsers` (`Sources/Features/ChromeImport/ChromeImportView.swift:15`)
để quyết định có hiện bước disk access; `BrowserProfiles.privacySettingsURL`
(`Sources/Features/Shared/ChromiumBrowsers.swift:103`); `AdHocGuideSheet`
(`Sources/Features/Main/AdHocGuideSheet.swift:6`).

## Trạng thái hiện tại

- Xong: cả bốn bước và màn chào mừng đều đang chạy. Bước disk access chỉ xuất
  hiện khi có trình duyệt Chromium (`SetupFlow.swift:97`) — đó là hành vi có
  chủ ý, không phải thiếu.
- `start()` ghi `storeButtonPromptSeen` để sheet một lần ở màn hình chính không
  hỏi lại (`SetupFlow.swift:69`) — đã kiểm chứng ở `Sources/UserModeView.swift:37`.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 2 file của feature.
ls Sources/Features/Setup    # SetupFlow.swift, SetupView.swift

# 2. Các mốc của SetupFlow.
grep -n "enum Step\|func startIfFreshInstall\|func start()\|func finish\|var steps\|func isDone" Sources/Features/Setup/SetupFlow.swift
# kỳ vọng lần lượt: :12, :55, :66, :78, :96, :205

# 3. Caller ở App.swift: setup thay màn hình chính, chạy khi app appear.
grep -n "setup.isActive\|startIfFreshInstall" Sources/App.swift   # :638, :684, :696

# 4. start() đánh dấu storeButtonPromptSeen; UserModeView đọc cùng cờ.
grep -n "storeButtonPromptSeen" Sources/Features/Setup/SetupFlow.swift Sources/UserModeView.swift   # :69 và :37

# 5. Chuỗi giao diện khớp với bảng copy.
grep -n '"setup.header.title"' Resources/Localization/copy/copy.json         # :702
grep -n '"setup.step.store.title"' Resources/Localization/copy/copy.json     # :792
grep -n '"setup.action.continue"' Resources/Localization/copy/copy.json      # :812
grep -n '"setup.welcome.title"' Resources/Localization/copy/copy-onboarding.json   # :192
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (558 keys)"

# 6. Bước disk access chỉ hiện khi có trình duyệt Chromium.
grep -n "hasBrowsers" Sources/Features/Setup/SetupFlow.swift Sources/Features/ChromeImport/ChromeImportView.swift
# kỳ vọng: SetupFlow.swift:97,:101 và ChromeImportView.swift:15
```

Nếu bất kỳ lệnh nào ở mục 1–6 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
