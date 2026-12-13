# QC audit — wave 5 "uninstall-app-delete"

Ngày: 2026-12-13 20:30 (Asia/Saigon). Vai trò: QC, read-only tuyệt đối (chỉ ghi duy nhất file report này). Branch main, HEAD d9478efd. Đối tượng: c1ff40d5 (fix + 4 test + 3 docs + developer report) và d9478efd (1 test của PM), kể từ a4f2f406.

Mọi khẳng định dưới đây được kiểm lại bằng lệnh đọc-only của chính tôi (git show/diff, grep, sed, `python3 -I scripts/gen-copy.py --check`); không chạy `scripts/test.sh` theo ràng buộc — Tester đã chạy full suite ở đúng HEAD này.

## 1. Mục săn bug 1-8

### 1. Seam `ExtensionUpdater.trash` và volume không hỗ trợ Trash — AN TOÀN

- `ExtensionUpdater.trash` là `static var` (:212) mặc định trỏ `moveToTrash` (:215-219, `FileManager.trashItem`). Đúng 2 consumer trong production: `discardArchivedSource` (`Sources/ExtensionUpdater.swift:203`) và `removeImmediately` (`Sources/ConversionHistory.swift:500`) — grep xác nhận không còn caller nào khác ngoài `Tests/FakeTrash.swift`.
- Inject của test (`FakeTrash.install`/`restore`) chỉ gán trong setUp/tearDown của `RemovalUndoTests`, và `tearDownWithError` luôn chạy nên luôn restore về `moveToTrash`; không ảnh hưởng production.
- Volume không có Trash (network): `trashItem` ném lỗi thuộc họ `NSFeatureUnsupportedError`; nay được bắt ở `ConversionHistory.swift:499-503` và ghi qua `logStorageError` (`Sources/Core/HistoryStore.swift:5`), app ở lại thư mục cài nhưng **có log**, không còn nuốt im lặng. `try? FileManager.default.removeItem(atPath: appPath)` đã biến mất hoàn toàn khỏi `Sources/` (grep sweep). Hành vi mới được hiểu và ghi nhận đúng như PM ruling.

### 2. Race cửa sổ undo với `ExtensionRecovery.run` — FINDING (mức thấp)

- Đường launch an toàn: `ConversionHistory.init` commit pending removal ngay khi khởi tạo (`Sources/ConversionHistory.swift:130-132`) trước cả `onLaunch` (`Sources/ConverterViewModel+Lifecycle.swift:18-20`), nên app đã vào Trash trước khi recovery chạy — không adopt được.
- Race chỉ còn ở đường refresh trong app: `remove()` đưa record ra khỏi `records` nhưng `.app` còn nguyên trên đĩa suốt 15s (`:406-421`). Nếu người dùng bấm refresh trong cửa sổ này, `refreshExtensions()` (`:55-64`) chạy `ExtensionRecovery.run` → `adopt` (`Sources/ConversionHistory.swift:198-234`) chỉ kiểm `known` theo `records` hiện tại, không kiểm `pendingRemoval`, nên `.app` bị adopt thành record mới (recovered, id mới). Khi cửa sổ đóng, `commitPendingRemoval` → `removeImmediately` chỉ xoá record cũ theo id và trash `.app`; record mới trỏ tới path đã vào Trash → health scan báo "removed" cho một app vừa được gỡ, và record mới không có bản lưu nguồn (`recoveredSourcePath`) nên không rebuild được.
- Không crash, không sai dữ liệu; chỉ là trạng thái hiển thị lạ trong một cửa sổ hẹp (refresh tay trong 15s). Đây là biến thể của risk R4 (orphan re-adopt) nhưng ở chiều ngược lại (adopt trước khi trash). Đề xuất gộp vào wave sau: `ExtensionRecovery.run`/`adopt` bỏ qua app có path trùng `pendingRemoval.record.installedPath`.

### 3. Interplay wave 4 (watcher / scan / recoverMoved) — AN TOÀN

- Sau khi `.app` vào Trash, `InstallFolderWatcher` báo rename/delete → `folderChanged()` (`ExtensionHealthMonitor.swift:200-203`) → `scanSoon` → `scan()`. Record đã ra khỏi `records` từ trước (cả `remove()` ở `:417` lẫn `removeImmediately` ở `:491`), nên không nằm trong `missing`; thêm nữa `apply()` lọc mọi finding theo `live` = id các record hiện có (`:361-363`). Không sinh notification "removed" sai.
- `recoverMoved` (`:332-364`) chỉ xét các record còn trong list; path đã vào Trash nằm ngoài install folders nên `scan`/`adopt` không đọc được. `recoverMoved` không đụng path đã trash. An toàn.

### 4. Thứ tự trong `removeImmediately` khi trash fail — AN TOÀN (đã log)

- Thứ tự: discard source → removeIcon → removeAll → persist (`:489-492`) → scan (`:493`) → trash `.app` (`:499-503`). Nếu trash fail sau khi persist: record đã mất khỏi list và disk, app còn nguyên ở thư mục cài — đúng triệu chứng cũ nhưng nay có log ở `:502`, và hệ quả re-adopt đã được ghi nhận ở R4. Không còn trạng thái lệch nào không được log bù.

### 5. `removeByStoreId` gọi thẳng `removeImmediately` — AN TOÀN

- `removeByStoreId` (`:531-535`) lặp `removeImmediately` cho từng match, không qua cửa sổ undo (đúng thiết kế trang store). Với trash mới: mỗi app riêng path được trash; trường hợp biên hai record trỏ cùng một path thì cú trash thứ hai fail và được log ở `:502`, không crash. Ổn trên mọi matches.

### 6. Test của PM `testUndoKeepsTheInstalledAppOnDisk` — ĐỦ, không khe hổng

- `Tests/RemovalUndoTests.swift:187-200`: assert record quay lại (`records.first?.id`), `.app` còn trên đĩa (`fileExists`), và không có mục `.app` nào trong fake trash. Ba assert này phủ đúng hợp đồng "undo giữ app". Các assert còn lại (vị trí index cũ, `pendingRemoval` nil) đã được test khác phủ (`testUndoPutsTheRecordBackAtItsOldIndex`, `testUndoClearsTheWaitingRemoval`) nên không phải khe hổng. Suite hiện có 20 test (grep `func test`), khớp con số của Tester.

### 7. Docs — AN TOÀN, không còn sót

- Anchor kiểm lại bằng lệnh của tôi: `remove` `:406`, `undoRemoval` `:425`, `commitPendingRemoval` `:440`, `removeImmediately` `:488` — đều khớp `docs/features/extension-detail.md` và `docs/user-guide/suc-khoe-ky-lai-go-cai.md`. Block `sed -n '479,504p'` và `sed -n '488,504p'` in ra đúng comment + do/catch gọi `ExtensionUpdater.trash`. `docs/architecture/migration.md` ô uninstall ghi "đưa `.app` vào Thùng rác".
- `python3 -I scripts/gen-copy.py --check` → exit 0, "ok copy tables match the JSON (585 keys)" — 585 key không đổi, khớp R2.
- Sweep toàn `docs/` và `plans/`: không còn câu "xoá trực tiếp"/"xoá vĩnh viễn" nào cho đường uninstall `.app` trong docs (các match còn lại nằm trong plans/reports cũ là bản ghi lịch sử, đúng vai trò stateful record, không phải evergreen docs).
- Copy `undo.removal.hint` ("App và đăng ký Safari sẽ bị xoá sau 15 giây", `Resources/Localization/copy/copy-undo.json`) nói "xoá" theo nghĩa macOS (Move to Trash), không hứa "xoá vĩnh viễn" — không mâu thuẫn với R1.

### 8. Re-confirm độc lập report Developer 2010 + Tester 2020 — XÁC NHẬN

- Đã tự kiểm lại: không còn `try? removeItem(atPath: appPath)` trong `Sources/`; seam trash ở `ExtensionUpdater.swift:212-219`; `removeImmediately` ở `ConversionHistory.swift:488-504`; 20 test trong `RemovalUndoTests.swift`; diff chỉ 6 file (1 source, 1 test, 3 docs, 1 report), không đụng `Resources/Localization`; gen-copy check exit 0. Các claim về số test (19 ở commit c1ff40d5, 20 ở d9478efd) và số key copy (585) đều khớp với quan sát của tôi. Không chạy lại `scripts/test.sh` theo ràng buộc; số 1078 test xanh của Tester được chấp nhận trên cơ sở Tester chạy ở đúng HEAD d9478efd.

## 2. Ruling R1-R4

- **R1 — XÁC NHẬN.** Đưa `.app` vào Trash qua `ExtensionUpdater.trash` là quyết định sản phẩm hợp lý: app rời Applications ngay, có kênh hoàn tác cấp OS, dùng lại tiền lệ `discardArchivedSource`, và không mâu thuẫn copy (đã sweep, không có "xoá vĩnh viễn").
- **R2 — XÁC NHẬN.** Diff không đụng giao diện/token/copy: 6 file, không file nào trong `Resources/Localization`, gen-copy 585 key không đổi. Bỏ qua Designer đúng lệ.
- **R3 — XÁC NHẬN.** Uninstall không thuộc danh sách C11 (transform/packaging/ký/install/register — đầu ra convert); batch-test không exercise uninstall. Bằng chứng đúng là unit test thao tác file thật trong temp folder (`FakeTrash` + `.app` giả trong `base/Applications`), đúng như wave làm.
- **R4 — XÁC NHẬN deferral**, với bổ sung: ngoài `.app` mồ côi bị re-add sau khi trash fail, còn có race trong cửa sổ undo (mục 2 ở trên) — cả hai cùng belong wave sau, nên gộp chung một fix ở `ExtensionRecovery.run`/`adopt`.

## 3. Chấm commit và report

- **c1ff40d5** — ĐẬU. Scope đúng một hàm (`removeImmediately`), comment cập nhật theo hành vi, lỗi đi vào `logStorageError` đúng pattern, 4 test mới phủ đủ nhánh (commit trash, store trash, app đã xoá tay, installedPath nil), docs 3 file cập nhật đúng anchor. Commit message conventional, không có AI reference.
- **d9478efd** — ĐẬU. Test của PM ngắn, đúng chỗ trống (undo giữ app trên đĩa), assert đủ, message conventional.
- **developer-261213-2010** — ĐẬU. Báo cáo trung thực (kể cả lần test đầu đỏ và cách sửa assert), số liệu khớp với quan sát độc lập của tôi, rủi ro còn lại ghi rõ.
- **tester-261213-2020** — ĐẬU. 7/7 AC với lệnh chạy lại trong session, số liệu (1078 test, 20 test suite, 585 key) khớp với kiểm tra của tôi; residual risks rõ ràng.

## 4. Verdict

**SHIP.**

Remaining risks (đã biết, không chặn):

1. `.app` mồ côi sau trash fail có thể bị `ExtensionRecovery.run` adopt lại thành record mới ở lần launch/refresh sau (R4) — deferred wave sau.
2. Race trong cửa sổ undo 15s: refresh tay trong cửa sổ có thể adopt app còn trên đĩa thành record mới rồi để record đó báo "removed" sau commit (mục 2, mức thấp) — gộp vào wave sau cùng fix với R4.
3. Trash giữ `.app` tới khi người dùng dọn Thùng rác — đánh đổi có chủ đích, đã ghi trong developer report.
4. Hành vi mới chỉ thấy đầy đủ khi cài lại bản build mới; `/Applications` hiện mang bản beta cũ.

PM cần tự fix: không có finding nào trong wave này. Việc duy nhất nên làm sau SHIP là lên lịch wave sau xử lý mục 2 + R4 (một fix nhỏ ở `ExtensionRecovery.run`/`adopt` để bỏ qua app trùng `pendingRemoval` và app mồ côi).

## Câu hỏi chưa giải quyết

Không có.

Status: DONE
Summary: Audit wave 5 uninstall-app-delete tại HEAD d9478efd — 7/8 mục săn bug an toàn có dẫn chứng file:dòng, 1 finding mức thấp (race adopt trong cửa sổ undo 15s), ruling R1-R4 đều xác nhận, 2 commit + 2 report đều đạt; verdict SHIP.
Concerns/Blockers: không có blocker; finding duy nhất (mục 2) mức thấp, không chặn ship, gộp vào wave sau với R4.
