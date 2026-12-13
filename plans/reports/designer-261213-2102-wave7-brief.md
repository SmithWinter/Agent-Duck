# Designer UI Brief — Wave 7 (Bug Fixes & Removed-State Actions)

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only với mã nguồn)
- **Base commit:** `4c773238` (`main`)
- **Phạm vi:** 3 P1 từ Wave 6 full-sweep review ([pm-261213-2056-full-sweep.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/pm-261213-2056-full-sweep.md), [designer-261213-2045-full-sweep-audit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261213-2045-full-sweep-audit.md), [qc-261213-2056-full-sweep.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/qc-261213-2056-full-sweep.md)). Mọi màu sắc đều lấy từ token gốc trong [Theme.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift); không hardcode hex mới, không mở rộng scope.

---

## ITEM A1 — Sửa điều kiện empty state ở Settings → Extensions

**Xác nhận hướng fix:** Đúng hoàn toàn.

- **Lỗi hiện tại:** Tại [SettingsView.swift:645-653](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L645-L653), nhánh đầu kiểm tra `if history.records.isEmpty && filteredNative.isEmpty` rồi hiển thị thông điệp `"Chưa có extension nào được chuyển đổi…"` (`settings.extensions.list.empty`). Vì `filteredNative` ([SettingsView.swift:812-818](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L812-L818)) là mảng **sau** tìm kiếm/lọc (`query`, `onlyProblems`, `originFilter`), người dùng có native Safari extension (`!vm.nativeExtensions.isEmpty`) nhưng gõ từ khoá không khớp hoặc bật filter rỗng sẽ rơi nhầm vào nhánh "chưa convert gì".
- **Hướng sửa:** Đổi [SettingsView.swift:645](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L645) thành:
  ```swift
  if history.records.isEmpty && vm.nativeExtensions.isEmpty {
  ```
  khớp đúng với logic chuẩn ở [UserModeView.swift:1006](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1006).
- **Hành vi sau sửa:** Khi `history.records.isEmpty && !vm.nativeExtensions.isEmpty` và bộ lọc trả về rỗng (`filteredRecords.isEmpty && filteredNative.isEmpty`), view rơi đúng vào nhánh `else if` ([SettingsView.swift:653-664](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L653-L664)) để hiện `search.extensions.none_flagged` (khi `query.isEmpty`) hoặc `search.extensions.empty` (khi `!query.isEmpty`). **Không cần thêm copy mới.**

---

## ITEM A2 — Khắc phục 5 cặp contrast dưới WCAG AA + ghim `ContrastTests`

Mọi tỉ lệ dưới đây được tính bằng công thức WCAG 2.x trên `Theme.Colors.LightHex` / `DarkHex` ([Theme.swift:80-125](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L80-L125)) và chuẩn blend sRGB của [Contrast.swift:5-32](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Contrast.swift#L5-L32). Không đổi hex gốc trong `Theme.swift`, nên **0 cặp đang pass bị ảnh hưởng**.

### Bảng đặc tả 5 cặp màu

| # | Thành phần & Vị trí | Nhóm WCAG & Ngưỡng | Cặp token CŨ (FG / BG) & Tỉ lệ cũ | Cặp token MỚI (FG / BG) & Tỉ lệ mới | Ghi chú triển khai |
|---|---|---|---|---|---|
| **1** | `StatusPill` (nhất là `.expired`) trên `.liquidGlass` ([WorkspaceGrid.swift:161,197](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift#L197), [Components.swift:54-71](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L54-L71)) | Chữ thường (`caption()` 12pt) — **≥ 4.5:1** | `accentRedText` (`0xCE1D23` / `0xFF7378`) trên `accentRed@0.15` phủ `surfaceCard` (glass fallback `surfaceCard@0.45`): **3.83:1 Light / 3.98:1 Dark** | Chèn nền đục `Theme.Colors.surface` dưới lớp `kind.tint.opacity(0.15)` bên trong `StatusPill`: `accentRedText` trên `accentRed@0.15` phủ `surface` (`0xFFFFFF` / `0x222225`): **4.53:1 Light / 4.86:1 Dark** | Trên `SettingsCard` (đã là `surface`), hình thức không đổi. Trên `.liquidGlass` (`WorkspaceGrid`, `SetupView`, `DeliveredCard`) và hover overlay, nền `surface` cách ly hoàn toàn mọi `StatusPill.Kind`: `.healthy` **5.18 / 5.90**, `.needsResign` **4.64 / 7.09**, `.adHoc`/`.removed` **9.26 / 8.26** (Light/Dark). |
| **2** | `TagPill` ([SetupView.swift:684-696](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L684-L696), gọi tại `:346, :356` trên `liquidGlass` ở `:159`) | Chữ thường (`caption()` 12pt) — **≥ 4.5:1** | `accentYellowText` (`0x826108` / `0xFFC53D`) trên `accentYellow@0.12` phủ `surfaceCard`: **4.40:1 Light** / 6.09:1 Dark | Chèn nền đục `Theme.Colors.surface` dưới `Theme.Colors.accentYellow.opacity(0.12)` trong `TagPill` (giữ nguyên `accentYellowText`): **5.22:1 Light / 7.57:1 Dark** | **Không** dùng `accentYellowText@0.15` (vì trên `surfaceCard` làm Light tụt xuống 3.92:1). Giải pháp chèn nền `surface` đồng nhất với `StatusPill` đặt ngay cạnh trong cột trailing của `SetupView`, giữ nguyên bản sắc vàng cảnh báo dịu của `TagPill` và miễn nhiễm với nền mờ `liquidGlass`. |
| **3** | `StepBadge` khi `open == true` ([Components.swift:357-363](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L357-L363), dùng ở [SetupView.swift:207](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L207) & [UserModeView.swift:1438](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1438)) | Chữ thường (`caption()` 12pt số thứ tự) — **≥ 4.5:1** | `Theme.Colors.primary` (`0x16746F` / `0x21AF9F`) trên `primary@0.12` phủ `surfaceCard`: **3.99:1 Light / 3.92:1 Dark** (trên `surfaceElevated`: 4.18 / 4.36) | Đổi chữ sang `Theme.Colors.primaryText` (`0x0F5551` / `0x3FCBBD`) khi `open == true` (giữ `Theme.Colors.mute` khi `!open`): **6.15:1 Light / 5.34:1 Dark** trên `surfaceCard`; **6.45:1 / 5.94:1** trên `surfaceElevated`; **5.73:1 / 4.89:1** trên hàng mở `primary@0.06` + `surfaceCard` của `SetupView` | Đúng vai trò thiết kế sẵn của `primaryText` ghi ở [Theme.swift:25-28](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L25-L28). Vòng viền `strokeBorder` của badge tiếp tục dùng `Theme.Colors.primary` (UI component ≥ 3.0:1: 4.65:1 Light / 4.67:1 Dark trên `surfaceCard`). |
| **4** | Page dot chưa chọn ([IntroView.swift:195](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L195)) | UI component / chỉ báo trạng thái tương tác (WCAG 1.4.11, nút bấm 20×24pt chứa capsule 8×8pt) — **≥ 3.0:1** | `Theme.Colors.ash.opacity(0.55)` trên `Theme.Colors.canvas`: **1.61:1 Light / 1.82:1 Dark** *(kể cả `ash` 100% cũng chỉ đạt 2.57:1 Light — không đạt)* | Đổi sang `Theme.Colors.mute.opacity(0.80)` (`0x646469` / `0xA0A0A8` ở 80%) trên `canvas` (`0xF5F5F7` / `0x1A1A1C`): **3.56:1 Light / 4.74:1 Dark** | Dot là nút điều hướng (`Button { goTo(index) }`) và chỉ báo trang hiện tại, nên bắt buộc đạt ngưỡng **≥ 3.0:1** (1.4.11) và phải nâng từ 1.61/1.82. Dot đang chọn giữ `Theme.Colors.primary` (22×8pt, 5.13/6.37 trên `canvas`), tách biệt rõ cả kích thước lẫn sắc độ với dot chưa chọn. |
| **5** | Text trắng trên scrim ([TransformationOverlay.swift:37-55](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L37-L55)) | Chữ thường (`headingMD()` 18pt semibold & `headingSM()` 16pt medium) — **≥ 4.5:1** | `Color.white` (`:48`) trên `Color.black.opacity(0.42)` phủ `Light.canvas`: **3.27:1 Light** (19.16 Dark); `Color.white.opacity(0.85)` (`:55`): **2.82:1 Light** (tâm glow `tealBright@0.18` còn thấp hơn: 3.00 / 2.61) | Tăng scrim ([TransformationOverlay.swift:37](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L37)) từ `0.42` lên `0.70`: trên `Light.canvas` đạt **8.86:1** (`white`) và **6.97:1** (`white@0.85`); ngay cả trường hợp xấu nhất là nền `Light.surface` (`0xFFFFFF`) cộng tâm `tealBright@0.18` (`:38`) vẫn đạt **6.35:1** (`white`) và **5.13:1** (`white@0.85`). Dark trên `Dark.canvas`: **20.03:1** (`white`), **14.33:1** (`white@0.85`) | Chọn `0.70` thay vì `0.65` vì ở `0.65`, dòng `reveal.off.line` (`white@0.85`) tại tâm `tealBright@0.18` trên `Light.surface` chỉ đạt 4.47:1 (< 4.5). Tại `0.70`, cả `AgentStamp` (`tealBright`) cũng đạt 4.82/4.60 trên nền phẳng và > 3.4:1 tại tâm glow. |

### Yêu cầu ghim vào `Tests/ContrastTests.swift`

Bổ sung vào [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift) cho cả Light và Dark:

1. **StatusPill & TagPill trên nền đục `surface` + guard chống lộ trên `surfaceCard`/glass:**
   - Giữ check `StatusPill` đủ 4 loại (`.healthy`, `.needsResign`, `.expired`, `.adHoc`/`.removed`) trên `scheme.surface` (`>= 4.5`).
   - Thêm check `TagPill`: `accentYellowText` trên `accentYellow@0.12` phủ `scheme.surface` (`>= 4.5`: 5.22 Light / 7.57 Dark).
   - Thêm source-guard test đọc [Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift) (`StatusPill`) và [SetupView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift) (`TagPill`) xác nhận hai component đều vẽ nền `Theme.Colors.surface` trước lớp tint (để không bao giờ blend trực tiếp lên `surfaceCard`/glass).
2. **`StepBadge` mở trên `surfaceCard` và hàng mở `SetupView`:**
   - Check `primaryText` trên `primary@0.12` phủ `surfaceCard` và phủ lớp `primary@0.06` trên `surfaceCard` (`>= 4.5`).
   - Source-guard trên `StepBadge` ([Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift)): dòng số không được dùng `Theme.Colors.primary` (phải dùng `primaryText`).
3. **Page dot chưa chọn (`IntroView`):**
   - Check `Contrast.blend(scheme.mute, over: scheme.canvas, alpha: 0.80)` so với `scheme.canvas` đạt `>= minimumIconRatio` (`3.0`).
4. **`TransformationOverlay` scrim:**
   - Check `0xFFFFFF` và `Contrast.blend(0xFFFFFF, over: scrim, alpha: 0.85)` trên `scrim = Contrast.blend(0x000000, over: ground, alpha: 0.70)` (và trên cả `center = Contrast.blend(0x2CD5C4, over: scrim, alpha: 0.18)`) với `ground` là cả `scheme.canvas` lẫn `scheme.surface` đều đạt `>= minimumTextRatio` (`4.5`).

---

## ITEM A3 — Hành động Convert Again + Remove cho trạng thái `removed`

### 1. Placement (Vị trí & điều kiện hiển thị)

- **Điều kiện tổng quát cho trạng thái `removed`:** `isRemovedExternally`, tức `rec.installedPath != nil && !installed` (tại [ExtensionDetailSheet.swift:46-48](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L46-L48) là `record.installedPath != nil && installedPath == nil`).
  - Record chưa từng cài (`installedPath == nil`) có `isRemovedExternally == false`: **không hiện** nút Convert Again (và không hiện Remove kiểu dossier removed).
  - Record vẫn còn `.app` trên đĩa (`installed == true`): giữ UI hiện tại, không thay đổi.
- **Settings row menu (`SettingsView.extensionMenu`, [SettingsView.swift:1033-1067](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1033-L1067)):**
  - Settings row menu đã có sẵn mục `settings.extensions.row.remove` chung cho mọi record ở cuối menu ([SettingsView.swift:1064-1066](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1064-L1066)) — giữ nguyên vị trí đó.
  - Tại khối `if installed { ... } else if rec.installedPath != nil { ... }` (ngay sau `Divider()` ở `:1043`, thay cho khối Re-sign / Reveal vốn chỉ chạy khi `installed == true`): thêm nút `Button(t("settings.extensions.row.reconvert"))`.
- **Dossier sheet (`ExtensionDetailSheet.actionButtons`, [ExtensionDetailSheet.swift:156-188](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L156-L188)):**
  - Khi `isRemovedExternally == true`, hai nút `Reveal in Finder` và `Re-sign Extension` đều vô hiệu (`installedPath == nil`). Trong nhánh `if isRemovedExternally`, **thay** cặp nút vô hiệu đó bằng cặp nút khớp đúng lời hứa trong `extension.detail.removed_note`:
    1. **Remove:** `Button(role: .destructive, action: ...)` dùng `.buttonStyle(.raycastTertiary)` với nhãn `Text(verbatim: removeTitle).foregroundStyle(Theme.Colors.accentRedText)` (kiểm tra contrast trên `surfaceCard`: 4.57:1 Light / 4.84:1 Dark — đạt AA ≥ 4.5:1 và không lấn át nút chính `.raycastPrimary`).
    2. **Convert Again:** `Button(action: ...)` dùng `.buttonStyle(.raycastPrimary)`.
    3. **Done:** giữ nguyên nút cuối (`.buttonStyle(.raycastTertiary)`, `.keyboardShortcut(.cancelAction)`).
  - Cả hai biến thể trong `ViewThatFits(in: .horizontal)` (hàng ngang `HStack` với `Spacer(minLength: 0)` ở đầu, và fallback dọc `VStack` full-width `.frame(maxWidth: .infinity)`) đều cập nhật đồng bộ theo `isRemovedExternally`.
  - Khi `isRemovedExternally == false` (kể cả `record.installedPath == nil`), giữ nguyên 3 nút hiện tại (`Reveal in Finder`, `Re-sign Extension`, `Done`).

### 2. Hành vi & đồng bộ trạng thái

- **Kích hoạt Convert Again:**
  - Gọi đúng `ConverterViewModel.shared.reconvert(rec)` như menu chuột phải ở view chính ([UserModeView.swift:1557-1558](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1557-L1558)).
  - Khi gọi từ `SettingsView.extensionMenu` hoặc từ `ExtensionDetailSheet` (vốn mở trên Settings hoặc main window): đóng sheet nếu đang ở `ExtensionDetailSheet` (`close()`), gọi `MainWindow.show()` rồi `DispatchQueue.main.async { ConverterViewModel.shared.reconvert(rec) }` theo đúng pattern đã có ở [StatusItemController.swift:366-369](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L366-L369), để cửa sổ chính nổi lên hiển thị tiến trình chuyển đổi.
- **Kích hoạt Remove trong `ExtensionDetailSheet`:**
  - Thêm callback `let remove: () -> Void` (hoặc closure tuỳ chọn có mặc định) vào `ExtensionDetailSheet` ([ExtensionDetailSheet.swift:15-16](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L15-L16)).
  - Khi bấm Remove: gọi `close()`, rồi trên pass run-loop tiếp theo (`DispatchQueue.main.async`) mở `UninstallConfirmSheet` ở caller (`pendingRemovalID = rec.id` tại [SettingsView.swift:152](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L152); `pendingRemoval = rec` tại [UserModeView.swift:1058](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1058)), tránh xung đột hai `.sheet` mở chồng lên nhau và giữ trọn luồng xác nhận + hoàn tác 15 giây (`history.remove(rec)`).
- **Trạng thái disabled:**
  - Đồng bộ `isBusy` ở cả hai caller của `ExtensionDetailSheet`: [SettingsView.swift:152](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L152) đã truyền `isBusy: !bulk.canResignOne`; sửa [UserModeView.swift:1058](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1058) từ `isBusy: bulk.resignBusy` sang `isBusy: !bulk.canResignOne` (vì `BulkActions.canResignOne` kiểm tra cả `!resignBusy && noFlowRunning`, [BulkActions.swift:96-98](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift#L96-L98)).
  - Trong `ExtensionDetailSheet`: nút Convert Again bị `.disabled(isBusy || !FileManager.default.fileExists(atPath: record.sourcePath))`; nút Remove bị `.disabled(isBusy)`.
  - Trong `SettingsView.extensionMenu`: nút Convert Again bị `.disabled(!bulk.canResignOne || checkingStoreID != nil || !FileManager.default.fileExists(atPath: rec.sourcePath))`.
- **Tự xoá trạng thái `removed` sau khi convert lại xong:**
  - Hiện tại [ConverterViewModel.swift:581](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift#L581) mới gọi `ExtensionHealthMonitor.shared.scanSoon()`, vốn chờ `conversionDelay = 10s` ([ExtensionHealthMonitor.swift:66](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L66)) nên `ExtensionHealthMonitor.shared.removed` vẫn giữ `rec.id` trong 10 giây đó.
  - Bổ sung method `@MainActor func clearRemoved(_ id: ConversionRecord.ID)` trên `ExtensionHealthMonitor` ([ExtensionHealthMonitor.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift)) để xoá ngay `removed.remove(id)` và `pendingRemovedConfirmation.remove(id)`.
  - Ngay sau `self.history.add(...)` tại [ConverterViewModel.swift:563-581](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift#L563-L581), lấy `id` của record vừa thêm/cập nhật (`if let id = self.history.records.first?.id { ExtensionHealthMonitor.shared.clearRemoved(id) }`) rồi mới giữ `ExtensionHealthMonitor.shared.scanSoon()` như cũ để lượt `scan()` sạch sau 10 giây kiểm lại PlugInKit và xoá cặp `id:removed` khỏi `UserDefaults` (`extensionHealth.announced`).

### 3. Copy (Key mới, 4 biến thể, clean-room, không emoji)

- Không dùng nhầm `main.recent.reconvert` ([copy-main.json:502-511](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json#L502-L511)) cho Settings hay Dossier sheet.
- Tất cả chuỗi mới đặt trong **`Resources/Localization/copy/copy-settings.json`** (nơi đang chứa toàn bộ `settings.extensions.row.*` và `extension.detail.*`, khớp với `extension.detail.removed_note` ở `:292-301` và `extension.detail.action.*` ở `:692-710`; không đặt vào `copy-sheets.json`).

| Key (`copy-settings.json`) | Mode | English (`en`) | Tiếng Việt (`vi`) | Nơi dùng |
|---|---|---|---|---|
| `settings.extensions.row.reconvert` | `standard` | `"Convert Again"` | `"Chuyển đổi lại"` | [SettingsView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift) (`extensionMenu`) |
| `settings.extensions.row.reconvert` | `agent` | `"Smuggle It Again"` | `"Tuồn lại chuyến này"` | [SettingsView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift) (`extensionMenu`) |
| `extension.detail.action.reconvert` | `standard` | `"Convert Again"` | `"Chuyển đổi lại"` | [ExtensionDetailSheet.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift) (`actionButtons`) |
| `extension.detail.action.reconvert` | `agent` | `"Smuggle Again"` | `"Tuồn lại chuyến hàng"` | [ExtensionDetailSheet.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift) (`actionButtons`) |
| `extension.detail.action.remove` | `standard` | `"Remove from History"` | `"Gỡ khỏi lịch sử"` | [ExtensionDetailSheet.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift) (`actionButtons`) |
| `extension.detail.action.remove` | `agent` | `"Scrub from Log"` | `"Xoá khỏi danh sách"` | [ExtensionDetailSheet.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift) (`actionButtons`) |

- **Số lượng key sau khi chạy `python3 -I scripts/gen-copy.py`:** hiện có **585** key + **3** key mới = **588 keys**.

### 4. Motion & Accessibility (VoiceOver)

- **Transitions & Reduce Motion:**
  - Khối `actionButtons` trong `ExtensionDetailSheet` dùng sẵn `.transition(swapTransition)` ([ExtensionDetailSheet.swift:151-153](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L151-L153): `reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4))`), đi cùng modifier `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: isRemovedExternally)` đã có sẵn tại `:145`.
  - Đồng thời bổ sung `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: isRemovedExternally)` cho `header` tại [ExtensionDetailSheet.swift:223-224](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L223-L224) (cạnh `value: inspection != nil`) để `StatusPill(kind: .removed)` dùng `.transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))` (`:210`) mượt khi trạng thái thay đổi lúc sheet đang mở.
- **VoiceOver:**
  - `Convert Again` trong `ExtensionDetailSheet` đọc trực tiếp từ `extension.detail.action.reconvert` (và trạng thái `.disabled` tự gắn trait dimmed/notEnabled).
  - `Remove` dùng `Button(role: .destructive, ...)` để VoiceOver thông báo đúng vai trò nút huỷ/xoá.
  - `SettingsView.extensionMenu` dùng `Button` chuẩn trong `Menu` macOS: VoiceOver tự đọc nhãn `settings.extensions.row.reconvert` và trạng thái disabled khi bận hoặc thiếu `sourcePath`.

### 5. Kiểm chứng (Unit tests & Docs)

**Unit tests cần bổ sung** (nên tách pure helper nếu cần cho `SettingsView` / `ExtensionDetailSheet` để test không phụ thuộc render UI):
1. **Điều kiện hiển thị nút (trong `DetailSheetRequestTests` hoặc file test mới cho `ExtensionDetailActions` / `SettingsExtensionMenu`):**
   - `installedPath != nil` + file không tồn tại trên đĩa (`isRemovedExternally == true`): menu Settings hiện `Convert Again`, dossier hiện `Convert Again` + `Remove` + `Done` (ẩn `Reveal` / `Re-sign`).
   - `installedPath == nil` (record chưa từng cài): `isRemovedExternally == false`, **không** hiện `Convert Again` ở cả Settings menu lẫn dossier.
   - `installed == true` (file vẫn trên đĩa): **không** hiện `Convert Again` ở Settings menu / dossier (giữ `Re-sign` + `Reveal`).
   - Disabled state: khi `sourcePath` không tồn tại (vd. recovered record) hoặc `isBusy == true` (`!bulk.canResignOne`) hoặc `checkingStoreID != nil`, nút `Convert Again` trả về disabled.
2. **Hành động gọi `reconvert`:**
   - Khi kích hoạt action với `rec` có `sourcePath` hợp lệ, flow gọi đúng `ConverterViewModel.reconvert(rec)` (giữ nguyên `resolvedAppName`, `storeId`, `chromeId`, `reconvertRecordID == rec.id`).
3. **Clear `removed` sau khi convert xong (`ExtensionHealthMonitorTests.swift`):**
   - Khi `rec.id` đang nằm trong `monitor.removed` và `monitor.pendingRemovedConfirmation`, gọi `clearRemoved(rec.id)` phải xoá ngay `rec.id` khỏi cả hai tập.
   - Khi app được ghi lại lên đĩa tại `rec.installedPath` và chạy `monitor.scan()` (hoặc `apply`), `monitor.removed` sạch (`!contains(rec.id)`) và cặp `"\(rec.id):removed"` biến mất khỏi `extensionHealth.announced` (nên nếu xoá lại lần sau vẫn báo bình thường).

**Lệnh & block docs cần cập nhật sau implementation:**
- Chạy đồng bộ copy và kiểm tra key mới (kỳ vọng `588 keys`):
  ```bash
  python3 -I scripts/gen-copy.py
  python3 -I scripts/gen-copy.py --check
  ```
- Cập nhật các block docs bị ảnh hưởng neo dòng / danh sách nút / danh sách key:
  - [extension-detail.md:33-43,70,96-125](/Users/merlindumbledore/Projects/Vibeduck/docs/features/extension-detail.md#L96-L125): cập nhật mục 2 (`actionButtons` khi `isRemovedExternally`), bảng neo dòng (`:156`, `:293`, `:300` bị dịch dòng), và block bash `# 1` + `# 5` (thêm `extension.detail.action.reconvert`, `extension.detail.action.remove`).
  - [cai-dat-va-che-do.md:60-66](/Users/merlindumbledore/Projects/Vibeduck/docs/user-guide/cai-dat-va-che-do.md#L60-L66): bổ sung nút chuyển đổi lại trong `extensionMenu` và nút hành động trên dossier của row đã gỡ ngoài app.
  - [health.md:199-224](/Users/merlindumbledore/Projects/Vibeduck/docs/features/health.md#L199-L224): cập nhật block `# 5` số lượng `func test` trong `Tests/ExtensionHealthMonitorTests.swift` (và thêm `settings.extensions.row.reconvert` vào danh sách kiểm tra nếu mô tả luồng removed).
  - [setup.md:99-100](/Users/merlindumbledore/Projects/Vibeduck/docs/features/setup.md#L99-L100) và [main.md:96,176](/Users/merlindumbledore/Projects/Vibeduck/docs/features/main.md#L176): kiểm tra neo dòng `StepBadge` trong `Sources/Design/Components.swift` (`:334` hiện tại — cập nhật nếu chèn nền `surface` vào `StatusPill` làm dịch dòng `StepBadge`).
- Gate kiểm chứng cuối cùng: `bash scripts/test.sh` (bao gồm `LocalizationParityTests` và `ContrastTests`).
