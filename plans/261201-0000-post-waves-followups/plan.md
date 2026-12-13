---
title: "Outstanding follow-ups sau UI/UX waves 1-3 (2026-12-01)"
status: F-01..F-04 DONE (F-04 widget ship ở commit feat(widget), gate 948 tests green); còn lại 2 mục nhỏ A-2/A-5 xem bên dưới
created: 2026-12-01
---

Ghi nhận những gì còn tồn đọng sau khi waves 1-3 ship (ff0a467..1ff3313, đã push
main). Nguồn: QC verdict [plans/reports/uiux-waves-1-3-qc-20261201.md](../reports/uiux-waves-1-3-qc-20261201.md)
(SHIP, 1 P1 + 4 P2) và các đề xuất đã thống nhất trong phiên. Mỗi mục: việc gì,
ở đâu, vì sao còn tồn đọng, bước tiếp theo đề xuất.

## Đã giải quyết trong đợt này (để khỏi lặp lại)

- **P1 convertAndWait trả kết quả batch cũ** — đã fix ở `654a18a`: `guard queue.start(...) else { throw .busy }`, wait qua `isBatchPendingOrRunning`, tìm kết quả theo `item.id`. (Cũng khép luôn P2 "shortcut give up khi batch park ở câu hỏi signing".)
- **Carry fold mất animation** — đã fix ở `ec83cb9` (`.animation(pick(micro), value: showsCarryDetail)` trên VStack cha của card).

## Còn tồn đọng

| # | Mục | Ở đâu | Mức độ | Trạng thái / bước tiếp theo |
|---|---|---|---|---|
| F-01 | `ResignExtensionsIntent` đi đúng đường Fix All (register thay vì codesign `.notRegistered`, claim `bulkStatus`, trả count của runner) | `VibeduckIntents.swift`, `BulkActions.swift` (`fixPlan`/`runFixPlan`) | P2 | **DONE** `e88fa01` + test parity `FixAllPathParityTests`; QC SHIP; PM fix thêm A-1 (claim đồng bộ trong `fixAll`) ở `d3fdb2f` |
| F-02 | `ExtensionDownload` từ chối sớm theo Content-Length, cap khi stream, thêm timeout 60s/300s | `Sources/Core/ExtensionDownload.swift` | P2 | **DONE** `2b31f96`; QC SHIP. Cần **manual check 1 lần** trước khi bump version: 1 link Content-Length trá hình + 1 link lớn không length (QC objection 3) |
| F-03 | QC re-check 2 commit fix của PM (`654a18a`, `ec83cb9`) nằm ngoài range audit cũ | — | quy trình | **DONE** trong [fix-f01-f02-qc-20261201.md](../reports/fix-f01-f02-qc-20261201.md) — cả 2 pass, verdict SHIP |
| F-04 | Notification Center widget (macOS 14+) cho trạng thái lần convert gần nhất | `Sources/Core/WidgetSnapshot.swift`, `Widget/`, `project.yml` | tính năng mới | **DONE** — plan [261204-0000-notification-center-widget](../261204-0000-notification-center-widget/plan.md), tài liệu [docs/features/widget.md](../../docs/features/widget.md). Lệch plan: App Group không ký được ở repo này (cần provisioning profile) nên snapshot đi qua container sandbox của chính widget; runtime vẫn là manual gate |

## Ghi chú phạm vi

- Các finding lớn hơn từ đợt eval 2026-11-19 (CI gate, `SafeUnzip` P0, PATH của engine...) nằm trong các report riêng ở `plans/reports/` (vd `review-261119-0946-full-project-eval.md`); nếu còn hiệu lực thì xử lý theo từng plan tương ứng, không ghi trùng ở đây.
- Sau khi dọn cache/release (2026-12-01): `.build/`, `.release/`, `Engine/.build/`, `Resources/engine/` và các `Agent-Duck-*.dmg` cũ đã bị xóa khỏi máy local; test.sh đã được vá (`c9c6c66`) để tự `mkdir -p Resources/engine` trước `xcodegen generate`.
- Còn 2 mục nhỏ từ QC đợt F-01/F-02 (không block): A-2 — intent path chưa surface per-record failure (chờ quyết định của user); A-5 — `resourceTimeout` 300s có thể false-timeout trên link chậm với package ~512MB (chỉ theo dõi user report, knob đã biết).
