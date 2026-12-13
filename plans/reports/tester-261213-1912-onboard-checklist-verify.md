# Tester verify: checklist lần đầu dùng (wave 3)

- **Ngày:** 2026-12-13
- **Vai trò:** Tester (read-only với code, không push, không đụng dữ liệu người dùng thật)
- **Commits được verify:** `55f341b1` (feat main: checklist), `666cc8b6` (report developer), `71fbb2f6` (PM fix docs)
- **Spec:** [designer-261213-1858-onboard-checklist-brief.md](designer-261213-1858-onboard-checklist-brief.md) · **Audit:** [designer-261213-1911-onboard-checklist-audit.md](designer-261213-1911-onboard-checklist-audit.md) · **Dev report:** [developer-261213-1902-onboard-checklist.md](developer-261213-1902-onboard-checklist.md)
- **Điều kiện verify:** mọi lệnh dưới đây do tôi tự chạy lại trên working tree tại `71fbb2f6`, không dựa vào số liệu trong report của role khác.

---

## Kết luận từng tiêu chí

| # | Tiêu chí | Verdict | Bằng chứng (lệnh + output) |
|---|---|---|---|
| 1 | Branch điều kiện + giữ nguyên list | **PASS** | `grep -n "history.records.isEmpty\|firstRunChecklist" Sources/UserModeView.swift` → `:1006-1007` điều kiện `history.records.isEmpty && vm.nativeExtensions.isEmpty` nguyên vẹn, nhánh else vẫn `summary`/`searchRow`/`row`; diff `git show 55f341b1 -- Sources/UserModeView.swift` chỉ thêm state/views mới + xoá `emptyState` cũ, không đụng rendering list/row (diff hàm `row` chỉ là ngữ cảnh, 0 dòng sửa) |
| 2 | Mapping trạng thái 3 mục + StepBadge | **PASS** | `UserModeView.swift:979` `@ObservedObject private var setup = SetupFlow.shared`; `:1397-1414` mục 1 `done: setup.isComplete, open: !setup.isComplete`, nút `main.onboard.step1.action` chỉ hiện khi `actionKey != nil` và gọi `SetupFlow.shared.start()`; mục 2 `done: false, open: setup.isComplete`; mục 3 `done: false, open: false`; `Components.swift:334-347` done → checkmark `accentGreen`, open → vòng `primary` + fill `primary.opacity(0.12)`, còn lại `hairlineStrong`/`mute` |
| 3 | Footer link tour | **PASS** | `UserModeView.swift:1471-1486`: `Button { IntroWindow.show() }`, icon `book.pages` `captionStrong` + `.accessibilityHidden(true)`, `CopyText("main.onboard.tour_link")` `captionStrong`, `.foregroundStyle(Theme.Colors.primaryText)`, `.frame(minHeight: 28, alignment: .leading)` |
| 4 | StepBadge extract nguyên vẹn | **PASS** | `git show 55f341b1 -- Sources/Features/Setup/SetupView.swift`: 0 dòng `+`, 41 dòng xóa (doc comment + `private struct`); `Components.swift:324` body y hệt (28×28, `strokeBorder` 1.5, checkmark `accentGreen`, xmark `accentRedText`, fill `open ? primary.opacity(0.12) : accentRed.opacity(0.10)`, `.accessibilityHidden(true)`); call site `SetupView.swift:207` `StepBadge(number:number, done:done, open:open, failed:failed(step))` không đổi |
| 5 | 12 key copy, khớp brief từng ký tự | **PASS** | Script python đối chiếu trực tiếp JSON với bảng trong brief: 12 key `main.onboard.*` × 4 biến thể, 0 mismatch; chuỗi trích trong `step2.desc` khớp `main.drop.idle.title` ở cả 4 biến thể (`Choose or drop an extension` / `Chọn hoặc kéo thả extension` / `Drop the goods here` / `Thả hàng vào đây`); diff `copy-main.json` chỉ 48 dòng thêm, 0 xóa/sửa → không key cũ nào mất (`main.recent.empty` còn trong JSON, không còn call site — grep `Sources/` không tìm thấy, đúng ghi chú residual); `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (578 keys)` |
| 6 | Animation + a11y | **PASS** | `firstRunChecklist` `:1349-1368`: `Staggered` index 0 (header), 1–3 (rows qua `checklistRow`), 4 (footer); `.onAppear` có `guard !reduceMotion else { return }; withAnimation(.easeInOut(duration: 4.8)) { emptyFloat += 2 }` (2 nhịp rồi nghỉ); mọi `CopyText` trong checklist đều `.fixedSize(horizontal: false, vertical: true)`; nhóm text mỗi row `.accessibilityElement(children: .combine)` + label `"\\(title). \\(desc)"` + value `main.onboard.status.done`/`.todo`; nút mục 1 là `Button` NGOÀI nhóm combine (nằm ở `VStack` ngoài, không lồng); icon header/footer + `StepBadge` `.accessibilityHidden(true)`; title `.accessibilityAddTraits(.isHeader)` |
| 7 | Layout | **PASS** | `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)` + `ScrollView(.vertical, showsIndicators: false)` + `.scrollBounceBehavior(.basedOnSize)`; card: `.background(Theme.Colors.surfaceElevated)` + `.clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))` + `.overlay(...strokeBorder(Theme.Colors.hairline, lineWidth: 1))`; row `.padding(.horizontal, Theme.Space.md)` `.padding(.vertical, Theme.Space.md)`; nút pill `ChecklistPillButtonStyle` height 26, capsule `primary`, đặt dưới desc căn leading + `.padding(.top, Theme.Space.xxs)` |
| 8 | Test suite + block kiểm chứng docs | **FAIL (2 kỳ vọng của setup.md)** | Xem chi tiết bên dưới |
| 9 | Artifact sạch | **PASS** | `git show 55f341b1 71fbb2f6` không có "viaduct" (grep -in, exit 1); scan regex emoji trên mọi dòng thêm → 0 hit (ký tự `→` trong `step3.desc` là prose đúng bảng brief, không phải emoji); 3 commit message conventional, thể mệnh lệnh, không AI reference, không Co-Authored-By |

## Chi tiết FAIL tiêu chí 8

**`bash scripts/test.sh` → PASS.** Exit 0, cả 4 bước xanh: appcast writer ok; release dry run ok; re-sign refusal sweep ok; copy tables 578 keys; localization literals (108 literal `String(localized:)`, 433 literal `copy()` khớp 578 key); batch test picker ok. XCTest: `Executed 1066 tests, with 0 failures (0 unexpected)`, `** TEST SUCCEEDED **`. (App đang cài ở `/Applications/Agent Duck.app` — script tự truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` như quy ước; lệnh `defaults write com.smithwinter.vibeduck.testhost AppleLanguages -array en` của script chỉ ghi domain testhost, không đụng defaults của app thật.)

**Block kiểm chứng `docs/features/main.md` → PASS 6/6 mục**, kể cả `ls Sources/Features/Main | wc -l` = 15 (fix `71fbb2f6` đúng) và mục 6 mới (12 key `main.onboard.`, `firstRunChecklist :1349`, `StepBadge :324`).

**Block kiểm chứng `docs/features/setup.md` → lệch 2 kỳ vọng:**

- **Mục 8:** `grep -c "func test" Tests/ConvertReadinessTests.swift` kỳ vọng `# 11`, thực tế **12** (`git blame` dòng kỳ vọng ghi ở `000259ad` trước wave; `git log -S` cho thấy commit `9fee255a` 2026-12-12 thêm `testAnAppWithTwoAppexesIsBroken` mà không bump con số). Kỳ vọng cho `Tests/SetupFlowTests.swift` (12) vẫn khớp.
- **Mục 9:** lệnh xcodebuild hẹp đúng như doc (chạy lại nguyên vẹn, cached build) → `Executed 24 tests, with 0 failures` + `** TEST SUCCEEDED **`, nhưng doc kỳ vọng `"Executed 23 tests"` (23 = 12 + 11 cũ). Cả hai bộ đều xanh — chỉ số kỳ vọng trong doc sai.

Theo chính quy tắc của chính setup.md ("Nếu bất kỳ lệnh nào ở mục 1–9 cho kết quả khác mô tả, tài liệu này đã lệch và phải sửa trước khi dùng làm căn cứ"), hai dòng này phải sửa (`# 11` → `# 12`, `23 tests` → `24 tests`). **Lệch có từ trước wave 3** (file test không đụng trong `55f341b1`/`71fbb2f6`), không phải regression của wave — đề xuất PM fix nhỏ như cách đã làm với số đếm 14→15.

## Residual (không chấm FAIL, theo yêu cầu task)

1. **Chưa kiểm trực quan 4 tổ hợp vi/en × std/agent ở 800×600** với trạng thái cài mới. Không có cách kiểm an toàn trên máy này (history + extension nhân có dữ liệu thật; không được xóa để tạo state trống). Bù lại: đã đối chiếu toàn bộ cấu trúc layout với spec bằng đọc code (token, padding, radius, `fixedSize`, ScrollView + bounce behavior), và gate `test.sh` xanh. Cần bước nghiệm thu mắt trên môi trường sạch.
2. **`main.recent.empty` không còn call site** (grep `Sources/` xác nhận) nhưng vẫn giữ trong `copy.json` theo ràng buộc "không key cũ bị mất" — cleanup candidate cho wave localization sau.

## Bất thường ghi nhận thêm

- Dev report ghi "7/7 mục" cho block kiểm chứng setup.md nhưng doc có 9 mục — mục 8 (số case test) và mục 9 (chạy 2 bộ) không được nhắc trong report; đúng là 2 mục đó lệch. Đề xuất QC lưu ý khi chấm tính cẩn trọng của Developer (không chặn code).

---

**Verdict tổng: DONE_WITH_CONCERNS** — 8/9 tiêu chí PASS. Tiêu chí 8 FAIL ở hai kỳ vọng số học của `docs/features/setup.md` (lệch có từ trước wave, do doc không theo commit `9fee255a`); đề nghị PM bump `# 11` → `# 12` và `23 tests` → `24 tests` trong mục kiểm chứng của setup.md trước khi publish. Không có bất thường về code, copy, a11y, layout hay artifact.

Status: DONE_WITH_CONCERNS
Summary: 8/9 tiêu chí PASS bằng lệnh tự chạy lại; code, copy, a11y, layout và artifact đều sạch, full suite 1066 test xanh. Tiêu chí 8 FAIL duy nhất ở hai kỳ vọng số học cũ trong docs/features/setup.md (số case ConvertReadinessTests 11→12 thật, số test mục 9 23→24 thật) — lệch có từ trước wave 3, cần PM sửa doc nhỏ.
Concerns/Blockers: hai dòng kỳ vọng trong setup.md mục 8–9 phải sửa trước khi publish; kiểm trực quan 800×600 ở state cài mới chưa thực hiện được an toàn (residual Visual QA).
