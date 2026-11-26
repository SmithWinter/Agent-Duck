# Command Palette (⌘K)

**Trạng thái: xong (Phase 1 của bản 3.0).** Plan ở
`plans/261125-2356-v30-workspace-command-palette/plan.md`, phản biện ở `review.md`
cùng thư mục. Phase 2 (multi-drop workspace: lưới thẻ + panel inline) cũng đã xong —
xem `docs/features/batch-convert.md`.

Command Palette là một ô lệnh duy nhất mở bằng **⌘K**, gom mọi tác vụ của app:
convert, dán link Web Store, ký lại tất cả, sửa tất cả extension lỗi, export chẩn
doán/thống kê, báo lỗi, kiểm tra cập nhật, và mở từng trang Cài đặt (deep-link).

## Người dùng thấy gì

1. **Mở palette.** Nhấn **⌘K**: một sheet hiện lên trên cửa sổ chính (đúng pattern
   sheet ở `Sources/App.swift` — RootView), focus nhảy vào ô nhập, VoiceOver đọc tiêu
   đề qua `accessibilityLabel`. Menu item nằm ở `AppMenuCommands` với
   `keyboardShortcut("k")` (`Sources/App.swift`).
2. **Gõ để lọc.** Danh sách lệnh thu hẹp theo chuỗi gõ — lọc theo **tiêu đề đã
   lokalize** (không phải copy key), không phân biệt hoa/thường và **không phân biệt
   dấu**: gõ `cai dat` vẫn ra "Cài đặt" (`đ` được gập thành `d` riêng vì Unicode coi
   nó là chữ cái độc lập). Matcher thuần ở `CommandRegistry.matches(_:query:)` để test
   được không cần view. Hỗ trợ cả hai mode standard/agent, light/dark, Reduce Motion
   (`Theme.Motion.pick`).
3. **Các lệnh** (`CommandRegistry.commands`, `Sources/Core/CommandRegistry.swift`):
   - **Chuyển đổi extension…** — tương đương ⌘O: `MainWindow.show()` +
     `pickInput(allowBatch: true)`; gate `canPickInput`.
   - **Chuyển đổi từ liên kết Web Store…** — mở `WebStoreLinkSheetState`.
   - **Ký lại tất cả** / **Sửa tất cả** — gọi `BulkActions.shared.resignAll()` /
     `fixAll()`; hai hàm này đã được tách khỏi `SettingsView` ra controller chung
     `Sources/Features/Health/BulkActions.swift` (review O1), gate `canResignAll` /
     `canFixAll`.
   - **Export Diagnostics** / **Export Stats** — `DiagnosticsExport.save()` /
     `StatsExport.save()` (cùng action với menu Help).
   - **Báo lỗi** — mở `FeedbackSheetState`.
   - **Kiểm tra cập nhật** — `Updater.shared.checkForUpdates()`.
   - **Cài đặt → General/Extensions/Advanced/About** — deep-link qua
     `SettingsNavigation.shared.selectedTab` + `SettingsWindowController.show(vm:)`.
4. **Chạy lệnh.** ↑/↓ di chuyển, Return chạy lệnh đang chọn và đóng palette, Esc đóng.
   Dòng đang bị vô hiệu hoá (greyed) bị ↑/↓ bỏ qua, và Return trên đó không làm gì —
   giống hệt một cú click vào dòng đó (`CommandRegistry.runTarget` /
   `movedSelection`). Key handler là `NSEvent` local monitor trong `KeyHandling` (⌘V
   không bị dính vì palette là sheet, không phải overlay trong window — review S1).
   Lệnh bị vô hiệu hoá khi điều kiện không cho phép (ví dụ convert khi đang có batch
   chạy — cùng gate `canPickInput`).
5. **Copy.** Mọi chuỗi của palette dùng namespace `palette.*` trong
   `Resources/Localization/copy/copy-sheets.json`, đủ 4 biến thể (standard/agent ×
   en/vi), cân bằng bằng `python3 -I scripts/gen-copy.py --check` (477 keys).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/CommandPalette/CommandPalette.swift` | `CommandPaletteState` + view của palette, key handler |
| `Sources/Core/CommandRegistry.swift` | Danh sách lệnh + matcher thuần `matches`/`filter` + luật bàn phím `runTarget`/`movedSelection` |
| `Sources/Features/Health/BulkActions.swift` | Controller chung cho resign-all/fix-all (tách từ SettingsView) |
| `Sources/SettingsView.swift` | Quan sát `BulkActions.shared` thay vì giữ state riêng |
| `Sources/App.swift` | Menu item ⌘K + present sheet ở `RootView` |
| `Tests/CommandPaletteTests.swift` | Test matcher, registry, và key copy |
| `Resources/Localization/copy/copy-sheets.json` | 5 key `palette.*` |

Các neo dùng lại: `SettingsNavigation` + `SettingsWindowController.show(vm:)` +
`HealthNotifications.openSettings`, `Theme.Motion.pick` cho Reduce Motion
(`Sources/Design/Tokens.swift`), `CLILease` (`Sources/Core/CLILease.swift`) là chủ duy
nhất của engine slot — palette chỉ gọi action đã có sẵn, không tự chạy tác vụ đụng
engine khi slot bận.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên:

```bash
# 1. Plan 3.0 và review đi kèm.
ls plans/261125-2356-v30-workspace-command-palette/plan.md plans/261125-2356-v30-workspace-command-palette/review.md

# 2. Feature đã có code.
ls -d Sources/Features/CommandPalette Sources/Core/CommandRegistry.swift Tests/CommandPaletteTests.swift

# 3. ⌘K đã được gán cho palette.
grep -n 'keyboardShortcut("k")' Sources/App.swift
grep -rn "keyboardShortcut" Sources/ | grep -v "defaultAction\|cancelAction"

# 4. Bulk actions đã tách ra controller chung.
grep -n "func resignAll\|func fixAll" Sources/Features/Health/BulkActions.swift

# 5. Key palette.* đủ 4 biến thể; bảng cân bằng hai mode.
grep -c '"palette\.' Resources/Localization/copy/copy-sheets.json   # 5
python3 -I scripts/gen-copy.py --check                               # exit 0 (477 keys)

# 6. Test suite xanh.
bash scripts/test.sh
```
