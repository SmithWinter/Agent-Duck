# UI/UX Brief (Wave 4): Nhận biết & thông báo extension bị xoá bằng tay ngoài app

**Vai trò:** Designer (read-only với source)  
**Ngày:** 2026-12-13  
**Scope:** Cụ thể hoá UI/UX, token, copy 4 biến thể, luồng notification, chiến lược auto-scan và rủi ro cho tính năng tự động phát hiện `.app` đã bị xoá ngoài Agent Duck (ví dụ kéo vào Thùng rác trong Finder).

---

## Tóm tắt kiến trúc hiển thị & nguyên tắc

1. **Tách khỏi `ExtensionHealthMonitor.issues`:** Trạng thái "đã bị gỡ ngoài app" là lựa chọn của người dùng, **không** phải lỗi Safari/chữ ký. Do đó:
   - Không đưa vào `ExtensionHealthMonitor.issues` (`[ConversionRecord.ID: ExtensionResigner.Health]`).
   - Không bật chấm đỏ / status `"Có extension cần chú ý"` ở `MenuBarIconState` (`Sources/Features/Shared/MenuBarIconState.swift:18-20`) và `StatusItemController` (`Sources/Features/Shared/StatusItemController.swift:198-203, 304-308`).
   - Không hiện trong `HealthBanner` (`Sources/Features/Health/HealthBanner.swift:172`) và không đẩy lên đầu danh sách trong `recordsProblemsFirst` (`Sources/SettingsView.swift:895-902`).
   - Không lọt vào bộ lọc `onlyProblems` ("Cần chú ý") ở `ExtensionListFilter` (`Sources/Features/Shared/ExtensionListFilter.swift:52`) hay `BulkActions.fixPlan` / `BulkActions.resignTargets`.
   - Khuyến nghị quản lý bằng tập `@Published private(set) var removed: Set<ConversionRecord.ID> = []` trên `ExtensionHealthMonitor` (giữ nguyên `ExtensionResigner.Health` chỉ cho bundle còn trên đĩa để không phá hợp đồng `allCases` / `problem.count > 20` trong `Tests/ExtensionHealthMonitorTests.swift:12-50`).
2. **Điều kiện kích hoạt tuyệt đối:** Chỉ đánh dấu khi `record.installedPath != nil && !FileManager.default.fileExists(atPath: path)` (có kiểm tra folder đọc được / không phải app vừa bị di chuyển sang install folder khác — xem Mục 6). Record có `installedPath == nil` **không bao giờ** vào trạng thái này.
3. **Không tự xoá record khỏi `ConversionHistory`:** Giữ provenance trên cả hai danh sách; người dùng tự quyết định **Chuyển đổi lại** (nếu `sourcePath` còn) hoặc **Gỡ bỏ** khỏi lịch sử qua menu ngữ cảnh/hành động có sẵn.

---

## 1. Spec trạng thái row & detail sheet

### Bảng token màu & biểu tượng dùng chung (trung tính, đạt WCAG AA)

Không dùng `Theme.Colors.accentRed*`, `Theme.Colors.accentYellow*`, `Theme.Colors.ash` (bị `Tests/ContrastTests.swift:260` cấm làm foreground), hay `circle.dashed` (đã dành riêng cho `.native`).

| Thành phần | Giá trị / Token | Ghi chú Contrast & Clean-room |
|---|---|---|
| **SF Symbol** | `"minus.circle"` | Trung tính, biểu thị vắng mặt/đã gỡ khỏi đĩa; không dùng `"trash"` (dễ nhầm thành nút bấm xoá) và không dùng `"xmark.circle.fill"` (màu lỗi). |
| **Icon & Pill fill tint** | `Theme.Colors.mute` (`#646469` light / `#A0A0A8` dark) | Pill fill: `Theme.Colors.mute.opacity(0.15)` (giống `.adHoc` / `.native`). |
| **Pill text tint** | `Theme.Colors.body` (`#3A3A3C` light / `#D4D4D8` dark) | Cặp `body` trên `mute.opacity(0.15)` trên nền `surface` đã được `ContrastTests.testStatusTextMeetsAAOnItsPillTint` (`Tests/ContrastTests.swift:136`) ghim ≥ 4.5:1 AA ở cả Light & Dark. |
| **Tên extension (`rec.name`)** | Giữ `Theme.Colors.ink` | Không làm mờ bằng `ash`; giữ nguyên icon `HistoryIcon` để nhận diện nhanh extension đã gỡ. |

---

### 1.1. Bối cảnh A: Main window — `RecentConversions` (`Sources/UserModeView.swift:1488-1618`)

Cột `RecentConversions` cố định bề rộng **360 pt** (`Sources/UserModeView.swift:69`), vùng chữ giữa `HistoryIcon` (28 pt) và `OriginLabel` + `StatusMarkView` (16 pt) còn khoảng ~145–160 pt, nên **không nhét capsule pill dài vào row này** (giống quy ước hiện tại ở dòng `:1515`: giữ trạng thái bằng icon mark + subtitle ngắn + tooltip).

- **Trình bày trên row (`RecentConversions.row(_ rec:)`):**
  - **Trailing mark (`StatusMarkView`):** Truyền `symbol: "minus.circle"`, `tint: Theme.Colors.mute`, `label: copy("settings.extensions.status.removed", mode: mode)`.
    - Đảm bảo `ExtensionOrigin.showsHealthMark(origin: rec.installedOrigin, health: ...)` hoặc nhánh `isRemoved` vẫn hiển thị `StatusMarkView` (khi `.app` đã mất, `rec.installedOrigin` fallback về `.converted`, nên `showsHealthMark` trả `true`).
  - **Dòng mô tả ngắn (subtitle dưới `rec.name`):** Khi record bị gỡ ngoài app, thay dòng ngày tương đối thuần bằng chuỗi ghép đặt trạng thái lên **trước** để nếu cột hẹp chỉ cắt phần ngày, không bao giờ cắt mất trạng thái:
    - Format: `"\(copy("main.recent.removed_short", mode: mode)) · \(relativeDate)"` (font `Theme.Font.caption()`, màu `Theme.Colors.mute`, `.lineLimit(1).truncationMode(.tail)`).
    - Ví dụ (Standard VI): `Đã gỡ ngoài app · 2 ngày trước`.
- **Summary chips (`summaryChips`, `Sources/UserModeView.swift:1311-1326, 1611-1617`):**
  - **Sửa lỗi đếm hiện tại:** Hiện `healthyCount = history.records.count - attentionCount`. Nếu giữ công thức đó, extension bị xoá sẽ bị đếm nhầm vào chip xanh `"X ổn định"`!
  - Quy tắc mới:
    - `attentionCount`: số record **không** nằm trong `removed` và `health(of: rec) != .ok`.
    - `healthyCount`: số record **không** nằm trong `removed` và `health(of: rec) == .ok`.
  - Không thêm chip thứ 3 cho `removed` để giữ hàng chip gọn trong 360 pt (`ViewThatFits`).
- **Context menu (`Sources/UserModeView.swift:1543-1558`):**
  - Giữ nguyên hai hành động sẵn có: **Chuyển đổi lại** (`main.recent.reconvert`, disabled nếu `!fileExists(atPath: rec.sourcePath)`) và **Gỡ bỏ** (`settings.extensions.row.remove`, role `.destructive`). Không thêm nút mới.
- **VoiceOver (`RecentConversions`):**
  - Row button đọc tên extension + subtitle (`"Đã gỡ ngoài app · 2 ngày trước"`).
  - `StatusMarkView` giữ `.accessibilityLabel(copy("settings.extensions.status.removed", mode: mode))` và `.help(...)` tooltip.

---

### 1.2. Bối cảnh B: Settings → Extensions (`Sources/SettingsView.swift:927-1065`)

Cột Settings rộng tối đa 640 pt (`SettingsView.swift:243`), trên nền `SettingsCard` (`Theme.Colors.surface`), đủ chỗ cho capsule pill ở cụm trailing.

- **Component pill:** Mở rộng `StatusPill.Kind` (`Sources/Design/Components.swift:11-42`) thêm case `.removed`:
  - `symbol`: `"minus.circle"`
  - `tint`: `Theme.Colors.mute`
  - `textTint`: `Theme.Colors.body`
  - Đảm bảo `.fixedSize()` trên `StatusPill` giống `ExtensionHealthPill` (`HealthBanner.swift:165`) để pill không bị xuống dòng.
- **Trình bày trên row (`extensionRow(_ rec:)`):**
  - **Cụm trailing (`extensionTrailing`):** Hiển thị `[OriginLabel] [StatusPill(text: copy("settings.extensions.status.removed", mode: mode), kind: .removed)] [extensionMenu]`.
    - Lưu ý hiện tại dòng `:997` đang viết `if installed, ExtensionOrigin.showsHealthMark(...)` nên khi `!installed` đang để trống hoàn toàn chỗ pill. Đổi nhánh: nếu `isRemoved` → render `StatusPill(..., kind: .removed)` (không phụ thuộc `installed`).
  - **Dòng mô tả ngắn (`rowSubtitle`):**
    - Hiện tại `:1013-1015` dùng `settings.extensions.row.missing_app` (hardcode `"~/Applications"`, sai nếu app từng nằm ở `/Applications` hoặc nơi khác).
    - Đổi sang key trung tính theo đường dẫn tổng quát: `"\(version) • \(t("settings.extensions.row.removed"))"` (VD Standard VI: `v1.2.0 • Không còn trên máy` / Agent VI: `v1.2.0 • Thùng hàng không còn tại nơi giao`).
    - Font `Theme.Font.caption()`, màu `Theme.Colors.mute`, `.lineLimit(1).truncationMode(.middle)`.
- **Menu ba chấm (`extensionMenu`, `SettingsView.swift:1020-1064`):**
  - Giữ `Chi tiết…` (`details`).
  - Giữ `if installed { Re-sign / Reveal in Finder }` (khi bị xoá ngoài app thì hai mục này ẩn như hiện tại).
  - *Ghi nhận về tái sử dụng affordance sẵn có (Scope #4):* Trong `RecentConversions` và `StatusItemController` đã có mục `Convert Again` (`main.recent.reconvert`, gọi `ConverterViewModel.shared.reconvert(rec)` khi `FileManager.default.fileExists(atPath: rec.sourcePath)`). `SettingsView.extensionMenu` hiện chưa có mục này; Developer có thể tái dùng đúng action `reconvert` với label `main.recent.reconvert` trong `extensionMenu` (chỉ hiện/enable khi `!installed && fileExists(atPath: rec.sourcePath)`) hoặc giữ nguyên chỉ ở `RecentConversions` + menu bar — không tạo nút "Cài lại" mới.
  - Giữ `Gỡ bỏ` (`remove`, role `.destructive`) để người dùng dọn record khỏi history khi muốn.
- **VoiceOver (`SettingsView`):**
  - `extensionIdentity` đọc tên extension + `rowSubtitle` (có phiên bản và mô tả không còn trên máy).
  - `StatusPill` đọc `"Đã gỡ ngoài app"` (Standard) / `"Mất dấu khỏi căn cứ"` (Agent).

---

### 1.3. Bối cảnh C: Dossier sheet — `ExtensionDetailSheet` (`Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift`)

**Cần cập nhật state này** vì bấm vào bất kỳ row nào ở cả `RecentConversions` lẫn `Settings → Extensions` đều mở `ExtensionDetailSheet`. Hiện tại khi `.app` không còn (`installedPath == nil`), sheet hiển thị 5 dòng `"—"` mà không có pill hay lời giải thích nào.

- **Header (`ExtensionDetailSheet.swift:180-191`):**
  - Nếu `isRemovedExternally` (`record.installedPath != nil && installedPath == nil`), render `StatusPill(text: copy("settings.extensions.status.removed", mode: mode), kind: .removed)` bên cạnh `OriginLabel`.
  - Header nằm trong `SettingsCard` (`Theme.Colors.surface`), nên tương phản của pill đạt AA.
- **Bảng thông số kỹ thuật (`ExtensionDetailSheet.swift:70-85`):**
  - `app_path`: Hiển thị `record.installedPath` (thay vì `"—"` để giữ provenance biết app từng nằm ở đâu), màu `Theme.Colors.mute`, `mono: true`, `.textSelection(.enabled)`.
  - `signing`, `expiry`, `sandbox`, `pluginkit`: Giữ `"—"` (không chạy `ExtensionResigner.health` vì app không còn trên đĩa).
- **Ghi chú ngắn dưới card thông số (`ExtensionDetailSheet.swift:96-107`):**
  - Khi `isRemovedExternally`, hiện một đoạn caption dùng đúng kiểu của `isForeign` (`Theme.Font.caption()`, `Theme.Colors.mute`, `.fixedSize(horizontal: false, vertical: true)`): key `extension.detail.removed_note`.
- **Nút hành động (`actionButtons`, `ExtensionDetailSheet.swift:131-163`):**
  - `Reveal in Finder` và `Re-sign Extension` giữ `.disabled(installedPath == nil)`. Không thêm nút Cài lại mới (theo Scope #4).
- **Guard:** Nếu `record.installedPath == nil` (chưa từng cài), **không** hiện pill `.removed` và **không** hiện `removed_note`.

---

## 2. Spec Notification

| Thuộc tính | Giá trị |
|---|---|
| **Identifier** | `HealthNotifications.extensionsRemovedID = "extension-removed"` (tách biệt với `extensionsID = "extension-health"` để không ghi đè banner cảnh báo lỗi đang có). |
| **Click routing** | Thêm `case extensionsRemovedID: return .extensions` trong `HealthNotifications.page(for:)` (`Sources/Features/Health/ExtensionHealthMonitor.swift:310-315`) → mở Settings → Extensions. |
| **Cơ chế chống lặp (dedup)** | Dùng chung cơ chế `announcedKey` (`"extensionHealth.announced"`), cặp giá trị `"\(id.uuidString):removed"`. **Lưu ý kỹ thuật:** `announce()` hiện tại ghi đè `defaults.set(pairs.union(...), forKey: Self.announcedKey)` ở dòng `:255` — Developer bắt buộc phải hợp nhất cả tập cặp của `issues` và tập cặp `removed` trước khi ghi xuống `UserDefaults`, nếu không lần quét lỗi sức khoẻ kế tiếp sẽ xoá mất cặp `:removed` và gây bắn thông báo lặp! |
| **Tái thông báo khi cài lại rồi xoá tiếp** | Khi `.app` xuất hiện lại tại `installedPath` (do convert lại hoặc phục hồi), record rời khỏi `removed`, cặp `id:removed` tự rời khỏi `announcedKey`. Lần sau bị xoá tay tiếp sẽ thông báo lại đúng 1 lần. |
| **Tiêu đề (1 mục)** | Key `health.notify.removed.headline_one` |
| **Tiêu đề (N mục)** | Key `health.notify.removed.headline_many` (tham số `%d`) |
| **Nội dung (`body`)** | - **1 extension:** dùng `T("health.notify.removed.body_one", rec.name)` (nêu rõ tên extension và gợi ý xem trong Cài đặt).<br>- **> 1 extension:** liệt kê tối đa 3 tên extension (mỗi tên một dòng: `names.prefix(3).joined(separator: "\n")`), nếu `names.count > 3` nối thêm `"\n" + T("menubar.deliveries.more", names.count - 3)` (tái dùng key sẵn có ở `copy-sheets.json:252`). |

---

## 3. Bảng copy key mới (đầy đủ 4 biến thể, clean-room, không emoji)

> Quy tắc `scripts/gen-copy.py`: mọi key chỉ xuất hiện ở **một** file JSON, mọi biến thể phải cùng placeholder (`%d`, `%@`). Sau khi sửa JSON, chạy `python3 -I scripts/gen-copy.py` và kiểm tra bằng `python3 -I scripts/gen-copy.py --check`.

### A. `Resources/Localization/copy/copy-settings.json`

| Key | `standard.en` | `standard.vi` | `agent.en` | `agent.vi` | Nơi dùng |
|---|---|---|---|---|---|
| `settings.extensions.status.removed` | `Removed outside app` | `Đã gỡ ngoài app` | `Vanished from base` | `Mất dấu khỏi căn cứ` | Pill Settings & DetailSheet; tooltip + a11y `RecentConversions` |
| `settings.extensions.row.removed` | `No longer on this Mac` | `Không còn trên máy` | `No longer at the drop point` | `Không còn ở điểm giao` | Subtitle row `SettingsView` (`vX.Y • ...`) |
| `extension.detail.removed_note` | `This app is no longer on disk. If you removed it outside Agent Duck, you can convert the extension again or remove this entry from history.` | `Ứng dụng này không còn trên ổ đĩa. Nếu bạn đã xoá ngoài Agent Duck, bạn có thể chuyển đổi lại hoặc gỡ mục này khỏi lịch sử.` | `This crate is gone from disk. If it was cleared outside Agent Duck, smuggle it again or scrub the entry from the log.` | `Thùng hàng này không còn trên ổ đĩa. Nếu bạn đã xoá ngoài Agent Duck, bạn có thể chuyển đổi lại hoặc xoá mục này khỏi danh sách.` | Caption trong `ExtensionDetailSheet` |

*(Ghi chú: `settings.extensions.row.missing_app` trong `copy-settings.json:262` hiện chỉ được gọi ở `SettingsView.swift:1014` và không có test nào ghim; Developer có thể thay thế lời gọi ở `SettingsView.swift:1014` bằng `settings.extensions.row.removed` và giữ hoặc dọn `missing_app` tuỳ chuẩn dọn key của repo.)*

### B. `Resources/Localization/copy/copy-main.json`

| Key | `standard.en` | `standard.vi` | `agent.en` | `agent.vi` | Nơi dùng |
|---|---|---|---|---|---|
| `main.recent.removed_short` | `Removed outside app` | `Đã gỡ ngoài app` | `Vanished` | `Mất dấu` | Subtitle gọn trong cột 360 pt của `RecentConversions` (`<removed_short> · <relativeDate>`) |

### C. `Resources/Localization/copy/copy-sheets.json`

| Key | `standard.en` | `standard.vi` | `agent.en` | `agent.vi` | Nơi dùng |
|---|---|---|---|---|---|
| `health.notify.removed.headline_one` | `1 extension was removed` | `1 extension đã bị gỡ` | `1 crate vanished from base` | `1 thùng hàng đã biến mất khỏi căn cứ` | Title notification khi có 1 extension vừa bị gỡ |
| `health.notify.removed.headline_many` | `%d extensions were removed` | `%d extension đã bị gỡ` | `%d crates vanished from base` | `%d thùng hàng đã biến mất khỏi căn cứ` | Title notification khi có N extension vừa bị gỡ |
| `health.notify.removed.body_one` | `%@ is no longer on your Mac. Open Settings to check or remove it from history.` | `%@ không còn trên máy của bạn. Mở Cài đặt để kiểm tra hoặc gỡ khỏi lịch sử.` | `%@ vanished from the drop point. Open Settings to inspect the dossier.` | `%@ đã biến mất khỏi điểm tập kết. Mở Cài đặt để kiểm tra hồ sơ.` | Body notification khi có 1 extension vừa bị gỡ |

---

## 4. Khuyến nghị tầng auto-scan

| Phương án | Cơ chế | Ưu điểm | Rủi ro |
|---|---|---|---|
| **Tầng tối thiểu:** Activation scan + các mốc sẵn có | Gắn observer `NSApplication.didBecomeActiveNotification` trong `ExtensionHealthMonitor.start(history:)` (kèm `App.swift:222`), gọi `scanSoon(after: 1_000_000_000)` có throttle tối thiểu 10 giây giữa hai lần quét từ activation. | Cực kỳ an toàn, 0 file descriptor, không ồn khi build/re-sign. | Agent Duck là **menu-bar resident app**: nếu user xoá `.app` trong Finder rồi không mở lại cửa sổ Agent Duck, tối đa **6 giờ** sau mới nhận được thông báo. |
| **Tầng nâng cao (Khuyến nghị):** `DispatchSource.makeFileSystemObjectSource` trên thư mục cha + Activation scan | Gom tập thư mục cha duy nhất (`Set<String>` sau `standardized`) từ `history.records.compactMap(\.installedPath)` (thường chỉ `~/Applications` và `/Applications`). Mở `open(dir, O_EVTONLY)` với event mask `[.write, .delete, .rename]`, debounce qua `scanSoon(after: 1_500_000_000)`, đóng `fd` trong `cancelHandler`, cập nhật lại watcher khi `history.$records` đổi. | Phản hồi gần tức thì (~1.5–2 giây) ngay cả khi app nằm im trên menu bar; Finder "Move to Trash" thực chất là `rename()` nên sự kiện `.write` trên thư mục cha bắt được chính xác. | 1. Bão event khi `ExtensionResigner` / engine swap bundle hoặc tạo staging folder `.vibeduck-resign-*`.<br>2. Giới hạn số FD nếu history có quá nhiều đường dẫn lạ.<br>3. Thư mục chưa tồn tại hoặc volume unmount (`open` trả `-1`). |

**Khuyến nghị của Designer:** Triển khai **cả hai tầng** (Directory watcher + Activation scan dự phòng) với 3 hàng rào an toàn đơn giản để triệt tiêu toàn bộ rủi ro:
1. **Deduplicate & giới hạn FD:** Chỉ watch tập `Set` thư mục cha tồn tại và đọc được (tối đa ví dụ 16 thư mục; thực tế 99% là 1–2 thư mục).
2. **Debounce & bỏ qua lúc đang tự ghi:** Watcher chỉ gọi `scanSoon(after: 1_500_000_000)` (gom mọi thao tác Finder/swap thành 1 lần quét), và trong closure callback bỏ qua nếu `BulkActions.shared.resignBusy` hoặc `ConverterViewModel.shared.isRunning` đang `true`.
3. **Activation scan làm lưới an toàn:** Khi `didBecomeActive` (throttled ≥ 10 giây so với lần quét gần nhất), vẫn gọi `scanSoon(after: 500_000_000)` để bắt trường hợp volume rời vừa mount/unmount hoặc thư mục cha vừa được tạo mới.

---

## 5. Motion & Accessibility (VoiceOver)

- **Motion:**
  - `SettingsView` (`SettingsView.swift:999`) và `ExtensionDetailSheet` (`ExtensionDetailSheet.swift:190`): Giữ `Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion)` cho chuyển trạng thái pill (`extensionTrailing` / `header`).
  - `RecentConversions`: `StatusMarkView` (`UserModeView.swift:1588-1593`) đã gắn sẵn `.contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))` với `Theme.Motion.micro` — chuyển sang `"minus.circle"` tự thừa hưởng animation mượt và tự hạ xuống cross-fade 150 ms (`Theme.Motion.fade`) khi bật Reduce Motion.
  - **Không** dùng `Pulse`, `Shake`, hay bounce cho trạng thái này vì đây không phải lỗi cần giật sự chú ý.
- **VoiceOver:**
  - `RecentConversions`: Row button đọc tên extension + subtitle `"Đã gỡ ngoài app · <thời gian>"`; `StatusMarkView` mang `.accessibilityLabel(copy("settings.extensions.status.removed", mode: mode))`.
  - `SettingsView`: `extensionIdentity` đọc tên + subtitle `"vX.Y • Không còn trên máy"`; `StatusPill` đọc `"Đã gỡ ngoài app"`.
  - `ExtensionDetailSheet`: Header đọc pill `"Đã gỡ ngoài app"`, các dòng kỹ thuật đọc path cũ + `"—"`, và `removed_note` đọc hướng dẫn hành động khả dụng.
  - Không phát `Announcer.say(...)` cho quét nền (dùng hệ thống thông báo macOS ở Mục 2).

---

## 6. Rủi ro & điểm cần chốt trước khi code

1. **XUNG ĐỘT NGHIÊM TRỌNG — `ConversionHistory.pruneDeleted` / `pruneDeletedAsync` vs Scope #2 ("KHÔNG tự xoá record khỏi history"):**
   - Hiện tại `pruneDeletedAsync()` đang chạy ở `ConverterViewModel.onLaunch()` (`Sources/ConverterViewModel+Lifecycle.swift:16`), `refreshExtensions()` (`:51`), và `ExtensionUpdater.updateIfNeeded()` (`Sources/ExtensionUpdater.swift:336`). Nếu `.app` không còn trên đĩa (và không chuyển sang install folder khác), `pruneDeleted` **xoá luôn record khỏi `history.records`**.
   - Nếu giữ nguyên `pruneDeleted` ở `onLaunch()` và `refreshExtensions()`:
     - User xoá `.app` khi Agent Duck đang tắt → lần mở app tiếp theo `onLaunch()` xoá mất record trước khi `ExtensionHealthMonitor` chạy launch scan (20s) để báo cho user.
     - User thấy pill "Đã gỡ ngoài app", bấm nút Refresh (`Làm mới`) → record biến mất ngay lập tức thay vì giữ provenance để re-convert.
   - **Đề xuất:** PM & Developer cần xác nhận tách logic "re-point app bị di chuyển sang folder cài đặt khác" ra khỏi việc tự xoá record `gone` ở `onLaunch()`/`refreshExtensions()`/`ExtensionUpdater` (hoặc giữ `pruneDeleted` chỉ dùng cho test unit hiện tại ở `Tests/HistoryStoreTests.swift:309, 332` và bỏ auto-prune record bị xoá tay ngoài app).
2. **Ghi đè chéo `announcedKey` (`extensionHealth.announced`):**
   - `ExtensionHealthMonitor.announce()` (`Sources/Features/Health/ExtensionHealthMonitor.swift:255`) hiện ghi đè toàn bộ mảng theo `issues`. Phải lưu chung cả tập cặp `id:health` và `id:removed` trong một lần ghi (hoặc tách key riêng cho `removed`) để không bị lặp thông báo sau mỗi lần quét.
3. **Phân biệt record chưa từng cài (`installedPath == nil`) vs đã bị gỡ:**
   - Luôn guard `guard let path = rec.installedPath, !path.isEmpty` ở cả `ExtensionHealthMonitor`, `RecentConversions`, `SettingsView` và `ExtensionDetailSheet`.
4. **App bị di chuyển giữa `~/Applications` và `/Applications`:**
   - Nếu user kéo `.app` từ `~/Applications` sang `/Applications`, đường dẫn cũ không còn tồn tại. Trước khi kết luận `removed`, nên cho phép bước re-point theo `bundleIDs(forAppName:)` trong `ExtensionRecovery.installFolders` cập nhật `installedPath` trước (tương tự logic `moved` trong `ConversionHistory.swift:350-361`) để tránh báo nhầm "đã bị gỡ" khi user chỉ đổi thư mục cài.
5. **Ổ đĩa ngoài / DMG chưa mount hoặc thư mục không có quyền đọc:**
   - Tái dùng kiểm tra tương tự `folderIsUnreadable` (`ConversionHistory.swift:387-395`) và kiểm tra nếu `path` nằm trên `/Volumes/...` mà volume đó không còn tồn tại thì **không** đánh dấu là đã bị gỡ ngoài app (tránh false positive khi tháo ổ rời).
6. **Chính tính năng `Gỡ bỏ` (Uninstall) trong app (`ConversionHistory.remove` / `removeImmediately`):**
   - Khi user chủ động bấm **Gỡ bỏ** trong app, `removeImmediately` (`ConversionHistory.swift:490-499`) xoá record trước khi xoá `.app`, và `remove()` bỏ record khỏi `records` ngay lập tức trước khi chờ undo 15 giây. Đảm bảo watcher không báo notification "đã bị gỡ ngoài app" cho hành động xoá từ chính trong app (vì record đã không còn trong `history.records` lúc `removeImmediately` xoá `.app` — nên `apply` kiểm tra `live = Set(history.records.map(\.id))` sẽ bỏ qua sạch).
7. **Bảo toàn luồng hiện có & cập nhật tài liệu:**
   - Giữ nguyên hoàn toàn pipeline xác nhận 2 nhịp của `.notRegistered` (`splitForConfirmation`).
   - Sau khi implement, cần cập nhật `docs/features/health.md` và `docs/user-guide/suc-khoe-ky-lai-go-cai.md` (bảng trạng thái, cơ chế activation + folder watcher, notification `"extension-removed"`, và ghi chú giữ record trong lịch sử thay vì tự xoá).
