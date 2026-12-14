# Designer UI Audit — Wave 12 (Backlog Resolution)

- **Ngày:** 2026-12-14 11:27 (Asia/Saigon)
- **Work context:** `/Users/merlindumbledore/Projects/Vibeduck`, nhánh `main`, HEAD `a73b285d` (diff `2932f676..HEAD`, 6 commits: `55d82f50`, `fe3e4554`, `ebb3d52a`, `7fc8ade3`, `8da5bf09`, `a73b285d`)
- **Tham chiếu:** [developer-261214-1108-wave12.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-1108-wave12.md), [designer-261214-1016-prepub-ui-audit.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-1016-prepub-ui-audit.md), [Theme.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift), [Tokens.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift), [Components.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift), [Motion.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift)
- **Vai trò:** Designer — **READ-ONLY tuyệt đối** với code (không sửa code, không commit, không push).
- **Giới hạn kiểm chứng:** Audit trực tiếp từ diff `git show`, mã nguồn SwiftUI/AppKit, bảng JSON copy, và tính toán sRGB WCAG trên token thật (`LightHex` / `DarkHex`); không khởi chạy GUI chụp screenshot runtime.

---

## Tóm tắt & Verdict

| # | Vùng kiểm tra | Commit | Verdict | Ghi chú chính |
|---|---|---|---|---|
| 1 | **A2** — `OriginLabel` chip `.appStore` lót `Theme.Colors.surface` | `55d82f50` | **PASS** | Đúng spec `StatusPill`, giữ nguyên padding/height; AA đạt **5.94:1** (Light) / **5.38:1** (Dark) và được khoá bằng `ContrastTests` + source-guard. |
| 2 | **A3** — `ExtensionHealthPill` lót `surface` | `55d82f50` | **PASS** | Phòng thủ giống hệt `StatusPill`; trên `SettingsCard` (`surface`) giữ nguyên pixel 100%. |
| 3 | **A1** — Retry dọn sạch announce | `fe3e4554` | **PASS** | 2 key × 4 biến thể đúng giọng Standard/Agent, đối xứng `title_one`/`title_many`; chỉ announce xác nhận khi `remaining.isEmpty && !cleared.isEmpty`. |
| 4 | **B1** — `add()` kết thúc removal + `UndoRemovalWindow` tự đóng | `ebb3d52a` | **PASS** | Đóng bằng `super.close()` đồng nhất với `undo()` và timer 15s (không motion tự chế, không vi phạm Reduce Motion, không announce giả). |
| 5 | **B2/B3** — Removal honest về đĩa | `ebb3d52a` | **PASS** | Thuần logic disk/mount, không phát sinh log/copy hay UI regression. |
| 6 | **C1** — Sheet cửa sổ chính tra theo `id` | `7fc8ade3`, `ebb3d52a` | **PASS** | `selectedID` + `pendingRemovalID` dùng `history.record(id:)` khớp 100% `SettingsView`; không đổi look. |
| 7 | **C2** — Checklist gate cờ native đã nạp | `7fc8ade3` | **MINOR** | `firstRunChecklist` hết nháy khi có native extension; nhưng trước khi `nativeExtensionsLoaded` thành `true`, nhánh `else` vẫn thoáng hiện `summary + searchRow + "No extension in this group."`. |
| 8 | **C3** — `pendingRemoval` chặn nhánh first-run + **RULING** | `7fc8ade3` | **MINOR** | Đã chặn đúng `firstRunChecklist`; **RULING chọn hướng (a)**: thêm key `search.extensions.removal_pending` (4 biến thể) cho slot `emptyListCopy` thay vì hiện `"No extension in this group."`. |
| 9 | **D1** — `add()` trả record | `ebb3d52a` | **PASS** | Plumbing thuần (`clearRemoved(added.id)`), không chạm UI. |
| 10 | **E1** + re-anchor docs | `8da5bf09`, `a73b285d` | **PASS** | `docs/runbook/test-gate.md` đúng giọng/format runbook hiện có; 20 anchor và số key `595` khớp. |

**Verdict tổng thể wave 12:** **SHIP WITH FIXES**
- Các fix nền tảng (Contrast A2/A3, VoiceOver A1, B1–B3, C1, D1, E1) đều sạch, tuân thủ token gốc và đạt clean-room (`0` dòng thêm chứa tên đối thủ trong `Sources/`, `Tests/`, `Resources/`).
- Cần chốt 1 fix copy theo **RULING C3 (hướng a)** trước khi ship (và khuyến nghị gộp xử lý nhẹ nhánh pre-load **C2** ở cùng `UserModeView.swift:1026-1039` để không hiện `"No extension in this group."` lúc vừa mở app).

---

## Chi tiết chấm từng vùng

### 1. A2 — `OriginLabel` chip `.appStore` lót `Theme.Colors.surface` (`55d82f50`) — **PASS**

- **Đúng spec & giữ layout:** [OriginLabel.swift:83-95](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/OriginLabel.swift#L83-L95) giữ nguyên `.padding(.horizontal, Theme.Space.sm)`, `.frame(height: 18)` và `.fixedSize()`, chỉ thay nền thành:
  ```swift
  Capsule()
      .fill(Theme.Colors.surface)
      .overlay(Capsule().fill(tint.opacity(0.12)))
  ```
  Khớp đúng cấu trúc `StatusPill` tại [Components.swift:71-75](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L71-L75), không đổi kích thước hay padding của chip.
- **Contrast & `ContrastTests`:**
  - Vì `Capsule().fill(Theme.Colors.surface)` là nền đặc (`alpha = 1`), màu nền thực tế dưới `tint.opacity(0.12)` luôn là `Theme.Colors.surface` bất kể chip nằm trên list row (`surface`), queue panel (`surfaceElevated`), sheet (`canvas`) hay glass card của cửa sổ chính (`surfaceCard`).
  - Kiểm tra sRGB WCAG cho `.appStore` (`accentBlueText` trên 12% `accentBlue` phủ `surface`):
    - **Light** (`0x0A57B0` trên 12% `0x0A6FD8` phủ `0xFFFFFF`): **5.94:1** (≥ 4.5:1).
    - **Dark** (`0x64A8FF` trên 12% `0x4A9BFF` phủ `0x222225`): **5.38:1** (≥ 4.5:1, khắc phục mức **4.35:1** trên `surfaceCard` `0x323237` trước đây).
  - [ContrastTests.swift:179-195](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L179-L195) (`testOriginChipTextMeetsAAOnItsOpaqueGround`) ghim đủ 4 cặp chip (`own`, `converted`, `appStore`, `native`) trên `scheme.surface` qua cả 2 scheme `light` và `dark`, và `testPillsPaintAnOpaqueGroundUnderTheirTint` ([ContrastTests.swift:394-403](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L394-L403)) khoá source-guard bắt buộc `.fill(Theme.Colors.surface)` đứng trước `tint.opacity(`.

---

### 2. A3 — `ExtensionHealthPill` lót `surface` (`55d82f50`) — **PASS**

- **Phòng thủ & không đổi look hiện tại:** [HealthBanner.swift:163-173](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L163-L173) giữ nguyên `.padding(.horizontal, Theme.Space.sm)`, `.frame(height: 20)`, `.fixedSize()` và lót `Capsule().fill(Theme.Colors.surface).overlay(Capsule().fill(tint.opacity(0.15)))` giống hệt `StatusPill` ([Components.swift:71-75](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L71-L75)).
- Trên `SettingsCard` (nền mặc định `Theme.Colors.surface`), việc vẽ `surface` trước `tint.opacity(0.15)` cho kết quả hiển thị giống hệt 100% trước đó; đồng thời [ContrastTests.swift:130-146, 405-414](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L405-L414) ghim cả toán học AA trên `surface` (Light/Dark) lẫn source-guard.

---

### 3. A1 — Retry dọn sạch announce (`fe3e4554`) — **PASS**

- **Copy 2 key × 4 biến thể:** Hai key mới đặt ở [copy-settings.json:1178-1197](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L1178-L1197) (cùng cụm `settings.extensions.trash_failed.*`, không có file `copy-health.json` riêng):
  - `settings.extensions.trash_failed.retried_one`:
    - Standard `en`: `"Moved %@ to the Trash"` / `vi`: `"Đã chuyển %@ vào Thùng rác"`
    - Agent `en`: `"Swept %@ off the base"` / `vi`: `"Đã dọn %@ khỏi căn cứ"`
  - `settings.extensions.trash_failed.retried_many`:
    - Standard `en`: `"Moved %d extensions to the Trash"` / `vi`: `"Đã chuyển %d extension vào Thùng rác"`
    - Agent `en`: `"Swept %d crates off the base"` / `vi`: `"Đã dọn %d thùng hàng khỏi căn cứ"`
  - Giọng văn chuẩn xác ở cả 2 mode: không emoji, từ vựng Agent nhất quán với cụm `settings.extensions.trash_failed.*` (`Swept` ↔ `Retry Sweep`, `crates`/`base` ↔ `thùng hàng`/`căn cứ`), và đối xứng 1-1 với `title_one` / `title_many` (`:1158-1177`).
- **Tính đối xứng VoiceOver:** [TrashFailureBanner.swift:95-123](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift#L95-L123):
  - Nếu `!remaining.isEmpty`: chỉ phát lại warning (`title_one` / `title_many`) theo danh sách `remaining` thật, không phát `retried_*` (đã khoá bằng `testARetryThatLeavesAnAppBehindReplaysTheWarning`).
  - Chỉ khi `remaining.isEmpty && !cleared.isEmpty` mới phát `retried_one` / `retried_many`; và khi cả hai rỗng thì trả `""` (`Announcer.say` ở [Components.swift:105](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L105) tự bỏ qua chuỗi rỗng).
  - Đếm `cleared` theo danh sách đang hiển thị trên banner (`apps`) khớp với nhận thức người dùng đang tương tác với banner đó (đồng thuận với Objection #4 của Developer).

---

### 4. B1 — `add()` kết thúc removal + `UndoRemovalWindow` tự đóng (`ebb3d52a`) — **PASS**

- **Đường đóng panel & Motion:**
  - [ConversionHistory.swift:184, 592-600](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L592-L600): `add(...)` gọi `finishPendingRemoval(at:)` huỷ `commitTask`, đặt `pendingRemoval = nil`, persist và `scan()`.
  - [UndoRemovalWindow.swift:96-101, 135-149](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L135-L149): theo dõi `history?.$pendingRemoval.dropFirst()` và gọi `dismiss()`, trong đó đặt `history = nil` trước rồi gọi `close()` (`super.close()`).
  - `UndoRemovalWindow` là borderless `NSPanel` vốn mở bằng `orderFrontRegardless()` (`:87`) và đóng tức thời bằng `super.close()` ở cả nút Undo (`:129`) lẫn timer 15s (`:106`). Việc `dismiss()` dùng `close()` đồng nhất với hai đường đóng sẵn có, **không dùng motion tự chế** và **không vi phạm Reduce Motion**.
- **Không announce giả:** Cả `finishPendingRemoval(at:)`, `dismiss()` lẫn `close()` đều không gọi `Announcer.say(...)`; nút `undo()` ([UndoRemovalWindow.swift:126-128](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/ExtensionDetail/UndoRemovalWindow.swift#L126-L128)) chỉ announce `undo.removal.undone` khi `history?.undoRemoval()` trả về tên thật.

---

### 5. B2/B3 — Removal honest về đĩa (`ebb3d52a`) — **PASS**

- [ConversionHistory.swift:127-165, 486-512, 673-689](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L486-L512) và [ExtensionHealthMonitor.swift:346-348](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ExtensionHealthMonitor.swift#L346-L348) chỉ thay đổi logic kiểm tra ổ đĩa/mount point (`appIsGoneFromDisk`, `volumeIsAbsent`, `reportsAsRemoved`, `pruneUntrashedApps`).
- Không thêm copy, không thêm log lộ ra UI, không có regression giao diện (trái lại, tránh được việc row trên ổ ngoài hoặc mount point chết bị gắn pill `.removed` nhầm).

---

### 6. C1 — Sheet cửa sổ chính tra theo `id` (`7fc8ade3`, `ebb3d52a`) — **PASS**

- [UserModeView.swift:984-991, 1076-1128, 1569, 1648](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1076-L1128) đổi cả `selected` (dossier) và `pendingRemoval` (sheet xác nhận gỡ) sang `selectedID` / `pendingRemovalID` tra qua `history.record(id:)` ([ConversionHistory.swift:238-241](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L238-L241)), khớp mẫu với [SettingsView.swift:149-166, 1175-1181](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L149-L166).
- Giữ nguyên cấu trúc `.background(Color.clear.sheet(...))` cho sheet xác nhận thứ hai, không thay đổi look/layout/transition của hai sheet.

---

### 7. C2 — Checklist gate cờ native đã nạp (`7fc8ade3`) — **MINOR**

- **Logic xuất hiện:** [ConverterViewModel+Lifecycle.swift:73, 82-87](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Lifecycle.swift#L82-L87) và [UserModeView.swift:1026-1039, 1102-1107](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1026-L1039): `firstRunChecklist` chỉ hiện khi `records.isEmpty && nativeExtensions.isEmpty && nativeLoaded && !removalPending`. Khi máy có native Safari extension, `firstRunChecklist` không còn nháy lên rồi biến mất sau scan đầu.
- **Finding MINOR (trạng thái trước khi nạp xong):** Khi `history.records.isEmpty` và `!vm.nativeExtensionsLoaded` (trong lúc chuỗi `recoverMovedAsync` → `ExtensionRecovery.run` → `refreshNativeExtensions` ở `onLaunch()` chưa xong), `showsFirstRunChecklist` trả `false`, nên `RecentConversions` rơi vào nhánh `else` ([UserModeView.swift:1028-1039](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1028-L1039)) và render:
  1. `summary` (chip `"0 healthy"`),
  2. `searchRow` (ô tìm kiếm + `OriginFilterBar` toàn số `0` + toggle `Needs attention`),
  3. `emptyListCopy` (`"No extension in this group."` / `"Không có extension nào trong nhóm này."`).
  Ngay sau khi scan xong, màn hình nhảy sang `firstRunChecklist` (máy trống) hoặc danh sách native (máy có native). Tức là `firstRunChecklist` hết flash nhưng **nhánh `else` lại làm flash bộ chrome filter + câu empty state sai ngữ cảnh trước khi nạp xong**.
- **Đề xuất:** Khi `history.records.isEmpty && !vm.nativeExtensionsLoaded` (và `vm.nativeExtensions.isEmpty`), không rơi vào `summary + searchRow + emptyListCopy` — giữ khoảng trống yên tĩnh (hoặc `Spacer(minLength: 0)`) cho tới khi `nativeExtensionsLoaded` bật `true`.

---

### 8. C3 — `pendingRemoval` chặn nhánh first-run (`7fc8ade3`) + RULING — **MINOR**

- **Hiện trạng:** [ConverterViewModel+Lifecycle.swift:86](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Lifecycle.swift#L86) đặt `!removalPending` nên khi gỡ extension cuối cùng, `firstRunChecklist` không bật lên sai lúc. Tuy nhiên nhánh `else` ([UserModeView.swift:1031-1038](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1031-L1038)) gọi `emptyListCopy` → `ExtensionListFilter.emptyReason(query:onlyProblems:)` ([ExtensionListFilter.swift:91-94](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/ExtensionListFilter.swift#L91-L94)), trả về `.filteredOut` = `"No extension in this group."` / `"Không có extension nào trong nhóm này."` dù không có bộ lọc nhóm nào đang bật.

#### RULING Designer cho C3

**Quyết định:** Chọn **hướng (a) — câu riêng cho trạng thái đang chờ hoàn tác** (không chọn im lặng hẳn).

- **Lý do thiết kế:**
  1. Card `RecentConversions` rộng `360pt` chiếm nửa cửa sổ chính, còn `UndoRemovalWindow` nổi tận mép dưới màn hình (`bottomInset = 80`). Nếu bỏ trống hoàn toàn phần thân dưới `searchRow` (hoặc dưới `header`) suốt 15 giây, cửa sổ chính trông như bị khuyết/chưa render và người dùng VoiceOver điều hướng bên trong cửa sổ chính không nhận được giải thích tại sao danh sách bằng 0.
  2. Đặt một câu ngắn trung thực ngay trong slot `emptyListCopy` hiện hữu giữ nguyên bố cục card, không lặp lại bộ đếm `"15 seconds"` hay tên extension của `UndoRemovalWindow`, và chuyển tiếp tự nhiên sang `firstRunChecklist` khi hết cửa sổ undo.

- **Spec đầy đủ cho Developer/PM:**
  1. **Copy key mới** (đặt trong [copy-search.json](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-search.json) cạnh `search.extensions.filtered_empty`, rồi chạy `python3 -I scripts/gen-copy.py`):
     ```json
     "search.extensions.removal_pending": {
       "standard": {
         "en": "Extension removed. You can still undo.",
         "vi": "Đã gỡ extension. Bạn vẫn có thể hoàn tác."
       },
       "agent": {
         "en": "Crate cleared. You can still take it back.",
         "vi": "Đã dọn thùng hàng. Bạn vẫn có thể lấy lại."
       }
     }
     ```
     *(Kiểm giọng: Agent khớp trực tiếp với `undo.removal.action` `"Take It Back"` / `"Lấy lại"` và `"Crate"` / `"thùng hàng"` trong `copy-search.json`; không emoji, không hardcode số giây.)*
  2. **Điều kiện hiển thị:**
     - Chỉ hiện tại `RecentConversions` ([UserModeView.swift:1034](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1034)) trong slot `emptyListCopy` hiện có (`Theme.Font.caption()`, `Theme.Colors.mute`, `.fixedSize(horizontal: false, vertical: true)`, `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)`).
     - Điều kiện trong `ExtensionListFilter.EmptyListReason` / `emptyReason(query:onlyProblems:removalPending:)` (với `removalPending: Bool = false`):
       1. Nếu `query` sau khi trim khác rỗng → `.query(query)` (`search.extensions.empty`)
       2. Ngược lại nếu `onlyProblems` → `.noProblems` (`search.extensions.none_flagged`)
       3. Ngược lại nếu `removalPending` (tức `history.pendingRemoval != nil && history.records.isEmpty && vm.nativeExtensions.isEmpty`, vì `originFilter` không có dữ liệu nào để lọc) → `.removalPending` (`search.extensions.removal_pending`)
       4. Ngược lại → `.filteredOut` (`search.extensions.filtered_empty`).
     - *(Lưu ý: `SettingsView.swift:667` hiện vẫn kiểm `history.records.isEmpty && vm.nativeExtensions.isEmpty` để hiện `settings.extensions.list.empty` — giữ nguyên, không cần đổi Settings.)*

---

### 9. D1 — `add()` trả record (`ebb3d52a`) — **PASS**

- [ConversionHistory.swift:175-182, 232](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L175-L182) thêm `@discardableResult -> ConversionRecord`; [ConverterViewModel.swift:567-587](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift#L567-L587) nhận `added` và gọi `ExtensionHealthMonitor.shared.clearRemoved(added.id)`.
- Plumbing thuần, không tác động UI.

---

### 10. E1 + re-anchor docs (`8da5bf09`, `a73b285d`) — **PASS**

- [test-gate.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/runbook/test-gate.md) và dòng mới trong [docs/README.md:78](file:///Users/merlindumbledore/Projects/Vibeduck/docs/README.md#L78): cấu trúc `# Runbook — ...`, câu dẫn `"Dùng khi cần..."`, khối lệnh với comment căn cột, và mục `## Flake đã biết` khớp chuẩn giọng văn và bố cục của [engine.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/runbook/engine.md) và [batch-test.md](file:///Users/merlindumbledore/Projects/Vibeduck/docs/runbook/batch-test.md).
- Commit `a73b285d` cập nhật anchor dòng trong 4 tài liệu và số key `595` trong 6 tài liệu feature; không đụng surface UI.

---

Status: DONE_WITH_CONCERNS
Summary: Wave 12 đạt chất lượng tốt ở các fix Contrast A2/A3, VoiceOver A1, B1–B3, C1, D1, E1 và sạch clean-room, nên verdict tổng thể là **SHIP WITH FIXES**: cần áp dụng **RULING C3 (hướng a)** thêm key `search.extensions.removal_pending` (4 biến thể) thay cho `"No extension in this group."` lúc vừa gỡ extension cuối.
Concerns/Blockers: (1) C3 đang hiển thị `"No extension in this group."` sai ngữ cảnh khi `history.pendingRemoval != nil` làm trống danh sách — đã có spec đầy đủ cho hướng (a); (2) C2 (MINOR): trong khoảnh khắc `!vm.nativeExtensionsLoaded` khi `history.records.isEmpty`, nhánh `else` tại [UserModeView.swift:1028-1039](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1028-L1039) vẫn thoáng hiện `summary + searchRow + "No extension in this group."` trước khi đổi sang `firstRunChecklist` hoặc danh sách native.
