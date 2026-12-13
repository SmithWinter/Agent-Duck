# Design Brief: Chuyển cửa sổ Welcome (`IntroView`) thành tour nhiều trang có animation

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only với code nguồn)
- **Phạm vi:** `Sources/Features/Intro/IntroView.swift` (và file con trong `Sources/Features/Intro/` nếu tách), `Resources/Localization/copy/copy.json`
- **Tài liệu & mã nguồn đã đọc:**
  - `Sources/Features/Intro/IntroView.swift`
  - `Sources/Features/Intro/WhatsNewView.swift`
  - `Sources/Design/Tokens.swift` & `Sources/Theme.swift`
  - `Sources/Design/Components.swift` & `Sources/Design/Copy.swift`
  - `Sources/Features/AgentMode/DuckMark.swift` & `Sources/Features/Animation/Motion.swift`
  - `Resources/Localization/copy/copy.json`
  - `scripts/gen-copy.py`
  - `plans/reports/designer-261213-1743-intro-why-how-brief.md`
  - `plans/261106-2105-v170-ui-ux-redesign/design/mockups/briefing-welcome-std-en.html`

---

## 1. Bản đồ trang & Bố cục tổng thể

### 1.1. Khung cửa sổ & Vùng bố cục cố định
- **Kích thước cửa sổ:** Giữ nguyên `560 × 620 pt` (`IntroWindow.contentSize`), `IntroWindowChrome.makeWindow` / `clampedSize` không đổi.
- **Nền & Padding ngoài:** `.background(Theme.Colors.canvas)`, `.padding(Theme.Space.xl)` (`24 pt` bốn cạnh → chiều rộng nội dung hữu dụng **`512 pt`**; trừ safe area thanh tiêu đề `.fullSizeContentView` còn **`~544 pt`** chiều cao hữu dụng).
- **Cấu trúc dọc 3 tầng từ trên xuống dưới:**
  1. **Tầng trên (Cố định ngoài viewport chuyển trang): `DuckMark` dẫn đường** — `DuckMark(look: .followMode, size: 88)` đặt căn giữa, `.accessibilityHidden(true)`. Ở Trang 1 hiển thị kích thước đầy đủ (`88 × 88 pt`), ở Trang 2–4 thu gọn thành bạn đồng hành (`52 × 52 pt` qua `scaleEffect(0.58)`). Đặt cố định phía trên vùng chuyển trang giúp nhân vật không bị trượt mất rồi trượt lại trùng lặp khi lật trang, đồng thời cân bằng khoảng trống phía trên thẻ bước ở Trang 2–4.
  2. **Tầng giữa (`frame(maxWidth: .infinity, maxHeight: .infinity)`, `.clipped()`): Khung trang nội dung** — hiển thị 1 trong 4 trang (`index 0...3`) căn giữa theo chiều dọc (`Spacer(minLength: 0)` trên và dưới, bọc an toàn trong `ViewThatFits` hoặc `ScrollView(.vertical)` không thanh cuộn khi khung bị kẹp thấp).
  3. **Tầng dưới (Cố định ngoài viewport chuyển trang): Thanh điều hướng Footer** — luôn neo ở đáy cửa sổ, không trượt theo trang.

---

### 1.2. Chi tiết từng trang (4 trang, không thêm trang recap)

#### Trang 1 (index `0`) — Hero / WHY
- **Mục tiêu:** Giới thiệu lý do tồn tại của Agent Duck (WHY) và thiết lập sắc thái Standard / Agent.
- **Khối nội dung (căn giữa theo chiều ngang, `VStack(spacing: Theme.Space.sm)`):**
  - *(Đứng ngay trên khối là `DuckMark` ở trạng thái Hero: `88 × 88 pt`, nghiêng `0°`)*
  - **Tiêu đề (`briefing.header.title`):**
    - Font: `Theme.Font.displayLG()` (`30 pt`, semibold) + `.heading()`
    - Màu: `Theme.Colors.ink`
    - Căn lề: `.multilineTextAlignment(.center)`, `.accessibilityAddTraits(.isHeader)`
  - **Phụ đề WHY (`briefing.header.subtitle`):**
    - Font: `Theme.Font.body()` (`14 pt`, regular) + `.lineSpacing(4)`
    - Màu: `Theme.Colors.mute`
    - Rộng tối đa: `440 pt`, `.multilineTextAlignment(.center)`, `.fixedSize(horizontal: false, vertical: true)`
  - **Dấu niêm phong (chỉ hiện khi `mode == .agent`):**
    - Component: `AgentStamp(presence: .regular)` (kèm `.padding(.top, Theme.Space.xs)`)

#### Trang 2, 3, 4 (index `1, 2, 3`) — 3 Bước HOW
- **Mục tiêu:** Trình bày tuần tự 3 bước thật từ chọn nguồn → chuyển đổi/ký/cài → bật trong Safari & theo dõi 30 ngày.
- **Khối nội dung:** *(Phía trên có `DuckMark` thu gọn `52 × 52 pt` + khoảng cách `Theme.Space.lg` = `16 pt`)*
- **Thẻ Spotlight bước (`VStack` căn giữa, bọc trong card đồng bộ hệ thống):**
  - Nền card: `Theme.Colors.surface`
  - Bo góc: `RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)` (`10 pt`)
  - Viền: `.strokeBorder(Theme.Colors.hairline, lineWidth: 1)`
  - Padding trong card: `Theme.Space.xl` (`24 pt` bốn cạnh), chiều rộng `maxWidth: 472 pt` (hoặc full `512 pt` tuỳ cân đối lề, khuyến nghị `512 pt` khớp `IntroItemCard` cũ → vùng chữ rộng `464 pt`).
  - **Bên trong thẻ (căn giữa, `VStack(spacing: 0)`):**
    1. **Nhãn chỉ số bước (`briefing.page.step`, đối số `stepNumber` in `1...3`, `3`):**
       - Font: `Theme.Font.captionStrong()` (`12 pt`, semibold) + `.tracked()`
       - Màu chữ: `Theme.Colors.primaryText` (bảo đảm tương phản WCAG AA trên nền tint)
       - Nền pill: `Capsule().fill(Theme.Colors.primary.opacity(0.14))`, padding `.horizontal(Theme.Space.md)` (`12 pt`), `.vertical(Theme.Space.xs)` (`4 pt`).
       - Khoảng cách xuống icon: `Theme.Space.lg` (`16 pt`).
    2. **Huy hiệu số SF Symbol (`1.circle.fill` / `2.circle.fill` / `3.circle.fill`):**
       - Font: `.system(size: 40, weight: .regular)`
       - Màu & chế độ vẽ: `.foregroundStyle(Theme.Colors.primary)` + `.symbolRenderingMode(.hierarchical)`
       - Hào quang nền: `.glowRing(Theme.Colors.primary, diameter: 56, opacity: 0.16)` (token có sẵn trong `Theme.swift`)
       - Accessibility: `.accessibilityHidden(true)` (VoiceOver đọc nhãn bước + tiêu đề + mô tả).
       - Khoảng cách xuống tiêu đề: `Theme.Space.md` (`12 pt`).
    3. **Tiêu đề bước (`briefing.itemN.title`):**
       - Font: `Theme.Font.headingLG()` (`20 pt`, semibold) + `.heading()`
       - Màu: `Theme.Colors.ink`
       - Căn lề: `.multilineTextAlignment(.center)`, `.fixedSize(horizontal: false, vertical: true)`
       - Accessibility: `.accessibilityAddTraits(.isHeader)`
       - Khoảng cách xuống mô tả: `Theme.Space.sm` (`8 pt`).
    4. **Mô tả chi tiết (`briefing.itemN.desc`):**
       - Font: `Theme.Font.body()` (`14 pt`, regular) + `.lineSpacing(4)`
       - Màu: `Theme.Colors.body` (dễ đọc hơn `mute` khi đây là đoạn văn chính duy nhất trên trang)
       - Căn lề: `.multilineTextAlignment(.center)`, `.fixedSize(horizontal: false, vertical: true)`

---

### 1.3. Footer điều hướng (cố định đáy cửa sổ)
- **Bố cục 1 hàng `ZStack` (chiều rộng `512 pt`, chiều cao tối thiểu `36 pt`):**
  - Lớp `HStack`:
    - **Trái — Nút Quay lại (`briefing.page.back`):**
      - Style: `.buttonStyle(.secondary)` (`RaycastTertiaryButtonStyle`, cao `36 pt`, font `Theme.Font.button()`).
      - **Trạng thái ở Trang 1 (index `0`):** Giữ nguyên chỗ trong layout nhưng `.opacity(0)`, `.disabled(true)`, `.accessibilityHidden(true)` (để footer không nhảy vị trí và đúng yêu cầu ẩn/để trống ở trang 1).
      - **Trạng thái ở Trang 2–4 (index `1...3`):** Hiển thị đầy đủ, nhấn lùi `currentPage -= 1`.
    - `Spacer()`
    - **Phải — Hành động chính:**
      - **Trang 1–3 (index `0...2`):** Nút Tiếp theo (`CopyText("briefing.page.next")`, `.buttonStyle(.primary)`, `.frame(minWidth: 112)` để cân khối). Mang `.keyboardShortcut(.defaultAction)`.
      - **Trang 4 (index `3`):** Dùng **`IntroCloseButton`** (`titleKey: "briefing.action.cta"`, `shown: footerShown`, `index: 0`, `expands: false`, `action: dismiss`). Đã có sẵn `.buttonStyle(.primary)`, `.keyboardShortcut(.defaultAction)` và nút ẩn Esc `.keyboardShortcut(.cancelAction)`.
  - Lớp giữa trong `ZStack` (căn giữa tuyệt đối theo trục X của cửa sổ):
    - **Hàng chấm trang (Page Dots):** `HStack(spacing: Theme.Space.sm)` (`8 pt` khoảng cách tâm hoặc `4 pt` giữa các vùng chạm).
    - **4 chấm (`0..<4`), mỗi chấm là một `Button` cho phép click nhảy thẳng tới trang bất kỳ:**
      - **Trạng thái chưa chọn (`index != currentPage`):** `Capsule()` kích thước `8 × 8 pt`, màu `Theme.Colors.ash.opacity(0.55)`, `.scaleEffect(1.0)`.
      - **Trạng thái đang chọn (`index == currentPage`):** `Capsule()` kích thước `22 × 8 pt`, màu `Theme.Colors.primary`, `.scaleEffect(reduceMotion ? 1.0 : 1.08)`.
      - **Vùng chạm (hit target):** Đặt `.frame(minWidth: 20, minHeight: 24)` + `.contentShape(Rectangle())` bọc ngoài hình chấm để click dễ mà không làm phình hình chấm.
      - **Style nút:** `.buttonStyle(.plain)`.

---

## 2. Spec Animation (chỉ dùng token `Theme.Motion.*`)

Mọi animation phải đọc `@Environment(\.accessibilityReduceMotion) private var reduceMotion` và quy đổi qua `Theme.Motion.pick(...)` hoặc kiểm tra `reduceMotion`.

| Thành phần | Trạng thái bình thường (`reduceMotion == false`) | Nhánh Reduce Motion (`reduceMotion == true`) |
|---|---|---|
| **Chuyển trang (container)** | `.transition(.asymmetric(insertion: .move(edge: direction == .forward ? .trailing : .leading).combined(with: .opacity), removal: .move(edge: direction == .forward ? .leading : .trailing).combined(with: .opacity)))` chạy với `Theme.Motion.gentle` (`spring(0.35, 0.85)`). Container bọc `.clipped()` để nội dung không tràn ra ngoài padding cửa sổ khi trượt. | Chỉ `.transition(.opacity)` chạy với `Theme.Motion.fade` (`easeInOut(0.15)`). Không trượt ngang. |
| **Stagger các khối trong mỗi trang** | Mỗi trang có `@State private var pageShown = false` kích hoạt trong `.onAppear` của view trang (nhờ `.id(currentPage)` nên reset theo từng trang). Dùng **`Staggered`** + `Theme.Motion.entranceDelay(index:reduceMotion:)` (nhấc `8 pt` từ dưới lên + fade, `Theme.Motion.gentle`, trễ `0.02s × index`). | `Staggered` tự giữ `offset(y: 0)`, `entranceDelay = 0`, chỉ fade `Theme.Motion.fade` (`0.15s`). |
| **Index stagger — Trang 1 (Hero)** | `index 0`: `briefing.header.title`; `index 1`: `briefing.header.subtitle`; `index 2` (nếu agent): `AgentStamp` dùng `StampIn(shown: pageShown, from: 1.25, tilt: -6, delay: Theme.Motion.entranceDelay(index: 2, reduceMotion: reduceMotion))` (landing theo `Theme.Motion.bouncy`). | Tất cả `delay = 0`, `StampIn` bỏ scale/tilt, chỉ fade `Theme.Motion.fade` (`0.15s`). |
| **Index stagger — Trang 2–4 (Steps)** | `index 0`: Nhãn chỉ số bước (`briefing.page.step`) + Huy hiệu SF Symbol (`N.circle.fill` thêm `.scaleEffect(pageShown ? 1.0 : 0.82)` animate bằng `Theme.Motion.bouncy`); `index 1`: `briefing.itemN.title`; `index 2`: `briefing.itemN.desc`. | Không scale `0.82`, `delay = 0`, chỉ fade `Theme.Motion.fade` (`0.15s`). |
| **Chấm trang (Page Dots)** | Chấm active giãn bề ngang `8 → 22 pt`, `.scaleEffect(1.08)`, đổi màu sang `Theme.Colors.primary` với `Theme.Motion.bouncy` (`spring(0.30, 0.60)`). | Bỏ `scaleEffect` (`1.0`), giãn/đổi màu bằng `Theme.Motion.fade` (`0.15s`). |
| **`DuckMark` theo trang** | Tái dùng `DuckMark(look: .followMode, size: 88)` không sửa asset:<br>1) Tỉ lệ & khung: `scale = isHero ? 1.0 : 0.58`, khung `88 × 88` ở Trang 1 và `52 × 52` ở Trang 2–4, animate bằng `Theme.Motion.gentle`.<br>2) Nudge khi đổi trang: gắn `Pulse(phase: markPulse, amount: 0.10)` và `Drift(phase: markDrift, amount: 5)` (từ `Sources/Features/Animation/Motion.swift`). Mỗi lần `currentPage` đổi, cộng `+1` vào `markPulse` và `markDrift` trong `withAnimation(Theme.Motion.bouncy)`.<br>3) Nghiêng nhẹ theo trang (`rotationEffect`): Trang 1 `0°`, Trang 2 `-3°`, Trang 3 `+3°`, Trang 4 `0°` (`Theme.Motion.bouncy`). | `Pulse` và `Drift` đã tự triệt tiêu khi `reduceMotion == true`. Góc nghiêng giữ `0°` ở mọi trang. Đổi kích thước `88 ↔ 52` dùng `Theme.Motion.fade` (`0.15s`). |
| **Nút Quay lại (ẩn/hiện)** | Hiện/ẩn giữa Trang 1 và Trang 2 dùng `Theme.Motion.micro` (`spring(0.18, 0.80)`) cho `opacity`. | Dùng `Theme.Motion.fade` (`0.15s`). |
| **Nút Tiếp theo ↔ CTA cuối** | Chuyển nhãn và kích thước trong nhánh `if isLastPage` bằng `Theme.Motion.snappy` (`spring(0.22, 0.75)`), transition `.opacity`. | Dùng `Theme.Motion.fade` (`0.15s`). |

---

## 3. Danh sách Copy Keys

### 3.1. Các key `briefing.*` GIỮ NGUYÊN 100% (không sửa bất kỳ ký tự nào)
- `briefing.window.title`
- `briefing.header.title`
- `briefing.header.subtitle`
- `briefing.item1.title`, `briefing.item1.desc`
- `briefing.item2.title`, `briefing.item2.desc`
- `briefing.item3.title`, `briefing.item3.desc`
- `briefing.action.cta`

### 3.2. Các key mới đề xuất thêm vào `Resources/Localization/copy/copy.json`

> Sau khi thêm vào `copy.json`, bắt buộc chạy `python3 -I scripts/gen-copy.py` và kiểm tra lại bằng `python3 -I scripts/gen-copy.py --check`. Các key dùng `%d` phải khớp nguyên số lượng và thứ tự `%d` ở cả 4 biến thể.

| Key | Standard EN | Standard VI | Agent EN | Agent VI | Ghi chú sử dụng |
|---|---|---|---|---|---|
| `briefing.page.next` | `Next` | `Tiếp theo` | `Proceed` | `Xem tiếp` | Nút hành động chính ở Trang 1–3 |
| `briefing.page.back` | `Back` | `Quay lại` | `Back` | `Quay lại` | Nút lùi ở Trang 2–4 (ẩn ở Trang 1) |
| `briefing.page.step` | `Step %d of %d` | `Bước %d/%d` | `Phase %d of %d` | `Bước %d/%d` | Pill chỉ số trên thẻ Trang 2–4 (`args: stepIndex, 3`) |
| `briefing.page.dot` | `Page %d of %d` | `Trang %d trên %d` | `Page %d of %d` | `Trang %d trên %d` | `accessibilityLabel` cho mỗi chấm trang (`args: index + 1, 4`) |

---

## 4. Cấu trúc code gợi ý bằng lời (không thay đổi hành vi `WhatsNewView`)

1. **Bảo toàn component dùng chung:**
   - `IntroHeader`, `IntroItemCard`, `Staggered`, `IntroWindowChrome` **giữ nguyên hoàn toàn** để `WhatsNewView` không thay đổi 1 pixel nào.
   - Với `IntroCloseButton`: chỉ bổ sung 1 tham số có giá trị mặc định `var expands: Bool = true`. Khi `expands == true` (mặc định, `WhatsNewView` gọi không đổi) giữ nguyên `.frame(maxWidth: .infinity)`; khi `IntroView` gọi với `expands: false`, nhãn nút co tự nhiên theo `Theme.Space.lg` padding ngang (kèm `.frame(minWidth: 136)` nếu muốn cân đối với nút `Next`).
2. **State trong `IntroView`:**
   - Định nghĩa enum hướng lật trang nội bộ (`forward`, `backward`) và danh sách 3 bước `Self.items` như hiện tại (`0` = Hero, `1...3` = `items[currentPage - 1]`).
   - State ở `IntroView`: `currentPage: Int = 0`, `direction: PageDirection = .forward`, `windowShown: Bool = false` (để xuất hiện lần đầu cho `DuckMark` và footer), `markPulse: Double = 0`, `markDrift: Double = 0`.
   - Hàm điều hướng duy nhất `goTo(_ target: Int)`:
     - Clamp `target` trong `0...3` và bỏ qua nếu `target == currentPage`.
     - **Cập nhật `direction` đồng bộ TRƯỚC khi vào `withAnimation`:** `direction = target > currentPage ? .forward : .backward`.
     - Trong `withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion))` gán `currentPage = target`.
     - Nếu `!reduceMotion`, trong `withAnimation(Theme.Motion.bouncy)` tăng `markPulse += 1` và `markDrift += 1`.
     - Phát `Announcer.say(...)` (từ `Sources/Design/Components.swift`) đọc số trang + tiêu đề trang mới cho VoiceOver.
3. **Render trang hiện tại:**
   - Đặt `IntroHeroPage` và `IntroStepPage` (nhận `stepNumber`, `totalSteps`, `item`) làm subview riêng trong `Intro` feature.
   - Mỗi subview tự giữ `@State private var pageShown = false` và đặt `pageShown = true` trong `.onAppear`.
   - Tại vùng stage giữa của `IntroView`, switch `currentPage` và gắn `.id(currentPage)` + `.transition(...)` theo `direction` và `reduceMotion`, bọc ngoài bằng `.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()`.
4. **Phím tắt & Accessibility:**
   - **Enter:** Gắn `.keyboardShortcut(.defaultAction)` vào nút Tiếp theo ở Trang 1–3; ở Trang 4 `IntroCloseButton` đã tự mang `.keyboardShortcut(.defaultAction)`. Do hai nhánh loại trừ nhau nên luôn chỉ có đúng 1 nút giữ phím `Enter`.
   - **Esc:** Ở Trang 4 `IntroCloseButton` đã tự mang nút ẩn `.keyboardShortcut(.cancelAction)`. Ở Trang 1–3 gắn cùng mẫu nút ẩn `.keyboardShortcut(.cancelAction)` vào `.background` của nút Tiếp theo (hoặc container khi `!isLastPage`) để `Esc` đóng cửa sổ trên mọi trang.
   - **Mũi tên trái / phải (`←` / `→`):** Đặt 2 nút ẩn kích thước `0`, `.opacity(0)`, `.accessibilityHidden(true)` trong `.background` của `IntroView` gắn `.keyboardShortcut(.leftArrow, modifiers: [])` (disabled khi `currentPage == 0`, gọi `goTo(currentPage - 1)`) và `.keyboardShortcut(.rightArrow, modifiers: [])` (disabled khi `currentPage == 3`, gọi `goTo(currentPage + 1)`). Cách này hoạt động toàn cửa sổ ngay khi vừa mở mà không phụ thuộc control nào đang giữ focus. (Lưu ý: bấm `→` ở Trang 4 không đóng cửa sổ; chỉ `Enter` hoặc click CTA mới đóng.)
   - **Accessibility chấm trang:** Mỗi chấm có `.accessibilityLabel(Text(verbatim: copy("briefing.page.dot", mode: mode, args: [index + 1, 4])))` và chấm đang chọn có `.accessibilityAddTraits(.isSelected)`. Tiêu đề ở Trang 1 và Trang 2–4 đều có `.accessibilityAddTraits(.isHeader)`.

---

## 5. Rủi ro nhận diện & Cách phòng ngừa

1. **Rủi ro chiều cao trang bước quá thấp tạo khoảng trống thừa hoặc bị kẹp ở màn hình nhỏ (`720p`):**
   - *Nguyên nhân:* Nếu Trang 2–4 chỉ có 1 card bước (~240 pt) trong cửa sổ cao `620 pt`, phần trên sẽ trống. Ngược lại, khi `IntroWindowChrome.clampedSize` co cửa sổ trên màn hình nhỏ, card có thể bị ép chiều cao.
   - *Phòng ngừa:* Giữ `DuckMark` thu gọn (`52 pt`) phía trên card bước để tổng cụm nội dung đạt `~310–330 pt`, cân đối tự nhiên trong vùng stage `~430 pt`; đồng thời bọc vùng trang bằng `ViewThatFits` hoặc `ScrollView(.vertical)` ẩn thanh cuộn khi cần để không bao giờ cắt chữ khi màn hình nhỏ hoặc tăng cỡ chữ hệ thống.
2. **Rủi ro wrap text dài ở tiếng Việt (`briefing.item1–3.desc`) hoặc chồng lấn ở Footer (`Let's Get Started`):**
   - *Nguyên nhân:* `briefing.item1.desc` tiếng Việt dài 163 ký tự; `briefing.action.cta` tiếng Anh `"Let's Get Started"` là nút dài nhất ở footer.
   - *Phòng ngừa:* Với chiều rộng vùng chữ trong card là `464 pt` ở font `14 pt`, mô tả dài nhất chỉ tốn ~3–4 dòng (`~65–84 pt`), nhớ gắn `.fixedSize(horizontal: false, vertical: true)` để không bao giờ hiện dấu `…`. Ở footer `512 pt`, nút `"Let's Get Started"` rộng `~150 pt`, cách tâm `106 pt`; hàng 4 chấm rộng `66 pt` (mỗi bên `33 pt`) → còn dư hơn `70 pt` khoảng thở hai bên chấm trang, không thể đụng nhau.
3. **Rủi ro trượt ngược hướng khi SwiftUI đổi `asymmetric` transition:**
   - *Nguyên nhân:* Nếu biến `direction` thay đổi *bên trong* `withAnimation`, view đang bị remove có thể đọc nhầm cạnh `removal`.
   - *Phòng ngừa:* Luôn cập nhật `direction` đồng bộ *trước* khi gọi `withAnimation { currentPage = target }`.
4. **Rủi ro spam click nút Tiếp theo / phím mũi tên liên tục khi spring đang chạy:**
   - *Nguyên nhân:* Người dùng bấm nhanh `→` 3 lần trong `0.2s`; nếu `markPulse` / `markDrift` không monotonic hoặc index không clamp sẽ bị giật.
   - *Phòng ngừa:* Clamp `target` trong `0...3` trước khi animate; `Pulse` và `Drift` dùng biến tăng đơn điệu (`+= 1`) nên các nhịp spring tự cộng dồn mượt và luôn dừng đúng vị trí gốc (`identity`), không cần reset state bằng timer.
5. **Rủi ro `.onKeyPress` không nhận phím mũi tên khi cửa sổ mới mở:**
   - *Nguyên nhân:* Trên macOS, `.onKeyPress` cần view đang giữ focus; khi cửa sổ mới hiện lên chưa chắc vùng nội dung đã là first responder.
   - *Phòng ngừa:* Dùng nút ẩn `.keyboardShortcut(.leftArrow, modifiers: [])` và `.keyboardShortcut(.rightArrow, modifiers: [])` giống mẫu `.cancelAction` sẵn có trong `IntroCloseButton` — bắt phím ổn định trên toàn cửa sổ bất kể focus đang ở đâu.

---

Status: DONE
Summary: Đã hoàn thành UI brief chi tiết cho IntroView 4 trang (Hero WHY + 3 bước HOW) kèm spec animation dùng 100% token Theme.Motion, nhánh Reduce Motion, 4 key copy mới và kiến trúc giữ nguyên hoàn toàn rendering của WhatsNewView.
Concerns/Blockers: Không có.
