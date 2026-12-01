# Deep review vòng 2 — fix window-on-top (DeepSeek, 2026-12-01)

Phạm vi review: toàn bộ diff `6577880..HEAD` (b3bfedc fix chính, 8ffeffa report vòng 1,
4cc52e0 PM fix F1/F2, f77e6a2 report QC) cộng với phần sửa của vòng này.

Commit của vòng này (local, chưa push):

- `5ebc910 fix(menubar): take no presentation hold when the window is already up`
- `85ce33c docs(shared): follow the activation policy through the presentation hold`

## Kết luận ngắn

Fix của b3bfedc + 4cc52e0 đúng về hướng: hold đăng ký trước khi order front là thứ
chặn được `refresh()` hạ policy giữa lúc activation còn ở window server, và deadline
3s là lối thoát bắt buộc để status menu còn mở được trên Space full-screen. Vòng này
tìm được **một lỗi thật còn sót** (F1: hold bị treo 3s khi presentation bắt đầu từ
trong app — đúng lớp lỗi mà fix này sinh ra, không phải lỗi cũ) và một **docs drift do
chính diff gây ra** (F9). Cả hai đã sửa kèm test. Các mục còn lại kiểm tra xong,
không thấy lỗi thật.

## Findings

### F1 (major — đã fix ở `5ebc910`): hold bị treo quá hạn dùng khi bring-to-front bắt đầu từ trong app

Chuỗi bằng chứng:

1. `beginPresentation()` cũ đăng ký hold **vô điều kiện** cho mọi lần bring-to-front
   (ActivationPolicy.swift:85, bản trước fix).
2. Hold chỉ được nhả ở `refresh()` khi **đồng thời** `NSApp.isActive` và có window đếm
   được (ActivationPolicy.swift:57-59), hoặc khi hết deadline (:60).
3. Caller trong app: `MainWindow.show()` giờ gọi `beginPresentation()`
   (SettingsWindowController.swift:95). Rất nhiều chỗ gọi `MainWindow.show()` **khi
   user đang ở trong app và main window đang là key window** — ví dụ
   `ConversionQueue.swift:237` (từ chối một batch vì đang chạy flow khác, comment ngay
   trên nói "the window comes forward") và `ConverterViewModel.swift:456` (đưa alert
   ad-hoc lên main window).
4. Ở trạng thái đó **không có notification nào được post**: `makeKeyAndOrderFront`
   trên window đã key (SettingsWindowController.swift:113) không post
   `didBecomeKey`, và `activate` trên app đã active (SettingsWindowController.swift:102)
   không post `didBecomeActive`. Không có `refresh()` ⇒ hold sống hết 3 giây.
5. Hệ quả A — user rời app trong 3 giây đó: `didResignActive` → `refresh()` thấy
   `presentationInFlight` đúng, nhưng điều kiện nhả cần `isActive` nên **không nhả**,
   rồi tính `policy(..., presenting: true)` = `.regular` (ActivationPolicy.swift:142).
   App thành `.regular` trong lúc inactive — đúng trạng thái làm menu status item
   không mở được trên Space full-screen của app khác và cú click kéo user sang Space
   khác (lý do tồn tại của cả file, ActivationPolicy.swift:5-22).
6. Hệ quả B — user đóng window cuối trong 3 giây đó: `willClose` → `refresh()` thấy
   `isActive` true nhưng `hasWindow` false ⇒ không nhả ⇒ `.regular` khi không còn
   window: Dock icon và Cmd-Tab entry còn thêm tối đa 3 giây. Trước b3bfedc điều này
   không thể xảy ra (không có hold) — đây là regression do chính fix sinh ra.

Fix: thêm `needsHold(for:isActive:)` (ActivationPolicy.swift:105) = đúng luật
`policy(..., presenting: false) == .accessory`, và `beginPresentation()` chỉ đăng ký
hold khi hàm này trả true (ActivationPolicy.swift:96). Không làm yếu presentation thật:
ở trạng thái bị bỏ qua, luật nhả (:57-59) vốn đã nhả hold ngay ở lần `refresh()` đầu
tiên, nên hold đó không bảo vệ được gì.

Test: `ActivationPolicyTests.swift:86` — 5 assertion, gồm cả case window của status
item (`level == .statusBar`, app active) **vẫn phải** lấy hold, để fix không vô tình
tắt hold cho đường thật.

### F2 (info — không sửa): một deadline dùng chung cho nhiều presentation chồng nhau

`presentationDeadline` là một biến duy nhất (ActivationPolicy.swift:97). Timer
`asyncAfter` của presentation trước (:98-100) có thể chạy `refresh()` giữa presentation
sau và xoá deadline của presentation sau ở :58. Không thể đổi policy ngay trong lần
refresh đó (vì điều kiện xoá chính là trạng thái mà `policy(presenting: false)` đã cho
`.regular`), nên không phải lỗi hiện tại — nhưng nó bỏ mất lớp bảo vệ của presentation
mới nếu trạng thái đổi ngay sau đó. Muốn đóng hẳn thì cần generation counter. Không
đáng đổi bây giờ; ghi lại để người sau biết.

### F3 (info — ngoài phạm vi, giữ nguyên): ba đường vẫn `activate` từ ngữ cảnh menu bar mà không có hold

`ExternalRequestDialog.swift:24`, `StatusItemController.swift:250` (checkForUpdates),
`Updater.swift:152`. Cùng lớp triệu chứng, không bị diff này đụng tới. QC vòng 1 đã ghi
nhận; vòng này xác nhận vẫn còn và **không** mở rộng diff.

### F4 (info): `applicationShouldHandleReopen` — thứ tự guard đúng

- App hidden (Cmd+H) → `true` (App.swift:156): chỉ đường default mới unhide, và hold đã
  đặt trước đó (App.swift:150) nên `refresh()` trong lúc unhide không hạ policy.
- Không có main window → `true` (App.swift:159): default restore là đường duy nhất;
  nhánh `reopen()` của `MainWindow.show` chỉ dùng khi `openWindow == nil`.
- Có window (kể cả minimized; `isHidden` không bật khi chỉ minimized) →
  `MainWindow.show()` + `false` (App.swift:160-161): deminiaturize, order front, và
  `animateOpen` chỉ chạy khi `!wasOnScreen` (SettingsWindowController.swift:111-114) nên
  re-focus không nháy. Tham số `flag` không dùng — thẩm mỹ, QC đã ghi (F5 vòng 1).

### F5 (info): nhánh `mainWindow() == nil` với `openWindow != nil`

SettingsWindowController.swift:104-108: pass async của ta chỉ activate; window do scene
tạo ở pass sau do chính `openWindow` đưa ra trước. Không có đường nào để window mới
"không được ai order front": hoặc `openWindow` lo, hoặc nhánh `reopen()` lo
(SettingsWindowController.swift:159-169). Chấp nhận.

### F6 (info): `present()` khi window bị close giữa chừng

ActivationPolicy.swift:118-124: closure giữ window theo kiểu mạnh và chỉ lệch **một
pass** run loop; close của các controller này là đường do user bấm (willClose →
`shared = nil`), không chen được vào cùng pass đó. `makeKeyAndOrderFront` trên window đã
close không xảy ra trên thực tế. Không sửa.

### F7 (info): đường click status item không đổi

Diff không chạm `StatusItemController.swift` (`menuNeedsUpdate` :213,
`openMainWindow` :222 giữ nguyên), nên chuyện "click icon không activate app" vẫn đúng;
`activate` duy nhất còn lại trong file là `checkForUpdates` :250 (F3).

### F8 (info): phạm vi

Không đụng `Engine/`; không thêm localization key (`gen-copy.py --check`: 511 key, không
đổi); không thêm file ở gốc `Sources/`; không có public contract — `policy(for:isActive:)`
đổi chữ ký nhưng là enum internal, mọi caller đã cập nhật; clean-room: diff không có
tham chiếu đối thủ nào. `ActivationPolicyTests` không gọi `showWindow`/`show()` nào nên
`NSApp.activate` không lọt vào test host; `TestHost.isRunning` vẫn được tôn trọng ở mọi
đường mới (`beginPresentation` :86, `refresh` :56, `reopen`).

### F9 (minor — đã fix ở `85ce33c`): docs drift do chính diff gây ra

`docs/features/shared.md` trước diff ghi đúng `start()` `:25`, `policy(for:isActive:)`
`:54`, `ActivationPolicy.swift:25-67` và `ActivationPolicyTests` 5 — tất cả **đúng** ở
6577880 (đã đối chiếu `git show 6577880:...`) và bị diff này làm sai. Đã sửa: chữ ký
`policy(for:isActive:presenting:)`, thêm `beginPresentation()`/`needsHold(for:isActive:)`,
test 5 → 8, và mục 4 giờ ghi luôn cơ chế hold (đây là thứ một maintainer có thể làm hỏng).

Drift **có sẵn từ trước**, cố ý không sửa để diff không phình (ghi lại để PM quyết):
`docs/features/shared.md` còn trỏ `Sources/App.swift224/228/231` và kỳ vọng
`222, 226, 229` trong mục "Cách kiểm chứng" — thực tế ở 6577880 đã là 228/232/235, nay
là 244/248/251; `ExtensionRecoveryTests` 22 (thực 33), `ExtensionListFilterTests` 7
(thực 13).

## Đã kiểm tra và thấy không có vấn đề

- `countsAsWindow` / `hasWindow` (ActivationPolicy.swift:154-159): panel (`canBecomeMain`
  false) và window level khác `.normal` không đếm — không đổi trong diff; IntroWindow và
  WhatsNewWindow đều là window `.titled` level `.normal` nên vẫn đếm.
- Observer queue `.main` + `MainActor.assumeIsolated` + `DispatchQueue.main.async` trong
  `start()` (:34-52): mọi `refresh()` do notification chạy sau pass phát sinh, nên hold
  đặt đồng bộ trước đó luôn được thấy.
- `present()` (ActivationPolicy.swift:118-124): thứ tự order-front rồi activate trong
  cùng pass async; `beginPresentation` chạy đồng bộ trước cả hai.
- Menu bar: không có đường nào set `.regular` chỉ từ việc mở menu.
- Caller `SettingsWindowController.showWindow` (:51-58), `IntroWindow.showWindow`
  (IntroView.swift:288-294), `WhatsNewWindow.showWindow` (WhatsNewView.swift:89-94),
  `DiagnosticsExport` (:125-126), `StatsExport` (:22-23): tất cả đi qua hold; trường hợp
  save panel (panel không đếm ⇒ hold hết hạn sau 3s) là hành vi giống/ tốt hơn code cũ
  (code cũ set `.regular` trần, có thể kẹt vĩnh viễn).

## Tests đã chạy

- `xcodebuild test -only-testing:VibeduckTests/ActivationPolicyTests -only-testing:VibeduckTests/MainWindowTests`
  → 11 test, 0 failure (ActivationPolicyTests 8, MainWindowTests 3).
- Gate nguyên khối `bash scripts/test.sh` (chạy được một lần trong 300s, không phải chia
  bước; DerivedData `.build/test-dd` đã ấm) → **all green**:
  - `xcodebuild test`: **885 test, 0 failure** (58s; trước vòng này 884, +1 test mới).
  - appcast writer: ok.
  - release dry run: ok.
  - re-sign refusal sweep: ok.
  - copy tables: ok (511 key).
  - localization literals: ok (96 literal / 349 key vi).
  - batch test picker + stats + reports + store id parser: ok.

## Objections

1. Không có bằng chứng GUI: máy trạng thái của hold vẫn chỉ được phủ ở hàm quyết định
   thuần (`needsHold`) vì `beginPresentation`/`refresh` bị chặn bởi `TestHost`. Bốn thao
   tác tay của QC vòng 1 vẫn phải làm trước publish, **thêm một thao tác cho F1**: đang
   chuyển đổi (hoặc bấm Convert lần hai để bị từ chối) → chuyển sang app khác ở
   full-screen trong vòng 3 giây → bấm icon status item: menu phải mở tại chỗ, app không
   được kéo Space và không được mang Dock icon trong lúc inactive.
2. Số test toàn bộ đổi 884 → 885 là do test mới, không phải test cũ bị bỏ.
3. F2 (deadline dùng chung) và F3 (ba đường `activate` không hold) để mở; nếu PM muốn
   đóng F3 trong đợt này thì đó là một commit riêng, không thuộc diff đang review.

Status: DONE_WITH_CONCERNS
FINDINGS:
- F1 major (ĐÃ FIX `5ebc910`): `beginPresentation` đăng ký hold vô điều kiện
  (ActivationPolicy.swift:85 trước fix) nên bring-to-front từ trong app khi main window
  đã key (ConversionQueue.swift:237, ConverterViewModel.swift:456) không có notification
  nào để `refresh()` nhả hold (:57-59 cần `isActive && hasWindow`); rời app → `.regular`
  khi inactive (status menu chết trên Space full-screen), hoặc đóng window cuối →
  `.regular` không window thêm tối đa 3s. Fix: `needsHold` (:105) + guard (:96); test
  ActivationPolicyTests.swift:86.
- F9 minor (ĐÃ FIX `85ce33c`): docs/features/shared.md:102 chữ ký `policy(for:isActive:)`
  → `policy(for:isActive:presenting:)`, :124 `ActivationPolicyTests` 5 → 8, mục 4 thêm
  cơ chế hold. Drift có sẵn từ trước (App.swift 224/228/231 vs 244/248/251,
  ExtensionRecoveryTests 22 vs 33, ExtensionListFilterTests 7 vs 13) cố ý không sửa.
- Info, không sửa: F2 một deadline dùng chung cho các presentation chồng nhau
  (ActivationPolicy.swift:97-100, :58); F3 ExternalRequestDialog.swift:24 /
  StatusItemController.swift:250 / Updater.swift:152 vẫn activate không hold (ngoài
  phạm vi, không phải regression); F4 thứ tự guard reopen đúng (App.swift:150-161),
  minimized đi qua deminiaturize+animateOpen có điều kiện
  (SettingsWindowController.swift:111-114); F5 nhánh `mainWindow()==nil` không lọt window;
  F6 `present()` không thể order front window đã close; F7 đường menu bar không đổi
  (StatusItemController không nằm trong diff); F8 không Engine/, không key mới, không
  file gốc mới, TestHost được tôn trọng.
TESTS: `xcodebuild -only-testing:ActivationPolicyTests -only-testing:MainWindowTests` →
11 test 0 failure. `bash scripts/test.sh` nguyên khối → all green: xcodebuild 885 test
0 failure (58s), appcast writer ok, release dry run ok, re-sign refusal ok, copy tables
ok (511), localization literals ok (96/349), batch test picker ok.
OBJECTIONS: (1) Chưa có bằng chứng GUI — máy trạng thái hold vẫn bị `TestHost` chặn, cần
5 thao tác tay trước publish (4 thao tác của QC vòng 1 + thao tác cho F1 ở trên).
(2) 884 → 885 test là do test mới. (3) F2 và F3 để mở, nếu đóng thì làm commit riêng.
