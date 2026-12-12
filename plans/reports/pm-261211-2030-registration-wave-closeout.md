# Registration wave — PM close-out

Đợt sửa lỗi "convert xong mà Safari không nhận" (notRegistered), mở từ report
end user 3.0.13-beta ngày 09-12. Kết thúc ngày 11-12-2026. Quyết định ship/push
thuộc maintainer; wave để lại 4 commit local trên `main`, chưa push, chưa bump
version.

## Kết quả

Engine không còn báo "✓ Done" khi PlugInKit chưa có đăng ký hợp lệ của bundle
vừa convert, trên cả đường cài mới lẫn đường convert-đè (re-install) — và nút
"Fix to register it again" không còn báo thành công khi đăng ký không được xác
nhận.

| Commit | Nội dung |
|---|---|
| `65e1844` | Engine đọc lại listing PlugInKit sau khi add (lsregister trước, cửa sổ 15×1s, re-add một lần giữa chừng); daemon không liệt kê đúng path thì fail `INSTALL_FAILED` với tên appex |
| `0c0547a` | App: nút Fix đăng ký đúng thứ tự và xác nhận từng appex; không confirm thì `ResignError.registrationUnconfirmed` hiện qua fix-failures dialog; health check giữ nguyên fail-open |
| `9cb6631` | Đường re-install: capture UUID record cũ tại path → `pluginkit -r` best-effort → `-a` → chỉ xác nhận record có UUID mới; record cũ cùng path không thể thỏa read-back |
| `a24d2b1` | Developer report |

## Chuỗi kiểm chứng

- Developer: engine suite 335 test xanh khi bàn giao; `ExtensionResignerTests` 20/0.
- Tester (độc lập, [report](tester-261210-1739-registration-verify.md)): 5/5 tiêu chí pass trên code + test; live conversion **tái hiện đúng bug gốc** trên đường re-install với engine chưa có `9cb6631` (exit 0, ok:true, sau đó mất đăng ký vì read-back khớp record cũ cùng path).
- PM follow-up `9cb6631`: engine suite **340 test, 0 fail** (5 test mới); **live re-verify đúng kịch bản đó với engine mới**: exit 0, đăng ký với UUID mới tại đúng path, còn sống qua full gate.
- QC ([ruling](qc-261211-2019-registration-ruling.md)): cả 3 commit PASS, objection của Tester được đóng bởi `9cb6631`, verdict **SHIP**.
- Full gate `scripts/test.sh`: **all green** — app suite 1041 test, 0 fail, cùng appcast writer / release dry run / re-sign refusal / copy tables / localization / batch-test picker.

## Rủi ro còn lại (đã phê duyệt là follow-up, không phải blocker)

1. **Prune qua đêm của daemon + rác Launch Services** — quan sát được: record add thủ công ngày 10-12 biến mất qua đêm không reboot; `lsregister -dump` thấy LS giữ record rác cùng bundle id trỏ vào workspace temp đã xoá (mỗi lần engine build đều để lại rác). Giả thuyết: reconcile của PlugInKit resolve parent theo bundle id, gặp rác path chết thì prune entry. Follow-up: (a) kiểm chứng `lsregister -u` key theo path (không theo bundle id) rồi cho engine unregister build-tree trước khi xoá workspace; (b) tái hiện prune có/không có rác. Đây có thể là lớp nguyên nhân sâu nhất của bug user gốc.
2. **Old-order paths** chưa có read-back: đuôi `resignBlocking` và `SafariExtensionReinstaller` — health monitor + nút Fix (đã confirm) sẽ phát hiện và phục hồi.
3. **Mua Thông Minh** (`hfgkoa…`) build_failed 4s trên máy user (trên máy dev build OK) — vấn đề riêng, chưa điều tra.
4. Backlog [tăng tốc / giảm phụ thuộc Xcode](options-261210-1731-xcode-speed-dependence.md) — maintainer chọn giữ nguyên ngày 10-12.

## Trạng thái máy

Live verification đã convert lại "Close Duplicate Tabs" đè lên bản có sẵn
(cùng bundle id `com.vibeduck.CloseDuplicateTabsb63f1fba`, không để lại app
mới); đăng ký hiện còn với UUID mới `BAB496F1-…`, Timestamp 13:26:09 UTC
11-12.
