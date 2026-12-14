# Developer — wave 12: xử lý toàn bộ backlog pre-publish

- Ngày: 2026-12-14, giờ Asia/Saigon (bắt đầu 11:08)
- Work context: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`
- HEAD xuất phát: `2932f676` (đã push, cây sạch)
- Vai trò: Developer. Commit local, **không push**.
- Phạm vi: 7 mục P3 từ report deep-review, 3 mục Designer, 1 đề xuất UX "đợt sau"
  (B1), 1 ghi chú runbook (E1).

## Kết quả ngắn

Cả 11 mục đã xong, mỗi mục logic có test, 5 commit local. Gate cuối xanh
(số liệu ở mục TESTS). Không đụng `Engine/`, không đụng `CHANGELOG*`, không có
identifier đối thủ mới, copy mới đi đúng pipeline JSON → `gen-copy.py`
(593 → **595 key**).

| Mục | Nội dung | Commit |
|---|---|---|
| A2+A3 | Lót `Theme.Colors.surface` dưới chip origin và pill sức khoẻ | `55d82f50` |
| A1 | Retry dọn sạch thì announce xác nhận | `fe3e4554` |
| B1 | `add()` kết thúc removal khi app được cài lại; panel tự đóng | `ebb3d52a` |
| B2 | Prune marker giữ lại khi volume vắng | `ebb3d52a` |
| B3 | Mount point chết không tính là volume có mặt | `ebb3d52a` |
| D1 | `add()` trả record; `recordFinishedRun` xoá cờ theo id thật | `ebb3d52a` |
| C1 | Dossier + sheet xác nhận của cửa sổ chính tra theo id | `7fc8ade3` |
| C2 | Checklist chờ native list đã nạp | `7fc8ade3` |
| C3 | Checklist không hiện trong undo window | `7fc8ade3` |
| E1 | Runbook cổng test + flake LaunchServices | `8da5bf09` |
| — | Re-pin anchor docs bị dịch dòng | `a73b285d` |

## FINDINGS

### F-A1 — Nhánh "retry thành công" cần một câu, không phải một tiếng động

`retryAndPulse()` chỉ announce khi `remainingApps` không rỗng. Nhánh sạch
`guard !remainingApps.isEmpty else { return }` biến mất im lặng, trong khi chính
banner cũng rời màn hình ngay sau đó — người dùng VoiceOver mất cả âm thanh lẫn
hình ảnh xác nhận. Tôi tách câu nói thành `TrashFailureBanner.retryAnnouncement`
thuần (giống cách `UndoRemovalWindow.announcement` đang làm) để test được mà
không cần banner trên màn hình. Số app đã dọn tính bằng hiệu giữa danh sách
banner đang hiển thị và danh sách `retry()` trả về, theo path — không lấy
`apps.count - remaining.count`, vì `retryTrash()` quét cả entry đã dismiss
(entry đó không có trên banner).

**Hai key mới** (`settings.extensions.trash_failed.retried_one` / `.retried_many`),
đủ 4 biến thể standard/agent × en/vi, không emoji, đối xứng với cặp `title_one` /
`title_many`: "Moved %@ to the Trash" ↔ "Không chuyển được %@ vào Thùng rác".

### F-A2 — 4.35:1 đo lại đúng, và nó chỉ xảy ra trên nền glass

Chip `.appStore` dùng `accentBlueText` trên tint `accentBlue` 12%. Trên `surface`
và `canvas` cặp này qua AA; trên `surfaceCard` Dark (0x323237) — nền fallback của
card glass ở cửa sổ chính — nó xuống dưới 4.5:1. Test cũ chỉ ghim 3 nền
`surface`/`surfaceElevated`/`canvas`, nên lỗ hổng nằm đúng ở nền thứ tư mà test
không chạm. Lót `surface` dưới tint làm nền không còn phụ thuộc chỗ đặt: test
giờ ghim **một** nền opaque, cộng một source-guard đọc `OriginLabel` và
`ExtensionHealthPill` để chắc hai view thật sự vẽ nền trước tint.

### F-B1 — Cài lại trong 15 giây là chuyện thường, và hợp đồng cũ để lại hai hệ quả

Sau F1 (`b57091cb`) app không còn bị đưa vào Thùng rác, nhưng `pendingRemoval`
vẫn sống tới hết cửa sổ: panel vẫn đếm ngược "App sẽ bị xoá sau 15 giây" (câu
đã sai sự thật), và bản ghi `history.pendingRemoval` vẫn nằm trong
`UserDefaults` — thoát app trong 15 giây đó thì lần launch sau commit nó, đúng
nhánh mà F1 đã phải chặn. `add()` giờ gọi `finishPendingRemoval(at:)`: huỷ
`commitTask`, xoá pending, persist, `scan()`.

Panel đóng bằng một subscription vào `$pendingRemoval` (`dropFirst`, `sink`)
thay vì tự đếm giờ: `dismiss()` bỏ tham chiếu history **trước** rồi mới `close()`,
nên `close()`'s `commitPendingRemoval()` không thể chạm một removal mới vừa bắt
đầu trong khe giữa hai bước. Ở `close()` tôi cũng `pendingWatch = nil`.

Hệ quả lên hợp đồng F2: sau B1, "undo sau khi cài lại" **không còn pending để
undo**. Test `testUndoDoesNotRestoreARecordAFreshInstallReplaced` được viết lại
để pin hợp đồng mới (sau `add()`: `pendingRemoval == nil`, `undoRemoval() == nil`,
một hàng, không announce giả) — trước đây nó chỉ assert `undoRemoval() == nil`,
điều mà cả code cũ lẫn code mới đều thoả, nên nó không phân biệt được gì.

### F-B1b — Guard F1 vẫn cần, nhưng mất đường kích hoạt; tôi dựng lại đường đó

Guard trong `removeImmediately` ("đừng đưa app của một record đang sống vào
Thùng rác") sau B1 không còn đường đi qua undo window. Nó vẫn là防御 thật cho
đúng khe crash: `add()` persist pending removal rồi persist history ở hai lần
ghi khác nhau, nên chết giữa hai lần ghi để lại đúng trạng thái "removal đang
chờ một path mà một record đã sở hữu". Test mới
`testALaunchCommitLeavesTheAppALiveRecordOwns` dựng đúng trạng thái đó trong
`UserDefaults` + `history.json` rồi mở lại history, nên guard có test lại.
`testCommitLeavesTheAppAFreshInstallPutBack` (F1) được chỉnh: commit sau khi cài
lại giờ là no-op, và nó assert đúng như vậy thay vì assert `commit == true`.

### F-B2/F-B3 — Hai chỗ hỏi sai câu "app còn đó không", giờ hỏi chung một câu

`pruneUntrashedApps` + prune trong `init` dùng `fileExists` trần, còn
`reportsAsRemoved` tự viết một bản volume guard riêng (chỉ hỏi `/Volumes/X` có
tồn tại). Hai bản đó vừa lệch nhau vừa cùng sai một kiểu: mount point chết
(`/Volumes/X` tồn tại, rỗng) được tính là volume có mặt.

Tôi gom thành một predicate ở `ConversionHistory`:

- `appIsGoneFromDisk(_:volumesRoot:)` — app **đang có** thì không "gone"; app
  vắng mặt chỉ tính là gone khi volume của nó có mặt **và** folder chứa nó đọc
  được. `reportsAsRemoved` giờ chỉ là một lời gọi vào đây, nên Features và
  Conversion không thể lệch nhau nữa.
- `volumeIsAbsent(_:volumesRoot:)` — `/Volumes/<name>` không tồn tại, không phải
  folder, hoặc rỗng ⇒ volume vắng.

Đánh đổi đã cân: một volume vừa format xong (rỗng) bị coi là "vắng", nên app
trên đó **không** bị khai là đã rời đĩa. Hướng sai này là hướng an toàn — bỏ sót
một removal (hàng còn đó, người dùng vẫn Gỡ được) thay vì hoàn tác một removal
người dùng đã yêu cầu. `volumesRoot` là tham số có default `/Volumes`, và
`ConversionHistory.init` nhận nó như một dependency, nên test chơi được volume
vắng/mount point chết mà không cần ổ ngoài thật.

**Lỗi tôi tự gây ra và tự bắt:** bản đầu của predicate thiếu `fileExists` cho
chính app, nên với app **đang có** nó trả `true` và `pruneUntrashedApps` xoá
sạch marker — hai test cũ (`testTheSavedPathListIsReadBackWithAName`,
`testPruneKeepsTheMarker…`) đỏ ngay. Đã thêm guard đầu hàm; predicate giờ đúng
cho cả hai phía (có mặt / vắng mặt).

### F-C1 — "Tra theo id" ở Settings là hình dạng đúng, nhưng code tra bị lặp

Hai cửa sổ cùng một phép tra. Tôi đưa nó thành `ConversionHistory.record(id:)`
rồi cho cả Settings và cửa sổ chính dùng, thay vì chép lại `flatMap { id in
records.first { … } }` lần thứ ba. Nhờ vậy phép tra có unit test riêng
(`RecentListTests.testTheDossierShowsTheRecordAsItIsNow`: rebuild giữ nguyên id,
`record(id:)` trả version mới) thay vì chỉ có source-guard.

Tôi chuyển **cả** sheet xác nhận gỡ sang id, không chỉ dossier. Brief chỉ nói
dossier, nhưng sheet xác nhận cũng đang giữ snapshot `rec.name`: rebuild sau khi
bấm Gỡ sẽ hỏi "Gỡ X?" bằng tên cũ. Settings đã làm đúng cả hai từ trước, nên
đây là làm cho hai cửa sổ khớp nhau, không phải mở rộng phạm vi.

### F-C2/C3 — Một hàm thuần thay cho một biểu thức trong `body`

Điều kiện first-run cũ là một biểu thức 2 vế nằm thẳng trong `body`, nên muốn
test chỉ có cách đọc source. Tôi rút thành
`ConverterViewModel.showsFirstRunChecklist(records:nativeExtensions:nativeLoaded:removalPending:)`
— bốn đầu vào, không phụ thuộc SwiftUI — và view gọi nó qua một computed property
riêng. Cờ `nativeExtensionsLoaded` đặt sau `nativeExtensions = entries` trong
`refreshNativeExtensions`, nên nó nói đúng "đã đọc ít nhất một lần".

Nguồn của C3 là `pendingRemoval`, và B1 làm field đó **có nghĩa hơn**: giờ nó
chỉ tồn tại khi removal còn thật sự treo.

### F-D1 — `add()` trả record, và một guard đọc source cho call site

`recordFinishedRun` xoá cờ removed qua `history.records.first?.id`, đúng chỉ vì
`add()` chèn ở index 0. `add()` giờ `@discardableResult` trả `ConversionRecord`,
call site dùng `added.id`. Test:
`RecentListTests.testAFinishedRunClearsTheFlagOfTheRecordItAdded` đọc đúng vùng
code giữa `let added = self.history.add(` và `self.recordStat(outcome: .ok,` và
cấm chuỗi `records.first?.id` — nếu ai đổi thứ tự chèn hoặc quay lại index 0,
test đỏ.

### F-E1 — Flake LaunchServices: ghi vào chỗ sở hữu việc chạy gate

Trước wave này **không** có trang nào sở hữu "cách chạy cổng": `docs/runbook/`
chỉ có `engine.md` và `batch-test.md`, còn `scripts/test.sh` được nhắc rải rác
trong ADR/spec/feature docs. Tôi tạo `docs/runbook/test-gate.md` (ngắn: lệnh
chạy cổng, chạy hẹp một lớp, và mục "Flake đã biết: LaunchServices, retry
nguyên văn") và thêm một dòng vào bảng runbook của `docs/README.md`.

## TESTS

### Bảng red-green từng mục

| Mục | Test | Red-proof (mutate → đỏ) | Green |
|---|---|---|---|
| A1 | `TrashFailureSurfaceTests`: `testARetryThatClearsTheRestAnnouncesTheApps`, `…ClearsSeveralAppsCountsThem`, `…LeavesAnAppBehindReplaysTheWarning`, `…WithNothingOnEitherSideSaysNothing` | Hàm `retryAnnouncement` chưa tồn tại trước wave (compile), nên red-proof là chính phép so chuỗi với key mới | 4/4 xanh |
| A2/A3 | `ContrastTests`: `testOriginChipTextMeetsAAOnItsOpaqueGround`, `testPillsPaintAnOpaqueGroundUnderTheirTint` (+2 nhánh mới) | Source-guard đòi `.fill(Theme.Colors.surface)` đứng trước `tint.opacity(`; code cũ không có nền nên XCTUnwrap đỏ | 22/22 xanh |
| B1 | `RemovalUndoTests`: `testAReinstallAtTheRemovedPathEndsTheRemoval`, `testUndoDoesNotRestoreARecordAFreshInstallReplaced` (viết lại), `testThePanelClosesWhenTheRemovalItShowsIsCleared`, `testALaunchCommitLeavesTheAppALiveRecordOwns`; F1 `testCommitLeavesTheAppAFreshInstallPutBack` (chỉnh) | Tắt `finishPendingRemoval(at:)` → **3 failure** (pending còn, key còn trong defaults, commit vẫn true) | xanh |
| B2 | `TrashFailureSurfaceTests`: `testPruneKeepsTheMarkerWhileItsVolumeIsAway`, `testADeadMountPointKeepsTheMarker` | Trả prune về `fileExists` → **2 test, 4 failure** | xanh |
| B3 | `ExtensionHealthMonitorTests` (`…FlowTests`): `testAnUnmountedVolumeIsNotARemoval`, `testADeadMountPointIsNotARemoval`, `testAMountedVolumeWithoutTheAppIsARemoval`, `testAnUnreadableFolderIsNotARemoval` | Trả `reportsAsRemoved` về bản cũ → **2 failure** (unmounted + dead mount point) | 18/18 xanh |
| C1 | `RecentListTests`: `testTheDossierShowsTheRecordAsItIsNow`, `testTheDossierHasNothingToShowOnceTheRecordLeaves` | Phép tra là code mới (`record(id:)` chưa có trước wave) | 6/6 xanh |
| C2/C3 | `RecentListTests`: `testTheChecklistWaitsForTheNativeList`, `testTheChecklistStaysAwayWhileARemovalWaits`, `testARowOrANativeHostKeepsTheChecklistAway` | Trả predicate về `records.isEmpty && nativeExtensions.isEmpty` → **2 failure** đúng hai test | xanh |
| D1 | `RecentListTests.testAFinishedRunClearsTheFlagOfTheRecordItAdded` | Source-guard cấm `records.first?.id` trong vùng gọi `add` | xanh |
| E1 | Không có test (docs); `python3 -I scripts/check-docs-anchors` xanh | — | `638 anchors in 50 docs, 2 warning(s)` (2 warning `EnginePin.swift` là pre-existing) |

Lần chạy hẹp sau khi restore toàn bộ mutation:
`ContrastTests` + `TrashFailureSurfaceTests` + `RemovalUndoTests` + `RecentListTests`
+ `ExtensionHealthMonitorTests` + `ExtensionHealthMonitorFlowTests` —
**83 test + 18 test, 0 failure**, `** TEST SUCCEEDED **`.

### Gate cuối

| Lần chạy | Lệnh | Kết quả |
|---|---|---|
| Gate đầy đủ | `bash scripts/test.sh` (log `.build/wave12-fullgate.log`) | **1154 test, 0 failure**, `** TEST SUCCEEDED **`, 8 bước `ok`, `all green` |
| Engine | `cd Engine && swift test` (log `.build/wave12-engine.log`) | **371 test, 3 skip** (`CorpusTests`), **0 failure** |
| Copy | `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (595 keys)` |
| Docs anchors | `python3 -I scripts/check-docs-anchors` | `ok docs anchors hold (638 anchors in 50 docs, 2 warning(s))` |

Test mới: A1 4 + B2 2 + B3 4 + B1 3 + C1/C2/C3/D1 trong `RecentListTests` 6 = **19**
(1135 + 19 = 1154, khớp số gate báo; `ContrastTests` đổi tên một test, không đổi số lượng).

## OBJECTIONS

1. **Commit không tách được tuyệt đối "một mục một commit".** Brief cho phép
   "gộp nhóm nhỏ có ý", và tôi gộp ở đúng chỗ các mục dùng chung file: `50
   ConversionHistory.swift` mang B1, B2, C1 (phần tra theo id) và D1 trong cùng
   một commit; `UserModeView.swift` mang C1, C2, C3 trong một commit. Tách nhỏ
   hơn cần stage từng hunk, mà staging từng phần một file Swift đã sửa nhiều
   vùng thì dễ tạo commit trung gian không build được — tôi chọn commit xanh
   hơn là commit chia nhỏ nhưng đỏ. **Lưu ý:** tôi verify **cây cuối** bằng gate
   đầy đủ, không chạy gate riêng cho từng commit trung gian; commit `ebb3d52a`
   là một tập con của cây đã xanh (trừ `UserModeView` còn ở bản HEAD), và
   `TrashFailureSurfaceTests` trong commit đó được giữ ở dạng trỏ về điều kiện
   cũ để không đỏ trước C2/C3.
2. **B3: "mount point chết" tôi nhận diện bằng "folder rỗng", không bằng
   `mountedVolumeURLs`.** `FileManager.mountedVolumeURLs` là nguồn chính xác
   hơn nhưng là trạng thái process-wide, không tiêm được vào test (cùng lý do
   `ExtensionHealthMonitor` là singleton không test được). Hệ quả: một volume
   vừa format rỗng bị coi là "vắng" → app trên đó không bị khai là rời đĩa. Đây
   là hướng an toàn (không hoàn tác removal của người dùng), nhưng nếu PM muốn
   đúng tuyệt đối thì cần thêm seam cho danh sách volume đã mount.
3. **C3 hiện "empty state thường", và câu đó không hoàn toàn đúng ngữ cảnh.**
   Brief chỉ định vậy, tôi làm đúng vậy: khi removal đang chờ, nhánh else hiện
   `search.extensions.filtered_empty` = "No extension in this group." /
   "Không có extension nào trong nhóm này." Câu này nói về **nhóm origin**, mà
   lúc đó không có nhóm nào bị lọc — người dùng vừa gỡ extension cuối. Tôi không
   thêm key mới vì brief chốt "empty state thường", nhưng đề nghị Designer/PM
   xem: hoặc một câu riêng cho "đang chờ hoàn tác", hoặc im lặng hoàn toàn (panel
   undo + banner đã nói). Đây là chỗ duy nhất trong wave mà tôi thấy câu chữ
   chưa thật.
4. **A1: câu announce thành công dùng số app **trên banner**, không phải số app
   `retryTrash()` thật sự dọn.** `retryTrash()` quét cả entry đã dismiss (banner
   không hiện chúng). Nếu một entry dismissed cũng được dọn trong cùng lượt,
   người dùng nghe "đã chuyển 2 extension" khi banner chỉ có 1 dòng. Tôi chọn
   đếm theo cái người dùng thấy, vì câu nói đi kèm banner đang hiển thị. Nếu PM
   muốn đếm tổng thật thì phải đổi hợp đồng `retry()` trả về cả hai danh sách.
5. **Anchor docs: tôi chỉ re-pin những anchor mà chính wave này làm dịch, không
   quét cả bộ.** 20 anchor trong 5 file (`extension-detail`, `health`, `resign`,
   `user-guide/suc-khoe-ky-lai-go-cai`, và số key 595 ở 6 file feature). Còn
   ~50 anchor trỏ vào `UserModeView.swift` mà tôi **không** re-pin: chúng đã
   lệch từ các wave trước (gate chỉ kiểm "số dòng có tồn tại", không kiểm nội
   dung), và quét cả bộ là một sweep riêng, không phải việc của wave này.

Status: DONE_WITH_CONCERNS
Summary: Đã xử lý đủ 11 mục backlog (A1–A3, B1–B3, C1–C3, D1, E1) với 19 test mới, 5 commit local không push; gate đầy đủ và engine suite xanh, copy 595 key, docs anchors xanh.
Concerns/Blockers: Commit gộp theo file chứ không tách tuyệt đối một mục một commit (objection 1); C3 hiện câu empty state "trong nhóm này" chưa đúng ngữ cảnh gỡ extension (objection 3); nhận diện mount point chết bằng "folder rỗng" là heuristic an toàn chứ không tuyệt đối (objection 2); ~50 anchor `UserModeView` đã lệch từ trước, không re-pin.
