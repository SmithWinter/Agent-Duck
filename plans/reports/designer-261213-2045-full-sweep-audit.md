# Designer UI/UX Full Sweep Audit (Wave 6)

- **Ngày quét:** 2026-12-13
- **HEAD:** `34e0ffd1` (nhánh `main`)
- **Phạm vi:** Toàn bộ bề mặt UI/UX hiện tại (cửa sổ chính, Settings, Welcome/Tour & What's New, Setup, ExtensionDetail/Uninstall/UndoRemoval, Health UI/Menu bar/Notifications, `Sources/Design/` + `Theme`, và `Resources/Localization/copy/*.json`), đối chiếu backlog cũ ([uiux-review-20261207.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/uiux-review-20261207.md)) và residual wave 4 ([uiux-wave-4-qc-20261204.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/uiux-wave-4-qc-20261204.md)).
- **Phương pháp:** Đọc mã nguồn tĩnh (read-only), tính toán lại tỷ lệ tương phản WCAG 2.x trực tiếp trên bảng màu `LightHex` / `DarkHex` và chạy kiểm tra `python3 -I scripts/gen-copy.py --check` (`ok copy tables match the JSON (585 keys)`). Không sửa code/test/docs, không mở GUI.

---

## 1. Re-status backlog cũ (`uiux-review-20261207.md`) & Wave 4 residual

| ID | Mô tả cũ | Trạng thái | Dẫn chứng tại HEAD `34e0ffd1` |
|---|---|---|---|
| **F1 / P1** | Pill lệch hàng giữa record row và native row trong section hỗn hợp của Settings | **FIXED** | [SettingsView.swift:97](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L97), [SettingsView.swift:849-856](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L849-L856), [SettingsView.swift:992-1018](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L992-L1018); `OriginLabel` đứng đầu `trailing` ở cả hai loại hàng, native row giữ chỗ vô hình 28pt khớp `rowMenuSlotWidth` (ghim trong [ListRowLayoutTests.swift:14-16](/Users/merlindumbledore/Projects/Vibeduck/Tests/ListRowLayoutTests.swift#L14-L16)). |
| **F2 / P2** | Status mark đổi tức thì trong danh sách chính | **FIXED** | [UserModeView.swift:1612-1617](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1612-L1617): `StatusMarkView` dùng `.contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))` và `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: symbol)`. |
| **F3 / P3** | Độ rộng pill `OriginLabel` giật cục khi đổi origin | **FIXED** | [OriginLabel.swift:38-39](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L38-L39), [OriginLabel.swift:78](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L78): thêm `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: text)` trong `chip`. |
| **F4 / P4** | Mark mới cho nhóm foreign/native bật ra không có entrance | **FIXED** | [UserModeView.swift:1603](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1603), [UserModeView.swift:1618-1619](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1618-L1619): `StatusMarkView` dùng `StampIn(shown: shown, from: 1.4, tilt: -8)` một lần khi appear; Reduce Motion giữ fade 150ms ([Motion.swift:77-97](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift#L77-L97)). |
| **P5** | Stagger có giới hạn theo index khi row xuất hiện theo section | **FIXED** | [Tokens.swift:40-51](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift#L40-L51): `entranceDelay` giới hạn tối đa index 10 (`* 0.02s`), dùng qua `rowEntrance` ở cả [UserModeView.swift:1030-1037](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1030-L1037) và [SettingsView.swift:756-762](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L756-L762). |
| **P6** | Native row bấm được để mở System Settings -> Extensions | **FIXED** | [ExtensionRecovery.swift:87-88](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/ExtensionRecovery.swift#L87-L88), [UserModeView.swift:1241-1243](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1241-L1243), [SettingsView.swift:829-831](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L829-L831): cả hai danh sách bọc `nativeRow` trong `Button` mở `ExtensionOrigin.systemExtensionsURL`. |
| **P7** | Thanh chip origin có số đếm ở cửa sổ rộng + `ViewThatFits` fallback về menu | **FIXED** | [OriginLabel.swift:134-170](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L134-L170) (`OriginFilterBar`), gắn tại [UserModeView.swift:1126](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1126) và [SettingsView.swift:624](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L624). *(Xem P2-1 bên dưới về bố cục hàng này trong Settings.)* |
| **Wave 4 F1** | Pulse dim tick bị ghi đè khi rơi vào cửa sổ cross-fade 200ms ở menu bar | **FIXED** | [StatusItemController.swift:95-104](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L95-L104), [StatusItemController.swift:130](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L130), [StatusItemController.swift:398-428](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L398-L428): nhánh swap trực tiếp gọi `fade.claimForSwap()` tăng `generation`, khôi phục opacity và vô hiệu hoá completion của fade cũ (pin bởi [MenuBarFadeStateTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/MenuBarFadeStateTests.swift)). |

---

## 2. Findings mới (Xếp hạng P1 / P2 / P3)

### P1 — Lỗi thực sự / Hỏng logic hiển thị hoặc vi phạm WCAG AA

1. **[Settings -> Extensions] Empty state sai ngữ cảnh khi chỉ có native extensions và filter trả rỗng**
   - **Bề mặt:** `SettingsView` -> Extensions.
   - **Mô tả:** Nhánh kiểm tra danh sách trống kiểm tra `filteredNative.isEmpty` (đã qua bộ lọc) thay vì `vm.nativeExtensions.isEmpty` (danh sách gốc). Khi người dùng chưa convert extension nào nhưng Safari có sẵn native extensions, chỉ cần gõ search không khớp hoặc bật toggle "Cần chú ý", màn hình hiển thị nhầm `"Chưa có extension nào được chuyển đổi"` thay vì thông báo filter/search rỗng.
   - **Dẫn chứng:** [SettingsView.swift:645-665](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L645-L665) (so với logic đúng ở [UserModeView.swift:1006-1021](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1006-L1021)).
   - **Đề xuất:** Đổi điều kiện ở [SettingsView.swift:645](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L645) thành `if history.records.isEmpty && vm.nativeExtensions.isEmpty`.

2. **[Removed State] Copy hướng dẫn "Convert Again / Remove" nhưng `SettingsView` row menu và `ExtensionDetailSheet` thiếu hành động tương ứng**
   - **Bề mặt:** `SettingsView` row menu & `ExtensionDetailSheet`.
   - **Mô tả:** Khi một extension bị gỡ bên ngoài app (`isRemovedExternally`), `extension.detail.removed_note` nói rõ người dùng *"có thể chuyển đổi lại hoặc gỡ mục này khỏi lịch sử"*, và comment tại `SettingsView.swift:1038` cũng ghi *"Convert again is the action the removed row offers"*. Thực tế, `SettingsView.extensionMenu` không có nút `Convert Again`, còn `ExtensionDetailSheet.actionButtons` chỉ có 3 nút (`Reveal in Finder`, `Re-sign` — cả hai bị disable khi app không còn trên đĩa — và `Done`), không có `Convert Again` lẫn `Remove`. Chỉ context menu chuột phải ở cửa sổ chính mới có `Convert Again`.
   - **Dẫn chứng:** [SettingsView.swift:1033-1067](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1033-L1067), [ExtensionDetailSheet.swift:102-109](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L102-L109), [ExtensionDetailSheet.swift:156-188](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L156-L188), [copy-settings.json:292-301](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L292-L301).
   - **Đề xuất:** Thêm nút `main.recent.reconvert` (disable khi `!FileManager.default.fileExists(atPath: rec.sourcePath)`) vào `SettingsView.extensionMenu`; khi `isRemovedExternally` trong `ExtensionDetailSheet`, bổ sung hành động `Convert Again` (nếu còn `sourcePath`) và/hoặc `Remove`.

3. **[Contrast] 5 cặp màu thực tế dưới ngưỡng WCAG AA (4.5:1 text / 3.0:1 UI) và chưa được `ContrastTests.swift` ghim**
   - **Bề mặt:** `WorkspaceGrid`, `SetupView`, `Components.StepBadge`, `IntroView`, `TransformationOverlay`.
   - **Mô tả & Dẫn chứng:** Tính toán trên đúng hex `Theme.Colors.LightHex` / `DarkHex` ([Theme.swift:80-125](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L80-L125)):
     - **3a. `WorkspaceGrid` `StatusPill(kind: .expired)` trên `liquidGlass`:** [WorkspaceGrid.swift:161](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift#L161), [WorkspaceGrid.swift:197](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift#L197) — đặt `StatusPill` lên thẻ `liquidGlass` (fallback macOS 15–25 phủ `surfaceCard` 45%). `accentRedText` trên `accentRed 15%` phủ `surfaceCard` đạt **3.83:1 (Light)** / **3.98:1 (Dark)** (< 4.5:1; chính [SettingsView.swift:1185-1188](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1185-L1188) đã ghi nhận glass hạ nền dưới AA).
     - **3b. `SetupView` `TagPill`:** [SetupView.swift:684-696](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L684-L696) — dùng `accentYellowText` trên `accentYellow.opacity(0.12)` (không dùng `accentYellowText.opacity(0.15)` như `StatusPill`). Trên `surfaceCard`, Light mode đạt **4.40:1** (< 4.5:1).
     - **3c. `StepBadge` khi `open == true`:** [Components.swift:357-363](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L357-L363) — số thứ tự 12pt dùng `Theme.Colors.primary` trên `Theme.Colors.primary.opacity(0.12)` thay vì `primaryText`. Trên `surfaceCard`, tỷ lệ rớt xuống **3.99:1 (Light)** / **3.92:1 (Dark)**.
     - **3d. `IntroView` page dot chưa chọn:** [IntroView.swift:195](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L195) — dùng `Theme.Colors.ash.opacity(0.55)` trên `canvas`, chỉ đạt **1.61:1 (Light)** / **1.82:1 (Dark)** (dưới ngưỡng 3.0:1 của WCAG 1.4.11).
     - **3e. `TransformationOverlay` text trắng trên scrim 42% đen:** [TransformationOverlay.swift:37](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L37), [TransformationOverlay.swift:48](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L48), [TransformationOverlay.swift:55](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L55) — `Color.white` trên `black.opacity(0.42)` phủ `LightHex.canvas` (`0xF5F5F7`) đạt **3.27:1** (< 4.5:1 với text 16–18pt).
   - **Đề xuất:**
     - Cập nhật [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift) để ghim thêm `TagPill`, `StepBadge`, `SettingsPill`, `summaryChip`, `primary` trên ladder, `StatusPill` trên `surfaceElevated`/`surfaceCard`, page dots và scrim.
     - Đổi `TagPill` fill sang `accentYellowText.opacity(0.15)`; `StepBadge` text sang `primaryText`; `IntroView` inactive dot sang màu đạt >= 3.0:1 trên `canvas` (ví dụ `mute.opacity(0.7)` hoặc token border mới); tăng scrim `TransformationOverlay` đủ để chữ trắng đạt >= 4.5:1 trên `LightHex.canvas` (~`0.65`+); dùng nền `surface` hoặc capsule nền đặc cho `StatusPill` trong `WorkspaceGrid` / `DeliveredCard`.

---

### P2 — Vấn đề nhất quán, bố cục, motion và VoiceOver

1. **[Layout] Thanh tìm kiếm + Toggle + `OriginFilterBar` ở Settings dồn chung 1 hàng**
   - **Bề mặt:** `SettingsView` -> Extensions.
   - **Mô tả:** `TextField`, `Toggle("Cần chú ý")` và `OriginFilterBar` (5 chip) nằm chung một `HStack`. Ở minWidth 720pt (vùng card ~482pt, inner ~450pt) hay kể cả `maxWidth: 640`, 5 chip + toggle gần như chiếm hết chiều ngang, khiến `OriginFilterBar` bị ép fallback về menu ở ngay cửa sổ Settings rộng hoặc bóp nghẹt ô tìm kiếm — đúng lỗi mà `UserModeView` đã tránh bằng cách tách xuống 2 hàng.
   - **Dẫn chứng:** [SettingsView.swift:617-625](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L617-L625) so với [UserModeView.swift:1116-1131](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1116-L1131).
   - **Đề xuất:** Tách thành `VStack` 2 hàng như `RecentConversions.searchRow`: hàng trên là `TextField` full-width, hàng dưới là `OriginFilterBar` + `Spacer` + `Toggle`.

2. **[Motion] Animation của `StatusPill` / `StatusMarkView` khi `isRemoved` hoặc `health` đổi bị gắn sai scope**
   - **Bề mặt:** `SettingsView`, `ExtensionDetailSheet`, `UserModeView`.
   - **Mô tả:**
     - `SettingsView` đặt `.animation(..., value: isRemoved(rec))` và `.animation(..., value: state)` trực tiếp lên view con bên trong `if`/`else if`, nên SwiftUI không animate lúc pill xuất hiện hoặc biến mất khi health monitor quét xong.
     - `ExtensionDetailSheet.header` đặt `.animation(..., value: inspection != nil)` nhưng thiếu `value: isRemovedExternally`, nên `StatusPill(kind: .removed)` không animate khi `isRemovedExternally` đổi lúc sheet đang mở.
     - `RecentConversions.row` đổi giữa `StatusMarkView` và `Color.clear` không có `.transition(.opacity)` hoặc `.animation` trên `HStack` theo `isRemoved(rec)`.
   - **Dẫn chứng:** [SettingsView.swift:1003-1015](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1003-L1015), [ExtensionDetailSheet.swift:208-224](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L208-L224), [UserModeView.swift:1525-1535](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1525-L1535).
   - **Đề xuất:** Đưa `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: ...)` lên container cha của mỗi khối và gắn `.transition(.opacity)` cho các pill/mark có điều kiện.

3. **[A11y / VoiceOver] Thiếu announcement ở `UndoRemovalWindow`, nhãn `Healthy` thừa trên foreign row, và icon/monogram chưa ẩn**
   - **Bề mặt:** `UndoRemovalWindow`, `RecentConversions`, `SettingsView`, `Components.HistoryIcon`, và các modal sheets.
   - **Mô tả & Dẫn chứng:**
     - **3a. `UndoRemovalWindow`:** [UndoRemovalWindow.swift:55-68](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L55-L68) mở `NSPanel` `.nonactivatingPanel` đếm ngược 15 giây nhưng không gọi `Announcer.say(...)`, nên người dùng VoiceOver không biết có tuỳ chọn Hoàn tác vừa xuất hiện.
     - **3b. Foreign healthy row đọc nhầm `"Healthy"`:** [UserModeView.swift:1530-1535](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1530-L1535) gắn `.accessibilityLabel(status)` lên `Color.clear` (giá trị `status` là `"Đạt chuẩn"` / `"Healthy"` khi `health == .ok`) dù comment nói không gắn dấu quản lý của app lên extension ngoại.
     - **3c. `HistoryIcon` fallback monogram:** [Components.swift:135-138](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L135-L138) không đặt `.accessibilityHidden(true)` trên chữ cái monogram, khiến VoiceOver đọc một chữ cái lẻ (vd. `"D"`) trước tên extension trong hàng `RecentConversions`, `SettingsView`, `ExtensionDetailSheet`, `ChromeImportView`.
     - **3d. `nativeRow` bỏ qua `OriginLabel` trong VoiceOver:** [UserModeView.swift:1277-1279](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1277-L1279) và [SettingsView.swift:864-866](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L864-L866) đặt `.accessibilityLabel(entry.name)` trực tiếp lên `Button`, ghi đè luôn `OriginLabel` bên trong.
     - **3e. Icon trang trí thiếu `.accessibilityHidden(true)`:** `trash` ở [UninstallConfirmSheet.swift:26](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift#L26), symbol của [NoticeBanner](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L47), [CertificateExpiryDialog.swift:49](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift#L49), [OfficialVersionNotice.swift:189-212](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/SafariAlternatives/OfficialVersionNotice.swift#L189-L212), [StoreButtonPromptSheet.swift:24](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/StoreButton/StoreButtonPromptSheet.swift#L24), [SetupView.swift:792](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L792), và 3 chấm header ở [TerminalLogView.swift:114-116](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift#L114-L116).
   - **Đề xuất:** Thêm `Announcer.say(...)` khi `UndoRemovalWindow.present` chạy; ẩn `Color.clear` ở `RecentConversions.row` khi `!showsHealthMark`; thêm `.accessibilityHidden(true)` vào `HistoryIcon` monogram và các icon trang trí; giữ origin trong `accessibilityValue` của `nativeRow`.

4. **[Interaction] `RecentConversions.nativeRow` thiếu hover highlight dù đã là nút bấm được**
   - **Bề mặt:** `UserModeView` -> `RecentConversions`.
   - **Mô tả:** Record `row` có nền `surfaceElevated` khi hover, trong khi `nativeRow` (từ P6 đã thành `Button` bấm để mở System Settings) không đổi nền khi rê chuột.
   - **Dẫn chứng:** [UserModeView.swift:1238-1280](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1238-L1280) so với [UserModeView.swift:1540-1549](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1540-L1549).
   - **Đề xuất:** Dùng chung state `hovered` (theo key chuỗi hoặc id) cho cả `row` và `nativeRow` trong `RecentConversions`.

5. **[Error Surface Proposal] Trash thất bại khi `.app` vẫn còn trên đĩa hiện chỉ ghi log**
   - **Bề mặt:** Luồng gỡ cài đặt (`ConversionHistory.removeImmediately`) -> Main / Settings UI.
   - **Mô tả:** `ExtensionUpdater.trash(URL(fileURLWithPath: appPath))` nếu ném lỗi chỉ gọi `logStorageError(...)` trong khi record đã bị xóa khỏi `history.records`. Khi app đã bị người dùng xóa trước đó, lỗi `no such file` là kỳ vọng và không nên báo; nhưng khi file `.app` *vẫn còn trên đĩa* (bị khóa/thiếu quyền), việc im lặng làm người dùng tưởng extension đã gỡ sạch dù Safari vẫn nạp nó hoặc lần quét sau sẽ hiện lại như native/recovered.
   - **Dẫn chứng:** [ConversionHistory.swift:499-503](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L499-L503).
   - **Đề xuất (chỉ nêu proposal):** Chỉ khi `FileManager.default.fileExists(atPath: appPath)` vẫn `true` sau khi `trash` thất bại, phát tín hiệu để UI (Main/Settings) hiện một banner hoặc alert non-blocking nêu rõ file `.app` chưa chuyển được vào Thùng rác kèm nút `Reveal in Finder`.

---

### P3 — Nice-to-have / Đồng bộ tinh

1. **Subtitle của `RecentConversions.nativeRow` thiếu `.lineLimit(1)`:** [UserModeView.swift:1254-1256](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1254-L1256) không giới hạn 1 dòng như record row ([UserModeView.swift:1513](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1513)), dễ làm chiều cao hàng lệch nhẹ khi text dài.
2. **Gating Reduce Motion không dùng helper `Theme.Motion.pick` ở Intro:** [IntroView.swift:62-208](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L62-L208) và [IntroTourPages.swift:119](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroTourPages.swift#L119) viết tay `reduceMotion ? Theme.Motion.fade : ...` thay vì `Theme.Motion.pick(...)` (hành vi giống nhau nhưng khác convention).
3. **Hardcode padding/spacing trùng giá trị token:** `ExtensionIcon` dùng `.padding(8)` ([UserModeView.swift:1667](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1667)) thay `Theme.Space.sm`; vài chỗ dùng `spacing: 2` ([UserModeView.swift:192](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L192), [SettingsView.swift:782](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L782), [MainCards.swift:317](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L317), [AgentChrome.swift:45](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/AgentChrome.swift#L45)) thay `Theme.Space.xxs`.
4. **Copy & biểu tượng nhỏ:**
   - `copy.json:1382-1391` (`uninstall.confirm.description`) còn key cũ chưa dọn sau khi `UninstallConfirmSheet` chuyển sang `uninstall.confirm.description_undoable` ([copy-undo.json:32-41](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-undo.json#L32-L41)).
   - `UninstallConfirmSheet` khi gỡ một record vốn đã `isRemoved` vẫn đọc thông điệp `"xoá app, đăng ký Safari..."` dù `.app` đã mất trước đó.
   - `firstRunChecklist` ([UserModeView.swift:1372](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1372)) dùng icon `"shippingbox"` cho cả Standard mode (nơi `DropGlyph` dùng `"puzzlepiece.extension"`).
   - `briefing.item3.desc` ([copy.json:1085](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json#L1085)) và `main.onboard.step3.desc` ([copy-main.json:849](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json#L849)) bản tiếng Việt ghi `"Safari -> Settings -> Extensions"`, hơi lệch với `"Cài đặt -> Phần mở rộng"` ở `adhoc.guide.step3`.
   - `SettingsPill` ([SettingsView.swift:1314-1335](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1314-L1335)) lặp lại `StatusPill` ([Components.swift:10-71](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L10-L71)) chỉ khác opacity `0.12` vs `0.15`.
   - `IntroView.footer` ([IntroView.swift:134-140](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L134-L140)) dùng `ZStack` đặt `pageDots` chính giữa lên trên `HStack(backButton, Spacer, primaryAction)`; ở `560pt` không chạm nhau (~40pt hở), nhưng nếu bị clamp bề rộng hẹp dưới `500pt` có thể chồng nhẹ.
   - `ReadyCard` ([MainCards.swift:61-106](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L61-L106)) chưa có `ScrollView` fallback cho tình huống System Accessibility Text Size rất lớn ở cửa sổ `800x600`.

---

## 3. Verified OK (Tổng kết theo 7 trục & 8 bề mặt)

- **Alignment & Bố cục (`UserModeView`, `SettingsView`, `IntroView`, `SetupView`, Sheets):**
  - Cột phải `360pt` của `RecentConversions` căn thẳng hàng `OriginLabel` + slot `16pt` giữa record row và native row; `firstRunChecklist` đặt CTA dưới description nên không bóp cột chữ 264pt; `summaryChips` dùng `ViewThatFits`.
  - `SettingsView` đã căn thẳng `OriginLabel` + `rowMenuSlotWidth (28pt)` giữa record và native row; `SettingsRow` và `NoticeBanner` đều có `ViewThatFits` tránh bóp text ở minWidth 720pt.
- **Tokens (`Theme.Colors`, `Theme.Font`, `Theme.Space`, `Theme.Radius`, `Theme.Motion`):**
  - Toàn bộ chữ UI đi qua `Theme.Font`; `.font(.system(size:))` chỉ dùng cho SF Symbols; toàn bộ màu UI chính đi qua `Theme.Colors` (chỉ có bảng màu minh hoạ vector ở `DuckShapes.swift` và `DockProgress.swift` vẽ badge AppKit).
- **Contrast đã ghim trong `ContrastTests.swift`:**
  - Tất cả text token (`ink`, `body`, `mute`, `ashText`, `*Text`) trên 4 bậc nền (`canvas`, `surface`, `surfaceElevated`, `surfaceCard`), `onPrimary` trên `primary`/`accentRedText`, `StatusPill` trên `surface`, `OriginLabel` trên `surface`/`surfaceElevated`/`canvas`, `primaryText` trên badge 12–18%, và cấm `ash`/`accentYellow` làm foreground đều pass. *(Các cặp hở nằm ở P1-3.)*
  - `summaryChip` (`UserModeView.swift:1328-1343`) dùng `Theme.Colors.body` trên tint 12% đạt **9.90:1 / 9.61:1 (Light)** và **8.58:1 / 8.09:1 (Dark)** — đạt AA dù chưa có test riêng.
- **Motion & Reduce Motion:**
  - Mọi helper trong `Motion.swift` (`Pulse`, `Squash`, `Shake`, `StampIn`, `Drift`, `SheetEntrance`), `AmbientBackground`, `DuckMark` (blink dừng khi ẩn cửa sổ và tắt dưới Reduce Motion), `IntroView` 4 trang, `firstRunChecklist` (`Drift` 2 chu kỳ rồi nghỉ), `SwitchFace` (`knobPulse`), `TerminalLogView`, `RouteRun`, `WorkspaceGrid` đều tôn trọng Reduce Motion.
  - Wave 4 residual "pulse dim tick" đã được xử lý triệt để bằng `MenuBarFadeState`.
- **A11y / VoiceOver:**
  - `firstRunChecklist` có `.isHeader`, `StepBadge` ẩn (`accessibilityHidden(true)`), mỗi step gom text + đọc status value, button tách stop riêng.
  - `IntroView` 4 trang có `.isHeader`, `DuckMark` ẩn, `pageDots` có `.isSelected`, `Announcer.say` đọc khi chuyển trang, nút ẩn/đóng giữ `.accessibilityHidden` đúng lúc.
  - `SetupView` có `engineHeader` tổng hợp chẩn đoán vào label và value.
- **800x600 & Scroll/Fit (đọc code):**
  - `UserModeView` (`800x600`), `SettingsView` (`720x520`), `SetupView` (`540x600`), `IntroView` (`560x620` + `clampedSize`), `WhatsNewView` (`560x680` + `clampedSize`), `ExtensionDetailSheet`, `FeedbackSheet`, `ChromeImportView`, `DeliveredCard` (tail), `FailedCard`, `WorkspaceGrid`, `ConversionQueueView` đều có `ScrollView` / `ViewThatFits` bảo vệ ở kích thước tối thiểu.
- **Copy/Tone (`vi/en x standard/agent`):**
  - `gen-copy.py --check` xanh với 585 keys.
  - Tone Standard/Agent và EN/VI nhất quán trên `briefing.*`, `main.onboard.*`, `settings.extensions.status.removed`, `main.recent.removed_short`, `health.notify.removed.*`, `undo.removal.*`, `undo.removal.superseded`. Tên quote ở `briefing.item1.desc` và `main.onboard.step2.desc` khớp từng chữ với `main.drop.idle.title` ở cả 4 biến thể; `main.onboard.tour_link` khớp với `menubar.menu.briefing`. Không lọt tên đối thủ trong copy hay UI.

---

## 4. Phạm vi không đảm bảo (Residual Visual QA)

Do audit thực hiện **100% read-only trên mã nguồn** (không chạy app GUI):
- Chưa quan sát bằng mắt kết xuất thực tế của `.liquidGlass` (cả macOS 26 Tahoe lẫn fallback `.ultraThinMaterial` macOS 15–25) trên từng thẻ, độ nét viền và chữ ở kích thước thực tế `800x600` / `720x520`.
- Chưa đo trực tiếp độ vừa dòng và `ViewThatFits` breakpoint với Dynamic Type / Accessibility Text Size lớn nhất trên tiếng Việt dài.
- Chưa thử runtime cảm giác nhịp chuyển động thực tế của `IntroView` 4 trang (tour page slide + mark scale/tilt), `UndoRemovalWindow` lúc xuất hiện/superseded, và VoiceOver focus order thực trên macOS.
