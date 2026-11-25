---
title: "Review plan 3.0 — Multi-drop workspace + Command Palette"
status: done_with_concerns
created: 2026-11-25
---

Phản biện plan `plan.md` đối chiếu với code thật. Các claim scout của plan phần lớn
**đúng** (đã kiểm chứng): `handleDrop` ở `Sources/UserModeView.swift:692`, các thẻ
trong `Sources/Features/Main/MainCards.swift` (Empty/Ready/Delivered/Rejected/Failed),
sheet `ConversionQueueView` cố định `frame(width: 480)` ở
`Sources/Features/Shared/ConversionQueueView.swift:39`, 4 tab Settings
(`SettingsTab`, `Sources/SettingsView.swift:5-6`), bảng copy 473 key cân bằng
(`python3 -I scripts/gen-copy.py --check` xanh), 762 hàm test trong `Tests/`,
`Theme.Motion.pick` ở `Sources/Design/Tokens.swift:34`, và **⌘K còn trống** (chỉ đang
dùng ⌘, `Sources/App.swift:521`; ⌘O `:563`; ⌘⇧I `Sources/Features/ChromeImport/ChromeImportView.swift:52`).
Deep-link Settings sẵn có cả hai đường: `SettingsNavigation.shared.selectedTab`
(`Sources/SettingsView.swift:24-27`) + `SettingsWindowController.show(vm:)`
(`Sources/SettingsWindowController.swift:16`), và `HealthNotifications.openSettings(_:)`
(`Sources/Features/Health/ExtensionHealthMonitor.swift:170-173`).

## Status

DONE_WITH_CONCERNS

## OBJECTIONS

### O1 — Lệnh "resign-all / fix-all" của palette không gọi được từ code mới

- **Vấn đề:** Phase 1 liệt kê lệnh resign-all và fix-all "từ các action hiện có", nhưng
  hai action đó là `private func` nằm trong `SettingsView`: `resignAll()` ở
  `Sources/SettingsView.swift:957`, `fixAll()` ở `:993`, chỉ được các nút trong
  `HealthBanner`/`CertificateBanner` gọi (`Sources/Features/Health/HealthBanner.swift:197`,
  `:243`; nút ở `SettingsView.swift:562`).
- **Bằng chứng:** `grep -n "private func resignAll\|private func fixAll" Sources/SettingsView.swift` → `:957`, `:993`.
- **Tại sao rủi ro:** Một palette ở `Sources/Features/CommandPalette/` mới không thể gọi
  tới mà không (a) sửa `SettingsView.swift` — file không có trong danh sách files của
  Phase 1 — hoặc (b) chép lại toàn bộ logic codesign/register (tệ hơn nhiều, vi phạm
  DRY và dễ drift). Phase 1 estimate vì thế là sai.
- **Đề xuất sửa:** Tách bulk actions ra một controller chung, ví dụ
  `Sources/Features/Health/BulkActions.swift` (hoặc một `CommandRegistry` ở
  `Sources/Core/`), để `SettingsView` và palette cùng gọi một chỗ; thêm
  `Sources/SettingsView.swift` vào danh sách files Phase 1.

### O2 — Lệnh "mở log" không rõ là log nào

- **Vấn đề:** Plan nói palette có lệnh "mở log" nhưng không định nghĩa. Log theo
  extension chỉ tồn tại qua `DebugLog.open(rec)` và chỉ khi `rec.debug == true`
  (context menu của hàng lịch sử, `Sources/SettingsView.swift:754`); log của lượt
  chạy chỉ hiện trong thẻ lỗi (excerpt + "Sao chép nhật ký"). Không có cửa sổ log
  app-level nào trong code hiện tại.
- **Bằng chứng:** `enum DebugLog` ở `Sources/Features/Advanced/AdvancedConversionSettings.swift:59`;
  export chẩn đoán ở menu Help (`DiagnosticsExport.save()`, `Sources/App.swift:531-532`).
- **Tại sao rủi ro:** Implementer sẽ tự bịa một "log viewer" mới — scope phình không
  kiểm soát — hoặc lutako "mở log" khi người dùng cần.
- **Đề xuất sửa:** Định nghĩa rõ trong plan: "Nhật ký" = mở debug log của extension
  đã chọn (khi `debug` bật) hoặc Export Diagnostics qua Help; nếu muốn một log viewer
  app-level thì đó là một feature riêng, không nằm trong Phase 1.

### O3 — Phase 2 nói "chỉ đổi view layer" nhưng `UserModeView` là state machine một `vm.phase`

- **Vấn đề:** Toàn bộ `UserModeView` xoay quanh một `vm` duy nhất:
  `dropCardHeight`, `cardContent`, `ctaBlock`, `canReselect`
  (`Sources/UserModeView.swift:303`) đều switch theo `vm.phase`. Trong khi batch chạy,
  queue vẫn drive cùng một vm cho từng mục — `vm.resetUserFlow(); vm.selectInput(...)`;
  `vm.userConvert()` ở `Sources/Features/Shared/ConversionQueue.swift:320-337` — nên
  thẻ chính sẽ nhấp nháy UI của từng lượt đơn lẻ (ConvertingCard, DeliveredCard…) trừ
  khi `UserModeView` có thêm một nhánh rõ ràng "queue đang chạy → hiện grid thay vì
  thẻ đơn".
- **Bằng chứng:** `Sources/UserModeView.swift:285-299` (`cardContent` switch `vm.phase`);
  `ConversionQueue.swift:311-337` (`convert(index:path:)`).
- **Tại sao rủi ro:** "MainCards thành grid" nghe như đổi nhỏ, thực ra là thêm một
  chế độ hiển thị thứ hai cho cả cột action (card + CTA + source row), cộng với việc
  grid phải đọc trạng thái từ `ConversionQueue.items` (`QueueItem.status`) còn phase
  sống (`vm.phase`) chỉ đúng cho mục đang chạy. Nếu không ghi rõ, implementer sẽ đụng
  vào `ConverterViewModel` — đúng điều plan nói là không được.
- **Đề xuất sửa:** Ghi rõ trong plan Phase 2: `UserModeView` cần một dual-mode
  (khi `ConversionQueue.shared.isRunning` thì ẩn thẻ đơn/CTA, hiện panel lưới đọc từ
  `queue.items`); view layer only vẫn giữ được nếu như vậy.

### O4 — Sheet hàng đợi được present ở `RootView`, không phải trong `UserModeView`

- **Vấn đề:** Điểm present là `.sheet(isPresented: $queue.isPresented) { ConversionQueueView(...) .interactiveDismissDisabled(queue.isRunning) }`
  ở `Sources/App.swift:637-640`. Chuyển thành panel inline trong cửa sổ chính đòi hỏi
  đụng cả `App.swift` (không có trong files Phase 2) và xử lý việc `dismiss()` xoá
  sạch `items` (`ConversionQueue.swift:249-253`), nếu không panel inline sẽ mất state
  ngay khi đóng sheet.
- **Bằng chứng:** `Sources/App.swift:637-640`; `func dismiss()` ở `ConversionQueue.swift:250-254`.
- **Tại sao rủi ro:** Phase 2 sẽ đụng `App.swift` và phải đổi cách panel lấy state
  (derive từ `isRunning || !items.isEmpty` thay vì chỉ `isPresented`), nếu không sẽ
  regression: đóng sheet là mất kết quả lô.
- **Đề xuất sửa:** Thêm `Sources/App.swift` vào files Phase 2; panel inline nên đọc
  `isRunning`/`items` trực tiếp, không đi qua `isPresented`.

### O5 — "Multi-drop workspace" thực ra là một batch tại một thời điểm

- **Vấn đề:** `handleDrop` guard `canReselect` (`Sources/UserModeView.swift:693`), và
  `canReselect` false khi `ConversionQueue.shared.isRunning` (qua `canPickInput`,
  `Sources/ConverterViewModel.swift:271-275`). Không thể thả thêm file vào workspace
  đang chạy — app từ chối drop và chỉ báo bằng VoiceOver.
- **Bằng chứng:** `UserModeView.swift:693` (`guard canReselect else { return false }`);
  `ConverterViewModel.swift:271-275`.
- **Tại sao rủi ro:** Tên "workspace" gợi ý cộng dồn nhiều đợt, thực tế 3.0 chỉ là
  một lô mỗi lần. Nếu không ghi rõ, người dùng và người viết doc sẽ hiểu sai.
- **Đề xuất sửa:** Ghi rõ giới hạn trong plan và docs: workspace nhận một lô tại một
  điểm; thêm vào hàng đợi đang chạy là out-of-scope của 3.0 (có thể là 3.x).

### O6 — Acceptance criterion "convert song song với queue inline" dễ bị đọc nhầm

- **Vấn đề:** "Song song" ở đây có thể bị hiểu là convert nhiều mục cùng lúc. Thực
  tế engine chỉ chạy một process: `CLILease` là "single owner of the engine slot"
  (`Sources/Core/CLILease.swift:3`), và queue "strictly serial"
  (`Sources/Features/Shared/ConversionQueue.swift:69`).
- **Bằng chứng:** như trên.
- **Tại sao rủi ro:** Nếu hiểu nhầm, implementer sẽ cố song song hoá và đụng vào
  `CLILease`/pipeline — đúng phần plan cấm.
- **Đề xuất sửa:** Đổi wording thành "hàng đợi hiển thị inline trong cửa sổ chính
  (không modal sheet), các mục vẫn chạy tuần tự từng cái".

### O7 — Layout ở kích thước cửa sổ tối thiểu chưa được nhắc tới

- **Vấn đề:** Cửa sổ min 760×600 (`Sources/UserModeView.swift:65`), cột action min
  360 cộng panel lịch sử cố định 300 (`:55`, `:57`) để lại ~400 pt cho lưới thẻ; thẻ
  đơn đang bị cap ở `dropCardMaxHeight = 520` (`:42`, dùng ở `:278`).
- **Bằng chứng:** các line như trên.
- **Tại sao rủi ro:** Grid nhiều thẻ ở min-size sẽ chật, chữ bị cắt; Phase 0 mockup
  hiện chưa có state min-size với grid.
- **Đề xuất sửa:** Phase 0 bổ sung mockup cửa sổ min-size với 2+ thẻ; cân nhắc cho
  phép collapse `RecentConversions` khi queue đang chạy.

### O8 — Scout có sai số nhỏ, và một số line trong doc đã drift

- **Vấn đề:** Plan cite `SettingsNavigation` ở `Sources/SettingsView.swift:23`, thực tế
  `:24-27`. Đồng thời `docs/features/batch-convert.md` đã bị drift số dòng:
  `startBatch` `:736`→thật `:741`, gọi queue `:745`→`:752`, `pickInput` `:938`→`:943`,
  `BatchConvert.start` `:952`→`:957`, `ConversionQueue.shared.start` trong
  `BatchConvert.swift` `:14`→`:13`.
- **Bằng chứng:** `grep -n` các symbol tương ứng (số liệu đã kiểm ở trên).
- **Tại sao rủi ro:** không chặn plan, nhưng cho thấy quy ước "số dòng là một phần
  của khẳng định" đang trôi mà chưa có kiểm chứng tự động bắt. Các line này đã được
  sửa lại trong đợt cập nhật doc kèm theo review này.
- **Đề xuất sửa:** giữ các lệnh kiểm chứng trong mỗi doc chạy được (đã có); khi code
  dịch chuyển, chạy lại lệnh trong mục kiểm chứng để phát hiện drift.

## SUGGESTIONS

- **S1.** Phase 1 nên dựng một `CommandRegistry`/controller chung để palette và menu
  bar cùng chia sẻ lệnh. Palette nên là một sheet (theo pattern
  `.interactiveDismissDisabled` ở `App.swift:639`) để không đụng `handlePasteCommand`
  (guard `window.sheetParent == nil && window.attachedSheet == nil`,
  `Sources/UserModeView.swift:798-799`); nếu làm overlay trong window thì phải tự bảo vệ
  phím ⌘V trong ô tìm kiếm của palette.
- **S2.** Key localization mới vào namespace `palette.*` trong
  `Resources/Localization/copy/*.json` rồi chạy `python3 -I scripts/gen-copy.py --check`
  (bảng đang 473 key cân bằng giữa hai mode).
- **S3.** Phase 2 giữ nguyên flow một file như plan nói, và thêm acceptance criterion:
  câu hỏi signing một lần cho cả lô (`signingWarningAnsweredForBatch`, park flow ở
  `ConversionQueue.swift:185-201`) vẫn hoạt động khi queue hiển thị inline. VoiceOver
  đã có sẵn guard bỏ qua announce khi batch chạy (`UserModeView.swift:650`) — grid nên
  dùng `Announcer` theo cùng kiểu.
- **S4.** Tách Phase 2 thành 2a (panel inline, giữ thẻ đơn khi chỉ có 1 file) và 2b
  (grid nhiều thẻ) để rollback từng phần bằng `git revert` như plan đã nói.
- **S5.** Docs đã được cập nhật kèm review này với trạng thái "đã lên kế hoạch"
  (`docs/features/command-palette.md` mới, `docs/features/batch-convert.md`,
  `docs/user-guide/convert-extension.md`, `docs/features/README.md`). Khi implement xong,
  lật trạng thái sang "xong" và chạy lại các lệnh trong mục kiểm chứng của từng doc —
  một số lệnh hiện đang kiểm "chưa có code" sẽ đỏ khi code lên, đúng như quy ước của
  bộ tài liệu.

## VERDICT

**SHIP with changes.** Định hướng và scout của plan đúng (phần lớn đã kiểm chứng
bằng lệnh ở trên), ⌘K còn trống, deep-link Settings và design system sẵn sàng. Nhưng
cần bổ sung trước khi implement: (1) tách resign-all/fix-all ra controller chung và
thêm `SettingsView.swift` vào Phase 1 (O1, O2); (2) thêm `App.swift` vào Phase 2 và
viết rõ nhánh queue-running trong `UserModeView` (O3, O4); (3) ghi rõ giới hạn một
lô tại một điểm và sửa wording "song song" ở acceptance criteria (O5, O6); (4) mockup
ở min-size cho grid (O7).
