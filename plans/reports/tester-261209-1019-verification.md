# Tester verification — wave 3 (chạy bởi PM)

Ngày: 2026-12-09 10:53–11:08 (Asia/Saigon) · Vai trò: verify — **do PM thực hiện** sau khi delegate Tester (zai-glm-5-3-flash) bị Smart approve chặn 2 lần liên tiếp. Bằng chứng lệnh độc lập với Developer (thực chạy), người tổng hợp là PM; QC (họ model khác) sẽ audit lại ở bước sau.

## Kết quả từng tiêu chí

| Tiêu chí | Kết quả | Bằng chứng |
|---|---|---|
| 16 commit kể từ eeb607c khớp report Developer (15 code + 1 report... — kiểm đếm) | PASS | `git log --oneline eeb607c..HEAD` = 16 commit, khớp bảng trong [developer-261209-1019-wave3-p2-p3.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261209-1019-wave3-p2-p3.md) |
| Test hẹp đợt 1 (Contrast, StatusItemMenu, LocalizationParity, ListRowLayout, RevealMotion, TerminalReveal, ConfettiBurst) | PASS | TEST SUCCEEDED 11:03 (xcresult Test-Vibeduck-2026.12.09_11-03-09) |
| Test hẹp đợt 2 (BulkActions, UpdateTerminalLog + các unit gần thay đổi) | PASS | TEST SUCCEEDED — chạy gộp trong lượt trên (8 lớp -only-testing) |
| Expected-failure strict (lỗ AA đỏ/vàng trên canvas) fail đúng như mô tả, không phải vì lý do khác | PASS | ContrastTests 14/14 — known-gap test log expected failure 4.18:1 đúng comment của nó |
| Full gate `bash scripts/test.sh` | PASS | "** TEST SUCCEEDED **" + "all green" — đủ các step: appcast writer ok, release dry run ok, re-sign sweep ok, copy tables ok (562 keys), localization literals ok, batch test picker ok |
| `scripts/gen-copy.py --check` | PASS | "ok copy tables match the JSON (562 keys)" — copy mới (version_label, panel_query.field/.example) đã qua gen |

## Ghi chú

- Developer tự chạy 82 test hẹp trong 2 đợt (report của Developer); PM chạy lại 8 lớp test phủ các vùng đổi (đợt gộp TEST SUCCEEDED) và full gate — không lặp lại thí nghiệm đỏ-trước-fix của Developer (ngoài vai trò verify, như wave 2).
- Lỗ AA đỏ/vàng trên canvas vẫn MỞ theo chủ đích — test strict pin, chờ Designer ruling (re-audit đang chạy).
- Developer lưu ý phần UI chạy thật (DeliveredCard head pin, terminal log follow-the-end, nền sheet) cần mắt người — PM sẽ chụp ảnh app chạy thật ở 600pt 2 mode trong bước kết.

## Câu hỏi chưa giải quyết

1. Smart approve chặn delegate Tester 2 lần — các wave sau nên bật cho phép delegate test-runner trong cấu hình T3, hoặc chấp nhận PM verify như hiện tại.
