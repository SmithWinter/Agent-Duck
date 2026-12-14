# Thành phần dùng chung (Features/Shared)

Các khối mà nhiều feature cùng dùng: thanh menu và icon của nó, hàng đợi
convert, danh sách trình duyệt nhân và extension, khôi phục history, và các
khối nhỏ (glyph, filter, log, copy theo mode). Tất cả được khởi động hoặc đọc
from `VibeduckApp.bootstrap()` và các view ở `Sources/App.swift`,
`Sources/SettingsView.swift`, `Sources/UserModeView.swift`.

## Người dùng thấy gì

1. **Thanh menu (menu bar).** `StatusItemController` cài một `NSStatusItem` với
   menu gán sẵn để AppKit tự mở menu khi bấm (không đi qua SwiftUI, tránh click
   bị nuốt) — cài ở `Sources/App.swift:253`, menu dựng lại toàn bộ mỗi lần mở
   (`menuNeedsUpdate`, `StatusItemController.swift:322`). Menu gồm: dòng trạng
   thái in hoa (`Sẵn sàng` / `Đang chuyển đổi…` / `Có extension cần chú ý`, key
   `menubar.status.*`), mục cảnh báo sức khoẻ nếu có, `Mở Agent Duck`,
   `Chuyển đổi extension…` (⌘O, key `menubar.menu.convert_action`), `Nhập từ
   trình duyệt…` (⇧⌘I, key `menubar.menu.import_action`), submenu `Chuyển đổi
   gần đây` (key `menubar.menu.recent`, 5 mục mới nhất — `recentCount` — mỗi mục
   mở sheet chi tiết của bản ghi, record có lần cập nhật lỗi mang nhãn
   `menubar.deliveries.update_failed`, record còn file nguồn có thêm submenu
   `Chuyển đổi lại` — key `menubar.recent.convert_again`; lịch sử trống thì hiện
   `Chưa có extension nào được chuyển đổi`, key `menubar.deliveries.empty`),
   `Cài đặt…`,
   `Hướng dẫn sử dụng…`, `Kiểm tra cập nhật…`, `Thoát Agent Duck`.
2. **Icon thanh menu.** `MenuBarIconState` tính một `look` từ mode hiện tại,
   có cần chú ý không (chấm **đỏ**), có bản cập nhật không (chấm xanh, trừ khi
   đã có chấm đỏ), và đang convert không (icon "thở" hai trạng thái mỗi 0,6 giây
   trừ khi bật Reduce Motion). `MenuBarMark` vẽ sẵn 12 look (2 mode × 3 badge ×
   2 độ mờ) và cache, để đổi icon không phải vẽ lại (`MenuBarMark.swift:45-68`).
   Look do `MenuBarIconState.look` quyết định ở `MenuBarIconState.swift:87-105`.
3. **Chẩn đoán thanh menu.** `MenuBarDiagnostics` là ring buffer 40 sự kiện
   (bắt đầu/kết thúc tracking menu, app active, các cú bấm chuột được phân loại
   thô: trong/ngoài status item và vùng menu bar) — **không** lưu toạ độ thô vì
   báo cáo có thể được gửi đi (`MenuBarDiagnostics.swift:46`, `:59-131`). Bắt đầu
   ghi ở `Sources/App.swift:249`; phần này chỉ được đọc bởi export chẩn đoán
   (xem [health.md](health.md)).
4. **Activation policy.** `ActivationPolicy` giữ app ở `.accessory` khi người
   dùng không ở trong app, để menu của status item vẫn mở được trên Space toàn
   hình của app khác; `.regular` khi đang dùng. Lúc bàn giao một window cho người
   dùng từ ngoài app (status menu, Dock, `vibeduck://`), policy được giữ
   `.regular` tối đa 3 giây cho tới khi window lên thật, để `refresh()` không hạ
   nó giữa lúc activation còn ở window server (`ActivationPolicy.swift:34-160`,
   start ở `Sources/App.swift:256`).
5. **Hàng đợi convert (batch)** nay nằm ở feature BatchConvert — xem
   [batch-convert.md](batch-convert.md) (`Sources/Features/BatchConvert/ConversionQueue.swift`
   và `ConversionQueueView.swift`). Shared không còn giữ hàng đợi nữa.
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
   (`ExtensionIdentity.swift:11-27`). `HistoryIcon` vẽ icon của extension hoặc
   ô chữ cái đầu nếu không có icon (`Sources/Design/Components.swift:131`).
   Danh sách extension lọc theo tên không phân biệt hoa thường/dấu (kể cả
   `đ`→`d`) và có thể chỉ hiện mục lỗi (`ExtensionListFilter.swift:43`).
8. **Khôi phục history.** Nếu người dùng xoá app và cài lại (mất Application
   Support) nhưng các `.app` đã chuyển vẫn còn trong `~/Applications` hoặc
   `/Applications`, `ExtensionRecovery` quét các folder đó, nhận ra app chuyển
   đổi qua tiền tố bundle id của app (và hai tiền tố cũ) cộng với việc có một
   `.appex` kiểu `com.apple.Safari.web-extension`, rồi khôi phục bản ghi vào
   history (`ExtensionRecovery.swift:174`, `:214-283`; chạy ở
   `Sources/ConverterViewModel+Lifecycle.swift:18`). App Store extension có bundle
   id của nhà phát triển khác nên không bị nhận nhầm.
9. **Phân loại extension gốc với extension đã chuyển.** `ExtensionOrigin`
   (`ExtensionRecovery.swift:15`) là chỗ duy nhất quyết định một app là
   `.converted` hay `.native`: `of(appAt:)` (`:42`) đọc
   `Contents/Info.plist` + tìm appex Safari và trả `nil` khi app không phải host
   extension nào cả; `isNative(appAt:)` (`:93`) là bản một-lần-đọc dùng cho
   đường chạy trên main thread (row trong Settings, danh sách ký lại). Tiền tố
   `com.agentduck.`/`com.vibeduck.`/`com.viaduct.` nằm ở
   `ExtensionRecovery.convertedBundleIDPrefixes` (`:174`). Nhờ vậy quét và ký lại
   **biết** app nào là của mình: `read(appAt:)` chỉ nhận converted (`:254`), còn
   `ExtensionResigner.health` (`ExtensionResigner.swift:323`) và
   `BulkActions.resignTargets` (`BulkActions.swift:67`) loại native ra — trước
   đây một app native trong `~/Applications` bị bỏ qua im lặng khi quét và lọt
   vào lượt ký lại rồi fail. Bundle id không đọc được thì **không** bị coi là
   native.
10. **Yêu cầu từ bên ngoài (`vibeduck://`).** Một trang web có thể mở URL
   `vibeduck://install/...` và `vibeduck://remove/...`; app luôn hỏi trong chính
   nó trước khi làm gì: `Cài %@ từ Chrome Web Store?` (key
   `confirm.install.title`) hoặc `Gỡ %@ khỏi Safari?` (key `confirm.remove.title`)
   — `ExternalRequestDialog` (`ExternalRequestDialog.swift:8-20`), được gọi ở
   `Sources/App.swift:307` và `:330`. Huỷ hoặc Escape đều không làm gì.
11. **Các khối nhỏ.** `StagedFolder.makeOwnerWritable` biến các entry chỉ đọc
    (store hay phát hành bằng .crx ở chế độ r-x) thành chủ sở hữu ghi được trước
    khi staged (`StagedFolder.swift:7-18`). `ModeCopy` đọc copy theo mode hiện tại
    trong thân view để view vẽ lại khi đổi mode (`ModeCopy.swift:10-16`).
    `LogExcerpt` hiện 150 dòng cuối của log (`lineCount`), dùng ở thẻ lỗi và
    popover của hàng đợi. Thẻ lỗi truyền thêm `headerSummary` (dải header đỏ
    trên cùng hộp, nền `surface` phủ `accentRed` 10%) và `copyErrorText` (nút
    Copy Error); hai tham số mặc định nil nên popover giữ nguyên khối log trơn.
    Mỗi dòng được tô màu theo nhóm qua `LogLineStyle` — `$` là `primaryText`,
    `✗` / `[stderr]` / `error:` / `fatal:` là `accentRedText`, `⚠︎` / `warning`
    là `accentYellowText`, còn lại `body` — và `TerminalLogView` dùng chung
    đúng helper đó, nên một dòng đọc giống nhau ở cả hai nơi.
    `FailureTechnicalDetail` (`Sources/Conversion/`) gom lý do gốc, `detail` và
    đuôi stderr của lần chạy lỗi, giới hạn 20 dòng / 1.200 ký tự.

## File chính

| File | Vai trò | Neo đã kiểm tra |
|---|---|---|
| `Sources/Features/Shared/StatusItemController.swift` | Sở hữu `NSStatusItem` và menu của nó | class `:33`, `install()` `:41`, `makeMenu()` `:185`, `recentItem` `:261`, `statusLine` `:304`, `menuNeedsUpdate` `:322` |
| `Sources/Features/Shared/MenuBarIconState.swift` | Trạng thái look của icon (mode, badge, pulse) | class `:15`, `look(...)` `:87` |
| `Sources/Features/Shared/MenuBarMark.swift` | Vẽ và cache glyph (duck + chấm), 12 look | `Badge` `:10`, `Look` `:30`, `image(for:)` `:61` |
| `Sources/Features/Shared/MenuBarDiagnostics.swift` | Ring buffer sự kiện thanh menu cho chẩn đoán | class `:9`, `capacity` 40 `:46`, `start()` `:59`, `lines()` `:121`, `classify` `:131` |
| `Sources/Features/Shared/ActivationPolicy.swift` | Giữ app `.accessory` khi không active | enum `:23`, `start()` `:34`, `beginPresentation()` `:85`, `needsHold(for:isActive:)` `:105`, `policy(for:isActive:presenting:)` `:142` |
| `Sources/Features/Shared/ChromiumBrowsers.swift` | 9 trình duyệt nhân Chromium + profile + phát hiện bị chặn quyền đọc | `ChromiumBrowser` `:5`, `BrowserProfiles.all()` `:74`, `blocked()` `:88`, `privacySettingsURL` `:103` |
| `Sources/Features/Shared/ExtensionIdentity.swift` | Suy Chrome extension id từ path hoặc manifest key | `chromeId(forSource:)` `:11`, `chromeId(fromKey:)` `:21` |
| `Sources/Features/Shared/ExtensionListFilter.swift` | Lọc danh sách extension theo tên / chỉ-lỗi | `apply` `:43` |
| `Sources/Features/Shared/ExtensionRecovery.swift` | Quét đĩa khôi phục history các extension đã cài | `ExtensionOrigin` `:15`, `convertedBundleIDPrefixes` `:174`, `run` `:200`, `scan` `:211`, `read(appAt:)` `:251` |
| `Sources/Features/Shared/ExternalRequestDialog.swift` | Hỏi xác nhận trước `vibeduck://` từ trang web | `confirmInstall` `:8`, `confirmRemove` `:15` |
| `Sources/Features/Shared/StagedFolder.swift` | Bỏ read-only cho bản staged | `makeOwnerWritable` `:7` |
| `Sources/Features/Shared/ModeCopy.swift` | Đọc copy theo mode trong view | struct `:10`, `callAsFunction` `:13` |
| `Sources/Features/Shared/LogExcerpt.swift` | 150 dòng cuối của log, dải header lỗi tuỳ chọn và nút Copy Error | `lineCount` `:18`, `tail(of:)` `:21`, `body` `:28` |
| `Sources/Features/Shared/LogLineStyle.swift` | Nhóm và màu của một dòng log, dùng chung với `TerminalLogView` | `Kind` `:10`, `kind(for:)` `:23`, `color(for:)` `:35` |
| `Sources/Features/Shared/OriginLabel.swift` | Chip nguồn extension trên hàng và thẻ chi tiết | struct `:9`, `textKey(for:)` `:44`, `symbol(for:)` `:56`, `label(mode:)` `:96` |
| `Sources/Features/Shared/TerminalLogView.swift` | Panel log kiểu terminal với reveal từng dòng; màu dòng lấy từ `LogLineStyle` | `TerminalReveal` `:5`, `advance` `:18`, `window(of:)` `:30`, struct `:41`, `TerminalLogPanel` `:161` |

## Trạng thái hiện tại

- **Xong, đang dùng thật.** Tất cả 16 file đều có caller thật: status item, ghi
  chẩn đoán và activation policy được start ở `Sources/App.swift:249-256`; danh
  sách trình duyệt/profile dùng ở
  `Features/ChromeImport`, `Features/KeepSettings`, `Features/Setup`; filter và
  glyph dùng ở `SettingsView` / `UserModeView`; `ExternalRequestDialog` dùng ở
  `Sources/App.swift:307,330`; `ExtensionRecovery.run` chạy lúc khởi động ở
  `Sources/ConverterViewModel+Lifecycle.swift:18`; origin label dùng ở
  `SettingsView` / `UserModeView` / thẻ chi tiết; panel log terminal
  (`TerminalLogPanel`) nay chỉ dùng cho sheet log của Extension Updater ở
  `Sources/SettingsView.swift:168`. Luồng cập nhật app tự vẽ scene riêng —
  xem [updates.md](updates.md). (Hàng đợi batch từng nằm ở đây,
  nay ở `Features/BatchConvert/` — xem [batch-convert.md](batch-convert.md).)
- **Test:** `StatusItemMenuTests` 7, `MenuBarIconStateTests` 7,
  `MenuBarDiagnosticsTests` 16, `ActivationPolicyTests` 8,
  `ExtensionRecoveryTests` 22,
  `ExtensionListFilterTests` 17, `ConversionStatsTests` 23.
- **Chưa:** không có test end-to-end cho việc bấm icon thanh menu mở menu thật
  (phần `install()` bị bỏ qua khi chạy test host — `Sources/App.swift:253`), nên
  hành vi click chỉ được kiểm qua `StatusItemMenuTests` đọc menu dựng sẵn.
- **Code chết:** không có file nào trong `Features/Shared/` là code chết.

## Cách kiểm chứng tài liệu này còn đúng

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Đủ 16 file của Features/Shared (hàng đợi batch đã chuyển sang BatchConvert).
ls Sources/Features/Shared | wc -l    # kỳ vọng: 16

# 2. Các neo dòng chốt.
grep -n "final class StatusItemController\|func makeMenu()\|func menuNeedsUpdate" Sources/Features/Shared/StatusItemController.swift
# kỳ vọng: 33, 185, 322
grep -n "case chrome, chromeBeta" Sources/Features/Shared/ChromiumBrowsers.swift   # 6: 9 trình duyệt
grep -n "static let convertedBundleIDPrefixes" Sources/Features/Shared/ExtensionRecovery.swift   # 174
grep -n "enum ExtensionOrigin\|static func of(appAt\|static func isNative(appAt" Sources/Features/Shared/ExtensionRecovery.swift
# kỳ vọng: 15, 42, 93

# 3. Native bị loại khỏi ký lại và khỏi danh sách lỗi.
grep -n "ExtensionOrigin.isNative(appAt" Sources/Features/Resign/ExtensionResigner.swift Sources/Features/Health/BulkActions.swift
# kỳ vọng: ExtensionResigner.swift 133 (chặn trước khi copy) và 323 (health), BulkActions.swift 67 (target list)

# 4. Các thành phần thanh menu được start trong app thật.
grep -n "MenuBarDiagnostics.start()\|StatusItemController.shared.install()\|ActivationPolicy.start()" Sources/App.swift
# kỳ vọng: 249, 253, 256

# 5. Khôi phục history chạy lúc khởi động.
grep -n "ExtensionRecovery.run" Sources/ConverterViewModel+Lifecycle.swift   # 18 và 55

# 6. Các copy key trích dẫn ở trên đều có trong bảng copy.
for k in menubar.status.idle menubar.status.converting menubar.status.needs_attention \
         menubar.menu.open_app menubar.menu.convert_action menubar.menu.import_action \
         menubar.menu.recent menubar.recent.convert_again menubar.deliveries.empty menubar.deliveries.more \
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

# 7. Số test hiện có.
grep -c "func test" Tests/StatusItemMenuTests.swift Tests/MenuBarIconStateTests.swift \
  Tests/MenuBarDiagnosticsTests.swift Tests/ActivationPolicyTests.swift \
  Tests/ExtensionRecoveryTests.swift Tests/ExtensionListFilterTests.swift
# kỳ vọng: 8, 7, 16, 8, 44, 13
```

Nếu lệnh nào ở mục 1-6 cho kết quả khác mô tả, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ.
