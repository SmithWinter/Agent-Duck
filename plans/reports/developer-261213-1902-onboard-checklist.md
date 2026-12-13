# Developer report: checklist lần đầu dùng trong panel RecentConversions (wave 3)

- **Ngày:** 2026-12-13
- **Vai trò:** Developer (được sửa code, không push)
- **Spec:** [designer-261213-1858-onboard-checklist-brief.md](designer-261213-1858-onboard-checklist-brief.md) (PM đã duyệt)
- **Commit local:** `55f341b1` — `feat(main): add a first-run checklist to the empty panel`

## Đã làm, theo spec

1. **`Sources/UserModeView.swift`** — `emptyState` (cũ: icon + một dòng
   `main.recent.empty`, căn giữa) được thay bằng `firstRunChecklist`. Nhánh hiển thị
   giữ nguyên điều kiện sẵn có `history.records.isEmpty && vm.nativeExtensions.isEmpty`.
   Cấu trúc đúng cây của spec: `ScrollView(.vertical, showsIndicators: false)` +
   `.scrollBounceBehavior(.basedOnSize)` + `.frame(maxWidth: .infinity, maxHeight:
   .infinity, alignment: .topLeading)`, bên trong là header (`shippingbox` 20 pt trong
   khung 24×24, title `bodyStrong` + subtitle `caption`), card ba mục
   (`Theme.Colors.surfaceElevated`, `Radius.lg`, viền `hairline` 1 pt, mỗi mục
   `padding` 12 pt và hai hairline 1 pt ngăn cách), rồi link footer mở tour. Mọi
   `CopyText` đều `.fixedSize(horizontal: false, vertical: true)`.
2. **Trạng thái ba mục đúng bảng mapping.** Mục 1: `done = setup.isComplete`,
   `open = !setup.isComplete`, nút `main.onboard.step1.action` chỉ hiện khi chưa xong
   và gọi `SetupFlow.shared.start()`; `setup` được quan sát qua
   `@ObservedObject private var setup = SetupFlow.shared`. Mục 2: `done = false`,
   `open = setup.isComplete`. Mục 3: `done = false`, `open = false`.
3. **Footer link** `main.onboard.tour_link` gọi `IntroWindow.show()`,
   `.buttonStyle(.plain)`, `minHeight: 28`, màu `Theme.Colors.primaryText`.
4. **Copy.** 12 key `main.onboard.*` thêm vào `Resources/Localization/copy/copy-main.json`
   đúng từng ký tự theo bảng spec, đủ 4 biến thể. Chuỗi trích thẻ thả khớp
   `copy.json` ở cả 4 biến thể (`Chọn hoặc kéo thả extension` / `Thả hàng vào đây` /
   `Choose or drop an extension` / `Drop the goods here`). Bốn bảng `.strings` sinh lại
   bằng `python3 -I scripts/gen-copy.py`; tổng key 566 → 578.
5. **`StepBadge` extract.** Xoá `private struct StepBadge` khỏi
   `Sources/Features/Setup/SetupView.swift` (diff đúng 41 dòng xoá, không sửa gì khác;
   call site `:207` giữ nguyên), thêm `struct StepBadge` vào
   `Sources/Design/Components.swift:324` với body và doc comment y hệt bản cũ.
6. **Motion + a11y.** Header `Staggered(index: 0)`, ba mục `1..3`, footer `4`, mọi
   mục dùng chung `checklistShown` bật một lần trong `onAppear`; `Drift` hai nhịp giữ
   nguyên (`emptyFloat += 2` trong 4,8 giây, bỏ qua khi Reduce Motion). `Staggered`
   và `Drift` tự rút offset khi Reduce Motion. Mỗi mục là một element
   `.accessibilityElement(children: .combine)` với label `"<title>. <desc>"` và value
   `main.onboard.status.done` / `main.onboard.status.todo`; nút mục 1 nằm ngoài nhóm
   đó nên là element độc lập; icon header, icon footer và badge đều
   `.accessibilityHidden(true)`; title có `.accessibilityAddTraits(.isHeader)`.
7. **Docs.** `docs/features/main.md` thêm mục 11 mô tả checklist (kèm key và vị trí
   code) và mục kiểm chứng 6; `docs/features/setup.md` trỏ `StepBadge` sang
   `Components.swift:324`.

## Chỗ lệch spec và lý do

1. **Vị trí view mới:** đặt private trong `Sources/UserModeView.swift`
   (`firstRunChecklist`, `checklistHeader`, `checklistCard`, `checklistRow`,
   `checklistTourLink`), không đặt trong `MainCards.swift`. Lý do: `RecentConversions`
   vốn nằm ở đây, nên giữ cả panel trong một file là ít file đụng tới nhất; spec cho
   phép chọn một trong hai.
2. **Nút mục 1 căn theo lề của cột chữ, không theo lề ngoài của row.** Nút nằm trong
   cột text, ngay dưới description, `padding(.top, Theme.Space.xxs)` — đúng ý "dưới
   description, căn leading" và giữ nút ngoài accessibility element đã gộp.
3. **Thêm `private struct ChecklistPillButtonStyle`** trong `UserModeView.swift` thay
   vì dùng `PillButtonStyle` của `SetupView` (private, và spec chỉ cho phép extract
   `StepBadge`). Số đo trùng bản filled: font `button()`, `onPrimary`, padding ngang
   12 pt, cao 26 pt, capsule `primary`, opacity 0.8 khi nhấn. Khác một điểm: không có
   nhánh làm mờ khi disabled, vì nút này không bao giờ bị disable.
4. **`main.recent.empty` giờ không còn call site** nhưng vẫn để nguyên trong
   `copy.json` theo yêu cầu "không key cũ bị mất".
5. **Docs:** hai file `main.md` và `setup.md` đã lệch số dòng từ trước wave này (ví dụ
   `StepBadge :639` khi thật là `:664`, `gen-copy --check` ghi 562 key khi thật là 566).
   Tôi cập nhật mọi con số mà chính hai file đó kiểm chứng bằng lệnh, gồm cả những chỗ
   dịch do thay đổi lần này (`UserModeView` +9 dòng trước `RecentConversions`,
   `SetupView` −41 dòng), thêm dòng còn thiếu cho `WorkspaceGrid.swift` và sửa
   `AgentStamp` sang `Components.swift:150` vì nó không còn nằm trong `AgentChrome`.
   Toàn bộ block kiểm chứng của hai file giờ chạy ra đúng giá trị ghi trong comment.

## Kết quả kiểm chứng

| Lệnh | Kết quả |
|---|---|
| `python3 -I scripts/gen-copy.py` | ok, 4 bảng, mỗi bảng 578 key |
| `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (578 keys)` |
| `bash scripts/test.sh` | exit 0, `** TEST SUCCEEDED **`; **1066 test, 0 failure**; 4 bước sau xanh: appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals (433 literal `copy()` khớp 578 key), batch test picker |
| Block kiểm chứng `docs/features/main.md` | 6/6 mục ra đúng giá trị comment (15 file, :28/:33/:52, :827/:893/:950, :32, :398, :10 + 6, :208 + 6, 12 key + :1349 + :324, key loop 1 mỗi key) |
| Block kiểm chứng `docs/features/setup.md` | 7/7 mục khớp (`:13,:113,:123,:135,:153,:205,:265,:273`, `:638/:684/:696`, `:126` + `:37`, `:352/:452/:462` + `:712`, 578 key, `:84/:99/:15`, `:69/:73/:76/:90`) |

## Chưa làm được

- **Chưa kiểm trực quan 4 tổ hợp vi/en × std/agent ở 800×600.** Checklist chỉ hiện khi
  lịch sử và danh sách extension nhân đều rỗng, tức cần một bản cài mới; máy này đã có
  record thật nên không dựng được trạng thái đó mà không xoá dữ liệu người dùng. Phần
  bố cục vì vậy mới được xác nhận bằng đọc code theo token của spec, chưa bằng mắt.
- **Chưa chạy batch-test:** thay đổi này chỉ đụng giao diện cửa sổ chính, không chạm
  transform/packaging/ký/install nên ràng buộc C11 không áp dụng.

## Câu hỏi còn mở

- Có nên xoá `main.recent.empty` khỏi `copy.json` khi không còn call site, hay giữ lại
  để dùng cho chỗ khác về sau? Hiện giữ nguyên.
- `docs/features/user-guide` không nhắc vùng trống của panel phải nên không phải sửa;
  nếu muốn ảnh hướng dẫn cho người dùng mới thì cần một wave riêng.
