# Audit UI Onboarding Rework (ADR-0007)

**Ngày:** 2026-12-12  
**Vai trò:** Designer (read-only audit)  
**Đối tượng kiểm:** Commits `5c60f3c`, `24fb5c3`, `000259a`  
**Brief đối chiếu:** [designer-261212-1910-onboard-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261212-1910-onboard-brief.md)  
**Kế hoạch:** [plan.md](/Users/merlindumbledore/Projects/Vibeduck/plans/261212-1905-onboard-rework/plan.md)  
**Report Developer:** [developer-261212-1910-onboard-phase23.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261212-1910-onboard-phase23.md)

---

## 1. Tổng kết & Verdict

**Verdict tổng: `FIX_SMALL`**

Code implement rất sát brief ở cấu trúc 4 bước, 3 trạng thái dòng `engine`, progressive disclosure 4 chặng dòng `signing`, hệ thống token/contrast WCAG AA, motion 150 ms fade, copy 562 key và clean-room (0 dấu vết đối thủ). Tuy nhiên có **1 lỗi VoiceOver thực tế (F1)** cần PM sửa nhỏ (1–3 dòng) để khối chẩn đoán lỗi engine đọc được khi duyệt focus, kèm **2 điểm layout thực tế (F2, F3)** đã đo đạc cụ thể từ font hệ thống macOS để PM chốt.

---

## 2. Danh sách Findings (`F1..F4`)

### F1 — Medium (Accessibility / VoiceOver): `.accessibilityLabel(engineLabel)` gắn vô điều kiện lên `Button` làm VoiceOver nuốt mất khối chẩn đoán `diagnostic` khi dòng `engine` mở ở trạng thái lỗi

- **Bằng chứng:**
  - [SetupView.swift:191-194](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L191-L194): `if step == .engine { headerButton(...).accessibilityLabel(engineLabel).accessibilityValue(engineValue) }`
  - [SetupView.swift:200-222](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L200-L222): `headerButton` là một `Button` bọc cả `extra(step, open: open, done: done)` bên trong `label`.
  - [SetupView.swift:247-271](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L247-L271): `diagnostic(_ readiness:)` có `.accessibilityElement(children: .combine)` nằm trong `extra`, tức là con bên trong `Button`.
  - [SetupView.swift:575-578](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L575-L578): `engineLabel` chỉ chứa `setup.step.engine.title` + `setup.step.engine.desc`.
  - Đối chiếu [designer-261212-1910-onboard-brief.md:232-241](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261212-1910-onboard-brief.md#L232-L241): brief quy định `engineLabel` cho trạng thái *khi chưa lỗi*, còn khi mở lỗi khối chẩn đoán phải đọc liền mạch trong `stepHeader`.
- **Hệ quả:** Trong SwiftUI, gắn `.accessibilityLabel(...)` trực tiếp lên `Button` sẽ ghi đè toàn bộ nhãn tổng hợp từ các view con bên trong `Button`. Dù `Announcer.say(...)` ([SetupView.swift:592-596](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L592-L596)) có phát thông báo một lần lúc `readiness` đổi từ `nil` sang lỗi, khi người dùng VoiceOver điều hướng qua hàng 1 ở trạng thái mở lỗi, VoiceOver chỉ đọc tiêu đề, mô tả và value `"Cần cài lại"` — hoàn toàn không đọc nguyên nhân cụ thể (`Thiếu engine...` / `Host template Safari...`) và câu trấn an.
- **Cách sửa đề xuất:** Trong `engineLabel` ([SetupView.swift:575-578](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L575-L578)) hoặc ở nhánh `step == .engine` ([SetupView.swift:191-194](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L191-L194)), khi `open`, có `let readiness = flow.readiness`, `!readiness.isReady`, nối thêm `copy(Self.diagnosticKey(readiness), mode: mode)` và `copy("setup.engine.diag.reassurance", mode: mode)` vào `.accessibilityLabel`.

---

### F2 — Low (Layout & Height Budget): Ngân sách `210 pt` trong brief lạc quan hơn thực tế ở `minHeight: 600`; trạng thái Engine Đỏ và Agent Signing B vượt nhẹ `600 pt` nên `ScrollView` kích hoạt sớm

- **Bằng chứng:**
  - [SetupView.swift:63-79](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L63-L79), [SetupView.swift:160-182](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L160-L182), [SetupView.swift:247-299](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L247-L299), [SetupView.swift:367-391](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L367-L391).
  - Đối chiếu [designer-261212-1910-onboard-brief.md:100-124](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261212-1910-onboard-brief.md#L100-L124) và rủi ro chưa kiểm trong [developer-261212-1910-onboard-phase23.md:181-183](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261212-1910-onboard-phase23.md#L181-L183).
- **Đối chiếu số đo thật bằng font SF Pro macOS (`Theme.Font`, khung `maxWidth: 480`, nội dung dòng `448 pt`, có Chromium browser):**
  1. **Khung cố định:** padding `Theme.Space.xl` trên/dưới (`48 pt`) + khoảng hở `checklist` `Theme.Space.lg` (`32 pt`) = `80 pt`. `header` = `60 pt` (Standard) hoặc `85 pt` (Agent). `actions` thường = `36 pt` (có `certificateError` 4 dòng = `152 pt`).
  2. **3 dòng thu gọn (`engine`, `diskAccess`, `storeButton`):** brief ước lượng `3 × ~60 = ~180 pt`, thực tế mỗi dòng có `title` (1 dòng `17 pt`) + `desc` (2 dòng `30 pt`) + `padding` (`24 pt`) + `spacing` (`4 pt`) = `75 pt` → tổng cộng 3 hairline = **`228 pt`** (cao hơn brief `+48 pt`). Nếu `engine` mở và `signing` thu gọn (desc 3 dòng = `90 pt`), 3 dòng thu gọn = **`243 pt`** (`+63 pt`).
  3. **Ngân sách còn lại cho dòng mở tại `minHeight: 600`:** **`196 pt`** (Standard) và **`171 pt`** (Agent) — hẹp hơn con số `210 pt` trong brief `14–39 pt`.
  4. **Chiều cao thực tế từng trạng thái (tiếng Việt):**

| Trạng thái (có Chromium) | Bố cục dòng mở | Cao dòng mở | Tổng chiều cao (Standard) | Tổng chiều cao (Agent) | So với `minHeight: 600` |
|---|---|---|---|---|---|
| Signing A — `.notInstalled` (`"Tải Xcode"`, pill `84.2 pt`) | Ngang | `124 pt` | `528 pt` | `553 pt` | Vừa (dư `72` / `47 pt`) |
| Signing A — `.notSelected` (`"Trỏ macOS tới Xcode"`, pill `154.2 pt`) | Ngang (sát ngưỡng `156 pt`) | `139 pt` | `543 pt` | `568 pt` | Vừa (dư `57` / `32 pt`) |
| Signing A — `.setupIncomplete` (`"Hoàn tất thiết lập Xcode"`, pill `173.6 pt`) | **Rơi dọc** (`> 156 pt`) | `143 pt` | `547 pt` | `572 pt` | Vừa (dư `53` / `28 pt`) |
| Signing B — `.signIn` (`"Đăng nhập Xcode"`, pill `133.7 pt`) | Ngang (`desc` 4 dòng, `hint` 2 dòng, `codeBlock`) | `174 pt` | `578 pt` | **`603 pt`** | Standard vừa; **Agent vượt `3 pt`** |
| Signing C — `.certificate` không lỗi (`"Tạo chứng chỉ"`, pill `110.4 pt`) | Ngang (`desc` 3 dòng, `auto_hint` 3 dòng) | `139 pt` | `543 pt` | `568 pt` | Vừa (dư `57` / `32 pt`) |
| Signing C — `.certificate` có `certificateError` 4 dòng | Ngang + error `152 pt` | `139 pt` | **`659 pt`** | **`684 pt`** | Cuộn qua `ScrollView` (đúng thiết kế) |
| Engine Đỏ (mở, pill `136.8 pt`, `diag` 3+3 dòng) | Ngang | `187 pt` | **`606 pt`** | **`631 pt`** | **Vượt `6 pt` (Standard) / `31 pt` (Agent)** |

- **Đánh giá rủi ro:** Nhờ đã có `ScrollView(.vertical)` + `.scrollBounceBehavior(.basedOnSize)` ([SetupView.swift:63-77](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L63-L77)), **không trạng thái nào bị cắt nút primary/skip**, và các trạng thái `ViewThatFits` rơi dọc (`173.6 pt` `"Hoàn tất thiết lập Xcode"` hay `162.0 pt` `"Cập nhật thùng Xcode"`) đều vừa gọn dưới `600 pt`. Chỉ riêng 2 trường hợp (Engine Đỏ và Agent Signing B) sẽ xuất hiện thanh cuộn nhẹ `3–31 pt` ở `minHeight: 600` thay vì ẩn hoàn toàn như giả định trong brief.
- **Cách sửa đề xuất:** Không bắt buộc đổi nếu chấp nhận thanh cuộn nhẹ ở trường hợp lỗi/Agent; nếu muốn giữ `≤ 600 pt` không cuộn cho cả Engine Đỏ và Agent Signing B, tăng `.frame(minWidth: 540, minHeight: 640)` ở [SetupView.swift:79](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L79) (giữ an toàn cho mọi biến thể tiếng Việt).

---

### F3 — Low (Layout Regression nhỏ): `ScrollView` căn nội dung lên sát mép trên (top-aligned) thay vì căn giữa dọc ở `SetupWelcome` và màn ngắn

- **Bằng chứng:** [SetupView.swift:63-77](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L63-L77) so với commit trước `24fb5c3` (vốn đặt `Group` trực tiếp trong `ZStack`).
- **Giải thích:** Trong `ZStack` trước đây, `SetupWelcome` (~260–460 pt tuỳ số `ways`) hoặc checklist máy không có Chromium (~450 pt) được căn giữa dọc trong cửa sổ `600+ pt`. Khi chuyển vào `ScrollView(.vertical)` mà chỉ có `.frame(maxWidth: .infinity)`, `ScrollView` neo nội dung ở `y = 0` (đỉnh cửa sổ), để khoảng trống lớn bên dưới khi cửa sổ cao hơn nội dung.
- **Cách sửa đề xuất:** Bọc `ScrollView` bằng `GeometryReader` và gắn `.frame(minHeight: geo.size.height)` cho nội dung bên trong `ScrollView` để vừa giữ căn giữa dọc khi `contentHeight < windowHeight`, vừa cuộn mượt khi vượt.

---

### F4 — Info (Copy Polish): Lệch nhẹ chính tả dấu thanh `"Tùy chọn"` vs `"tuỳ chọn"`

- **Bằng chứng:** [copy-onboarding.json:75](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json#L75) và [:465](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json#L465) viết `"Tùy chọn"`, trong khi [copy-settings.json:115](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L115) và [:119](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L119) viết `"ký paid là tuỳ chọn"`.
- **Cách sửa đề xuất:** Thống nhất một quy ước dấu thanh (ví dụ `"tùy chọn"` ở `copy-settings.json:115, 119`) và chạy `python3 -I scripts/gen-copy.py`.

---

## 3. Đối chiếu từng mục với Brief & Kiểm tra Regression

### 3.1. So từng mục Brief với Code

| Hạng mục Brief | Trạng thái | Bằng chứng file:dòng |
|---|---|---|
| Header bỏ `setup.header.cost`, giữ title / agent badge / subtitle mới | **Khớp** | [SetupView.swift:124-143](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L124-L143) |
| Dòng `engine` (a) đang check: `StepBadge` số `1`, `ProgressView` `height: 26` + `accessibilityHidden`, `primary` disabled `"Đang kiểm tra…"` | **Khớp** | [SetupView.swift:309-315](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L309-L315), [:427-436](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L427-L436), [:659-665](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L659-L665) |
| Dòng `engine` (b) xanh: `StepBadge` checkmark `accentGreen`, `StatusPill` `"Sẵn sàng"` không nút hành động, `primary` `"Tiếp tục"` | **Khớp** | [SetupView.swift:316-317](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L316-L317), [:360-363](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L360-L363), [:437-439](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L437-L439), [:647-652](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L647-L652) |
| Dòng `engine` (c) đỏ: `StepBadge` xmark `accentRedText` + viền `accentRed` + nền `accentRed.opacity(0.10)`; khối chẩn đoán nền `surfaceElevated` + viền `accentRed.opacity(0.35)` chỉ hiện khi `open`; CTA `"Cài lại Agent Duck"` mở `VibeduckLinks.troubleshooting`; `"Để sau"` luôn hiện | **Khớp** | [SetupView.swift:230-271](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L230-L271), [:318-325](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L318-L325), [:371-374](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L371-L374), [:545-547](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L545-L547), [:602-610](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L602-L610), [:653-658](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L653-L658) |
| Dòng `signing` gộp 4 chặng A/B/C/D, bỏ `blocked`/`later_note`, giữ `certificateError` | **Khớp** | [SetupView.swift:44-54](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L44-L54), [:277-300](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L277-L300), [:326-343](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L326-L343), [:378-389](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L378-L389), [:459-481](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L459-L481) |
| `TagPill("Tuỳ chọn")` cho cả `storeButton` và `signing` | **Khớp** | [SetupView.swift:341-342](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L341-L342), [:351-352](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L351-L352) |
| Motion: chỉ dùng `Theme.Motion.pick(Theme.Motion.gentle, reduceMotion:)` (fade 150 ms) + `.transition(.opacity)` | **Khớp** | [SetupView.swift:26-28](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L26-L28), [:80-87](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L80-L87), [:232](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L232), [:237](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L237), [:388](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L388); [Tokens.swift:22-29](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift#L22-L29) |
| VoiceOver: `StepBadge` hidden, `ProgressView` hidden, `Announcer.say`, `accessibilityValue`/`Label` | **Có F1** | [SetupView.swift:103-105](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L103-L105), [:191-194](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L191-L194), [:252](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L252), [:315](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L315), [:575-596](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L575-L596), [:669](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L669) |

### 3.2. Kiểm regressions phần giữ nguyên

- **Màn `SetupWelcome`:** Giữ nguyên 3 cách (`drop`, `store`, `import`), `leadKey`, `waysCard`, nút `"Nhập từ trình duyệt"` (`finish(openImport: true)`), `"Để sau"` / `"Bắt đầu"` (`finish(openImport: false)`), animation `settled` với `reduceMotion` ([SetupView.swift:716-841](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L716-L841)). Chỉ bị ảnh hưởng căn lề dọc nhẹ do `ScrollView` (xem **F3**).
- **Dòng `diskAccess`:** Luật TCC (`check = ask`, chỉ re-check trong `refresh()` khi `blockedBrowsers != nil`, chỉ xuất hiện khi `browsersInstalled()` true) giữ nguyên hoàn toàn ([SetupFlow.swift:153-155](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L153-L155), [:199-200](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L199-L200), [:225](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L225), [:258-270](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L258-L270); [SetupView.swift:511-516](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L511-L516)).
- **Dòng `storeButton`:** Heartbeat `storeButtonReady()`, `refreshStoreButton()`, `storeButtonPromptSeen`, `StoreButton.openSafariSettings()` giữ nguyên ([SetupFlow.swift:126](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L126), [:198](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L198), [:277](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L277); [SetupView.swift:517-519](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L517-L519)).
- **`AdHocGuideSheet`:** Bấm `"Để sau"` trên bước `.signing` mở `AdHocGuideSheet(dismissKey: "setup.action.skip")` và gọi `flow.next()` khi đóng ([SetupView.swift:106-111](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L106-L111), [:406-412](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L406-L412)).
- **`startIfFreshInstall` & `finish(openImport:)`:** Giữ nguyên logic fresh-only và hẹn `IntroWindow.showIfDue()` sau `0.6s` ([SetupFlow.swift:113-147](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L113-L147)).

---

## 4. Copy & Ngưỡng `ViewThatFits` (`156 pt`)

- **Bảng copy:**
  - **14 key mới** trong [copy-onboarding.json:352-491](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json#L352-L491) khớp 100% EN/VI (cả `standard` và `agent`) theo brief.
  - **10 key chết** (`setup.header.cost`, `setup.step.xcode.*`, `setup.step.account.*`, `setup.account.blocked`, `setup.account.later_note`, `setup.account.signin_label`, `setup.account.cert_label`, `setup.code.certificate`) đã xoá sạch khỏi `copy.json`, `copy-onboarding.json`, và 4 file `.strings`; grep toàn repo cho `0` tham chiếu còn sót.
  - **2 subtitle viết lại:** `setup.header.subtitle` ([copy.json:712-720](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json#L712-L720)) và `settings.general.setup.subtitle` ([copy-settings.json:112-121](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L112-L121)) trung thực theo ADR-0007.
  - `python3 -I scripts/gen-copy.py --check` xác nhận `ok copy tables match the JSON (562 keys)`.
- **Độ rộng thực tế của CTA trong `PillButtonStyle` (`Theme.Font.button()` 13pt medium + `24 pt` padding ngang) so với ngưỡng rơi dọc `156 pt` (`448 - 280 - 12`):**
  - `"Tải Xcode"`: `84.2 pt` (ngang)
  - `"Cài lại Xcode"`: `104.0 pt` (ngang)
  - `"Tạo chứng chỉ"` / `"Đóng dấu giấy tờ"`: `110.4 pt` / `129.0 pt` (ngang)
  - `"Bật trong Safari"`: `121.1 pt` (ngang)
  - `"Cập nhật Xcode"` / `"Cập nhật thùng Xcode"`: `122.4 pt` (ngang) / **`162.0 pt` (rơi dọc ở Agent mode)**
  - `"Đăng nhập Xcode"`: `133.7 pt` (ngang)
  - `"Cài lại Agent Duck"` (VI) / `"Reinstall Agent Duck"` (EN): `136.8 pt` / `152.2 pt` (cùng vừa hàng ngang)
  - `"Cấp quyền truy cập"`: `144.6 pt` (ngang)
  - `"Trỏ macOS tới Xcode"`: `154.2 pt` (vừa sát `1.8 pt`, khi tăng cỡ chữ hệ thống sẽ rơi dọc sạch sẽ qua `ViewThatFits`)
  - `"Hoàn tất thiết lập Xcode"`: **`173.6 pt` (rơi dọc có chủ đích, tổng cao cửa sổ `547 pt` / `572 pt` < `600 pt`)**
  - `"Mở Quyền truy cập toàn bộ ổ đĩa"`: **`225.9 pt` (rơi dọc, giữ nguyên từ trước)**

---

## 5. Token & Contrast Audit

- **Không có token mới nào được tạo:** `Sources/Theme.swift` và [Tokens.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift) không thay đổi. Mọi màu mới trong [SetupView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift) lấy trực tiếp từ `Theme.Colors` (không dùng `ash` hay `accentYellow` làm foreground).
- **Kiểm chứng lại toán học bằng [Contrast.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Contrast.swift) trên bảng hex của `Theme.swift`:**
  - `primaryText` trên `primary` 6% trên `surface`/`surfaceCard`: `7.95:1` / `6.64:1` (Light), `7.31:1` / `5.82:1` (Dark) — dùng đúng ở [SetupView.swift:209](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L209).
  - `accentRedText` trên `surfaceElevated` (chẩn đoán lỗi dòng 1): `4.82:1` (Light), `5.43:1` (Dark) — dùng đúng ở [SetupView.swift:256, 267](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L256-L267).
  - `body` trên `surfaceElevated` (lời trấn an dòng 2 & `codeBlock`): `9.97:1` (Light), `9.67:1` (Dark) — dùng đúng ở [SetupView.swift:260, 267](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L260-L267) và [:396, :400](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L396-L400).
  - Icon `accentRed` trên `surfaceElevated`: `3.44:1` (Light), `4.93:1` (Dark) — dùng đúng ở [SetupView.swift:251](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L251).
  - `StepBadge` lỗi: vòng tròn `accentRed` `3.02:1` / `4.02:1`, icon `xmark` `accentRedText` `3.79:1` / `3.94:1` — dùng đúng ở [SetupView.swift:654-658](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L654-L658).
  - `onPrimary` trên `primary`: `5.58:1` (Light), `6.53:1` (Dark).

---

## 6. Kết luận từng Acceptance Criterion (AC 1, 3, 4, 5, 7)

- **AC 1 (Bộ bước mới):** **ĐẠT** — `Step` = `engine → diskAccess (điều kiện) → storeButton → signing` ([SetupFlow.swift:13-23](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L13-L23), [:153-155](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift#L153-L155)).
- **AC 3 (Bước signing gộp):** **ĐẠT** — 1 dòng `"Ký paid"` + `TagPill("Tùy chọn")`, progressive disclosure A/B/C/D, chi phí đưa từ header vào `signing`, `"Để sau"` mở `AdHocGuideSheet`, `isDone = account == .signedIn`.
- **AC 4 (Không regression hành vi cũ):** **ĐẠT (với F3 nhỏ)** — giữ nguyên `startIfFreshInstall`, `finish(openImport:)`, `storeButtonPromptSeen`, TCC `diskAccess`, heartbeat `storeButton`, `SetupWelcome`, `AdHocGuideSheet`; chỉ có `SetupWelcome`/màn ngắn bị neo đỉnh thay vì căn giữa dọc do `ScrollView` (F3).
- **AC 5 (Localization hai pipeline đồng bộ):** **ĐẠT** — 14 key mới + xoá 10 key chết + 2 subtitle cập nhật; `gen-copy.py --check` khớp 562 key, 0 tham chiếu key cũ.
- **AC 7 (Designer audit):** **ĐẠT CÓ ĐIỀU KIỆN (`FIX_SMALL`)** — token, contrast AA, reduce-motion 150 ms fade và pattern checklist đạt hoàn toàn; cần fix **F1** (VoiceOver đọc được khối `diagnostic` khi dòng `engine` mở ở trạng thái lỗi).

---

Status: DONE
Summary: Hoàn thành audit UI onboarding rework (commits 5c60f3c, 24fb5c3, 000259a) theo brief và đo kích thước thật trên macOS; verdict FIX_SMALL do 1 lỗi VoiceOver (F1: accessibilityLabel đè mất khối chẩn đoán khi mở dòng engine lỗi) kèm số đo cụ thể cho ngân sách chiều cao minHeight 600 (F2, F3) và chính tả dấu thanh (F4).
Concerns/Blockers: F1 cần PM sửa nhỏ (1–3 dòng) ở SetupView.swift trước khi ship; các trường hợp vượt 600 pt ở F2 (Engine Đỏ vượt 6–31 pt, Agent Signing B vượt 3 pt) đã có ScrollView bảo vệ không cắt nút.
