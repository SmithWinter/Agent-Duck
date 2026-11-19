---
phase: 02
title: Bảng SafariAlternatives: test tính toàn vẹn + quy trình bảo dưỡng
priority: P3
status: complete
effort: 0.5d
---

# Phase 02: Alternatives upkeep

## Context
Bảng `SafariAlternatives.table` là curated tay ~35 row, mỗi row từng được kiểm chứng "đúng developer + đúng bản Safari". Coverage là giới hạn thiết kế được chấp nhận (chống look-alike). Phase này biến cam kết đó thành (a) test chặn regression cấu trúc và (b) quy trình replenish/prune viết ra giấy, để phase-01 không xây trên bảng mục ruội.

## Requirements
1. Test tính toàn vẹn `Tests/SafariAlternativesTests.swift` (mới):
   - Mọi key là Chromium extension id hợp lệ: 32 ký tự `[a-p]` (theo alphabet Chrome id).
   - Không duplicate key; không hai id trỏ cùng app trừ khi comment ghi rõ lý do (cho phép — có tiền lệ NordPass legacy).
   - Mọi row `.appStore` có id số dương; mọi row `.web` có URL scheme https.
   - Row predicate: `lookup(chromeId:)` trả đúng struct cho id có row; id lạ → nil.
2. Quy trình bảo dưỡng (viết vào comment đầu file `SafariAlternatives.swift`, mở rộng comment hiện tại):
   - **Thêm row:** chỉ khi cả hai id (CWS + Mac App Store / trang vendor) được kiểm tra trực tiếp cùng lúc; ghi tên app vào comment row như hiện tại.
   - **Prune:** quét định kỳ theo đợt release lớn (2.1): mở từng App Store id, xoá row đã biến mất. Ghi lại trong ledger/plan khi prune.
3. Cập nhật `CHANGELOG` của release chứa phase-01 (mục Changed) — một dòng về việc hỏi trước khi convert; bảng giữ nguyên tính năng.

## Files
- `Tests/SafariAlternativesTests.swift` (mới)
- `Sources/Features/SafariAlternatives/SafariAlternatives.swift` (chỉ comment header quy trình)
- CHANGELOG của release tương ứng (4 file)

## Validation
- Test mới xanh trong suite; suite tổng xanh, zero warnings.
- Quy trình comment存在于 header file, reviewer đọc hiểu được mà không cần hỏi.

## Risks và rollback
- Không đụng runtime; rủi ro thấp nhất trong plan.
- Rollback: revert commit test; hệ thống không phụ thuộc.
