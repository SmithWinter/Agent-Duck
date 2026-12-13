# Designer UI/UX Audit — Wave 7

- **Ngày:** 2026-12-13
- **Vai trò:** Designer (read-only với mã nguồn)
- **Phạm vi kiểm toán:** `4c773238..09105145` (`191e8b46`, `22461c32`, `d66fdf5e`, `cf7a0088`, `09105145`)
- **Đối chiếu brief:** [designer-261213-2102-wave7-brief.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261213-2102-wave7-brief.md)

## Tổng kết phán quyết

- **UI/UX, Token & Contrast, Copy, Kiến trúc & Deviation:** **ACCEPT** toàn bộ A1, A2, A3, Deviation (a)/(b) và 3 key copy mới.
- **Docs (`cf7a0088`):** **FIX** nhỏ về neo dòng chưa đồng bộ ở [health.md:188](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/health.md#L188) (và neo phụ ở [main.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/main.md#L111)). Không có lỗi code hay regression giao diện.

---

## 1. ITEM A1 — Empty state ở Settings → Extensions: **ACCEPT**

- **Điều kiện nhánh rỗng:** [SettingsView.swift:650](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L650) đổi sang `if history.records.isEmpty && vm.nativeExtensions.isEmpty`, khớp đúng brief và logic gốc ở [UserModeView.swift:1006](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1006).
- **Nhánh search/no-results:** [SettingsView.swift:658-669](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L658-L669) tiếp nhận đúng khi `history.records.isEmpty && !vm.nativeExtensions.isEmpty` mà `filteredRecords.isEmpty && filteredNative.isEmpty`, hiển thị `search.extensions.none_flagged` (khi `query.isEmpty`) hoặc `search.extensions.empty` (khi `!query.isEmpty`). Không thêm copy thừa.

---

## 2. ITEM A2 — 5 cặp contrast WCAG AA + ghim `ContrastTests`: **ACCEPT**

Kiểm tra trực tiếp theo bảng hex `LightHex`/`DarkHex` tại [Theme.swift:80-125](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L80-L125) và công thức blend/luminance tại [Contrast.swift:5-32](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Contrast.swift#L5-L32):

| # | Thành phần & Vị trí | Thay đổi thực tế | Tỉ lệ xác minh (Light / Dark) | Kết luận |
|---|---|---|---|---|
| 1 | `StatusPill` ([Components.swift:71-75](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L71-L75)) | `.background { Capsule().fill(Theme.Colors.surface).overlay(Capsule().fill(kind.tint.opacity(0.15))) }` | `.expired`: **4.53 / 4.86**; `.healthy`: 5.18 / 5.90; `.needsResign`: 4.64 / 7.09; `.adHoc`/`.removed`: 9.26 / 8.26 | **ACCEPT** |
| 2 | `TagPill` ([SetupView.swift:697-701](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L697-L701)) | Giữ `accentYellowText` (`:690`), bọc nền `Capsule().fill(Theme.Colors.surface).overlay(Capsule().fill(Theme.Colors.accentYellow.opacity(0.12)))` | **5.22 / 7.57** | **ACCEPT** |
| 3 | `StepBadge` ([Components.swift:364-371](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L364-L371)) | Số đổi sang `open ? Theme.Colors.primaryText : Theme.Colors.mute`; viền giữ `Theme.Colors.primary` | Trên card (`primary@0.12`): **6.15 / 5.34**; trên hàng mở (`primary@0.06` + `0.12`): **5.73 / 4.89** | **ACCEPT** |
| 4 | Page dot chưa chọn ([IntroView.swift:199-201](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L199-L201)) | `Theme.Colors.ash.opacity(0.55)` đổi sang `Theme.Colors.mute.opacity(0.80)` trên `canvas` | **3.56 / 4.74** (đạt >= 3.0:1 WCAG 1.4.11) | **ACCEPT** |
| 5 | Scrim ([TransformationOverlay.swift:40](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L40)) | `Color.black.opacity(0.42)` tăng lên `Color.black.opacity(0.70)` | Trên `canvas`: `white` **8.86 / 20.03**, `white@0.85` **6.97 / 14.33**; tâm glow (`0x2CD5C4@0.18`) trên `surface`: **6.35 / 14.33** và **5.13 / 10.74** | **ACCEPT** |

- **Bố cục nền đục của `StatusPill` / `TagPill`:** Cả hai đặt `.frame(height: 20)` trước `.background { Capsule()... }` và `.fixedSize()` sau cùng; hai lớp `Capsule()` đồng dạng nên không làm lệch viền, bo góc hay kích thước trên `.liquidGlass` ([WorkspaceGrid.swift:161,189-200](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift#L189-L200), [SetupView.swift:159,346,356,365](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L346-L365)) và hover overlay.
- **Ghim `Tests/ContrastTests.swift`:** Đủ 5 test palette mới ([ContrastTests.swift:250-338](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L250-L338)) và 2 source guard ([ContrastTests.swift:343-380](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L343-L380): `testPillsPaintAnOpaqueGroundUnderTheirTint` kiểm tra thứ tự `surface` trước `tint` ở cả `StatusPill` và `TagPill`; `testOpenStepBadgeUsesTheTextTokenForItsNumber` chặn dùng `primary` cho chữ số `StepBadge`).
- **Không regression:** [Theme.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift) không đổi hex nào nên không có cặp cũ nào từ pass thành fail.

*(Ghi chú nhỏ: trong `developer-261213-2107-wave7-implementation.md:35`, số tâm glow `6.55 / 14.71` và `5.29 / 11.03` là số đo trên nền `canvas`, còn `6.35` và `5.13` trong brief là trên `surface`; `ContrastTests.swift:321` kiểm tra cả hai nền `canvas` và `surface`.)*

---

## 3. ITEM A3 — Convert Again + Remove cho trạng thái `removed`: **ACCEPT**

- **Placement:**
  - **Settings row menu** ([SettingsView.swift:1049-1078](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1049-L1078)): giữ `settings.extensions.row.remove` ở cuối menu (`:1076-1078`); thêm nhánh `else if rec.installedPath != nil` (`:1062-1069`) ngay sau nhánh `if installed` với nút `settings.extensions.row.reconvert`.
  - **Dossier `actionButtons`** ([ExtensionDetailSheet.swift:164-226](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L164-L226)): dùng chung `actionSet(fullWidth:)` cho cả `HStack` ngang (`Spacer(minLength: 0)` ở đầu) và `VStack` dọc full-width trong `ViewThatFits`. Khi `isRemovedExternally` (`:50-53`), hai nút chết `Reveal in Finder` / `Re-sign Extension` được thay đúng bằng:
    1. `Remove`: `Button(role: .destructive, action: removeEntry)` dùng `.buttonStyle(.raycastTertiary)` và `Text(verbatim: removeTitle).foregroundStyle(Theme.Colors.accentRedText)` (`:186-193`)
    2. `Convert Again`: `Button(action: convertAgain)` dùng `.buttonStyle(.raycastPrimary)` (`:194-202`)
    3. `Done`: `.buttonStyle(.raycastTertiary)` + `.keyboardShortcut(.cancelAction)` (`:219-225`).
  - Khi `record.installedPath == nil` (chưa từng cài): `!installed` và `rec.installedPath == nil` ẩn nút Convert Again ở Settings menu ([SettingsView.swift:1062](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1062)); ở dossier, `isRemovedExternally` trả về `false` ([ExtensionDetailSheet.swift:50-53](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L50-L53)) nên không hiện cặp nút removed.
- **Hành vi & đồng bộ trạng thái:**
  - `convertAgain()` ([ExtensionDetailSheet.swift:240-244](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L240-L244)): `close()` -> `MainWindow.show()` -> `DispatchQueue.main.async { ConverterViewModel.shared.reconvert(record) }`, đồng bộ với `SettingsView.reconvert(_:)` ([SettingsView.swift:1102-1105](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1102-L1105)) và [StatusItemController.swift:366-369](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L366-L369).
  - `removeEntry()` ([ExtensionDetailSheet.swift:231-234](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L231-L234)): `close()` -> `DispatchQueue.main.async { remove() }` nối đúng sang `pendingRemovalID = rec.id` ([SettingsView.swift:155](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L155)) và `pendingRemoval = rec` ([UserModeView.swift:1062](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1062)), tránh đè sheet và giữ trọn xác nhận + hoàn tác 15 giây.
  - `clearRemoved`: [ExtensionHealthMonitor.swift:210-213](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L210-L213) xoá cả `removed` lẫn `pendingRemovedConfirmation`; [ConverterViewModel.swift:578-580](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift#L578-L580) gọi ngay sau `self.history.add(...)` và trước `scanSoon()` (`:587`).
  - Busy & source guards: [UserModeView.swift:1058](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1058) đổi từ `bulk.resignBusy` sang `!bulk.canResignOne` (đồng bộ với [SettingsView.swift:152](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L152)); nút `Remove` ở dossier disabled theo `isBusy` (`:193`), `Convert Again` ở dossier disabled theo `!RemovedExtensionActions.canReconvert(sourceExists:isBusy:)` (`:200-202`), ở Settings menu disabled theo `!bulk.canResignOne || checkingStoreID != nil || !FileManager.default.fileExists(atPath: rec.sourcePath)` ([SettingsView.swift:1067-1068](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1067-L1068)).
- **Motion & Accessibility:** [ExtensionDetailSheet.swift:150,156-158,266,283-284](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L283-L284) gắn đủ `swapTransition` + `.animation(Theme.Motion.pick(Theme.Motion.gentle, ...), value: isRemovedExternally)` ở `sheetContent` và `.animation(Theme.Motion.pick(Theme.Motion.micro, ...), value: isRemovedExternally)` ở `header`. Nút `Remove` dùng `Button(role: .destructive)` đúng VoiceOver.

---

## 4. Phán quyết hai DEVIATION của Developer: **ACCEPT**

- **(a) Kiểm chứng `'flow calls reconvert'` bằng existing reconvert tests + identity-carry-over test ([InputSelectionTests.swift:79-93](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/InputSelectionTests.swift#L79-L93)):** **ACCEPT.** Hai điểm gọi ở view ([ExtensionDetailSheet.swift:240-244](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L240-L244) và [SettingsView.swift:1102-1105](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1102-L1105)) chỉ là 3 dòng gọi thẳng `MainWindow.show()` rồi `DispatchQueue.main.async { ConverterViewModel.shared.reconvert(...) }`, giống hệt `StatusItemController`. Không nên thêm seam mock vào hai SwiftUI view chỉ để bọc một lời gọi 1 dòng, trong khi hợp đồng `reconvert(record)` (giữ `appName`, `pendingStoreId`, `pendingChromeId`) đã được ghim trong `InputSelectionTests`.
- **(b) Tách [RemovedExtensionActions.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/RemovedExtensionActions.swift):** **ACCEPT.** Phù hợp gợi ý của brief (tách pure helper để test không cần render sheet, đã phủ bởi [RemovedExtensionActionsTests.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/RemovedExtensionActionsTests.swift)). File đặt đúng tầng `Sources/Features/ExtensionDetail/`, chỉ `import Foundation`, không tham chiếu ngược hay tạo vòng phụ thuộc trong bốn tầng `Features -> Conversion -> Core`.

---

## 5. Copy 3 key mới: **ACCEPT**

- Đặt đúng trong [copy-settings.json:712-741](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L712-L741): `extension.detail.action.reconvert`, `extension.detail.action.remove`, `settings.extensions.row.reconvert`.
- Đủ 4 biến thể (`standard`/`agent` × `en`/`vi`) khớp đúng bảng của brief, không emoji, sạch clean-room (không nhắc tên đối thủ).
- `python3 -I scripts/gen-copy.py --check` trả về `ok copy tables match the JSON (588 keys)`.

---

## 6. Docs (`cf7a0088`): **FIX** (1 neo dòng sót ở `health.md` + lệch nhẹ ở `main.md`)

- [extension-detail.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/extension-detail.md): **ACCEPT** — cập nhật mục 2 (`:33-55`), bảng file (`:82-87`), và block kiểm chứng `#1`/`#3`/`#5` (`:108-141`); toàn bộ neo dòng đã đối chiếu khớp mã nguồn.
- [cai-dat-va-che-do.md:63-71](file:///Users/merlindumbledore/Projects/Vibeduck/docs/user-guide/cai-dat-va-che-do.md#L63-L71): **ACCEPT** — bổ sung đúng hành vi menu và dossier cho row đã gỡ ngoài app.
- [setup.md:100](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/setup.md#L100): **ACCEPT** — neo `StepBadge` cập nhật đúng `:343`.
- [health.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/health.md): **FIX** — bảng ở `:125`, trạng thái `:162-164`, list key `#4` (`:209-210`) và số test `#5` (`:226` = `17`) đã cập nhật đúng, nhưng **dòng bình luận kỳ vọng của block kiểm chứng `#2` tại [health.md:188](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/health.md#L188) bị sót**:
  - Hiện tại (`health.md:187-188`): `grep -n ... Sources/Features/Health/ExtensionHealthMonitor.swift` ghi `# 34, 136, 223, 354, 416`.
  - Thực tế hiện tại (và đã ghi trong bảng `:125`): `# 34, 136, 233, 364, 426`.
  - **Cách sửa cho PM:** đổi dòng `188` của `docs/features/health.md` từ `# 34, 136, 223, 354, 416` thành `# 34, 136, 233, 364, 426`.
- [main.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/main.md): neo `StepBadge` ở `:96` và `:176` cập nhật đúng `:343`. Ghi nhận thêm neo bị dịch do `StatusPill` và `UserModeView.swift:1062` tăng số dòng để PM tiện đồng bộ cùng lúc:
  - `main.md:122`: `AgentStamp` ghi `:150`, thực tế ở `Sources/Design/Components.swift:169`.
  - `main.md:111,151,175`: `summaryChips` (`:1312` → `:1313`), `firstRunChecklist` (`:1349` → `:1350`), `isRemoved` (`:1577` → `:1578`).
