# Designer Audit — Tour 4 trang cửa sổ Welcome (`be65fa8c`)

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only với code nguồn)
- **Brief gốc:** [designer-261213-1803-intro-paged-tour-brief.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261213-1803-intro-paged-tour-brief.md)
- **Report Developer:** [developer-261213-1806-intro-paged-tour.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261213-1806-intro-paged-tour.md)
- **Commit kiểm định:** `be65fa8c` (`Sources/Features/Intro/IntroView.swift`, `Sources/Features/Intro/IntroTourPages.swift`, `Resources/Localization/copy/copy.json`, 4 bảng `.strings`, `docs/features/intro.md`)

---

## Tổng hợp Ruling

| Mục | Nội dung | Verdict |
|---|---|---|
| **1. Lệch #1** | Mũi tên `←`/`→` luôn enabled, clamp biên `0...3` trong `goTo` | **ACCEPT** |
| **2. Lệch #2** | `DuckMark` giữ khung `88 × 88 pt`, thu bằng `.scaleEffect(0.58)` | **ACCEPT** |
| **3. Lệch #3** | Nút CTA cuối (`expands: false`) dùng natural width thay vì `minWidth: 136` | **ACCEPT** |
| **4. Câu hỏi ngỏ** | Khoảng trống dọc phía trên thẻ bước (và giữa mark ↔ tiêu đề Hero) | **FIX** (nhỏ — spec bên dưới) |
| **5. Tổng thể brief** | Token `Theme.Motion`, Reduce Motion, contrast gate, `WhatsNewView`, copy keys | **ACCEPT** |

---

## Chi tiết từng mục

### 1. Lệch #1 — Mũi tên trái/phải (`IntroView.swift:207-230`) — **ACCEPT**
- **Thực tế implement:** Hai nút ẩn `.keyboardShortcut(.leftArrow / .rightArrow, modifiers: [])` trong `.background(arrowKeys)` giữ nguyên trạng thái enabled; `goTo(_ target:)` clamp `min(max(target, 0), Self.pageCount - 1)` và `guard next != currentPage else { return }`.
- **Đánh giá UX:**
  - Bấm `→` ở trang 4 gọi `goTo(4)` → clamp về `3` → `return` ngay (no-op tuyệt đối, **không** đóng cửa sổ; chỉ `Enter` hoặc click `IntroCloseButton` mới gọi `dismiss`).
  - Bấm `←` ở trang 1 gọi `goTo(-1)` → clamp về `0` → `return` ngay.
  - Không dùng `.disabled(true)` trên nút ẩn giúp macOS/AppKit không rớt shortcut hoặc phát tiếng beep hệ thống ở biên, đồng thời `.accessibilityHidden(true)` + `.frame(width: 0, height: 0)` giữ VoiceOver sạch sẽ.

### 2. Lệch #2 — `DuckMark` giữ khung `88 × 88 pt` (`IntroView.swift:60-71`) — **ACCEPT**
- **Thực tế implement:** `DuckMark(look: .followMode, size: 88)` giữ `.frame(width: 88, height: 88)` ở cả 4 trang và thu nhỏ bằng `.scaleEffect(currentPage == 0 ? 1 : 0.58)` (tương đương `51.04 pt` hiển thị).
- **Đánh giá thẩm mỹ & kỹ thuật:**
  - Giữ nguyên khung `88 × 88 pt` loại bỏ hoàn toàn layout jump / re-layout `GeometryReader` theo từng frame spring khi chuyển trang 1 ↔ 2.
  - Khi thu còn `0.58` quanh tâm khung `88 × 88 pt`, hai cạnh trên/dưới có `18.5 pt` khoảng thở trong suốt: phía trên giúp mark thoáng khỏi vùng thanh tiêu đề `.fullSizeContentView`; phía dưới tạo đệm thị giác vừa đủ trước thẻ bước (khi kết hợp với fix căn giữa cụm ở Mục 4).

### 3. Lệch #3 — CTA cuối natural width (`IntroView.swift:160-161, 356-364`) — **ACCEPT**
- **Thực tế implement:** `IntroCloseButton(..., expands: false, action: dismiss)` bỏ `.frame(maxWidth: .infinity)` để co tự nhiên theo `.padding(.horizontal, Theme.Space.lg)` của `RaycastPrimaryButtonStyle`, không ép `minWidth: 136`.
- **Đánh giá thẩm mỹ:**
  - Brief gốc chỉ ghi `minWidth: 136` như tuỳ chọn ("nếu muốn cân đối"). Thực tế ở cả 4 biến thể `briefing.action.cta` (`"Let's Get Started"`, `"Bắt đầu ngay"`, `"Vào việc thôi"`), chiều rộng tự nhiên của nút đã nằm trong khoảng `~116–150 pt`, tương xứng hoặc rộng hơn nút `Next` (`minWidth: 112` + padding `32 pt` = `144 pt` tổng), không gây hụt thị giác ở footer và chừa rộng khoảng trống quanh cụm 4 chấm trang.

### 4. Câu hỏi ngỏ của Developer — Khoảng trống dọc ở trang 2–4 (và Hero) — **FIX**
- **Quan sát từ code hiện tại (`IntroView.swift:45-98`):**
  Trong cửa sổ `560 × 620 pt` (trừ titlebar `~28 pt` và `Theme.Space.xl` `48 pt` còn `~544 pt` hữu dụng), `mark` (`88 pt`) đang neo cố định trên đỉnh ngoài `stage`, còn `page` được căn giữa trong `stage` (`~388 pt`) bằng cặp `Spacer(minLength: 0)`:
  - **Trang 2–4 (thẻ bước `~260 pt`):** `Spacer` trên và dưới mỗi bên `~64 pt` → khoảng cách thị giác thực tế là **`18.5 pt` trên đầu vịt — `98.5 pt` giữa vịt và thẻ — `80 pt` dưới thẻ tới footer**. Khoảng hở giữa vịt và thẻ (`98.5 pt`) lớn hơn cả khoảng hở xuống footer (`80 pt`) và gấp >5× khoảng hở đỉnh (`18.5 pt`), làm `DuckMark` trông tách rời khỏi thẻ bước (đúng như Developer đã nhận xét).
  - **Trang 1 (Hero `~130 pt`):** `Spacer` trên và dưới mỗi bên `~129 pt` → khoảng hở giữa `DuckMark` và tiêu đề `"Welcome to Agent Duck"` lên tới **`~145 pt`**, phá liên kết nhân vật ↔ tiêu đề so với `IntroHeader` gốc (`12 pt`).

- **Spec FIX (chỉnh bố cục `IntroView.swift`, không đổi `IntroTourPages.swift` hay token):**
  Đưa `mark` vào bên trong khối được căn giữa của `stage` (nhưng **vẫn đứng ngoài `page`**, không mang `.id(currentPage)` và không mang `.transition(pageTransition)`), đồng thời giữ `.clipped()` trên `stage`:

  ```swift
  var body: some View {
      VStack(spacing: Theme.Space.lg) {
          stage
          footer
      }
      .padding(Theme.Space.xl)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Theme.Colors.canvas)
      .background(arrowKeys)
      .onAppear { shown = true }
  }

  private var stage: some View {
      GeometryReader { geo in
          ScrollView(.vertical, showsIndicators: false) {
              VStack(spacing: 0) {
                  Spacer(minLength: 0)
                  VStack(spacing: Theme.Space.lg) {
                      mark
                      page
                  }
                  Spacer(minLength: 0)
              }
              .frame(minHeight: geo.size.height)
          }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .clipped()
  }
  ```

- **Tại sao spec này giải quyết trọn vẹn mà không phát sinh tác dụng phụ:**
  1. **Tỉ lệ thị giác cân đối trên cả hai loại trang:**
     - Trang 1 (Hero): `mark` đứng cách tiêu đề đúng **`16 pt`** (`Theme.Space.lg`) — ăn khớp ngôn ngữ `IntroHeader`, cả khối `~234 pt` cân giữa cửa sổ (`~121 pt` trên / `~137 pt` dưới).
     - Trang 2–4 (Steps): `mark` đứng cách mép trên thẻ **`34.5 pt`** (`18.5 pt` nội khung + `16 pt` `Theme.Space.lg`), khoảng trống trên đỉnh mark (`~82.5 pt`) và dưới thẻ tới footer (`~80 pt`) cân xứng gần 1:1. Vịt và thẻ bước đọc thành một cụm thống nhất.
  2. **Không trượt trùng lặp khi lật trang:** `mark` nằm ngoài `page` nên chỉ `page` chạy `.transition(.asymmetric(...))` và bị cắt gọn ở biên `stage` (`.clipped()`); `mark` đứng yên theo trục X và chỉ scale/tilt/pulse/drift + trượt dọc rất êm theo `Theme.Motion.gentle` khi chuyển từ trang 1 sang trang 2 (còn giữa trang 2–3–4 gần như không dịch chuyển dọc vì chiều cao 3 thẻ tương đương).
  3. **Chống tràn trên màn hình thấp (720p) tốt hơn:** Khi `IntroWindowChrome.clampedSize` thu nhỏ cửa sổ, `mark` và `page` cuộn cùng nhau trong `ScrollView`, không chiếm cố định `88 + 16 = 104 pt` không cuộn ở đỉnh.
  4. **Giữ nguyên hoàn toàn `mark` (`.frame(width: 88, height: 88)`, `Pulse`, `Drift`, `tilt`, `scaleEffect`), `page`, `footer` và toàn bộ file `IntroTourPages.swift`.**

### 5. Kiểm tổng thể theo brief — **ACCEPT**
- **Animation & token (`Theme.Motion`):**
  - Chuyển trang cập nhật `direction` đồng bộ *trước* `withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion))` (`IntroView.swift:227-230`); `pageTransition` dùng `.asymmetric` move theo `direction` + `.opacity`.
  - `.id(currentPage)` reset `@State private var pageShown` qua từng trang; `IntroHeroPage` stagger `0, 1` + `AgentStamp` dùng `StampIn(from: 1.25, tilt: -6, delay: entranceDelay(2))`; `IntroStepPage` stagger `0` (pill + badge với `scaleEffect 0.82 → 1` `bouncy`), `1` (title), `2` (desc).
  - Chấm trang active giãn `8 → 22 pt`, `scaleEffect(1.08)`, màu `Theme.Colors.primary` với `Theme.Motion.bouncy`; vùng chạm `20 × 24 pt`, `.contentShape(Rectangle())`, `.buttonStyle(.plain)`, spacing `Theme.Space.xs` (`4 pt` giữa các vùng chạm).
  - `DuckMark` dùng `Pulse(amount: 0.10)`, `Drift(amount: 5)` cộng đơn điệu `+= 1` trong `withAnimation(bouncy)` và `markTilt` `0° / -3° / +3° / 0°` (`bouncy`).
  - Nút Quay lại dùng `Theme.Motion.micro`; chuyển Tiếp theo ↔ CTA dùng `Theme.Motion.snappy` + `.transition(.opacity)`.
- **Nhánh Reduce Motion:**
  - Chuyển trang rút về `.opacity` với `Theme.Motion.fade` (`0.15s`), bỏ `.move`.
  - `Staggered`, `StampIn`, `badge` (`scaleEffect` giữ `1`), `pageDots` (`scaleEffect` giữ `1`), `mark` (`markTilt = 0`, bỏ `Pulse`/`Drift`, scale dùng `fade`), `backButton`/`primaryAction` đều rút về `Theme.Motion.fade`.
- **Contrast & Accessibility:**
  - Chấm trang viết gọn trên 1 dòng `.fill(index == currentPage ? Theme.Colors.primary : Theme.Colors.ash.opacity(0.55))` (`IntroView.swift:191`) → giữ đúng token của brief và qua gate `ContrastTests.testLowContrastTokensAreNotUsedAsForeground` (`Tests/ContrastTests.swift:267`).
  - Pill dùng `Theme.Colors.primaryText` trên `Theme.Colors.primary.opacity(0.14)`; chữ thẻ bước dùng `Theme.Colors.ink` / `Theme.Colors.body` trên `Theme.Colors.surface`.
  - Chấm trang đủ `.accessibilityLabel` (`briefing.page.dot`) và `.accessibilityAddTraits(.isSelected)`; các tiêu đề trang có `.accessibilityAddTraits(.isHeader)`; `Announcer.say` đọc `"Page n of 4. <tiêu đề trang>"`.
- **`WhatsNewView` không đổi:**
  - `IntroHeader`, `IntroItemCard`, `Staggered`, `IntroWindowChrome` giữ nguyên; `IntroCloseButton` chỉ thêm `var expands: Bool = true` nên `WhatsNewView` render không đổi 1 pixel.
- **Copy keys (`copy.json` & 4 bảng `.strings`):**
  - 10 key `briefing.*` cũ giữ nguyên 100% (`git show` của `copy.json` là `+40 -0` dòng).
  - 4 key mới (`briefing.page.next/back/step/dot`) khớp chính xác bảng của brief ở cả 4 biến thể (`Standard/Agent × EN/VI`), giữ đúng tham số `%d`.

---

## Nhận xét tổng thể

Triển khai ở `be65fa8c` bám rất sát thiết kế gốc: chuyển đổi mượt toàn bộ token motion, nhánh Reduce Motion, tương phản, điều hướng bàn phím/VoiceOver và bảo toàn nguyên vẹn `WhatsNewView` cùng bộ copy cũ. Ba điểm lệch chủ đích của Developer (clamp phím mũi tên, scale trong khung `88 × 88`, natural width CTA) đều có lý do kỹ thuật/thị giác thuyết phục và đều **ACCEPT**. Chỉ cần áp **1 fix nhỏ duy nhất** ở Mục 4 (đưa `mark` vào trong khối căn giữa của `stage` trong `IntroView.swift`) để `DuckMark` gắn kết với tiêu đề Hero và thẻ bước thay vì bị treo lệch lên đỉnh cửa sổ.
