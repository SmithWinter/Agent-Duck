# Designer UI Audit & O1 Eyeball — Wave Rà Soát Trước Publish

- **Ngày:** 2026-12-12 (Asia/Saigon)
- **Vai trò:** Designer (read-only với code)
- **Phạm vi diff:** `v3.0.13-beta..HEAD` (`0fd9490`) trên nhánh `main`
- **Chuẩn đối chiếu:** Token gốc của app tại [Theme.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift) và [Sources/Design/](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design) (tuân thủ clean-room ADR-0005, không đối chiếu sản phẩm ngoài)

---

## 1. UI Audit Diff Theo Từng Vùng

### 1.1. Setup & Onboarding (`SetupView.swift`, `SetupFlow.swift`) — **Verdict: PASS (có polish không chặn ship)**

- **Tuân thủ token & kiến trúc:** Không thêm token màu/spacing/radius/motion mới ngoài hệ thống gốc (`Theme.Colors`, `Theme.Space`, `Theme.Radius`, `Theme.Font`, `Theme.Motion`).
- **Sửa các finding audit trước đó:**
  - VoiceOver trên dòng `.engine`: [SetupView.swift:196-198](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L196-L198) và [:579-603](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L579-L603) đã gắn thêm `failedDiagnosis` vào `.accessibilityLabel(label)` khi hàng `.engine` mở ở trạng thái lỗi, kèm `.accessibilityValue(engineValue)` và `Announcer.say(...)` — khắc phục triệt để lỗi bị nuốt khối chẩn đoán trước đây.
  - Căn giữa dọc cho màn ngắn / `SetupWelcome`: [SetupView.swift:65-82](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L65-L82) bọc `ScrollView(.vertical)` trong `GeometryReader` và gắn `.frame(minHeight: geo.size.height)` nên `SetupWelcome` và trạng thái không có Chromium vẫn cân giữa cửa sổ `minHeight: 600` mà vẫn cuộn an toàn khi tràn.
- **Kiểm tra trạng thái mới & motion:**
  - Khối `diagnostic` ([SetupView.swift:251-275](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L251-L275)) dùng `surfaceElevated`, `accentRedText` cho tiêu đề, `body` cho câu trấn an, viền `accentRed.opacity(0.35)` — giữ đúng tương phản WCAG AA trên nền `surfaceElevated` (4.82:1 Light / 5.43:1 Dark cho `accentRedText`).
  - `ProgressView` ở `.checking` ([SetupView.swift:316-319](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L316-L319), [:336-339](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L336-L339)) giữ `frame(height: 26)` khớp chiều cao `PillButtonStyle` để dòng không nhảy layout khi có kết quả, và `.accessibilityHidden(true)`.
  - Motion dùng thống nhất `Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)` và `.transition(.opacity)`.
- **Regressions / Polish ghi nhận:**
  1. [SetupView.swift:168-183](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L168-L183) — **Polish (cũ, theo dõi ở mục 3):** Nhánh rơi dọc của `ViewThatFits` chưa thụt lề `40pt` cho pill nên nút pill nằm sát mép trái ngay dưới `StepBadge` và kề nút primary phía dưới.
  2. [SetupView.swift:685-693](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L685-L693) — **Polish (pre-existing):** `StepBadge` ở trạng thái mở (`!done && !failed`) vẽ số bước `12pt` bằng `Theme.Colors.primary` trên nền vòng tròn `Theme.Colors.primary.opacity(0.12)` (trên nền hàng `primary.opacity(0.06)`). Theo chú thích của [Theme.swift:25-28](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L25-L28), chữ `primary` trên tint `primary` 12–18% ở Light mode giảm xuống ~3.9:1 (cặp đúng cho nền tint là `Theme.Colors.primaryText`). Tuy nhiên badge đã `.accessibilityHidden(true)` và là code có sẵn từ trước `v3.0.13-beta`, không chặn ship.

### 1.2. Main Cards, UserModeView, StatusItem & Batch Queue (`MainCards.swift`, `UserModeView.swift`, `StatusItemController.swift`, `ConversionQueueView.swift`) — **Verdict: PASS**

- **Card chứng chỉ Xcode (tách khỏi trạng thái failed thật):**
  - [MainCards.swift:391-442](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L391-L442): Khi `vm.needsXcode == true`, card chuyển icon từ `"exclamationmark.triangle.fill"` (`accentRed`) sang `"wrench.and.screwdriver"` (`accentYellowText`), bỏ `lineLimit(4)` (`nil`) để hướng dẫn không bị cắt, ẩn con dấu `"xmark.seal.fill"`, và giữ `vm.xcodeHeadlineKey`. Dùng `accentYellowText` bảo đảm độ tương phản đạt AA trên `surfaceCard`/`surface` ở cả Light và Dark mode.
  - [UserModeView.swift:114](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L114), [:357](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L357), [:505-510](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L505-L510), [:793](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L793): Tắt error cue/shake, tắt lớp phủ đỏ `accentRed.opacity(0.08)`, giữ `xcodeGateActions` làm bộ nút hành động, và đọc đúng `vm.xcodeHeadlineKey` qua `Announcer.say(...)` cho VoiceOver. Đã kiểm tra `cardPicks` ([UserModeView.swift:391-393](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L391-L393)): click vào card vẫn cho chọn lại file bình thường.
- **StatusItemController & ConversionQueueView:**
  - [StatusItemController.swift:376-382](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L376-L382): Chỉ cập nhật comment cho khớp luồng panel kiểm tra cập nhật mới, không đổi UI menu bar.
  - [ConversionQueueView.swift:97-106](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift#L97-L106): Bỏ nhánh `queue.stopReason == .needsXcode` trong subtitle tổng kết batch (đồng bộ với việc bỏ gate Xcode khi convert).
- **Regressions:** Không có.

### 1.3. Update Checking Panel (`UpdaterUserDriver.swift`) — **Verdict: PASS (1 polish nhỏ)**

- **Chrome, kích thước & bề mặt:** [UpdaterUserDriver.swift:567-587](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L567-L587) dùng `CheckProgressPanel` borderless (`canBecomeKey = true`, `level = .floating`, `hasShadow = true`), độ rộng giới hạn `280...360 pt` ([UpdaterUserDriver.swift:112-128](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L112-L128)), bề mặt đặc `Theme.Colors.surface` + `Theme.Radius.lg` + viền `1pt` `Theme.Colors.hairline` ([UpdaterUserDriver.swift:625-631](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L625-L631)) để giữ tương phản `ink` trên `surface` (16.83:1 Light) không phụ thuộc wallpaper phía sau.
- **Layout, motion & accessibility:**
  - `ProgressView().controlSize(.small).fixedSize().accessibilityHidden(true)` + `CopyText("updates.checking.title")` (`bodyStrong`, `ink`, `lineLimit(2)`) + nút `CopyText("updates.checking.cancel")` (`.raycastTertiary`, `.keyboardShortcut(.cancelAction)`).
  - Fade vào bằng `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion, reduced: nil)` ([UpdaterUserDriver.swift:634](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L634)), `panel.setAccessibilityTitle(...)`, `Announcer.say(...)`, thoát gọn qua `orderOut(nil)`.
- **Regressions / Polish ghi nhận:**
  1. [UpdaterUserDriver.swift:123-125](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L123-L125) — **Polish:** Lần đo `ideal` (`CheckProgressContent(width: nil, ...)`) không gắn `.withAppMode()`, trong khi `hosting` thực tế có gắn `.withAppMode()`. Hiện tại copy của `agent` ngắn hơn `standard` (ví dụ `"Checking the feed…"` / `"Stop"` vs `"Checking for updates…"` / `"Cancel"`), và `hosting.fittingSize.height` vẫn được tính lại sau khi gắn `.withAppMode()` nên không bị cắt chữ; chỉ là polish phòng trường hợp sau này agent copy dài hơn standard.

### 1.4. Localization & Copy (`Resources/Localization/`) — **Verdict: PASS (1 polish nhỏ)**

- **Kiểm tra đồng bộ bảng copy:** `python3 -I scripts/gen-copy.py --check` trả về `ok copy tables match the JSON (562 keys)`.
- **Phạm vi thay đổi:**
  - [copy-onboarding.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json): Thêm các key cho bước `engine` (`setup.step.engine.*`, `setup.row.checking`, `setup.row.failed`, `setup.engine.diag.*`, `setup.action.engine.reinstall`), bước `signing` gộp (`setup.step.signing.*`, `setup.signing.signin_hint`, cập nhật `setup.action.account.*` / `setup.account.*`), dọn sạch key cũ.
  - [copy-main.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json): Cập nhật 8 key (`main.xcode.required.title`, `main.xcode.installed.button`, và 6 key `progress.phase.{checking,packaging,building}.{title,subtitle}`) phản ánh đúng pipeline host template và giọng văn standard/agent đồng nhất.
  - [copy-sheets.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-sheets.json) & [copy.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json): Xóa các key `queue.*.xcode*` và `setup.{header.cost,step.xcode.*,step.account.*}` không còn dùng; cập nhật `setup.header.subtitle`.
  - [Localizable.strings (vi)](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/vi.lproj/Localizable.strings): Cập nhật 4 câu thông báo Xcode theo đúng vai trò mới (chỉ cần để tạo chứng chỉ ký), thêm câu xác nhận đăng ký Safari, xóa string legacy nhắc đối thủ cũ.
- **Kiểm tra clean-room ADR-0005:** Tìm kiếm trên toàn bộ `Sources/`, `HostTemplate/`, `Resources/` xác nhận không còn tên đối thủ rò vào copy UI, JS sinh ra, hay template (chỉ còn các đường dẫn migrate dữ liệu cũ trong `Sources/Features/Migration/` và fallback bundle ID legacy trong `ExtensionRecovery`/`SafariExtensionReinstaller`).
- **Regressions / Polish ghi nhận:**
  1. [copy-settings.json:115,119](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L115-L119) — **Polish:** Viết `"ký paid là tuỳ chọn"` (dấu huyền trên `y`), hơi lệch quy ước bỏ dấu thanh ở [copy-onboarding.json:465,469](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json#L465-L469) (`"Tùy chọn"`). Không ảnh hưởng đọc hiểu, không chặn ship.

---

## 2. Eyeball Sample App Convert (Bằng Chứng Cho Fix O1 `d882675`)

- **Sample kiểm tra:** `/Users/merlindumbledore/Projects/Vibeduck/.build/o1-eyeball/O1 Eyeball Sample.app` (bundle ID `com.smithwinter.o1eyeball`).
- **Tên hiển thị mong đợi từ `Info.plist`:**
  - `CFBundleDisplayName`: `"O1 Eyeball Sample"`
  - `CFBundleName`: `"O1 Eyeball Sample"`
- **Thao tác thực hiện:** Mở app qua `open -a` (gọi reopen lần hai để bảo đảm cửa sổ hiện), kích hoạt frontmost, kiểm tra tên menu/window qua System Events, chụp màn hình bằng `screencapture -x`, sau đó thoát sạch bằng `osascript -e 'tell application id "com.smithwinter.o1eyeball" to quit'` và kiểm tra `pgrep` ra `CLEAN_EXIT`. Không chạm tới `/Applications/Agent Duck.app`.
- **Ảnh bằng chứng đã lưu (ngoài repo, trong `/tmp`):**
  1. [/tmp/o1-eyeball-shots/01-main-window.png](/tmp/o1-eyeball-shots/01-main-window.png) — Cửa sổ chính + menu bar khi app frontmost.
  2. [/tmp/o1-eyeball-shots/02-app-menu.png](/tmp/o1-eyeball-shots/02-app-menu.png) — Menu ứng dụng đang mở.
  3. [/tmp/o1-eyeball-shots/03-help-menu.png](/tmp/o1-eyeball-shots/03-help-menu.png) — Menu Help đang mở.

### Quan sát trực tiếp trên từng màn hình

1. **Menu bar & Menu ứng dụng (`01-main-window.png`, `02-app-menu.png`):**
   - Thanh menu trên cùng góc trái hiển thị đúng **`O1 Eyeball Sample`** và **`Help`**.
   - Các item trong menu ứng dụng hiển thị đúng: **`About O1 Eyeball Sample`**, **`Hide O1 Eyeball Sample` (`⌘H`)**, `Hide Others`, `Show All`, **`Quit O1 Eyeball Sample` (`⌘Q`)**.
2. **Menu Help (`03-help-menu.png`):**
   - Hiển thị **`Send O1 Eyeball Sample Feedback to Apple`** và **`O1 Eyeball Sample Help`**.
3. **Tiêu đề cửa sổ & Trang Welcome (`01-main-window.png`):**
   - Thanh tiêu đề cửa sổ hiển thị **`O1 Eyeball Sample`**.
   - Nội dung trang welcome hiển thị icon vuông xanh của extension, dòng chữ **`"O1 Eyeball Sample’s extension is currently off. You can turn it on in the Extensions section of Safari Settings."`**, và nút **`"Quit and Open Safari Settings…"`**.
4. **Dấu vết `"HostTemplate"`:** Không còn xuất hiện ở bất kỳ chỗ nào trên menu bar, app menu, Help menu, tiêu đề cửa sổ hay nội dung welcome page.

**Verdict Eyeball O1: `PASS`**

---

## 3. Chấm Lại Finding Cũ — Pill Wrap `"Open Full Disk Access"`

- **Vị trí:** [SetupView.swift:168-183](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L168-L183)
- **Trạng thái trên cây hiện tại (`HEAD 0fd9490`):** **Vẫn còn nguyên** (chưa sửa, đúng phạm vi wave này chỉ ghi nhận không tự sửa).
  - Cụ thể, nhánh fallback dọc `VStack(alignment: .leading, spacing: Theme.Space.sm)` tại [SetupView.swift:176-182](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L176-L182) vẫn đặt `HStack { trailing(...); Spacer(minLength: 0) }` thẳng mép trái dưới vòng tròn `StepBadge` `28×28`, thiếu khoảng thụt lề `40pt` (`28pt` badge + `12pt` `Theme.Space.md`) để thẳng hàng với cột tiêu đề/mô tả của dòng.
  - Mức độ: **Polish** (không che mất chữ, không vỡ layout, không chặn ship; giữ trong backlog follow-up polish).

---

## 4. Tổng Kết

- **Có regression nào chặn ship không?** **Không (0 blocker).**
- **Tóm tắt các điểm polish còn lại (đều không chặn ship):**
  1. [SetupView.swift:176-182](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L176-L182): Nhánh `VStack` fallback của `ViewThatFits` chưa thụt lề `40pt` cho pill khi rơi dòng (finding cũ đã biết).
  2. [SetupView.swift:689](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L689): `StepBadge` đang mở dùng `Theme.Colors.primary` trên nền tint `primary.opacity(0.12)` (pre-existing, decorative `.accessibilityHidden(true)`).
  3. [UpdaterUserDriver.swift:123](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L123): Lần đo `ideal` chưa gắn `.withAppMode()` (hiện copy `agent` ngắn hơn `standard` nên không ảnh hưởng hiển thị).
  4. [copy-settings.json:115,119](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L115-L119): Dấu thanh `"tuỳ chọn"` chưa đồng nhất với `"Tùy chọn"` bên `copy-onboarding.json`.

Status: DONE
Summary: Đã hoàn tất audit UI toàn bộ diff v3.0.13-beta..HEAD trên nhánh main (SetupView/SetupFlow, MainCards/UserModeView/StatusItem/Queue, UpdaterUserDriver, Localization) và eyeball trực tiếp O1 Eyeball Sample.app với đầy đủ ảnh menu bar, app menu, Help menu, tiêu đề cửa sổ và trang welcome đều hiển thị đúng "O1 Eyeball Sample" (0 "HostTemplate", verdict PASS); không có regression chặn ship, chỉ còn 4 điểm polish nhẹ (bao gồm pill wrap cũ ở SetupView.swift:168-183 giữ nguyên không sửa theo yêu cầu).
Concerns/Blockers: Không có blocker chặn ship.
