# Design Brief: Cập nhật nội dung & trình tự WHY → HOW cho cửa sổ Welcome (`IntroView`)

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only với code)
- **Phạm vi:** Cửa sổ Welcome / Mission Briefing (`Sources/Features/Intro/IntroView.swift`, `Resources/Localization/copy/copy.json`)
- **Tham chiếu đã đọc:**
  - `Sources/Features/Intro/IntroView.swift`
  - `Sources/Features/Intro/WhatsNewView.swift`
  - `Sources/Design/Tokens.swift` & `Sources/Theme.swift`
  - `Resources/Localization/copy/copy.json` (`briefing.*`, `main.drop.idle.*`, `main.import.button`)
  - `Resources/Localization/copy/copy-onboarding.json`, `copy-main.json`, `copy-sheets.json`, `copy-whatsnew.json`
  - `plans/261106-2105-v170-ui-ux-redesign/design/mockups/briefing-welcome-std-en.html` & `briefing-mission-agent-vi.html`
  - `docs/user-guide/convert-extension.md` & `docs/user-guide/cai-dat-va-lan-chay-dau.md`

---

## 1. Mục tiêu thiết kế

Khắc phục phản hồi *"Hướng dẫn sử dụng còn quá sơ sài, chưa nói rõ tại sao người dùng nên sử dụng và sử dụng như thế nào"* bằng cách biến `IntroView` từ danh sách 3 tính năng rời rạc thành cấu trúc **WHY → HOW (3 bước tuần tự)**:

1. **WHY (`briefing.header.subtitle`):** Nêu trúng vấn đề (đa số extension chỉ phát hành cho Chrome, Safari không cài trực tiếp được) và lời hứa của Agent Duck (chuyển ngay trên máy, giữ nguyên cài đặt, không cần lập trình).
2. **HOW (`briefing.item1–3`):** Trình bày đúng luồng sử dụng thật từ chọn nguồn → chuyển đổi/ký/cài tự động → bật trong Safari & theo dõi sức khoẻ 30 ngày, vẫn bảo toàn toàn bộ 3 thông tin cốt lõi cũ (`.crx`/`.zip`/`.xpi`/thư mục; `Chrome, Brave, Arc, Edge, Vivaldi & Opera` kèm cài đặt; cảnh báo chứng chỉ trước 30 ngày).

---

## 2. Bảng copy đề xuất (4 biến thể mỗi key)

> **Kiểm tra độ dài & khớp chuỗi UI:**
> - Khung nội dung `IntroHeader` rộng `560 - 2×24 = 512 pt` ở font `Theme.Font.body()` (14pt regular). Các chuỗi `briefing.header.subtitle` giữ ở mức **129–137 ký tự** để luôn nằm gọn trong **tối đa 2 dòng**.
> - Khung chữ trong `IntroItemCard` rộng `512 - 2×16 (padding) - 26 (icon) - 12 (spacing) = 442 pt` ở font `Theme.Font.bodyStrong()` (14pt medium) và `Theme.Font.caption()` (12pt regular). Tiêu đề giữ **1 dòng** (24–36 ký tự), mô tả giữ **2–3 dòng** (141–166 ký tự) để cả 3 bước nằm vừa trong cửa sổ `560×620` mà không cần cuộn ở scale chuẩn (vẫn giữ `ScrollView` làm lưới an toàn).
> - Tên thẻ thả trích nguyên văn từ `main.drop.idle.title` trong `copy.json`.

### 2.1. Các key thay đổi nội dung

| Key | Standard VI | Standard EN | Agent VI | Agent EN |
|---|---|---|---|---|
| `briefing.header.subtitle` | Đa số extension chỉ có cho Chrome, không cài thẳng vào Safari. Agent Duck chuyển ngay trên máy, giữ nguyên cài đặt, không cần lập trình. | Most extensions only ship for Chrome, not Safari. Agent Duck converts them right on your Mac, settings intact—no coding needed. | Extension hay toàn kẹt bên Chromium, Safari lại đóng cửa. Mình tuồn về ngay trên máy bạn, giữ nguyên cài đặt—chẳng cần biết lập trình. | Chromium City hoards extensions while Safari locks the gate. I convert them right on your Mac, settings intact—no coding needed. |
| `briefing.item1.title` | Chọn hoặc nhập extension | Pick or import an extension | Đưa hàng vào hoặc đột kích | Drop the crate or raid a browser |
| `briefing.item1.desc` | Thả tệp .crx, .zip, .xpi hoặc thư mục vào thẻ "Chọn hoặc kéo thả extension", hoặc nhập thẳng từ Chrome, Brave, Arc, Edge, Vivaldi & Opera kèm nguyên vẹn cài đặt. | Drop .crx, .zip, .xpi, or a folder onto "Choose or drop an extension", or import straight from Chrome, Brave, Arc, Edge, Vivaldi & Opera with settings intact. | Thả .crx, .zip, .xpi hay thư mục vào ô "Thả hàng vào đây", hoặc kéo thẳng từ Chrome, Brave, Arc, Edge, Vivaldi & Opera kèm trọn cài đặt. | Toss .crx, .zip, .xpi, or a folder into "Drop the goods here", or pull straight from Chrome, Brave, Arc, Edge, Vivaldi & Opera, settings and all. |
| `briefing.item2.title` | Chuyển đổi, ký và cài tự động | Convert, sign, and install | Đóng gói, đóng dấu và bàn giao | Pack, stamp, and clear customs |
| `briefing.item2.desc` | Engine đóng gói sẵn chạy offline, không cần cài thêm gì. Agent Duck tự chuyển sang Safari Web Extension, ký bằng chứng chỉ Apple của bạn và cài đặt luôn. | The built-in engine runs offline with nothing else to install. Agent Duck packs the Safari Web Extension, signs it with your Apple certificate, and installs it. | Đồ nghề nằm sẵn trong app, chạy kín offline chẳng cần cài thêm gì. Mình tự chuyển đổi, đóng dấu bằng chứng chỉ Apple của bạn và cài gọn cho Safari. | The engine rides inside the app and runs offline—zero extra setup. I pack the Safari extension, stamp it with your Apple certificate, and drop it in place. |
| `briefing.item3.title` | Bật trong Safari & theo dõi liên tục | Enable in Safari & stay healthy | Cắm chốt ở Safari & canh chừng | Flip the switch & stay on watch |
| `briefing.item3.desc` | Mở Safari → Settings → Extensions để tích bật extension. Agent Duck chạy trên thanh menu, liên tục kiểm tra tình trạng và báo trước 30 ngày khi chứng chỉ sắp hết hạn. | Switch the extension on in Safari → Settings → Extensions. From the menu bar, Agent Duck monitors health continuously and alerts you 30 days before certificates expire. | Vào Safari → Settings → Extensions bật extension lên là xong. Mình túc trực trên thanh menu, canh chừng liên tục và báo trước 30 ngày trước khi chứng chỉ hết hạn. | Turn it on under Safari → Settings → Extensions. I stay posted in your menu bar, watching extension health and warning you 30 days before the papers expire. |

### 2.2. Các key giữ nguyên

| Key | Quyết định | Giá trị hiện tại (std vi / std en / agent vi / agent en) | Lý do |
|---|---|---|---|
| `briefing.window.title` | **Giữ nguyên** | `Chào mừng đến với Agent Duck` / `Welcome to Agent Duck` / `Hồ sơ nhiệm vụ` / `Mission Briefing` | Khớp với thanh menu (`menubar.menu.briefing`) và hệ quy chiếu cửa sổ giới thiệu của app. |
| `briefing.header.title` | **Giữ nguyên** | `Chào mừng đến với Agent Duck` / `Welcome to Agent Duck` / `Phổ biến nhiệm vụ` / `Mission Briefing` | Câu chào/tiêu đề mở màn đã rõ nghĩa; phần WHY đi ngay dưới ở `briefing.header.subtitle`. |
| `briefing.action.cta` | **Giữ nguyên** | `Bắt đầu ngay` / `Let's Get Started` / `Vào việc thôi` / `Let's Get Started` | Nút hành động đóng briefing để bắt đầu thực hiện Bước 1 ở cửa sổ chính đã khớp hoàn toàn với luồng mới. |

---

## 3. Layout Note cho `IntroView.swift`

### 3.1. Quyết định đánh số bước (SF Symbol)
- **Đề xuất:** Đổi 3 symbol trong `IntroView.items` từ bộ biểu tượng tính năng (`shippingbox.fill`, `building.2.fill`, `shield.lefthalf.filled`) sang bộ số thứ tự **`1.circle.fill`**, **`2.circle.fill`**, **`3.circle.fill`**.
- **Vì sao chọn `1.circle.fill` / `2.circle.fill` / `3.circle.fill` mà không dùng `StepBadge` từ `SetupView`:**
  1. `IntroItemCard` đang có sẵn cách render `.font(.system(size: 18, weight: .regular))`, `.foregroundStyle(Theme.Colors.primary)` và `.symbolRenderingMode(.hierarchical)` trong `.frame(width: 26)`. Với chế độ `.hierarchical`, các SF Symbol `*.circle.fill` tự động vẽ vòng tròn nền sắc `primary` dịu hơn con số nổi bật ở giữa — tạo đúng cảm giác badge đồng bộ với `StepBadge` nhưng **không cần sửa cấu trúc `IntroItemCard`** (vốn dùng chung với `WhatsNewView`).
  2. Thay đổi chỉ nằm ở 3 chuỗi `symbol` trong `IntroView.items` (tối thiểu tuyệt đối, `WhatsNewView` không bị ảnh hưởng).
  3. Không lặp số trong tiêu đề văn bản (không viết `"1. Chọn..."`), tránh thừa thị giác bên cạnh badge số; còn với VoiceOver, 3 hàng vẫn đọc theo thứ tự từ trên xuống một cách tự nhiên.

### 3.2. Các điểm giữ nguyên & lưu ý triển khai tối thiểu
- **Giữ nguyên hoàn toàn:**
  - Kích thước cửa sổ `560×620` (`IntroWindow.contentSize`), padding `Theme.Space.xl`, cấu trúc `IntroHeader` → `ScrollView { IntroItemCard }` → `IntroCloseButton`.
  - Toàn bộ token `Theme.*` (`Theme.Colors.canvas`, `surface`, `hairline`, `ink`, `mute`, `primary`, `Theme.Radius.lg`, `Theme.Space.*`, `Theme.Font.*`).
  - Không thêm section mới, giữ nguyên `AgentStamp(presence: .regular)` ở chế độ agent.
  - Giữ nguyên `Staggered` và logic tôn trọng `accessibilityReduceMotion` (`Theme.Motion.gentle` / `Theme.Motion.fade`, `Theme.Motion.entranceDelay`).
- **Lưu ý kiểm tra khi render (tuỳ chọn sửa 1 dòng nếu cần):**
  - Trong `IntroHeader`, `CopyText(subtitleKey)` hiện chưa gắn `.fixedSize(horizontal: false, vertical: true)` (trong khi `detailKey` ở `IntroItemCard` đã có). Vì `ScrollView` bên dưới có `.frame(maxHeight: .infinity)`, khi test thực tế trên macOS ở cả hai chế độ Standard/Agent và hai ngôn ngữ VI/EN, cần kiểm tra xem `subtitle` 2 dòng có bị nén hoặc hiện dấu `…` không; nếu có, chỉ cần thêm `.fixedSize(horizontal: false, vertical: true)` cho `CopyText(subtitleKey)` trong `IntroHeader` (vẫn kiểm soát tối đa 2 dòng bằng độ dài copy đã rút gọn).
- **Quy trình localisation:** Sau khi cập nhật `Resources/Localization/copy/copy.json`, cần chạy `python3 -I scripts/gen-copy.py` để đồng bộ `Copy.strings` / `CopyAgent.strings` cho `en.lproj` và `vi.lproj`.
