# Thành phần dùng chung (Features/Shared)

Các khối mà nhiều feature cùng dùng: thanh menu và icon của nó, hàng đợi
convert, danh sách trình duyệt nhân và extension, khôi phục history, và các
khối nhỏ (glyph, filter, log, copy theo mode). Tất cả được khởi động hoặc đọc
from `VibeduckApp.bootstrap()` và các view ở `Sources/App.swift`,
`Sources/SettingsView.swift`, `Sources/UserModeView.swift`.

## Người dùng thấy gì

1. **Thanh menu (menu bar).** `StatusItemController` cài một `NSStatusItem` với
   menu gán sẵn để AppKit tự mở menu khi bấm (không đi qua SwiftUI, tránh click
   bị nuốt) — cài ở `Sources/App.swift:226`, menu dựng lại toàn bộ mỗi lần mở
   (`menuNeedsUpdate`, `StatusItemController.swift:184-189`). Menu gồm: dòng trạng
   thái in hoa (`Sẵn sàng` / `Đang chuyển đổi…` / `Có extension cần chú ý`, key
   `menubar.status.*`), mục cảnh báo sức khoẻ nếu có, `Mở Agent Duck`,
   `Chuyển đổi extension…` (⌘O, key `menubar.menu.convert_action`), `Nhập từ
   trình duyệt…` (⇧⌘I, key `menubar.menu.import_action`), submenu `Extension đã
   chuyển đổi` (key `menubar.menu.deliveries`, 8 mục mới nhất rồi `…và %d nữa`,
   trống thì hiện `Chưa có extension nào được chuyển đổi`), `Cài đặt…`,
   `Hướng dẫn sử dụng…`, `Kiểm tra cập nhật…`, `Thoát Agent Duck`.
2. **Icon thanh menu.** `MenuBarIconState` tính một `look` từ mode hiện tại,
   có cần chú ý không (chấm **đỏ**), có bản cập nhật không (chấm xanh, trừ khi
   đã có chấm đỏ), và đang convert không (icon "thở" hai trạng thái mỗi 0,6 giây
   trừ khi bật Reduce Motion). `MenuBarMark` vẽ sẵn 12 look (2 mode × 3 badge ×
   2 độ mờ) và cache, để đổi icon không phải vẽ lại (`MenuBarMark.swift:38-68`).
   Look do `MenuBarIconState.look` quyết định ở `MenuBarIconState.swift:87-105`.
3. **Chẩn đoán thanh menu.** `MenuBarDiagnostics` là ring buffer 40 sự kiện
   (bắt đầu/kết thúc tracking menu, app active, các cú bấm chuột được phân loại
   thô: trong/ngoài status item và vùng menu bar) — **không** lưu toạ độ thô vì
   báo cáo có thể được gửi đi (`MenuBarDiagnostics.swift:46`, `:59-119`). Bắt đầu
   ghi ở `Sources/App.swift:222`; phần này chỉ được đọc bởi export chẩn đoán
   (xem [health.md](health.md)).
4. **Activation policy.** `ActivationPolicy` giữ app ở `.accessory` khi người
   dùng không ở trong app, để menu của status item vẫn mở được trên Space toàn
   hình của app khác; `.regular` khi đang dùng (`ActivationPolicy.swift:25-67`,
   start ở `Sources/App.swift:229`).
5. **Hàng đợi convert (batch).** Kéo nhiều file hoặc nhập từ trình duyệt mở
   sheet của `ConversionQueueView`: tiêu đề `Đang chuyển đổi theo lô (1/3)`
   (key `queue.header.title` + `queue.progress.count`), thanh tiến trình, mỗi
   hàng một trạng thái (`Đang chờ`, `Đang chuẩn bị…`, `Đang bắt đầu…`, phase
   đang chạy, `Đã xong`, hoặc lý do lỗi), nút `Xem nhật ký` (key
   `queue.action.show_log`) cho hàng lỗi. Footer: đang chạy thì `Hủy hàng đợi`
   (key `queue.action.cancel`), xong rồi thì `Đóng`, `Thử lại mục lỗi`
   (key `queue.action.retry_failed`) nếu có mục lỗi có thể chạy lại, và `Mở Cài
   đặt Safari` (key `store.prompt.action.open_safari`) nếu có ít nhất một mục
   thành công — vì Safari giữ extension mới chuyển ở trạng thái tắt cho tới khi
   người dùng bật. Hàng đợi chạy tuần tự qua đúng luồng một lần convert, và câu
   hỏi ký (ad-hoc) chỉ hỏi một lần cho cả lô (`ConversionQueue.swift:167-225`).
6. **Danh sách trình duyệt nhân.** `ChromiumBrowser` liệt kê 9 trình duyệt dùng
   nhân Chromium (Chrome, Chrome Beta, Chrome Canary, Chromium, Brave, Edge, Arc,
   Vivaldi, Opera) với đường dẫn profile dưới `~/Library/Application Support`
   (`ChromiumBrowsers.swift:5-50`); `BrowserProfiles` đọc các profile có thư mục
   `Extensions`, và phát hiện profile bị macOS chặn đọc (EPERM) để gợi ý bật
   Full Disk Access (`blocked()` và `privacySettingsURL` ở `:88-103`). Edge và
   Opera không dùng Chrome Web Store cho id của mình.
7. **Nhận diện extension.** `ExtensionIdentity.chromeId(forSource:)` suy ra Chrome
   extension id từ đường dẫn (thư mục `Extensions/<id>/<version>` hoặc file
   `<id>.crx`) hoặc từ trường `key` trong `manifest.json` (128 bit đầu của
   SHA-256, viết bằng chữ a–p) — dùng cho trang chính thức và mang cài đặt sang
   (`ExtensionIdentity.swift:11-27`). `ExtensionGlyph` vẽ icon của extension hoặc
   ô chữ cái đầu nếu không có icon (`ExtensionGlyph.swift:6-33`). Danh sách
   extension lọc theo tên không phân biệt hoa thường/dấu (kể cả `đ`→`d`) và có
   thể chỉ hiện mục lỗi (`ExtensionListFilter.swift:10-31`).
8. **Khôi phục history.** Nếu người dùng xoá app và cài lại (mất Application
   Support) nhưng các `.app` đã chuyển vẫn còn trong `~/Applications` hoặc
   `/Applications`, `ExtensionRecovery` quét các folder đó, nhận ra app chuyển
   đổi qua tiền tố bundle id của app và của engine cũ cộng với việc có một
   `.appex` kiểu `com.apple.Safari.web-extension`, rồi khôi phục bản ghi vào
   history (`ExtensionRecovery.swift:31`, `:53-82`; chạy ở
   `Sources/ConverterViewModel+Lifecycle.swift:15`). App Store extension có bundle
   id của nhà phát triển khác nên không bị nhận nhầm.
9. **Yêu cầu từ bên ngoài (`vibeduck://`).** Một trang web có thể mở URL
   `vibeduck://install/...` và `vibeduck://remove/...`; app luôn hỏi trong chính
   nó trước khi làm gì: `Cài %@ từ Chrome Web Store?` (key
   `confirm.install.title`) hoặc `Gỡ %@ khỏi Safari?` (key `confirm.remove.title`)
   — `ExternalRequestDialog` (`ExternalRequestDialog.swift:8-20`), được gọi ở
   `Sources/App.swift:275` và `:298`. Huỷ hoặc Escape đều không làm gì.
10. **Các khối nhỏ.** `StagedFolder.makeOwnerWritable` biến các entry chỉ đọc
    (store hay phát hành bằng .crx ở chế độ r-x) thành chủ sở hữu ghi được trước
    khi staged (`StagedFolder.swift:7-18`). `ModeCopy` đọc copy theo mode hiện tại
    trong thân view để view vẽ lại khi đổi mode (`ModeCopy.swift:10-16`).
    `LogExcerpt` hiện 20 dòng cuối của log (`LogExcerpt.swift:9-16`), dùng ở thẻ
    lỗi và popover của hàng đợi.

## File chính

| File | Vai trò | Neo đã kiểm tra |
|---|---|---|
| `Sources/Features/Shared/StatusItemController.swift` | Sở hữu `NSStatusItem` và menu của nó | class `:32`, `install()` `:40`, `makeMenu()` `:85`, `deliveriesItem` `:134`, `statusLine` `:166`, `menuNeedsUpdate` `:184` |
| `Sources/Features/Shared/MenuBarIconState.swift` | Trạng thái look của icon (mode, badge, pulse) | class `:15`, `look(...)` `:87` |
| `Sources/Features/Shared/MenuBarMark.swift` | Vẽ và cache glyph (duck + chấm), 12 look | `Badge` `:10`, `Look` `:30`, `image(for:)` `:61` |
| `Sources/Features/Shared/MenuBarDiagnostics.swift` | Ring buffer sự kiện thanh menu cho chẩn đoán | class `:9`, `capacity` 40 `:46`, `start()` `:59`, `lines()` `:121`, `classify` `:131` |
| `Sources/Features/Shared/ActivationPolicy.swift` | Giữ app `.accessory` khi không active | enum `:23`, `start()` `:25`, `policy(for:isActive:)` `:54` |
| `Sources/Features/Shared/ConversionQueue.swift` | Hàng đợi batch + `QueueItem` | `QueueItem` `:6`, class `:71`, `start` `:167`, `retryFailed` `:227`, `cancel` `:243`, `finish` `:373` |
| `Sources/Features/Shared/ConversionQueueView.swift` | Sheet của hàng đợi | struct `:6` |
| `Sources/Features/Shared/ChromiumBrowsers.swift` | 9 trình duyệt nhân Chromium + profile + phát hiện bị chặn quyền đọc | `ChromiumBrowser` `:5`, `BrowserProfiles.all()` `:74`, `blocked()` `:88`, `privacySettingsURL` `:103` |
| `Sources/Features/Shared/ExtensionIdentity.swift` | Suy Chrome extension id từ path hoặc manifest key | `chromeId(forSource:)` `:11`, `chromeId(fromKey:)` `:21` |
| `Sources/Features/Shared/ExtensionGlyph.swift` | Icon extension hoặc monogram | struct `:6`, `monogram` `:30` |
| `Sources/Features/Shared/ExtensionListFilter.swift` | Lọc danh sách extension theo tên / chỉ-lỗi | `apply` `:10` |
| `Sources/Features/Shared/ExtensionRecovery.swift` | Quét đĩa khôi phục history các extension đã cài | `convertedBundleIDPrefixes` `:31`, `run` `:53`, `scan` `:63`, `read(appAt:)` `:85` |
| `Sources/Features/Shared/ExternalRequestDialog.swift` | Hỏi xác nhận trước `vibeduck://` từ trang web | `confirmInstall` `:8`, `confirmRemove` `:15` |
| `Sources/Features/Shared/StagedFolder.swift` | Bỏ read-only cho bản staged | `makeOwnerWritable` `:7` |
| `Sources/Features/Shared/ModeCopy.swift` | Đọc copy theo mode trong view | struct `:10`, `callAsFunction` `:13` |
| `Sources/Features/Shared/LogExcerpt.swift` | 20 dòng cuối của log | `lineCount` `:9`, `tail(of:)` `:12` |

## Trạng thái hiện tại

- **Xong, đang dùng thật.** Tất cả 16 file đều có caller thật: status item, ghi
  chẩn đoán và activation policy được start ở `Sources/App.swift:222-229`; hàng
  đợi được mọi entry point (kéo thả, nhập từ trình duyệt, shortcut) dùng qua
  `ConversionQueue.shared`; danh sách trình duyệt/profile dùng ở
  `Features/ChromeImport`, `Features/KeepSettings`, `Features/Setup`; filter và
  glyph dùng ở `SettingsView` / `UserModeView`; `ExternalRequestDialog` dùng ở
  `Sources/App.swift:275,298`; `ExtensionRecovery.run` chạy lúc khởi động ở
  `Sources/ConverterViewModel+Lifecycle.swift:15`.
- **Test:** `StatusItemMenuTests` 7, `MenuBarIconStateTests` 7,
  `MenuBarDiagnosticsTests` 16, `ActivationPolicyTests` 5,
  `ConversionQueueFlowTests` 22, `ExtensionRecoveryTests` 14,
  `ExtensionListFilterTests` 7, `ConversionStatsTests` 23.
- **Chưa:** không có test end-to-end cho việc bấm icon thanh menu mở menu thật
  (phần `install()` bị bỏ qua khi chạy test host — `Sources/App.swift:226`), nên
  hành vi click chỉ được kiểm qua `StatusItemMenuTests` đọc menu dựng sẵn.
- **Code chết:** không có file nào trong `Features/Shared/` là code chết.

## Cách kiểm chứng tài liệu này còn đúng

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Đủ 16 file của Features/Shared.
ls Sources/Features/Shared | wc -l    # kỳ vọng: 16

# 2. Các neo dòng chốt.
grep -n "final class StatusItemController\|func makeMenu()\|func menuNeedsUpdate" Sources/Features/Shared/StatusItemController.swift
# kỳ vọng: 32, 85, 184
grep -n "final class ConversionQueue\|func start(_ newItems" Sources/Features/Shared/ConversionQueue.swift
# kỳ vọng: 71, 167
grep -n "case chrome, chromeBeta" Sources/Features/Shared/ChromiumBrowsers.swift   # 6: 9 trình duyệt
grep -n "static let convertedBundleIDPrefixes" Sources/Features/Shared/ExtensionRecovery.swift   # 31

# 3. Các thành phần thanh menu được start trong app thật.
grep -n "MenuBarDiagnostics.start()\|StatusItemController.shared.install()\|ActivationPolicy.start()" Sources/App.swift
# kỳ vọng: 222, 226, 229

# 4. Khôi phục history chạy lúc khởi động.
grep -n "ExtensionRecovery.run" Sources/ConverterViewModel+Lifecycle.swift   # 15

# 5. Các copy key trích dẫn ở trên đều có trong bảng copy.
for k in menubar.status.idle menubar.status.converting menubar.status.needs_attention \
         menubar.menu.open_app menubar.menu.convert_action menubar.menu.import_action \
         menubar.menu.deliveries menubar.deliveries.empty menubar.deliveries.more \
         menubar.menu.settings menubar.menu.briefing menubar.menu.check_updates menubar.menu.quit \
         queue.header.title queue.progress.count queue.status.queued queue.status.preparing \
         queue.status.starting queue.status.done queue.action.cancel queue.action.close \
         queue.action.retry_failed queue.action.show_log queue.finish.delivered \
         queue.summary.turn_on main.failed.copy_log \
         confirm.install.title confirm.install.message confirm.remove.title \
         store.prompt.action.open_safari import.action.cancel; do
  grep -rq "\"$k\":" Resources/Localization/copy/ || echo "THIEU $k"
done
# kỳ vọng: không in gì

# 6. Số test hiện có.
grep -c "func test" Tests/StatusItemMenuTests.swift Tests/MenuBarIconStateTests.swift \
  Tests/MenuBarDiagnosticsTests.swift Tests/ActivationPolicyTests.swift \
  Tests/ConversionQueueFlowTests.swift Tests/ExtensionRecoveryTests.swift Tests/ExtensionListFilterTests.swift
# kỳ vọng: 7, 7, 16, 5, 22, 14, 7
```

Nếu lệnh nào ở mục 1-6 cho kết quả khác mô tả, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ.
