# Designer Audit: Main Window Onboarding Checklist (Wave 3)

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only audit)
- **Commit được audit:** `55f341b1` (`feat(main): add a first-run checklist to the empty panel`)
- **Brief gốc:** [designer-261213-1858-onboard-checklist-brief.md](designer-261213-1858-onboard-checklist-brief.md)
- **Report Developer:** [developer-261213-1902-onboard-checklist.md](developer-261213-1902-onboard-checklist.md)

---

## Tổng kết nhanh

**NO FIX NEEDED** — toàn bộ 7 mục đối chiếu đều đạt chuẩn theo brief gốc và token thiết kế của app.

| Hạng mục | Verdict | Ghi chú |
|---|---|---|
| 1. Layout & token | **ACCEPT** | Khớp 100% cấu trúc cây, alignment, font, màu, radius, spacing |
| 2. Mapping trạng thái | **ACCEPT** | Khớp điều kiện `setup.isComplete`, `@ObservedObject`, và 3 trạng thái `StepBadge` |
| 3. Animation & Accessibility | **ACCEPT** | Khớp `Staggered` 0–4, `Drift` 2 nhịp có guard `reduceMotion`, VoiceOver tách button độc lập |
| 4. Extract `StepBadge` | **ACCEPT** | Di chuyển nguyên vẹn sang `Components.swift:324`, call site `SetupView.swift:207` không đổi |
| 5. Copy 12 key & persona | **ACCEPT** | Khớp từng ký tự 4 biến thể, trích dẫn drop card khớp `copy.json`, parity check xanh (578 keys) |
| 6. Mở rộng ngoài brief (Docs) | **ACCEPT** | Sửa line number/count lệch sẵn trong `main.md` và `setup.md` giúp block kiểm chứng chạy đúng |
| 7. Residual risks | **ACCEPT** | Ghi nhận 2 residual để theo dõi, không chặn wave |

---

## Chi tiết ruling từng mục

### 1. Layout & Token — **ACCEPT**
- **Container & alignment:** `RecentConversions` (`Sources/UserModeView.swift:1003-1007`) giữ nguyên điều kiện `history.records.isEmpty && vm.nativeExtensions.isEmpty` và gọi `firstRunChecklist` (`:1349-1368`). `firstRunChecklist` bọc trong `ScrollView(.vertical, showsIndicators: false)` + `.scrollBounceBehavior(.basedOnSize)` + `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)`, bên trong là `VStack(alignment: .leading, spacing: Theme.Space.md)` với `.frame(maxWidth: .infinity, alignment: .leading)`.
- **Checklist Header** (`checklistHeader`, `Sources/UserModeView.swift:1370-1392`): `HStack(alignment: .top, spacing: Theme.Space.sm)`, icon `shippingbox` `.font(.system(size: 20))`, `.foregroundStyle(Theme.Colors.primary)`, `.symbolRenderingMode(.hierarchical)`, `.frame(width: 24, height: 24)`; `VStack(alignment: .leading, spacing: Theme.Space.xxs)` với title `Theme.Font.bodyStrong()` (`Theme.Colors.ink`) và subtitle `Theme.Font.caption()` (`Theme.Colors.mute`), cả hai có `.fixedSize(horizontal: false, vertical: true)`.
- **Inner Checklist Card** (`checklistCard`, `Sources/UserModeView.swift:1394-1425`): `VStack(spacing: 0)` ngăn bằng `Rectangle().fill(Theme.Colors.hairline).frame(height: 1)`, nền `Theme.Colors.surfaceElevated` (không lồng `.liquidGlass`), `.clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))`, `.overlay(...strokeBorder(Theme.Colors.hairline, lineWidth: 1))`.
- **Row & nút mục 1** (`checklistRow`, `:1431-1469` và `ChecklistPillButtonStyle`, `:1676-1688`): padding `Theme.Space.md` ngang/dọc; `HStack(alignment: .top, spacing: Theme.Space.md)` gồm `StepBadge` 28 pt và cột text `VStack(alignment: .leading, spacing: Theme.Space.xs)` có title `bodyStrong`, desc `caption`, đều `.fixedSize(horizontal: false, vertical: true)`. Nút mục 1 đặt dưới description với `.padding(.top, Theme.Space.xxs)`, căn `.leading` theo cột text, `ChecklistPillButtonStyle` tái lập chính xác thông số bản filled của `PillButtonStyle` (`Theme.Font.button()`, `onPrimary`, `padding(.horizontal, Theme.Space.md)`, `frame(height: 26)`, `.fixedSize()`, `Capsule().fill(Theme.Colors.primary)`, `.contentShape(Capsule())`, opacity `0.8` khi nhấn).
- **Footer Link** (`checklistTourLink`, `:1471-1486`): `Button { IntroWindow.show() }`, `HStack(spacing: Theme.Space.xs)` gồm `Image(systemName: "book.pages")` (`captionStrong`) + `CopyText("main.onboard.tour_link")` (`captionStrong`, `.fixedSize(horizontal: false, vertical: true)`), `.foregroundStyle(Theme.Colors.primaryText)`, `.buttonStyle(.plain)`, `.frame(minHeight: 28, alignment: .leading)`, `.contentShape(Rectangle())`.
- **Vị trí code:** Đặt các private view trong `Sources/UserModeView.swift` thay vì `MainCards.swift` nằm đúng trong hai phương án brief cho phép (`§4`), giữ diff gọn trong một file UI chính.

### 2. Mapping trạng thái — **ACCEPT**
- `RecentConversions` khai báo `@ObservedObject private var setup = SetupFlow.shared` (`Sources/UserModeView.swift:979`).
- **Mục 1 (`:1397-1404`):** `done: setup.isComplete`, `open: !setup.isComplete`, `actionKey: setup.isComplete ? nil : "main.onboard.step1.action"`, `action: { SetupFlow.shared.start() }`. Khi `done == true`, `StepBadge` vẽ viền + dấu tick `Theme.Colors.accentGreen` không nền (`open == false`), nút ẩn đi.
- **Mục 2 (`:1406-1409`):** `done: false`, `open: setup.isComplete`. Khi setup xong, badge chuyển sang vòng teal `Theme.Colors.primary` kèm nền `primary.opacity(0.12)`; khi chưa xong giữ vòng trung tính `hairlineStrong` + số `mute`.
- **Mục 3 (`:1411-1414`):** `done: false`, `open: false` (luôn ở trạng thái chờ trong empty state).

### 3. Animation & Accessibility — **ACCEPT**
- **Motion:**
  - `Staggered` dùng chung `checklistShown` bật một lần trong `firstRunChecklist.onAppear`: Header `index: 0` (`:1353`), Row 1–3 `index: 1..3` (`:1468`), Tour link `index: 4` (`:1356`). `Staggered` (`Sources/Features/Intro/IntroView.swift:384-399`) tự rút `offset(y: 0)` và dùng `Theme.Motion.fade` khi `reduceMotion == true`.
  - `Drift` trên icon `shippingbox`: `.modifier(Drift(phase: emptyFloat, amount: 2.5))` (`:1377`), trong `.onAppear` có `guard !reduceMotion else { return }; withAnimation(.easeInOut(duration: 4.8)) { emptyFloat += 2 }` (`:1365-1366`) — chạy 2 nhịp rồi nghỉ, không lặp vô hạn.
- **VoiceOver:**
  - Icon `shippingbox` (`:1378`), icon `book.pages` (`:1476`), và `StepBadge` (`Sources/Design/Components.swift:354`) đều đặt `.accessibilityHidden(true)`.
  - `main.onboard.title` có `.accessibilityAddTraits(.isHeader)` (`:1384`).
  - Trong `checklistRow` (`:1440-1462`), chỉ khối `VStack` chứa `titleKey` + `descKey` được `.accessibilityElement(children: .combine)` với `.accessibilityLabel(Text(verbatim: "\(title). \(desc)"))` và `.accessibilityValue(Text(verbatim: copy(statusKey, mode: mode)))` (`main.onboard.status.done` / `main.onboard.status.todo`). `Button` của mục 1 nằm ngoài nhóm combine này nên là accessibility element độc lập, không bị lồng.

### 4. Extract `StepBadge` — **ACCEPT**
- `struct StepBadge: View` trong `Sources/Design/Components.swift:324-360` khớp từng dòng với `private struct StepBadge` đã xoá khỏi `Sources/Features/Setup/SetupView.swift` (`28 × 28 pt`, `strokeBorder(..., lineWidth: 1.5)`, checkmark `accentGreen`, xmark `accentRedText`, number `Theme.Font.caption()`, `.background(Circle().fill(open ? fill : Color.clear))`, `.accessibilityHidden(true)`).
- Call site duy nhất ở `Sources/Features/Setup/SetupView.swift:207` (`StepBadge(number: number, done: done, open: open, failed: failed(step))`) giữ nguyên tuyệt đối, không thay đổi hành vi hay rendering của `SetupView`.

### 5. Copy 12 key & Agent Persona — **ACCEPT**
- Đủ 12 key `main.onboard.*` trong `Resources/Localization/copy/copy-main.json`, khớp từng ký tự bảng spec ở cả 4 biến thể (`standard.en`, `standard.vi`, `agent.en`, `agent.vi`).
- Chuỗi trích dẫn thẻ thả trong `main.onboard.step2.desc` khớp chính xác `main.drop.idle.title` trong `Resources/Localization/copy/copy.json:42-50`:
  - `standard.en`: `"Choose or drop an extension"`
  - `standard.vi`: `"Chọn hoặc kéo thả extension"`
  - `agent.en`: `"Drop the goods here"`
  - `agent.vi`: `"Thả hàng vào đây"`
- Giọng agent nhất quán với hệ thống thuật ngữ hiện có (`gear`, `crate`, `raid`, `deliver`, `Mission Briefing` / `đồ nghề`, `thùng hàng`, `đột kích`, `giao hàng`, `hồ sơ nhiệm vụ`).
- Kiểm chứng lại `python3 -I scripts/gen-copy.py --check` trả về: `ok copy tables match the JSON (578 keys)`.

### 6. Điểm mở rộng ngoài brief (`docs/features/main.md`, `docs/features/setup.md`) — **ACCEPT**
- **Ruling:** Chấp nhận. Hai tài liệu này đều có section `"Cách kiểm chứng tài liệu này còn đúng"` với quy tắc *"Nếu một số dòng hoặc một chuỗi key đổi, tài liệu này đã lệch — sửa trước khi dùng làm căn cứ."* Việc Developer đồng bộ lại các số dòng/tổng key (562 → 578) và bổ sung dòng bảng cho `WorkspaceGrid.swift`, `AgentStamp` giúp block kiểm chứng chạy ra đúng kết quả, giữ tài liệu trung thực mà không đụng tới mã nguồn.
- **Ghi chú nhỏ (không bắt buộc sửa trong wave này):** Ở `docs/features/main.md:135`, comment vẫn ghi `# 1. Đủ 14 file của feature Main.` trong khi dòng `:136` đã sửa thành `# phải là 15`. Có thể để PM tiện tay sửa chữ `14` → `15` hoặc dọn ở đợt docs sau.

### 7. Residual Risks — **ACCEPT (cách ghi nhận đề xuất)**
1. **Chưa kiểm trực quan 4 tổ hợp `vi/en × standard/agent` ở `800×600` (trạng thái cài mới):**
   - *Đánh giá Designer:* Rủi ro bố cục thấp vì chiều rộng cột text đã tính chặt (`264 pt`), toàn bộ `CopyText` có `.fixedSize(horizontal: false, vertical: true)`, nút mục 1 đặt dưới description thay vì trailing, và toàn khối bọc trong `ScrollView` + `.scrollBounceBehavior(.basedOnSize)`. Lý do máy dev có dữ liệu thật là hợp lệ.
   - *Cách ghi nhận:* Ghi nhận làm **Residual Visual QA** để Tester hoặc bước nghiệm thu trên môi trường sạch (hoặc dữ liệu rỗng) kiểm tra nhanh ở `800×600` trên 4 tổ hợp ngôn ngữ/mode + 2 trạng thái `setup.isComplete` (`false` / `true`) + thứ tự focus VoiceOver. Không chặn nghiệm thu code của wave này.
2. **Key `main.recent.empty` không còn call site nhưng vẫn giữ trong `copy.json`:**
   - *Đánh giá Designer:* Đúng ràng buộc không làm mất key cũ của brief và đảm bảo an toàn cho test/rollback.
   - *Cách ghi nhận:* **Giữ nguyên trong wave 3**; ghi nhận làm **cleanup candidate** cho một wave dọn dẹp localization riêng sau khi xác nhận không tái dùng cho ngữ cảnh empty state nào khác.

---

## Nhận xét tổng thể

Implementation gọn, sạch và bám sát brief thiết kế từng token lẫn hành vi VoiceOver/Reduce Motion. Điểm đáng khen là cách tách `Button` mục 1 ra khỏi `.accessibilityElement(children: .combine)` của nhóm text và giữ `StepBadge` nguyên vẹn khi extract sang `Components.swift`. **NO FIX NEEDED.**
