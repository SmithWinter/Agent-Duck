# Developer report — gỡ extension trong app nhưng `.app` còn ở Applications

Ngày: 2026-12-13 20:10 (Asia/Saigon). Vai trò: Developer. Wave 5 "uninstall-app-delete".
HEAD trước khi làm: a4f2f406.

## Nguyên nhân

`ConversionHistory.removeImmediately` (`Sources/ConversionHistory.swift`) xoá `.app`
bằng `try? FileManager.default.removeItem(atPath: appPath)`: đường dẫn cũ hoặc nil,
mất quyền, file bận đều bị nuốt lỗi. Record đã rời danh sách từ trước (khi `remove()`
chạy), nên người dùng chỉ thấy "đã gỡ trong app" còn `.app` vẫn nằm trong thư mục cài.
Nhánh `guard let appPath ... else { return }` cũng im lặng hoàn toàn.

## Thay đổi

### `Sources/ConversionHistory.swift` — chỉ `removeImmediately`

- Đưa `.app` vào Thùng rác qua `ExtensionUpdater.trash` (`Sources/ExtensionUpdater.swift:212`),
  đúng máy móc `discardArchivedSource` đang dùng cho bản lưu nguồn: app rời thư mục cài
  ngay, người dùng còn kênh hoàn tác cấp OS.
- `try?` thay bằng `do`/`catch`; lỗi đi vào `logStorageError`, cùng pattern với các
  chỗ ghi đĩa khác trong file.
- `installedPath` nil: vẫn `guard`, nhưng ghi một dòng log rõ nghĩa thay vì trả về im lặng.
- Comment của hàm cập nhật theo hành vi mới. Không đổi thời điểm record rời list, cửa sổ
  undo 15s, supersede, `removeByStoreId` (vẫn gọi `removeImmediately` nên tự hưởng fix),
  `discardArchivedSource`, phần wave 4, UI hay key copy.

### `Tests/RemovalUndoTests.swift`

- Helper `add()` giờ tạo một thư mục `.app` giả **thật** trong temp folder
  (`<base>/Applications/<Tên>.app`) và truyền `installedPath`; tham số `withApp: false`
  giữ lại nhánh không có app. `FakeTrash` đã có sẵn từ trước, không viết gì vào
  `/Applications` hay `~/.Trash`.
- Bốn test mới:
  - `testCommitMovesTheInstalledAppToTheTrash`: sau `remove()` app còn nguyên trong lúc
    cửa sổ undo mở; `commitPendingRemoval()` xong thì app không còn ở vị trí cũ và có
    trong fake trash.
  - `testStoreRemovalMovesTheInstalledAppToTheTrash`: `removeByStoreId` cũng đưa app vào trash.
  - `testAnAppAlreadyDeletedByHandLeavesTheRecordRemoved`: app bị xoá tay trước, bước trash
    thất bại nhưng không crash, record vẫn gone.
  - `testRecordWithoutAnInstalledAppStillLeavesTheList`: `installedPath` nil vẫn gỡ record,
    không có `.app` nào vào trash.
- `trash` giữ thành property của test class để assert nội dung fake trash.

### Docs

- `docs/features/extension-detail.md`: mục 5 và bảng "File chính" nói `.app` đi vào Thùng rác
  qua `ExtensionUpdater.trash`; "Trạng thái hiện tại" bỏ câu "xoá trực tiếp bằng FileManager";
  neo dòng `removeImmediately` `:486` → `:488`, comment `:479-487`, block kiểm chứng 2 và 4
  cập nhật theo.
- `docs/user-guide/suc-khoe-ky-lai-go-cai.md`: mục 5 bullet đầu đổi sang "chuyển file `.app`
  vào Thùng rác"; neo `:406,486-495` → `:406,488-504`; block kiểm chứng 5 dùng `sed -n '488,504p'`.
- `docs/architecture/migration.md` §8 bảng uninstall: một ô nói "xoá `.app` trực tiếp", sửa
  thành "đưa `.app` vào Thùng rác" để không còn câu sai sau thay đổi. Ngoài danh sách file
  được sửa trong brief, nhưng cùng một khẳng định và không mở rộng phạm vi.

## Kiểm chứng

Chạy hẹp trước:

```
xcodebuild test ... -only-testing:VibeduckTests/RemovalUndoTests -only-testing:VibeduckTests/HistoryStoreTests
```

RemovalUndoTests 19 test (15 cũ + 4 mới), HistoryStoreTests 28 test, 0 failure. Lần chạy
đầu đỏ ở `testRecordWithoutAnInstalledAppStillLeavesTheList` vì fake trash còn nhận bản lưu
nguồn; sửa assert thành "không có mục nào kết thúc bằng `.app`".

Full gate `bash scripts/test.sh`, exit 0:

- XCTest: **1077 test, 0 failure** (1073 cũ + 4 mới), `** TEST SUCCEEDED **`.
- appcast writer, release dry run, re-sign refusal sweep: ok.
- `python3 -I scripts/gen-copy.py --check`: 585 key, khớp (không đổi copy).
- localization literals: 108 `String(localized:)` literal và 441 `copy()` literal đều có entry.
- batch test picker + stats + reports + store id parser: ok.

Đã chạy lại toàn bộ block "Cách kiểm chứng" của hai docs; các neo dòng và khẳng định khớp
source sau khi sửa.

## Rủi ro còn lại

- `.app` mồ côi vẫn có thể được `ExtensionRecovery.run` thêm lại thành record mới ở lần
  launch/refresh sau. Không fix trong wave này theo ruling; ghi nhận để wave sau xử lý.
- Bản 3.0.14-beta đang cài ở `/Applications` mang code cũ (`try? removeItem`), nên hành vi
  mới chỉ thấy sau khi build và cài lại app.
- Trash giữ `.app` cho tới khi người dùng dọn Thùng rác; dung lượng không tự giải phóng ngay.
  Đây là đánh đổi có chủ đích để giữ khả năng hoàn tác cấp OS.

## Trạng thái

Commit local, không push.

Status: DONE
