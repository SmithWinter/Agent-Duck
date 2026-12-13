# PM — wave 3 "onboard checklist": lần đầu với Agent Duck trong cửa sổ chính (19:23)

## Kết quả

User hỏi (18:58): "App chưa có checklist onboard cụ thể cho người dùng?" — chẩn
đoán: app CÓ checklist tool-readiness cho fresh install (SetupView, 4 bước,
badge tự tick) nhưng KHÔNG có checklist hành trình trong cửa sổ chính; vùng
trống của panel "Extension gần đây" chỉ có 1 icon + 1 caption. Wave 3 lấp bằng
checklist "Lần đầu với Agent Duck" hiện đúng khi chưa có extension nào.

Bốn commit local, chưa push:

- `55f341b1` feat(main): add a first-run checklist to the empty panel — 10 file:
  checklist trong `UserModeView` (+172 dòng, thay `emptyState`), `StepBadge`
  extract sang `Components.swift` (+43, body nguyên vẹn; SetupView chỉ còn diff
  xóa -41), 12 key `main.onboard.*` trong `copy-main.json`, 4 bảng .strings
  (566 → 578 key), docs `main.md` + `setup.md`.
- `666cc8b6` docs(reports): report developer.
- `71fbb2f6` docs(main): đếm 15 file — PM fix nhỏ từ Designer audit.
- `b7565cc5` docs(setup): cập nhật số test readiness 11→12 / 23→24 — PM fix
  theo FAIL C8 của Tester (lệch gốc từ commit `9fee255a` hôm qua, không phải
  regression của wave); PM tự kiểm chứng bằng đúng lệnh trong docs: grep = 12,
  narrow run "Executed 24 tests, with 0 failures" + TEST SUCCEEDED.

Nội dung checklist: header (icon shippingbox Drift + title + subtitle), card
3 mục với badge (mục 1 "Thiết lập công cụ" done = `SetupFlow.isComplete`, chưa
xong có nút "Hoàn tất thiết lập…" gọi `SetupFlow.shared.start()`; mục 2 "Thêm
extension đầu tiên" trỏ 2 nguồn input đúng tên thẻ thả 4 biến thể mode; mục 3
"Bật trong Safari"), footer link "Mở hướng dẫn sử dụng…" mở lại tour wave 2.
Thuần dẫn xuất từ state sẵn có — không UserDefaults mới. Nữ lộ khi có record:
panel về list thật, phần "bật Safari" do health pill lo (không làm UI mới).

## Đợt làm việc theo 5 vai trò

| Vai | Model | Kết quả |
|---|---|---|
| Designer (brief) | gemini-4-hydrogen | Spec layout + 12 key 4 biến thể + a11y/motion + quyết định extract StepBadge. Report `designer-1858`. |
| Developer | deepseek-v4-1-flash-1017 | Commit `55f341b1` đúng spec, docs block kiểm chứng chạy lại khớp. Report `developer-1902` (commit `666cc8b6`). |
| Designer (audit) | gemini-4-hydrogen | **NO FIX NEEDED 7/7**; duy nhất ghi chú docs đếm file → PM fix `71fbb2f6`. Report `designer-1911`. |
| Tester | zai-glm-5-3-flash | **8/9 PASS** (so copy bằng script 0 mismatch); C8 FAIL do `setup.md` số cũ từ trước wave → PM fix `b7565cc5` + kiểm chứng lại. Report `tester-1912`. |
| QC | mistral-large-4-0 | Đối chiếu lại độc lập 7/7, 4 câu hỏi bug tiềm ẩn an toàn (setup không chồng, singleton tour, `start()` tự refresh, re-render nhẹ không vòng lặp); verdict **SHIP** không điều kiện. Report `qc-1919`. |
| PM | controller | Soi diff từng wave-step, 2 fix docs nhỏ, chạy full suite lần cuối. |

## Kiểm chứng

- Developer + Tester chạy `scripts/test.sh` độc lập trên code state `55f341b1`:
  1066 test / 0 failure, 4 bước all green, gen-copy --check 578 key.
- PM chạy lại full suite trên state cuối (`b7565cc5`, chỉ thêm docs sau lần
  Tester): exit 0, **1066 test / 0 failures**, "TEST SUCCEEDED", 4 bước all
  green, copy tables 578 key.
- Docs: block kiểm chứng `main.md` 6/6 pass; `setup.md` mọi mục khớp sau
  `b7565cc5` (grep 12, Executed 24 tests).

## Rủi ro còn lại (QC, không chặn ship)

1. **Visual QA state cài mới**: chưa ai kiểm bằng mắt checklist ở 800×600 ở 4
   tổ hợp vi/en × std/agent — checklist chỉ hiện khi history lẫn native đều
   rỗng, máy này có dữ liệu thật (không xóa dữ liệu người dùng để kiểm). Trước
   publish: chạy một bản app ở môi trường sạch (defaults trống) và lướt mắt.
2. **Key mồ côi `main.recent.empty`**: không còn call site, giữ theo constraint
   "không đụng key cũ"; cleanup candidate cho wave sau (xoá kèm parity check).
3. **Re-render nhẹ** từ `@ObservedObject SetupFlow.shared` trong panel: không
   vòng lặp, không lag đo được; để nguyên.

## Câu hỏi còn ngỏ (không tự làm)

1. Push 11 commit local (3 wave) lên origin — chờ user.
2. Build/thay bản `/Applications` (đang 3.0.14-beta build trước cả 3 wave) +
   bump version khi publish. Nếu publish: chạy pipeline pre-publish đa agent đủ
   trên diff từ tag trước (Developer deep-review → Designer UI audit → Tester →
   QC → PM ship); các wave này không đụng đầu ra convert nên C11 batch-test
   không bắt buộc, nhưng pipeline pre-publish thì bắt buộc.
