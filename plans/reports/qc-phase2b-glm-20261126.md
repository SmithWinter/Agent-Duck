---
title: "Phase 2b — QC read-only (GLM 5.3) trên diff 239476e..37f3e14"
status: final
created: 2026-11-26
auditor: GLM QC (read-only — không sửa code, không commit, không push)
plan: plans/261125-2356-v30-workspace-command-palette/plan.md
scope: toàn diff 3.0 239476e..HEAD (2a: f040d53/93375eb/6f8e318; 2b: 824ca17/b55926d/2755059; docs: e556a70/37f3e14), trọng tâm Phase 2b
executor-report: plans/reports/phase2b-deepseek-20261126.md
executor-report-2a: plans/reports/phase2a-deepseek-20261126.md
previous-qc: plans/reports/qc-phase2a-glm-20261126.md
---

# Phase 2b QC — verdict: SHIP

Audit read-only trên `git diff 239476e..HEAD -- Sources/ Tests/ Resources/` (+13 file,
+629/−96), đối chiếu `plan.md` (O3–O7), `review.md`, report executor 2b và QC 2a
(F1–F6). Phase 2a đã được QC riêng (SHIP với risks); phần 2a của diff chỉ kiểm lại
không regression, trọng tâm là 2b: `WorkspaceGrid.swift` (mới), `ConversionQueue.swift`,
`ConversionQueueView.swift`, `UserModeView.swift`, 3 key copy mới, 2 file test. Mọi
số dòng dưới đây lấy tại HEAD 37f3e14.

## 1. Các claim trong report executor 2b — kiểm against diff thực

| Claim | Kết quả | Bằng chứng |
|---|---|---|
| `WorkspaceGrid` mới: header + progress + `LazyVGrid` trong scroll well | Đúng | `Sources/Features/Main/WorkspaceGrid.swift:11` (struct), `:78` (cards), adaptive grid `minCardWidth 220` `:21` |
| Rule handoff là một hàm pure ở model | Đúng | `ConversionQueue.swift:144` `workspaceGridVisible(isRunning:itemCount:)` = `isRunning && itemCount > 0`; `:139` `showsWorkspaceGrid` pass-through; comment đầy đủ ý định |
| `actionColumn()` đọc panel trước, grid sau | Đúng | `UserModeView.swift:198-216`: `if showsQueuePanel { if queue.showsWorkspaceGrid { grid } else { panel } } else { dropCard... }` |
| `runningTitle`/`runningSubtitle` dồn về model, hai surface dùng chung | Đúng | `ConversionQueue.swift:149`, `:155`; panel `ConversionQueueView` từ `:50`/`:55` chỉ đọc; `announceProgress` nay nói `runningTitle` (`:447`) |
| `isBusy` chuyển lên `QueueItem.Status`; `BusyMark`/`DoneMark` hết private | Đúng | `ConversionQueue.swift:23-32`; `ConversionQueueView.swift` hai struct bỏ `private`, extension isBusy local bị xoá |
| 3 key copy mới đủ cả 2 mode, regen 4 file `.strings` | Đúng | `copy-sheets.json`: `queue.position`, `queue.status.converting`, `queue.status.failed` đều có nhánh standard + agent; en/vi × Copy/CopyAgent mỗi file +3 dòng khớp JSON |
| View layer only, `ConverterViewModel`/engine không đổi | Đúng | Diff không chạm `ConverterViewModel*.swift`, `CLILease.swift`; trong `ConversionQueue.swift` phần run loop (`launch`/`runNext`/`convert`/`runEnded`/`finish`) chỉ đổi comment + dồn title/announce; `launch` vẫn set `items` trước `isRunning` |
| 6 test grid + 1 flow test → 782 | Đúng | `Tests/WorkspaceGridTests.swift` 6 hàm; `Tests/ConversionQueueFlowTests.swift` +1 hàm 2b (+1 hàm 2a); số học 775+7=782 khớp |
| Deviation mockup (không nút per-card, không line version/size, header trong card) | Khớp code | `WorkspaceGrid.swift` không có nút ngoài Cancel ở header `:54`; `QueueCard` không field version/size; lý do O5/O6 ghi trong report là nhất quán với plan |

## 2. Sáu điểm brief yêu cầu kiểm

### 2a. F1 của QC 2a đã được bịt bằng comment ở e556a70?

**Đã bịt ở mức comment.** e556a70 đụng đúng 1 file +3 dòng
(`ConversionQueue.swift`), là block comment ngay trên dòng reset tại `finish()`:

- `ConversionQueue.swift:437-439`: "This reset is also what keeps the finished
  batch's panel on screen: the view shows the panel only while phase is idle and
  no input is picked, so the rows stay readable until the panel is dismissed."
- Nội dung comment **đúng sự thật** đã kiểm: `showsQueuePanel`
  (`UserModeView.swift:233-237`) đúng là `isPanelVisible && (isRunning || needsXcode
  || (phase == .idle && inputPath.isEmpty && !storeDownload.isDownloading))`; chỉ
  `finish() → resetUserFlow()` đưa vm về `.idle` để panel giữ rows.

Phần còn dở của F1: bản thân rule view-level `showsQueuePanel` vẫn **chưa có test
trực tiếp** (các test mới pin rule ở queue-level và flow queue-level, không phải
nhánh view). Xem finding P1.

### 2b. Hai surface có thể cùng hiện?

**Không — về render thì loại trừ nhau hoàn toàn; về rule thì chồng lấn có chủ đích.**

- Hai rule pure chồng nhau khi batch đang chạy: `panelVisible(true, n) == true` và
  `workspaceGridVisible(true, n) == true` cùng lúc — **đó là thiết kế**, đã có test
  pin đúng semantics (`Tests/WorkspaceGridTests.swift:44-56`
  `testTheGridIsTheRunningBatchAndThePanelIsTheFinishedOne`: chạy thì cả hai rule
  true nhưng vẽ card; xong thì chỉ rule panel true → rows quay lại).
- Tại view, nhánh `actionColumn()` (`UserModeView.swift:200-216`) là if/else lồng:
  grid và panel không bao giờ cùng render; panel chỉ render khi `!showsWorkspaceGrid`.
- Case biên `isRunning && itemCount == 0`: grid từ chối (`workspaceGridVisible`
  false), panel nhận (`panelVisible(true, 0) == true` — test pin). Batch thật
  **không thể** rơi vào state này: `launch()` (`ConversionQueue.swift:308-320`) set
  `items` trước khi `isRunning = true`, và `items` chỉ bị xoá ở `dismiss()` vốn
  guard `!isRunning` (`:296-301`). Vì thế panel giữ các branch running (title chạy,
  progress, footer Cancel) như một fallback thủ công — không bao giờ tới từ đường
  batch bình thường, xem N4.
- Case biên `vm.needsXcode` sau batch dừng ở gate: `isRunning == false` → grid tắt,
  panel lên đúng chỗ (Retry Failed sống ở footer panel). `showsQueuePanel` trước
  `vm.needsXcode` (`UserModeView.swift:235`) nên panel không nhường chỗ khi gate
  còn đó.

### 2c. Cancel từ grid header có đụng `vm.isRecordingRun`?

**Có kiểm, và tôn trọng nó — hai lớp.**

- Model: `ConversionQueue.cancel()` (`:286-291`): `guard isRunning`, rồi
  `if let vm, vm.isRecordingRun { return }` trước khi đụng gì khác — run đang ghi
  history thì batch không dừng giữa chừng.
- View: nút Cancel ở grid header `.disabled(vm.isRecordingRun)`
  (`WorkspaceGrid.swift:59`) — cùng điều kiện, không có nút "chết" để user bấm.
- Bên dưới cũng sạch: `cancel()` set `expectingEnd = false` rồi `vm.cancel()` →
  `runEnded(.cancelled)` đến sau bị guard `expectingEnd` (`:392-393`) chặn, không
  chạy `runNext` kép; Task `prepare()` về sau bị `guard isRunning, batchID == batch`
  (`:331-333`, `:346`) chặn. Hành vi đồng nhất với footer Cancel của panel 2a.

### 2d. Localization 3 key mới đủ cả 2 mode?

**Đủ, cân bằng, đã tự chạy check.**

- `copy-sheets.json` thêm `queue.position` (standard "Queue position: #%d" / agent
  "Waiting slot: #%d"), `queue.status.converting` ("Converting" / "In transit"),
  `queue.status.failed` — cả ba đều có nhánh `standard` lẫn `agent` với en + vi.
- 4 file `.strings` regen khớp JSON từng dòng (đọc diff từng file).
- Tôi tự chạy `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the
  JSON (481 keys)`; bước 4 của `scripts/test.sh` cũng xác nhận lại như vậy.
- Một nghi vấn đã kiểm và **bác bỏ**: `runningTitle`/`runningSubtitle` dồn về model
  chạy bằng `T(...)` — tưởng mất agent variant, nhưng `T()` đọc
  `ModeStore.shared.mode` (`Sources/Design/Copy.swift:51-53`) nên vẫn mode-aware
  ("Moving Cargo Batch (1 of 2)" ở agent mode). Panel trước đây dùng `t(...)` theo
  environment — hai nguồn này cùng về `ModeStore`, không lệch.

### 2e. Tests mới có rule grid-vs-panel + flow thật?

**Có cả hai.**

- Rule: `Tests/WorkspaceGridTests.swift` — 6 hàm pin `workspaceGridVisible` theo
  4 tổ hợp isRunning×itemCount, pin semantics chồng lấn panel-vs-grid một cách tường
  minh, và pin grid từ chối batch rỗng.
- Flow thật: `Tests/ConversionQueueFlowTests.swift:490-518`
  `testGridShowsWhileTheBatchRunsAndThePanelTakesOverAfter` — batch 2 mục thật qua
  đường park signing (`signedIn: false` → `confirmParkedBatch()`), assert
  `isRunning && showsWorkspaceGrid` ngay sau khi trả lời, assert `runningTitle`/
  `runningSubtitle` đúng nội dung, rồi `waitUntil isFinished` assert grid tắt +
  panel visible + items sống nguyên qua bàn giao. Đây là test flow mạnh nhất của
  phase này: nó đi qua chính con đường 2b từng fail trong lúc làm (xong phải quản
  lý signing park cho batch thành running).
- Điểm yếu ghi nhận ở P1/N5: không có test trực tiếp cho rule view-level
  `showsQueuePanel`, và `testQueueGridStateFollowsTheRule`/
  `testQueuePanelStateFollowsTheRule` là kiểm pass-through (property == chính hàm
  nó gọi) — chỉ chặn ai đó thêm điều kiện extra vào computed var mà quên rule.

### 2f. Accessibility: QueueCard label VoiceOver + Announcer khi render bằng grid

- **QueueCard đọc được**: `.accessibilityElement(children: .combine)`
  (`WorkspaceGrid.swift:148`) gộp icon-name + status pill + detail line thành một
  element — VoiceOver đọc "tên + trạng thái + bước", theo đúng comment ý định.
  `PercentLoader` mang `.accessibilityValue` phần trăm
  (`Sources/Design/Components.swift:218`) nên thẻ đang chạy đọc được tiến độ.
  Các Text đều là nội dung thật, không icon suông; `BusyMark` là trang trí đi kèm
  chữ "Converting/Preparing" của pill.
- **Announcer vẫn hoạt động khi grid render**: `runNext()` → `announceProgress()` →
  `Announcer.say(runningTitle)` (`ConversionQueue.swift:447`) theo mỗi mục; batch
  dừng/xong → `Announcer.say(closingTitle)` (`:429`). Announcer là thông báo
  accessibility app-level, không phụ thuộc surface nào đang giữ cột — grid thay
  panel không ảnh hưởng. Bước nhắc tiến trình của run đơn vẫn bị skip khi queue
  chạy (`UserModeView.swift:685`, untouched trong 2b) nên không đè lên announce của
  batch.
- Giám sát của tôi: header Cancel là button Text thuần — đọc được; không có
  `accessibilityLabel` riêng nào nhưng nội dung text là label. Reduce Motion: mọi
  animation mới qua `Theme.Motion.pick(..., reduceMotion:)` hoặc transition
  `.opacity` thuần — đúng pattern.

## 3. Findings (bug chưa được test đếm / rủi ro, severity + bằng chứng)

Không tìm thấy bug chưa-test mức chặn. Các finding theo severity:

### P1 — Medium-low: rule view-level `showsQueuePanel` vẫn chưa có test (nửa còn dở của F1-2a)

`UserModeView.swift:233-237` là điều khiển duy nhất quyết định panel có lên màn hình
hay không, gồm các điều kiện (`isRunning || needsXcode`, `phase == .idle`,
`inputPath.isEmpty`, `!storeDownload.isDownloading`). 2b đã bịt bằng comment tại
`finish()` (e556a70, đúng nội dung) và pin rule lẫn flow ở queue-level — nhưng
không test nào phủ chính nhánh view này. Comment đã hạ rủi ro từ Medium (F1-2a) xuống
Medium-low; nên thu hẳn bằng một test view hoặc tách rule pure ra model ở phase kế.
Không chặn ship.

### P2 — Low (carry-over F2-2a, chờ PM): batch dừng ở Xcode gate, bấm Close → gate card trồi lại ở drop card

Không đổi trong 2b: `dismiss()` xoá rows nhưng `vm.needsXcode` và `phase == .failed`
giữ nguyên, drop card render lại gate của item cuối như single-run. Chủ đích khả
dĩ, nhưng UX gây bất ngờ sau khi user chủ động đóng. Cần PM chốt intended/fix —
như đã ghi ở QC 2a.

### N1 — Info: nút Cancel của grid không có `keyboardShortcut` — Esc không làm gì trong lúc batch chạy

`WorkspaceGrid.swift:54-59` chỉ có Button thuần. Sheet cũ và footer Cancel của
panel cũng không có shortcut, nên đây là **đứng nguyên parity, không regression**.
Phía tốt: trong lúc grid đang chạy, không có nút `.cancelAction` nào trong window
(nút Close `.cancelAction` của panel chỉ render khi `!isRunning` — `ConversionQueueView`
footer) → triệt tiêu một phần rủi ro Esc của F3-2a trong trạng thái running. Nên cân
nhắc thêm Esc = cancel batch như cải thiện sau, không bắt buộc.

### N2 — Info: `runningSubtitle` nói "Converting <tên>" trong khi pill của card là "Preparing…"

`runningSubtitle` dùng `isBusy` (preparing + converting) nhưng string là
`queue.subtitle.converting` (`ConversionQueue.swift:155-157`, `:113-117`). Semantics
giữ nguyên từ panel 2a nên không phải regression của 2b; chỉ là wording không khớp
một khoảnh khắc ngắn trước khi status thành `.converting`. Ghi nhận.

### N3 — Info: comment của `announceProgress` đã stale

`ConversionQueue.swift:443`: "spoken as the panel's title shows it" — trong lúc
chạy thì runningTitle hiển thị ở **grid header**, không phải panel. Comment cũ từ
thời sheet/panel chưa được cập nhật theo 2b. Văn bản thôi, không hành vi.

### N4 — Info: các branch "running" của `ConversionQueueView` nay không tới được từ đường render bình thường

Grid chiếm cột mọi khi `isRunning && itemCount > 0`; trạng thái
`isRunning && itemCount == 0` không thể sinh ra từ `launch()` (items set trước
`isRunning`) cũng không từ `dismiss()` (guard). Panel vẫn giữ nguyên branch running
(title chạy, progress bar, footer Cancel) như fallback thủ công, được pin ý định bởi
`testPanelShowsWhileTheBatchRuns (itemCount: 0)` — hợp lệ như lớp phòng thủ. Rủi ro
duy nhất là drift: người đọc sau có thể tưởng panel chạy song song grid. Ý định nên
được ghi ở view bằng một dòng comment nếu phase sau đụng tới.

### N5 — Info: hai test pass-through chỉ là kiểm trùng định nghĩa (tautological)

`testQueueGridStateFollowsTheRule` (`WorkspaceGridTests.swift:57-61`) và
`testQueuePanelStateFollowsTheRule` trả lời "property == hàm static mà property gọi
đúng lúc đó" — luôn xanh với implementation hiện tại; giá trị thật là chặn ai thêm
điều kiện vào computed var mà quên static rule. Giữ được, nhưng không đếm là test
hành vi.

### N6 — Info: geometry grid chưa soi bằng mắt (executor đã tự khai)

`minCardWidth 220` + cửa sổ min 760 → cột action ~360-400pt chỉ 1 card/row ở
min-size; header title/subtitle `lineLimit(2)` có thể cắt ở chuỗi vi dài; chuỗi
agent ("Đang qua biên", "Suất chờ") đã thấy là ngắn, rủi ro thấp nhưng phải kiểm tay
cả 2 mode × 2 appearance như checklist còn mở của plan.md (F5-2a tương tự).

## 4. Kiểm các claim docs (2755059) và sạch sẽ quy ước

- Số dòng trong docs khớp HEAD từng dòng đã kiểm bằng grep:
  `isPanelVisible :128`, `panelVisible :131`, `showsWorkspaceGrid :139`,
  `workspaceGridVisible :144`, `runningTitle :149`, `runningSubtitle :155`,
  `WorkspaceGrid :11`, `QueueCard :108`, `cards :78`, `status :161`, `detail :194`,
  `actionColumn :198`, `showsQueuePanel :233`, `handleDrop :727`, `startBatch :776`,
  `runEnded :391`, `QueueItem :6`, `StopReason :82` — tất cả đúng.
- Không xuất hiện "Viaduct" hay claim notarization trong toàn diff
  Sources/Tests/Resources/docs (đã grep).
- `design/` không bị đụng bởi bất kỳ commit nào của 2b (824ca17/b55926d/2755059
  không có file trong `design/`), đúng phân chia delegate song song.

## 5. Validation (QC tự chạy tại HEAD 37f3e14)

Khác QC 2a (worktree đang bị delegate 2b chiếm nên không chạy được), lần này HEAD
ổn định và app chính không chạy (chỉ appex Safari), nên tôi tự chạy đủ bốn bước:

```
$ bash scripts/test.sh
** TEST SUCCEEDED **
Executed 782 tests, with 0 failures (0 unexpected) in 28.680 (28.922) seconds
ok: appcast writer
ok: a dry run publishes nothing
ok copy tables match the JSON (481 keys)
all green

$ python3 -I scripts/gen-copy.py --check
ok copy tables match the JSON (481 keys)
```

Số test 782 = 775 (baseline 2a) + 6 (`WorkspaceGridTests`) + 1 (flow 2b), khớp số
học của report executor. Không tạo file ngoài báo cáo này, không git add/commit/push.

## 6. Verdict

**SHIP** cho Phase 2b (và giữ nguyên SHIP của 2a phần chưa QC lại). Diff 2b giữ đúng
scope view-layer, các chọn lựa surface (grid = running, panel = finished) là rule
pure đúng test cả lẫn flow thật, cancel tôn trọng recording run hai lớp,
localization cân bằng 481 key cả 2 mode, accessibility giữ chuẩn (combine + Announcer
+ Reduce Motion). Không tìm thấy bug chưa-test nào mức chặn.

Remaining risks (theo thứ tự nên xử trước khi publish 3.0):

1. **P1** — `showsQueuePanel` ở view chưa có test trực tiếp (comment e556a70 đã ghi rõ
   coupling); nên thu hẳn bằng một test view hoặc tách rule pure ra model ở phase kế.
2. **P2** — hành vi gate-card trồi lại sau Close ở Xcode-gated batch: chờ PM chốt.
3. **F3-2a** — Esc/Return routing khi có sheet khác (Feedback, palette) mở trên panel
   kết quả: vẫn chỉ kiểm tay được; lưu ý phần running đã an toàn hơn nhờ grid (N1).
4. **N6** — layout min-size 760×600, 2 mode × 2 appearance, cả grid lẫn panel: còn mở
   ở checklist kiểm tay của plan.md.
5. **N2/N3/N4** — các ghi chú văn bản/semantic nhỏ, gộp vào đợt dọn kế tiếp nếu tiện.

---

Status: DONE
Summary: SHIP cho Phase 2b — F1-2a đã bịt đúng bằng comment ở e556a70, grid/panel loại trừ nhau ở view nhờ if/else (rule chồng lấn khi chạy là có chủ đích và đã được pin), queue.cancel() tôn trọng isRecordingRun hai lớp (model guard + disabled), 3 key copy mới đủ cả 2 mode (481 keys xanh, QC tự chạy), tests phủ cả rule lẫn flow thật qua signing-park, accessibility giữ (combine + PercentLoader value + Announcer theo runningTitle, Reduce Motion đúng pattern); tôi tự chạy lại full suite tại HEAD: 782 test 0 fail, 4 bước test.sh all green.
Concerns/Blockers: Không có blocker. Nên xử trước publish: test trực tiếp cho rule view-level showsQueuePanel (P1), PM chốt hành vi gate-card sau Close ở batch Xcode-gated (P2), kiểm tay layout min-size 2 mode × 2 appearance (N6) và Esc-routing khi có sheet khác (F3-2a).
