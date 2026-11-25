# Convert hàng loạt (BatchConvert)

Khi người dùng thả hoặc chọn nhiều mục cùng lúc, các mục đó không đi qua thẻ đơn lẻ
mà vào hàng đợi `ConversionQueue` và được convert lần lượt, mỗi mục một phiên engine.
Feature mỏng: `Sources/Features/BatchConvert/BatchConvert.swift` chỉ đổi input thành
`QueueItem`, còn hàng đợi và sheet nằm ở `Sources/Features/Shared/ConversionQueue.swift`
và `ConversionQueueView.swift` (thuộc feature Shared, xem [shared.md](shared.md)).
Sheet hàng đợi hiện được present từ `RootView` (`Sources/App.swift:637-640`).

## Người dùng thấy gì

1. **Bắt đầu một lô.** Ba đường vào: thả nhiều file lên cửa sổ chính
   (`handleDrop` với `providers.count > 1`, `Sources/UserModeView.swift:692`, gọi
   `BatchConvert.loadURLs` `:697` rồi `startBatch` `:741`); chọn nhiều file trong bảng
   chọn (`pickInput(allowBatch:)` với `panel.urls.count > 1`,
   `Sources/ConverterViewModel.swift:943-962`, gọi `BatchConvert.start` ở `:957`); hoặc chọn
   nhiều extension từ sheet nhập trình duyệt (xem [chrome-import.md](chrome-import.md)).
   Cả ba đều kết thúc ở `ConversionQueue.shared.start(items, vm:)`
   (`Sources/Features/BatchConvert/BatchConvert.swift:13`).
2. **Item bị từ chối vẫn thành một hàng lỗi.** `DropRejection.queueItems`
   (`Sources/Features/Main/DropRejection.swift:42`) biến mỗi URL bị từ chối thành một
   `QueueItem` mà bước prepare sẽ ném `DroppedItemError` kèm lý do — nên trên sheet, vật
   bị từ chối hiện như một hàng đỏ thay vì biến mất.
3. **Sheet hàng đợi** (`ConversionQueueView`, `Sources/Features/Shared/ConversionQueueView.swift:6`)
   hiện tiêu đề "Đang chuyển đổi theo lô (%1$d/%2$d)" (`queue.header.title` +
   `queue.progress.count`), dòng phụ "Đang chuyển đổi %@…" (`queue.subtitle.converting`),
   và một hàng cho mỗi mục với trạng thái "Đang chờ" / "Đang chuẩn bị…" /
   "Đang bắt đầu…" / tên phase đang chạy / "Đã xong" (các key `queue.status.*`). Hàng lỗi
   có nút "Xem nhật ký" (`queue.action.show_log`) và nút "Sao chép nhật ký"
   (`main.failed.copy_log`).
4. **Kết thúc lô.** Footer tổng kết "%d đã chuyển đổi", "%d lỗi", "cài Xcode rồi chạy lại
   phần còn lại" và "Bật chúng trong mục Phần mở rộng của Cài đặt Safari." (các key
   `queue.summary.*`), với các nút "Hủy hàng đợi" (`queue.action.cancel`), "Đóng"
   (`queue.action.close`), "Thử lại mục lỗi" (`queue.action.retry_failed`) khi có hàng lỗi,
   và "Mở Cài đặt Safari" (`store.prompt.action.open_safari`) khi có hàng thành công.
   Dừng giữa chừng vì thiếu Xcode hoặc do hủy sẽ ghi `StopReason.needsXcode` ("Cần Xcode")
   hoặc `.cancelled` ("Đã hủy") — `Sources/Features/Shared/ConversionQueue.swift:75-76`,
   key `queue.reason.*`.

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/BatchConvert/BatchConvert.swift` | Đổi nhiều URL thành `QueueItem` và vào queue | `start` `:7`, `loadURLs` `:18`, gọi `ConversionQueue.shared.start` `:13` |
| `Sources/Features/Shared/ConversionQueue.swift` | Hàng đợi: chạy từng mục một, park chờ trả lời signing, retry, hủy | `QueueItem` `:6`, `QueueItem.file` `:59`, `ConversionQueue` `:71`, `StopReason` `:74`, `start` `:167`, `asksSigningQuestion` `:205`, `confirmParkedBatch` `:211`, `retryFailed` `:227`, `cancel` `:243`, `runNext` `:283`, `convert` `:311`, `markFailed` `:341`, `runEnded` `:349`, `openSafariExtensionSettings` `:410` |
| `Sources/Features/Shared/ConversionQueueView.swift` | Sheet hiển thị hàng đợi | struct `:6`, tiêu đề `:49` |
| `Sources/Features/Main/DropRejection.swift` | Hàng lỗi cho vật bị từ chối khi thả nhiều | `queueItems` `:42`, `DroppedItemError` `:56` |
| `Sources/UserModeView.swift` | Điểm vào thả nhiều từ cửa sổ chính | `handleDrop` `:692`, `startBatch` `:741` (gọi queue ở `:752`) |
| `Sources/ConverterViewModel.swift` | Mỗi mục trong lô chạy một phiên convert như luồng đơn | `pickInput(allowBatch:)` `:943`, `userConvert` `:333`, `userRunEnded` để queue nhận kết thúc |
| `Sources/App.swift` | Nơi present sheet hàng đợi hiện tại | `.sheet(isPresented: $queue.isPresented)` `:637-640` |

## Trạng thái hiện tại

- **Xong.** Hàng đợi chạy thật: mỗi mục đi qua một phiên `ConverterViewModel.userConvert`
  với engine native JSONL v1, kết thúc được báo về queue qua `runEnded`
  (`ConversionQueue.swift:349`, các case `.installed` / `.failed` / `.needsXcode` /
  `.cancelled`).
- Batch có thể park chờ người dùng trả lời câu hỏi signing trước khi mở sheet
  (`asksSigningQuestion` `:205`, `confirmParkedBatch` `:211`, `discardParkedBatch` `:218`) —
  đang hoạt động.

## Đã lên kế hoạch (bản 3.0 — chưa implement): multi-drop workspace inline

**Trạng thái: đã lên kế hoạch** trong
`plans/261125-2356-v30-workspace-command-palette/plan.md` (Phase 2), chưa có code. Khi
xong Phase 2, hành vi dự kiến là:

- Khi thả hoặc chọn **nhiều** mục cùng lúc, cửa sổ chính không mở sheet modal nữa mà
  hiện **lưới thẻ theo từng extension** ngay trong main window, với hàng đợi chạy
  **inline** (không còn `ConversionQueueView` ở `frame(width: 480)`,
  `Sources/Features/Shared/ConversionQueueView.swift:39`). Khi chỉ có **một** file thì giữ
  nguyên flow single-drop hiện tại (thẻ đơn + CTA như mô tả ở trên).
- Các mục **vẫn chạy tuần tự từng cái** (engine chỉ chạy một process,
  `Sources/Core/CLILease.swift:3`) — "inline" là về hiển thị, không phải chạy song song.
- Giới hạn của bản 3.0: workspace nhận **một lô tại một điểm** — khi queue đang chạy,
  thả thêm file bị từ chối vì `canReselect`/`canPickInput` false
  (`Sources/UserModeView.swift:693`, `Sources/ConverterViewModel.swift:271-275`).
- Câu hỏi signing vẫn hỏi **một lần cho cả lô** (`signingWarningAnsweredForBatch`,
  `ConversionQueue.swift:185-201`).

Xem thêm phản biện ở
`plans/261125-2356-v30-workspace-command-palette/review.md` (O3–O5: cần thêm nhánh
queue-running trong `UserModeView` và đụng `Sources/App.swift` khi chuyển sheet thành
panel inline). Command Palette ⌘K của cùng plan 3.0 có tài liệu riêng ở
[command-palette.md](command-palette.md).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Feature chỉ có đúng một file, và cả ba đường vào đều gọi cùng một queue.
ls Sources/Features/BatchConvert                  # chỉ có BatchConvert.swift
grep -n "ConversionQueue.shared.start" Sources/Features/BatchConvert/BatchConvert.swift Sources/UserModeView.swift
# phải ra: BatchConvert.swift:13 và UserModeView.swift:752

# 2. Các điểm vào trong ConversionQueue đúng chỗ đã trích dẫn.
grep -n "static func file\|enum StopReason\|func start\|func retryFailed\|private func runNext\|private func convert\|private func markFailed" Sources/Features/Shared/ConversionQueue.swift
# phải ra lần lượt: :59, :74, :167, :227, :283, :311, :341

# 3. StopReason đúng hai giá trị và key copy tồn tại đúng một lần.
grep -n "case needsXcode\|case cancelled" Sources/Features/Shared/ConversionQueue.swift   # :75 và :76
for k in queue.header.title queue.progress.count queue.subtitle.converting queue.summary.delivered queue.summary.failed queue.action.retry_failed queue.action.cancel queue.action.close queue.reason.needs_xcode queue.reason.cancelled queue.status.queued queue.action.show_log; do
  echo -n "$k: "; grep -h "\"$k\"" Resources/Localization/copy/*.json | wc -l
done                                            # mỗi dòng phải là 1

# 4. Item từ chối vẫn vào queue thành hàng lỗi.
grep -n "static func queueItems\|struct DroppedItemError" Sources/Features/Main/DropRejection.swift   # :42 và :56

# 5. Chọn nhiều file qua bảng chọn cũng vào batch.
grep -n "BatchConvert.start" Sources/ConverterViewModel.swift   # :957, trong pickInput (bắt đầu :943)

# 6. Sheet hàng đợi đang được present từ RootView; bản 3.0 (đã lên kế hoạch) chuyển
#    thành panel inline trong cửa sổ chính — kiểm trạng thái "đã lên kế hoạch".
grep -n "sheet(isPresented: \$queue.isPresented)" Sources/App.swift   # :637
ls plans/261125-2356-v30-workspace-command-palette/plan.md           # phải tồn tại
ls -d Sources/Features/CommandPalette 2>&1                            # hiện là "No such file or directory"
```
