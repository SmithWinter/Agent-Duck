# UI Brief: Main Window Onboarding Checklist (Wave 3)

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only với code)
- **Phạm vi:** Thay `emptyState` trong `RecentConversions` ([UserModeView.swift:1340-1358](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1340-L1358)) bằng checklist card *"Lần đầu với Agent Duck"* khi `history.records.isEmpty && vm.nativeExtensions.isEmpty`.
- **Ràng buộc:** Không progress bar, không key `UserDefaults` mới, không sửa logic `SetupFlow`/`IntroWindow`/menu, không đổi rendering `SetupView`, clean-room (không nhắc tên đối thủ), không emoji, không đổi `project.yml`.

---

## 1. Layout Spec trong panel cột phải (`RecentConversions`)

### Ngữ cảnh kích thước sẵn có
- Cửa sổ chính (`UserModeView`) có `minWidth: 800, minHeight: 600` ([UserModeView.swift:77](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L77)).
- Cột phải `RecentConversions` cố định `.frame(width: 360)` ([UserModeView.swift:69](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L69)), bọc trong `RaycastCard(radius: Theme.Radius.xl, padding: Theme.Space.lg, glass: true)` ([UserModeView.swift:998](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L998)).
- **Chiều rộng khả dụng bên trong `RaycastCard`:** `360 - 2 × 16 = 328 pt`.
- **Chiều cao khả dụng cho `emptyState` ở cửa sổ tối thiểu `600 pt`:** ~`404 pt` (sau khi trừ header bar ~66 pt, padding ngoài 32 pt, `MainStatusBar` ~30 pt, padding `RaycastCard` 32 pt, `RecentConversions.header` ~24 pt và spacing `12 pt`).

### Quyết định căn chỉnh chiều cao panel: **Top-leading + ScrollView an toàn**
- **Không dùng centered như `emptyState` cũ**, mà dùng `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)` bọc trong `ScrollView(.vertical, showsIndicators: false)` + `.scrollBounceBehavior(.basedOnSize)` (giống pattern ở [SetupView.swift:66-81](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L66-L81)).
- **Lý do:**
  1. Cột trái (`actionColumn()`) căn `.top` ([UserModeView.swift:65](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L65)) và trạng thái có danh sách của `RecentConversions` cũng căn `.topLeading` ([UserModeView.swift:1016,1044](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1016)). Căn `topLeading` giúp đầu checklist thẳng hàng thị giác với `dropCard` cột trái và liền mạch ngay dưới tiêu đề `"Extension gần đây"`, tránh khoảng trống lơ lửng khi cửa sổ cao.
  2. Tổng chiều cao checklist (~320–360 pt) vừa vặn trong `404 pt` ở cửa sổ `600 pt` (thanh cuộn ẩn hoàn toàn), nhưng vẫn không cắt mất link footer nếu người dùng tăng cỡ chữ hệ thống.

### Cấu trúc từng khối & token

```
RecentConversions (RaycastCard: glass=true, radius=xl(16), padding=lg(16))
└─ VStack(alignment: .leading, spacing: md(12))
   ├─ header (giữ nguyên)
   └─ ScrollView(.vertical, showsIndicators: false)  [.scrollBounceBehavior(.basedOnSize)]
      └─ VStack(alignment: .leading, spacing: md(12))
         ├─ 1. Checklist Header (HStack, alignment: .top, spacing: sm(8))
         ├─ 2. Checklist Card (VStack, spacing: 0 — 3 rows + 1pt hairline dividers)
         └─ 3. Footer Link (Button -> IntroWindow.show())
```

1. **Checklist Header:**
   - `HStack(alignment: .top, spacing: Theme.Space.sm)`:
     - Leading icon: `Image(systemName: "shippingbox")` — `.font(.system(size: 20))`, `.foregroundStyle(Theme.Colors.primary)`, `.symbolRenderingMode(.hierarchical)`, `.frame(width: 24, height: 24)`, hiệu ứng `Drift` (mục 3 bên dưới). Đặt inline thay vì xếp dọc phía trên để tiết kiệm ~40 pt chiều cao ở cửa sổ 600 pt.
     - `VStack(alignment: .leading, spacing: Theme.Space.xxs)`:
       - Title: `CopyText("main.onboard.title")` — `.font(Theme.Font.bodyStrong())`, `.foregroundStyle(Theme.Colors.ink)`, `.fixedSize(horizontal: false, vertical: true)`.
       - Subtitle: `CopyText("main.onboard.subtitle")` — `.font(Theme.Font.caption())`, `.foregroundStyle(Theme.Colors.mute)`, `.fixedSize(horizontal: false, vertical: true)`.

2. **Inner Checklist Card (3 mục):**
   - Container: `VStack(spacing: 0)` chứa 3 row, ngăn cách bởi `Rectangle().fill(Theme.Colors.hairline).frame(height: 1)`.
   - Surface & viền:
     - `.background(Theme.Colors.surfaceElevated)` (không dùng `.liquidGlass` lồng bên trong `RaycastCard(glass: true)` để giữ tương phản WCAG AA trên mọi thang màu của `Theme.Colors` trong `Theme.swift`).
     - `.clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))`
     - `.overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous).strokeBorder(Theme.Colors.hairline, lineWidth: 1))`
   - Layout mỗi row (`padding(.horizontal, Theme.Space.md)`, `padding(.vertical, Theme.Space.md)`):
     - `HStack(alignment: .top, spacing: Theme.Space.md)`:
       - Leading: `StepBadge(...)` (`28 × 28 pt`, chi tiết ở mục 4).
       - Trailing `VStack(alignment: .leading, spacing: Theme.Space.xs)` (chiều rộng còn lại = `328 - 24 - 28 - 12 = 264 pt`):
         - Title: `CopyText(...)` — `.font(Theme.Font.bodyStrong())`, `.foregroundStyle(Theme.Colors.ink)`, `.fixedSize(horizontal: false, vertical: true)`.
         - Description: `CopyText(...)` — `.font(Theme.Font.caption())`, `.foregroundStyle(Theme.Colors.mute)`, `.fixedSize(horizontal: false, vertical: true)`.
         - **Chỉ Row 1 khi `!setup.isComplete`:** nút hành động đặt **bên dưới description** (căn `.leading`, thêm `.padding(.top, Theme.Space.xxs)`), không đặt trailing bên phải để tránh bóp cột chữ `264 pt` xuống còn ~`140 pt`.
           - Kiểu nút: pill đặc theo đúng ngôn ngữ `PillButtonStyle(filled: true)` của `SetupView` (`Theme.Font.button()`, `.foregroundStyle(Theme.Colors.onPrimary)`, `.padding(.horizontal, Theme.Space.md)`, `.frame(height: 26)`, `.background(Capsule().fill(Theme.Colors.primary))`, `.contentShape(Capsule())`).
           - Action: `SetupFlow.shared.start()` (cùng API ở [SettingsView.swift:463](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L463), không cần gọi `MainWindow.show()` vì đang ở cửa sổ chính).
   - **Mapping trạng thái 3 mục:**
     - **Mục 1 (`main.onboard.step1.*`):** `done = setup.isComplete`, `open = !setup.isComplete`. Khi `done == true`: `StepBadge` hiện dấu tick xanh, ẩn nút hành động.
     - **Mục 2 (`main.onboard.step2.*`):** `done = false`, `open = setup.isComplete` (khi công cụ đã xong, bước 2 sáng vòng teal làm bước tiếp theo; nếu công cụ chưa xong thì giữ vòng trung tính). Không có nút riêng (trỏ tới drop card và nút Import ở cột trái).
     - **Mục 3 (`main.onboard.step3.*`):** `done = false`, `open = false` (luôn ở trạng thái chờ trong empty state). Không có nút/UI mới.

3. **Footer Link:**
   - `Button { IntroWindow.show() } label: { ... }`
   - Label: `HStack(spacing: Theme.Space.xs)` gồm `Image(systemName: "book.pages")` (`.font(Theme.Font.captionStrong())`, `.accessibilityHidden(true)`) + `CopyText("main.onboard.tour_link")` (`.font(Theme.Font.captionStrong())`), `.foregroundStyle(Theme.Colors.primaryText)` (dùng `primaryText` để đạt tương phản ≥ 4.5:1 trên nền glass/surface).
   - `.buttonStyle(.plain)`, `.frame(minHeight: 28, alignment: .leading)`, `.contentShape(Rectangle())` — giữ nhẹ để không cạnh tranh với CTA cột trái.

---

## 2. Bảng Copy Key mới (`Resources/Localization/copy/copy-main.json`)

Sau khi thêm vào `copy-main.json`, chạy `python3 -I scripts/gen-copy.py` để sinh 4 bảng `.strings` và giữ pass `LocalizationParityTests`.

- Nội dung đối chiếu đúng chuỗi đang dùng của app:
  - Drop card (`main.drop.idle.title` trong [copy.json:42-50](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json#L42-L50)): `"Choose or drop an extension"` / `"Chọn hoặc kéo thả extension"` (standard) và `"Drop the goods here"` / `"Thả hàng vào đây"` (agent).
  - Không lặp lại phần giải thích cơ chế/lợi ích dài của tour (`briefing.*`), chỉ giữ hướng dẫn hành động ngắn ngay tại chỗ trống.

| Key | `standard.en` | `standard.vi` | `agent.en` | `agent.vi` |
|---|---|---|---|---|
| `main.onboard.title` | `First time with Agent Duck` | `Lần đầu với Agent Duck` | `First mission checklist` | `Danh sách xuất quân` |
| `main.onboard.subtitle` | `Three quick steps to your first Safari extension` | `Ba bước nhanh để có extension đầu tiên trên Safari` | `Three steps to smuggle your first crate into Safari` | `Ba bước để đưa chuyến hàng đầu tiên qua cửa Safari` |
| `main.onboard.step1.title` | `Set up your tools` | `Thiết lập công cụ` | `Prep your gear` | `Chuẩn bị đồ nghề` |
| `main.onboard.step1.desc` | `Check the conversion engine, browser access, and optional signing.` | `Kiểm tra engine chuyển đổi, quyền đọc trình duyệt và ký tùy chọn.` | `Verify the workshop engine, browser clearance, and optional stamp.` | `Kiểm tra đồ nghề chuyển đổi, quyền vào trình duyệt và dấu ký tùy chọn.` |
| `main.onboard.step1.action` | `Finish Setup…` | `Hoàn tất thiết lập…` | `Prep Gear…` | `Thiết lập ngay…` |
| `main.onboard.step2.title` | `Add your first extension` | `Thêm extension đầu tiên` | `Bring in the first crate` | `Đưa thùng hàng đầu tiên vào` |
| `main.onboard.step2.desc` | `Drop a .crx, .zip, .xpi, or folder onto "Choose or drop an extension" on the left, or import from a Chromium browser.` | `Thả tệp .crx, .zip, .xpi hoặc thư mục vào thẻ "Chọn hoặc kéo thả extension" bên trái, hoặc nhập từ trình duyệt Chromium.` | `Toss a .crx, .zip, .xpi, or folder onto "Drop the goods here" on the left, or raid an installed Chromium browser.` | `Thả .crx, .zip, .xpi hay thư mục vào ô "Thả hàng vào đây" bên trái, hoặc đột kích trình duyệt Chromium đang cài.` |
| `main.onboard.step3.title` | `Enable in Safari` | `Bật trong Safari` | `Flip the switch in Safari` | `Bật lên trong Safari` |
| `main.onboard.step3.desc` | `After converting, turn it on in Safari → Settings → Extensions.` | `Sau khi chuyển đổi, vào Safari → Settings → Extensions để bật.` | `Once delivered, clear it in Safari → Settings → Extensions.` | `Sau khi giao hàng, vào Safari → Settings → Extensions để kích hoạt.` |
| `main.onboard.tour_link` | `Open Welcome Tour…` | `Mở hướng dẫn sử dụng…` | `Open Mission Briefing…` | `Mở hồ sơ nhiệm vụ…` |
| `main.onboard.status.done` | `Completed` | `Đã xong` | `Ready` | `Đã xong` |
| `main.onboard.status.todo` | `To do` | `Cần làm` | `Pending` | `Cần làm` |

*(Ghi chú về nút mục 1: dùng `main.onboard.step1.action` thay vì `settings.general.setup.rerun` ("Run Setup Again…" / "Chạy lại thiết lập…") vì khi `SetupFlow.shared.isComplete == false`, người dùng chưa hoàn tất setup lần đầu nên "Hoàn tất thiết lập…" chính xác ngữ cảnh hơn và gọn hơn ở cột `264 pt`.)*

---

## 3. Spec Animation + Accessibility (VoiceOver & Reduce Motion)

### Motion
1. **Icon `shippingbox` giữ `Drift`:**
   - Dùng lại `@State private var emptyFloat: Double = 0` và `.modifier(Drift(phase: emptyFloat, amount: 2.5))` ([Motion.swift:103-117](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift#L103-L117)).
   - Trong `.onAppear`: set `checklistShown = true`, và `guard !reduceMotion else { return }; withAnimation(.easeInOut(duration: 4.8)) { emptyFloat += 2 }` (chạy 2 nhịp rồi nghỉ, không lặp vô hạn).
2. **Stagger từng hàng với `Staggered`:**
   - Tái dùng `Staggered` có sẵn trong module tại [IntroView.swift:384-399](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L384-L399):
     - `index: 0`: Checklist Header
     - `index: 1`: Hàng 1 ("Thiết lập công cụ")
     - `index: 2`: Hàng 2 ("Thêm extension đầu tiên")
     - `index: 3`: Hàng 3 ("Bật trong Safari")
     - `index: 4`: Footer link ("Mở hướng dẫn sử dụng…")
   - Nhịp `Theme.Motion.entranceDelay(index:reduceMotion:)` ([Tokens.swift:40-42](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift#L40-L42)) trễ 20 ms mỗi mục (tối đa 80 ms cho footer) kết hợp `Theme.Motion.gentle` và lift `8 pt`.
3. **Reduce Motion branch:**
   - `Staggered` tự chuyển khi `reduceMotion == true`: `offset(y: 0)`, `entranceDelay` = `0`, animation dùng `Theme.Motion.fade` (150 ms cross-fade).
   - `Drift` tự giữ `offset(y: 0)` khi `reduceMotion == true` và `.onAppear` bỏ qua `withAnimation` cho `emptyFloat`.

### VoiceOver
- `Image(systemName: "shippingbox")`, icon của footer link, và `StepBadge` đều đặt `.accessibilityHidden(true)`.
- Checklist Header title có `.accessibilityAddTraits(.isHeader)`.
- Trạng thái từng hàng (không phụ thuộc màu/biểu tượng vòng tròn):
  - **Mục 1 khi `setup.isComplete == true`:**
    - Row dùng `.accessibilityElement(children: .combine)`
    - `.accessibilityLabel("\(copy("main.onboard.step1.title", mode: mode)). \(copy("main.onboard.step1.desc", mode: mode))")`
    - `.accessibilityValue(copy("main.onboard.status.done", mode: mode))` (`"Đã xong"` / `"Completed"` / `"Ready"`)
  - **Mục 1 khi `setup.isComplete == false`:**
    - **Không** gộp nút hành động vào chung `.accessibilityElement(children: .combine)` với text row (tránh lồng interactive button bên trong accessibility container như lưu ý ở [SetupView.swift:190](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L190)).
    - Nhóm phần thông tin (`StepBadge` + title + desc) làm 1 element với `.accessibilityElement(children: .combine)`, `.accessibilityLabel(...)`, và `.accessibilityValue(copy("main.onboard.status.todo", mode: mode))` (`"Cần làm"` / `"To do"` / `"Pending"`).
    - Nút `"Hoàn tất thiết lập…"` đứng ngay sau đó như một `Button` độc lập để VoiceOver focus và kích hoạt trực tiếp.
  - **Mục 2 & Mục 3** (trong empty state luôn là chưa làm):
    - Mỗi row dùng `.accessibilityElement(children: .combine)`
    - `.accessibilityLabel("\(title). \(desc)")`
    - `.accessibilityValue(copy("main.onboard.status.todo", mode: mode))` (`"Cần làm"` / `"To do"` / `"Pending"`).

---

## 4. Quyết định tái dùng `StepBadge`

- **Quyết định:** **Extract `StepBadge`** từ `private struct StepBadge` ở [SetupView.swift:664-700](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L664-L700) sang [`Sources/Design/Components.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift) (đổi `private struct` thành `struct StepBadge: View`, giữ nguyên toàn bộ implementation).
- **Lý do chọn `Sources/Design/Components.swift`:**
  - `Components.swift` đã là file chứa các building block dùng chung cho Settings, Setup và Main (`StatusPill`, `HistoryIcon`, `AgentStamp`, `PercentLoader`), đúng quy ước `Sources/Design/` trong `AGENTS.md`.
  - Không cần tạo file mới ở root hay chạy `xcodegen generate`.
- **Tham số & bảo toàn `SetupView`:**
  ```swift
  struct StepBadge: View {
      let number: Int
      let done: Bool
      let open: Bool
      var failed: Bool = false
      // Body giữ nguyên 100%: 28×28 pt, 1.5 pt strokeBorder, checkmark accentGreen,
      // xmark accentRedText, number Theme.Font.caption(), background open ? fill : .clear,
      // .accessibilityHidden(true).
  }
  ```
  - `SetupView.swift:207` gọi `StepBadge(number: number, done: done, open: open, failed: failed(step))` không đổi một ký tự — đảm bảo rendering của `SetupView` giữ nguyên tuyệt đối.
  - Component mới của checklist (`FirstRunChecklist` hoặc helper trong `RecentConversions`) đặt ngay trong `Sources/Features/Main/MainCards.swift` hoặc làm `private` view trong `UserModeView.swift` (không thêm file ở gốc `Sources/`).

---

## 5. Rủi ro & cách phòng tránh

1. **Chiều rộng cố định `360 pt` + text tiếng Việt dài hơn tiếng Anh ~25%:**
   - Cột text trong row chỉ rộng `264 pt`. Riêng `main.onboard.step2.desc` chứa tên card được trích dẫn (`"Chọn hoặc kéo thả extension"`) và 3 đuôi tệp.
   - *Phòng tránh:* Bắt buộc `.fixedSize(horizontal: false, vertical: true)` cho mọi `CopyText` trong checklist, không đặt nút hành động ở trailing cạnh text, và để Developer/Tester kiểm tra trực quan ở cả 4 tổ hợp (`vi/en × std/agent`) tại cửa sổ `800×600`.
2. **Độ cao ở `minHeight: 600` khi cỡ chữ hệ thống lớn:**
   - Ở font mặc định, checklist cao ~320–360 pt, lọt gọn trong ~404 pt khả dụng. Nếu Accessibility text size lớn hơn, nội dung có thể vượt `404 pt`.
   - *Phòng tránh:* Bọc trong `ScrollView(.vertical, showsIndicators: false)` + `.scrollBounceBehavior(.basedOnSize)` để không bao giờ bị cắt nút hay footer link.
3. **Cập nhật trạng thái `SetupFlow.shared.isComplete`:**
   - `SetupFlow.isComplete` đọc `UserDefaults` (không phải `@Published`). Tuy `RootView` đã đổi view khi `setup.isActive` bật/tắt ([App.swift:684-688](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift#L684-L688)), vẫn nên giữ `@ObservedObject private var setup = SetupFlow.shared` trong `RecentConversions` và đọc `setup.isComplete` để đảm bảo sync theo lifecycle của `SetupFlow` mà không tạo key `UserDefaults` mới.
4. **Cạnh tranh phân cấp thị giác với cột trái:**
   - *Phòng tránh:* Chỉ hiện pill đặc ở Mục 1 khi `!setup.isComplete` (lúc cần thiết lập trước khi convert); khi công cụ đã xong, cột phải hoàn toàn tĩnh gọn với badge xanh + text + link chữ `primaryText`, nhường toàn bộ trọng tâm CTA cho `dropCard` và nút Import ở cột trái.
