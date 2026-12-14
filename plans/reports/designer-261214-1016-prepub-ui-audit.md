# Designer UI Audit trước Publish (`v3.0.13-beta..HEAD`)

- **Ngày:** 2026-12-14, giờ Asia/Saigon 10:16
- **Work context:** `/Users/merlindumbledore/Projects/Vibeduck`, nhánh `main`, HEAD `b176820c` (diff `v3.0.13-beta..b176820c`)
- **Baseline tham chiếu:** [Theme.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift), [Tokens.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift), [Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift), [Motion.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift), [animation.md](/Users/merlindumbledore/Projects/Vibeduck/docs/features/animation.md), [designer-261214-0751-wave10-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-0751-wave10-brief.md), [designer-261214-0839-wave10-audit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-0839-wave10-audit.md), [developer-261214-1009-prepub-deep-review.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-1009-prepub-deep-review.md)
- **Vai trò:** Designer (READ-ONLY tuyệt đối với code — không sửa code, không commit, không push; chỉ xuất report)
- **Giới hạn kiểm chứng screenshot:** Phiên audit này không khởi chạy GUI hay chụp screenshot runtime. Phần "screenshot regression" được đối chiếu trực tiếp từ code SwiftUI/AppKit, thông số kích thước khung hình, token khoảng cách/màu/typography và tính toán sRGB WCAG trên từng tầng nền (`LightHex`/`DarkHex`).

---

## Tóm tắt verdict từng vùng

| # | Vùng kiểm tra | Verdict | Ghi chú chính |
|---|---|---|---|
| 1 | Welcome window tour 4 trang + căn mark giữa trang (`73293d87`, `be65fa8c`, `4c62f123`) | **PASS** | `stage` căn giữa cụm `mark + page`, footer cố định, transition & tilt tôn trọng `reduceMotion`. |
| 2 | First-run checklist trên panel rỗng (`55f341b1`) | **PASS** | Token/spacing/scroll/VoiceOver chuẩn; action đặt dưới mô tả không bóp cột `360pt`. |
| 3 | Removal surface & phát hiện xoá tay (`c1ff40d5`, `0992c932`, `d66fdf5e`, `6acc408d`) | **PASS** | `UndoRemovalWindow` announce đúng thời điểm; `ExtensionDetailSheet` đổi nút hợp ngữ cảnh khi removed. |
| 4 | History/Settings: hover, pill/mark, VoiceOver, search 2 hàng, filter rỗng (`f786fd45`, `191e8b46`) | **PASS** | `HoveredRow` đồng nhất, `Color.clear` & `HistoryIcon` ẩn VoiceOver, transition hoisted lên cha, search 2 hàng. |
| 5 | Contrast: 5 cặp AA trên nền opaque (`22461c32`) & `ContrastTests` | **PASS** | Đủ 5 cặp + `NoticeBanner` (`62a9b8b1`) được ghim toán học & source-guard; có 2 ghi chú pre-existing ngoài diff. |
| 6 | Trash-fail surface: `TrashFailureBanner`, pulse retry, `UntrashedApp` (`4d7b6225`, `349edd15`) | **PASS** | Đã vá 2 lỗi Wave 10 (`withAnimation` pulse + trả `[UntrashedApp]` thật), icon `NoticeBanner` đã ẩn VoiceOver. |
| 7 | Ba fix deep-review (`b57091cb`, `22d87088`, `69bf4e5f`) + ruling UX mở | **PASS** | Fix P1/P2 sạch; **Ruling UX `69bf4e5f`:** im lặng chấp nhận được cho `3.0.15`, đề xuất auto-close + câu báo cho đợt sau. |
| 8 | Cập nhật log sheet qua `TerminalLogPanel` & `UpdaterUserDriver` | **PASS** | `TerminalLogPanel` giữ nền `canvas` + `minWidth: 420`; `UpdaterUserDriver` tắt header lặp và kẹp width theo cửa sổ cha. |
| 9 | UI phụ trong diff (`SetupView`, `MainCards`, `TransformationOverlay`) | **PASS** | `TagPill`/`StepBadge`/certificate guidance/`scrim` tuân thủ token màu, contrast và `Theme.Motion`. |
| 10 | Clean-room với đối thủ | **PASS** | Diff `v3.0.13-beta..HEAD` chỉ xoá 2 dòng nhắc tên cũ, 0 dòng thêm; mọi thiết kế đi từ token gốc. |

**Verdict tổng thể:** **SHIP** (không có lỗi `MINOR`/`FAIL` chặn phát hành; các ghi chú nhỏ bên dưới là mục polish/UX cho backlog sau `3.0.15`).

---

## Chi tiết audit theo tiêu chí (Token · Layout · Contrast · Motion · Regression)

### 1. Welcome window tour 4 trang + căn mark giữa trang (`73293d87`, `be65fa8c`, `4c62f123`) — **PASS**

- **Token:** [IntroView.swift:46-54](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L46-L54) và [IntroTourPages.swift:23-98](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroTourPages.swift#L23-L98) dùng trọn vẹn `Theme.Colors.canvas`, `Theme.Colors.surface`, `Theme.Colors.ink`, `Theme.Colors.body`, `Theme.Colors.mute`, `Theme.Colors.primary`, `Theme.Colors.primaryText`, `Theme.Colors.hairline`; typography `Theme.Font.displayLG()`, `headingLG()`, `body()`, `captionStrong()` cùng `.heading()` / `.tracked()`; spacing `Theme.Space.xxs/xs/sm/md/lg/xl` và bán kính `Theme.Radius.lg`. Không có mã màu hay spacing hardcode.
- **Layout:**
  - `IntroWindow.contentSize` (`560×620`, [IntroView.swift:449](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L449)) trừ padding `Theme.Space.xl` (`24pt × 2`) cho bề rộng nội dung `512pt`, khớp với `.frame(maxWidth: 512)` của `IntroStepPage` ([IntroTourPages.swift:91](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroTourPages.swift#L91)) và `.frame(maxWidth: .infinity)` của `IntroHeroPage` (`:50`).
  - `stage` ([IntroView.swift:86-102](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L86-L102)) bọc cụm `VStack(spacing: Theme.Space.lg) { mark; page }` giữa hai `Spacer(minLength: 0)` trong `ScrollView` có `.frame(minHeight: geo.size.height)`: mark căn giữa theo cả chiều ngang lẫn chiều dọc cùng trang đang đọc, không dính mép trên hay bị trượt ngang theo trang, và tự cuộn nếu cỡ chữ hệ thống tăng lớn.
  - `footer` (`:133-144`) giữ `backButton` (ẩn bằng `.opacity(0)` + `.disabled` + `.accessibilityHidden` ở trang 0, `:153-155`) nên `pageDots` luôn đứng đúng tâm ngang trong `ZStack`.
- **Contrast:**
  - `pageDots` chưa chọn đổi sang `Theme.Colors.mute.opacity(0.80)` ([IntroView.swift:201](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L201)), vượt ngưỡng 3:1 (WCAG 1.4.11) trên `canvas`, đã ghim trong [ContrastTests.swift:305-313](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L305-L313).
  - `IntroStepPage.pill` ([IntroTourPages.swift:101-109](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroTourPages.swift#L101-L109)) dùng `Theme.Colors.primaryText` trên `Theme.Colors.primary.opacity(0.14)` phủ `Theme.Colors.surface`: đạt **7.10:1 (Light)** / **6.36:1 (Dark)** (≥ 4.5:1).
- **Motion & Reduce Motion:**
  - `mark` scale (`1 → 0.58`), `markTilt` (`-3°`/`+3°`/`0°` — về `0` khi `reduceMotion`), `Pulse`, `Drift` (`guard !reduceMotion` ở `:241`), `Staggered`, `StampIn`, và `pageTransition` ([IntroView.swift:123-129](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L123-L129)) đều dùng `Theme.Motion.*` (`gentle`, `bouncy`, `snappy`, `micro`, `fade`) và thu gọn về cross-fade / tĩnh khi bật Reduce Motion.

---

### 2. First-run checklist trên panel rỗng (`55f341b1`) — **PASS**

- **Token:** [UserModeView.swift:1391-1528](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1391-L1528) dùng `Theme.Colors.surfaceElevated`, `Theme.Colors.hairline`, `Theme.Colors.ink`, `Theme.Colors.mute`, `Theme.Colors.primary`, `Theme.Colors.primaryText`, `Theme.Radius.lg`, `Theme.Space.xxs/xs/sm/md`, `Theme.Font.bodyStrong()/caption()/captionStrong()/button()`.
- **Layout:**
  - Nằm trong `ScrollView(.vertical).scrollBounceBehavior(.basedOnSize)` ([UserModeView.swift:1392-1403](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1392-L1403)) nên không cắt mất bước 3 hoặc link mở lại tour trên màn hình thấp (`minHeight: 600`) hay chữ lớn.
  - Nút hành động bước 1 (`ChecklistPillButtonStyle`, `:1496-1504`) đặt **dưới** phần mô tả thay vì nằm ngang để không bóp cột chữ trong cột phải rộng `360pt`.
  - VoiceOver: `StepBadge` ẩn bằng `.accessibilityHidden(true)` ([Components.swift:380](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L380)); khối `title + desc` gộp thành một phần tử với `.accessibilityValue` đọc trạng thái xong/chưa; nút hành động đứng ngoài cụm gộp để điều hướng bàn phím/VoiceOver độc lập.
- **Contrast:** `StepBadge` khi mở dùng `Theme.Colors.primaryText` trên `primary@0.12` phủ `surfaceElevated` (được ghim tới tận `surfaceCard` ở [ContrastTests.swift:285-300](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L285-L300)). `checklistTourLink` dùng `Theme.Colors.primaryText` trên glass (`surfaceCard` fallback: **5.95:1** Light / **5.14:1** Dark). `ChecklistPillButtonStyle` dùng `onPrimary` trên `primary` (**5.74:1+**).
- **Motion:** `Staggered(index: 0...4)` dùng `Theme.Motion.gentle` + `entranceDelay` và về `Theme.Motion.fade` không delay khi `reduceMotion == true`. `emptyFloat` (`:1407-1408`) có `guard !reduceMotion else { return }` và `Drift` tự tắt chuyển động. *(Ghi chú nhỏ: `withAnimation(.easeInOut(duration: 4.8))` dùng duration riêng kế thừa từ `emptyState` cũ thay vì token `Theme.Motion`; và `ChecklistPillButtonStyle` ở `:1764` chưa xử lý `.disabled` vì hiện chưa có caller nào disable nó — không ảnh hưởng `3.0.15`.)*

---

### 3. Removal surface & phát hiện xoá tay (`c1ff40d5`, `0992c932`, `d66fdf5e`, `6acc408d`) — **PASS**

- **Token & Layout:**
  - `UndoRemovalWindow` / `UndoRemovalPanel` ([UndoRemovalWindow.swift:12-171](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L12-L171)): kích thước `360×96` (tăng lên `360×132` giữ đáy cố định tại `bottomInset = 80` khi có `supersededName`), dùng `Theme.Colors.surface`, `Theme.Colors.hairline`, `Theme.Colors.ink`, `Theme.Colors.mute`, `Theme.Radius.lg`, `Theme.Space.md/lg/xxs`, `.buttonStyle(.primary)`. Title đặt `.lineLimit(1).truncationMode(.middle)`, hint/superseded `.lineLimit(2)` chống tràn khung.
  - `ExtensionDetailSheet` ([ExtensionDetailSheet.swift:50-290](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift#L50-L290)):
    - Header đặt trên `SettingsCard` (`Theme.Colors.surface`), hiển thị `OriginLabel` + `StatusPill(..., kind: .removed)` (`minus.circle`, `mute` trên `surface` + `15%` tint).
    - Hàng `app_path` tự động chuyển sang `muted: isRemovedExternally` (`Theme.Colors.mute` trên `surface`, **5.88:1** Light / **7.89:1** Dark).
    - Ghi chú `extension.detail.removed_note` dùng `Theme.Colors.mute` trên `canvas` (**5.40:1** Light / **6.93:1** Dark).
    - `actionSet` (`:183-203`) khi `isRemovedExternally` chuyển sang cặp **Remove** (`role: .destructive`, `Theme.Colors.accentRedText` trong `.buttonStyle(.raycastTertiary)`) + **Convert Again** (`.buttonStyle(.raycastPrimary)`, disable theo `RemovedExtensionActions.canReconvert`) + **Done**, bọc trong `ViewThatFits` nên không tràn bề rộng `520pt`.
- **VoiceOver & Motion:**
  - `UndoRemovalWindow.present(_:)` ([UndoRemovalWindow.swift:86](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L86)) gọi `Announcer.say` sau `orderFrontRegardless()`, đọc đúng chuỗi ghép ở cả lần đầu lẫn lần supersede; `undo()` (`:111-113`) chỉ announce `undo.removal.undone` khi `history?.undoRemoval()` trả tên thật.
  - `ExtensionDetailSheet` (`:148-158, 266, 283-288`) dùng `swapTransition` (`reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4))`) và `pillTransition` với `Theme.Motion.pick(Theme.Motion.gentle / micro, reduceMotion: reduceMotion)`.

---

### 4. History / Settings: hover, pill/mark, VoiceOver, search 2 hàng, filter rỗng (`f786fd45`, `191e8b46`) — **PASS**

- **Hover `RecentConversions.nativeRow`:** [UserModeView.swift:1007-1010, 1269-1322](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1269-L1322) dùng chung `HoveredRow` (`.record(UUID)` / `.native(String)`), `RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)`, `Theme.Colors.surfaceElevated`, `.contentShape(shape)` và `Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion, reduced: nil)` — đồng nhất 100% với `row(_:)` (`:1597-1606`).
- **Căn hàng & VoiceOver:**
  - `nativeRow` giữ slot `Color.clear.frame(width: 16).accessibilityHidden(true)` (`:1297-1299`) và `SettingsView.nativeRow` giữ `ellipsis.circle` `.opacity(0).accessibilityHidden(true)` ([SettingsView.swift:878-882](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L878-L882)), nên `OriginLabel` thẳng cột với record row trong cùng section hỗn hợp.
  - `RecentConversions.row` ([UserModeView.swift:1581-1583](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1581-L1583)) bỏ `.accessibilityLabel(status)` giả trên `Color.clear`, thay bằng `.accessibilityHidden(true)`.
  - `OriginLabel.textKey(for:)` ([OriginLabel.swift:44-51](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L44-L51)) đưa origin vào đầu `.accessibilityValue` của `nativeRow` ở cả [UserModeView.swift:1320](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1320) và [SettingsView.swift:894](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L894).
  - `HistoryIcon` ([Components.swift:155](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L155)) đặt `.accessibilityHidden(true)` lên container ngoài cùng sau `.clipShape(shape)`, ẩn cả ảnh lẫn monogram.
- **Motion mark/pill:**
  - `RecentConversions.row` (`:1571-1592`) gộp `StatusMarkView` vào một nhánh duy nhất trong `Group` có `.transition(.opacity)` và 2 `.animation(Theme.Motion.pick(Theme.Motion.micro, ...))` cho `isRemoved` và `state`; bên trong `StatusMarkView` (`:1669-1675`) chuyển `.contentTransition` về `.opacity` khi `reduceMotion` bật.
  - `SettingsView.extensionTrailing` ([SettingsView.swift:1021-1058](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1021-L1058)) gắn `pillTransition` (`reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92))`) cho cả `StatusPill(kind: .removed)` lẫn `ExtensionHealthPill`, và đưa đủ 4 `.animation(Theme.Motion.pick(Theme.Motion.micro, ...))` lên `HStack` cha.
- **Search 2 hàng & empty-state:**
  - [SettingsView.swift:631-645](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L631-L645) dùng `VStack(alignment: .leading, spacing: Theme.Space.sm)` với `.padding(.horizontal, Theme.Space.lg)` và `.padding(.vertical, Theme.Space.sm)`: hàng 1 `TextField` `.glassSearch`, hàng 2 `OriginFilterBar` + `Spacer(minLength: 0)` + `Toggle.fixedSize()`.
  - Cả [SettingsView.swift:667-684](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L667-L684) và [UserModeView.swift:1024-1036](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1024-L1036) kiểm `history.records.isEmpty && vm.nativeExtensions.isEmpty` trước, sau đó mới gọi `emptyListCopy` — không báo nhầm "chưa có gì được chuyển đổi" khi máy chỉ có native extension hoặc khi đang lọc rỗng.

---

### 5. Contrast (`22461c32`, `62a9b8b1`, `Tests/ContrastTests.swift`) — **PASS**

- **5 cặp trong `22461c32` đều đạt AA và có test + source-guard trong [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift):**
  1. `StatusPill` ([Components.swift:71-75](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L71-L75)): lót `Capsule().fill(Theme.Colors.surface)` dưới `kind.tint.opacity(0.15)` → `testStatusPillsMeetAAOnTheOpaqueGroundTheyPaint` + `testPillsPaintAnOpaqueGroundUnderTheirTint` (`:250-267, 367-380`).
  2. `TagPill` ([SetupView.swift:697-701](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L697-L701)): lót `Capsule().fill(Theme.Colors.surface)` dưới `accentYellow.opacity(0.12)` → `testTagPillMeetsAAOnItsOpaqueGround` + `testPillsPaintAnOpaqueGroundUnderTheirTint` (`:272-280, 382-391`).
  3. `StepBadge` mở ([Components.swift:375](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L375)): chữ số dùng `Theme.Colors.primaryText` → `testOpenStepBadgeMeetsAAOnItsCardAndOnItsOpenRow` + `testOpenStepBadgeUsesTheTextTokenForItsNumber` (`:285-300, 396-404`).
  4. `IntroView.pageDots` chưa chọn ([IntroView.swift:201](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L201)): `mute.opacity(0.80)` trên `canvas` → `testUnselectedPageDotMeetsTheComponentThreshold` (`:305-313`).
  5. `TransformationOverlay` scrim ([TransformationOverlay.swift:40](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L40)): tăng lên `Color.black.opacity(0.70)` → `testOverlayCopyMeetsAAOnTheScrimAndItsGlow` (`:319-338`).
- **Cặp `62a9b8b1` (`TrashFailureBanner` / `NoticeBanner`):** `testNoticeBannerCopyMeetsAAOnItsWarningTint` (`:344-362`) ghim `ink`, `body` (≥ 4.5:1) và icon `accentYellowText` (≥ 3.0:1) trên `accentYellowText@0.12` phủ cả `canvas` lẫn `surfaceCard`.
- **Ghi chú pre-existing (ngoài phạm vi regression của diff này, gợi ý theo dõi ở backlog):**
  1. `OriginLabel.chip` ([OriginLabel.swift:85](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L85)) chỉ vẽ `Capsule().fill(tint.opacity(0.12))` chưa lót `surface`; khi đặt trên thẻ glass `RecentConversions` (`surfaceCard` fallback = `0x323237` Dark), chip `.appStore` (`0x64A8FF` trên 12% `0x4A9BFF` phủ `0x323237`) tính ra **4.35:1** (< 4.5:1). `ContrastTests.testOriginChipTextMeetsAAOnEveryGroundItSits` (`:183-185`) hiện kiểm trên `surface`, `surfaceElevated`, `canvas`, chưa có `surfaceCard`.
  2. `ExtensionHealthPill` ([HealthBanner.swift:165](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L165)) cũng chưa lót `Theme.Colors.surface` như `StatusPill`; hiện an toàn tuyệt đối vì cả 2 call site (`SettingsView`, `ExtensionDetailSheet`) đều nằm trong `SettingsCard` nền đặc `surface`, nhưng nên lót tương tự `StatusPill` để phòng thủ nếu tái sử dụng lên thẻ glass sau này.

---

### 6. Trash-fail surface (`4d7b6225`, `349edd15`) — **PASS**

- **Tất cả lỗi MINOR ở Wave 10 audit đã được sửa sạch trong `349edd15`:**
  - [TrashFailureBanner.swift:96](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L96): bọc `pulse += 3` trong `withAnimation(.linear(duration: 1.5))` (chỉ khi `!reduceMotion`) nên nhịp xung trên icon `NoticeBanner` chạy thật.
  - [TrashFailureBanner.swift:16, 94-101](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L16): `retry: () -> [UntrashedApp]` trả về `history.visibleUntrashedApps` mới nhất từ [SettingsView.swift:521](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L521) và [UserModeView.swift:1020](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1020), nên `Announcer.say` đọc đúng số lượng và tên app còn kẹt.
  - [HealthBanner.swift:52](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L52): thêm `.accessibilityHidden(true)` cho icon của `NoticeBanner` dùng chung cả 4 loại banner.
- **Token, Layout, Contrast, Motion:** dùng `NoticeBanner` với `ViewThatFits`, `Theme.Colors.accentYellowText` (tint/icon), `Theme.Colors.ink` (tên app), `Theme.Colors.body` (toàn bộ `detail` và `path`), `Theme.Font.headingSM()/caption()/captionStrong()/mono()`, `bannerTransition` / `trashBannerTransition` + `Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)`.
- **Ghi chú nhỏ (không chặn ship):** Khi bấm "Thử xoá lại" và dọn sạch được hết (`remainingApps.isEmpty`), banner đóng lại mà chưa phát `Announcer.say` xác nhận (khớp ghi nhận P3 #1 của Developer).

---

### 7. Ba fix deep-review (`b57091cb`, `22d87088`, `69bf4e5f`) + Ruling câu UX mở — **PASS**

- **`b57091cb` (F1 — P1):** Guard trong `ConversionHistory.removeImmediately` ([ConversionHistory.swift:692-694](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L692-L694)) giữ nguyên `.app` của lần cài mới; về mặt UI ngăn được trạng thái gãy nặng (hàng vừa báo cài xong tự biến thành `"removed"` sau 15 giây).
- **`22d87088` (F3 — P2):** Thêm `ExtensionListFilter.EmptyListReason` ([ExtensionListFilter.swift:62-94](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/ExtensionListFilter.swift#L62-L94)) và key `search.extensions.filtered_empty` ([copy-search.json:42-50](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-search.json#L42-L50)). Copy 2 chế độ × 2 ngôn ngữ gọn, đúng giọng Standard/Agent; hiển thị dùng đúng slot `Theme.Font.caption()` + `Theme.Colors.mute` ở cả 2 cửa sổ. *(Ghi chú cực nhỏ: nếu user bật đồng thời công tắc "Cần chú ý" VÀ chọn một chip origin không có vấn đề, `emptyReason` trả `.noProblems` thay vì nhắc nhóm — chấp nhận được vì đúng là không có mục nào cần chú ý trong bộ lọc hiện tại.)*
- **`69bf4e5f` (F2 — P2) & Ruling cho Developer Objection #2 (câu UX mở khi `undoRemoval()` gặp app đã được cài lại):**
  - **Hiện trạng ([ConversionHistory.swift:497-508](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L497-L508), [UndoRemovalWindow.swift:107-115](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L107-L115)):** Nếu trong cửa sổ 15 giây user cài lại đúng extension đó rồi vẫn bấm "Hoàn tác" trên `UndoRemovalWindow`, `undoRemoval()` huỷ `pendingRemoval`, trả `nil`, panel đóng im lặng không `Announcer.say`.
  - **Ruling Designer:**
    1. **Cho bản `3.0.15`:** **Chấp nhận hành vi im lặng hiện tại (PASS để ship).** Đây là edge case rất hẹp (gỡ → cài lại cùng app trong 15s → vẫn bấm Undo), fix hiện tại đã chặn được bug danh sách 2 hàng trùng lặp, và im lặng an toàn hơn hẳn việc announce nhầm `"Restored %@"` khi record cũ không hề được khôi phục.
    2. **Hướng UX đúng cho đợt kế tiếp:** Nguyên nhân gốc của cảm giác hụt khi bấm Undo là **`UndoRemovalWindow` vẫn còn mở sau khi người dùng đã tự cài lại extension**. Thay vì giữ toast cảnh báo *"App sẽ bị xoá sau 15 giây"* (lúc này đã sai sự thật), khi `ConversionHistory.add(_:)` cài lại đúng `installedPath` đang pending, nên **tự huỷ `pendingRemoval` và đóng `UndoRemovalWindow` luôn** (kèm một câu thông báo ngắn nếu cần cho VoiceOver hoặc nếu click rơi đúng nhịp chuyển, kiểu `"%@ was already reinstalled"` / `"%@ đã được cài lại"`, tuyệt đối không dùng `undo.removal.undone`).

---

### 8. Cập nhật log sheet qua `TerminalLogPanel` & `UpdaterUserDriver` — **PASS**

- [TerminalLogView.swift:161-227](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift#L161-L227) không có hồi quy: dùng `.background(Theme.Colors.canvas)`, `.frame(minWidth: 420, idealWidth: 600, maxWidth: 600)`, `Theme.Space.sm/md/xxs`, `Theme.Radius.md`, `Theme.Colors.surfaceElevated` + `Theme.Colors.hairline`, `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion)` cho nút Cancel, và `Cursor` đứng yên dưới `reduceMotion`.
- [UpdaterUserDriver.swift:480-558, 567-640](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L480-L558):
  - `UpdateLogSheet` truyền `showsHeader: false` vào `TerminalLogPanel` (`:556`), tránh lặp 3 chấm traffic-light giả bên dưới titlebar thật của `NSPanel`.
  - `logPanelWidth(content:host:)` (`:518-521`) kẹp width giữa `420pt` và `host - Theme.Space.xxl`, không bị tràn mép khi sheet trên `SetupView` (`540pt`) hay `IntroWindow` (`560pt`).
  - `CheckProgressContent` khi không có `keyWindow` dùng nền đặc `Theme.Colors.surface` (`:628-633`) với `Theme.Colors.ink`, `Theme.Colors.hairline`, `Theme.Radius.lg`, `Theme.Space.sm/md/lg`, `.raycastTertiary`, `.accessibilityHidden(true)` trên spinner và `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion, reduced: nil)` cho fade xuất hiện.

---

### 9. Các vùng UI khác trong diff (`SetupView`, `MainCards`) — **PASS**

- [SetupView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift): `diagnostic` (`:251-274`) đặt trên `Theme.Colors.surfaceElevated` với `accentRedText`/`body`/`accentRed` giữ đủ tương phản; `headerButton` mở dùng `Theme.Colors.primaryText` (`:213`); `TagPill` có nền `surface` lót dưới (`:697-701`); toàn bộ animation dùng `Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)`.
- [MainCards.swift:388-426](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L388-L426): thẻ hướng dẫn certificate dùng `wrench.and.screwdriver` + `Theme.Colors.accentYellowText` và bỏ seal đỏ `xmark.seal.fill`, tôn trọng `Theme.Motion.stampTilt` và `Theme.Motion.durationStamp` với `reduceMotion`.

---

### 10. Clean-room với đối thủ — **PASS**

- Kiểm tra `git diff v3.0.13-beta..HEAD -- Sources/ Tests/ Resources/`: **0 dòng thêm** có tên/identifier/đường dẫn đối thủ (chỉ có 2 dòng cũ bị gỡ bỏ). Mọi component, màu sắc, bán kính, khoảng cách và chuyển động đều xuất phát từ hệ token gốc của app.

---

Status: DONE
Summary: Toàn bộ 10 hạng mục UI/UX trong diff `v3.0.13-beta..b176820c` đều đạt chuẩn token gốc, layout, contrast AA, Reduce Motion và clean-room — verdict tổng thể **SHIP** cho `3.0.15` (cùng ruling cho câu UX mở ở `69bf4e5f`: giữ im lặng ở edge case 15s này để ship an toàn, và tự đóng `UndoRemovalWindow` khi cài lại ở đợt sau).
Concerns/Blockers: Không có blocker cho `3.0.15`; ghi nhận cho backlog sau: (1) lót nền `Theme.Colors.surface` cho `OriginLabel` để chấm `.appStore` trên glass Dark (`4.35:1` trên `surfaceCard`) đạt AA tuyệt đối như `StatusPill`, và cho `ExtensionHealthPill` để phòng thủ; (2) tự đóng `UndoRemovalWindow` khi `add(_:)` cài lại đúng path đang chờ (hoặc thêm announce đã cài lại); (3) cân nhắc announce xác nhận khi `TrashFailureBanner.retryAndPulse()` dọn sạch hoàn toàn.
