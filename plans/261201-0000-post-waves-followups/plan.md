---
title: "Outstanding follow-ups sau UI/UX waves 1-3 (2026-12-01)"
status: open — F-01 và F-02 đang được xử lý ở plans/261201-0000-fix-f01-f02 (executor DeepSeek); F-03 sẽ gộp vào vòng QC của đợt đó; F-04 (widget) chờ quyết định tính năng
created: 2026-12-01
---

Ghi nhận những gì còn tồn đọng sau khi waves 1-3 ship (c06af4a..c558eea, đã push
main). Nguồn: QC verdict [plans/reports/uiux-waves-1-3-qc-20261201.md](../reports/uiux-waves-1-3-qc-20261201.md)
(SHIP, 1 P1 + 4 P2) và các đề xuất đã thống nhất trong phiên. Mỗi mục: việc gì,
ở đâu, vì sao còn tồn đọng, bước tiếp theo đề xuất.

## Đã giải quyết trong đợt này (để khỏi lặp lại)

- **P1 convertAndWait trả kết quả batch cũ** — đã fix ở `730515d`: `guard queue.start(...) else { throw .busy }`, wait qua `isBatchPendingOrRunning`, tìm kết quả theo `item.id`. (Cũng khép luôn P2 "shortcut give up khi batch park ở câu hỏi signing".)
- **Carry fold mất animation** — đã fix ở `4772414` (`.animation(pick(micro), value: showsCarryDetail)` trên VStack cha của card).

## Còn tồn đọng

| # | Mục | Ở đâu | Mức độ | Bước tiếp theo đề xuất |
|---|---|---|---|---|
| F-01 | `ResignExtensionsIntent` tự re-sign từng record (`resignRecord`) thay vì gọi `BulkActions.fixAll()`: record `.notRegistered` bị codesign thay vì đăng ký lại nên vẫn không fix, nhưng vẫn bị đếm vào `fixed`; không claim `bulkStatus` nên cửa sổ không hiện tiến trình | `Sources/Features/Shortcuts/VibeduckIntents.swift:127-150` so với `Sources/Features/Health/BulkActions.swift:325` (`fixAll()`) | P2 | Delegate sang `fixAll()` hoặc xử lý `.notRegistered` qua `registerRecord` + claim `bulkStatus`; thêm test so sánh với Fix All của window |
| F-02 | `ExtensionDownload` chỉ kiểm `size <= maxBytes` (512 MB) **sau khi đã tải xong body**, và không có request timeout — link xấu có thể ngốn disk/time ở Caches trước khi bị từ chối | `Sources/Core/ExtensionDownload.swift:55` (`maxBytes`), `:111` (guard sau download) | P2 | Đọc `Content-Length` sớm và huỷ nếu quá cap; stream vào file tạm rồi mới check; thêm `timeoutInterval`; test bằng một response chậm/over-cap |
| F-03 | Hai commit fix của PM (`730515d`, `4772414`) nằm ngoài range QC đã audit (c06af4a..HEAD lúc QC chạy) | `git log c06af4a..HEAD` | quy trình | Gộp một vòng QC re-check 2 commit này vào đợt pre-publish trước khi bump version (mỗi re-check là một delegate_task mới) |
| F-04 | Notification Center widget (macOS 14+) cho trạng thái lần convert gần nhất — đã deferred vì cần thêm WidgetKit target vào `project.yml` và app target 13.5 nên phải availability-gate | đề xuất ở phiên waves 1-3, chưa có file nào | tính năng mới | Lên plan riêng khi cần: thêm target, gate `@available(macOS 14, *)`, widget đọc trạng thái từ `ConversionHistory` qua App Group |

## Ghi chú phạm vi

- Các finding lớn hơn từ đợt eval 2026-11-19 (CI gate, `SafeUnzip` P0, PATH của engine...) nằm trong các report riêng ở `plans/reports/` (vd `review-261119-0946-full-project-eval.md`); nếu còn hiệu lực thì xử lý theo từng plan tương ứng, không ghi trùng ở đây.
- Sau khi dọn cache/release (2026-12-01): `.build/`, `.release/`, `Engine/.build/`, `Resources/engine/` và các `Agent-Duck-*.dmg` cũ đã bị xóa khỏi máy local; muốn build/test lại thì chạy `bash scripts/test.sh` (tự tái tạo `.build/test-dd`) và `xcodegen generate` đã chạy trong test.sh.
