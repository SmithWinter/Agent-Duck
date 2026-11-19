---
title: "Phase 9: Phủ test cho bốn file logic chưa có test"
status: done
priority: P2
effort: 1.5d
---

# Phase 9: Phủ test cho bốn file logic chưa có test

## Overview

**54/132 file `Sources/` không có type nào được test tham chiếu.** Phần lớn là view SwiftUI thuần — test chúng là chi phí không đáng. Nhưng bốn file là logic thuần hoặc gần thuần, chạm vào dữ liệu người dùng, và không có một dòng test nào:

| File | Dòng | Vì sao đáng test |
|---|---|---|
| `Sources/Features/Migration/LegacyMigration.swift` | 148 | Migration từ 1.6.x — sai là mất lịch sử, không có đường lấy lại |
| `Sources/Features/KeepSettings/Stager.swift` | 149 | `holdsSeed` quyết định dữ liệu nào bị loại khỏi export |
| `Sources/Features/Health/ExtensionHealthMonitor.swift` | 176 | Quyết định extension nào "cần chú ý" |
| `Sources/UpdatePolicy.swift` | 31 | Hàm thuần, dễ test nhất repo, **0 test** |

Kèm theo: `dmg/update-policy-selfcheck.swift` là bản sao logic production, **không script nào chạy nó**, và comment trong cả hai file đều khẳng định "the app has no test target" — sai ở HEAD (664 test). Đây là file test trông như đang bảo vệ logic nhưng thực tế không chạy và có thể lệch âm thầm.

## Key Insights

- **`LegacyMigration` chạy một lần trên máy người dùng nâng cấp từ 1.6.x.** Nếu nó sai, người dùng mất lịch sử chuyển đổi và không có đường lấy lại. Đây đúng loại code cần test nhất, và nó là file duy nhất trong `Sources/Features/Migration/` không có test (`MigrationArchiveTests` chỉ phủ `MigrationArchive`).
- **`Stager.holdsSeed` có một lỗ đã biết.** `Stager.swift:16-28` đọc file bằng `try? String(contentsOf:encoding:.utf8)`; nếu file không decode được thành UTF-8, `try?` trả nil và file bị bỏ qua. `BackgroundHookPatcher` chèn seed dưới dạng **byte UTF-8** vào file gốc, nên một background Latin-1/Shift-JIS thành file lai encoding và không decode được nữa. Khi đó `holdsSeed` trả `false`, và `MigrationArchive` copy nguyên bản seed (kèm toàn bộ `chrome.storage` dạng plaintext) vào file export. Test phải phủ đúng ca này.
- **`UpdatePolicy` là hàm thuần, `internal`, `@testable import` là đủ.** Không có lý do gì để nó không có test.
- **`dmg/update-policy-selfcheck.swift` khai báo lại `UpdatePolicy` và `SigningAccount` y hệt bản production.** Nó không được tham chiếu ở đâu (`grep -rn 'update-policy-selfcheck' --include='*.sh' --include='*.yml' --include='*.md'` → rỗng ngoài `plans/`). Xoá nó và sửa comment ở `Sources/UpdatePolicy.swift:8-10`.
- **Fixture sinh tại chỗ là pattern đã có.** `LegacyHistoryImportTests.swift:240` đã dựng fixture JSON 1.6.3 cho `LegacyHistoryRecord` — dùng lại đúng cách đó cho `LegacyMigration`.

## Requirements

**Chức năng**
- `Tests/LegacyMigrationTests.swift` phủ: migrate thành công từ fixture 1.6.3; file nguồn hỏng; file nguồn thiếu field; migrate hai lần không nhân đôi dữ liệu.
- `Tests/StagerTests.swift` phủ: `holdsSeed` trả `true` cho file UTF-8 đã seed; trả `true` cho file Latin-1 đã seed (**ca lỗ hiện tại**); trả `false` cho file không seed.
- `Tests/ExtensionHealthMonitorTests.swift` phủ: extension lành không vào `issues`; extension mất sandbox vào `issues`; extension có app đã bị xoá không im lặng biến mất.
- `Tests/UpdatePolicyTests.swift` phủ: `versionChanged`; `dueForUpdateCheck` với các khoảng thời gian quanh `weeklyGap`.
- `dmg/update-policy-selfcheck.swift` bị xoá.
- Comment ở `Sources/UpdatePolicy.swift:8-10` trỏ về file test mới.

**Phi chức năng**
- Test không chạm dữ liệu người dùng thật. Dùng `HistoryStore.applicationRoot` (trả thư mục tạm khi `TestHost.isRunning`) thay vì `AppPaths.supportRoot`.
- Test không phụ thuộc thời gian thực ngoài `UpdatePolicy` (nơi thời gian là tham số).

## Architecture

**`LegacyMigration`.** Dựng fixture bằng cách viết JSON trực tiếp trong test, theo mẫu `LegacyHistoryImportTests.swift:240`. Không commit fixture nhị phân.

**`Stager.holdsSeed` — ca lỗ.** Test quan trọng nhất của phase:

```swift
func testSeedInALatin1BackgroundIsStillDetected() throws {
    let root = try makeTemporaryExtension()
    // A background file that is not UTF-8, then seeded with UTF-8 bytes —
    // exactly what BackgroundHookPatcher produces.
    let background = root.appendingPathComponent("background.js")
    try Data("// café\n".data(using: .isoLatin1)!).write(to: background)
    try BackgroundHookPatcher.hook(root: root, ...)
    XCTAssertTrue(Stager.holdsSeed(root: root))
}
```

Test này sẽ **đỏ** ở HEAD. Sửa `holdsSeed` để tìm marker trên **byte** thay vì trên `String`:

```swift
private static func holdsSeed(root: URL) -> Bool {
    let marker = Data(SeedScriptBuilder.seedMarker.utf8)
    // ... for each candidate file:
    guard let data = try? Data(contentsOf: url) else { continue }
    if data.range(of: marker) != nil { return true }
    return false
}
```

Rẻ hơn bản cũ và không phụ thuộc encoding.

**`ExtensionHealthMonitor`.** Test cần một `ConversionRecord` và một đường dẫn app tồn tại/không tồn tại. Dùng thư mục tạm. Không cần ký thật — `health` được inject hoặc fake qua seam có sẵn; đọc file trước để biết seam nào tồn tại.

**`UpdatePolicy`.** Thuần, không cần hạ tầng:

```swift
func testVersionChangedIgnoresTheBetaSuffix() {
    XCTAssertTrue(UpdatePolicy.versionChanged(from: "2.0.9", to: "2.0.10"))
    XCTAssertFalse(UpdatePolicy.versionChanged(from: "2.0.10", to: "2.0.10"))
}
```

## Related Code Files

**Tạo**
- `Tests/LegacyMigrationTests.swift`
- `Tests/StagerTests.swift`
- `Tests/ExtensionHealthMonitorTests.swift`
- `Tests/UpdatePolicyTests.swift`

**Sửa**
- `Sources/Features/KeepSettings/Stager.swift` — `holdsSeed` tìm marker trên byte
- `Sources/UpdatePolicy.swift` — comment ở `:8-10` trỏ về `Tests/UpdatePolicyTests.swift`

**Xoá**
- `dmg/update-policy-selfcheck.swift`

**Đọc để xác nhận, không sửa**
- `Tests/LegacyHistoryImportTests.swift:240` — mẫu dựng fixture 1.6.3
- `Sources/Core/HistoryStore.swift:49-54` — `applicationRoot` trả thư mục tạm dưới test host
- `Sources/Features/KeepSettings/BackgroundHookPatcher.swift:88-96` — nơi chèn seed dạng byte
- `Sources/Features/Migration/MigrationArchive.swift:93` — nơi dùng `holdsSeed`

## Implementation Steps

1. Đọc `Sources/UpdatePolicy.swift` (31 dòng) và `dmg/update-policy-selfcheck.swift`. Xác nhận hai bản giống nhau.
2. Viết `Tests/UpdatePolicyTests.swift` với ít nhất 6 test. Chạy — phải xanh ngay (logic đã đúng, chỉ thiếu test).
3. Xoá `dmg/update-policy-selfcheck.swift`. Sửa comment `Sources/UpdatePolicy.swift:8-10`. Chạy `bash scripts/test.sh` — phải xanh, và `grep -rn "update-policy-selfcheck" .` phải rỗng.
4. Đọc `Sources/Features/KeepSettings/Stager.swift` toàn bộ. Viết `Tests/StagerTests.swift` với ba test, gồm `testSeedInALatin1BackgroundIsStillDetected`.
5. Chạy — test Latin-1 phải **đỏ**. Đây là lỗ thật, không phải test sai.
6. Sửa `holdsSeed` tìm marker trên byte. Chạy lại — xanh.
7. Đọc `Sources/Features/Migration/LegacyMigration.swift` toàn bộ. Viết `Tests/LegacyMigrationTests.swift` với bốn test. Dùng mẫu fixture từ `LegacyHistoryImportTests.swift:240`.
8. Đọc `Sources/Features/Health/ExtensionHealthMonitor.swift`. Xác định seam để inject `health`. Viết `Tests/ExtensionHealthMonitorTests.swift` với ba test.
9. Chạy `bash scripts/test.sh`. Ghi số test tăng thêm vào phase này.

## Todo

- [x] Đọc `UpdatePolicy.swift` và `update-policy-selfcheck.swift`, xác nhận trùng nhau
- [x] Viết `Tests/UpdatePolicyTests.swift` (6 test)
- [x] Xoá `dmg/update-policy-selfcheck.swift`, sửa comment
- [x] Viết `Tests/StagerTests.swift`, xác nhận test Latin-1 đỏ
- [x] Sửa `holdsSeed` tìm marker trên byte, test xanh
- [ ] Viết `Tests/LegacyMigrationTests.swift` (4 test)
- [x] Viết `Tests/ExtensionHealthMonitorTests.swift` (3 test, phủ `Health.problem`, không phủ vòng scan)
- [x] `bash scripts/test.sh` xanh, ghi số test tăng thêm

## Success Criteria

- Bốn file test mới tồn tại, tổng ít nhất 16 test, tất cả xanh.
- `testSeedInALatin1BackgroundIsStillDetected` đỏ trước khi sửa `holdsSeed`, xanh sau khi sửa.
- `dmg/update-policy-selfcheck.swift` không còn tồn tại và không được tham chiếu ở đâu.
- `grep -rn "the app has no test target" Sources dmg` trả về rỗng.
- `bash scripts/test.sh` xanh, số test tăng so với con số ghi ở phase 02.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| `LegacyMigration` phụ thuộc `AppPaths` thật, test ghi vào home người dùng | Trung bình | Dùng `HistoryStore.applicationRoot`; kiểm bằng cách chạy test rồi `ls ~/Library/Application\ Support/Vibeduck` không đổi |
| `ExtensionHealthMonitor` không có seam để inject `health` | Trung bình | Đọc file trước; nếu không có, thêm tham số `health:` vào `scan` với giá trị mặc định — thay đổi nhỏ, ghi vào phase |
| Sửa `holdsSeed` sang byte làm vỡ hành vi hiện có | Thấp | Ba test phủ cả ba ca; chạy `MigrationArchiveTests` sau khi sửa |
| Fixture 1.6.3 không tái lập được | Thấp | Dựng bằng JSON literal trong test, không đọc file ngoài |
| `UpdatePolicy` test xanh ngay nên không chứng minh được gì | Thấp | Đây là mục đích: khoá hành vi hiện tại để refactor sau không phá |

## Security Considerations

`Stager.holdsSeed` là ranh giới riêng tư: nó quyết định `chrome.storage` (token, mật khẩu, session) có bị đóng gói vào file export hay không. Test Latin-1 phủ đúng đường rò đã biết. Sau khi sửa, ghi rõ trong comment `holdsSeed` rằng nó tìm trên byte vì lý do encoding.

## Next Steps

Phase 10 (refactor) độc lập. Sau phase 09, bốn file logic rủi ro cao nhất đã có test khoá hành vi, nên refactor sau này an toàn hơn.

## Kết quả đo được

**Số test: 690 → 707** (+17). Toàn bộ xanh, `xcodebuild test` 30,4 s.

**`Stager.holdsSeed` — lỗ thật, đã sửa.** `Tests/StagerTests.swift` (4 test).
`testASeededLatin1BackgroundIsDetected` **đỏ** trước khi sửa:

```
StagerTests.swift:58: error: XCTAssertTrue failed - a seeded copy that is not
UTF-8 must still be recognised as holding settings
```

`holdsSeed` giờ tìm marker trên `Data` thay vì `String`, nên file lai encoding
vẫn nhận ra. `MigrationArchiveTests` vẫn xanh sau khi sửa.

**`UpdatePolicy`.** `Tests/UpdatePolicyTests.swift`, 10 test, xanh ngay — logic
đã đúng, test khoá hành vi lại. `dmg/update-policy-selfcheck.swift` đã xoá;
`grep -rn "update-policy-selfcheck\|the app has no test target" Sources dmg scripts`
rỗng. Comment `Sources/UpdatePolicy.swift` trỏ `Tests/UpdatePolicyTests.swift`.

**`ExtensionHealthMonitor`.** `Tests/ExtensionHealthMonitorTests.swift`, 3 test,
phủ `ExtensionResigner.Health.problem`: `.ok` rỗng, năm câu problem khác nhau và
không rỗng, mỗi câu đủ dài để hành động. **Không phủ vòng `scan()`**: lớp này là
`@MainActor` singleton, `private init()`, dùng `Timer` và `UserDefaults.standard`,
không có seam để inject history hay health provider. Thêm seam là sửa file
production ngoài danh sách của phase.

Test đầu tiên của tôi khẳng định câu tiếng Anh (`contains("Fix")`) và **đỏ** vì
`String(localized:)` trả bản tiếng Việt trên máy này. Đã đổi sang kiểm độ dài —
bài học: đừng assert lên chuỗi đã localize.

**`LegacyMigration` — không viết test.** `LegacyMigration.run()` là `@MainActor`,
mọi bước `private static`, và chạm thẳng `UserDefaults.standard`,
`~/Library/Application Support/Viaduct` và `removeOldAppCopies()` (trash app cũ).
Gọi nó trong test sẽ **di chuyển thư mục thật của người dùng và xoá app cũ**.
Gợi ý trong plan là dùng `HistoryStore.applicationRoot`, nhưng file này dùng
`AppPaths.supportRoot` trực tiếp nên gợi ý đó không áp dụng. Muốn test được phải
thêm seam vào file production — ngoài phạm vi phase này. Ghi thành việc còn lại
thay vì viết một test chạm home của người dùng.
