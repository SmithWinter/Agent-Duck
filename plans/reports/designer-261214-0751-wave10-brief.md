# Designer UI/UX Brief — Wave 10 (Backlog C: Accessibility, Motion, Layout & Trash-Failure Surface)

- **Ngày:** 2026-12-14 07:51 +0700
- **HEAD:** `816d2112` (nhánh `main`)
- **Vai trò:** Designer (READ-ONLY với code; chỉ xuất brief)
- **Phạm vi:** Đúng 7 nhóm finding trong Wave 10 theo backlog [pm-261213-2056-full-sweep.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/pm-261213-2056-full-sweep.md), ruling [qc-261213-2056-full-sweep.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/qc-261213-2056-full-sweep.md), đánh đổi wave 9 [pm-261214-0746-wave9.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/pm-261214-0746-wave9.md), và audit [designer-261213-2045-full-sweep-audit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261213-2045-full-sweep-audit.md). Không thêm feature ngoài 7 nhóm này.
- **Nguyên tắc thiết kế:** Clean-room tuyệt đối; mọi layout, màu, bán kính, khoảng cách và chuyển động đều đi từ token gốc trong [Theme.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift), [Tokens.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift), [Motion.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift) và component gốc trong [Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift), [HealthBanner.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift).

---

## Tóm tắt nhanh các nhóm

| # | Nhóm | Mức độ | File đích dự kiến | Copy key mới |
|---|---|---|---|---|
| 1 | VoiceOver — `UndoRemovalWindow` | P2 | `UndoRemovalWindow.swift`, `ConversionHistory.swift`, `copy-undo.json` | `undo.removal.undone` |
| 2 | VoiceOver — `HistoryIcon` monogram | P2 | `Components.swift` | Không |
| 3 | VoiceOver — `Color.clear` đọc `"Healthy"` | P2 | `UserModeView.swift` | Không |
| 4 | Transition pill/mark `removed` + Reduce Motion | P2 | `SettingsView.swift`, `UserModeView.swift`, `ExtensionDetailSheet.swift` | Không |
| 5 | Hover `RecentConversions.nativeRow` | P2 | `UserModeView.swift` | Không |
| 6 | Settings Search + `OriginFilterBar` chồng `HStack` | P2 | `SettingsView.swift` | Không |
| 7 | Surface UI khi `trash` thất bại (app kẹt trên đĩa) | **P1** | `ConversionHistory.swift`, `ExtensionHealthMonitor.swift`, `SettingsView.swift`, `UserModeView.swift`, `TrashFailureBanner.swift` *(hoặc trong `HealthBanner.swift`)*, `copy-settings.json`, `ContrastTests.swift` | `settings.extensions.trash_failed.*` (5 key) |

---

## Nhóm 1: VoiceOver — `UndoRemovalWindow`

### Hiện trạng
- [UndoRemovalWindow.swift:9-95](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L9-L95) là `NSPanel` nổi với style `.borderless, .nonactivatingPanel`, `becomesKeyOnlyIfNeeded = true`.
- Khi [present(_:)](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L55-L68) chạy, panel hiện lên trong 15 giây (`ConversionHistory.undoWindow = 15`), nhưng **không gọi `Announcer.say(...)`**. Vì là `.nonactivatingPanel`, VoiceOver không tự chuyển focus tới panel và người dùng khiếm thị hoàn toàn không biết có cửa sổ hoàn tác vừa mở (cũng không biết lần gỡ trước vừa bị `supersededName` chốt vĩnh viễn).
- Khi người dùng bấm Hoàn tác ([undo()](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L82-L85)), panel đóng ngay mà focus vẫn nằm ở cửa sổ trước đó; không có thông báo xác nhận record đã quay lại danh sách.

### Hành vi mong muốn
1. **Lúc panel xuất hiện (`present`):**
   - Gọi `Announcer.say(...)` ngay sau `orderFrontRegardless()` bên trong `UndoRemovalWindow.present(_ notice:)` (KHÔNG gắn vào `.onAppear` của `UndoRemovalPanel`, vì `UndoRemovalWindow` tái sử dụng cùng instance `shared` khi có lần gỡ thứ hai đè lên lần thứ nhất; gọi tại `present` đảm bảo cả lần đầu lẫn lần supersede đều phát thông báo đúng 1 lần và tách được logic tạo câu sang hàm pure để test).
   - **Nội dung câu đọc:** tái sử dụng 100% các key hiện có trong [copy-undo.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-undo.json) và [copy-undo-supersede.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-undo-supersede.json):
     - Ghép `copy("undo.removal.title", mode: mode, args: [notice.name])` + `". "` + `copy("undo.removal.hint", mode: mode)`.
     - Nếu `let supersededName = notice.supersededName`: nối thêm `" "` + `copy("undo.removal.superseded", mode: mode, args: [supersededName])` (vì `undo.removal.hint` đã kết thúc bằng dấu `.`).
   - Tách thành hàm pure `static func announcement(for notice: ConversionHistory.UndoRemovalNotice, mode: AppMode) -> String` trên `UndoRemovalWindow` để unit test kiểm tra trực tiếp không cần hiện panel.
2. **Lúc người dùng bấm Hoàn tác (`undo()`):**
   - Chỉ announce khi `history?.undoRemoval()` thực sự khôi phục được record đang chờ (tránh đọc xác nhận giả nếu đồng hồ 15 giây vừa hết ngay sát lúc bấm — cho `undoRemoval()` trả `@discardableResult func undoRemoval() -> String?` hoặc đọc tên đang pending trước khi gọi).
   - Nếu khôi phục thành công, gọi `Announcer.say(copy("undo.removal.undone", mode: ModeStore.shared.mode, args: [name]))`.

### Token, Component & Copy
- **Component gốc:** `Announcer.say(_:)` ([Components.swift:103-120](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L103-L120)), `copy(_:mode:args:)` ([Copy.swift:39-45](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Copy.swift#L39-L45)).
- **Copy key dùng lại:** `undo.removal.title`, `undo.removal.hint`, `undo.removal.superseded`.
- **Copy key mới đề xuất** (thêm vào [copy-undo.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-undo.json)):

```json
  "undo.removal.undone": {
    "standard": {
      "en": "Restored %@",
      "vi": "Đã khôi phục %@"
    },
    "agent": {
      "en": "%@ is back on the roster",
      "vi": "Đã đưa %@ trở lại danh sách"
    }
  }
```

### Tiêu chí nghiệm thu (AC)
1. `UndoRemovalWindow.announcement(for:mode:)` trả chuỗi chứa tên extension, con số `15` (từ `undo.removal.hint`), và khi `supersededName != nil` thì chứa thêm tên bị chốt ở cả `AppMode.standard` lẫn `AppMode.agent`.
2. `UndoRemovalWindow.present(_:)` gọi `Announcer.say(...)` với chuỗi từ `announcement(for:mode:)`; `UndoRemovalWindow.undo()` chỉ gọi `Announcer.say(...)` với key `undo.removal.undone` khi `undoRemoval()` thực sự trả record về.
3. Key `undo.removal.undone` có đủ 4 biến thể `en/vi × standard/agent`; `python3 -I scripts/gen-copy.py --check` và `LocalizationParityTests` xanh.

---

## Nhóm 2: VoiceOver — `HistoryIcon` monogram

### Hiện trạng
- [Components.swift:131-158](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L131-L158): `HistoryIcon` hiển thị ảnh icon của extension hoặc fallback `Text(monogram)` (chữ cái đầu tên app, hoặc `"?"`) trên nền `.liquidGlass(radius: Theme.Radius.sm)`.
- Toàn app có 8 call site dùng `HistoryIcon` (`RecentConversions.nativeRow`, `RecentConversions.row`, `SettingsView.nativeRow`, `SettingsView.extensionIdentity`, `ExtensionDetailSheet.header`, `ChromeImportView`, `WorkspaceGrid`, `ConversionQueueView`), và ở **mọi** vị trí đó `HistoryIcon` luôn đứng ngay cạnh tên đầy đủ của extension (`Text(rec.name)` / `Text(entry.name)` / `Text(ext.name)`).
- Vì không có `.accessibilityHidden(true)`, khi `iconData == nil` thì VoiceOver đọc rời một chữ cái đơn lẻ (ví dụ `"D"`, rồi mới đọc `"Dark Reader"`), hoặc khi có `iconData` có thể expose thêm một node ảnh không có mô tả ở các container chưa combine.

### Hành vi mong muốn
- `HistoryIcon` là phần tử **trang trí/nhận diện thị giác thuần tuý** (giống hệt `StepBadge` ở [Components.swift:376](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L376) và `BrandMark` ở [BrandMark.swift:10](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/BrandMark.swift#L10)), vì tên app đầy đủ luôn đứng ngay bên cạnh.
- Đặt `.accessibilityHidden(true)` trên toàn bộ root view của `HistoryIcon.body` trong [Components.swift:151](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L151) (ẩn cả nhánh `Image` lẫn nhánh `Text(monogram)`). Không gán label tên app lặp lại vào `HistoryIcon` (tránh VoiceOver đọc tên app 2 lần liên tiếp trong một hàng).

### Token & Component
- Giữ nguyên token gốc trên `HistoryIcon`: `Theme.Radius.sm`, `Theme.Font.captionStrong()`, `Theme.Colors.body`, `.liquidGlass(radius: Theme.Radius.sm)`.

### Tiêu chí nghiệm thu (AC)
1. Trong [Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift), `HistoryIcon.body` có `.accessibilityHidden(true)` áp lên container ngoài của tile (phủ cả `Image(nsImage:)` và `Text(monogram)`).
2. Source-guard / unit test xác nhận `HistoryIcon` ẩn khỏi VoiceOver; khi đọc các hàng ở `RecentConversions`, `SettingsView`, `ExtensionDetailSheet`, `ChromeImportView`, VoiceOver không đọc chữ cái monogram rời.

---

## Nhóm 3: VoiceOver — `Color.clear` đọc `"Healthy"` & chuẩn nhãn trạng thái

### Hiện trạng
- Trong `RecentConversions.row` ([UserModeView.swift:1526-1536](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1526-L1536)):
  - Với extension ngoại (`rec.installedOrigin == .appStore` hoặc `.native`) mà không gặp sự cố (`health` là `.ok` hoặc `.native`), `ExtensionOrigin.showsHealthMark(origin:health:)` trả `false` nên rơi vào nhánh `else`:
    ```swift
    Color.clear
        .frame(width: 16)
        .accessibilityLabel(status)
    ```
  - Lúc này `health(of: rec)` trả `.ok` (do monitor không đưa extension ngoại vào `issues`), dẫn tới `status` lấy key `settings.extensions.status.healthy` (`"Healthy"` / `"Đạt chuẩn"`). Kết quả: trên một khoảng trống vô hình `Color.clear` của app ngoại mà app cố tình **không** đánh giá sức khoẻ, VoiceOver lại đọc `"Healthy"` — trái ngược hoàn toàn với comment thiết kế ngay phía trên ([UserModeView.swift:1520-1525](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1520-L1525)).
  - Đối lập với `RecentConversions.nativeRow` ([UserModeView.swift:1264-1266](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1264-L1266)) và `SettingsView.nativeRow` ([SettingsView.swift:856-860](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L856-L860)) vốn đều đặt `.accessibilityHidden(true)` lên slot giữ chỗ vô hình.

### Hành vi mong muốn & Chốt nhãn VoiceOver theo từng trạng thái
1. **Sửa `Color.clear` ở `RecentConversions.row`:** đổi `.accessibilityLabel(status)` thành `.accessibilityHidden(true)` ([UserModeView.swift:1533-1535](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1533-L1535)). Khi `showsHealthMark == false` (extension ngoại không có lỗi), `OriginLabel` ngay bên cạnh đã đọc `"From App Store"` / `"Native"` (`"Từ App Store"` / `"Bản gốc"`), nên không gắn thêm nhãn sức khoẻ giả vào khoảng trống căn lề `16pt`.
2. **Chốt bảng nhãn VoiceOver chuẩn cho mọi trạng thái `status` (áp dụng đồng nhất cho `StatusMarkView`, `StatusPill`, `ExtensionHealthPill`):**

| Điều kiện trạng thái | View hiển thị | Copy key đọc bởi VoiceOver | Giá trị Standard (EN / VI) |
|---|---|---|---|
| `isRemoved == true` (đã gỡ ngoài app) | `StatusMarkView` (`minus.circle`) / `StatusPill(kind: .removed)` | `settings.extensions.status.removed` | `"Removed outside app"` / `"Đã gỡ ngoài app"` |
| `.ok` với `own`/`converted` | `StatusMarkView` (`checkmark.circle.fill`) / `ExtensionHealthPill` | `settings.extensions.status.healthy` | `"Healthy"` / `"Đạt chuẩn"` |
| `.ok` hoặc `.native` với `appStore`/`native` | `Color.clear` (16pt spacer) / ẩn pill ở Settings | *(ẩn — `.accessibilityHidden(true)`)* | Không đọc (chỉ `OriginLabel` đọc nguồn) |
| `.adHoc` | `StatusMarkView` / `ExtensionHealthPill` | `settings.extensions.status.adhoc` | `"Not signed with an Apple account"` / `"Chưa ký bằng tài khoản Apple"` |
| `.missingSandbox`, `.invalidSignature`, `.unsigned` | `StatusMarkView` / `ExtensionHealthPill` | `settings.extensions.status.needs_resign` | `"Needs Re-sign"` / `"Cần ký lại"` |
| `.notRegistered` | `StatusMarkView` / `ExtensionHealthPill` | `settings.extensions.status.unregistered` | `"Not registered in Safari"` / `"Chưa đăng ký trong Safari"` |
| `.disabledInSafari` | `StatusMarkView` / `ExtensionHealthPill` | `settings.extensions.status.disabled` | `"Turned off in Safari"` / `"Đã tắt trong Safari"` |

3. **Lưu ý `nativeRow` (`UserModeView.swift:1278`, `SettingsView.swift:869`):** hiện `.accessibilityLabel(entry.name)` trên `Button` ghi đè `OriginLabel` bên trong. Để thông tin nguồn gốc không bị rơi mất với người dùng VoiceOver khi duyệt hàng native, giữ `.accessibilityLabel(entry.name)` và đặt origin vào đầu `.accessibilityValue` (ví dụ `"\(copy(originKey, mode: mode)), \(subtitle)"`) nếu không phá test hiện tại, hoặc giữ nguyên hợp đồng `OriginLabel` đọc được riêng. *(Chỉ gộp `OriginLabel` vào `accessibilityValue` của `nativeRow` — không đụng bố cục visual).*

### Token & Component
- `Theme.Colors.mute` (`minus.circle`), `StatusMarkView` (`UserModeView.swift:1599-1622`), `StatusPill` (`Components.swift:10-80`), `ExtensionHealthCopy` (`HealthBanner.swift:74-144`).

### Tiêu chí nghiệm thu (AC)
1. Trong `RecentConversions.row` ([UserModeView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift)), `Color.clear` ở nhánh `else` dùng `.accessibilityHidden(true)` và **không** còn `.accessibilityLabel(status)`.
2. Mọi trạng thái trong bảng trên giữ đúng mapping copy key qua `ExtensionHealthCopy.pillKey(_:)` và `settings.extensions.status.removed`.

---

## Nhóm 4: Transition pill / mark `removed` (tuân thủ Reduce Motion)

### Hiện trạng
1. **[SettingsView.swift:1005-1021](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1005-L1021) (`extensionTrailing`):**
   - `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: isRemoved(rec))` và `value: state` đang gắn trực tiếp **bên trong** từng nhánh `if isRemoved(rec)` / `else if installed, ...`.
   - Khi `isRemoved(rec)` hoặc `installed` hoặc `state` đổi lúc danh sách đang mở, SwiftUI chèn/gỡ `StatusPill(kind: .removed)` hoặc `ExtensionHealthPill` mà **không** chạy animation vì modifier nằm trên view con bị huỷ/tạo mới, và thiếu `.transition(...)`.
2. **[UserModeView.swift:1526-1536](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1526-L1536) (`RecentConversions.row`):**
   - `if isRemoved { StatusMarkView(...) } else if ... { StatusMarkView(...) } else { Color.clear }` tách hai nhánh `StatusMarkView` riêng biệt, thiếu `.transition(...)` và thiếu `.animation(..., value: isRemoved)` / `value: state` trên container cha. Khi một extension bị gỡ ngoài app, mark đổi giật cục (hoặc chạy lại `StampIn` từ đầu) thay vì chuyển trạng thái mượt mà.
3. **[ExtensionDetailSheet.swift:264-285](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L264-L285) (`header`):**
   - Đã có `.transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))` cho cả `StatusPill(kind: .removed)` và `ExtensionHealthPill`, và `.animation(..., value: inspection != nil)` + `value: isRemovedExternally` trên `HStack` cha. Tuy nhiên nếu `inspection?.health` đổi sau một lần re-sign (khi `inspection != nil` vẫn là `true`), thiếu `value: inspection?.health` ở `HStack` cha.

### Hành vi mong muốn
1. **Chuẩn hoá `SettingsView.extensionTrailing` ([SettingsView.swift:997-1024](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L997-L1024)):**
   - Gỡ hai `.animation(...)` gắn bên trong nhánh `if`/`else if`.
   - Gắn `pillTransition` (khớp với `ExtensionDetailSheet`):
     - Bình thường: `.opacity.combined(with: .scale(scale: 0.92))`
     - Reduce Motion: `.opacity` (tuyệt đối không scale)
   - Đưa `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: ...)` lên `HStack` cha của `extensionTrailing` cho cả `isRemoved(rec)`, `state`, `installed`, và `bulk.resigningGenerations[rec.id] != nil` (hoặc gom thành một `Equatable` value cho slot trailing).
2. **Chuẩn hoá `RecentConversions.row` ([UserModeView.swift:1526-1536](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1526-L1536)):**
   - Bọc khối `if isRemoved ... else if showsHealthMark ... else { Color.clear }` trong một container (ví dụ `Group` hoặc `ZStack` rộng `16pt`) có `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: isRemoved)` và `value: state` (tách biệt với `value: hovered == ...` ở ngoài row).
   - Gộp hai nhánh `StatusMarkView` (`isRemoved` và `showsHealthMark`) về cùng một nhánh `if isRemoved || showsHealthMark` để dùng chung `StatusMarkView` (khi chuyển từ healthy/issue sang removed, `StatusMarkView` giữ nguyên identity nên `.contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))` phát huy tác dụng mượt mà thay vì reset `StampIn`).
   - Gắn `.transition(.opacity)` lên `StatusMarkView` và `Color.clear` cho trường hợp chuyển giữa có mark và không có mark (ví dụ app ngoại chuyển sang removed).
   - **Kiểm tra Reduce Motion:** `Theme.Motion.pick(Theme.Motion.micro, reduceMotion: true)` trả về `Theme.Motion.fade` (150ms cross-fade, [Tokens.swift:22-28](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift#L22-L28)), và `StatusMarkView` chuyển từ `.symbolEffect(.replace)` sang `.opacity`; `StampIn` cũng chỉ giữ fade 150ms.
3. **Bổ sung `ExtensionDetailSheet.header`:** thêm `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: inspection?.health)` cạnh hai `.animation` sẵn có ở [ExtensionDetailSheet.swift:279-284](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L279-L284).

### Token & Component
- `Theme.Motion.micro` (`spring(response: 0.18, dampingFraction: 0.80)`), `Theme.Motion.fade` (`easeInOut(duration: 0.15)`), `Theme.Motion.pick(_:reduceMotion:)`.

### Tiêu chí nghiệm thu (AC)
1. Trong `SettingsView.extensionTrailing`, không còn `.animation(...)` nằm bên trong nhánh `if isRemoved(rec)` / `else if ... ExtensionHealthPill`; `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: ...)` nằm trên `HStack` cha và cả `StatusPill(kind: .removed)` lẫn `ExtensionHealthPill` đều có `.transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))`.
2. Trong `RecentConversions.row`, slot status mark dùng chung nhánh `StatusMarkView` cho `isRemoved` và `showsHealthMark` (hoặc có `.transition(.opacity)` + `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), ...)` ở container bọc slot status mark).
3. Mọi nhánh đều truyền qua `Theme.Motion.pick(..., reduceMotion: reduceMotion)` và chỉ dùng `.opacity` khi `reduceMotion == true`.

---

## Nhóm 5: Hover `RecentConversions.nativeRow`

### Hiện trạng
- Record `row(_ rec:)` trong `RecentConversions` ([UserModeView.swift:1541-1550](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1541-L1550)) đổi nền thành `Theme.Colors.surfaceElevated` trong bo góc `Theme.Radius.sm` với animation `Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil)`.
- `nativeRow(_ entry:)` ([UserModeView.swift:1239-1281](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1239-L1281)) đã là `Button` bấm được để mở System Settings → Extensions, nhưng `@State private var hovered: UUID?` ([UserModeView.swift:985](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L985)) chỉ nhận `UUID?` nên `nativeRow` (`NativeExtensionEntry.id` là `String`) không có bất kỳ hiệu ứng hover nào.

### Hành vi mong muốn
- `nativeRow` dùng **chính xác cùng quy tắc hover** với record `row`:
  - Đổi `@State private var hovered: UUID?` thành kiểu đại diện cho cả hai loại hàng, ví dụ:
    ```swift
    private enum HoveredRow: Hashable {
        case record(UUID)
        case native(String)
    }
    @State private var hovered: HoveredRow?
    ```
  - Trong `nativeRow(_ entry:)`:
    - Giữ `.padding(.horizontal, Theme.Space.sm)` và `.padding(.vertical, Theme.Space.sm)`.
    - Gắn `.background(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous).fill(hovered == .native(entry.id) ? Theme.Colors.surfaceElevated : .clear))`.
    - Đổi `.contentShape(Rectangle())` thành `.contentShape(shape)` (với `shape = RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)`) khớp record `row`.
    - Gắn `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil), value: hovered == .native(entry.id))`.
    - Gắn `.onHover { hovered = $0 ? .native(entry.id) : (hovered == .native(entry.id) ? nil : hovered) }`.
- **Kiểm tra contrast:** Trên nền `Theme.Colors.surfaceElevated` (`#F0F0F2` Light / `#2A2A2E` Dark), chữ `Theme.Colors.ink`, `Theme.Colors.mute` và toàn bộ chip `OriginLabel` đều đã được [ContrastTests.swift:74-96,175-196](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L74-L96) ghim đạt >= 4.5:1.

### Token & Component
- **Màu nền:** `Theme.Colors.surfaceElevated` khi hover, `.clear` khi không hover.
- **Bo góc:** `Theme.Radius.sm` (6pt), `.continuous`.
- **Timing:** `Theme.Motion.micro` (spring 0.18s, damping 0.80) khi bình thường; `reduced: nil` (đổi tức thì, không fade trễ) khi Reduce Motion bật — đồng nhất 100% với record `row`.

### Tiêu chí nghiệm thu (AC)
1. `RecentConversions` dùng chung state `hovered` cho cả `row(_:)` và `nativeRow(_:)`.
2. `nativeRow(_:)` có `.background` dùng `Theme.Colors.surfaceElevated` trong `RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)`, `.onHover`, và `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil), value: ...)`.

---

## Nhóm 6: Settings Search + `OriginFilterBar` chồng `HStack`

### Hiện trạng
- [SettingsView.swift:618-628](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L618-L628) đặt `TextField`, `Toggle("Cần chú ý")`, và `OriginFilterBar` (5 chip) vào chung **một** `HStack(spacing: Theme.Space.sm)`.
- Ở cửa sổ Settings `minWidth: 720` (trừ sidebar `190pt` và padding `Theme.Space.xl * 2 = 48pt`, bề rộng card còn `~482pt`, inner `~450pt`) hay kể cả `maxWidth: 640`, ba khối cùng nằm ngang khiến `OriginFilterBar` bị `ViewThatFits` ép rơi xuống menu `OriginFilterPicker` hoặc bóp hẹp ô tìm kiếm.
- Trong khi đó, `RecentConversions.searchRow` ([UserModeView.swift:1121-1132](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1121-L1132)) đã chuẩn hoá thành `VStack` 2 hàng rất sạch. Đồng thời `Toggle` ở `SettingsView` cũng thiếu `.fixedSize()` (khác `UserModeView.swift:1309`).

### Hành vi mong muốn
- Tách cụm tìm kiếm & lọc trong `SettingsView.extensionsCard` ([SettingsView.swift:618-628](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L618-L628)) thành `VStack` 2 hàng theo đúng pattern của `RecentConversions.searchRow`:
  ```swift
  VStack(alignment: .leading, spacing: Theme.Space.sm) {
      TextField(t("search.extensions.placeholder"), text: $query)
          .textFieldStyle(.glassSearch)
          .accessibilityLabel(t("search.extensions.placeholder"))
      HStack(spacing: Theme.Space.sm) {
          OriginFilterBar(selection: $originFilter, counts: originCounts)
          Spacer(minLength: 0)
          Toggle(t("search.extensions.problems"), isOn: $onlyProblems)
              .toggleStyle(.button)
              .controlSize(.small)
              .fixedSize()
      }
  }
  .padding(.horizontal, Theme.Space.lg)
  .padding(.vertical, Theme.Space.sm)
  ```
- Hàng 1: ô tìm kiếm `.glassSearch` dùng trọn bề ngang inner card (`~450pt` ở `720pt` minWidth, `~608pt` ở maxWidth `640pt`).
- Hàng 2: `OriginFilterBar` nằm bên trái, `Spacer(minLength: 0)` ở giữa, nút `Toggle` "Cần chú ý" có `.fixedSize()` bên phải — khi đủ rộng 5 chip hiện đầy đủ thành hàng ngang, nếu ngôn ngữ dài vượt khung ở 720pt thì `OriginFilterBar` tự fallback mượt về `OriginFilterPicker` mà không bao giờ ép ô tìm kiếm hay cắt chữ `Toggle`.

### Token & Component
- **Layout:** `VStack(alignment: .leading, spacing: Theme.Space.sm)` + `HStack(spacing: Theme.Space.sm)`.
- **Padding:** `.padding(.horizontal, Theme.Space.lg)` (16pt, khớp `SettingsRow` và `extensionRow`), `.padding(.vertical, Theme.Space.sm)` (8pt).
- **Controls:** `TextFieldStyle.glassSearch` ([Theme.swift:453-484](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L453-L484)), `OriginFilterBar` ([OriginLabel.swift:134-170](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L134-L170)).

### Tiêu chí nghiệm thu (AC)
1. [SettingsView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift) `extensionsCard` bố trí `TextField` trên hàng riêng của `VStack`, và `OriginFilterBar` + `Spacer(minLength: 0)` + `Toggle(...).fixedSize()` ở hàng thứ hai bên dưới, dùng `Theme.Space.sm` và `Theme.Space.lg`.
2. Không có `TextField` và `OriginFilterBar` nằm chung một `HStack`.

---

## Nhóm 7 (P1): Surface UI khi `trash` thất bại (app còn kẹt trên đĩa)

### Hiện trạng & Bối cảnh Wave 9
- Tại [ConversionHistory.swift:566-583](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L566-L583) (`removeImmediately`), record, icon và bản lưu nguồn đã bị xoá trước khi gọi `ExtensionUpdater.trash(URL(fileURLWithPath: appPath))`.
- Nếu `trash` ném lỗi:
  1. Trường hợp app **đã bị xoá tay ngoài Finder trước đó** (`!FileManager.default.fileExists(atPath: appPath)`): đây là kết quả kỳ vọng — hiện tại `rememberUntrashedApp` vẫn được gọi nhầm trước khi bị prune ở lần đọc sau, và **không** được hiện lỗi cho user.
  2. Trường hợp `.app` **vẫn còn trên đĩa** (`FileManager.default.fileExists(atPath: appPath) == true`, ví dụ file đang bị khoá, thiếu quyền, hoặc volume không có Trash): wave 9 ghi marker `history.untrashedApps` để `ExtensionRecovery` không adopt lại app đó vào danh sách, và `scanNative` cũng bỏ qua vì bundle id mang prefix `com.vibeduck.`/`com.viaduct.`. Hệ quả: **extension biến mất hoàn toàn khỏi UI Agent Duck, không có bất kỳ cảnh báo nào, trong khi `.app` vẫn nằm trong `~/Applications` và Safari vẫn tải chạy bình thường.**

### Hành vi mong muốn (Thiết kế tổng thể)

#### 1. Trạng thái dữ liệu & Điều kiện kích hoạt (`ConversionHistory`)
- Chỉ ghi nhận trạng thái `untrashedApp` khi `ExtensionUpdater.trash` ném lỗi **VÀ** `FileManager.default.fileExists(atPath: appPath)` vẫn là `true`.
- Nâng cấu trúc lưu trữ của `history.untrashedApps` (giữ tương thích ngược nếu `UserDefaults` đang lưu `[String]` từ wave 9 — fallback tên app bằng `URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent`) sang danh sách có thể xuất bản ra UI:
  ```swift
  struct UntrashedApp: Codable, Identifiable, Equatable {
      var id: String { path } // path đã standardized
      let name: String
      let path: String
      var dismissed: Bool = false
  }
  ```
- Xuất bản `@Published private(set) var untrashedApps: [UntrashedApp] = []` (cập nhật và prune ngay trong `init`, `removeImmediately`, `forgetUntrashedApp`, `retryTrash`, `dismissUntrashedAlert`, và `pruneUntrashedApps()`).
- **Tách biệt hai vai trò của `untrashedApps`:**
  - `isUntrashedApp(_ path:)` (chống `ExtensionRecovery` adopt lại) kiểm tra **mọi** entry còn tồn tại trên đĩa (kể cả `dismissed == true`), giữ đúng chủ đích wave 9 *"gỡ là gỡ"*.
  - `visibleUntrashedApps` (những mục hiện trên banner UI) là `untrashedApps.filter { !$0.dismissed }`. Nếu user gỡ lại đúng path đó ở một lần convert mới sau này mà lại fail trash, `dismissed` reset về `false` để cảnh báo hiện lại.

#### 2. Ở đâu hiện? (Không dùng row bán trong suốt)
- **Không** dựng pseudo-row bán trong suốt trong danh sách extension: record và icon đã bị xoá theo yêu cầu gỡ của người dùng; trộn row nửa-tồn-tại vào danh sách sẽ gây hiểu nhầm với `Removed outside app` và mâu thuẫn với hành vi "đã gỡ khỏi danh sách".
- **Hiện bằng Banner cảnh báo (`NoticeBanner`) ở cả hai nơi người dùng có thể kích hoạt gỡ cài:**
  1. **Cửa sổ Settings → Extensions ([SettingsView.swift:510-522](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L510-L522)):** đặt `TrashFailureBanner` ngay trong `extensionsPage` (dưới `HealthBanner` nếu có, phía trên `storeCard`), dùng `.transition(bannerTransition)` và `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: visibleUntrashedApps.map(\.id))`. Vì đặt ngoài `extensionsCard`, banner **vẫn hiện ngay cả khi user vừa gỡ extension cuối cùng** (`history.records.isEmpty`).
  2. **Cửa sổ chính (`RecentConversions` trong [UserModeView.swift:1004-1009](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1004-L1009)):** đặt cùng component `TrashFailureBanner` ngay dưới `header` và **phía trên** nhánh `if history.records.isEmpty && vm.nativeExtensions.isEmpty` (với `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: visibleUntrashedApps.map(\.id))`). Đặt trên `if` là bắt buộc, vì nếu user gỡ extension cuối cùng từ cửa sổ chính, cột phải chuyển sang `firstRunChecklist` — nếu đặt trong `else` banner sẽ không bao giờ hiện!
  3. **System Notification (`HealthNotifications`):** khi `removeImmediately` ghi nhận mới một app kẹt sau trash fail (thời điểm hết 15 giây undo, lúc user có thể đã chuyển sang Safari/app khác), đăng một notification `HealthNotifications.trashFailedID = "trash-failed"` (bổ sung `case trashFailedID: return .extensions` vào `HealthNotifications.page(for:)` ở [ExtensionHealthMonitor.swift:526-531](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L526-L531)), click vào mở thẳng `Settings -> Extensions`. (Bỏ qua nếu `TestHost.isRunning`, theo quy ước app).

#### 3. Bố cục & Component của `TrashFailureBanner`
Tái sử dụng trực tiếp **`NoticeBanner`** ([HealthBanner.swift:5-61](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L5-L61)) — đã có sẵn `ViewThatFits(in: .horizontal)` tự gập các nút hành động xuống dưới text khi bề rộng hẹp (`RecentConversions` rộng `360pt`, inner `304pt`, tự động dùng layout dọc sạch sẽ; `SettingsView` rộng `~592pt`, tự động dùng layout ngang).

- **Symbol & Tint:** `symbol: "exclamationmark.triangle.fill"`, `tint: Theme.Colors.accentYellowText` (đồng bộ với `HealthBanner` và `CertificateBanner.expiring`), icon có `.accessibilityHidden(true)` trên `NoticeBanner` (hoặc giữ title đã nói rõ trạng thái).
- **Title:** dùng key `settings.extensions.trash_failed.title_one` (khi 1 app, truyền `items[0].name`) hoặc `settings.extensions.trash_failed.title_many` (khi >= 2 app, truyền `items.count`). Font `Theme.Font.headingSM()`, màu `Theme.Colors.ink` (do `NoticeBanner` cấp sẵn).
- **Detail:**
  - Dòng giải thích: `CopyText("settings.extensions.trash_failed.detail")` với `Theme.Font.caption()`, màu **`Theme.Colors.body`** (KHÔNG dùng `Theme.Colors.mute`, xem mục Contrast bên dưới), `.fixedSize(horizontal: false, vertical: true)`.
  - Danh sách app kẹt (`ForEach(items)`):
    - Khi có 1 app: hiển thị đường dẫn app (ví dụ `Text(verbatim: items[0].path)` với `Theme.Font.mono()`, **`Theme.Colors.body`**, `.lineLimit(1).truncationMode(.middle)`, `.textSelection(.enabled)`).
    - Khi có >= 2 app: mỗi dòng `HStack(spacing: Theme.Space.sm)` gồm tên (`Theme.Font.captionStrong()`, `Theme.Colors.ink`) + path rút gọn (`Theme.Font.mono()`, `Theme.Colors.body`, `.lineLimit(1).truncationMode(.middle)`) + nút nhỏ `"Hiện trong Finder"` (`settings.extensions.row.reveal`, `.buttonStyle(.raycastGhost)` hoặc `.controlSize(.small)`).
- **Actions (dùng `actions:` slot của `NoticeBanner`):**
  1. **Thử xoá lại** (hành động chính — `.buttonStyle(.raycastPrimary)`): `CopyText("settings.extensions.trash_failed.retry")` → gọi `history.retryTrash()` (thử gọi lại `ExtensionUpdater.trash` cho tất cả `visibleUntrashedApps`). Nếu app nào xoá được → xoá khỏi `untrashedApps`; nếu vẫn còn app lỗi → giữ banner, tăng `symbolPhase += 3` (khi `!reduceMotion`, 3 nhịp pulse 1.5s giống `HealthBanner`), và gọi `Announcer.say(...)` đọc lại tiêu đề lỗi để người dùng VoiceOver biết lần thử lại vẫn chưa xoá được.
  2. **Hiện trong Finder** (khi chỉ có 1 app — `.buttonStyle(.raycastTertiary)`): dùng key sẵn có `settings.extensions.row.reveal` → gọi `NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])`. *(Khi >= 2 app, nút Reveal nằm trên từng dòng trong `detail` để trỏ đúng từng file).*
  3. **Bỏ qua** (`.buttonStyle(.raycastGhost)`): `CopyText("settings.extensions.trash_failed.dismiss")` → gọi `history.dismissUntrashedAlerts()` (đánh dấu `dismissed = true` để đóng banner UI, vẫn giữ path trong `untrashedApps` chống adopt lại cho tới khi app rời đĩa).

#### 4. Trạng thái này tự hết khi nào?
Trạng thái (và marker `untrashedApps` lẫn banner UI) **tự động biến mất** ngay khi file `.app` rời khỏi đĩa (`!FileManager.default.fileExists(atPath: path)`), qua 4 điểm tự làm mới:
1. Người dùng bấm **"Thử xoá lại"** trên banner và `ExtensionUpdater.trash` thành công.
2. Người dùng xoá tay `.app` trong Finder rồi chuyển về app: `ExtensionHealthMonitor.scanOnActivation` ([ExtensionHealthMonitor.swift:163-170](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L163-L170)) hoặc `InstallFolderWatcher` ([ExtensionHealthMonitor.swift:173-195](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L173-L195)) chạy `scan()` → gọi `history.pruneUntrashedApps()`. **Quan trọng:** `ExtensionHealthMonitor.watchFolders` phải theo dõi thêm thư mục cha của `history.untrashedApps` (ngay cả khi `history.records` đã rỗng) và lắng nghe `history.$untrashedApps`!
3. Người dùng bấm nút **Làm mới** (`vm.refreshExtensions()`) ở header danh sách trong Main hoặc Settings.
4. Người dùng convert/cài đặt lại một extension mới tại đúng path đó (`ConversionHistory.add` gọi `forgetUntrashedApp`).

### Token, Contrast & Copy
- **Tokens:** `NoticeBanner` (`Theme.Radius.lg`, `Theme.Space.md`, `tint.opacity(0.12)` fill, `tint.opacity(0.35)` border), `Theme.Colors.accentYellowText`, `Theme.Colors.ink`, `Theme.Colors.body`, `Theme.Font.headingSM()`, `Theme.Font.caption()`, `Theme.Font.captionStrong()`, `Theme.Font.mono()`, `.raycastPrimary`, `.raycastTertiary`, `.raycastGhost`, `Theme.Motion.gentle` / `bannerTransition`.
- **Kiểm tra WCAG AA (đã tính trực tiếp trên `LightHex` / `DarkHex` ở `Theme.swift:80-125`):**
  - `NoticeBanner` vẽ `accentYellowText@0.12` trên `canvas` (Settings) hoặc trên `surfaceCard` (fallback glass ở `RecentConversions`):
    - `Theme.Colors.ink` trên `accentYellowText@0.12` phủ `canvas`: **13.14:1 (Light) / 12.22:1 (Dark)**; phủ `surfaceCard`: **12.07:1 (Light) / 8.83:1 (Dark)** — PASS (>= 4.5:1).
    - `Theme.Colors.body` trên `accentYellowText@0.12` phủ `canvas`: **8.86:1 (Light) / 9.00:1 (Dark)**; phủ `surfaceCard`: **8.14:1 (Light) / 6.51:1 (Dark)** — PASS (>= 4.5:1).
    - `Theme.Colors.mute` trên `accentYellowText@0.12` phủ `surfaceCard` rớt còn **4.22:1 (Light) / 3.70:1 (Dark)** (< 4.5:1) — **ĐÓ LÀ LÝ DO BẮT BUỘC DÙNG `Theme.Colors.body` CHO MỌI DÒNG DETAIL VÀ PATH TRONG BANNER**, và ghim cặp này vào [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift).
    - Icon `Theme.Colors.accentYellowText` trên nền trên: **4.48:1 / 8.43:1** (`canvas`), **4.11:1 / 6.09:1** (`surfaceCard`) — PASS (>= 3.0:1 WCAG 1.4.11).
- **Copy keys:**
  - Dùng lại: `settings.extensions.row.reveal` (`"Reveal in Finder"` / `"Hiện trong Finder"`).
  - Thêm mới vào [copy-settings.json](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json):

```json
  "settings.extensions.trash_failed.title_one": {
    "standard": {
      "en": "Couldn't move %@ to the Trash",
      "vi": "Không chuyển được %@ vào Thùng rác"
    },
    "agent": {
      "en": "Couldn't clear %@ off the base",
      "vi": "Chưa dọn được %@ khỏi căn cứ"
    }
  },
  "settings.extensions.trash_failed.title_many": {
    "standard": {
      "en": "Couldn't move %d extensions to the Trash",
      "vi": "Không chuyển được %d extension vào Thùng rác"
    },
    "agent": {
      "en": "Couldn't clear %d crates off the base",
      "vi": "Chưa dọn được %d thùng hàng khỏi căn cứ"
    }
  },
  "settings.extensions.trash_failed.detail": {
    "standard": {
      "en": "Agent Duck removed it from the list, but the app is still on disk and Safari can still load it. Quit Safari or delete it in Finder.",
      "vi": "Agent Duck đã gỡ khỏi danh sách, nhưng app vẫn còn trên ổ đĩa và Safari vẫn tải được. Hãy thoát Safari hoặc xoá thủ công trong Finder."
    },
    "agent": {
      "en": "Scrubbed from the roster, yet the crate is still on disk and Safari can still load it. Quit Safari or clear it out in Finder.",
      "vi": "Đã xoá khỏi danh sách nhưng thùng hàng vẫn còn trên ổ đĩa và Safari vẫn tải được. Hãy thoát Safari hoặc dọn thủ công trong Finder."
    }
  },
  "settings.extensions.trash_failed.retry": {
    "standard": {
      "en": "Try Again",
      "vi": "Thử xoá lại"
    },
    "agent": {
      "en": "Retry Sweep",
      "vi": "Thử dọn lại"
    }
  },
  "settings.extensions.trash_failed.dismiss": {
    "standard": {
      "en": "Dismiss",
      "vi": "Bỏ qua"
    },
    "agent": {
      "en": "Dismiss",
      "vi": "Bỏ qua"
    }
  }
```

### Tiêu chí nghiệm thu (AC)
1. **Không báo giả khi file đã mất trước đó:** khi `ExtensionUpdater.trash` ném lỗi nhưng file đã không còn trên đĩa (`!FileManager.default.fileExists(atPath: appPath)`), `history.untrashedApps` rỗng, không phát notification, không hiện banner.
2. **Ghi nhận & hiển thị khi file còn kẹt trên đĩa:** khi `ExtensionUpdater.trash` ném lỗi và file vẫn còn trên đĩa (test bằng `FakeTrash.failure`), `history.untrashedApps` chứa đúng entry có `name`, `path`, `dismissed == false`; `TrashFailureBanner` được gắn ở cả `SettingsView.extensionsPage` lẫn `RecentConversions` (phía trên nhánh `firstRunChecklist`), và `HealthNotifications.page(for: HealthNotifications.trashFailedID) == .extensions`.
3. **Hành động hoạt động đủ 3 đường:**
   - `retryTrash()` khi xoá được thì gỡ entry khỏi `untrashedApps` (cả danh sách UI lẫn danh sách chặn adopt); khi vẫn lỗi thì giữ nguyên entry.
   - Nút Reveal gọi `NSWorkspace.shared.activateFileViewerSelecting` đúng path.
   - `dismissUntrashedAlerts()` ẩn entry khỏi `visibleUntrashedApps` nhưng `isUntrashedApp(path)` (chống `ExtensionRecovery.run` adopt lại) vẫn trả `true` chừng nào file còn trên đĩa.
4. **Tự dọn khi file rời đĩa:** khi file bị xoá ngoài đĩa, gọi `pruneUntrashedApps()` (và qua `ExtensionHealthMonitor.scan()` / `refreshExtensions()`, kể cả khi `history.records` đang rỗng nhờ `watchFolders` bao gồm `untrashedApps`) làm `untrashedApps` rỗng hoàn toàn.
5. **Contrast & Localization:** [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift) ghim thêm cặp chữ `NoticeBanner` (`ink`, `body`, icon `accentYellowText`) trên `accentYellowText@0.12` phủ cả `canvas` lẫn `surfaceCard`; `python3 -I scripts/gen-copy.py --check` và full test suite xanh.

---

Status: DONE
Summary: Hoàn tất UI/UX brief cho đủ 7 nhóm của Wave 10 (VoiceOver `UndoRemovalWindow`, `HistoryIcon`, `Color.clear` status, transition `removed` + Reduce Motion, hover `nativeRow`, layout Search + `OriginFilterBar` trong Settings, và surface P1 cho lỗi trash thất bại) dựa hoàn toàn trên token/component gốc của app và kiểm toán contrast WCAG AA.
Concerns/Blockers: Không có blocker; lưu ý Developer bắt buộc chạy `python3 -I scripts/gen-copy.py` sau khi thêm 6 copy key mới và dùng `Theme.Colors.body` (không dùng `mute`) cho text chi tiết trong `TrashFailureBanner` để giữ đạt WCAG AA trên nền fallback glass của `RecentConversions`.
