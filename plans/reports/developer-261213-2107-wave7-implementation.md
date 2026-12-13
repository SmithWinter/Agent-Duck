# Developer Report — Wave 7 (A1 + A2 + A3)

- **Ngày:** 2026-12-13
- **Vai trò:** Developer
- **Base commit:** `4c773238`
- **Brief:** [designer-261213-2102-wave7-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261213-2102-wave7-brief.md)
- **Bối cảnh:** [pm-261213-2056-full-sweep.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/pm-261213-2056-full-sweep.md)

## Kết quả

Cả 3 item đã implement theo brief. Full gate `bash scripts/test.sh` xanh, exit 0:
**1091 test, 0 failure** (1078 cũ + 13 test mới), `gen-copy.py --check` = **588 keys**,
localization literals và batch-test picker đều xanh. Không đụng dữ liệu thật: mọi test
dùng thư mục tạm và defaults suite riêng.

## ITEM A1 — Empty state ở Settings → Extensions

Nhánh đầu của danh sách đổi từ `history.records.isEmpty && filteredNative.isEmpty` sang
`history.records.isEmpty && vm.nativeExtensions.isEmpty`, khớp `UserModeView.swift:1006`.
Người dùng có native extension mà query/filter rỗng giờ rơi vào nhánh `else if` sẵn có và
thấy `search.extensions.empty` / `search.extensions.none_flagged`, không còn thấy thông
điệp "chưa convert gì". Không thêm copy. Kịch bản này là điều kiện thuần trên hai mảng,
đúng như brief: nhánh hiển thị không tách thành helper nên không thêm unit test riêng —
tầng quyết định là một biểu thức trong view, và brief chỉ yêu cầu test unit "nếu brief yêu
cầu" (brief không yêu cầu).

## ITEM A2 — 5 cặp contrast đạt AA

| # | Thay đổi | Tỉ lệ sau (Light / Dark) |
|---|---|---|
| 1 | `StatusPill` vẽ nền đục `Theme.Colors.surface` dưới lớp `kind.tint@0.15` | expired 4.53 / 4.86; healthy 5.18 / 5.90; needsResign 4.64 / 7.09; adHoc & removed 9.26 / 8.26 |
| 2 | `TagPill` vẽ nền `surface` dưới `accentYellow@0.12` (giữ `accentYellowText`) | 5.22 / 7.57 |
| 3 | `StepBadge` mở: số dùng `primaryText`; viền vẫn `primary` | trên card 6.15 / 5.34; trên hàng mở 5.73 / 4.89 |
| 4 | Page dot chưa chọn: `ash@0.55` → `mute@0.80` | 3.56 / 4.74 (ngưỡng 3.0) |
| 5 | Scrim `TransformationOverlay` 0.42 → 0.70 | trắng 8.86 / 20.03; trắng 85% 6.97 / 14.33; tại tâm glow 6.55 / 14.71 và 5.29 / 11.03 |

Đã ghim vào `Tests/ContrastTests.swift`: 5 test palette mới (`testStatusPillsMeetAAOnTheOpaqueGroundTheyPaint`,
`testTagPillMeetsAAOnItsOpaqueGround`, `testOpenStepBadgeMeetsAAOnItsCardAndOnItsOpenRow`,
`testUnselectedPageDotMeetsTheComponentThreshold`, `testOverlayCopyMeetsAAOnTheScrimAndItsGlow`)
và 2 source-guard (`testPillsPaintAnOpaqueGroundUnderTheirTint`,
`testOpenStepBadgeUsesTheTextTokenForItsNumber`). ContrastTests từ 13 lên 21 test, xanh.
Không đổi hex token nào, nên không cặp nào trước đây pass bị ảnh hưởng.

## ITEM A3 — Convert Again + Remove cho trạng thái removed

- **Settings row menu:** khối `if installed { ... }` có thêm nhánh `else if rec.installedPath != nil`
  với nút `settings.extensions.row.reconvert`; disabled theo
  `!bulk.canResignOne || checkingStoreID != nil || sourcePath không tồn tại`, đúng brief.
  Mục "Gỡ bỏ" chung giữ nguyên vị trí cuối menu.
- **Dossier:** khi `isRemovedExternally`, cặp Reveal/Re-sign (vốn disabled) được thay bằng
  `Remove` (`Button(role: .destructive)`, `.raycastTertiary`, chữ `accentRedText`) và
  `Convert Again` (`.raycastPrimary`), rồi `Done`. Cả hàng ngang và fallback dọc đều dựng
  từ cùng `actionSet(fullWidth:)` nên hai biến thể không lệch nhau.
- **Hành vi:** Convert Again gọi `close()`, `MainWindow.show()`, rồi
  `DispatchQueue.main.async { ConverterViewModel.shared.reconvert(record) }` — cùng thứ tự
  với menu bar (`StatusItemController.swift:366-369`). Remove gọi `close()` rồi mở
  `UninstallConfirmSheet` ở lượt run-loop sau, nên xác nhận + hoàn tác 15 giây vẫn chạy;
  Settings dùng `pendingRemovalID`, cửa sổ chính dùng `pendingRemoval`.
- **Điều kiện thuần:** tách `RemovedExtensionActions.isRemoved` / `canReconvert` để test
  không cần render sheet; sheet và menu cùng dựa trên nó.
- **Disabled:** dossier `Convert Again` khoá khi `isBusy` hoặc source không còn; `Remove`
  khoá khi `isBusy`. `UserModeView` đổi `isBusy: bulk.resignBusy` → `isBusy: !bulk.canResignOne`
  để hai caller đồng bộ (đúng brief).
- **Clear removed:** `ExtensionHealthMonitor.clearRemoved(_:)` xoá `id` khỏi `removed` và
  `pendingRemovedConfirmation`; `ConverterViewModel` gọi ngay sau `history.add(...)`, trước
  `scanSoon()` như cũ để lượt quét trễ dọn cặp `id:removed` trong `extensionHealth.announced`.
- **Motion/a11y:** `actionButtons` giữ `swapTransition` + `.animation(... value: isRemovedExternally)`;
  header thêm `.animation(Theme.Motion.micro ... value: isRemovedExternally)` cho pill
  `.removed`; `Remove` là `Button(role: .destructive)` để VoiceOver đọc đúng vai trò.
- **Copy:** 3 key mới trong `copy-settings.json`, đủ standard/agent × en/vi, không emoji,
  clean-room. `gen-copy.py` sinh lại 4 bảng `.strings`; `--check` = 588 keys.

## Docs

- `docs/features/extension-detail.md`: mục 2 mô tả cặp nút removed, bảng file (neo dòng mới,
  thêm dòng `RemovedExtensionActions.swift`), block kiểm chứng `#1`/`#3`/`#5` (thêm key mới).
- `docs/user-guide/cai-dat-va-che-do.md`: menu và dossier của row đã gỡ ngoài app.
- `docs/features/health.md`: neo dòng `ExtensionHealthMonitor`, mô tả `clearRemoved`, `#5` = 17 test,
  danh sách key copy thêm 3 key mới.
- `docs/features/setup.md`, `docs/features/main.md`: neo `StepBadge` `:324` → `:343` do block
  `StatusPill` dài thêm.
- A1 không có docs riêng (không tài liệu nào mô tả empty state đó).

## Commit (local, chưa push)

1. `fix(settings): stop claiming the list is empty when a filter emptied it`
2. `fix(design): lift five component pairs to AA on opaque grounds`
3. `feat(extension-detail): offer convert again and remove on a removed record`
4. `docs(features): record the removed-row actions and re-anchor moved lines`
5. `docs(reports): record the wave 7 implementation` (report này)

`Vibeduck.xcodeproj` được sinh lại bằng `xcodegen generate` và nằm trong commit 3.

## Lệch so với brief

- Brief gợi ý test "flow gọi đúng `ConverterViewModel.reconvert(rec)`". Không có seam để
  chặn lời gọi từ view, nên phần đó được chứng minh bằng test sẵn có
  (`InputSelectionTests`: tên app, `retryAction == .reconvert(id)` trong
  `ConversionQueueFlowTests`) cộng một test mới khẳng định reconvert mang theo
  `storeId`/`chromeId`. Phần nối nút là một dòng gọi đúng API brief chỉ định.
- Brief ghi `MainWindow.show()`; code hiện có cả `show()` lẫn `show(using:)`, dùng bản
  không tham số như các call site khác.

## Câu hỏi còn mở

- `plans/reports/designer-261213-2102-wave7-brief.md` đang untracked (Designer là read-only).
  Tôi không tự commit file của vai trò khác; PM quyết định đưa vào trail hay không.
