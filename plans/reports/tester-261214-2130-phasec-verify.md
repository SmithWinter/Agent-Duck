# Tester — Phase C verify: hàng đợi batch (queue supervisor duck)

- Ngày: 2026-12-14 21:30 (Asia/Saigon)
- Vai trò: Tester (read-only; không sửa code, không commit, không push)
- Đối tượng verify: `6b024bde feat(batch): give the queue one supervisor duck` + `cc919214 docs(reports): record the phase C implementation trail`; diff audit `dcde7105..HEAD`; ahead `origin/main` 2, chưa push.
- Nguồn: [developer report](developer-261214-2128-phasec-queue.md), [designer brief mục C](designer-261214-2005-duck-animation-phases-brief.md), [plan.md](../261214-2002-agent-duck-animation/plan.md)

## Kết quả: 10/10 PASS

### AC1 — Một rule pose cho cả hai bề mặt: PASS

Cả hai bề mặt cùng gọi `QueueSupervisor.state(isRunning:itemCount:doneCount:failedCount:)`:

- `WorkspaceGrid.swift:37` (`supervisorState`) dùng trong `header` tại dòng 50: `DuckStageView(state: supervisorState, ..., size: QueueSupervisor.size)`.
- `ConversionQueueView.swift:29` (`supervisorState`) dùng trong header `HStack(alignment: .top)` tại dòng 48–49.

Grep `QueueSupervisor` toàn `Sources/` và `Tests/`: chỉ có 2 file nguồn trên + test pin. Không tồn tại rule pose thứ hai copy riêng cho từng màn. `QueueSupervisor` là enum thuần, đặt cạnh `BusyMark` trong `ConversionQueueView.swift:341` với doc comment ghi rõ "the one rule both batch surfaces read".

### AC2 — Mapping đúng bảng brief: PASS

`QueueSupervisor.state` ([ConversionQueueView.swift:349-360](../../Sources/Features/BatchConvert/ConversionQueueView.swift#L349)) theo đúng thứ tự ưu tiên:

| Điều kiện | Pose | Bằng chứng |
|---|---|---|
| mọi item delivered (`celebrates`: `!isRunning && itemCount>0 && doneCount==itemCount`, `ConversionQueue.swift:139`) | `.success` | nhánh 1 |
| `isRunning` | `.working` | nhánh 2 |
| `itemCount == 0` | `.sleeping` | nhánh 3 |
| `failedCount > 0` | `.fail` | nhánh 4 |
| còn lại | `.idle` | nhánh 5 |

Prop ([ConversionQueueView.swift:363-368](../../Sources/Features/BatchConvert/ConversionQueueView.swift#L363)): `.working` → `.crate` (agent) / `.gear` (standard); các pose còn lại đi qua `state.suggestedProp(agent:)` (fail → badgeAlert, sleeping → zzz, idle/success → none). Cả 9 test pin trong `QueueSupervisorStageTests` chốt đúng bảng này (xem AC5).

### AC3 — BusyMark duck mini 18pt GIỮ YÊN: PASS

`BusyMark` ([ConversionQueueView.swift:371-381](../../Sources/Features/BatchConvert/ConversionQueueView.swift#L371)): `DuckStageView(state: .sneaking, size: 18, isActive: false)`, body chỉ có đúng một view đó — không thêm `TimelineView`, animation hay loop nào của riêng BusyMark. Trên kit Phase A, `isActive: false` đúng nghĩa tạm dừng: `DuckStageTiming.timelinePaused` ([DuckStage.swift:181-184](../../Sources/Features/AgentMode/DuckStage.swift#L181)) trả `true` khi `!active`, và `DuckStageView` truyền nó vào `TimelineView(.animation(..., paused:))` ([DuckStageView.swift:61](../../Sources/Features/AgentMode/DuckStageView.swift#L61)) — timeline đứng, pose giữ tĩnh, không có vòng animation thứ hai trong vùng hàng. Grep `Pulse` trong cả hai file nguồn Phase C: không còn dấu vết nào của nhịp per-item bị cắt.

### AC4 — ConversionQueue.swift nguyên vẹn: PASS

`git diff dcde7105..HEAD -- Sources/Features/BatchConvert/ConversionQueue.swift` → **0 dòng**. Grep diff cho `logPopover|rowsCard|footer|ViewThatFits|LogExcerpt|Copy Log`: không dòng `-`/`+` nào chạm các khối này. Logic queue (`panelVisible`, `panelTakesColumn`, `workspaceGridVisible`, `celebrates`, `takeCelebration`) chỉ được ĐỌC, không bị sửa.

### AC5 — Test hẹp: PASS

Lệnh chạy (app đã cài ở `/Applications/Agent Duck.app` nên truyền testhost id làm argument):

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/QueueSupervisorStageTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost
```

Output thật: `Executed 9 tests, with 0 failures (0 unexpected) in 0.009 (0.015) seconds` — **TEST SUCCEEDED**. 9 method đúng như report Developer liệt kê, trong đó `testTheWorkingSupervisorCarriesTheModeCargo` pin cả prop theo mode, `testABusyRowShowsTheCrouchedDuckAtRowScale` pin `BusyMark.state == .sneaking`, `BusyMark.size == 18`.

### AC6 — Full gate: PASS

`bash scripts/test.sh` (nền, log `/tmp/phasec-testgate.log`, exit 0):

- `xcodegen project` không flag pbxproj stale (pbxproj đã commit đúng).
- `xcodebuild test`: `Executed 1249 tests, with 0 failures (0 unexpected)` — khớp report Developer; log có đúng 1249 dòng `Test Case ... passed`.
- appcast writer, release dry run, re-sign refusal sweep, copy tables (639 key), localization literals, docs anchors (640), batch test picker: từng bước in `ok` riêng, cuối log `all green`.
- Sau gate `git status --porcelain` in trống — **cây sạch**, test.sh không phải revert pbxproj.

### AC7 — Copy parity: PASS

- Diff `dcde7105..HEAD` không có file nào trong `Resources/Localization/` — không key copy mới (kể cả `queue.supervisor.resting`, được bỏ có chủ đích).
- Grep `queue.supervisor.resting` trong `Sources/ Resources/ Tests/ docs/`: không có kết quả — không còn tham chiếu treo nào trỏ tới key đã bỏ.
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (639 keys)`, exit 0.

### AC8 — Commit hygiene: PASS

`git log --format=%B origin/main..HEAD`:

- `6b024bde feat(batch): give the queue one supervisor duck` — conventional, thể mệnh lệnh, không trailer AI (không `Co-Authored-By`, không `Generated by`).
- `cc919214 docs(reports): record the phase C implementation trail` — như trên.
- pbxproj (`Vibeduck.xcodeproj/project.pbxproj`, +4 dòng cho test bundle mới) nằm trong commit feature `6b024bde`; commit docs không có pbxproj.
- `git rev-list origin/main..HEAD --count` = 2, chưa push (đúng ràng buộc Developer không push).

### AC9 — C11: PASS

`git diff --stat dcde7105..HEAD -- Sources/Core/ Sources/Conversion/` → rỗng (0 file, 0 dòng). Diff chỉ chạm `Features/BatchConvert/`, `Features/Main/`, `Tests/`, pbxproj, docs, reports. Batch-test lấy mẫu store **không bắt buộc** cho wave này.

### AC10 — Docs anchors: PASS

Diff cập nhật đúng 2 file docs ([animation.md](../../docs/features/animation.md), [batch-convert.md](../../docs/features/batch-convert.md)) cho 4 anchor dịch dòng (1 anchor QueueCard + 3 mốc Shake/StampIn/bounceSymbol). `python3 -I scripts/check-docs-anchors` → `ok docs anchors hold (640 anchors in 51 docs, 2 warning(s))`, exit 0; cả 2 warning đều là `Sources/Core/EnginePin.swift` đã xoá từ trước (lịch sử), không phải drift của Phase C. Bước docs anchors trong gate cũng xanh.

## Ghi chú đối chiếu (đã kiểm nguồn, không coi PASS sẵn)

1. **`.sleeping` là nhánh phòng thủ — đúng như Developer nói.** Từ nguồn: `UserModeView.swift:228-237` chỉ dựng `ConversionQueueView` khi `showsQueuePanel`, và `panelTakesColumn` (`ConversionQueue.swift:179`) cần `isPanelVisible` = `isRunning || itemCount>0`. Nhánh `.sleeping` cần `!isRunning && itemCount==0`, mâu thuẫn với điều kiện hiển thị panel; `WorkspaceGrid` cần `isRunning && itemCount>0` nên cũng không bao giờ thấy hàng trống. Thiết kế chủ đích, không FAIL.
2. **Bỏ `queue.supervisor.resting` và bỏ Pulse per-item: không sót mã chết.** Không key JSON, không tham chiếu nguồn, không `Pulse`/`DuckMiniRunner` còn sót trong hai file; nhãn trạng thái vẫn đọc từ `queue.*` có sẵn. Cắt sạch, không loose end.

## Remaining risk (không chặn, chuyển Designer pass đợt sau)

- Chưa kiểm bằng mắt ở GUI 800×600 (độ nét duck 18pt trong chip 20pt của grid; header panel agent mode nơi hat-arming chạy cạnh success hop): không chạy được trên test host windowless. Không đụng tới tiêu chí nào ở trên.

Status: DONE
Summary: Phase C đạt 10/10 acceptance criteria: một rule pose thuần phục vụ cả hai bề mặt với 9 test pin, BusyMark tĩnh qua cờ isActive của kit, ConversionQueue.swift nguyên vẹn, gate đầy đủ xanh (1249 tests / 0 failures, cây sạch sau gate), copy parity và docs anchors đều ok, 2 commit conventional sạch không trailer AI.
Concerns/Blockers: chỉ còn rủi ro thị giác GUI 800×600 chưa kiểm bằng mắt (giới hạn môi trường test host), đã ghi trong remaining risk cho Designer pass đợt sau.
