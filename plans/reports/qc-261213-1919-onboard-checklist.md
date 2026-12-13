# QC Audit: Onboarding Checklist Wave 3 (READ-ONLY)

- **Ngày:** 2026-12-13, 19:20 (Asia/Saigon)
- **Vai trò:** QC — `mistral-large-4-0`, read-only tuyệt đối với code, không push
- **Commits audit:** `55f341b1` (feat), `666cc8b6` (reports), `71fbb2f6` (PM docs fix), `b7565cc5` (PM docs fix)
- **Đầu vào đã đọc:** 4 commit đầy đủ, 4 report của Designer/Developer/Tester, và toàn bộ file nguồn liên quan. Mọi khẳng định dưới đây được kiểm chứng lại bằng lệnh của riêng tôi, không chỉ đọc lại report trước.

---

## A. Đối chiếu độc lập 7 mục Designer audit — CONFIRM

| # | Mục | QC verdict | Bằng chứng của QC |
|---|---|---|---|
| 1 | Layout & token | CONFIRM | Đọc `Sources/UserModeView.swift:1349-1486`: đúng cây ScrollView + topLeading, card `surfaceElevated`/`Radius.lg`/hairline, header icon 20pt trong khung 24×24, mọi `CopyText` có `.fixedSize(horizontal: false, vertical: true)` |
| 2 | Mapping trạng thái | CONFIRM | `:979` `@ObservedObject private var setup = SetupFlow.shared`; `:1397-1414` đúng 3 trạng thái; nút mục 1 chỉ khi `!setup.isComplete` và gọi `SetupFlow.shared.start()` |
| 3 | Motion & a11y | CONFIRM | `Staggered` index 0–4 chung `checklistShown` bật một lần ở `onAppear`; `Drift` 2 nhịp có `guard !reduceMotion`; `Staggered` (`IntroView.swift:384-399`) tự rút offset khi reduceMotion; cụm text mỗi row `.accessibilityElement(children: .combine)` + label + value, nút mục 1 nằm NGOÀI cụm combine; badge/icon `.accessibilityHidden(true)`; title `.isHeader` |
| 4 | Extract StepBadge | CONFIRM | `git show 55f341b1 -- SetupView.swift`: 41 dòng xóa, 0 dòng sửa; body y hệt tại `Components.swift:324`; call site `SetupView.swift:207` nguyên văn (`grep` xác nhận) |
| 5 | Copy 12 key | CONFIRM | Xem mục E bên dưới |
| 6 | Docs mở rộng | CONFIRM | Xem mục D; toàn bộ block kiểm chứng của `main.md` chạy đúng giá trị comment (xem bên dưới) |
| 7 | Residual risks | CONFIRM | Xem mục F và ruling mục C |

## B. Bug tiềm ẩn riêng — điều tra và ruling

1. **`@ObservedObject setup = SetupFlow.shared` gây re-render ngoài ý muốn?** — Rủi ro THẤP, chấp nhận. `SetupFlow` có nhiều `@Published` (readiness, xcode, account, blockedBrowsers, v.v.), nên `RecentConversions.body` tính lại mỗi khi các giá trị này đổi (chủ yếu lúc `refresh()` chạy: start/select/next, và khi app active lại). Số lần đổi mỗi lần refresh là hữu hạn, body nhẹ và SwiftUI tự diff nên không vẽ lại list; không có vòng lặp vô hạn. `isComplete` không phải `@Published` nhưng luôn được đọc lại khi một `@Published` bất kỳ đổi (đặc biệt `isActive` đổi trong `finish()`), nên badge luôn đồng bộ trong thực tế. Không cần sửa.
2. **Gỡ Xcode sau khi setup xong, mở lại flow có tự refresh không?** — CÓ. `SetupFlow.start()` (`SetupFlow.swift:123-131`) reset step về đầu và gọi `refresh()` → `refreshNow()` đo lại readiness/toolchain off-main-actor. Lưu ý thiết kế: badge của checklist đọc `isComplete` (UserDefaults `doneKey`), nên vẫn giữ "đã xong" sau khi gỡ Xcode — trạng thái "công cụ đang khỏe" sống ở `MainStatusBar`, không phải checklist. Đây là ngữ nghĩa hợp lý, không phải bug.
3. **Checklist hiển thị giữa chừng setup đang chạy (`isActive`) có chồng nội dung không?** — KHÔNG. `RootView` (`App.swift:684-688`) thay toàn bộ `UserModeView` bằng `SetupView` khi `setup.isActive`, nên `RecentConversions` (và checklist) không nằm trên màn hình lúc setup chạy. Khi setup xong, quay lại main window; nếu history vẫn rỗng, mục 1 đã thành done qua `isComplete`.
4. **Nút footer `IntroWindow.show()` khi tour đang mở?** — AN TOÀN. `IntroWindow.show()` (`IntroView.swift:476-480`) dùng singleton `shared`, `showWindow` chỉ order front cửa sổ đã có — không tạo cửa sổ trùng, không stack.

## C. Ruling: key `main.recent.empty`

- Grep xác nhận: không còn call site nào trong `Sources/`, không docs nào nhắc tới (`grep -rn "main.recent.empty" Sources/ docs/` chỉ trúng `Resources/Localization/`).
- Key vẫn còn trong `copy.json` + 4 bảng `.strings` (parity 578 key còn nguyên vẹn).
- **Ruling: GIỮ NGUYÊN trong wave này**, ghi nhận là cleanup candidate cho một wave localization riêng. Lý do: xoá key sẽ đụng 5 file bảng copy + parity test cho zero lợi ích người dùng; rủi ro parity/rollback không đáng. Đồng ý với Designer và Tester.

## D. Docs fix của PM (`71fbb2f6`, `b7565cc5`)

- `71fbb2f6`: `ls Sources/Features/Main | wc -l` = **15** thật; cả dòng comment và kỳ vọng trong `main.md` đều đã thành 15 (ghi chú nhỏ của Designer audit mục 6 đã được PM dọn sạch). Các con số dòng khác trong block kiểm chứng main.md đều khớp với grep của tôi (`:28`, `:33`, `:52`, `:827/:893/:950`, `:32`, `:398`, `:208`, `:10` + 6 case, `main.phases.` count = 6, `main.onboard.` count = 12).
- `b7565cc5`: `grep -c "func test" Tests/ConvertReadinessTests.swift` = **12**, `Tests/SetupFlowTests.swift` = **12** — khớp text doc đã sửa (12/12, "Executed 24 tests"). Lệch gốc đúng là từ `9fee255a` (thêm test hai-appex mà không bump doc), không phải do wave 3.
- Không có docs nào khác bị ảnh hưởng: `grep -rn "main.recent.empty\|emptyState" docs/` không có hit.
- **Verdict: hai commit docs đúng sự thật sau fix.**

## E. Copy & parity

- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (578 keys)` (tôi tự chạy, exit 0).
- 12 key `main.onboard.*`, mỗi key đủ đúng 4 biến thể `standard/agent × en/vi` (assert bằng script của tôi).
- Chuỗi trích thẻ thả trong `main.onboard.step2.desc` khớp đúng `main.drop.idle.title` ở cả 4 biến thể (`Choose or drop an extension` / `Chọn hoặc kéo thả extension` / `Drop the goods here` / `Thả hàng vào đây`) — assert trực tiếp bằng python.
- Giọng agent nhất quán với từ vựng hệ thống hiện có (crate/gear/raid/deliver). Không emoji trong các dòng thêm (scan regex: 0 hit; ký tự `→` trong step3.desc là prose đúng brief). Không từ "viaduct" trong toàn bộ diff wave (grep -i exit 1).

## F. Residual & kiểm chứng lại

- **Visual QA 800×600 state cài mới:** vẫn chưa ai kiểm bằng mắt (máy có dữ liệu thật, không được xoá). Rủi ro đánh giá THẤP: cột text 264 pt đã tính chặt, toàn bộ text có `fixedSize`, nút đặt dưới desc, cả khối trong ScrollView nên không thể cắt nội dung. Ghi nhận là **Residual Visual QA** cần một lần nghiệm thu mắt trên môi trường sạch (4 tổ hợp vi/en × std/agent × 2 trạng thái `isComplete`), không chặn ship.
- **Test:** tôi tự chạy lại narrow `xcodebuild test -only-testing:VibeduckTests/LocalizationParityTests` → `** TEST SUCCEEDED **`. Full suite 1066/0 là số liệu của Tester (đã đọc trong report, nhất quán với các kiểm chứng hẹp của tôi). Ràng buộc C11 không áp dụng: diff chỉ đụng UI cửa sổ chính, không chạm transform/packaging/ký/install.
- **Ghi nhận nhỏ về báo cáo Developer** (Tester đã nêu): dev report ghi "7/7 mục" cho block setup.md nhưng doc có 9 mục — đúng là 2 mục lệch (8, 9) không được nhắc. Không ảnh hưởng code; đã được PM fix ở `b7565cc5`.

---

## VERDICT: **SHIP**

Wave 3 đạt đủ 7/7 mục brief, docs trung thực sau hai commit fix của PM, copy/parity xanh 578 key, không có bug tiềm ẩn nào trong các mục điều tra ở B, artifact sạch (không emoji, không tên đối thủ, commit message conventional). Không kèm điều kiện.

**Remaining risks (ghi nhận, không chặn):**
1. Chưa kiểm trực quan 800×600 ở state cài mới — cần một lần Visual QA trên môi trường sạch trước hoặc ngay sau publish; nếu phát hiện lệch bố cục, xử lý bằng wave nhỏ.
2. Key `main.recent.empty` mồ côi — cleanup candidate cho wave localization riêng sau này.
3. `@ObservedObject` trên `SetupFlow.shared` gây re-render thừa (nhẹ) của `RecentConversions` mỗi lần flow refresh — không đáng để đổi trong wave này.

Status: DONE
Summary: QC audit độc lập wave 3: 7/7 mục brief CONFIRM bằng lệnh riêng, các câu hỏi bug tiềm ẩn ở mục B đều có đáp án an toàn (không stack, show() idempotent, refresh tự chạy), docs fix của PM đúng sự thật (15 file, 12/12 test, parity 578 key), verdict SHIP không điều kiện.
Concerns/Blockers: chỉ còn residual Visual QA 800×600 trên state cài mới chưa kiểm bằng mắt (không chặn ship), và key `main.recent.empty` mồ côi được giữ lại làm cleanup candidate.
