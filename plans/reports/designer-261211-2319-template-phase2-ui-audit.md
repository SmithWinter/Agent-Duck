# Designer UI Audit — Phase 2 Template Packaging (`e3741e9`, `79cc147`, `b3c19cb`)

**Vai trò:** Designer (Read-only UI/UX audit, không sửa code, không commit)  
**Ngày:** 2026-12-11 23:25 (Asia/Saigon) · macOS · Branch `main`  
**Phạm vi kiểm tra:**
- Commit [e3741e9](file:///Users/merlindumbledore/Projects/Vibeduck) (`refactor(app): Xcode no longer gates a conversion`)
- Commit [79cc147](file:///Users/merlindumbledore/Projects/Vibeduck) (`feat(copy): say Xcode is only for the signing certificate`)
- Commit [b3c19cb](file:///Users/merlindumbledore/Projects/Vibeduck) (`chore(project): regenerate for the renamed certificate message test` — chỉ cập nhật `Vibeduck.xcodeproj/project.pbxproj`, không đụng UI)
- Tài liệu/code đối chiếu: [Sources/Features/Main/MainCards.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift), [Sources/UserModeView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift), [Sources/App.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift), [Sources/ConverterViewModel+Xcode.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Xcode.swift), [Sources/Features/Setup/SetupView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift), [Sources/Features/Main/MainDashboard.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainDashboard.swift), [Sources/Theme.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift), [Sources/Design/Tokens.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift), [Sources/Design/Components.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift), [Sources/Design/Copy.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Copy.swift), [Sources/Features/Main/MainMotion.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainMotion.swift), [Sources/Features/Animation/Motion.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift), và [Resources/Localization/](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization).

**Kiểm tra tự động đã chạy (read-only):**
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (558 keys)`.
- Rà clean-room (`rg -ni "viaduct"`) trên toàn bộ diff, `MainCards.swift`, `UserModeView.swift`, `App.swift`, `ConverterViewModel*.swift`, `Resources/Localization/`: không phát hiện rò rỉ tên đối thủ trong phần thêm/sửa (hit duy nhất tại `Localizable.strings:20` là chuỗi intro migration cũ có từ trước).

---

## 1. Kết quả theo từng mục Checklist

### 1. Token gốc (màu, corner, spacing, typography) — **PASS về kỷ luật token** (có vấn đề ngữ nghĩa màu ở mục 3)
- Không có màu, bán kính bo góc, khoảng cách, hay font literal mới nào được thêm vào trong `e3741e9` hoặc `79cc147`.
- Card Xcode vẫn dùng cấu trúc `FailedCard` ([MainCards.swift:378-458](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L378-L458)) đặt trong `dropCard` ([UserModeView.swift:329-379](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L329-L379)) và `xcodeGateActions` ([UserModeView.swift:650-749](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L650-L749)):
  - Corner: `Theme.Radius.xl` (`16pt`) cho card, `Theme.Radius.md` (`8pt`) qua `.buttonStyle(.primary)` / `.buttonStyle(.secondary)`.
  - Spacing: `Theme.Space.sm` (`8pt`), `Theme.Space.md` (`12pt`), `Theme.Space.xl` (`24pt`).
  - Typography: `Theme.Font.headingSM()` (16pt Medium) cho headline, `Theme.Font.caption()` (12pt Regular) cho summary, `Theme.Font.button()` (13pt Medium) cho các nút hành động.
  - Màu chữ: `Theme.Colors.ink` và `Theme.Colors.mute` đúng token thích ứng Light/Dark.
  - Các `.font(.system(size: 28))` (`:390`) và `.font(.system(size: 44))` (`:411`) trong `FailedCard` là nợ token cũ từ trước, không phải phát sinh mới trong diff.

### 2. Chuỗi mới trong hai pipeline localization (độ dài, tràn card, giọng văn) — **PASS có lưu ý độ dài (xem F3)**
So sánh độ dài ký tự trước → sau ở tất cả chuỗi thay đổi:

| Key / Trạng thái | Standard EN | Standard VI | Agent EN | Agent VI |
|---|---|---|---|---|
| `main.xcode.required.title` | `36 → 49` (+13) | `25 → 30` (+5) | `27 → 40` (+13) | `38 → 35` (-3) |
| `xcodeMessage.notInstalled` | `107 → 116` (+9) | `119 → 104` (-15) | — | — |
| `xcodeMessage.notSelected` (`Xcode-beta`) | `155 → 200` (+45) | `150 → 181` (+31) | — | — |
| `xcodeMessage.setupIncomplete` | `204 → 227` (+23) | `183 → 192` (+9) | — | — |
| `xcodeMessage.installIncomplete` | `150 → 154` (+4) | `152 → 138` (-14) | — | — |
| `xcodeMessage.tooOld` | `60 → 92` (+32) | `53 → 73` (+20) | — | — |
| `setup.account.blocked` | `48 → 77` (+29) | `46 → 62` (+16) | `49 → 59` (+10) | `44 → 57` (+13) |
| `setup.header.cost` | `138 → 140` (+2) | `119 → 131` (+12) | `112 → 113` (+1) | `104 → 103` (-1) |
| `setup.step.xcode.desc` | `111 → 142` (+31) | `107 → 137` (+30) | `99 → 123` (+24) | `96 → 109` (+13) |

- **Độ dài & tràn card:**
  - Trong `SetupView` ([SetupView.swift:85-171, 211-230](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L85-L171)), chiều rộng max `480pt`, không giới hạn `lineLimit`, có `fixedSize(horizontal: false, vertical: true)` cho description (`:165`) nên không bị tràn hay cắt chữ ở cả EN lẫn VI.
  - Trong `FailedCard` ([MainCards.swift:393-403](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L393-L403)), tại chiều rộng cửa sổ tối thiểu `800pt` (`actionColumn` = `392pt`, trừ padding `Theme.Space.xl * 2` = `344pt` cho chữ):
    - `headline` (`49` ký tự EN ở `main.xcode.required.title`) không có `lineLimit`, tự xuống 2 dòng. Tuy nhiên dòng 1 tiến sát mép trái con dấu `xmark.seal.fill` (`44pt` + `offset(x: -16, y: 16)` ở `.topTrailing`).
    - `summary` bị giới hạn **`.lineLimit(4)`** (`MainCards.swift:403`). Ở bề rộng `344pt`, 4 dòng `Theme.Font.caption()` chứa tối đa khoảng ~210–225 ký tự tiếng Anh. Chuỗi `.setupIncomplete` mới tăng lên **227 ký tự** (`+23`) và `.notSelected` tăng lên **200+ ký tự** (`+45`, còn dài hơn nếu tên app là `Xcode 16.2 beta`), nằm ngay ngưỡng cắt `…` ở dòng 4 (xem **F3**).
- **Giọng văn:**
  - Standard EN/VI mạch lạc, nhất quán với giọng trung tính giải thích nguyên nhân ("Xcode chỉ cần cho chứng chỉ ký", "Tạo chứng chỉ cần xong bước Xcode trước. Chuyển đổi thì không.").
  - Agent EN/VI giữ đúng ẩn dụ xuyên suốt (*signing certificate* ↔ *stamp / đóng dấu*, *Xcode* ↔ *Xcode crate / thùng Xcode*, *download* ↔ *4 GB drop / cú thả 4 GB*).

### 3. Nhánh điều hướng từ `SigningWarningAlert` — **CÓ MÂU THUẪN TRỰC QUAN & ĐẶT NHÃN (xem F1)**
- Khi `SigningWarningAlert` ([App.swift:507-530](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift#L507-L530)) chạy nhánh `"Open Xcode"` lúc `snapshot.xcode != .ready`, `vm.showXcodeForCertificate(snapshot.xcode)` ([ConverterViewModel+Xcode.swift:153-160](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Xcode.swift#L153-L160)) gán **`phase = .failed`**.
- Điều này đẩy một bước thiết lập chứng chỉ tùy chọn vào **`FailedCard`** mang toàn bộ ngôn ngữ thất bại màu đỏ (`Theme.Colors.accentRed.opacity(0.08)` nền đỏ, tam giác đỏ `accentRed`, con dấu đỏ `xmark.seal.fill`), trong khi ngay tại [UserModeView.swift:111-114](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L111-L114) code đã chú thích *"The Xcode card is an expected setup step"* để tắt tiếng lỗi và tắt rung `failShake` (xem **F1**).
- Ngoài ra, `cardPicks` ([UserModeView.swift:389-391](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L389-L391)) vẫn bọc nút ẩn chọn file trên toàn bộ card ở `.failed`, khiến click nhầm vào vùng card khi đang xem hướng dẫn chứng chỉ sẽ xoá card và mở hộp thoại chọn file (xem **F4**).

### 4. Motion — **PASS**
- Không có animation/transition tùy tiện nào được thêm trong `e3741e9` hay `79cc147`.
- Mọi transition vẫn đi qua `Theme.Motion.pick(..., reduceMotion: reduceMotion)` (`bouncy` cho `vm.phase`, `durationStandard` cho `vm.phase == .failed`, `durationStamp.delay(0.15)` cho `stamped`, và `.pulseSymbol` có guard `reduceMotion` trong `MainMotion.swift`).
- `UserModeView.swift:114` tiếp tục loại trừ `vm.needsXcode` khỏi `failShake` và `SoundPlayer.play(.error)`. (Lưu ý: con dấu `xmark.seal.fill` vẫn chạy hiệu ứng đóng dấu ở `MainCards.swift:417` chừng nào thẻ Xcode còn nằm chung trong `FailedCard` — xử lý cùng **F1**).

### 5. Accessibility (VoiceOver) — **FAIL tại `Announcer.say` (xem F2)**
- Nút bấm trong `xcodeGateActions` ([UserModeView.swift:650-749](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L650-L749)) giữ nguyên nhãn `CopyText`, không mất label nào khi xoá nhánh queue cũ.
- **Tuy nhiên**, `UserModeView.announce(_ phase:)` tại [UserModeView.swift:788-791](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L788-L791) vẫn đọc `copy("main.failed.title", mode: mode)` (`"Conversion Failed"` / `"Chuyển đổi thất bại"`) mỗi khi `phase == .failed`, **không kiểm tra `vm.needsXcode`**. Khi card chứng chỉ mở ra, người dùng VoiceOver nghe `"Conversion Failed. Xcode is only needed to create your signing certificate..."` — trái ngược hoàn toàn với tiêu đề hiển thị trên card và sai sự thật vì không có lần chuyển đổi nào thất bại (xem **F2**).

### 6. Deviation của Developer (`clearCertificateCard()` không gọi lại `userConvert()`) — **KHÔNG gây hiểu lầm convert đang chạy, NHƯNG thiếu chốt vòng UX & có nút còn chữ "Try Again" (xem F3/F4)**
- **Về việc user có tưởng convert chạy lại không:** **Không.** `clearCertificateCard()` ([ConverterViewModel+Xcode.swift:164-169](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Xcode.swift#L164-L169)) đưa `phase` về `.idle` trong khi giữ nguyên `options.inputPath`, nên màn hình quay về `ReadyCard` (hiện tên/icon extension và nút chính `"Convert to Safari"` đang bật, không có spinner hay thanh tiến độ).
- **Vấn đề UX thực tế:**
  1. Ở nhánh `.notInstalled`, nút kiểm tra lại [main.xcode.installed.button](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json#L212-L220) vẫn mang nhãn **`"I Installed It, Try Again"` / `"Tôi đã cài rồi, thử lại"`** — chữ *"Try Again"* khiến người dùng hiểu rằng bấm nút này sẽ chạy tiếp hành động trước đó (mở Xcode hoặc chuyển đổi), trong khi thực chất nó chỉ kiểm tra lại trạng thái Xcode rồi xóa card về `ReadyCard`.
  2. Sau khi bấm `"Point macOS at Xcode"` hoặc `"Finish Xcode Setup"` thành công, card biến mất không một lời xác nhận rằng Xcode đã sẵn sàng, và Xcode cũng không tự mở dù user xuất phát từ nút `"Open Xcode"` trên alert. Nếu user bấm lại `"Convert to Safari"` ngay sau đó, `SigningWarningAlert` lại bật lên như cũ (lúc này `"Open Xcode"` mới thật sự mở Xcode).

---

## 2. Danh sách Findings cụ thể

### F1 (`SHOULD-FIX`) — Thẻ chứng chỉ tùy chọn đang dùng giao diện `FailedCard` đỏ và đóng dấu `xmark.seal.fill`
- **Vị trí:** [ConverterViewModel+Xcode.swift:153-160](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Xcode.swift#L153-L160), [UserModeView.swift:355](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L355), [MainCards.swift:389-419](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L389-L419).
- **Hiện tượng:** `showXcodeForCertificate(_:)` tái sử dụng `phase = .failed`, khiến thẻ giải thích *"Xcode chỉ cần cho chứng chỉ ký — vẫn chuyển đổi được khi không có"* bị tô nền `Theme.Colors.accentRed.opacity(0.08)`, hiện icon tam giác đỏ `Theme.Colors.accentRed`, và đóng dấu **`xmark.seal.fill` 44pt đỏ** đè góc trên phải (cũng sát dòng đầu của headline 49 ký tự ở cửa sổ rộng `800pt`). Điều này mâu thuẫn với chính chú thích *"The Xcode card is an expected setup step"* ở [UserModeView.swift:111](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L111) và với [MainDashboard.swift:54-59](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainDashboard.swift#L54-L59) (vốn dùng `accentYellowText` cho `"Xcode needs attention"`).
- **Cách sửa đề xuất:** Khi `vm.needsXcode == true`, không đóng dấu `xmark.seal.fill`, không tô tint nền đỏ `accentRed.opacity(0.08)` (giữ glass trung tính hoặc dùng tint nhẹ/vàng cảnh báo đồng bộ với `accentYellowText`), và đổi màu icon từ `Theme.Colors.accentRed` sang `Theme.Colors.accentYellowText` (hoặc `Theme.Colors.primary` với symbol thiết lập như `wrench.and.screwdriver.fill`).

### F2 (`SHOULD-FIX`) — VoiceOver đọc `"Conversion Failed"` khi mở thẻ chứng chỉ Xcode
- **Vị trí:** [UserModeView.swift:788-791](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L788-L791).
- **Hiện tượng:** `announce(.failed)` luôn phát `copy("main.failed.title", mode: mode)` (`"Conversion Failed"` / `"Chuyển đổi thất bại"`) ghép với `vm.failureSummary`, bất kể `vm.needsXcode` có đang bật hay không. Sau `e3741e9`, không có lượt convert nào bị chặn hay thất bại khi mở thẻ này; VoiceOver phát thông báo sai lệch với cả nội dung trên card lẫn hành vi app. (Tương tự, `clearCertificateCard()` đưa `phase` về `.idle` cũng chưa phát thông báo VoiceOver nào).
- **Cách sửa đề xuất:** Trong `announce(.failed)`, rẽ nhánh khi `vm.needsXcode == true` để đọc headline của thẻ Xcode (dùng chung mapping với `MainCards.xcodeHeadlineKey` thay cho `"main.failed.title"`), và cân nhắc gọi `Announcer.say` ngắn gọn khi `clearCertificateCard()` chuyển trạng thái sang sẵn sàng (hoặc dựa vào copy mới ở **F3**).

### F3 (`NICE-TO-HAVE`) — Rủi ro cắt chữ `.lineLimit(4)` ở `xcodeMessage` và nhãn cũ `"Try Again"` trên nút cài xong
- **Vị trí:** [MainCards.swift:403](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L403), [ConverterViewModel+Xcode.swift:17-23](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Xcode.swift#L17-L23), [Resources/Localization/copy/copy-main.json:212-220](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json#L212-L220).
- **Hiện tượng:**
  1. Chuỗi `.setupIncomplete` mới dài **227 ký tự** (EN) và `.notSelected` dài **200+ ký tự** (EN), đặt trong `summary` có `.lineLimit(4)` ở bề rộng chữ `344pt` (khi cửa sổ ở `minWidth: 800`), nằm ngay sát ngưỡng bị cắt `…` ở dòng 4; nếu `applyXcodeFix(.failed)` nối thêm `"\n\nXcode said: …"` thì phần thông báo lỗi chắc chắn bị cắt mất.
  2. Nút `main.xcode.installed.button` vẫn là `"I Installed It, Try Again"` / `"Tôi đã cài rồi, thử lại"` — chữ *"Try Again"* còn vương từ cơ chế retry convert cũ và gây hiểu lầm rằng bấm vào sẽ chạy lại conversion.
  3. Chuỗi `.notSelected` / `.setupIncomplete` chưa nói rõ bước tiếp theo sau khi fix xong (card sẽ sạch để mở Xcode hoặc convert), nên việc quay về `ReadyCard` đột ngột có thể làm user phân vân không biết fix đã xong chưa.
- **Wording & layout đề xuất (không sửa code ở lượt này):**
  - `main.xcode.installed.button` (cả `standard` và `agent`):
    - EN: `"I Installed It, Check Again"`
    - VI: `"Tôi đã cài rồi, kiểm tra lại"`
  - `xcodeMessage` rút gọn dưới ~185 ký tự và nói rõ bước tiếp theo sau khi fix:
    - `.notSelected`:
      - EN: `"\(Self.appName(developerDir: dev)) is installed, but macOS points at Command Line Tools. Agent Duck can switch it (asks for password) so you can open Xcode or convert."` (161 chars)
      - VI: `"\(Self.appName(developerDir: dev)) đã được cài, nhưng macOS vẫn trỏ tới Command Line Tools. Agent Duck có thể chuyển lại (hỏi mật khẩu) để bạn mở Xcode hoặc chuyển đổi."`
    - `.setupIncomplete`:
      - EN: `"Xcode hasn't finished first-launch setup, so it can't create a certificate yet. Agent Duck can finish it (asks for password, a few minutes), then you can open Xcode or convert."` (175 chars)
      - VI: `"Xcode chưa hoàn tất lần chạy đầu nên chưa tạo được chứng chỉ ký. Agent Duck có thể hoàn tất giúp bạn (hỏi mật khẩu, mất vài phút) để bạn mở Xcode hoặc chuyển đổi."`
  - Hoặc nới `lineLimit` riêng khi `vm.needsXcode` (ví dụ bỏ `lineLimit(4)` vì `FailedCard` đã nằm trong `ViewThatFits` + `ScrollView` tại [UserModeView.swift:403-410](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L403-L410)).

### F4 (`NICE-TO-HAVE`) — Vùng nền thẻ chứng chỉ vẫn hoạt động như nút chọn file (`cardPicks`) và sót câu cũ ngoài diff
- **Vị trí:** [UserModeView.swift:337-346, 389-391](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L337-L346), [Resources/Localization/copy/copy-main.json:342-351](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json#L342-L351).
- **Hiện tượng:**
  1. `cardPicks` cho phép click bất kỳ chỗ nào trên card khi `vm.phase == .failed`, vô tình đóng card hướng dẫn Xcode và xoá luôn extension đang chọn (`vm.resetUserFlow()`) để mở file picker; trên cây VoiceOver cũng xuất hiện thêm nút `"Choose Extension…"` nằm sau nội dung thẻ Xcode.
  2. Chuỗi phụ `progress.phase.checking.subtitle` (`"Making sure Xcode can build Safari extensions"` / `"Đảm bảo Xcode có thể build extension Safari"`) vẫn còn câu cũ (nếu giữ phase `.checking`, nên đổi sát việc đang làm: kiểm tra tài khoản ký / môi trường).
- **Cách sửa đề xuất:** Cân nhắc tắt `cardPicks` khi `vm.needsXcode == true` (hoặc giữ nguyên nếu muốn cho phép chọn file khác, nhưng khi tách khỏi `.failed` theo **F1** thì tắt `cardPicks` là tự nhiên nhất); đồng bộ `progress.phase.checking.subtitle` ở đợt polish copy.

---

## 3. Kết luận UI

- **Tokens, Motion, Clean-room, Copy parity:** Đều giữ kỷ luật tốt (`558 keys` khớp JSON, không thêm literal màu/radius/spacing/motion tuỳ tiện, giọng văn standard & agent đồng bộ).
- **Cần xử lý trước khi ship bản mới:** **F1** (tách giao diện đỏ + dấu `xmark.seal.fill` khỏi thẻ thiết lập chứng chỉ Xcode) và **F2** (sửa VoiceOver `announce(.failed)` không đọc `"Conversion Failed"` khi `vm.needsXcode == true`). **F3** và **F4** là cải tiến UX/copy nhẹ nhưng rất nên gộp cùng lượt chỉnh F1/F2.

Status: DONE_WITH_CONCERNS
Summary: UI audit xong cho 3 commit phase 2 (`e3741e9`, `79cc147`, `b3c19cb`): token gốc, motion và giọng văn hai bảng copy đạt chuẩn (558 keys khớp, clean-room sạch), nhưng có 2 finding mức SHOULD-FIX (card chứng chỉ tùy chọn vẫn mặc nền/icon/dấu đóng `xmark.seal.fill` đỏ của `FailedCard`, và VoiceOver `Announcer.say` vẫn đọc `"Conversion Failed"`) cùng 2 finding NICE-TO-HAVE về độ dài/wording (`lineLimit(4)`, nút `"I Installed It, Try Again"`, và `cardPicks`).
Concerns/Blockers: Không có blocker; cần xử lý F1 và F2 (và cân nhắc F3/F4) trước khi ship để giao diện và VoiceOver không mâu thuẫn với thông điệp "Xcode chỉ cần cho chứng chỉ ký".
