# Command Palette (⌘K)

**Trạng thái: đã lên kế hoạch (bản 3.0), chưa implement.** Toàn bộ hành vi mô tả ở
dưới là hành vi dự kiến trong plan
`plans/261125-2356-v30-workspace-command-palette/plan.md` (Phase 1); hiện chưa có code
trong `Sources/Features/CommandPalette/`. Khi Phase 1 xong, lật trạng thái này sang
"xong" và chạy lại các lệnh ở mục kiểm chứng — một số lệnh hiện kiểm "chưa có code"
sẽ đỏ khi code lên, đúng như quy ước của bộ tài liệu.

Command Palette là một ô lệnh duy nhất mở bằng **⌘K** trong cửa sổ chính, gom mọi
tác vụ của app: convert, nhập từ trình duyệt, dán link Web Store, ký lại tất cả,
sửa tất cả extension lỗi, kiểm tra sức khoẻ, mở trang Cài đặt (deep-link), và mở
nhật ký/chẩn đoán.

## Người dùng thấy gì (dự kiến — đã lên kế hoạch)

1. **Mở palette.** Nhấn **⌘K** trong cửa sổ chính: một ô tìm kiếm hiện lên (dự kiến
   là một sheet, theo đúng pattern `.interactiveDismissDisabled` đang dùng cho sheet
   hàng đợi ở `Sources/App.swift:637-640`), focus nhảy vào ô nhập, VoiceOver đọc tiêu
   đề của palette. ⌘K hiện còn trống — các phím tắt đang dùng chỉ là ⌘, (Cài đặt,
   `Sources/App.swift:521`), ⌘O (convert, `:563`) và ⌘⇧I (nhập trình duyệt,
   `Sources/Features/ChromeImport/ChromeImportView.swift:52`).
2. **Gõ để lọc.** Danh sách lệnh thu hẹp theo chuỗi gõ, với tên lệnh và phím tắt
   (nếu có) hiện bên phải. Danh sách hỗ trợ cả hai mode standard/agent, light/dark,
   Reduce Motion và VoiceOver (đọc bằng `Announcer` như các announce hiện có,
   `Sources/UserModeView.swift:648-663`).
3. **Các lệnh dự kiến** (danh sách từ các action hiện có):
   - **Chuyển đổi extension…** — tương đương ⌘O: `pickInput(allowBatch: true)`
     (`Sources/ConverterViewModel.swift:943`).
   - **Nhập từ trình duyệt…** — mở `ChromeImport` (⌘⇧I).
   - **Chuyển đổi từ liên kết Web Store…** — mở `WebStoreLinkSheetState`
     (`Sources/UserModeView.swift` action row).
   - **Ký lại tất cả** và **Sửa tất cả** — đang là `private func resignAll()` /
     `fixAll()` trong `SettingsView` (`Sources/SettingsView.swift:957`, `:993`);
     Phase 1 phải tách ra một controller chung trước (xem
     `plans/261125-2356-v30-workspace-command-palette/review.md` O1).
   - **Kiểm tra sức khoẻ** — `ExtensionHealthMonitor.shared.scan()`
     (đã được gọi như vậy sau mỗi lần ký lại, `Sources/UserModeView.swift`).
   - **Mở Cài đặt → tab bất kỳ** — deep-link qua `SettingsNavigation.shared.selectedTab`
     (`Sources/SettingsView.swift:24-27`) + `SettingsWindowController.show(vm:)`
     (`Sources/SettingsWindowController.swift:16`); đúng pattern của
     `HealthNotifications.openSettings(_:)` (`Sources/Features/Health/ExtensionHealthMonitor.swift:170-173`).
   - **Nhật ký / chẩn đoán** — mở debug log của extension đã chọn (khi bản ghi có
     `debug` bật, qua `DebugLog.open`) hoặc export chẩn đoán (`DiagnosticsExport.save`,
     menu Help ở `Sources/App.swift:531-532`). Xem review O2 về việc phải định nghĩa rõ
     "mở log" là gì.
4. **Chạy lệnh.** Enter chạy lệnh đang chọn và đóng palette; Esc đóng palette. Lệnh
   bị vô hiệu hoá khi điều kiện không cho phép (ví dụ convert khi đang có batch chạy —
   cùng gate `canPickInput`, `Sources/ConverterViewModel.swift:271-275`).
5. **Copy.** Mọi chuỗi của palette dùng key mới namespace `palette.*` trong
   `Resources/Localization/copy/*.json`, cả hai mode standard/agent, giữ cân bằng bằng
   `python3 -I scripts/gen-copy.py --check`.

## File chính (dự kiến)

| File | Vai trò | Trạng thái |
|---|---|---|
| `Sources/Features/CommandPalette/` | View + model của palette, danh sách lệnh | **chưa có** — Phase 1 của plan 3.0 |
| `Tests/CommandPaletteTests.swift` | Test một file một đơn vị | **chưa có** — Phase 1 |
| `Sources/SettingsView.swift` | `resignAll`/`fixAll` phải được tách ra controller chung để palette gọi được | sửa ở Phase 1 (hiện `:957`, `:993` là private) |
| `Sources/App.swift` | Phím ⌘K và điểm present palette | sửa ở Phase 1 |
| `Resources/Localization/copy/*.json` | Key `palette.*` cho cả hai mode | thêm ở Phase 1 |

Các neo đang có sẵn để palette dùng lại: `SettingsNavigation` (`Sources/SettingsView.swift:24-27`),
`SettingsWindowController.show(vm:)` (`Sources/SettingsWindowController.swift:16`),
`HealthNotifications.openSettings` (`ExtensionHealthMonitor.swift:170-173`),
`ConversionQueue.shared` cho lệnh xem hàng đợi (khi workspace inline của Phase 2 lên),
`CLILease` (`Sources/Core/CLILease.swift:3`) là chủ duy nhất của engine slot — palette
không được tự ý chạy tác vụ đụng engine khi slot đã bận.

## Trạng thái hiện tại

- **Chưa (đã lên kế hoạch).** Chưa có thư mục `Sources/Features/CommandPalette/`, chưa
  có key `palette.*`, ⌘K chưa được gán. Chỉ có plan và tài liệu này.
- **Xong (sẵn sàng để Phase 1 dùng):** deep-link Settings (`SettingsNavigation` +
  `SettingsWindowController.show` + `HealthNotifications.openSettings`), phím ⌘K còn
  trống, `Announcer` cho VoiceOver, `Theme.Motion.pick` cho Reduce Motion
  (`Sources/Design/Tokens.swift:34`), và các action đơn lẻ (convert ⌘O, import ⌘⇧I,
  web store link).
- **Chưa xong (Phase 1 phải làm):** tách `resignAll`/`fixAll` khỏi `SettingsView`
  thành controller chung; định nghĩa rõ lệnh "mở log"; thêm key `palette.*` cân
  bằng hai mode.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên. Các lệnh 2 và 5 **cố ý kiểm
trạng thái "chưa implement"**: khi Phase 1 xong, hai lệnh đó sẽ đỏ — lúc đó phải lật
trạng thái tài liệu sang "xong" và cập nhật lại hai lệnh này.

```bash
# 1. Plan 3.0 tồn tại và review đi kèm.
ls plans/261125-2356-v30-workspace-command-palette/plan.md plans/261125-2356-v30-workspace-command-palette/review.md

# 2. Feature còn chưa có code (đã lên kế hoạch) — sẽ đổi khi Phase 1 xong.
ls -d Sources/Features/CommandPalette 2>&1    # kỳ vọng: "No such file or directory"
ls Tests/CommandPaletteTests.swift 2>&1        # kỳ vọng: "No such file or directory"

# 3. ⌘K chưa bị phím tắt nào chiếm.
grep -rn 'keyboardShortcut("k"' Sources/ || echo "⌘K còn trống"   # phải in "⌘K còn trống"
grep -rn "keyboardShortcut" Sources/ | grep -v "defaultAction\|cancelAction"
# phải ra đúng: App.swift:521 (⌘,), App.swift:563 (⌘O), ChromeImportView.swift:52 (⌘⇧I)

# 4. Các neo deep-link Settings mà palette sẽ dùng đang đúng chỗ đã trích dẫn.
grep -n "final class SettingsNavigation" Sources/SettingsView.swift          # :24
grep -n "static func show(vm" Sources/SettingsWindowController.swift        # :16
grep -n "static func openSettings" Sources/Features/Health/ExtensionHealthMonitor.swift  # :170

# 5. Chưa có key palette.* trong bảng copy; bảng vẫn cân bằng hai mode.
grep -rh '"palette\.' Resources/Localization/copy/ | wc -l                  # kỳ vọng: 0 (hiện tại)
python3 -I scripts/gen-copy.py --check                                       # exit 0

# 6. resignAll/fixAll đang là private của SettingsView — việc Phase 1 phải tách.
grep -n "private func resignAll\|private func fixAll" Sources/SettingsView.swift   # :957 và :993

# 7. Các action đơn lẻ mà palette gom lại.
grep -n 'keyboardShortcut("o")' Sources/App.swift                           # :563 (convert)
grep -n "pickInput(allowBatch" Sources/ConverterViewModel.swift             # :943
grep -n "DiagnosticsExport.save" Sources/App.swift                           # menu Help
```
