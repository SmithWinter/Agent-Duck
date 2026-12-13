# Developer report — tour 4 trang cho cửa sổ Welcome

- **Ngày:** 2026-12-13
- **Vai trò:** Developer (được sửa code, không push)
- **Spec:** `plans/reports/designer-261213-1803-intro-paged-tour-brief.md`
- **Commit local:** `be65fa8c` — `feat(intro): turn the welcome window into a four-page tour` (chưa push)
- **Diff:** 9 file, 462 dòng thêm, 52 dòng bớt

## Đã làm theo brief

1. **`Sources/Features/Intro/IntroView.swift`** — `IntroView` thành tour 4 trang:
   tầng trên là `DuckMark(look: .followMode, size: 88)` cố định (88 pt ở trang 1, thu
   còn 52 pt ở trang bước bằng `scaleEffect(0.58)`, nghiêng 0/-3/+3/0 độ, `Pulse`
   và `Drift` cộng một nhịp mỗi lần lật trang); tầng giữa là khung trang
   (`GeometryReader` + `ScrollView` ẩn thanh cuộn, `.clipped()`), chuyển trang bằng
   `.transition(.asymmetric(...))` trượt + mờ theo `direction` với
   `Theme.Motion.gentle`, trang mang `.id(currentPage)` nên mỗi lần vào lại chạy
   stagger từ đầu; tầng dưới là footer cố định: nút Quay lại (opacity 0 + disabled +
   accessibilityHidden ở trang 1), 4 chấm trang bấm được, nút Tiếp theo (trang 1–3) /
   `IntroCloseButton` "Bắt đầu ngay" (`expands: false`, trang 4). Bàn phím: Enter =
   Tiếp theo/đóng, ←/→ = lùi/tiến qua hai nút ẩn trong `.background`, Esc = đóng qua
   nút ẩn `.cancelAction`. `goTo` đặt `direction` trước `withAnimation`, clamp
   `0...3`, cộng `markPulse`/`markDrift` trong `withAnimation(bouncy)` và phát
   `Announcer.say` đọc "Page n of 4" + tiêu đề trang.
2. **`Sources/Features/Intro/IntroTourPages.swift`** (file mới): `PageDirection`,
   `IntroHeroPage` (tiêu đề `displayLG` + `.heading()`, phụ đề `body`, `AgentStamp`
   với `StampIn(from: 1.25, tilt: -6)` ở agent mode) và `IntroStepPage` (pill
   "Step n of 3" nền `primary` 14%, badge `n.circle.fill` 40 pt + `glowRing(56, 0.16)`
   với `scaleEffect 0.82 → 1` bằng `bouncy`, tiêu đề `headingLG`, mô tả `body` màu
   `body`, cả khối trên nền `surface` + viền `hairline` bo `Radius.lg`).
3. **`IntroCloseButton`** thêm đúng một tham số `var expands: Bool = true`; giá trị
   mặc định giữ nguyên `.frame(maxWidth: .infinity)` nên `WhatsNewView` không đổi.
4. **`IntroHeader`, `IntroItemCard`, `Staggered`, `IntroWindowChrome`,
   `WhatsNewView`, `IntroWindow`/`IntroDecision`/`IntroRecords`, kích thước 560×620**
   không sửa.
5. **`Resources/Localization/copy/copy.json`**: thêm đúng 4 key `briefing.page.next/
   back/step/dot`, mỗi key đủ 4 biến thể theo đúng bảng của brief; 10 key
   `briefing.*` cũ không đổi một ký tự (`git diff` của file là 40 dòng thêm, 0 dòng
   xoá).
6. **`docs/features/intro.md`**: mục Welcome mô tả tour 4 trang, bảng file thêm dòng
   `IntroTourPages.swift`, toàn bộ số dòng tham chiếu được cập nhật, mục kiểm chứng
   thêm bước 3 và đổi kỳ vọng `gen-copy` 562 → 566 key.

## Chỗ lệch brief (và lý do)

1. **Hai nút mũi tên không `.disabled` ở hai đầu** — brief ghi "disabled khi
   currentPage == 0/3". Mình để luôn bật và dựa vào clamp trong `goTo` (target
   `== currentPage` thì return), vì một `Button` ẩn bị disable có thể thôi nhận
   `keyboardShortcut`, tức mất luôn phím thay vì chỉ chặn ở đầu mút. Hành vi nhìn
   thấy giống hệt brief: → ở trang 4 không đóng cửa sổ, ← ở trang 1 không làm gì.
2. **Nút CTA cuối (`expands: false`) không thêm `.frame(minWidth: 136)`** — brief
   ghi "kèm nếu muốn cân đối"; nhãn "Let's Get Started" đã rộng hơn nút Tiếp theo
   (`minWidth: 112`) nên để nhãn tự co, không thêm số đo không cần thiết.
3. **`DuckMark` giữ khung bố cục 88×88 ở mọi trang**, thu nhỏ bằng `scaleEffect`
   (brief ghi "khung 52×52 ở trang 2–4"). Animate `frame` gây nhảy layout; scale
   cho đúng hình ảnh brief yêu cầu mà không rung.
4. **Vùng trang dùng `GeometryReader` + `ScrollView`** thay vì `ViewThatFits`:
   `ScrollView` cần `minHeight` bằng chiều cao khung để vẫn căn giữa khi thiếu chỗ;
   `ViewThatFits` sẽ dựng hai bản của cùng một trang và làm transition nhập nhằng.
5. **Dòng gán màu chấm trang viết trên một dòng**
   (`Capsule().fill(index == currentPage ? ... : Theme.Colors.ash.opacity(0.55))`) —
   `ContrastTests.testLowContrastTokensAreNotUsedAsForeground` đọc source theo dòng
   và chỉ bỏ qua `ash` khi thấy `.fill(`/`.strokeBorder(`/`.background(` cùng dòng.
6. **Thông báo VoiceOver** ghép "Page n of 4" + tiêu đề trang bằng `.joined(". ")`,
   brief chỉ nói "đọc số trang + tiêu đề trang mới".

## Kiểm chứng

| Lệnh | Kết quả |
|---|---|
| `python3 -I scripts/gen-copy.py` | `ok …Copy.strings (566 keys)` × 4 bảng (en/vi × Copy/CopyAgent) |
| `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (566 keys)` |
| `bash scripts/test.sh` | 8 bước xanh: `** TEST SUCCEEDED **`, `Executed 1066 tests, with 0 failures`; localization literals: 431 literal `copy()` / 566 key khớp; `all green` |

Lượt chạy đầy đủ đầu tiên đỏ ở `ContrastTests` vì chấm trang dùng
`Theme.Colors.ash` tách dòng khỏi `.fill(`; sửa cách viết (mục 5 ở trên) rồi
`ContrastTests` xanh, sau đó chạy lại toàn bộ `scripts/test.sh` và xanh.

Kiểm tra giao diện bằng tay trên build Debug (`.build/test-dd`, macOS 27.3): mở
cửa sổ qua Help → "Welcome Tour…", chụp từng trang. Trang 1 ra tiêu đề + phụ đề
WHY, nút Quay lại ẩn, chấm 1 active; trang 2 ra pill "Step 1 of 3" + badge 1 + tiêu
đề/mô tả bước 1, Quay lại hiện, chấm 2 active; trang 4 ra pill "Step 3 of 3",
"Back" và "Let's Get Started". Bấm chấm trang nhảy đúng trang; bấm "Let's Get
Started" đóng cửa sổ và app vẫn chạy; `AXEnabled` của "Next" là `true` (nút trông
nhạt vì cửa sổ không phải cửa sổ key trong lúc chụp, không phải bị disable).
Ảnh chụp để ở `/tmp/tour-page1.png`, `/tmp/tour-page2.png` (ngoài repo).

## Ghi chú vận hành

- Khi kiểm tra giao diện, một tiến trình Debug cũ của chính repo (pid 2357, từ
  phiên trước) còn chạy và chiếm cửa sổ; mình đã `kill` đúng tiến trình đó, không
  đụng app đang cài ở `/Applications/Agent Duck.app`.
- Một lần click theo toạ độ để chọn chấm trang rơi vào cửa sổ Safari phía sau
  (một phần tử group của trang YouTube đang mở); không thay đổi dữ liệu, và từ đó
  mình chuyển sang bấm qua accessibility (`AXPress`).

## Câu hỏi còn mở

- Khoảng trống dọc giữa DuckMark và thẻ bước (mark neo trên, thẻ căn giữa phần còn
  lại) trông thoáng hơn mock; nếu Designer muốn cụm mark + thẻ căn giữa như một
  khối thì cần đổi bố cục tầng giữa, mình để nguyên theo brief hiện tại.

Status: DONE_WITH_CONCERNS
Summary: Đã biến cửa sổ Welcome thành tour 4 trang đúng brief (thêm `IntroTourPages.swift`, `expands` cho `IntroCloseButton`, 4 key copy mới, cập nhật `docs/features/intro.md`), commit local `be65fa8c`, `scripts/test.sh` xanh 1066 test.
Concerns/Blockers: Ba chỗ lệch brief có chủ đích (mũi tên dùng clamp thay `.disabled`, mark thu nhỏ bằng scale thay frame 52, CTA không thêm `minWidth: 136`); bố cục dọc của trang bước còn nhiều khoảng trống phía trên — cần Designer xác nhận nếu muốn căn giữa cả cụm.
