# Window không lên on-top khi mở từ menu bar / Dock — executor report

Plan: `plans/261201-0000-window-on-top-activation/plan.md`
Ngày: 2026-12-01. Executor: DeepSeek (implementation sub-agent).

## Kết luận ngắn

Hypothesis trong plan **đúng một nửa**. Có hai nguyên nhân độc lập, cùng nằm trên
đường "đưa window lên front từ bên ngoài app":

1. `ActivationPolicy.refresh()` hạ policy về `.accessory` **giữa** một lần
   presentation (đã chứng minh bằng code, sửa bằng "presentation hold").
2. `MainWindow.show()` gọi `NSApp.activate` **ngay trong action của status menu**
   (menu còn đang tracking) rồi mới order front ở pass sau (đã sửa: activation
   dời vào pass sau, cùng chỗ với order front).

Lead của lần delegate trước ("close bị gây ra bởi chính reopen event, không phải
timer chạy nền") **không đứng vững**: không có timer nào tham gia, và không có
đường close nào trong luồng này. Thứ "gây ra" việc cửa sổ không lên top là policy
bị hạ trong lúc activation còn đang ở window server.

## Root cause 1 — policy bị hạ giữa presentation (chứng minh bằng code)

Trạng thái trước khi sửa:

- `ActivationPolicy.policy(for:isActive:)` trả `.regular` **chỉ khi**
  `isActive && có window visible`.
- `refresh()` được gọi **async** (một pass trễ) từ `didBecomeKey`,
  `didDeminiaturize`, `didMiniaturize`, `willClose`, `didBecomeActive`,
  `didResignActive`.
- `MainWindow.show` chạy: `setActivationPolicy(.regular)` →
  `openWindow?(id: "main")` → `NSApp.activate(...)` → `DispatchQueue.main.async {
  makeKeyAndOrderFront }`.

Chuỗi sự kiện khi app đang `.accessory` + inactive (trạng thái bình thường khi
user ở app khác) và user chọn "Mở Agent Duck":

1. `openWindow?(id: "main")` cho window ra đời / lên → phát `didBecomeKey`
   → observer enqueue `refresh()` (block A).
2. Ngay sau đó `MainWindow.show` enqueue block order-front (block B).
3. Block A chạy **trước** block B, trong khi:
   - `NSApp.activate` mới chỉ gửi yêu cầu sang window server, `NSApp.isActive`
     vẫn `false` (didBecomeActive chưa tới), **và/hoặc**
   - window vừa được scene tạo chưa `isVisible`.
   Đúng cả hai vế này, `policy(for:isActive:)` = `.accessory` → `refresh()` gọi
   `setActivationPolicy(.accessory)` **ngay giữa** presentation.
4. Policy bị hạ -> activation đang treo không hoàn tất; block B chỉ
   `makeKeyAndOrderFront` cho một app không active -> window hiện ra nhưng nằm
   sau app mà user đang dùng, và không thành key. Đó đúng là triệu chứng report.

Điểm quan trọng: đây là race thuần tuý theo thứ tự dispatch, không phụ thuộc
timing phần cứng, và nó **chỉ** xảy ra trên đường show-từ-ngoài; đường show do
user bấm trong app thì `isActive` đã `true` từ trước.

## Root cause 2 — activation bị yêu cầu trong lúc menu đang tracking

Action của `NSStatusItem` (`StatusItemController.openMainWindow/openSettings/
openBriefing/convert/importFromBrowsers`) chạy khi menu của status item còn đang
mở. `NSApp.activate(ignoringOtherApps:)` gọi từ đó là đường không đáng tin (đây
là hành vi AppKit đã biết, không phải suy đoán từ code của repo này) — nên đưa
activation vào cùng pass async với `makeKeyAndOrderFront`, sau khi menu đã đóng.

Bằng chứng mức độ: root cause 1 chứng minh được hoàn toàn bằng code + test
(pure function). Root cause 2 là biện pháp phòng ngừa theo hành vi AppKit đã
biết; tôi không dựng được phép đo tự động cho nó trong repo này.

## Cách sửa

- `Sources/Features/Shared/ActivationPolicy.swift`
  - Thêm **presentation hold**: `beginPresentation()` ghi một deadline (3s) và
    nâng policy `.regular`; `refresh()` **không** được hạ policy xuống
    `.accessory` khi hold còn hiệu lực.
  - Hold tự nhả theo hai điều kiện: (a) đã "landed" — app active **và** có
    window visible; (b) hết deadline, kèm một `refresh()` hẹn sẵn sau deadline
    để app không bị kẹt `.regular` khi không còn notification nào (kẹt `.regular`
    sẽ làm hỏng chính menu bar trên Space full-screen — lý do tồn tại của policy
    này).
  - `policy(for:isActive:presenting:)` — hàm pure, thêm tham số `presenting`;
    test được toàn bộ bảng chân trị.
  - `present(_ window:)` — helper chung: hold + `makeKeyAndOrderFront` +
    `activate`. Mọi chỗ show window từ ngoài scene đi qua đây.
- `Sources/SettingsWindowController.swift`
  - `MainWindow.show`: `ActivationPolicy.beginPresentation()` trước mọi thứ;
    `NSApp.activate` dời vào block async (trước `makeKeyAndOrderFront`).
  - `SettingsWindowController`: bỏ `setActivationPolicy(.regular)` ở `show`,
    `showWindow` override dùng `ActivationPolicy.present(window)`.
- `Sources/Features/Intro/IntroView.swift`, `WhatsNewView.swift`: cùng pattern,
  cùng helper.
- `Sources/App.swift`: `applicationShouldHandleReopen` — giữ hold, và khi app đã
  có window thì tự gọi `MainWindow.show()` rồi trả `false` (default reopen của
  AppKit không order front window mà SwiftUI còn giữ sau khi user đóng). Khi
  không có window nào, vẫn trả `true` để hệ thống reopen, nhưng có hold nên
  `didBecomeActive` không hạ policy giữa restore.
- `Sources/Features/Health/DiagnosticsExport.swift`, `StatsExport.swift`: hai
  panel save cũng show từ menu Help -> dùng `beginPresentation()` thay vì
  `setActivationPolicy(.regular)` trần.

Không thêm file nguồn mới (không phải đụng `project.yml` / `xcodeproj`), không
đụng `Engine/`, không thêm chuỗi nào cần localization, không có tên/đường dẫn
clean-room.

## Rà soát các đường show window khác

| Đường vào | Trước | Sau |
|---|---|---|
| Status menu → Mở Agent Duck / Convert / Import | `MainWindow.show` | hold + activate sau pass |
| Dock double-click / Finder / Spotlight | `setActivationPolicy(.regular)`, trông vào AppKit | hold + `MainWindow.show()` khi có window |
| Notification click (`NotificationRouter`) | `MainWindow.show` / `HealthNotifications.openSettings` | hưởng cả hai fix |
| `vibeduck://install|remove` | `MainWindow.show` + `ExternalRequestDialog` | hưởng fix |
| ⌘O, ⌘⇧I, Help menu (Briefing, What's New) | `MainWindow.show` / `IntroWindow.show` / `WhatsNewWindow.show` | hưởng fix |
| `HealthNotifications.openSettings` | `SettingsWindowController.show` | hưởng fix |
| Export diagnostics / stats (Help menu) | `setActivationPolicy(.regular)` | `beginPresentation()` |
| `UndoRemovalWindow` panel | không activate (panel phụ, `TestHost` guard) | giữ nguyên — không phải đường "đưa app lên front" |
| `Updater.showDevBuildNotice`, `ExternalRequestDialog.ask`, `StatusItemController.checkForUpdates` | `NSApp.activate` rồi `NSAlert`/Sparkle | giữ nguyên — không có app window để order front, và đổi chúng là ngoài phạm vi bug |

Hành vi menu bar được giữ: click icon **không** activate app (vẫn là menu của
AppKit, không action, không đổi policy lúc click); `.accessory` vẫn là trạng thái
khi user rời app, nên menu vẫn mở được trên Space full-screen của app khác.
`TestHost.isRunning` vẫn chặn mọi thay đổi policy/window trong test.

## Tests

- `Tests/ActivationPolicyTests.swift`: cập nhật 5 test cũ sang chữ ký mới, thêm 2:
  - `testAPresentationInFlightKeepsTheAppRegularBeforeItLands` — chính là trạng
    thái race (inactive, window chưa visible, đang presenting) phải là `.regular`.
  - `testAFinishedPresentationLeavesThePolicyToTheUsualRule` — hết presenting thì
    luật cũ quyết định lại (`.accessory` khi user ở app khác).
- `Tests/MainWindowTests.swift`: thêm
  `testPrefersTheVisibleWindowWhenTheSceneKeepsAClosedOne` — cửa sổ scene còn giữ
  sau khi user đóng không được thắng cửa sổ đang hiện (nếu không, reopen trông
  như không làm gì).

884 test, 0 failure.

## Điều chưa verify được

- Không có phép đo end-to-end tự động cho hành vi "app lên front" (cần GUI
  session + app thật + thao tác chuột vào status item/Dock). Việc xác nhận cuối
  cùng vẫn là thao tác tay: đang ở app khác → click "Mở Agent Duck" → window phải
  lên trước và thành key; đóng window → double-click Dock icon → window trở lại.
- Chưa kiểm tra trên máy có Space full-screen của app khác đang mở (tình huống
  gốc của `ActivationPolicy`); deadline 3s là con số chọn theo kinh nghiệm, không
  phải từ phép đo.

Status: DONE
FINDINGS: Hai nguyên nhân. (1) `ActivationPolicy.refresh()` chạy async một pass sau `didBecomeKey`/`didBecomeActive`, nên trong lúc `NSApp.isActive` còn false và window chưa visible nó đọc trạng thái thành "menu bar state" và `setActivationPolicy(.accessory)` ngay giữa presentation — activation treo bị huỷ, window hiện nhưng ở sau app khác, không thành key. Chứng minh bằng thứ tự dispatch trong `MainWindow.show` (openWindow → refresh enqueue → async order front) cộng bảng chân trị `policy(for:isActive:)`. (2) `NSApp.activate` được gọi ngay trong action của status menu khi menu còn tracking, trước khi order front, nên activation không đáng tin; đã dời vào pass async. Fix: presentation hold (deadline 3s, tự nhả khi landed hoặc hết hạn, kèm refresh hẹn sẵn) + helper `ActivationPolicy.present(_:)`, áp cho MainWindow.show, SettingsWindowController, IntroWindow, WhatsNewWindow, applicationShouldHandleReopen (tự show khi có window) và hai export panel. Lead "close do reopen event" của lần trước bị bác bỏ: không có timer và không có đường close trong luồng này.
TESTS: `xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -derivedDataPath .build/test-dd PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` → **TEST SUCCEEDED**, 884 test, 0 failure (chạy cả default và `-parallel-testing-enabled NO`); `xcodegen generate` + check stale `Vibeduck.xcodeproj` → sạch; các bước còn lại của `bash scripts/test.sh` chạy lẻ từng bước (shell của môi trường này chặn background process nên không chạy được cả script một lượt): `test-appcast-insert.sh`, `test-release-dry-run.sh`, `test-resign-refusal.sh`, `gen-copy.py --check`, `test-localization-literals.sh`, và phần batch-test picker/stats/reports → tất cả "ok". Test mới: `testAPresentationInFlightKeepsTheAppRegularBeforeItLands`, `testAFinishedPresentationLeavesThePolicyToTheUsualRule`, `testPrefersTheVisibleWindowWhenTheSceneKeepsAClosedOne`. Commit local, chưa push.
OBJECTIONS: (1) `bash scripts/test.sh` không chạy được nguyên khối trong môi trường này (mỗi lệnh shell bị cắt ở 300s và process nền bị kill) — tôi chạy đúng các bước của nó lần lượt và ghi rõ ở trên; nếu QC muốn một lần chạy nguyên script thì cần máy local. (2) Con số hold 3s là kinh nghiệm, không đo; nếu thấy cửa sổ chậm lên trên máy yếu, tăng `presentationHold`. (3) Việc "app lên front" cuối cùng vẫn cần một lần thao tác tay để xác nhận trên GUI thật.
