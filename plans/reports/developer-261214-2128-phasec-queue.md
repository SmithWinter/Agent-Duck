# Developer — Phase C: hàng đợi batch + log (wave 18)

- Ngày: 2026-12-14 21:28 (Asia/Saigon)
- Vai trò: Developer (implement, commit local, không push/tag/PR)
- Commit: `6b024bde feat(batch): give the queue one supervisor duck`
- Nguồn: [designer brief](../reports/designer-261214-2005-duck-animation-phases-brief.md) mục Phase C, [plan.md](../261214-2002-agent-duck-animation/plan.md), PM ruling gộp hai màn trong một wave

## FINDINGS

1. **Một luật pose cho cả hai bề mặt.** `QueueSupervisor.state(isRunning:itemCount:doneCount:failedCount:)` ([ConversionQueueView.swift:333](../../Sources/Features/BatchConvert/ConversionQueueView.swift:333)) là hàm thuần duy nhất quyết định pose; `WorkspaceGrid.header` và header của `ConversionQueueView` cùng đọc nó, nên hai màn không thể lệch nhau. Thứ tự ưu tiên, có chủ đích: lô xong toàn thắng → `.success`; đang chạy → `.working`; hàng trống → `.sleeping`; còn item lỗi → `.fail`; còn lại → `.idle`.

2. **Ba trạng thái nền theo PM ruling, hai trạng thái kết thúc theo AC của brief.** PM chốt working / idle / sleeping; brief đồng thời yêu cầu cú nhảy một lần khi lô xong toàn thắng và pose cụp khi có lỗi, nên bảng ánh xạ có 5 nhánh. `.success` suy ra từ `ConversionQueue.celebrates` (thuần, không tiêu thụ token), nên pose đứng yên sau cú nhảy và `takeCelebration()` vẫn chỉ bắn confetti đúng một lần.

3. **Bỏ phần "8 giây rồi ngủ" của brief.** PM ruling neo `.sleeping` vào hàng trống, không vào bộ đếm 8 giây; tôi theo ruling — ít timer hơn, và trạng thái suy ra hoàn toàn từ dữ liệu hàng đợi. Hệ quả thật: với kiến trúc hiện tại, `ConversionQueueView` chỉ được dựng khi `isPanelVisible` (luôn > 0 item) và `WorkspaceGrid` chỉ khi `isRunning`, nên `.sleeping` là nhánh phòng thủ cho lúc `dismiss()` xoá hàng; nó được pin test nhưng không xuất hiện trong hai màn này.

4. **Duck trưởng kho ở header cả hai màn.** `WorkspaceGrid.header` ([WorkspaceGrid.swift:49](../../Sources/Features/Main/WorkspaceGrid.swift:49)) là `HStack(.center)` bắt đầu bằng `DuckStageView(size: 40)`; header panel bọc trong `HStack(.top)` ([ConversionQueueView.swift:48](../../Sources/Features/BatchConvert/ConversionQueueView.swift:48)) với duck bên trái cặp title/subtitle, `.overlay { ConfettiBurst }` phủ lên cả cụm như brief yêu cầu. `ProgressView`, `rowsCard`, `logPopover` (width 420, `LogExcerpt`, `Copy Log`) và `footer` (`ViewThatFits`) không đổi.

5. **Đạo cụ:** `.working` → crate ở agent mode, gear ở standard mode đúng bảng brief; các pose còn lại dùng `DuckState.suggestedProp(agent:)` (fail → badgeAlert, sleeping → zzz, success/idle → none) để không đặt thêm luật riêng.

6. **BusyMark thành duck mini đứng yên.** `BusyMark` ([ConversionQueueView.swift:371](../../Sources/Features/BatchConvert/ConversionQueueView.swift:371)) giữ nguyên tên làm điểm thay duy nhất cho cả `row(_:)` và `QueueCard.busyChip`, giờ là `DuckStageView(state: .sneaking, size: 18, isActive: false)`. `isActive: false` là cờ tạm dừng của kit: pose `.sneaking` tĩnh, không `TimelineView` chạy, không loop thứ hai trong hàng — hàng đã có nhịp riêng ở nhãn phase và `PercentLoader`. Hàng đợi chạy tuần tự nên đúng một BusyMark tồn tại tại một thời điểm.

7. **Reduce Motion:** không thêm nhánh RM nào ở hai view — kit đã xử lý (loop dừng, `settleAnimation` thành cross-fade 150 ms, prop tĩnh). `BusyMark` vốn tĩnh; `FailedMark` tự bỏ `Shake` và `DoneMark` dùng `bounceSymbol`, cả hai đã tôn trọng RM từ trước.

8. **Không đụng logic hàng đợi.** `Sources/Features/BatchConvert/ConversionQueue.swift` không sửa một dòng; các test `ConversionQueuePanelTests` / `ConversionQueueFlowTests` xanh nguyên trạng.

9. **Docs anchor drift do chính thay đổi này.** Hai file nguồn dài ra nên ba anchor trong docs trỏ sai chỗ dù vẫn nằm trong file: `WorkspaceGrid.swift:108 → :123` (QueueCard) trong [batch-convert.md](../../docs/features/batch-convert.md:33), và ba mốc trong khối kiểm chứng [animation.md](../../docs/features/animation.md:66) (`ConversionQueueView.swift:331 → :393` Shake, `:39 → :59` StampIn, `:348 → :410` bounceSymbol). `scripts/check-docs-anchors` xanh: 640 anchor, 2 warning lịch sử có sẵn.

10. **Copy:** không thêm key. Key `queue.supervisor.resting` trong brief là tuỳ chọn và gắn với trạng thái ngủ nghỉ — trạng thái không render được ở hai màn này (mục 3), nên thêm vào JSON sẽ là chuỗi chết kèm ràng buộc parity 4 biến thể mà không ai đọc. Nhãn trạng thái vẫn lấy nguyên từ `queue.*` trong `copy-sheets.json` / `copy.json`.

11. **xcodegen:** đã chạy `xcodegen generate`, `Vibeduck.xcodeproj/project.pbxproj` (thêm `QueueSupervisorStageTests.swift`) nằm trong commit. Không đụng `CHANGELOG*`, `project.yml` version, appcast.

## TESTS

- Test mới: `Tests/QueueSupervisorStageTests.swift` — 9 case, pin toàn bộ bảng ánh xạ: lô đang chạy (kể cả khi đã xong 1 item và khi có 1 lỗi giữa lô) → `.working`; lô xong toàn thắng → `.success`; lô dừng còn lỗi (2/3, 1/3, 0/2) → `.fail`; lô dừng không có phán quyết (huỷ giữa chừng, chờ trả lời ký) → `.idle`; hàng trống → `.sleeping`; lô đang chạy thắng danh sách trống; prop theo mode (`.working` agent → crate, standard → gear; fail → badgeAlert; sleeping → zzz; idle/success → none); `QueueSupervisor.size == 40`; `BusyMark.state == .sneaking`, `BusyMark.size == 18`.
- Chạy hẹp: `xcodebuild test -only-testing:VibeduckTests/QueueSupervisorStageTests` → 9/9 pass (0.009 s).
- Gate đầy đủ `bash scripts/test.sh` → **all green**, exit 0: `xcodegen` khớp pbxproj đã commit, **1249 test, 0 failure**, appcast writer, release dry run, re-sign sweep, copy tables (639 key), localization literals, docs anchors (640), batch test picker.
- Chưa kiểm bằng mắt: chưa chạy app để xem hình ở 800×600 (sáng/tối, standard/agent, RM bật/tắt). Rủi ro thị giác còn lại nằm ở độ nét duck 18 pt trong chip 20 pt và ở việc header panel cao thêm ~0 pt nhờ xếp ngang.

## OBJECTIONS

1. **`.sleeping` không quan sát được** trong hai màn này (mục 3). Nếu PM muốn nó thật sự xuất hiện thì phải đổi điều kiện hiển thị — việc đó đụng `ConversionQueue`, thứ bị cấm trong wave này. Đề nghị giữ như hiện tại và ghi nhận.
2. **Bỏ `queue.supervisor.resting`** (mục 10) — ngược với một dòng trong brief. Nếu PM vẫn muốn key này, thêm 4 biến thể vào `copy-sheets.json` + `python3 -I scripts/gen-copy.py` là đủ, nhưng khi đó nên có chỗ đọc thật.
3. **Bỏ nhịp `Pulse` khi `finishedCount` tăng** (brief mục C.1.1). Cú nhún 1.2 s đã do kit lo; thêm một pulse theo từng item trên cùng con duck dễ đọc thành giật, và nó là motion thứ hai trong cùng vùng. Ghi nhận là cắt có chủ ý, không phải sót.
4. **`isActive: false` cho BusyMark** là cách dùng cờ của kit để "giữ yên", không đúng nghĩa gốc ("thẻ bị che / panel đóng"). Tôi đã ghi rõ lý do trong doc comment của `BusyMark`; nếu QC thấy lạm dụng, phương án sạch hơn là `DuckArt(pose: .preset(.sneaking, hat:))` — nhưng như vậy là tự dựng scene ngoài `DuckStageView`, trái quy tắc asset của plan.

Status: DONE
Summary: Duck trưởng kho dùng chung một luật pose cho `WorkspaceGrid` và `ConversionQueueView`, BusyMark thành duck mini tĩnh, 9 test pin bảng ánh xạ, gate `bash scripts/test.sh` xanh toàn bộ (1249 test) và commit local `6b024bde` không có trailer AI.
Concerns/Blockers: `.sleeping` hiện là nhánh phòng thủ chứ không quan sát được trong hai màn; key copy tuỳ chọn của brief không được thêm vì không có chỗ đọc. Cần verify thị giác ở 800×600 trước khi ship.
