# Developer — wave 9 (backlog D): .app mồ côi, 2 race, 2 copy key

- **Ngày:** 2026-12-13 23:09 (Asia/Saigon). Vai trò: Developer.
- **Base:** `f6649f45` (main). **Kết quả:** 4 commit local, KHÔNG push; full suite 1097 test xanh.
- **Nguồn yêu cầu:** [qc-261213-2028-uninstall-app-delete.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/qc-261213-2028-uninstall-app-delete.md) mục 2 + R4, [qc-261213-2157-wave7.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/qc-261213-2157-wave7.md) mục 2.
- **Designer bỏ qua hợp lệ:** diff không đụng token/layout/copy hiển thị (2 key bị gỡ là key không còn ai đọc).

## 1. Commit

| Commit | Nội dung |
|---|---|
| `4d123714` | `fix(recovery): keep one record per app and never adopt a removal's app` |
| `d4b24388` | `fix(health): drop a removal finding the disk contradicts` |
| `60b7a90c` | `chore(copy): drop two copy keys nothing reads` |
| `75f7b0b5` | `docs: re-anchor the lines the recovery and health fixes moved` |

## 2. AC1 — .app mồ côi không còn bị adopt thành record mới

Hai đường, cùng một chỗ sửa là `ConversionHistory.adopt`:

1. **Record mà move-to-Trash thất bại để lại app trên đĩa** (R4 thật). `removeImmediately` xoá record rồi mới trash; trash fail thì app ở lại nhưng history không còn ai giữ, nên lần `ExtensionRecovery.run` sau đó (launch/refresh) đọc nó là "extension history bị mất" và adopt lại thành record mới `recovered` — tức là hành vi gỡ của người dùng tự hoàn nguyên. Nay `removeImmediately` ghi path đó vào `history.untrashedApps` (UserDefaults của history, cùng chỗ với `history.pendingRemoval`), `adopt` bỏ qua path đó, và danh sách được prune khi app không còn trên đĩa (người dùng dọn Thùng rác / kéo đi chỗ khác). `add()` quên marker khi có lần cài thật tại đúng path đó, nên convert lại không bị marker cũ che.
2. **Record đã có mà app xuất hiện ở path khác** (bản sao thứ hai của cùng extension, hoặc record chưa từng ghi `installedPath`). Nay `adopt` nhận "đã có record" theo ba cách: cùng `identityKey`, cùng path chuẩn hoá, hoặc **cùng bundle id** mà record đó build (`ExtensionRecovery.bundleIDs(forAppName:)`, đúng luật `recoverMoved` đang dùng). Record cũ giữ nguyên id, store id và bản lưu nguồn; chỉ record chưa có `installedPath` được trỏ vào bản trên đĩa (giữ id) thay vì bị một record recovered che mất.

Test: `Tests/ExtensionRecoveryTests.swift` — `testAdoptLeavesASecondCopyOfAKnownAppAlone`, `testAdoptPointsARecordWithoutAnInstalledPathAtTheAppOnDisk`; `Tests/RemovalUndoTests.swift` — `testAnAppLeftBehindByAFailedTrashIsNotAdoptedBack` (dùng `FakeTrash.failure` mới, mô phỏng volume không có Thùng rác).

## 3. AC2 — race trong cửa sổ undo 15 giây

`remove()` lấy record ra khỏi `records` nhưng `.app` vẫn nằm trên đĩa suốt 15 giây. Mọi đường scan chỉ so với `records`, nên app đó "vô chủ" trong mắt recovery: `ExtensionRecovery.run` adopt nó thành record mới (rồi khi commit, record mới trỏ vào app vừa bị trash → row báo removed), còn `recoverMoved` có thể trỏ một record khác vào nó.

Fix: `ConversionHistory.reservedAppPaths` = path của mọi record **cộng** path của `pendingRemoval.record`. `ExtensionRecovery.run` dùng nó làm danh sách skip (đọc trên main actor trước khi xuống background), `recoverMoved` dùng nó làm tập `owned`, và `adopt` tự đọc lại tập này **bên trong** vòng lặp. Điểm cuối là quan trọng: scan chạy off-main, nên cửa sổ undo có thể mở ra sau lúc scan bắt đầu; `adopt` là chỗ duy nhất biết trạng thái tại thời điểm record được thêm.

Test: `testRecoveryDoesNotAdoptTheAppInsideTheUndoWindow`, `testRePointingDoesNotClaimTheAppInsideTheUndoWindow`.

## 4. AC3 — race `clearRemoved` với scan in-flight: CÓ THẬT, đã fix

Điều tra: `scan()` chụp `records`/`missing` trên main actor rồi `await sweep(...)`. Sweep chạy lâu (mỗi app một lần `pluginkit`). Nếu reconvert xong trong lúc sweep chạy, `clearRemoved(id)` xoá id khỏi `removed`, nhưng sweep trả về `missing` đã chụp **trước** đó. Trong `apply`, `heldRemoved` được re-add khi `removed.contains(id)` **hoặc** `announced.contains("id:removed")`; cặp announced làm id quay lại `removed` dù app đã có trên đĩa, và nếu cặp đó chưa từng announce thì còn post một notification "đã bị gỡ" sai. Tự lành sau 10 giây, nhưng là trạng thái sai nhìn thấy được, không phải "không có chuyện gì".

Fix: sau khi sweep trả về, `scan` đọc lại đĩa cho đúng các ứng viên removal (`stillMissing(_:in:)`) trước khi chia held/apply. Một app có mặt trên đĩa không thể là removed, và id đó cũng rơi khỏi `removed` trong cùng pass (vì `foundRemoved` không còn chứa nó). Fix đặt ở `scan`, không đặt ở `apply`, để `apply` vẫn là máy trạng thái thuần mà các test hiện có đang pin.

Test: `testAScanThatStartedBeforeTheInstallDoesNotLeaveTheRecordRemoved` (`ExtensionHealthMonitorFlowTests`) — sweep ghi app trở lại + gọi `clearRemoved` trước khi return, rồi assert `removed` rỗng và không có notification thứ hai.

## 5. AC4/AC5 — copy key và docs

- Grep `Sources/ Tests/ docs/ scripts/ project.yml` cho `main.recent.empty` và `settings.extensions.row.missing_app`: **0 usage** (chỉ còn trong 2 file JSON nguồn và 4 file `.strings` generated). Đã gỡ khỏi `copy.json:222` và `copy-settings.json:262`.
- `python3 -I scripts/gen-copy.py` → 4 bảng `.strings` generate lại; `--check` → `ok copy tables match the JSON (586 keys)`.
- 6 file docs đổi 588 → 586: `language.md` (3 chỗ), `keep-settings.md`, `setup.md`, `intro.md`, `migration.md`, `store-button.md`. Hai chỗ `Sources/App.swift:588` trong `intro.md` là file khác, giữ nguyên (đã kiểm `App.swift:588` vẫn là handler của `IntroWindow.show`).

## 6. Re-anchor docs (quy tắc bắt buộc)

Gỡ key copy làm `copy.json`/`copy-settings.json` dịch **-10 dòng** cho mọi dòng dưới điểm gỡ; sửa source làm `ConversionHistory.swift`, `ExtensionHealthMonitor.swift`, `ExtensionRecovery.swift` dịch dòng. Đã grep toàn `docs/` các neo `FileName.swift:N` và `copy*.json:N` trỏ vào 5 file đó, so từng neo với source thật:

| File docs | Neo cũ → mới |
|---|---|
| `extension-detail.md:64,86,71,97,130` | `remove` 406→447, `undoRemoval` 425→466, `commitPendingRemoval` 440→481, `scheduleCommit` 451→492, `removeImmediately` 488→566, block comment 479-487→556-565, `sed '479,504p'`→`'556,583p'` |
| `health.md:17,59,62,125,142,166` | `scan` 223→**233** (drift cũ 10 dòng, không do wave này), `page(for:)` 511→526, `extensionsRemovedID` 484→499, `reportsAsRemoved` 297→312, `apply` 364→379, `announce` 426→441, `headline` 469→484, `HealthNotifications` 480→495, `6-30`→**6-28** (block kết thúc ở `}` dòng 28) |
| `shared.md:68,110` | `run` 196→200, `scan` 207→211, `read(appAt:)` 247→251, range 196-247→200-251 |
| `resign.md:97,148` | `resign` 281→321 |
| `suc-khoe-ky-lai-go-cai.md:116,146,147` | `406,488-504`→`447,566-583`, `sed '488,504p'`→`'566,583p'`, `recoverMoved` 332→372 |
| `store-button.md:13,24,25,26`, `setup.md:23`, `migration.md:24,25`, `intro.md:6,48`, `advanced.md:66` | neo `copy.json` −10 dòng (1282→1272, 412→402, 942→932, 432→422, 712→702, 612→602, 622→612, 892→882, 1012→1002 và `1092`/`1102-1142`→`1082`/`1092-1132`, 562→552) |

Neo **không** đổi: `ExtensionRecovery.swift:15`, `:174`, `:60-66`; `ExtensionHealthMonitor.swift:34`, `:51`, `:61-63`, `:136-160`, `:163`, `:210`, `:233`; `ConversionHistory.swift:87`; `UndoRemovalWindow.swift:25` (file không sửa); `copy-settings.json:182` (nằm trên điểm gỡ).

Đã verify lại bằng script: 34 cặp (file, dòng, symbol) khớp sau khi re-anchor.

## 7. Test

- Test hẹp (`-only-testing` cho `RemovalUndoTests`, `ExtensionRecoveryTests`, `ExtensionHealthMonitorTests`, `ExtensionHealthMonitorFlowTests`, `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`): **77 test, 0 failure**.
- **Chứng minh test bắt đúng bug:** revert riêng `Sources/` (giữ test) rồi chạy 6 test mới → **6/6 đỏ** với đúng thông điệp (adopt trả 1 thay vì 0, `records` 2 thay vì 1, `installedPath` bị trỏ vào app đang trong cửa sổ undo, `removed` còn chứa id). Khôi phục patch → xanh.
- Full gate `bash scripts/test.sh`: **1097 test, 0 failure**; appcast writer, release dry run, re-sign refusal sweep, copy tables (586), localization literals (586 copy key / 373 vi key), batch-test picker — tất cả `ok`, `all green`.

## 8. Rủi ro còn lại

1. Marker `history.untrashedApps` là trạng thái bền mới. Nó tự prune khi file biến mất và được xoá khi có lần cài thật tại path đó, nhưng nếu người dùng **copy tay** đúng app đó trở lại đúng path đó thì app sẽ không được adopt (phải đổi path hoặc convert lại). Đây là đánh đổi có chủ đích: ưu tiên "gỡ là gỡ".
2. `adopt` giờ bỏ qua app cùng bundle id với một record đã có. Hai bản `.app` cùng bundle id ở hai install folder là trạng thái Safari cũng không phân biệt được, nên chỉ bản record đang trỏ mới hiện — không thêm row thứ hai.
3. Vẫn chưa retry move-to-Trash cho app bị kẹt (ngoài scope). App nằm lại trong `~/Applications` nhưng không hiện trong danh sách cho tới khi người dùng xoá tay hoặc convert lại.
4. Race `clearRemoved` giờ đóng ở phía `scan`; nếu một scan khác đã `apply` xong **trước** khi reconvert ghi app, trạng thái vẫn đúng vì scan kế tiếp (10 giây) đọc lại đĩa.

## Câu hỏi chưa giải quyết

Không có.

Status: DONE
Summary: Wave 9 đóng cả 3 lỗi logic (adopt lại .app mồ côi sau trash fail, race cửa sổ undo 15 giây ở cả `adopt` và `recoverMoved`, race `clearRemoved` với scan in-flight), gỡ 2 copy key không còn ai đọc (586 key) và re-anchor toàn bộ neo docs bị dịch dòng; 1097 test xanh, 4 commit local không push.
Concerns/Blockers: không có blocker; marker `history.untrashedApps` là state bền mới, đã ghi rõ đánh đổi ở mục 8.
