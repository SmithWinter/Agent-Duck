---
title: "Phase 2a — QC read-only (GLM 5.3) trên diff 239476e..6f8e318"
status: final
created: 2026-11-26
auditor: GLM QC (read-only — không sửa code, không commit, không push)
plan: plans/261125-2356-v30-workspace-command-palette/plan.md
scope: f040d53 (feat workspace inline panel), 93375eb (test queue), 6f8e318 (docs report)
executor-report: plans/reports/phase2a-deepseek-20261126.md
---

# Phase 2a QC — verdict: SHIP

Audit read-only trên `git diff 239476e..6f8e318 -- Sources/ Tests/` (6 file,
+218/−69), đối chiếu `plan.md` (O3–O7, S3/S4) và report của executor. Mọi số line
dưới đây lấy tại 6f8e318.

## 1. Các claim trong report executor — kiểm against diff thực

| Claim | Kết quả | Bằng chứng |
|---|---|---|
| `isPresented` xoá sạch khỏi `ConversionQueue` và mọi reader | Đúng | `6f8e318:Sources/Features/Shared/ConversionQueue.swift:85` đã không còn; grep toàn repo tại 6f8e318 chỉ còn `isPresented` của CommandPalette/Feedback/WebStoreLink/popover log — không liên quan queue |
| `dismiss()` guard `!isRunning` đúng, xoá `items` + `stopReason` | Đúng | `ConversionQueue.swift:259-264` (`guard !isRunning else { return }`; không chạm flag nào) |
| `isPanelVisible` derived, `panelVisible(isRunning:itemCount:)` pure | Đúng | `ConversionQueue.swift:113-125`; rule thuần `isRunning || itemCount > 0` |
| Panel render trong `actionColumn()`, status bar vẫn thấy | Đúng | `Sources/UserModeView.swift:193-217` (`showsQueuePanel` nhánh trong `actionColumn`; `MainStatusBar` nằm ngoài nhánh panel) |
| Sheet gỡ khỏi `RootView` + property `queue` gỡ | Đúng | `Sources/App.swift` diff: bỏ `@ObservedObject queue` và `.sheet(isPresented:)` |
| Không key copy mới, `gen-copy` 478 | Đúng | Diff không đụng `Resources/`; view chỉ dùng `queue.*` keys có sẵn (`queue.action.cancel/close/retry_failed/show_log`, `store.prompt.action.open_safari`) — kiểm trong diff `ConversionQueueView.swift` |
| Serial qua `CLILease` giữ nguyên; `ConverterViewModel`/engine không đổi | Đúng | Diff chỉ chạm `vm` ở view layer đọc; trong `ConversionQueue.swift` phần đụng run chỉ là comment/doc, run loop (`launch`/`runNext`/`convert`/`runEnded`/`finish`) nguyên vẹn — điểm chất lượng của 2a |
| S3 — `UserModeView.announce` skip khi batch chạy | Đúng | `Sources/UserModeView.swift:676-677` (`guard !ConversionQueue.shared.isRunning else { return }`) — untouched trong diff |
| Test mới = 5 (PanelTests) + 1 (FlowTests) → 775 | Khớp số học | Đọc diff 2 file test; 769 + 6 = 775 ✓ (xem §5 về validation) |


## 2. Race được yêu cầu săn: `onReceive(vm.$phase)` → `queue.dismiss()` khi `.checking`

**Không tìm thấy race.** Suy luận từng nhánh:

- Queue tự drive `vm.phase` từng item; mọi đường vào run của queue đều đi qua
  `launch()` — đặt `isRunning = true` **trước** khi `convert()` → `vm.userConvert()`
  kịp đặt `.checking` (`ConversionQueue.swift:277`, `318-341`). Mọi transition
  `.checking` trong batch đều thấy `queue.isRunning == true` → guard
  `!queue.isRunning` chặn dismiss (`UserModeView.swift:89-93`).
- `retryFailed()` đi `launch()` lại → cũng set `isRunning` trước run.
- Batch xin câu hỏi ký (parked): `isRunning == false` nhưng `items` rỗng →
  `dismiss()` vô hại; đúng như report nói "panel not on screen while the alert asks".
- User tự chạy khi có lô đã xong: `phase == .checking` + `!isRunning` → xoá rows
  cũ một cách chủ đích (comment ghi rõ ý định). Dữ liệu đã ghi history; mất
  rows chỉ là visual — cùng ngữ nghĩa với đóng sheet cũ (dismiss vẫn là xoá
  `items` từ trước 2a).
- Kết batch: `runEnded` → `finish()` → `vm.resetUserFlow()` (trừ nhánh Xcode gate)
  → phase về `.idle`, inputPath rỗng → `showsQueuePanel` giữ panel lên đúng lúc
  `isPanelVisible` còn true. Không có cửa sổ thời gian nào panel biến mất trong
  khi rows còn.

## 3. Findings (bug chưa được test đếm, severity + bằng chứng)

### F1 — Medium: rule hiển thị view-level (`showsQueuePanel`) chưa có test nào phủ

`ConversionQueuePanelTests` chỉ pin rule **queue-level** (`panelVisible`). Rule
điều khiển cái thực sự trên màn hình ở
`Sources/UserModeView.swift:225-229` — kết hợp thêm `vm.phase == .idle`,
`vm.options.inputPath.isEmpty`, `!storeDownload.isDownloading`, và exception
`vm.needsXcode` — không có test. Sự đúng đắn của nó đang dựa vào một **hợp đồng
ngầm**: `finish()` phải gọi `vm.resetUserFlow()`
(`Sources/Features/Shared/ConversionQueue.swift:403`); nếu ai đó sau này bỏ/gate
dòng đó, một lô chạy xong bình thường sẽ để vm ở `.done`/`.failed` → panel tắt
ngầm trong khi `isPanelVisible` vẫn true (flow test vẫn xanh vì nó chỉ assert
queue, không phải view). Không có comment nào ở `finish()` cho biết coupling này.
Đề xuất (không sửa trong QC này): phase sau tách rule thành hàm pure testable được,
hoặc thêm test view-level/ghi comment守护 tại `finish()`.

### F2 — Low: lô dừng ở Xcode gate, user Close panel → gate card của item cuối trồi lại ở drop card

`finish(reason: .needsXcode)` cố ý không `resetUserFlow` (gap phải ở trên màn
hình) — panel hiện rows với Retry Failed, đúng thiết kế. Nhưng khi user bấm Close
(`dismiss()` xoá rows), `vm.phase` vẫn `.failed` + `vm.needsXcode == true` →
`cardContent` render `FailedCard` + `xcodeGateActions` của **item cuối batch** như
một single-run card (`UserModeView.swift:425-428`). Chủ đích ("gate phải ở màn
hình") và hành vi retry ở hai nơi đều chạy lại item cuối — nhất quán về logic,
nhưng người dùng vừa chủ động đóng panel vẫn thấy card gate trồi lại ở vị trí
drop card. Cần PM quyết: đây là intended hay panel-Close nên luôn
`resetUserFlow()`. Không block ship.

### F3 — Low (cần soi tay): `.keyboardShortcut(.cancelAction)` của nút Close nay nằm trong main window, không còn scoped trong sheet

Trước 2a, nút Close chỉ tồn tại khi sheet là key; Esc không chạm được nó từ
window khác. Giờ nút Close nằm trong `actionColumn()` với `.cancelAction` và
sống song song các sheet khác (Feedback, palette). Ở một số phiên bản
macOS/SwiftUI, shortcut của view nền dưới sheet vẫn có thể kích hoạt: mở Feedback
sheet lên trên lô đã xong rồi nhấn Esc — liệu rows có bị dismiss song song không,
phải thử bằng tay. Tương tự `.defaultAction` trên Safari button.

### F4 — Low: rows cũ "bật lại" khi user huỷ pick

Lô đã xong → panel hiện rows. User drop/pick 1 file: `acceptSingleDrop` →
`selectInput` (không tự convert) → panel nhường chỗ cho card picked nhưng rows
**chưa bị dismiss** (dismiss chỉ xảy khi `.checking`). User huỷ pick → `.idle`,
inputPath rỗng → rows cũ quay lại. Data không mất, khớp comment thiết kế
("panel gives way..."), nhưng nhịp ẩn-out/quay-lại có thể đọc là không ổn định.
Ghi nhận, không block.

### F5 — Info: geometry tại min 760×600 chưa soi bằng mắt

`ViewThatFits` chỉ có 2 phương án (HStack/VStack); label `lineLimit(1)` không có
`minimumScaleFactor` — nếu ngôn ngữ nào + min-width làm **cả hai** không fit thì
VStack vẫn tràn ngang. Report executor đã khai báo hạn chế này trung thực. Giữ
trong checklist by-hand: cả 2 mode, cả 2 appearance, footer + popover
`logPopover` (width 420) + chiều cao rows-well khi ~14 rows.

### F6 — Info: popover `logRowID` trong panel

`logBinding`/`logRowID` là `@State` của view; panel biến mất (dismiss/nhường chỗ)
tháo view khỏi hierarchy → popover tự đóng theo anchor, không leak binding.
Không bug. Hàng đã check: popover anchor `.leading` trong hàng scroll — ổn.

## 4. Kiểm theo checklist của brief

- **Race isRunning/items vs vm.phase** — sạch (§2).
- **Mất state khi dismiss** — `dismiss()` xoá trắng rows (như sheet cũ). Chủ đích,
  dữ liệu nằm trong history; F4 ghi nhận phần "nhường chỗ không dismiss" là khác
  biệt mới so với sheet cũ.
- **popover logRowID** — F6, không bug.
- **ViewThatFits footer** — hoạt động đúng cơ chế; rủi ro clipping cực đoan
  trong F5.
- **Accessibility khi batch chạy** — S3 giữ nguyên (announce skip +
  `Announcer.say` tiến trình/close của queue tại `ConversionQueue.swift:403-404`,
  `411-415`); hàng dùng Text + status label VoiceOver đọc được; panel thay
  drop card nhưng drop vẫn vào vì `onDrop` treo ở mức view
  (`UserModeView.swift:77`), không chỉ trong card.
- **Reduce Motion** — mọi animation mới đều qua `reduceMotion ? nil :` hoặc
  `Theme.Motion.pick` + `.transition(.opacity)`; tuân pattern.
- **2 mode standard/agent** — `RouteRow` agent nằm trên panel trong cùng cột
  (`actionColumn`), standard mode không đổi; `ModeCopy`/`t()` dùng như cũ. Chưa
  soi bằng mắt (F5).
- **Injection convention** — `ConversionQueue()` init trực tiếp trong test hợp
  lệ (pattern như `CLILease`/`ToolchainProbe`); test bundle lấy `Tests` theo
  folder glob (`project.yml:265-266`) nên `xcodegen generate` sau này không làm
  mất file test mới (pbxproj +4 line trong commit là regen đúng cách).

## 5. Validation

Tôi **không** chạy lại suite tại 6f8e318: worktree hiện đã có commit 2b của
delegate song song trên HEAD (824ca17 **feat**, 697d285 **test**, 2755059
**docs**), không thể checkout/derive đăm mà không đụng worktree
của delegate — vượt phạm vi read-only. Chấp nhận output executor quote
(775 pass, 0 fail, gen-copy 478) vì: số học khớp (769+6), các file test đọc
tương thích harness có sẵn (`ConversionQueueFlowTests` đã có từ trước, pattern
`makeHarness` dùng lại).

## 6. Verdict

**SHIP** cho phần 2a, với remaining risks:

1. F1 (Medium) — `showsQueuePanel` chưa có test; coupling với
   `finish() → resetUserFlow` chưa được comment/test bảo vệ. Nên thu hồi trong
   phase sau (2b/phase 3 hoặc trước publish).
2. F2 (Low) — hành vi gate-card trồi lại sau khi Close panel ở Xcode-gated batch
   cần PM chốt intended/fix.
3. F3 (Low) — Esc/Return shortcut routing khi có sheet khác mở trên panel: only
   by-hand check được.
4. F5 (Info) — layout min-size 2 mode × 2 appearance chưa soi bằng mắt; report
   executor đã tự khai.

Không có bug chưa-được-test-đếm nào ở mức phải chặn 2a; diff giữ đúng scope
view-layer, không chạm engine/`ConverterViewModel` logic run.

---

Status: DONE
Summary: SHIP cho Phase 2a — các claim trong report executor khớp diff thật (isPresented xoá sạch, dismiss có guard đúng, panelVisible pure), race vm.phase/queue.isRunning được kiểm là không tồn tại, và không tìm thấy bug chưa-test nào mức block; remaining risks là gap test ở showsQueuePanel (F1), hành vi Xcode-gate card sau Close (F2), Esc-routing cần soi tay (F3), và layout min-size chưa soi mắt (F5).
Concerns/Blockers: Suite không được chạy lại bởi QC tại đúng 6f8e318 (worktree đã bị delegate 2b di chuyển lên HEAD); chấp nhận kết quả 775 xanh theo quote của executor với số học khớp. F1 nên được thu hồi trước release.
