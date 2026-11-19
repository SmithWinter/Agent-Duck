---
phase: 02
title: Tìm kiếm và lọc "cần chú ý" trong hai danh sách extension
priority: P1
status: ready
effort: 0.5d
owner: subagent-deepseek
---

# Phase 02: Tìm kiếm và lọc danh sách

## Context

Hai danh sách extension không có cách tìm:

- **Settings → Extensions** (`Sources/SettingsView.swift:448` `extensionsCard`) — `ForEach(recordsProblemsFirst)`, sắp xếp vấn đề lên đầu nhưng không lọc, không tìm.
- **Panel Recent trên cửa sổ chính** (`Sources/UserModeView.swift:745` `RecentConversions`) — `ForEach(history.records)`, thuần danh sách.

Từ 20 extension trở lên là cuộn mò. Dữ liệu "cái nào đang lỗi" đã có sẵn trong `healthMonitor.issues` nhưng chỉ dùng để sắp xếp, chưa dùng để lọc.

## Requirements

### 1. File mới `Sources/Features/Shared/ExtensionListFilter.swift`

Hàm thuần, không phụ thuộc SwiftUI, để test được không cần UI:

```swift
import Foundation

/// Lọc danh sách extension theo từ khoá và theo trạng thái sức khoẻ.
/// Hàm thuần: cùng đầu vào luôn cho cùng đầu ra, không đọc state toàn cục.
enum ExtensionListFilter {
    static func apply(_ records: [ConversionRecord],
                      query: String,
                      onlyProblems: Bool,
                      issues: [ConversionRecord.ID: ExtensionResigner.Health]) -> [ConversionRecord]
}
```

Quy tắc:

1. `query` được `trimmingCharacters(in: .whitespacesAndNewlines)`. Rỗng → không lọc theo từ khoá.
2. So khớp **không phân biệt hoa thường và không phân biệt dấu** trên **hai** trường: `record.name` và `record.resolvedAppName`.

   Chuẩn hoá cả hai phía bằng một helper riêng, **không** gọi `folding` trực tiếp:

   ```swift
   /// Chuẩn hoá để so khớp: bỏ dấu, không phân biệt hoa thường, và quy đổi
   /// đ/Đ về d/D. Chữ đ (U+0111) không có decomposition Unicode nên
   /// `.diacriticInsensitive` giữ nguyên nó — "Đọc" fold thành "đoc", không
   /// phải "doc". Người Việt gõ không dấu phải tìm ra được.
   private static func fold(_ text: String) -> String {
       text
           .replacingOccurrences(of: "đ", with: "d")
           .replacingOccurrences(of: "Đ", with: "D")
           .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
   }
   ```

   Rồi `fold(record.name).contains(fold(query))` và tương tự cho `resolvedAppName`.
3. `onlyProblems == true` → chỉ giữ record có `issues[record.id] != nil`.
4. Hai điều kiện kết hợp bằng AND.
5. Giữ nguyên thứ tự đầu vào. Không sắp xếp lại — việc sắp xếp là của caller.

### 2. `Sources/SettingsView.swift`

Thêm state cạnh các `@State` hiện có (khoảng dòng 39–55):

```swift
@State private var query = ""
@State private var onlyProblems = false
```

Trong `extensionsCard` (dòng 448), **sau** `SettingsRow` header và **trước** khối `if let bulkStatus`, chèn một hàng tìm kiếm — chỉ hiện khi `!history.records.isEmpty`:

```swift
if !history.records.isEmpty {
    SettingsDivider()
    HStack(spacing: Theme.Space.sm) {
        TextField(t("search.extensions.placeholder"), text: $query)
            .textFieldStyle(.roundedBorder)
        Toggle(t("search.extensions.problems"), isOn: $onlyProblems)
            .toggleStyle(.button)
            .controlSize(.small)
    }
    .padding(.horizontal, Theme.Space.lg)
    .padding(.vertical, Theme.Space.sm)
}
```

Đổi `ForEach(recordsProblemsFirst)` (dòng 474) thành `ForEach(filteredRecords)`, và thêm computed property cạnh `recordsProblemsFirst` (dòng 496):

```swift
/// `recordsProblemsFirst` sau khi áp bộ lọc của người dùng.
private var filteredRecords: [ConversionRecord] {
    ExtensionListFilter.apply(recordsProblemsFirst,
                              query: query,
                              onlyProblems: onlyProblems,
                              issues: healthMonitor.issues)
}
```

Đổi `.animation(..., value: recordsProblemsFirst.map(\.id))` (dòng 481) thành `value: filteredRecords.map(\.id)`.

Thêm trạng thái rỗng do lọc: trong nhánh `else` (dòng 473), nếu `filteredRecords.isEmpty` thì hiện `search.extensions.empty` với `query` làm đối số, thay vì danh sách rỗng không lời:

```swift
} else if filteredRecords.isEmpty {
    SettingsDivider()
    Text(verbatim: copy("search.extensions.empty", mode: mode, args: [query]))
        .font(Theme.Font.caption())
        .foregroundStyle(Theme.Colors.mute)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
} else {
    ForEach(filteredRecords) { rec in
        extensionRow(rec)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
    }
}
```

### 3. `Sources/UserModeView.swift`

Trong `RecentConversions` (dòng 745), thêm `@State private var query = ""` cạnh các `@State` hiện có (dòng 749–754).

Trong `header` của struct đó, thêm một `TextField` nhỏ, style `.plain`, placeholder `search.recent.placeholder`. Giữ chiều cao header không đổi — đặt nó trong `HStack` sẵn có, không thêm dòng mới.

Đổi `ForEach(history.records)` (dòng 766) thành `ForEach(filtered)` với:

```swift
private var filtered: [ConversionRecord] {
    ExtensionListFilter.apply(history.records, query: query, onlyProblems: false,
                              issues: healthMonitor.issues)
}
```

Nếu `filtered.isEmpty` mà `history.records` không rỗng → hiện `search.extensions.empty` thay cho danh sách.

### 4. File mới `Resources/Localization/copy/copy-search.json`

Định dạng giống các file copy khác. Bốn key, đủ `standard`/`agent` × `en`/`vi`:

| key | standard.en | standard.vi |
|---|---|---|
| `search.extensions.placeholder` | `Search extensions` | `Tìm extension` |
| `search.extensions.problems` | `Needs attention` | `Cần chú ý` |
| `search.extensions.empty` | `No extension matches “%@”.` | `Không có extension nào khớp “%@”.` |
| `search.recent.placeholder` | `Search` | `Tìm` |

Agent mode: giữ cùng nghĩa, giọng đặc vụ. Ví dụ `search.extensions.problems` agent.en = `Flagged`, agent.vi = `Bị gắn cờ`.

`search.extensions.empty` có một placeholder `%@` — **phải** giống nhau ở cả 4 biến thể, nếu không `gen-copy.py` sẽ từ chối.

### 5. File mới `Tests/ExtensionListFilterTests.swift`

Bảy test, dùng `ConversionRecord` dựng tay (xem `Tests/HistoryStoreTests.swift` để biết cách khởi tạo record trong test hiện có):

1. `query` rỗng, `onlyProblems` false → trả đúng mảng đầu vào, đúng thứ tự.
2. `query` khớp `name` không phân biệt hoa thường.
3. `query` khớp `resolvedAppName`.
4. `query` có dấu khớp record không dấu và ngược lại (`"Đọc"` khớp `"doc"`).
5. `onlyProblems` true → chỉ record có trong `issues`.
6. `query` + `onlyProblems` → giao của hai điều kiện.
7. Không khớp gì → mảng rỗng.

## Files

- `Sources/Features/Shared/ExtensionListFilter.swift` (mới)
- `Sources/SettingsView.swift` (thêm state, hàng tìm kiếm, `filteredRecords`, nhánh rỗng)
- `Sources/UserModeView.swift` (thêm state, TextField trong `header`, `filtered`, nhánh rỗng)
- `Resources/Localization/copy/copy-search.json` (mới)
- `Tests/ExtensionListFilterTests.swift` (mới)

**Không sửa:** `Sources/ConversionHistory.swift`, `Sources/App.swift`, `Sources/Features/Setup/SetupView.swift`, `Resources/Localization/copy/copy.json`, mọi file `.strings`.

## Validation

```bash
python3 -I scripts/gen-copy.py
python3 -I scripts/gen-copy.py --check
xcodegen generate
xcodebuild -scheme Vibeduck -destination 'platform=macOS' test 2>&1 | tail -20
```

Điều kiện đạt:

1. `gen-copy.py --check` exit 0. Số key tuyệt đối phụ thuộc các phase chạy song song — không đối chiếu con số, chỉ cần 4 key của phase này có mặt ở cả 4 bảng.
2. `Tests/ExtensionListFilterTests` chạy 7 test, 0 failure.
3. Toàn suite xanh (480 + 7 = 487), zero warning.
4. `grep -c "search.extensions.placeholder" Resources/Localization/en.lproj/Copy.strings` → `1`.

Kiểm tay trên Dev build: Settings → Extensions → gõ một phần tên → danh sách thu còn đúng mục; bật "Needs attention" → chỉ còn mục lỗi; gõ chuỗi vô nghĩa → hiện câu "No extension matches …".

## Risks và rollback

- **Hai file lớn.** `SettingsView.swift` 1045 dòng, `UserModeView.swift` 1039 dòng. Chỉ **thêm**; không refactor, không đổi tên hàm sẵn có, không đụng `extensionRow` hay `row(_:)`.
- `TextField` trong `SettingsCard` có thể làm hàng header cao lên. Nếu vậy, đặt nó thành hàng riêng dưới `SettingsDivider` (như brief) chứ không nhét vào `SettingsRow`.
- Rollback: revert commit. `ExtensionListFilter` là file mới, xoá cùng commit là sạch.
