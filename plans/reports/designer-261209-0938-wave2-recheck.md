# Designer Wave 2 Re-Audit — Vibeduck (Agent Duck)

**Ngày:** 2026-12-09 09:38 (Asia/Saigon)
**Vai trò:** Designer (Read-only Audit)
**Phạm vi:** `git diff 7513b80..HEAD` (9 commit local trên `main`, chưa push), đối chiếu với [designer-261208-1228-ui-audit.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261208-1228-ui-audit.md) và [developer-261208-1354-ui-p1-wave.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261208-1354-ui-p1-wave.md).

---

## Tóm tắt kết quả

Toàn bộ **6/6 P1** trong phạm vi wave 2 (`P1-1`, `P1-2`, `P1-3`, `P1-5`, `P1-6`, `P1-7`) đều **RESOLVED** đúng theo hệ thống token `Theme` / `Theme.Motion`. Cả **3 điểm PM yêu cầu phê riêng** đều **AGREE**. Không phát hiện regression P1/P2 mới từ 9 commit; ghi nhận 3 điểm P3 nhỏ về phủ test contrast, cấu trúc `RaycastDestructiveButtonStyle`, và vị trí `AgentStamp` khi card cuộn.

*(Ghi chú ngữ cảnh: `P1-4` về tiền tố `"$ $ "` trong `UpdaterUserDriver` đã được xử lý trước mốc `7513b80`; các mục `P2 #8–#15` và `P3 #16–#19` trong audit 2026-12-08 nằm ngoài phạm vi wave P1 này.)*

---

## 1. Kiểm chứng từng P1

### P1-1 — `surfaceElevated` / `surfaceCard` vào `LightHex`/`DarkHex`; `mute` ≥ 4.5:1 trên 4 bậc; `HealthBanner` dùng `body`
- **Trạng thái:** **RESOLVED**
- **Bằng chứng code & line mới:**
  - `Sources/Theme.swift:34-35, 75-76, 99-100`: `surfaceElevated` (`0xF0F0F2` / `0x2A2A2E`) và `surfaceCard` (`0xEAEAEC` / `0x323237`) đã nằm trong `LightHex` / `DarkHex`.
  - `Sources/Theme.swift:79, 86-87, 89, 103`: `LightHex.mute = 0x646469`, `DarkHex.mute = 0xA0A0A8`; đồng thời điều chỉnh `LightHex.ashText = 0x66666D`, `LightHex.accentGreenText = 0x12703F`, `LightHex.accentYellowText = 0x826108`.
  - `Tests/ContrastTests.swift:44-47, 74-96`: `Scheme.ladder` kiểm tra toàn bộ text token trên đủ 4 bậc (`canvas`, `surface`, `surfaceElevated`, `surfaceCard`).
  - `Sources/Features/Health/HealthBanner.swift:200-202`: dòng `progress` đổi từ `mute` sang `Theme.Colors.body`. `PercentLoader` bên dưới (`Sources/Design/Components.swift:182`) giữ `Theme.Colors.mute`, nhưng nhờ `LightHex.mute` sẫm xuống `0x646469` nên trên nền banner vàng (`accentYellowText` 12% trên `canvas`) vẫn đạt ≥ 4.5:1.
- **Kiểm chứng toán học WCAG 2.x:**
  - Light `mute` (`0x646469`): `5.40:1` (`canvas`), `5.88:1` (`surface`), `5.17:1` (`surfaceElevated`), `4.90:1` (`surfaceCard`).
  - Dark `mute` (`0xA0A0A8`): `6.69:1` (`canvas`), `6.11:1` (`surface`), `5.51:1` (`surfaceElevated`), `4.91:1` (`surfaceCard`).
  - Ba token Light đi cùng trên `surfaceCard`: `ashText` `4.74:1`, `accentGreenText` `5.12:1`, `accentYellowText` `4.77:1`.
  - Trong `HealthBanner` (`accentYellowText` 12% trên `canvas`): `body` đạt `8.86:1` Light / `9.00:1` Dark; `mute` của `PercentLoader` đạt `4.59:1` Light / `5.12:1` Dark.

### P1-2 — `primaryText` + `accentBlue`/`accentBlueText` đúng pattern `...Text`; 8 pill/badge tách `tint`/`textTint`; không còn `.blue` hệ thống
- **Trạng thái:** **RESOLVED**
- **Bằng chứng code & line mới:**
  - `Sources/Theme.swift:28, 54, 64, 71, 83, 88, 95, 107, 112`: thêm `primaryText` (`0x0F5551` Light / `0x3FCBBD` Dark) và cặp `accentBlue`/`accentBlueText` (`0x0A6FD8`/`0x0A57B0` Light; `0x4A9BFF`/`0x64A8FF` Dark). `Tests/ContrastTests.swift:84-85, 144-156, 168` khóa các token mới (riêng `primaryText` đạt ≥ `5.88:1` Light và ≥ `5.08:1` Dark trên tint `12%–18%` qua cả 4 bậc surface).
  - Toàn bộ 8 điểm pill/badge (bao gồm cả `PhaseStepper` vốn cùng lỗi) đã tách `tint` / `textTint` và hạ nền tint về `0.12`:
    1. `Sources/Features/Shared/OriginLabel.swift:17-33, 57-79` (`.own` → `accentGreen`/`accentGreenText`; `.converted` → `primary`/`primaryText`; `.appStore` bỏ `.blue` sang `accentBlue`/`accentBlueText`; `.native` → `mute`/`body`).
    2. `Sources/SettingsView.swift:520-525, 1280-1300` (`SettingsPill` tách `tint`/`textTint`, nền `0.12`; giữ `SettingsPill` thay vì thay bằng `StatusPill` để không làm đổi icon `circle` sang `shield.lefthalf.filled` — hợp lý).
    3. `Sources/Features/Setup/SetupView.swift:188, 282-296` (`TagPill` khóa nội bộ cặp `accentYellowText` trên `accentYellow.opacity(0.12)`: `4.82:1` trên `canvas`, `5.22:1` trên `surface`).
    4. `Sources/Features/ChromeImport/ChromeImportView.swift:260-268` (`settingsBadge`: `primaryText` trên `primary.opacity(0.12)`).
    5. `Sources/Features/StoreButton/StoreButtonPromptSheet.swift:76-81` (vòng tròn số bước: `primaryText` trên `primary.opacity(0.12)`).
    6. `Sources/Features/BatchConvert/ConversionQueueView.swift:149, 160, 203, 210` (`show_log`, nền active `0.12`, trạng thái `.preparing` / `.converting` dùng `primaryText`).
    7. `Sources/Features/Main/WorkspaceGrid.swift:206-217` (`busyChip`: `primaryText` trên `primary.opacity(0.12)`).
    8. `Sources/Features/Main/PhaseStepper.swift:66-72` (`ConvertingCard` badge: `primaryText` trên `primary.opacity(0.12)`).
  - Quét toàn bộ `Sources/`: không còn `.blue` hệ thống.

### P1-3 — `accentRedText` cho chữ; nút destructive đạt AA
- **Trạng thái:** **RESOLVED**
- **Bằng chứng code & line mới:**
  - `Sources/Features/CompatibilityCheck/CompatibilityNotice.swift:12`: dùng `Theme.Colors.accentRedText` (`5.04:1` trên `canvas`, `5.49:1` trên `surface`).
  - `Sources/Features/Main/WebStoreLinkSheet.swift:74`: lỗi dùng `Theme.Colors.accentRedText`.
  - `Sources/Theme.swift:383-402, 426-428` và `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:49-50`: bỏ `.borderedProminent` + `.tint(Theme.Colors.accentRed)`, dùng `.buttonStyle(.raycastDestructive)` (`RaycastDestructiveButtonStyle`) nền đặc `Theme.Colors.accentRedText`, chữ `Theme.Colors.onPrimary` (`5.49:1` Light / `6.76:1` Dark, pin bởi `Tests/ContrastTests.swift:111-118`).
  - Các vị trí còn lại dùng `Theme.Colors.accentRed` trong `Sources/` đều là icon độc lập (≥ 3:1 WCAG 1.4.11) hoặc nền/viền `opacity`.

### P1-5 — Panel co theo content, ẩn header giả trong `NSPanel`, bỏ `NSAlert` trơ khi installing
- **Trạng thái:** **RESOLVED**
- **Bằng chứng code & line mới:**
  - `Sources/Features/Shared/TerminalLogView.swift:45, 55, 143, 149-150, 166`: `TerminalLogView` và `TerminalLogPanel` thêm `showsHeader: Bool = true`; đổi `.frame(width: 600)` sang `.frame(minWidth: 420, idealWidth: 600, maxWidth: 600)`.
  - `Sources/UpdaterUserDriver.swift:413-417, 436-444, 479`: `logPanelWidth(content:host:)` kẹp bề rộng theo `host?.contentLayoutRect.width - Theme.Space.xxl` với sàn `420pt` (`SetupView` `540pt` → `508pt`, `Intro`/`WhatsNew` `560pt` → `528pt`; pin bởi `Tests/UpdaterTerminationRetryTests.swift:61-85`). `UpdateLogSheet` truyền `showsHeader: false` vì `NSPanel` đã có native titlebar; trong khi `SettingsView.swift:165-170` (dùng SwiftUI `.sheet`) giữ mặc định `showsHeader: true`.
  - `Sources/UpdaterUserDriver.swift:213-218`: `showInstallingUpdate` bỏ `NSAlert` không nút (vốn bị AppKit tự thêm nút OK cho phép đóng mất thông báo đang cài) và gọi thống nhất `presentLogPanel(forceFloat: true)`.

### P1-6 — Sàn card trả chiều cao `RouteRow` ở agent mode + thân card tự cuộn; hierarchy/spacing theo token và khả năng tiếp cận CTA trong `600pt`
- **Trạng thái:** **RESOLVED**
- **Bằng chứng code & line mới:**
  - `Sources/UserModeView.swift:52, 303-326, 346, 350, 401-413`: khai báo `routeRowHeight = 26`, `dropCardFloor` trừ `routeRowHeight + Theme.Space.lg` (`42pt`) khi `mode == .agent` (`300 → 258pt`, `230 → 188pt`); `cardBody` dùng `ViewThatFits(in: .vertical)` chọn giữa `cardContent` tĩnh (giữ căn giữa bình thường khi vừa khung) và `ScrollView { cardContent }` cho `.done` / `.failed`.
  - `Sources/Features/Main/MainCards.swift:248-263`: `SettingsCarryDetail` giới hạn `maxHeight: 96` + `ScrollView` đồng bộ với `LogExcerpt` (`140pt`).
- **Kiểm chứng hierarchy, spacing & chiều cao ở `minHeight: 600`:**
  - Toàn bộ spacing/padding token được giữ nguyên: outer padding `Theme.Space.lg` (`16pt`), khoảng cách cột `Theme.Space.lg` (`16pt`), padding ruột card `Theme.Space.xl` (`24pt`), khoảng cách hàng CTA `Theme.Space.sm` (`8pt`), chiều cao nút `36pt`.
  - Cột trái còn `472pt` (`600 - 67 header - 29 statusBar - 32 padding`).
  - Ở trạng thái `.done` (ad-hoc, có `settingsCarryReport` 3 hàng CTA = `124pt`):
    - Standard: `300 + 16 + 124 = 440pt` (dư `32pt`).
    - Agent: `26 + 16 + 258 + 16 + 124 = 440pt` (dư `32pt`), giữ `ctaBlock` tại đúng cùng tọa độ Y giữa hai mode.
    - Khi mở `SettingsCarryDetail` (hoặc `LogExcerpt` ở `.failed`, kể cả khi có thêm dòng lỗi `reportSend == .failed`), `VStack` cấp phần còn lại (`~290pt` ở `.done` Agent mode, `~254–290pt` ở `.failed`), `ViewThatFits` chuyển ruột card sang `ScrollView`, nên toàn bộ nút CTA luôn nằm gọn và chạm được trong `600pt` ở cả hai mode.

### P1-7 — `StampIn` qua `Theme.Motion.pick` khi Reduce Motion; `DoneMark` dùng `.bounceSymbol`
- **Trạng thái:** **RESOLVED**
- **Bằng chứng code & line mới:**
  - `Sources/Features/Animation/Motion.swift:90, 95`: `StampIn` dùng `Theme.Motion.pick(Theme.Motion.bouncy, reduceMotion: reduceMotion)` và chỉ áp `.delay(delay)` khi `!reduceMotion` (`reduceMotion ? animation : animation?.delay(delay)`), khớp fallback `Theme.Motion.fade` (150ms, không delay) trong `Tokens.swift`.
  - `Sources/Features/BatchConvert/ConversionQueueView.swift:352`: `DoneMark` đổi sang `.bounceSymbol(landed)` (`Sources/Features/Main/MainMotion.swift:8-10, 29-41`).

---

## 2. Phê duyệt riêng 3 điểm Developer làm khác brief

### Điểm 1 — Làm sẫm 4 text token Light (`mute`, `ashText`, `accentGreenText`, `accentYellowText`)
- **Quyết định:** **AGREE**
- **Lý do:**
  - `surfaceCard` (`0xEAEAEC`) là bậc nền tối nhất trong thang Light và đồng thời làm lớp tint `45%` cho `liquidGlass` trên macOS < 26, nên buộc mọi text token đạt ≥ 4.5:1 trên bậc này là nhất quán với kiến trúc token.
  - Mức dịch chuyển nhỏ và bảo toàn nguyên vẹn nhịp phân bậc thị giác:
    - Thang neutral vẫn tách bậc rõ: `ink` (`14.01:1`) → `body` (`9.45:1`) → `mute` (`0x6E6E73` → `0x646469`, `4.90:1`) → `ashText` (`0x6C6C73` → `0x66666D`, `4.74:1`) trên `surfaceCard`; khoảng cách giữa `body` và `mute` vẫn lớn nên thông tin phụ không bị trộn vào body text.
    - `accentGreenText` (`0x147A46` → `0x12703F`, `5.12:1`) giữ rõ sắc xanh lá, không bị nhập tông với teal `primaryText` (`0x0F5551`).
    - `accentYellowText` (`0x8A680F` → `0x826108`, `4.77:1`) giữ sắc hổ phách ấm thay vì ngả nâu xỉn.
    - Lợi ích phụ: `PercentLoader` bên trong `HealthBanner` (dùng `mute` trên nền vàng 12%) tự động vượt ngưỡng từ `4.00:1` lên `4.59:1`.

### Điểm 2 — Card `Delivered` nhận hit test để thân card tự cuộn
- **Quyết định:** **AGREE**
- **Lý do:**
  - `cardPicks` (`Sources/UserModeView.swift:388-390`) là `false` khi `vm.phase == .done`, nên không có nút `reselect()` ẩn phía sau `DeliveredCard`; mọi lớp trang trí (`ConfettiBurst` ở `MainCards.swift:211`, `AgentStamp` qua `.agentDecoration` ở `Components.swift:117`, viền/tint ở `UserModeView.swift:353-361`) đều giữ `.allowsHitTesting(false)`.
  - Bỏ `.allowsHitTesting(false)` trên `DeliveredCard` chỉ mở quyền nhận thao tác cuộn cho `SettingsCarryDetail` và thân card khi chật, không tạo ra hành động click ngoài ý muốn nào, giữ đúng nguyên tắc UX "kết quả đứng yên chờ chọn CTA bên dưới".
  - Ở Agent mode tại `600pt` khi mở carry list có tồn tại cuộn lồng (`ScrollView` của `cardBody` bọc `ScrollView` của `SettingsCarryDetail`), nhưng là đánh đổi hợp lý để cả danh sách dài lẫn CTA đều truy cập được.

### Điểm 3 — Nút destructive nền `accentRedText` + chữ `onPrimary`
- **Quyết định:** **AGREE**
- **Lý do:**
  - Đạt WCAG AA ở cả hai chế độ: `5.49:1` Light (`0xFFFFFF` trên `0xCE1D23`) và `6.76:1` Dark (`0x0A1A1E` trên `0xFF7378`), khắc phục hẳn mức `3.91:1` của `accentRed`.
  - Vẫn đọc rõ là hành động destructive: `0xCE1D23` là đỏ tín hiệu bão hòa (không bị ngả nâu), đặt ở dạng solid fill tương phản mạnh với nút Cancel dùng `.raycastGhost` bên cạnh (`UninstallConfirmSheet.swift:45-50`), và tránh đúng lỗi Liquid Glass đặt chữ trắng lên nền kính sáng mờ.

---

## 3. Findings mới phát hiện

Không có P1 hoặc P2 mới từ diff wave 2. Ba điểm **P3** nhỏ ghi nhận trong quá trình rà lại:

1. **P3 `[Contrast / Tests]` `ContrastTests.testStatusTextMeetsAAOnItsPillTint` chỉ kiểm trên `surface` (`Tests/ContrastTests.swift:122-137`):**
   - Khác với `testPrimaryTextMeetsAAOnItsBadgeTint` (đã quét cả 4 bậc `ladder`), `testStatusTextMeetsAAOnItsPillTint` chỉ test `over: scheme.surface` và chưa bao gồm `OriginLabel.appStore` / `TagPill`.
   - Khi tính trên `surfaceCard`: Dark `accentBlueText` (`0x64A8FF`) trên `accentBlue` 12% (`0x4A9BFF`) đạt `4.84:1` trên `surfaceElevated` (hover của `RecentConversions`) nhưng còn **`4.35:1`** nếu rơi lên `surfaceCard`; tương tự `accentRedText` trên `accentRed` 15% đạt `4.53:1`/`4.86:1` trên `surface` nhưng xuống `4.02:1` (Light) / `4.38:1` (Dark) nếu đặt lên `surfaceElevated`. Hiện các pill này chủ yếu nằm trên `surface` hoặc `surfaceElevated` (chưa vỡ thực tế), nên ở mức cần khóa phòng ngừa nếu tái sử dụng.
2. **P3 `[Token]` `RaycastDestructiveButtonStyle` ép `.frame(maxWidth: .infinity)` trong `ButtonStyle` (`Sources/Theme.swift:393`):**
   - `RaycastPrimaryButtonStyle` (`Theme.swift:329-350`) và `RaycastTertiaryButtonStyle` (`Theme.swift:358-373`) để caller tự chọn độ rộng, còn `RaycastDestructiveButtonStyle` gán cứng `.frame(maxWidth: .infinity)` bên trong style. Hiện mới chỉ `UninstallConfirmSheet` dùng nên chưa ảnh hưởng, nhưng sẽ cản trở nếu sau này cần nút destructive kích thước gọn trong banner hoặc hàng ngang hẹp.
3. **P3 `[Layout]` `AgentStamp` cuộn theo thân `DeliveredCard` khi tràn dọc (`Sources/Features/Main/MainCards.swift:215-218`):**
   - Vì `.agentDecoration` gắn trên nội dung bên trong `DeliveredCard`, khi `ViewThatFits` chuyển sang `ScrollView` ở `600pt` (Agent mode mở carry list), con dấu `CLASSIFIED` cuộn cùng nội dung thay vì ghim cố định ở góc card. Chấp nhận được, chỉ là chi tiết hoàn thiện nhẹ.

---

## 4. Unresolved Questions

1. PM có muốn mở rộng `ContrastTests.testStatusTextMeetsAAOnItsPillTint` sang cả `surfaceElevated` và `OriginLabel`/`TagPill` trong đợt cleanup P2/P3 tiếp theo để tránh hồi quy nếu pill màu đỏ/xanh được đặt lên hàng hover không?
