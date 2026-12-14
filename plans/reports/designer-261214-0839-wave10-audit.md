# Designer Audit — Wave 10 (Backlog C)

- **Ngày:** 2026-12-14, giờ Asia/Saigon 08:39
- **Work context:** `/Users/merlindumbledore/Projects/Vibeduck`, nhánh `main`, HEAD `211e757f` (diff `816d2112..211e757f`)
- **Baseline brief:** [designer-261214-0751-wave10-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-0751-wave10-brief.md)
- **Developer report:** [developer-261214-0830-wave10.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-0830-wave10.md)
- **Vai trò:** Designer (READ-ONLY với code — không sửa code, không chạy test, chỉ audit diff và xuất report)

---

## Bảng tổng hợp verdict

| # | Hạng mục | Verdict | Ghi chú chính |
|---|---|---|---|
| 1 | `UndoRemovalWindow` VoiceOver announce | **PASS** | Đúng chữ ghép câu, gọi `Announcer.say` tại `present`, `undo()` kiểm tra tên trả về thật, đủ 4 biến thể `undo.removal.undone`. |
| 2 | `HistoryIcon` monogram | **PASS** | `.accessibilityHidden(true)` đặt ở container ngoài cùng sau `.clipShape(shape)`, phủ cả `Image` và `Text(monogram)`. |
| 3 | `Color.clear` + bảng nhãn trạng thái | **PASS** | Đổi `.accessibilityLabel(status)` thành `.accessibilityHidden(true)`; bảng key giữ nguyên; thêm `OriginLabel.textKey(for:)` đưa origin vào `accessibilityValue` của `nativeRow`. |
| 4 | Transition pill / mark `removed` + Reduce Motion | **PASS** | Chuyển `.animation` lên `HStack` cha ở Settings, gộp `StatusMarkView` thành 1 nhánh trong `Group` có `.transition(.opacity)` ở Main, thêm `value: inspection?.health` ở Sheet, Reduce Motion chỉ `.opacity`. |
| 5 | Hover `RecentConversions.nativeRow` | **PASS** | Dùng chung `HoveredRow`, nền `Theme.Colors.surfaceElevated`, bo góc `Theme.Radius.sm`, `Theme.Motion.micro` với `reduced: nil`. |
| 6 | Settings search 2 hàng | **PASS** | `VStack(spacing: Theme.Space.sm)` đặt `TextField` hàng trên, `OriginFilterBar` + `Spacer(minLength: 0)` + `Toggle.fixedSize()` hàng dưới, padding `lg`/`sm`. |
| 7 | Surface P1 khi `trash` thất bại | **MINOR** | Dữ liệu `UntrashedApp`, 2 vị trí banner, notification, `watchFolders`, contrast `Theme.Colors.body` và 5 copy key đều đạt; nhưng `TrashFailureBanner.retryAndPulse()` thiếu `withAnimation` cho `pulse += 3` (không nhấp nháy) và dùng `apps.first?.name` snapshot cũ khi retry một phần thành công / có entry đã dismiss. |
| 8 | Clean-room với đối thủ | **PASS** | Quét toàn bộ diff `816d2112..211e757f` không có tham chiếu nào tới đối thủ; mọi token/component đều lấy từ hệ gốc của app. |

**Verdict tổng thể:** **SHIP WITH FIXES** (fix nhỏ PM tự làm được trong `TrashFailureBanner.swift` + 2 call site, kèm 1 fix 1 dòng khuyến nghị ở `NoticeBanner`).

---

## Chi tiết audit từng nhóm

### 1. Nhóm 1 — `UndoRemovalWindow` VoiceOver announce: **PASS**

- `announcement(for:mode:)` ([UndoRemovalWindow.swift:58-69](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L58-L69)) ghép đúng chuỗi từ brief: `Vibeduck.copy("undo.removal.title", mode: mode, args: [notice.name]) + ". " + Vibeduck.copy("undo.removal.hint", mode: mode)`, nối thêm `" " + Vibeduck.copy("undo.removal.superseded", mode: mode, args: [supersededName])` khi có `supersededName`.
- `present(_:)` ([UndoRemovalWindow.swift:76-86](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L76-L86)) gọi `Announcer.say(Self.announcement(for: notice, mode: ModeStore.shared.mode))` ngay sau `orderFrontRegardless()`, không gắn vào `onAppear` của panel tái sử dụng.
- `undo()` ([UndoRemovalWindow.swift:107-115](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L107-L115)) chỉ gọi `Announcer.say(Self.undoneAnnouncement(for: name, mode: ModeStore.shared.mode))` khi `history?.undoRemoval()` ([ConversionHistory.swift:489-503](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L489-L503)) trả về tên record thật (trả `nil` nếu đồng hồ 15 giây đã hết).
- Copy key `undo.removal.undone` ([copy-undo.json:32-41](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-undo.json#L32-L41)) khớp 100% cả 4 biến thể `standard`/`agent` × `en`/`vi` trong brief.

### 2. Nhóm 2 — `HistoryIcon` monogram: **PASS**

- [Components.swift:135-156](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L135-L156): `.accessibilityHidden(true)` đặt ở container `Group` ngoài cùng ngay sau `.clipShape(shape)`, phủ trọn cả nhánh `Image(nsImage:)` lẫn `Text(monogram)`.
- Giữ nguyên token gốc: `Theme.Radius.sm`, `Theme.Font.captionStrong()`, `Theme.Colors.body`, `.liquidGlass(radius: Theme.Radius.sm)`.

### 3. Nhóm 3 — `Color.clear` + bảng nhãn trạng thái: **PASS**

- [UserModeView.swift:1577-1579](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1577-L1579): nhánh `else` của `showsMark` thay `.accessibilityLabel(status)` bằng `Color.clear.frame(width: 16).accessibilityHidden(true)`.
- Bảng mapping nhãn qua `ExtensionHealthCopy.pillKey(_:)` ([HealthBanner.swift:75-86](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L75-L86)) và `"settings.extensions.status.removed"` được giữ nguyên và ghim test trong [AccessibilitySurfaceTests.swift:35-47](/Users/merlindumbledore/Projects/Vibeduck/Tests/AccessibilitySurfaceTests.swift#L35-L47).
- Thực hiện thêm đúng phần ghi chú mục 3 của brief: thêm `OriginLabel.textKey(for:)` ([OriginLabel.swift:44-51](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L44-L51)) để đưa origin vào đầu `.accessibilityValue` trên `nativeRow` ở cả [UserModeView.swift:1316](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1316) và [SettingsView.swift:889](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L889).

### 4. Nhóm 4 — Transition pill / mark `removed` & Reduce Motion: **PASS**

- `SettingsView.extensionTrailing` ([SettingsView.swift:1016-1053](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1016-L1053)): bỏ `.animation` khỏi nhánh con; gắn `pillTransition` (`reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92))`) lên cả `StatusPill(kind: .removed)` (`:1033`) và `ExtensionHealthPill` (`:1041`); đưa 4 `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: ...)` lên `HStack` cha (`:1048-1052`).
- `RecentConversions.row` ([UserModeView.swift:1535-1589](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1535-L1589)): gộp hai nhánh mark qua `showsMark` trong cùng một `Group` dùng chung `StatusMarkView`, gắn `.transition(.opacity)` và hai `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: ...)` cho `isRemoved` và `state`. Bên trong `StatusMarkView` ([UserModeView.swift:1665-1671](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1665-L1671)), `.contentTransition` dùng `.opacity` khi `reduceMotion` bật.
- `ExtensionDetailSheet.header` ([ExtensionDetailSheet.swift:287-288](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L287-L288)): bổ sung `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: inspection?.health)`.

### 5. Nhóm 5 — Hover `RecentConversions.nativeRow`: **PASS**

- [UserModeView.swift:987,1007-1010](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L987): thay `hovered: UUID?` bằng `HoveredRow: Hashable` (`.record(UUID)` và `.native(String)`).
- `nativeRow` ([UserModeView.swift:1265-1318](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1265-L1318)) dùng đúng `RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)`, padding `Theme.Space.sm`, nền `Theme.Colors.surfaceElevated` khi hover, `.contentShape(shape)`, `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil), value: hovered == .native(entry.id))`, và `.onHover` — đồng nhất 100% với `row(_:)` ([UserModeView.swift:1590-1602](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1590-L1602)).

### 6. Nhóm 6 — Settings Search 2 hàng: **PASS**

- [SettingsView.swift:631-645](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L631-L645): cụm search dùng `VStack(alignment: .leading, spacing: Theme.Space.sm)` với `.padding(.horizontal, Theme.Space.lg)` và `.padding(.vertical, Theme.Space.sm)`; hàng 1 là `TextField` `.glassSearch`, hàng 2 là `HStack(spacing: Theme.Space.sm)` gồm `OriginFilterBar`, `Spacer(minLength: 0)`, và `Toggle(...).toggleStyle(.button).controlSize(.small).fixedSize()`.

### 7. Nhóm 7 (P1) — Surface UI khi `trash` thất bại: **MINOR**

**Các phần đạt yêu cầu thiết kế:**
- **Mô hình trạng thái (`ConversionHistory.swift`):** `UntrashedApp` (`:80-89`) có `id = path`, `name`, `path`, `dismissed`; tương thích ngược đọc dữ liệu `[String]` wave 9 (`loadUntrashedApps` `:633-643`). `removeImmediately` (`:681-686`) chỉ ghi nhận và gọi `HealthNotifications.notifyTrashFailed(name:)` khi file vẫn còn trên đĩa; nếu file đã mất thì `forgetUntrashedApp`. `isUntrashedApp(_:)` (`:585-588`) chặn `adopt` (`:255`) kể cả khi `dismissed == true`; `visibleUntrashedApps` (`:552-554`) lọc cho UI; `rememberUntrashedApp` (`:565-567`) mở lại banner nếu cùng path fail lại sau khi dismiss.
- **Vị trí gắn banner:**
  - Settings ([SettingsView.swift:519-524](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L519-L524)): nằm trong `extensionsPage` **ngoài** `extensionsCard` (dưới `HealthBanner`, trên `storeCard`), có `.transition(bannerTransition)` và `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: history.visibleUntrashedApps.map(\.id))` (`:530-531`).
  - Cửa sổ chính ([UserModeView.swift:1018-1023](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1018-L1023)): nằm dưới `header` và **phía trên** nhánh `if history.records.isEmpty && vm.nativeExtensions.isEmpty { firstRunChecklist }`, có `.transition(trashBannerTransition)` và `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: history.visibleUntrashedApps.map(\.id))` (`:1069-1070`).
- **Notification & Watcher:** `HealthNotifications.trashFailedID = "trash-failed"` ([ExtensionHealthMonitor.swift:529](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L529)), `notifyTrashFailed` skip khi `TestHost.isRunning` (`:551-558`), `page(for:)` trả `.extensions` (`:569`). `watchFolders` nhận thêm `untrashed` (`:191-215`) và lắng nghe `history.$untrashedApps` (`:165-171`), `scan()` gọi `history.pruneUntrashedApps()` (`:258`).
- **Copy & Contrast:** 5 key `settings.extensions.trash_failed.*` trong [copy-settings.json:1158-1208](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L1158-L1208) khớp đúng JSON brief. `TrashFailureBanner` dùng `Theme.Colors.body` cho detail (`:33`) và cả hai layout path (`:38, :54`), `Theme.Colors.ink` cho tên app (`:49`), không dùng `mute`. [ContrastTests.swift:344-362](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L344-L362) ghim đủ `ink`, `body` và icon `accentYellowText` trên `accentYellowText@0.12` phủ `canvas` và `surfaceCard`.

**Hai lỗi nhỏ phát hiện khi audit [TrashFailureBanner.swift:91-99](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L91-L99):**
1. **Nhịp pulse không chạy khi retry thất bại ([TrashFailureBanner.swift:94](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L94)):**
   `if !reduceMotion { pulse += 3 }` thiếu `withAnimation(.linear(duration: 1.5))` (khác với `HealthBanner.playPulse()` ở [HealthBanner.swift:238](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L238)). Vì `Pulse` là `Animatable` ([Motion.swift:20-34](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift#L20-L34)) và `NoticeBanner` không có `.animation(..., value: symbolPhase)`, tăng `pulse` ngoài `withAnimation` khiến SwiftUI nhảy thẳng `0 → 3` (tại đó `sin(6π) == 0`), **không có hiệu ứng nhịp pulse nào xảy ra**.
2. **Câu VoiceOver khi retry có thể đọc nhầm tên hoặc đọc nhầm app đã dismiss ([TrashFailureBanner.swift:92-98](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L92-L98) & [ConversionHistory.swift:604-621](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L604-L621)):**
   - Khi banner đang hiển thị 2 app `[A, B]`, nếu `retry()` xoá thành công `A` và để lại `B` (`remaining == 1`), `self.apps` trong `retryAndPulse()` vẫn là snapshot trước khi SwiftUI render lại, nên `apps.first?.name` đọc thành **`A` (app vừa xoá xong!)** thay vì `B`.
   - Ngoài ra, `ConversionHistory.retryTrash()` duyệt mọi phần tử của `untrashedApps` (kể cả app đã `dismissed == true`) và trả `kept.count`: nếu `A` đã dismiss trước đó và `B` vừa xoá thành công trên banner, banner biến mất khỏi màn hình (`visibleUntrashedApps` rỗng) nhưng `remaining` trả `1`, khiến `Announcer.say` vẫn đọc lỗi nhầm bằng tên `B`.

### 8. Clean-room: **PASS**

- Đã quét toàn bộ diff `816d2112..211e757f` (cả `Sources/`, `Tests/`, `Resources/`, `docs/`): không xuất hiện tên, identifier, đường dẫn hay mẫu UI nào của sản phẩm đối thủ.
- Mọi token màu (`surfaceElevated`, `accentYellowText`, `ink`, `body`), bo góc (`Radius.sm`, `Radius.lg`), motion (`micro`, `gentle`, `Pulse`) và component (`NoticeBanner`, `HistoryIcon`, `StatusPill`) đều đi từ hệ gốc của app.

---

## Ruling 2 điểm Developer tự quyết

### (a) Icon của `NoticeBanner` không thêm `.accessibilityHidden(true)`

- **Nhận định thiết kế:** Giải thích của Developer trong report ("banner tự announce nội dung nên icon không bị đọc thêm") là **chưa chính xác**: `NoticeBanner` ([HealthBanner.swift:45-60](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L45-L60)) không dùng `.accessibilityElement(children: .combine)` và không tự phát `Announcer.say` khi hiện. Khi người dùng điều hướng VoiceOver tới banner, `Image(systemName: symbol)` vẫn đứng thành một node ảnh riêng ngay trước `Text(verbatim: title)` (đọc thừa "Warning, image" / "Key, image") dù `title` ở cả 4 banner (`HealthBanner`, `CertificateBanner` ×3, `TrashFailureBanner`) đều đã diễn đạt đầy đủ trạng thái bằng chữ.
- **Ruling:**
  - Về tuân thủ chữ brief: brief có nêu phương án dự phòng *"hoặc giữ title đã nói rõ trạng thái"*, nên không tính là sai brief.
  - Về chất lượng VoiceOver & tính nhất quán: **nên đặt `.accessibilityHidden(true)` trực tiếp lên `Image(systemName: symbol)` trong `NoticeBanner` ([HealthBanner.swift:51](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L51))** — đồng nhất cho cả 4 banner dùng chung `NoticeBanner` thay vì chỉ ẩn riêng ở `TrashFailureBanner`. Đây là fix 1 dòng, PM có thể tự áp dụng trước khi ship.

### (b) `retryTrash()` trả `Int` thay vì `Void`

- **Ruling:** **CHẤP NHẬN** `@discardableResult func retryTrash() -> Int` (tốt hơn `Void`).
  - Trả về kết quả đồng bộ cho phép `TrashFailureBanner` biết ngay lần thử lại thất bại để phát hồi âm thị giác (`pulse`) + âm thanh (`Announcer.say`) cho VoiceOver mà không phải coupling thẳng vào `ConversionHistory` hay đọc state trễ sau render; đồng thời giúp test assertions gọn rõ.
  - Để khắc phục 2 lỗi đọc nhầm tên/trạng thái dismiss nêu ở Nhóm 7 mà **không** phá chữ ký `retryTrash() -> Int` đã có unit test ghim, đề xuất PM giữ nguyên `ConversionHistory.retryTrash() -> Int` và đổi closure trên `TrashFailureBanner` thành `let retry: () -> [UntrashedApp]` (ở 2 call site truyền `{ history.retryTrash(); return history.visibleUntrashedApps }`).

---

## Danh sách fix nhỏ đề xuất cho PM tự xử lý trước khi ship

1. **Bắt buộc (`TrashFailureBanner` — 2 chỗ trong cùng hàm `retryAndPulse()`):**
   - Bọc `pulse += 3` trong `withAnimation(.linear(duration: 1.5)) { pulse += 3 }` tại [TrashFailureBanner.swift:94](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L94) để nhịp pulse thật sự chạy (khớp `HealthBanner.playPulse()`).
   - Đổi `let retry: () -> [UntrashedApp]` trong [TrashFailureBanner.swift:16](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L16) (và `{ history.retryTrash(); return history.visibleUntrashedApps }` tại [SettingsView.swift:521](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L521) và [UserModeView.swift:1020](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1020)); dùng `remaining = retry()`, `guard !remaining.isEmpty`, `remaining.count`, và `remaining[0].name` trong `Announcer.say(...)` để không đọc nhầm tên app vừa xoá thành công hoặc app đã dismiss.
2. **Khuyến nghị (1 dòng ở `NoticeBanner` theo Ruling a):**
   - Thêm `.accessibilityHidden(true)` sau `.modifier(Pulse(phase: symbolPhase, amount: 0.14))` trên `Image(systemName: symbol)` tại [HealthBanner.swift:51](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L51).

---

Status: DONE_WITH_CONCERNS
Summary: Nhóm 1–6 và clean-room đạt PASS hoàn toàn theo brief và token gốc; Nhóm 7 đạt phần dữ liệu/vị trí/contrast/copy nhưng có lỗi MINOR trong `TrashFailureBanner.retryAndPulse()` (thiếu `withAnimation` cho `pulse += 3` và đọc `apps.first?.name` từ snapshot cũ), đề xuất SHIP WITH FIXES với 2 fix nhỏ PM tự xử lý được cùng ruling cho 2 điểm mở.
Concerns/Blockers: Cần PM áp dụng 2 fix nhỏ trong `TrashFailureBanner.swift` (+ 2 call site) và cân nhắc thêm `.accessibilityHidden(true)` vào icon dùng chung của `NoticeBanner` trước khi ship.
