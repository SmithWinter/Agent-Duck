# Designer UI/UX Audit (Wave 4): Nhận biết & thông báo extension bị xoá tay ngoài app

**Vai trò:** Designer (audit, read-only với code)  
**Ngày:** 2026-12-13 19:48 (Asia/Saigon)  
**Phạm vi:** Đối chiếu hai commit local `6acc408d` (`feat(health): detect and report extensions deleted by hand`) và `71dedea4` (`docs(health): document removal detection and the kept history record`) với brief `plans/reports/designer-261213-1927-removed-detection-brief.md`, báo cáo `plans/reports/developer-261213-1931-removed-detection.md`, và các ruling của PM.

---

## Verdict tổng: `NO FIX NEEDED`

Tất cả 6 nhóm tiêu chí và 6 deviation `(a)–(f)` đều **ACCEPT**. Giao diện trên cả ba bề mặt (`RecentConversions`, `SettingsView`, `ExtensionDetailSheet`), hệ token trung tính đạt WCAG AA, motion/Reduce Motion, VoiceOver, bộ đếm `summaryChips`, 7 copy key × 4 biến thể, notification tách kênh `extension-removed` và tài liệu sau commit `71dedea4` đều khớp brief và ruling của PM.

---

## Ruling chi tiết từng mục (1–6)

### 1. Trạng thái row & sheet theo brief — **ACCEPT**

**Token, biểu tượng & tương phản (AA, clean-room):**
- `Sources/Design/Components.swift:16-49`: `StatusPill.Kind` thêm case `.removed` với `symbol = "minus.circle"` (`:24`), `tint = Theme.Colors.mute` (`:35`), `textTint = Theme.Colors.body` (`:46`), giữ `.fixedSize()` (`:69`) và nền capsule `kind.tint.opacity(0.15)` (`:66`). Không dùng `accentRed*`, `accentYellow*`, `ash` làm foreground, hay `circle.dashed` của `.native`.
- `Sources/Theme.swift:89-90, 113-114` & `Tests/ContrastTests.swift:136`: cặp `body` (`0x3A3A3C` light / `0xD4D4D8` dark) trên nền `mute` (`0x646469` light / `0xA0A0A8` dark) 15% over `surface` đã được `testStatusTextMeetsAAOnItsPillTint` ghim đạt chuẩn WCAG AA ≥ 4.5:1 ở cả Light & Dark.

**Bề mặt A — `RecentConversions` (`Sources/UserModeView.swift`):**
- Cột cố định `360 pt` (`UserModeView.swift:69`).
- `isRemoved(_ rec:)` (`UserModeView.swift:1577-1580`): kiểm tra `healthMonitor.removed.contains(rec.id)`, guard `let path = rec.installedPath`, và kiểm tra trực tiếp `!FileManager.default.fileExists(atPath: path)` để không bị giữ nhầm nhãn removed nếu app vừa được cài lại trước lượt quét tiếp.
- Row trailing (`UserModeView.swift:1525-1526`): khi `isRemoved` là `true`, render `StatusMarkView(symbol: "minus.circle", tint: Theme.Colors.mute, label: status)` với `status = copy("settings.extensions.status.removed", mode: mode)` (`:1492`). `StatusMarkView` giữ `.help(label)` và `.accessibilityLabel(label)` (`:1610-1611`) cùng `.contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))` với `Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion)` (`:1612-1617`).
- Tên extension `rec.name` giữ `Theme.Colors.ink` (`:1507`), `HistoryIcon` giữ nguyên (`:1500-1502`).
- Subtitle (`UserModeView.swift:1584-1589`): `"\(copy("main.recent.removed_short", mode: mode)) · \(when)"`, `Theme.Font.caption()`, `Theme.Colors.mute`, `.lineLimit(1).truncationMode(.tail)` (`:1510-1514`) — trạng thái nằm trước dấu `·` nên cột 360 pt chỉ cắt phần ngày nếu chật.
- Context menu (`:1550-1565`): giữ nguyên `main.recent.reconvert` và `settings.extensions.row.remove`.

**Bề mặt B — `SettingsView` (`Sources/SettingsView.swift`):**
- `isRemoved(_ rec:)` (`SettingsView.swift:930-933`): dùng đúng điều kiện `healthMonitor.removed.contains(rec.id)` + `installedPath != nil` + `!fileExists`.
- `extensionTrailing` (`SettingsView.swift:1000-1005`): khi `isRemoved(rec)` render `StatusPill(text: copy("settings.extensions.status.removed", mode: mode), kind: .removed)` không phụ thuộc `installed`, kèm `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: isRemoved(rec))`.
- `rowSubtitle` (`SettingsView.swift:1024-1031`): khi `!installed` trả `"\(version) • \(t("settings.extensions.row.removed"))"`, font `caption()`, màu `mute`, `.lineLimit(1).truncationMode(.middle)` (`:971-974`).
- `extensionMenu` (`SettingsView.swift:1033-1067`): giữ `details` (`:1035`) và `remove` (`.destructive`, `:1064-1066`); ẩn `check_store` (`:1039`), `resign` / `reveal` (`:1044-1057`) khi `!installed`; không thêm nút Convert again (đúng PM ruling).
- Tách biệt khỏi cảnh báo lỗi: `MenuBarIconState.swift:18-20`, `HealthBanner.swift:172`, `ExtensionListFilter.swift:52` và `SettingsView.recordsProblemsFirst` (`SettingsView.swift:895-902`) đều chỉ đọc `healthMonitor.issues`, không đụng `removed`.

**Bề mặt C — `ExtensionDetailSheet` (`Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift`):**
- Guard chưa từng cài: `isRemovedExternally` (`ExtensionDetailSheet.swift:46-48`) yêu cầu `record.installedPath != nil && installedPath == nil` (với `installedPath` ở `:29-32` kiểm tra `fileExists`). Record có `record.installedPath == nil` không nhận pill hay ghi chú.
- `header` (`ExtensionDetailSheet.swift:208-211`) nằm trong `SettingsCard` (`:73-76`, bảo toàn nền `surface` đạt AA): render `StatusPill(text: copy("settings.extensions.status.removed", mode: mode), kind: .removed)` cạnh `OriginLabel` (`:206`), có `.transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))` và `.animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: isRemovedExternally)` (`:145`).
- Bảng thông số (`:87-93`): `app_path` hiển thị `record.installedPath ?? "—"` với `mono: true`, `muted: isRemovedExternally` (`Theme.Colors.mute` ở `:285`), `.textSelection(.enabled)` (`:288`). Các dòng `signing`, `expiry`, `sandbox`, `pluginkit` giữ nguyên hành vi khi `inspect()` gán `inspection = nil` lúc `installedPath == nil` (`:301-304`).
- Ghi chú (`:102-109`): khi `isRemovedExternally`, hiện `copy("extension.detail.removed_note", mode: mode)` bằng `Theme.Font.caption()`, `Theme.Colors.mute`, `.fixedSize(horizontal: false, vertical: true)`.
- `actionButtons` (`:156-188`): `Reveal in Finder` và `Re-sign Extension` bị `.disabled(installedPath == nil)`.

---

### 2. Công thức `healthyCount` / `attentionCount` — **ACCEPT**

- `Sources/UserModeView.swift:1637-1645`:
  - `attentionCount`: `history.records.filter { !isRemoved($0) && health(of: $0) != .ok }.count` (`:1638`)
  - `healthyCount`: `history.records.filter { !isRemoved($0) && health(of: $0) == .ok }.count` (`:1644`)
- `summaryChips` (`Sources/UserModeView.swift:1312-1326`): giữ đúng 2 chip (xanh + vàng khi `attentionCount > 0`), không thêm chip thứ 3 cho `removed`, giữ cột 360 pt gọn và không đếm nhầm app đã xoá vào chip `"X ổn định"` hay `"X cần chú ý"`.

---

### 3. Copy 7 key mới × 4 biến thể chia đúng 3 file — **ACCEPT**

Kiểm tra trực tiếp JSON và chạy `python3 -I scripts/gen-copy.py --check` (`ok copy tables match the JSON (585 keys)`):
- `Resources/Localization/copy/copy-settings.json`:
  - `settings.extensions.row.removed` (`:272-281`) — đủ `standard/agent × en/vi`, khớp từng chữ với brief.
  - `settings.extensions.status.removed` (`:282-291`) — đủ 4 biến thể, khớp brief.
  - `extension.detail.removed_note` (`:292-301`) — đủ 4 biến thể, khớp brief.
- `Resources/Localization/copy/copy-main.json`:
  - `main.recent.removed_short` (`:492-501`) — đủ 4 biến thể, khớp brief.
- `Resources/Localization/copy/copy-sheets.json`:
  - `health.notify.removed.headline_one` (`:122-131`) — đủ 4 biến thể, khớp brief.
  - `health.notify.removed.headline_many` (`:132-141`) — đủ 4 biến thể với `%d`, khớp brief.
  - `health.notify.removed.body_one` (`:142-151`) — đủ 4 biến thể với `%@`, khớp brief.
- Kiểm tra toàn bộ 28 chuỗi (7 key × 4 biến thể): không có emoji, không có tên đối thủ (clean-room).

---

### 4. Notification tách ID `"extension-removed"` & `announcedKey` merge 1 pass — **ACCEPT**

- `Sources/Features/Health/ExtensionHealthMonitor.swift:474`: `static let extensionsRemovedID = "extension-removed"`, tách biệt khỏi `extensionsID = "extension-health"` (`:471`).
- `Sources/Features/Health/ExtensionHealthMonitor.swift:501-507`: `HealthNotifications.page(for:)` định tuyến `case extensionsID, extensionsRemovedID: return .extensions` (`:503`).
- `Sources/Features/Health/ExtensionHealthMonitor.swift:420-455` (`announce`):
  - Dòng `:424-425`: ghi `defaults.set(pairs.union(announced.intersection(heldPairs)).union(removedPairs).sorted(), forKey: Self.announcedKey)` — hợp nhất cả health pairs, held-back health pairs và `removedPairs` (`"\(id.uuidString):removed"`) trong **một lần ghi** duy nhất.
  - Dòng `:377-390` (`apply`): khi `foundRemoved == nil` (chỉ có health findings), `keptRemoved = removed.filter { live.contains($0) }` giữ nguyên tập `removed` trước khi gọi `announce`, nên quét lỗi sức khoẻ không xoá cặp `:removed`.
  - Dòng `:444-454`: 1 extension dùng `health.notify.removed.headline_one` + `health.notify.removed.body_one`; nhiều hơn 1 dùng `health.notify.removed.headline_many` + tối đa 3 tên + `menubar.deliveries.more` (`affected.count - 3`).
- `Tests/ExtensionHealthMonitorTests.swift:309-331` (`testAHealthScanKeepsTheRemovalPair`) ghim hợp đồng này bằng seam `defaults` riêng.

---

### 5. Deviations của Developer — Chấm từng mục `(a)–(f)`

- **(a) Activation observer đặt trong `ExtensionHealthMonitor.start(history:)` (`ExtensionHealthMonitor.swift:144-148`) thay vì `Sources/App.swift:222` — ACCEPT.**  
  Trong `Sources/App.swift:216-224`, `onReceive(NSApplication.didBecomeActiveNotification)` gắn trên `Window("Agent Duck", id: "main")` nên chỉ sống khi cửa sổ chính đang mở. Vì Agent Duck chạy ở chế độ menu-bar resident (`App.swift:256, 264`), đặt observer trong `ExtensionHealthMonitor.start(history:)` giúp mọi lần app kích hoạt lại đều gọi `scanOnActivation()` (`ExtensionHealthMonitor.swift:163-170`, throttle 10s, delay 0.5s), khớp phương án trong brief (`designer-261213-1927-removed-detection-brief.md:154`).
- **(b) Watcher mask gồm `[.write, .delete, .rename]` (`Sources/Features/Health/InstallFolderWatcher.swift:48`) — ACCEPT.**  
  Khớp bảng spec của brief (`:155`), phủ cả thao tác Finder Move to Trash (`rename`) lẫn xoá trực tiếp (`delete`/`unlink`). Event đi qua `folderChanged()` (`ExtensionHealthMonitor.swift:200-203`) bỏ qua khi `resignBusy` / `isRunning`, gom debounce `1.5s` (`watcherDelay` `:73`), đóng `fd` sạch trong `cancelHandler` (`InstallFolderWatcher.swift:51`), giới hạn 16 thư mục cha (`ExtensionHealthMonitor.swift:82, 194`).
- **(c) `folderIsUnreadable` (`ConversionHistory.swift:383`) và `announcedKey` (`ExtensionHealthMonitor.swift:59`) widen thành module-internal — ACCEPT.**  
  `ExtensionHealthMonitor.reportsAsRemoved` (`:294`) dùng lại `ConversionHistory.folderIsUnreadable(_:)` để giữ một định nghĩa duy nhất về thư mục không đọc được (không nhân bản logic), và `announcedKey` chỉ mở nội bộ module cho test trong `Tests/ExtensionHealthMonitorTests.swift`.
- **(d) Giữ key `settings.extensions.row.missing_app` (`Resources/Localization/copy/copy-settings.json:262-271`) không còn call site — ACCEPT.**  
  Đúng theo PM ruling: giữ lại trong bảng (585 keys) để xử lý làm cleanup candidate ở wave sau, call site duy nhất ở `SettingsView.swift:1027` đã chuyển sang `settings.extensions.row.removed`.
- **(e) `dueForUpdateCheck` yêu cầu app còn trên đĩa (`Sources/ExtensionUpdater.swift:316`) + ẩn `Check store` khi `!installed` (`Sources/SettingsView.swift:1039`) — ACCEPT.**  
  Hệ quả tất yếu khi không còn tự xoá record: nếu không chặn, lịch cập nhật hàng tuần hoặc nút kiểm tra store sẽ build và cài lại `.app` mà người dùng vừa tự xoá. Thay đổi này bảo vệ đúng ý đồ UX của wave 4 và nhất quán với việc ẩn `Re-sign` / `Reveal in Finder`.
- **(f) `pruneDeleted` → `recoverMoved` / `recoverMovedAsync` (`Sources/ConversionHistory.swift:332, 371`; `Sources/ConverterViewModel+Lifecycle.swift:17, 54`; `Sources/ExtensionUpdater.swift:341`) — ACCEPT.**  
  Đúng PM ruling: bỏ nhánh tự xoá record `gone`, giữ unreadable-folder guard và re-point khi app di chuyển sang install folder khác; phối hợp cùng xác nhận 2 nhịp `splitRemovedForConfirmation` (`ExtensionHealthMonitor.swift:339-347`) để app đang kéo giữa `~/Applications` và `/Applications` không bị gắn nhãn removed tạm thời.

**Các sai khác nhỏ khác so với brief (vẫn ACCEPT):**
1. **Xác nhận 2 nhịp cho `removed` (`ExtensionHealthMonitor.swift:55, 264-279, 339-347`):** Brief chỉ bắt buộc xác nhận 2 nhịp cho `.notRegistered` và đề xuất tránh false positive khi app đang di chuyển giữa install folders; Developer áp dụng cơ chế 2 nhịp song song (`splitRemovedForConfirmation`, chung `confirmDelay = 5s`, held-back không flicker nếu đã announced/visible). Đây là cải tiến an toàn hơn cho UX, không làm trễ trải nghiệm quá 5 giây và giữ nguyên hợp đồng cho `.notRegistered`.
2. **Đọc lại `FileManager.default.fileExists` trong helper UI `isRemoved(_ rec:)` (`UserModeView.swift:1577-1580`, `SettingsView.swift:930-933`):** Ngoài check `healthMonitor.removed.contains(rec.id)`, UI kiểm tra thêm file chưa có lại trên đĩa để khi người dùng convert lại, trạng thái "Đã gỡ ngoài app" biến mất ngay lập tức không phải chờ lượt quét sau. Hợp lý về UX.
3. **`SettingsView.rowSubtitle` dùng `if !installed` (`SettingsView.swift:1026-1028`):** Giữ nguyên nhánh `if !installed` có sẵn từ trước (chỉ thay key `missing_app` → `removed` đúng như brief §1.2 yêu cầu), trong khi `extensionTrailing` dùng `isRemoved(rec)`. Với lịch sử thực tế luôn có `installedPath`, hành vi khớp brief; chỉ lưu ý lý thuyết nếu từng có record `installedPath == nil` thì `rowSubtitle` vẫn sẽ hiện `"Không còn trên máy"` (nhưng không có pill `.removed`).
4. **Comment nội bộ tại `SettingsView.swift:1038`:** Câu comment ghi `"Convert again is the action the removed row offers."` trong khi menu dòng ở Settings chưa có nút Convert again (nút này nằm ở `RecentConversions` và thông điệp ở `ExtensionDetailSheet`). Chỉ là comment code, không ảnh hưởng UI hay doc.

---

### 6. Docs `71dedea4` — **ACCEPT**

Đối chiếu trực tiếp 5 file doc được sửa trong `71dedea4` với source thật:
- `docs/features/health.md`: mô tả đúng `ExtensionHealthMonitor.removed`, 3 đường phát hiện (`InstallFolderWatcher` 1.5s, `scanOnActivation` throttle 10s, timer 6h), xác nhận 2 nhịp, thông báo `extension-removed` (`:474`), cặp `id:removed` trong `extensionHealth.announced`, neo dòng (`:34, :136, :163, :223, :287, :354, :416, :459, :470`; `InstallFolderWatcher` `:12, :19, :34`), số lượng 15 file trong `Sources/Features/Health/`, 16 test trong `Tests/ExtensionHealthMonitorTests.swift` và đủ 7 copy key trong block kiểm chứng.
- `docs/features/main.md`: mục 12 (`:98-105`) mô tả chính xác `summaryChips` (`:1312`), `isRemoved` (`:1577`), dấu `minus.circle`, subtitle `"Đã gỡ ngoài app · <thời gian>"` (`main.recent.removed_short`), và neo ở `:151, :161`.
- `docs/user-guide/suc-khoe-ky-lai-go-cai.md`: mô tả đúng hành vi người dùng (`:27-42`), không khẳng định sai rằng Settings có nút riêng hay tự xoá record, giải thích đúng việc `ExtensionUpdater.dueForUpdateCheck` bỏ qua app đã xoá, và cập nhật đúng block kiểm chứng (`recoverMoved` `:332`, `removed` `:51`, `sed -n '486,500p' Sources/ConversionHistory.swift`, 7 key mới).
- `docs/features/extension-detail.md`: cập nhật đúng hành vi `isRemovedExternally` (`:46`), pill `.removed`, `app_path` giữ đường dẫn cũ màu `mute`, 4 dòng kỹ thuật giữ `"—"`, ghi chú `extension.detail.removed_note`, guard `installedPath == nil`, cùng bảng file (`:69, :73`) và block kiểm chứng (`:94-95, :106-107, :118`).
- `docs/features/setup.md`: cập nhật con số kiểm chứng từ 578 → `585 keys` ở `:151`, khớp `scripts/gen-copy.py --check`.

**Ghi chú nhỏ (pre-existing, không do `71dedea4` tạo ra, không chặn ship):**
- `docs/features/extension-detail.md:33-41` còn một số neo dòng cũ trong đoạn văn (`:91`, `:211`, `:35`, `:218`) trong khi bảng file và block kiểm chứng của cùng file đã được `71dedea4` cập nhật đúng (`:156`, `:293`, `:300`).
- `docs/user-guide/suc-khoe-ky-lai-go-cai.md:102, :119` còn hai neo dòng cũ từ các wave trước (`SettingsView.swift:1033` thực tế là `:561`; `ConverterViewModel+Lifecycle.swift:56-67` thực tế là `:99`).
