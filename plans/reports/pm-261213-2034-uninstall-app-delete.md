# PM record — Wave 5: uninstall-app-delete ("xoá extension trong app nhưng .app không biến mất")

Ngày: 2026-12-13 · PM: controller session (GLM 5.3) · Base `a4f2f406` → HEAD `d9478efd`
Trạng thái: **HOÀN TẤT, QC SHIP** — toàn bộ local, chưa push.

## 1. Scope chốt từ yêu cầu người dùng

Người dùng báo bug: xoá extension TRONG app nhưng `.app` đã convert không biến mất khỏi
thư mục Applications. Yêu cầu bổ sung giữa wave: **giữ phần undo nếu đổi ý**.

## 2. Chẩn đoán (PM scout trực tiếp, chứng minh bằng đọc code)

1. `ConversionHistory.removeImmediately` xoá `.app` bằng
   `try? FileManager.default.removeItem` — xoá vĩnh viễn và **nuốt mọi lỗi** (đường dẫn
   nil/stale, mất quyền, file bận): `.app` ở lại đĩa im lặng trong khi record đã rời
   danh sách từ lúc bấm gỡ. Không một dòng log nào được ghi.
2. `installedPath` nil rời hàm im lặng.
3. Không test nào từng chạy nhánh xoá file: `RemovalUndoTests.add()` tạo record với
   `installedPath: nil`.
4. Bản 3.0.14-beta đang cài ở `/Applications` chứa đúng code-path này (có từ commit
   `d1b1f9ac`, trước beta) — bug người dùng thấy nằm ngay trong bản build cũ; mọi fix
   cần build lại app mới thấy được.

## 3. PM rulings đã chốt

1. Đưa `.app` vào **Trash** qua `ExtensionUpdater.trash` (`trashItem`) — tiền lệ trong
   cùng codebase cho archived source: `.app` rời install folder ngay lập tức, đúng ngữ
   nghĩa Finder, lỗi thì throw thay vì nuốt, và người dùng có kênh hoàn tác cấp OS.
   Các chuỗi copy hiện tại không hứa "xoá vĩnh viễn" nên không mâu thuẫn (QC R1 xác nhận).
2. Thay nuốt lỗi bằng do/catch + `logStorageError`; nil-path được log.
3. Giữ nguyên mọi hành vi: record rời list ngay, undo window 15s, supersede,
   `removeByStoreId`, `discardArchivedSource`, toàn bộ wave 4. Không đụng UI/copy
   (585 key không đổi) — Designer bỏ qua theo lệ vì diff không chạm giao diện (QC R2 xác nhận).
4. KHÔNG fix `ExtensionRecovery.run` re-add `.app` mồ côi trong wave này — ghi nhận risk
   (QC R4 xác nhận deferral hợp lý).
5. Ghi chú C11: uninstall không thuộc danh sách C11 (transform/packaging/ký/install/
   register — đầu ra convert); batch-test không exercise uninstall; bằng chứng đúng là
   unit test thao tác file thật trong temp folder (QC R3 xác nhận).

## 4. Luồng review và verdict

| Vai | Kết quả | Report |
|---|---|---|
| Developer (deepseek, thinking high) | Implement đủ ruling + 4 test mới + tự bắt thêm `migration.md:398` cùng claim cũ; 1077 test xanh | `developer-261213-2010-uninstall-app-delete.md` |
| PM | Tự viết test nhỏ theo yêu cầu undo của người dùng (không delegate mới theo lệ): `testUndoKeepsTheInstalledAppOnDisk` — bấm gỡ → Hoàn tác trong 15s → record về đúng index, `.app` còn nguyên trên đĩa, Trash rỗng. Narrow 20/20 xanh, commit `d9478efd` | — |
| Tester (zai-glm-5-3-flash) | **7/7 AC PASS** tự chạy lại: full suite 1078/0/exit 0, gen-copy 585, docs blocks khớp, không trailer AI | `tester-261213-2020-uninstall-app-delete-verify.md` |
| QC (mistral-large-4-0) | **SHIP** — 7/8 trục săn bug an toàn; 1 FINDING mức thấp: refresh tay trong cửa sổ undo 15s có thể để `ExtensionRecovery.run` adopt `.app` thành record mới rồi commit để record đó báo "removed" (không crash) — gộp chung R4 cho wave sau. R1-R4 xác nhận. | `qc-261213-2028-uninstall-app-delete.md` |

## 5. Hành vi sau wave 5 (tóm tắt cho người dùng)

Bấm gỡ trong app: record rời danh sách ngay, panel "Hoàn tác" 15 giây hiện lên.
- **Đổi ý trong 15s** → bấm Hoàn tác: record trở lại đúng chỗ, `.app` không bị đụng tới.
- **Hết 15s** → `.app` chuyển vào **Trash của macOS** (biến mất khỏi Applications,
 Finder "Put Back" lấy lại được nếu đổi ý muộn), bản lưu nguồn cũng vào Trash, record
và icon bị gỡ. Nếu việc chuyển vào Trash fail (đường dẫn stale, volume không hỗ trợ
Trash), giờ có **log** thay vì im lặng.
- Luồng gỡ từ trang store (`removeByStoreId`) tự hưởng cùng fix.

## 6. Kiểm chứng

- PM gate: `bash scripts/test.sh` trên HEAD `d9478efd` — xem mục 8.
- Tester chạy full suite ở đúng HEAD này: **1078 test, 0 failure, exit 0** (1073 cũ +
4 Developer + 1 PM), các bước hậu kiểm all green; `gen-copy.py --check` 585 key.
- QC re-confirm độc lập hai report trước bằng lệnh riêng.

## 7. Residual (không chặn ship)

1. Race mức thấp QC chỉ ra: refresh tay trong cửa sổ undo có thể adopt `.app` thành
   record mới — fix chung với R4 (orphan re-add) ở wave sau.
2. GUI chưa kiểm bằng mắt (luồng gỡ + undo + Trash) — cần bản cài mới, không đụng dữ
   liệu thật trên máy này; gộp chung visual QA residual của các wave trước.
3. Orphan keys `main.recent.empty` + `settings.extensions.row.missing_app` — cleanup wave sau.
4. Bản beta 3.0.14-beta tại `/Applications` vẫn chạy code cũ cho tới khi rebuild.

## 8. Ghi chú vận hành

Lần chạy gate PM đầu bị orphaned do App Server restart giữa chừng (output mất, không
đọc được kết quả); kiểm tra `ps` xác nhận không còn process nào chạy rồi chạy lại toàn
bộ — kết quả lần chạy lại được ghi tại commit records của wave này.

## 9. Câu hỏi còn mở cho người dùng

1. Push ~19 commit local (5 wave) lên origin?
2. Build thay app tại `/Applications` — bản 3.0.14-beta cũ hơn cả 5 wave và chứa đúng
   bug đã báo; muốn publish thì bump version + pipeline pre-publish đa agent trên diff
   từ tag trước.
3. Wave sau nên xử lý gộp: orphan re-add của `ExtensionRecovery.run` + race cửa sổ undo
   (QC finding mục 2) + 2 orphan key copy.
