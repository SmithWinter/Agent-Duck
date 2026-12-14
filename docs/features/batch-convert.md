# Convert hàng loạt (BatchConvert)

Khi người dùng thả hoặc chọn nhiều mục cùng lúc, các mục đó không đi qua thẻ đơn lẻ
mà vào hàng đợi `ConversionQueue` và được convert lần lượt, mỗi mục một phiên engine.
Hàng đợi và bề mặt của nó đều nằm trong feature này: `BatchConvert.swift` đổi input
thành `QueueItem` và nhận lô (`accept`), `ConversionQueue.swift` là hàng đợi,
`ConversionQueueView.swift` là panel kết quả sau khi lô xong. Còn một bề mặt nữa trong
lúc chạy — lưới thẻ `Sources/Features/Main/WorkspaceGrid.swift`. Cả hai render **inline
trong cửa sổ chính** ở cột action; không còn sheet modal.

## Người dùng thấy gì

1. **Bắt đầu một lô.** Ba đường vào: thả nhiều file lên cửa sổ chính
   (`handleDrop` với `providers.count > 1`, `Sources/UserModeView.swift:839`, gọi
   `BatchConvert.loadURLs` `:845` rồi `startBatch` `:893`); chọn nhiều file trong bảng
   chọn (`pickInput(allowBatch:)` với `panel.urls.count > 1`,
   `Sources/ConverterViewModel.swift:1091-1105`, gọi `BatchConvert.start` ở `:1105`); hoặc chọn
   nhiều extension từ sheet nhập trình duyệt (xem [chrome-import.md](chrome-import.md)).
   Hai đường đầu kết thúc ở `BatchConvert.accept` (`Sources/Features/BatchConvert/BatchConvert.swift`),
   đường thứ ba ở `ConversionQueue.shared.start(items, vm:)`.
2. **Item bị từ chối vẫn thành một hàng lỗi.** `DropRejection.queueItems`
   (`Sources/Features/Main/DropRejection.swift:42`) biến mỗi URL bị từ chối thành một
   `QueueItem` mà bước prepare sẽ ném `DroppedItemError` kèm lý do — nên vật bị từ chối
   hiện như một thẻ đỏ (rồi một hàng đỏ trong panel) thay vì biến mất.
3. **Trong lúc lô chạy: lưới thẻ.** `WorkspaceGrid`
   (`Sources/Features/Main/WorkspaceGrid.swift:11`) lấy cột action và vẽ **một thẻ cho mỗi
   mục** trong `LazyVGrid` cột thích ứng (`minCardWidth` 220 pt, `:21`), nên ở cửa sổ
   tối thiểu 800×600 lưới co còn một cột chứ không cắt chữ. Đầu lưới là tiêu đề
   "Đang chuyển đổi theo lô (%1$d/%2$d)" (`queue.header.title` + `queue.progress.count`,
   `ConversionQueue.runningTitle` `:190`), dòng phụ "Đang chuyển đổi %@…"
   (`queue.subtitle.converting`, `runningSubtitle` `:196`), thanh tiến độ của cả lô, và nút
   **"Hủy hàng đợi"** (`queue.action.cancel`) — lô là một khối, nên chỉ có một hành động.
   Mỗi thẻ (`QueueCard`, `WorkspaceGrid.swift:123`) mang icon + tên extension, một pill
   trạng thái ("Đang chờ" `queue.status.queued` / "Đang chuẩn bị…" / "Đang chuyển" /
   "Đã xong" `queue.status.done` / "Thất bại" `queue.status.failed`), và phần thân nói
   thêm: vị trí trong hàng đợi (`queue.position`), phase đang chạy cho thẻ đang convert,
   hoặc lý do lỗi. Thẻ lỗi giữ nhật ký cho panel sau khi lô xong.
4. **Khi lô xong: panel kết quả.** `ConversionQueueView`
   (`Sources/Features/BatchConvert/ConversionQueueView.swift:8`) lấy lại cột với một hàng cho mỗi
   mục và footer tổng kết "%d đã chuyển đổi", "%d lỗi", "Bật chúng trong mục Phần mở rộng
   của Cài đặt Safari." (các key `queue.summary.delivered`, `queue.summary.failed`,
   `queue.summary.turn_on`),
   cùng các nút "Đóng" (`queue.action.close`), "Thử lại mục lỗi"
   (`queue.action.retry_failed`) khi có hàng lỗi, và "Mở Cài đặt Safari"
   (`store.prompt.action.open_safari`) khi có hàng thành công. Hàng lỗi có nút "Xem nhật ký"
   (`queue.action.show_log`) mở popover và "Sao chép nhật ký" (`main.failed.copy_log`).
   Hủy giữa chừng thì phần còn lại của lô ghi `StopReason.cancelled` ("Đã hủy") —
   `Sources/Features/BatchConvert/ConversionQueue.swift:82`, key `queue.reason.cancelled`.
   Thiếu Xcode không dừng lô: convert không cần Xcode (xem
   [constraints C1](../constraints.md)).

## Vịt trưởng kho của lô

Hai bề mặt của lô — lưới thẻ lúc chạy và panel lúc kết thúc — mở đầu bằng cùng một
con vịt, cùng kích thước 40 pt, và cùng đọc **một** luật trạng thái, nên cả lô trông
như việc của một nhân vật chứ không phải hai. Luật đó là `QueueSupervisor`
(`Sources/Features/BatchConvert/ConversionQueueView.swift:333`), thuần và có test
riêng; thứ tự ưu tiên là:

1. lô đã giao **mọi** mục (`ConversionQueue.celebrates`: không chạy, có mục, số mục
   xong bằng tổng) → `.success`, cú nhảy một lần khi panel mở;
2. đang chạy → `.working`;
3. lô rỗng → `.sleeping`;
4. còn mục lỗi → `.fail`;
5. còn lại → `.idle`.

Prop đi kèm pose cũng theo một luật: `.working` vác hàng của mode (thùng hàng ở agent
mode, bánh răng quay ở standard mode), mọi pose còn lại giữ prop mà pose đó đòi
(`QueueSupervisor.prop`, `:357`). Lưới đọc luật này ở `WorkspaceGrid.swift:39`, panel
đọc ở `ConversionQueueView.swift:31`, nên một lô đang chạy luôn `.working` ở cả hai
chỗ và cú chúc mừng chỉ hiện ở panel — nơi người dùng còn nhìn thấy nó.

Còn từng hàng/card thì dùng dấu nhỏ, không dùng sân khấu: mục đang chạy có `BusyMark`
(`:371`) — vịt 18 pt ở `.sneaking` đứng yên — vì hàng đã có chữ phase và thanh tiến
độ lo phần chuyển động, thêm một vòng lặp nữa thành nhiễu. Đó chính là chỗ
`isActive: false` có tác dụng: pose giữ nguyên, không loop, không one-shot (xem
[animation.md](animation.md#sân-khấu-vịt-dùng-chung-duckstageview)). Mục xong dùng
`DoneMark` (`:403`), mục lỗi dùng `FailedMark` (`:385`) với một cái rung ngắn.

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/BatchConvert/BatchConvert.swift` | Đổi nhiều URL thành `QueueItem` và vào queue; `accept` nhận lô cho đường thả (reset flow chỉ khi queue nhận) | `start` `:7`, `accept` `:26`, `loadURLs` `:40`, `queue.start` `:34` |
| `Sources/Features/BatchConvert/ConversionQueue.swift` | Hàng đợi: chạy từng mục một, park chờ trả lời signing, retry, hủy, và ba luật hiển thị | `QueueItem` `:6`, `QueueItem.file` `:67`, `ConversionQueue` `:79`, `StopReason` `:82`, `isPanelVisible` `:130`, `panelVisible` `:133`, `showsWorkspaceGrid` `:161`, `workspaceGridVisible` `:166`, `panelTakesColumn` `:179`, `runningTitle` `:190`, `runningSubtitle` `:196`, `start` `:250`, `asksSigningQuestion` `:288`, `confirmParkedBatch` `:294`, `discardParkedBatch` `:301`, `retryFailed` `:310`, `cancel` `:326`, `dismiss` `:336`, `runNext` `:367`, `convert` `:398`, `markFailed` `:428`, `runEnded` `:436`, `openSafariExtensionSettings` `:499` |
| `Sources/Features/Main/WorkspaceGrid.swift` | Lưới thẻ trong lúc lô chạy | `WorkspaceGrid` `:11`, `minCardWidth` `:21`, `cards` `:93`, `QueueCard` `:123`, pill `:201`, thân thẻ `:234` |
| `Sources/Features/BatchConvert/ConversionQueueView.swift` | Panel kết quả sau khi lô xong (và panel tiến độ của chính nó) | struct `:8`, tiêu đề `:113`, dòng phụ `:118`, well các hàng `:134`, một hàng `:149`; `QueueSupervisor` `:333`, `BusyMark` `:371` |
| `Sources/Features/Main/DropRejection.swift` | Hàng lỗi cho vật bị từ chối khi thả nhiều | `queueItems` `:42`, `DroppedItemError` `:56` |
| `Sources/UserModeView.swift` | Chọn bề mặt của lô trong cột action | `actionColumn` `:223`, `queue.showsWorkspaceGrid` `:229`, `showsQueuePanel` `:255`, `handleDrop` `:839`, `startBatch` `:893` |
| `Sources/ConverterViewModel.swift` | Mỗi mục trong lô chạy một phiên convert như luồng đơn | `pickInput(allowBatch:)` `:1091`, `userConvert` `:388`, `userRunEnded` để queue nhận kết thúc |

## Trạng thái hiện tại

- **Xong.** Hàng đợi chạy thật: mỗi mục đi qua một phiên `ConverterViewModel.userConvert`
  với engine native JSONL v1, kết thúc được báo về queue qua `runEnded`
  (`ConversionQueue.swift:436`, các case `.installed` / `.failed` / `.cancelled`).
- **Xong.** Batch có thể park chờ người dùng trả lời câu hỏi signing trước khi bắt đầu
  (`asksSigningQuestion` `:288`, `confirmParkedBatch` `:294`, `discardParkedBatch` `:301`).
  Câu hỏi hỏi **một lần cho cả lô** (`signingWarningAnsweredForBatch`) và câu trả lời đi
  theo `Retry Failed`.
- **Xong.** Hàng đợi hiển thị inline trong cửa sổ chính, không còn sheet:
  `Sources/App.swift` không còn `.sheet(isPresented: $queue.isPresented)`, và
  `queue.isPresented` đã bị xoá. `UserModeView.actionColumn()` chọn bề mặt: lưới thẻ
  (`WorkspaceGrid`) khi `queue.showsWorkspaceGrid`, panel hàng (`ConversionQueueView`) khi
  lô đã xong nhưng còn hàng.
- **Giới hạn (có chủ ý).** Workspace nhận **một lô tại một điểm**: khi lô đang chạy, thả
  thêm file bị từ chối vì `canReselect`/`canPickInput` false (`Sources/UserModeView.swift:389`,
  `Sources/ConverterViewModel.swift:321`). Các mục **chạy tuần tự từng cái** — engine chỉ
  chạy một process, `Sources/Core/CLILease.swift:3`; "inline" là về hiển thị, không phải
  chạy song song. Thẻ trong lưới là trạng thái read-only: không có nút riêng cho từng mục,
  vì hủy và thử lại đều là hành động của cả lô.

Workspace nhiều thẻ này là Phase 2 của plan 3.0; quyết định và phản biện nằm ở
`plans/261125-2356-v30-workspace-command-palette/` (`plan.md`, `review.md` — O3–O7).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Feature gồm bốn file, và đường thả kết thúc ở BatchConvert.accept.
ls Sources/Features/BatchConvert                  # BatchConvert.swift, ConversionQueue.swift, ConversionQueueView.swift, DockProgress.swift
grep -n "static func accept\|queue.start(items" Sources/Features/BatchConvert/BatchConvert.swift Sources/UserModeView.swift
# phải ra: BatchConvert.swift:26, :34; UserModeView.swift không còn gọi start trực tiếp mà qua accept

# 2. Các điểm vào trong ConversionQueue đúng chỗ đã trích dẫn.
grep -n "static func file\|enum StopReason\|func start(\|func retryFailed\|private func runNext\|private func convert(\|private func markFailed" Sources/Features/BatchConvert/ConversionQueue.swift
# phải ra lần lượt: :67, :82, :250, :310, :367, :398, :428

# 3. Ba luật hiển thị là hàm thuần và đúng như mô tả.
grep -n "var isPanelVisible\|static func panelVisible\|var showsWorkspaceGrid\|static func workspaceGridVisible\|static func panelTakesColumn" Sources/Features/BatchConvert/ConversionQueue.swift   # :130, :133, :161, :166, :179

# 4. StopReason chỉ còn một giá trị (thiếu Xcode không dừng lô) và key copy tồn tại đúng một lần.
grep -n "case cancelled" Sources/Features/BatchConvert/ConversionQueue.swift   # :83; grep "case needsXcode" phải không ra gì
for k in queue.header.title queue.progress.count queue.subtitle.converting queue.summary.delivered queue.summary.failed queue.action.retry_failed queue.action.cancel queue.action.close queue.reason.cancelled queue.status.queued queue.status.converting queue.status.failed queue.position queue.action.show_log; do
  echo -n "$k: "; grep -h "\"$k\"" Resources/Localization/copy/*.json | wc -l
done                                            # mỗi dòng phải là 1

# 5. Item từ chối vẫn vào queue thành hàng lỗi.
grep -n "static func queueItems\|struct DroppedItemError" Sources/Features/Main/DropRejection.swift   # :42 và :56

# 6. Chọn nhiều file qua bảng chọn cũng vào batch.
grep -n "BatchConvert.start" Sources/ConverterViewModel.swift   # :1105, trong pickInput (bắt đầu :1091)

# 7. Cửa sổ chính không còn sheet hàng đợi, và chọn bề mặt theo luật của queue.
grep -c "sheet(isPresented: \$queue.isPresented)" Sources/App.swift      # 0 — không còn sheet
grep -n "queue.showsWorkspaceGrid" Sources/UserModeView.swift            # :229 — lưới thẻ khi lô chạy
grep -n "struct WorkspaceGrid" Sources/Features/Main/WorkspaceGrid.swift # :11 — lưới thẻ tồn tại
python3 -I scripts/gen-copy.py --check                                   # exit 0
```
