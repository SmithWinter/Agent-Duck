---
phase: 03
title: Hoàn tác gỡ extension trong 5 giây
priority: P2
status: ready
effort: 0.5d
owner: subagent-deepseek
---

# Phase 03: Hoàn tác gỡ extension

## Context

`ConversionHistory.remove(_:)` (`Sources/ConversionHistory.swift:236`) làm hai việc trong một nhịp: xoá record khỏi danh sách, rồi gỡ app khỏi đĩa qua engine `--uninstall`. Không có đường về. Sheet xác nhận còn nói thẳng *"cannot be undone"*.

Hai call site người dùng:

- `Sources/SettingsView.swift:679` — `history.remove(rec)`
- `Sources/UserModeView.swift:784` — `history.remove(rec)`

**Hai file đó thuộc phase 02.** Phase này không được sửa chúng. Vì vậy `remove(_:)` giữ nguyên chữ ký và trở thành đường *hoãn*; phần gỡ đĩa tách ra hàm riêng.

## Requirements

### 1. `Sources/ConversionHistory.swift`

**a. Tách phần gỡ đĩa.** Đổi tên thân hàm hiện tại thành `removeImmediately(_:)` (giữ nguyên toàn bộ nội dung, kể cả `discardArchivedSource`, `store.removeIcon`, `persist`, `scan`, và đoạn `--uninstall`). Đánh dấu `private`.

**b. `remove(_:)` thành hoãn:**

```swift
/// Gỡ một extension khỏi danh sách ngay, nhưng chờ 5 giây mới xoá thật.
/// Trong 5 giây đó `undoRemoval()` đưa record trở lại đúng chỗ cũ.
func remove(_ record: ConversionRecord) {
    let index = records.firstIndex { $0.id == record.id } ?? 0
    records.removeAll { $0.id == record.id }
    persist()
    ExtensionHealthMonitor.shared.scan()
    pendingRemoval = PendingRemoval(record: record, index: index)
    persistPendingRemoval()
    UndoRemovalWindow.show(name: record.name)
    scheduleCommit()
}
```

**c. State và API mới:**

```swift
struct PendingRemoval: Codable, Equatable {
    let record: ConversionRecord
    let index: Int
}

@Published private(set) var pendingRemoval: PendingRemoval?

/// Đưa record đang chờ xoá trở lại đúng vị trí cũ.
func undoRemoval()

/// Xoá thật ngay, bỏ qua thời gian chờ. Dùng khi cửa sổ undo đóng.
func commitPendingRemoval()
```

- `scheduleCommit()` — `Task` ngủ 5 giây rồi gọi `commitPendingRemoval()`. Giữ handle để huỷ.
- `undoRemoval()` — huỷ task, chèn `pending.record` vào `min(index, records.count)`, `persist()`, `pendingRemoval = nil`, `persistPendingRemoval()`, `ExtensionHealthMonitor.shared.scan()`.
- `commitPendingRemoval()` — huỷ task, lấy `pending.record`, đặt `pendingRemoval = nil`, `persistPendingRemoval()`, rồi gọi `removeImmediately(record)`.

**d. `removeByStoreId` dùng đường tức thời.** Đổi `matches.forEach { remove($0) }` (dòng 287) thành `matches.forEach { removeImmediately($0) }`. Đường gỡ từ trang Chrome Web Store không có undo — nó là một luồng khác, và `App.swift:302` gọi nó.

**e. Bền qua lần chạy.** `persistPendingRemoval()` ghi `pendingRemoval` vào `UserDefaults` (JSON encode, key `history.pendingRemoval`). Trong `init`, sau khi load records: nếu có pending đã lưu thì gọi `removeImmediately` cho nó và xoá key — để thoát app giữa 5 giây vẫn dọn sạch, không để lại app mồ côi trên đĩa.

### 2. File mới `Sources/Features/ExtensionDetail/UndoRemovalWindow.swift`

Một panel nhỏ nổi, theo đúng cách `IntroWindow` dựng cửa sổ (`Sources/Features/Intro/IntroView.swift:200` `IntroWindowChrome`):

```swift
@MainActor
final class UndoRemovalWindow: NSPanel { /* hoặc NSWindowController */ }
```

- Kích thước khoảng 360×96, không tiêu đề, `.nonactivatingPanel`, mức `.floating`.
- Nội dung: `CopyText("undo.removal.title", name)` + nút `undo.removal.action` + dòng phụ `undo.removal.hint`.
- Nút Undo gọi `history.undoRemoval()` rồi đóng cửa sổ.
- Tự đóng sau 5 giây (cùng nhịp với `scheduleCommit`), và khi đóng thì gọi `history.commitPendingRemoval()` — để bấm X hay hết giờ đều dẫn tới cùng kết quả.
- `static func show(name: String, history: ConversionHistory)` — tạo nếu chưa có, cập nhật tên, hiện. Giữ `history` bằng tham chiếu `weak` hoặc `unowned` để không giữ vòng.
- Đặt gần góc dưới-giữa màn hình đang hoạt động.

**Không có `ConversionHistory.shared`** — đã kiểm: class này không có singleton. Đường truy cập duy nhất là `ConverterViewModel.shared.history` (`Sources/ConverterViewModel.swift:141`). Vì `remove(_:)` là method của chính `ConversionHistory`, nó truyền `self`:

```swift
UndoRemovalWindow.show(name: record.name, history: self)
```

**Không** sửa `App.swift` để khởi động cửa sổ này.

### 3. `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift`

Đổi key copy của dòng mô tả từ `uninstall.confirm.description` sang `uninstall.confirm.description_undoable`. Chỉ đổi một chuỗi key trong `Text(verbatim: copy(...))`. Không đổi gì khác.

### 4. File mới `Resources/Localization/copy/copy-undo.json`

| key | standard.en | standard.vi |
|---|---|---|
| `undo.removal.title` | `%@ removed` | `Đã gỡ %@` |
| `undo.removal.action` | `Undo` | `Hoàn tác` |
| `undo.removal.hint` | `The app and its Safari registration go in 5 seconds.` | `App và đăng ký Safari sẽ bị xoá sau 5 giây.` |
| `uninstall.confirm.description_undoable` | `This removes the app, its Safari registration and its archived source. You get 5 seconds to undo.` | `Thao tác này xoá app, đăng ký Safari và bản lưu nguồn. Bạn có 5 giây để hoàn tác.` |

Agent mode: cùng nghĩa, giọng đặc vụ. `undo.removal.title` có `%@` — phải giống nhau ở cả 4 biến thể.

### 5. File mới `Tests/RemovalUndoTests.swift`

Sáu test, dựng `ConversionHistory` với store tạm (xem `Tests/HistoryStoreTests.swift` và `Tests/FakeTrash.swift` để biết cách):

1. `remove(rec)` → `records` không còn `rec.id` **ngay lập tức**.
2. `remove(rec)` → `pendingRemoval?.record.id == rec.id`.
3. `undoRemoval()` → record trở lại `records` đúng index ban đầu.
4. `undoRemoval()` → `pendingRemoval == nil`.
5. `commitPendingRemoval()` → `pendingRemoval == nil` và record **không** trở lại.
6. `removeByStoreId` → không tạo `pendingRemoval` (đường tức thời).

Test 1–5 không được chờ 5 giây thật: gọi thẳng `undoRemoval()` / `commitPendingRemoval()`.

## Files

- `Sources/ConversionHistory.swift`
- `Sources/Features/ExtensionDetail/UndoRemovalWindow.swift` (mới)
- `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift` (một key copy)
- `Resources/Localization/copy/copy-undo.json` (mới)
- `Tests/RemovalUndoTests.swift` (mới)

**Không sửa:** `Sources/SettingsView.swift`, `Sources/UserModeView.swift`, `Sources/App.swift`, `Resources/Localization/copy/copy.json`, mọi file `.strings`.

## Validation

```bash
python3 -I scripts/gen-copy.py
python3 -I scripts/gen-copy.py --check
xcodegen generate
xcodebuild -scheme Vibeduck -destination 'platform=macOS' test 2>&1 | tail -20
```

Điều kiện đạt:

1. `gen-copy.py --check` exit 0. Số key tuyệt đối phụ thuộc các phase chạy song song — không đối chiếu con số, chỉ cần 4 key của phase này có mặt ở cả 4 bảng.
2. `Tests/RemovalUndoTests` chạy 6 test, 0 failure.
3. Toàn suite xanh, zero warning.
4. `grep -n "uninstall.confirm.description_undoable" Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift` → có đúng 1 dòng.

Kiểm tay trên Dev build: gỡ một extension → panel hiện "X removed" + Undo → bấm Undo → record quay lại danh sách, app vẫn còn trên đĩa. Gỡ lần nữa, không bấm gì → sau 5 giây panel tự đóng và app biến khỏi đĩa.

## Risks và rollback

- **Rủi ro chính: `remove(_:)` đổi ngữ nghĩa.** Hai call site hiện tại không biết gì về việc hoãn — chúng chỉ gọi và sheet đóng. Hành vi người dùng thấy: danh sách cập nhật ngay (đúng như cũ), chỉ khác là app trên đĩa sống thêm 5 giây. Không có call site nào đọc lại `records` để kiểm tra đĩa trong 5 giây đó.
- **`removeByStoreId` phải chuyển sang tức thời**, nếu không trang Chrome Web Store sẽ hiện "Add" trong khi app còn đó 5 giây. Test 6 bắt đúng lỗi này.
- **Model gọi UI.** `ConversionHistory.remove` gọi `UndoRemovalWindow.show`. Repo đã có tiền lệ (`ResignReport`, `ExtensionHealthMonitor` post notification). Nếu thấy quá bẩn, đổi thành `UndoRemovalWindow` tự subscribe `$pendingRemoval` — nhưng phải khởi động nó từ đâu đó, và `App.swift` không thuộc phase này. Ghi lại lựa chọn trong commit message.
- Rollback: revert commit. `remove(_:)` về nguyên trạng, `UndoRemovalWindow` là file mới nên xoá sạch.
