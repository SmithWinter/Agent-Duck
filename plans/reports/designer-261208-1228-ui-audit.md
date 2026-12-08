# UI/UX Audit Report — Vibeduck (Agent Duck)

**Ngày:** 2026-12-08 (Asia/Saigon)
**Vai trò:** Designer (Read-only Audit)
**Phạm vi:** Toàn bộ giao diện app macOS (Main Window, Menu Bar Status Item, Settings Window, Setup/Intro/What's New, Sheets & Panels), đối chiếu với hệ thống token gốc tại `Sources/Theme.swift` và `Sources/Design/`.
**Trọng tâm đặc biệt:** `Sources/UpdaterUserDriver.swift`, `TerminalLogPanel` / `TerminalLogView` (`Sources/Features/Shared/TerminalLogView.swift`), `Sources/Features/Shared/StatusItemController.swift`, `Sources/SettingsView.swift` (`updatesRows` và layout tổng thể).

---

## Tóm tắt nhanh

Hệ thống token gốc trong `Sources/Theme.swift` và `Sources/Design/Tokens.swift` có cấu trúc rõ ràng (bậc surface 4 cấp `canvas → surface → surfaceElevated → surfaceCard`, biến thể `...Text` đạt WCAG AA trên `canvas`/`surface`, bảng `Theme.Motion` hỗ trợ Reduce Motion qua `Theme.Motion.pick`). Tuy nhiên audit phát hiện một số lỗ hổng nghiêm trọng:

1. **Contrast:** `Tests/ContrastTests.swift` chỉ kiểm tra `surface` và `canvas`, bỏ sót `surfaceElevated` và `surfaceCard` (hai token này thậm chí chưa được đưa vào `LightHex`/`DarkHex`). Khi kiểm tra toán học WCAG 2.x, `Theme.Colors.mute` thất bại dưới 4.5:1 trên `surfaceElevated` ở Light mode (4.46:1) và trên `surfaceCard` ở cả hai mode; nhiều pill/badge (`OriginLabel`, `SettingsPill`, `TagPill`, `settingsBadge`, số thứ tự ở `StoreButtonPromptSheet`, hàng đang chạy ở `ConversionQueueView`) dùng màu fill hoặc `primary` trực tiếp lên nền pha mờ khiến tỉ lệ tương phản tụt xuống 2.94:1–4.15:1.
2. **Layout & Surface mới:** Log cập nhật ở `UpdaterUserDriver.swift` và `ExtensionUpdater.swift` lặp tiền tố `"$ $ "`; `UpdaterUserDriver` tạo `NSPanel` cố định `600pt` có thể tràn khi sheet lên cửa sổ hẹp hơn (`SetupView` `540pt`, `IntroWindow`/`WhatsNewWindow` `560pt`) và lặp titlebar kép; `updatesRows` trong `SettingsView.swift` thiếu `SettingsDivider()`; cột trái `UserModeView` ở chiều cao tối thiểu `600pt` không có `ScrollView` nên dễ cắt nút CTA ở trạng thái `.done`/`.failed` khi bật Agent mode hoặc mở chi tiết.
3. **Token & Motion:** Còn nhiều `Color` hệ thống (`.blue`, `.red`, `.yellow`, `.green`, `.white`), font `.system(...)`, spacing/padding cứng, và animation hardcoded không qua `Theme.Motion`. Một số view (`StampIn`, `DoneMark`, `RouteRun`, `SetupWelcome`) chưa xử lý đúng `accessibilityReduceMotion`.

---

## P1 — Chặn ship

### 1. `[Contrast]` `Theme.Colors.mute` không đạt WCAG AA 4.5:1 trên `surfaceElevated` (Light) và `surfaceCard` (Light & Dark)
- **Vị trí:** `Sources/Theme.swift:30-31, 68, 87`; `Tests/ContrastTests.swift:72`; các điểm dùng trực tiếp: `Sources/Features/Shared/TerminalLogView.swift:73, 89`, `Sources/Features/ChromeImport/ChromeImportView.swift:209, 232, 237`, `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift:208, 215`, `Sources/UserModeView.swift:1356, 1380`, `Sources/Features/BatchConvert/ConversionQueueView.swift:160, 233`.
- **Vấn đề:**
  - `LightHex.mute` (`0x6E6E73`) trên `surfaceElevated` (`0xF0F0F2`) chỉ đạt **4.46:1** (< 4.5:1) — ảnh hưởng trực tiếp đến tiêu đề terminal trên `TerminalLogView`, phụ đề hàng trên `ChromeImportView`, phụ đề host trên `OfficialVersionSheet`, và dòng ngày tháng khi hover hàng ở `RecentConversions`.
  - Trên `surfaceCard` (`0xEAEAEC` light / `0x323237` dark) — vốn dùng cho hover hàng ở `ChromeImportView` và làm lớp tint 45% trong `liquidGlass` dưới macOS 26 — `mute` tụt xuống **4.22:1** ở Light mode và **4.45:1** ở Dark mode.
  - Ngoài ra, `HealthBanner` (`Sources/Features/Health/HealthBanner.swift:189, 202, 205`) đặt text `Theme.Colors.mute` (và `PercentLoader`) lên nền banner `accentYellowText.opacity(0.12)` trên `canvas`, chỉ đạt **4.00:1** ở Light mode.
- **Đề xuất sửa theo token:** Đưa hex của `surfaceElevated` và `surfaceCard` vào `Theme.Colors.LightHex` / `DarkHex` và mở rộng `ContrastTests` để kiểm tra cả 4 bậc surface (cùng nền banner). Điều chỉnh `LightHex.mute` sẫm hơn (≤ `0x646469` để đạt ≥ 4.5:1 trên cả `surfaceCard` `0xEAEAEC` lẫn nền banner vàng) và `DarkHex.mute` sáng hơn một nấc (≥ `0xA0A0A8` để đạt ≥ 4.5:1 trên `surfaceCard` `0x323237`). Trong `HealthBanner`, dùng `Theme.Colors.body` thay vì `Theme.Colors.mute` cho dòng tiến độ.

### 2. `[Contrast]` Pill và badge dùng màu fill trực tiếp thay vì cặp `tint` / `textTint`, tụt dưới 4.5:1
- **Vị trí:**
  - `Sources/Features/Shared/OriginLabel.swift:18-33, 54-75` (`.own`, `.appStore`, `.native`)
  - `Sources/SettingsView.swift:520-524, 1274-1293` (`SettingsPill`)
  - `Sources/Features/Setup/SetupView.swift:188, 467-480` (`TagPill`)
  - `Sources/Features/ChromeImport/ChromeImportView.swift:260-268` (`settingsBadge`)
  - `Sources/Features/BatchConvert/ConversionQueueView.swift:160, 203, 210` (trạng thái đang chạy trên hàng active)
  - `Sources/Features/Main/MainCards.swift:68, 72` (`ConvertingCard` pill) & `Sources/Features/Main/WorkspaceGrid.swift:206, 212` (`busyChip`)
  - `Sources/Features/StoreButton/StoreButtonPromptSheet.swift:79-81` (vòng tròn số bước)
- **Vấn đề:**
  - `OriginLabel` dùng một màu `tint` duy nhất cho cả nền 12% lẫn chữ: `.own` dùng `Theme.Colors.accentGreen` (`3.05:1` ở Light mode), `.appStore` dùng `.blue` hệ thống (`3.44:1` Light / `3.79:1` Dark), `.native` dùng `Theme.Colors.mute` (`4.37:1` trên `surface`, thấp hơn trên `liquidGlass`).
  - `SettingsPill` lặp lại đúng lỗi cũ của `StatusPill` trước đây: `accentGreen` trên nền 15% chỉ đạt **2.94:1**, `mute` trên nền 15% chỉ đạt **4.21:1** ở Light mode.
  - `TagPill` dùng `accentYellowText` trên nền `accentYellowText.opacity(0.18)` ở Light mode chỉ đạt **4.07:1**.
  - `Theme.Colors.primary` khi đặt lên nền `primary.opacity(0.15)`–`0.18` trên `surfaceElevated` hoặc `canvas` (như `settingsBadge` ở `ChromeImportView`, `step()` ở `StoreButtonPromptSheet`, hàng active ở `ConversionQueueView`) tụt xuống **3.86:1–4.15:1** ở cả Light và Dark mode.
- **Đề xuất sửa theo token:**
  - Loại bỏ `SettingsPill` và tái sử dụng `StatusPill` (`Sources/Design/Components.swift`) hoặc tách rõ `tint` (nền/icon) và `textTint` (chữ, luôn dùng `...Text` hoặc `Theme.Colors.ink`/`Theme.Colors.body`).
  - Ở `OriginLabel`, thay `.blue` bằng một token chính thức trong `Theme.Colors` (kèm cặp `LightHex`/`DarkHex` đạt AA) hoặc dùng token trung tính có sẵn; `.own` dùng `accentGreenText` cho chữ; `.native` dùng `Theme.Colors.body` cho chữ.
  - Tạo biến thể `Theme.Colors.primaryText` (hoặc giảm độ mờ nền tint xuống ≤ `0.10`–`0.12` và dùng `Theme.Colors.ink`/`primaryText` đạt ≥ 4.5:1 trên `surfaceElevated` và `canvas` ở cả Light lẫn Dark mode) cho `settingsBadge`, `TagPill`, `StoreButtonPromptSheet` và hàng active của `ConversionQueueView`.

### 3. `[Contrast]` `Theme.Colors.accentRed` bị dùng làm màu chữ và màu nền nút chữ trắng ở Light mode
- **Vị trí:** `Sources/Features/CompatibilityCheck/CompatibilityNotice.swift:12`, `Sources/Features/Main/WebStoreLinkSheet.swift:74`, `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:49-51`.
- **Vấn đề:** `LightHex.accentRed` (`0xE5484D`) chỉ đạt **3.59:1** trên `canvas` và **3.91:1** trên `surface` (không đạt 4.5:1 cho text thường). Khi `UninstallConfirmSheet` dùng `.buttonStyle(.borderedProminent).tint(Theme.Colors.accentRed)`, chữ trắng trên nền đỏ cũng chỉ đạt ~3.91:1 ở Light mode. `Tests/ContrastTests.swift:148` lại không bắt được `UninstallConfirmSheet` vì `.tint(...)` không bị cấm, và không rõ vì sao `CompatibilityNotice.swift:12` / `WebStoreLinkSheet.swift:74` không bị chặn (hoặc nằm ở ngưỡng test).
- **Đề xuất sửa theo token:** Đổi `foregroundStyle` ở `CompatibilityNotice` và `WebStoreLinkSheet` sang `Theme.Colors.accentRedText` (`5.04:1` trên `canvas`, `5.49:1` trên `surface`). Với nút xóa ở `UninstallConfirmSheet`, dùng một `ButtonStyle` riêng trong `Theme.swift` (hoặc nền `Theme.Colors.accentRedText` với chữ `Theme.Colors.onPrimary` ở Light mode / giữ chuẩn `Theme.Colors` đạt ≥ 4.5:1).

### 4. `[Layout / Copy]` Log panel cập nhật hiển thị lặp tiền tố `"$ $ "` trên mọi dòng trạng thái
- **Vị trí:** `Sources/UpdaterUserDriver.swift:142, 165, 190, 205-206, 306, 333, 346, 356` và `Sources/ExtensionUpdater.swift:386, 391, 399, 405, 409, 433, 437, 443` (đối chiếu với `Resources/Localization/copy/copy-sheets.json:816-847` và `Resources/Localization/copy/copy-settings.json:770-797`).
- **Vấn đề:** Toàn bộ chuỗi `updates.log.*` và `settings.extensions.log.*` trong JSON localization đã có sẵn tiền tố `"$ "` ở đầu chuỗi, nhưng cả `UpdaterUserDriver` lẫn `ExtensionUpdater` lại cộng thêm `"$ "` một lần nữa khi `append`. Kết quả là trên `TerminalLogView`, các dòng trạng thái in thành `"$ $ Downloading update…"`, lệch hoàn toàn với dòng tiến độ `"$ Downloaded 42%"` (`UpdateTerminalLog.setProgress` không cộng thêm `"$ "`).
- **Đề xuất sửa theo token:** Giữ một nguồn chân lý duy nhất cho ký hiệu shell prompt `"$ "` (hoặc bỏ `"$ "` khi `append` trong Swift vì copy table đã chứa sẵn `"$ "` và `TerminalLogView.lineRow` kiểm tra `line.hasPrefix("$")` để tô `Theme.Colors.primary`).

### 5. `[Layout]` `TerminalLogPanel` cố định rộng `600pt` tràn cửa sổ hẹp và lặp titlebar khi `UpdaterUserDriver` trình bày
- **Vị trí:** `Sources/UpdaterUserDriver.swift:412-427, 454-460`; `Sources/Features/Shared/TerminalLogView.swift:82-96, 131-159`.
- **Vấn đề:**
  1. `TerminalLogPanel` cố định `.frame(width: 600)` và `UpdaterUserDriver` tạo `NSPanel` cứng `width: 600` (không có `.resizable`). Khi `UpdaterUserDriver` gọi `window.beginSheet(panel)` lên `NSApp.keyWindow`, nếu người dùng đang ở `SetupView` (`minWidth: 540` tại `Sources/Features/Setup/SetupView.swift:47`) hoặc `IntroWindow` / `WhatsNewWindow` (`width: 560`), sheet `600pt` sẽ rộng hơn cửa sổ cha.
  2. Khi `UpdaterUserDriver` mở floating `NSPanel`, `panel.title` đã hiển thị thanh tiêu đề macOS (`updates.log.title`) kèm 3 nút traffic-light thật của hệ thống, nhưng bên trong `TerminalLogPanel` lại vẽ thêm `TerminalLogView.header` với 3 chấm traffic-light giả và lặp nguyên văn tiêu đề `"Update log"` ngay bên dưới.
  3. Khi Sparkle chuyển sang trạng thái `applicationTerminated == true` và `logPanel == nil` (`UpdaterUserDriver.swift:215-219`), `NSAlert` chỉ gán `messageText` mà không thêm nút nào; theo hành vi mặc định của AppKit, `NSAlert` tự sinh nút "OK", cho phép người dùng bấm đóng hộp thoại "Đang cài đặt…" dù tiến trình cài đặt vẫn đang chạy.
- **Đề xuất sửa theo token:** Thay `.frame(width: 600)` trong `TerminalLogPanel` bằng `.frame(minWidth: 420, idealWidth: 600, maxWidth: 600)` (hoặc truyền biến thể ẩn `header` khi hiển thị trong `NSPanel` có titlebar riêng), dùng `Theme.Space.md` / `Theme.Radius.md` chuẩn, và ẩn/tùy biến thanh `header` giả khi panel đã có native titlebar. Với `showInstallingUpdate`, không trình bày `NSAlert` tự sinh nút OK khi `logPanel == nil` mà dùng `presentLogPanel(forceFloat: true)` thống nhất.

### 6. `[Layout]` Cột hành động `UserModeView` tràn chiều cao ở cửa sổ mặc định `880×600` khi ở trạng thái `.done` / `.failed`
- **Vị trí:** `Sources/UserModeView.swift:59-73, 214-241, 299-305, 434-507, 608-707`; `Sources/Features/Main/MainCards.swift:248-269, 341-344`.
- **Vấn đề:** Cửa sổ chính có `defaultSize` và `minHeight` là `600pt`. Sau khi trừ `header` (~64pt), `MainStatusBar` (29pt), và padding ngoài (`2 * Theme.Space.lg` = 32pt), cột trái `actionColumn` chỉ còn **475pt** chiều cao. Ở Agent mode (thêm `RouteRow` + spacing = 42pt), khi `vm.phase == .done` (`dropCardHeight` = 300pt cho ad-hoc) kèm `settingsCarryReport` (3 nút ở `ctaBlock` ≈ 124pt + spacing 32pt), tổng chiều cao tối thiểu đã đạt **~498pt > 475pt**. Nếu người dùng mở `SettingsCarryDetail` (không có `ScrollView` / `maxHeight`, có thể chứa hàng chục key) hoặc mở `LogExcerpt` trong `FailedCard` (tối đa 140pt), cột trái không có `ScrollView` nên toàn bộ hàng nút CTA bên dưới bị đẩy/cắt khỏi vùng nhìn thấy.
- **Đề xuất sửa theo token:** Bọc nội dung vùng card/CTA của `actionColumn` (hoặc ít nhất phần mở rộng bên trong `DeliveredCard` / `SettingsCarryDetail` với `maxHeight` + `ScrollView` như `LogExcerpt`) và cho phép `dropCard` co linh hoạt khi không gian dọc hẹp, đảm bảo `ctaBlock` luôn nằm trọn trong `minHeight: 600` ở cả Standard lẫn Agent mode.

### 7. `[Motion]` `StampIn` và `DoneMark` không tuân thủ `accessibilityReduceMotion`
- **Vị trí:** `Sources/Features/Animation/Motion.swift:77-93` (`StampIn`); `Sources/Features/BatchConvert/ConversionQueueView.swift:345-354` (`DoneMark`).
- **Vấn đề:**
  - `StampIn` tắt `scaleEffect` và `rotationEffect` khi `reduceMotion == true`, nhưng dòng 91 lại hardcode `.animation(.spring(response: 0.35, dampingFraction: 0.6).delay(delay), value: shown)` — nghĩa là ở chế độ Reduce Motion, `opacity` vẫn chạy bằng spring + `delay` thay vì `Theme.Motion.fade` (150ms, không delay) như đặc tả trong `Tokens.swift`.
  - `DoneMark` gọi `.symbolEffect(.bounce, value: landed)` trực tiếp mà không đọc `@Environment(\.accessibilityReduceMotion)`, nên biểu tượng vẫn nảy khi người dùng đã bật Reduce Motion (trái ngược với `BounceSymbolModifier` trong `MainMotion.swift`).
- **Đề xuất sửa theo token:** Trong `StampIn`, dùng `Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion)` (và chỉ cộng `.delay(delay)` khi `!reduceMotion`). Trong `DoneMark`, dùng `.bounceSymbol(landed)` từ `MainMotion.swift` thay cho `.symbolEffect(.bounce, ...)` trần.

---

## P2 — Nên sửa

### 8. `[Layout]` `SettingsView.updatesRows` thiếu `SettingsDivider()` giữa 3 hàng và lệch kiểu chữ tiêu đề
- **Vị trí:** `Sources/SettingsView.swift:397-427`.
- **Vấn đề:** Mọi card khác trong Settings (`languageRow`/`updatesRows`/`setupRow`, `signingSection`, `storeCard`, `AdvancedSettingsPage`) đều ngăn cách các `SettingsRow` bằng `SettingsDivider()`. Riêng trong `updatesRows`, 3 hàng (`Tự động kiểm tra`, `Nhận bản beta`, và hàng phiên bản + nút `Kiểm tra ngay`) xếp nối tiếp nhau không có divider, tạo cảm giác 24pt khoảng trống (2 × `Theme.Space.md`) nhưng không phân tách ranh giới hàng. Đồng thời, hàng phiên bản (dòng 418-420) dùng `titleFont: Theme.Font.mono()` và `titleColor: Theme.Colors.body` cho tiêu đề chính, lệch với toàn bộ các `SettingsRow` khác (`Theme.Font.bodyStrong()`, `Theme.Colors.ink`).
- **Đề xuất sửa theo token:** Chèn `SettingsDivider()` giữa các hàng trong `updatesRows`. Giữ tiêu đề hàng phiên bản theo chuẩn `SettingsRow` (`Theme.Font.bodyStrong()`, `Theme.Colors.ink`) và đặt chuỗi phiên bản vào `caption` (hoặc hiển thị version dạng pill/mono ở phần caption/trailing) để nhịp thị giác trong card General đồng nhất.

### 9. `[Layout]` Thanh tìm kiếm & hàng extension bị chèn ép ở độ rộng hẹp (`SettingsView` `720pt` và `RecentConversions` `360pt`)
- **Vị trí:** `Sources/SettingsView.swift:602-609, 922-991, 1205-1221`; `Sources/UserModeView.swift:65, 1090-1098`.
- **Vấn đề:**
  - Trong `UserModeView`, `RecentConversions` cố định rộng `360pt` (ruột còn `328pt`). Ở `searchRow` (dòng 1090-1098), `TextField` dùng `.textFieldStyle(.plain)` không nền/không viền/không icon kính lúp, lại nằm chung một `HStack` với `OriginFilterBar` (picker ~110pt) và `problemsToggle` (~100pt tiếng Việt), khiến ô tìm kiếm chỉ còn ~80–100pt và gần như vô hình khi trống.
  - Trong `SettingsView`, ở `minWidth: 720` (ruột card còn `482pt`, ruột hàng còn `450pt`), `storeCard` hàng đầu có `textMinWidth` (`280pt`) + `storeControlsWidth` (`232pt`) + spacing (`12pt`) = `524pt > 450pt`, khiến `ViewThatFits` luôn gập nút xuống dưới ở cửa sổ hẹp trong khi các hàng cùng card vẫn nằm ngang. Còn `extensionRow` dùng `OriginLabel` + `ExtensionHealthPill` + nút menu `28pt` chiếm tới ~260–290pt bên phải, chỉ chừa ~100–130pt cho tên và phụ đề extension.
- **Đề xuất sửa theo token:**
  - Dùng `GlassTextFieldStyle` (`.textFieldStyle(.glass)`) hoặc khung glass/surfaceElevated nhất quán kèm icon tìm kiếm cho ô search ở cả `RecentConversions` và `SettingsView`; cân nhắc tách `OriginFilterBar` xuống một hàng riêng dưới ô tìm kiếm ở cột `360pt` của `RecentConversions` để ô search giữ đủ rộng và chip lọc nguồn có cơ hội hiển thị đúng dạng chip.
  - Ở `SettingsView`, điều chỉnh `storeControlsWidth` hoặc giảm `textMinWidth` hợp lý (ví dụ `220pt`) để không gập sớm bất thường ở `720pt`.

### 10. `[Layout]` `StatusItemController`: dư thừa giữa `recentItem` và `deliveriesItem`, thiếu dấu hiệu trực quan khi có update, và ép mở Main Window khi kiểm tra cập nhật
- **Vị trí:** `Sources/Features/Shared/StatusItemController.swift:198-203, 216-217, 222-225, 239-313, 388-395`.
- **Vấn đề:**
  1. Hai submenu liền nhau `recentItem` (tối đa 5 mục bấm mở dossier + submenu con "Convert Again") và `deliveriesItem` (tối đa 8 mục cùng `history.records` nhưng toàn bộ `isEnabled = false`, không tương tác được) lặp nội dung và làm cấu trúc menu nặng nề. Khi `recent` rỗng, `recentItem` lại dùng key `menubar.deliveries.empty`.
  2. Khi menu-bar icon đang hiện chấm teal báo có bản cập nhật mới (`MenuBarIconState.look.badge == .update`), mở menu ra chỉ thấy mục `"Check for Updates"` bình thường, không có icon hoặc text báo sẵn bản mới để dẫn người dùng bấm vào.
  3. `checkForUpdates()` (dòng 393) ép gọi `MainWindow.show()` trước khi kiểm tra update dù `UpdaterUserDriver.presentSheet` (dòng 382-386) đã hỗ trợ `runModal()` khi không có `keyWindow` — việc này kéo người dùng ra khỏi app/Space đang làm việc nếu họ kiểm tra update từ menu bar.
- **Đề xuất sửa theo token:** Hợp nhất hoặc phân vai rõ giữa `recentItem` và `deliveriesItem` (tránh lặp 2 submenu cùng danh sách); bổ sung biểu tượng SF Symbol / nhãn rõ ràng cho mục cập nhật khi `Updater.shared.updateAvailable == true` (và cho mục cảnh báo sức khỏe); bỏ ép `MainWindow.show()` trong `checkForUpdates()` từ menu bar để `UpdaterUserDriver` tự chọn sheet (nếu có window sẵn) hoặc modal (nếu đang chạy nền ở menu bar).

### 11. `[Layout]` `FeedbackSheet` và `ExtensionDetailSheet` thiếu `ScrollView` cho nội dung mở rộng
- **Vị trí:** `Sources/Features/Health/FeedbackSheet.swift:89-105`; `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:48-96`.
- **Vấn đề:** Khi bật `DisclosureGroup` xem toàn bộ báo cáo (`+160pt`) hoặc xuất hiện lỗi mạng nhiều dòng ở `FeedbackSheet`, chiều cao sheet vượt quá ~620pt mà không có `ScrollView` bao ngoài phần nội dung, dễ bị cắt trên màn hình 13-inch hoặc độ phân giải thấp. Tương tự ở `ExtensionDetailSheet`, nếu extension ngoại lai (`isForeign`) có tên dài hoặc hiện thanh tiến độ, nội dung không cuộn được.
- **Đề xuất sửa theo token:** Đặt phần thân giữa (giữa header và hàng nút footer) trong `ScrollView` có giới hạn chiều cao hợp lý, giữ footer cố định luôn bấm được.

### 12. `[Layout]` `AdvancedSettingsPage.panelQueryRows` lệch bố cục `SettingsRow` chuẩn
- **Vị trí:** `Sources/Features/Advanced/AdvancedSettingsPage.swift:100-109`.
- **Vấn đề:** `TextField` nhập `?view=sidebar` nằm trong một `HStack` tách rời có `Spacer()` đẩy sang phải bên dưới hàng toggle, để trống nửa trái và khác với mọi hàng phụ thuộc khác trong Settings (như `languageChanged` trong `SettingsView.swift:334` dùng `SettingsRow` lồng bên dưới).
- **Đề xuất sửa theo token:** Đưa ô nhập `panelQuery` vào một `SettingsRow` phụ có nhãn mô tả rõ (hoặc hiển thị có điều kiện khi `overridePanelQuery` bật) với padding chuẩn `Theme.Space.lg` / `Theme.Space.md`.

### 13. `[Token]` Nhiều view dùng `.textFieldStyle(.roundedBorder)`, `.buttonStyle(.plain)` thủ công và `.font(.system(...))` thay vì token `Theme`
- **Vị trí:**
  - TextField không dùng `.glass`: `Sources/SettingsView.swift:604`, `Sources/Features/Main/WebStoreLinkSheet.swift:65`, `Sources/Features/Health/FeedbackSheet.swift:56`, `Sources/UserModeView.swift:1093`.
  - Nút ghost viết tay thay cho `.buttonStyle(.raycastGhost)`: `Sources/Features/ChromeImport/ChromeImportView.swift:283-287`, `Sources/Features/StoreButton/StoreButtonPromptSheet.swift:54-58`.
  - Nút xóa dùng `.borderedProminent` thay vì `Theme` button style: `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:50`.
  - Font hardcoded `.font(.system(...))`: `Sources/UserModeView.swift:189, 192`, `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:33`, `Sources/Features/Health/CertificateExpiryDialog.swift:56`, `Sources/Features/StoreButton/StoreButtonPromptSheet.swift:78`, `Sources/Features/Shared/ExtensionGlyph.swift:21`, `Sources/Features/Main/AgentChrome.swift:86`, `Sources/Features/Intro/IntroView.swift:92`, `Sources/SettingsView.swift:203`.
  - Spacing/Padding/Radius hardcoded: `Sources/Features/Health/FeedbackSheet.swift:66, 82, 100` (`cornerRadius: 6` + `.stroke` thay vì `Theme.Radius.sm` + `.strokeBorder`), `Sources/UserModeView.swift:1504, 1530` (`radius: 16` thay vì `Theme.Radius.xl`), `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:55` & `Sources/Features/Health/CertificateExpiryDialog.swift:94` & `Sources/Features/Advanced/SettingsSnapshotSection.swift:125` (`.padding(28)` thay vì `Theme.Space.xl`/`xxl`), `Sources/Features/Shared/TerminalLogView.swift:54, 83, 95` (`2` và `6`), `Sources/UserModeView.swift:760, 1237, 1377` (`6`).
- **Đề xuất sửa theo token:** Chuẩn hóa toàn bộ về `Theme.Font.*` (bổ sung `headingLG()`/`captionStrong()` nếu cần cho tiêu đề `20pt` của header và badge `12pt semibold`), `Theme.Space.*`, `Theme.Radius.*`, `.textFieldStyle(.glass)`, và `.buttonStyle(.raycastGhost)`.

### 14. `[Token]` Trùng lặp component và màu hệ thống trong `TerminalLogView`, `ConfettiBurst`, `ExtensionGlyph`, `SwitchFace`
- **Vị trí:**
  - `Sources/Features/Shared/TerminalLogView.swift:84-86` (`Color.red/yellow/green`)
  - `Sources/Features/Main/MainCards.swift:118-120` & `Sources/Features/BatchConvert/ConversionQueueView.swift:23-25` (`confettiColors` lặp 2 nơi với `.yellow`, `.orange`, `.pink`)
  - `Sources/Features/Shared/ExtensionGlyph.swift:6-27` vs `HistoryIcon` (`Sources/UserModeView.swift:1468-1490`)
  - `Sources/Theme.swift:470` (`SwitchFace` dùng `.shadow(color: Theme.Colors.ink.opacity(0.18), ...)` — trong Dark mode `ink` là `0xF5F5F7` nên bóng dưới nút gạt bị biến thành viền phát sáng trắng!).
- **Đề xuất sửa theo token:**
  - Thay shadow trong `SwitchFace` bằng màu tối cố định (`Color.black.opacity(0.22)` hoặc token shadow riêng) thay vì `Theme.Colors.ink`.
  - Đưa `confettiColors` về một định nghĩa dùng chung từ `Theme.Colors`.
  - Gộp `ExtensionGlyph` và `HistoryIcon` (hoặc đồng nhất bán kính `Theme.Radius.xs`/`sm`, kích thước, nền glass và font `Theme.Font.caption()`).
  - Trong `TerminalLogView`, thay `Color.red/yellow/green` ở 3 chấm header bằng `Theme.Colors.accentRed/accentYellow/accentGreen` (hoặc khai báo token decorative trong `Theme.Colors`).

### 15. `[Motion]` Nhiều animation và stagger dùng hằng số rời rạc thay vì `Theme.Motion`, xung đột animation ở `sectionBlock`, và thiếu transition ở `ReadyCard` / `TerminalLogPanel`
- **Vị trí:**
  - Animation hardcoded ngoài `Theme.Motion`: `Sources/Theme.swift:417, 476`, `Sources/SettingsView.swift:100, 984, 1247`, `Sources/UserModeView.swift:84`, `Sources/Features/Animation/RouteRun.swift:53`, `Sources/Features/Setup/SetupView.swift:559-563`, `Sources/Features/AgentMode/DuckMark.swift:254`.
  - Stagger không đồng nhất: `Sources/Features/Intro/IntroView.swift:190` (`0.06 * index`, không giới hạn trần), `Sources/Features/Main/WorkspaceGrid.swift:146` (`0.06 * min(position - 1, 8)`), khác với `Theme.Motion.entranceDelay` (`0.02 * min(index, 10)`).
  - Xung đột animation đóng/mở nhóm ở `Sources/SettingsView.swift:735-752, 762` và `Sources/UserModeView.swift:976-993, 1160`: vừa dùng `withAnimation(Theme.Motion.snappy)` khi bấm nút, vừa gắn `.animation(Theme.Motion.gentle, value: collapsed)` lên `Group`, vừa có `rowEntrance` delay.
  - `Sources/Features/Main/MainCards.swift:97`: `ReadyCard` khai báo `.transition(...)` cho trạng thái sau `vm.inspecting`, nhưng `UserModeView` chỉ gắn `.animation(..., value: vm.phase)` chứ không gắn cho `vm.inspecting`, nên chuyển từ spinner sang thông tin extension bị cắt cứng không có transition.
  - `Sources/Features/Shared/TerminalLogView.swift:64-68, 146-149`: `onChange(of: shown.count)` ép cuộn xuống đáy liên tục mỗi `50ms` dù người dùng đang cuộn lên đọc dòng cũ; nút Cancel biến mất không có transition.
  - `Sources/Features/Main/MainMotion.swift:24-26`: `runningGear(_:)` không tự kiểm tra `@Environment(\.accessibilityReduceMotion)` như `BounceSymbolModifier` và `PulseSymbolModifier` cùng file.
  - Trùng helper hiệu ứng symbol giữa `Sources/SettingsView.swift:1319-1336` và `Sources/Features/Main/MainMotion.swift:8-26`.
- **Đề xuất sửa theo token:**
  - Chuyển các spring/timing về `Theme.Motion.snappy`, `Theme.Motion.micro`, `Theme.Motion.gentle`, `Theme.Motion.durationStandard`, `Theme.Motion.fade` thông qua `Theme.Motion.pick(...)`.
  - Cho `SetupWelcome` dùng `Theme.Motion.fade` khi `reduceMotion == true` và `Theme.Motion.gentle` khi bình thường; cho `DuckMark.adoptRest` bọc `withAnimation(Theme.Motion.fade)` khi `reduceMotion == true`.
  - Đưa `runningGear` dùng `ViewModifier` đọc `accessibilityReduceMotion` nội bộ và xóa cặp wrapper trùng trong `SettingsView.swift`.
  - Bỏ animation trùng trên `Group` của `sectionBlock`, chỉ giữ một nguồn điều khiển nhịp đóng/mở; thêm `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: vm.inspecting)` ở `ReadyCard` và ở `TerminalLogPanel` cho nút Cancel; chỉ auto-scroll trong `TerminalLogView` khi người dùng đang ở gần đáy hoặc mới mở panel.

---

## P3 — Nice-to-have

### 16. `[Layout / Token]` Đồng nhất nền sheet (`AmbientBackground` vs `Theme.Colors.canvas` vs không nền)
- **Vị trí:** `Sources/Features/Health/CertificateExpiryDialog.swift:40-96` (không khai báo `.background`), `Sources/Features/Main/AdHocGuideSheet.swift:63` / `StoreButtonPromptSheet.swift:71` / `OfficialVersionNotice.swift:238` / `ChromeImportView.swift:96` (`AmbientBackground()`), `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:99` / `UninstallConfirmSheet.swift:57` / `WebStoreLinkSheet.swift:91` / `FeedbackSheet.swift:131` / `SettingsSnapshotSection.swift:127` (`Theme.Colors.canvas`).
- **Vấn đề:** Các sheet mở ra dùng nền không đồng nhất (sheet có aurora `AmbientBackground`, sheet dùng nền phẳng `canvas`, riêng `CertificateExpiryDialog` bỏ trống hoàn toàn).
- **Đề xuất sửa theo token:** Quy ước rõ sheet dùng nền phẳng `Theme.Colors.canvas` (kèm card `Theme.Colors.surface` / `liquidGlass`) còn cửa sổ chính/setup dùng `AmbientBackground()`, và bổ sung `.background(Theme.Colors.canvas)` cho `CertificateExpiryDialog`.

### 17. `[Token]` Hai biến thể dấu đóng `AgentStamp` khác kích thước, bán kính và góc nghiêng
- **Vị trí:** `Sources/Features/Main/AgentChrome.swift:81-99` (`11pt`, `Theme.Radius.sm`, `-12°`) và `Sources/Features/Intro/IntroView.swift:90-100` (`12pt`, `Theme.Radius.xs`, `-4°`), so với `TransformationOverlay.swift:77-88` (`15pt`, `Theme.Radius.sm`, `-12°`, `Theme.Colors.tealBright`).
- **Vấn đề:** Cùng một motif con dấu mật trong Agent mode nhưng thông số viền/bo góc/font rải rác 3 nơi.
- **Đề xuất sửa theo token:** Tách thành một component/preset dùng chung trong `Sources/Design/` với các size `compact` / `regular` / `hero`.

### 18. `[Layout]` `TerminalLogView` chưa có viền `hairline` như các khối code/log khác
- **Vị trí:** `Sources/Features/Shared/TerminalLogView.swift:71-73` so với `Sources/Features/Health/FeedbackSheet.swift:82, 100` và `Sources/Features/Health/CertificateExpiryDialog.swift:80-81`.
- **Vấn đề:** Ở Light mode, nền `surfaceElevated` (`0xF0F0F2`) đặt trên nền sheet sáng thiếu đường viền phân tách mảnh `Theme.Colors.hairline` nên rìa khung terminal hơi mờ so với các hộp log khác trong app.
- **Đề xuất sửa theo token:** Thêm `.overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).strokeBorder(Theme.Colors.hairline, lineWidth: 1))` cho `TerminalLogView`.

### 19. `[Motion]` `StatusItemController` bỏ qua crossfade dù comment ghi Reduce Motion giữ opacity fade
- **Vị trí:** `Sources/Features/Shared/StatusItemController.swift:93-105, 119-120`.
- **Vấn đề:** Comment ở dòng 120 viết *"Opacity only and one shot, which is the shape Reduce Motion would keep anyway"*, nhưng dòng 95 lại chặn `crossfade` khi `accessibilityDisplayShouldReduceMotion` bật.
- **Đề xuất sửa theo token:** Giữ hành vi tắt bounce (`bounceIfUpdateAppeared`) dưới Reduce Motion; cân nhắc giữ cross-fade opacity (hoặc đồng bộ comment với hành vi swap trực tiếp để code và comment khớp nhau).

---

## Tổng hợp đối chiếu 4 nhóm audit & các surface trọng tâm

| Nhóm / Surface | Điểm đạt | Điểm cần xử lý chính |
|---|---|---|
| **1. Token consistency** | Hệ thống token `Theme.Colors` / `Theme.Space` / `Theme.Radius` / `Theme.Font` đầy đủ | Rò rỉ `.blue`, `.red/.yellow/.green`, `.font(.system)`, padding `28`/`6`, `.roundedBorder`, trùng `SettingsPill`/`ExtensionGlyph`/symbol helpers (#12, #13, #14, #17) |
| **2. Layout** | Chia cột `UserModeView` và sidebar `SettingsView` mạch lạc, có `ViewThatFits` | `"$ $ "` ở log (#4), sheet `TerminalLogPanel` 600pt tràn window 540–560pt (#5), `actionColumn` tràn chiều cao 600pt (#6), thiếu divider `updatesRows` (#8), search row hẹp (#9), menu bar dư thừa `deliveriesItem` (#10), `FeedbackSheet` thiếu scroll (#11) |
| **3. Contrast** | `ContrastTests` khóa `canvas` và `surface` | Bỏ sót `surfaceElevated` & `surfaceCard` khiến `mute` fail AA (#1); pill/badge không tách `textTint` (#2); `accentRed` làm text & nền nút trắng (#3); `SwitchFace` bóng trắng ở Dark mode (#14) |
| **4. Motion** | `Theme.Motion.pick`, `WindowVisibilityReader`, các motion đều one-shot không loop vô hạn ở idle | `StampIn` & `DoneMark` rò animation dưới Reduce Motion (#7); animation & stagger hardcoded ngoài `Theme.Motion`, xung đột đóng/mở nhóm, `ReadyCard` thiếu transition (#15) |

---

## Unresolved Questions

1. **Menu bar (`StatusItemController`):** Hai submenu `recentItem` (tối đa 5 mục, bấm mở dossier) và `deliveriesItem` (tối đa 8 mục, disabled chỉ để xem) có chủ đích tồn tại song song hay nên hợp nhất thành một danh sách duy nhất có trạng thái + hành động?
2. **`TerminalLogPanel` sheet trên cửa sổ hẹp:** Khi `UpdaterUserDriver` trình bày log sheet tự động từ background check trên `SetupView` (540pt) hoặc `IntroWindow` (560pt), sản phẩm ưu tiên cho `TerminalLogPanel` co linh hoạt theo cửa sổ cha (`minWidth: 420`) hay luôn mở dưới dạng floating `NSPanel` độc lập cho flow tự cập nhật app?
3. **Nền `Theme.Colors.primary` trên pill tint:** Với các chip/badge dùng chữ `Theme.Colors.primary` trên nền `primary.opacity(0.15)` ở trên `surfaceElevated` (`3.99:1` Light / `4.15:1` Dark), PM muốn thêm token `Theme.Colors.primaryText` (tối hơn ở Light, sáng hơn ở Dark) hay đổi chữ các badge đó sang `Theme.Colors.ink` giống `summaryChip` ở `RecentConversions`?
