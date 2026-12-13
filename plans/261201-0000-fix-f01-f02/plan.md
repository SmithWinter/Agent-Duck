---
title: "Fix follow-ups F-01 + F-02 sau UI/UX waves 1-3"
status: delegated to executor (DeepSeek)
created: 2026-12-01
---

Nguồn: [plans/261201-0000-post-waves-followups/plan.md](../261201-0000-post-waves-followups/plan.md)
(plan ghi tồn đọng). Đợt này xử lý 2 mục code:

## F-01 — ResignExtensionsIntent phải đi đúng đường Fix All

`Sources/Features/Shortcuts/VibeduckIntents.swift:127-150` đang loop `resignRecord`
trên `fixAllTargets`: record `.notRegistered` bị codesign (không đăng ký lại) nhưng
vẫn bị đếm vào `fixed`, và intent không claim `bulkStatus` nên cửa sổ không hiện
tiến trình. QC đề xuất: delegate sang `BulkActions.fixAll()` hoặc xử lý
`.notRegistered` qua `registerRecord` + claim `bulkStatus` + retire cert-renewal notice.

Yêu cầu: đọc `Sources/Features/Health/BulkActions.swift` (đặc biệt `fixAll()` ở :325
và `fixAllTargets`, `canFixAll`, `resignRecord`, `registerRecord` nếu có) trước khi
sửa. Ưu tiên tái sử dụng đúng logic của Fix All (nếu `fixAll()` gắn UI thì tách một
runner dùng chung được cả window lẫn intent, không copy-paste). Intent vẫn phải
trả về số extension fixed và ném `ShortcutsError.busy` khi không claim được.
Test: so sánh đường intent với đường Fix All của window (cùng target list, cùng
kết quả), bao gồm case `.notRegistered`.

## F-02 — ExtensionDownload: chặn sớm theo Content-Length, stream kiểm size, thêm timeout

`Sources/Core/ExtensionDownload.swift:55` (`maxBytes` = 512 MB) và `:111` hiện guard
**sau khi** đã tải xong body; không có request timeout. Một link xấu có thể ngốn
dung lượng Caches và thời gian trước khi bị từ chối.

Yêu cầu: đọc toàn bộ file trước. Đổi sang: đọc `expectedContentLength` ngay khi có
response, huỷ nếu quá `maxBytes`; nếu không có length thì stream vào file tạm và
đếm byte trong lúc ghi, huỷ khi vượt cap; thêm `timeoutIntervalForRequest` /
`timeoutIntervalForResource` hợp lý. Giữ nguyên các helper thuần đã có test
(scheme/host, magic bytes, sanitize tên file) — mở rộng test cho phần mới (quyết
định refuse theo content-length, đếm byte vượt cap, timeout constant ở một chỗ).
Chuỗi lỗi người dùng giữ nguyên hoặc đổi thì phải đủ en+vi qua đúng pipeline
(copy json hoặc Localizable.strings) và chạy `python3 -I scripts/gen-copy.py`.

## Ràng buộc (bản tóm tắt từ AGENTS.md, binding)

- 4 tầng một chiều; file mới (nếu cần) vào đúng tầng, không file mới ở `Sources/` root; `xcodegen generate` nếu có file mới; không sửa tay `Vibeduck.xcodeproj`/`Info.plist`.
- Localization đủ en+vi cả hai pipeline; `gen-copy.py --check` xanh.
- Test: `bash scripts/test.sh` all green (cache đã bị dọn nên lần đầu chạy cold, chậm — cứ để chạy hết). Không làm yếu test cũ. Test mới: một file mỗi đơn vị.
- Clean-room: không tên đối thủ, không `__viaduct*`, không `~/.viaduct`.
- Commit local, conventional, không push, không PR. Báo cáo ở `plans/reports/fix-f01-f02-executor-20261201.md` kèm Status block (Status/Summary/Concerns) + FINDINGS/TESTS/OBJECTIONS, và kết thúc message bằng đúng Status block đó.

## Validation của PM sau khi executor xong

- QC GLM re-check: diff mới (F-01/F-02) **cộng thêm** 2 commit fix của PM `654a18a` + `ec83cb9` (đây là mục F-03 trong plan tồn đọng).
- PM chạy lại `bash scripts/test.sh` full, push main.

## Rollback

Mỗi fix một commit riêng → revert từng cái. Không đụng phần release/version.
