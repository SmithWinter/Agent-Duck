---
title: "Phase 10: Tách ba god object"
status: todo
priority: P2
effort: 3d
---

# Phase 10: Tách ba god object

## Overview

Ba file lớn nhất repo, mỗi file gánh 6 trách nhiệm không liên quan:

| | Dòng | `@State`/`@Published` | Member private | Trách nhiệm |
|---|---|---|---|---|
| `ConverterViewModel` (+3 extension) | 1.230 | 22 | 62 | state UI, điều phối engine, ghi lịch sử+stats, gate Xcode, vòng đời app, chọn file/retry/cancel |
| `SettingsView` | 915 | 17 | 74 | sidebar, page history, 4 trang, cert dialog, re-sign đơn, re-sign all, fix all, store check, search, 2 sheet |
| `UserModeView` | 810 | 11 | 54 | header, drop card 5 trạng thái, CTA 6 nhánh, Xcode gate 4 nhánh, report upload, drop/paste routing, batch, store-link |

Đây là phase dài nhất và ít khẩn cấp nhất. Nó có thể lùi sang 2.0.12 nếu đợt A/B trượt tiến độ.

## Key Insights

- **`ConverterViewModel` không thể test.** Nó tự đọc bốn singleton trong thân hàm: `WebStoreDownloadState.shared` (`:258`, `:269`), `ConversionQueue.shared` (`:268`), `OfficialVersionPrompt.shared` (`:270`, `:319`), `ExtensionHealthMonitor.shared` (`:523`). Tám file test có tham chiếu nó nhưng **không file nào test chính nó**.
- **`SettingsView` re-render toàn bộ 915 dòng mỗi lần `bulkStatus` đổi.** Một lần "Fix All" với 20 extension gây khoảng 20 lần invalidate toàn cây Settings. Cùng lý do đó khiến không thể test logic thuần (page history, retry label, report state) vì nó bị nhúng trong View.
- **`userRunEnded` là một slot duy nhất.** `ConversionQueue.swift:277` chiếm nó và trả lại `nil` ở `:391`. Bất kỳ ai sau này muốn quan sát "một lần chạy kết thúc" sẽ ghi đè slot đó và **batch im lặng dừng tiến** — không crash, không log. `ConversionQueueFlowTests` tự gán `userRunEnded` nên không bao giờ chạy qua đường này. **Phải sửa việc này trước khi tách `ConverterViewModel`.**
- **`RunRecorder` là phần dễ tách nhất.** `recordFinishedRun` (`:471-532`) và `recordStat` (`:534-564`) ít phụ thuộc UI nhất và đã có test gián tiếp qua `ConversionStatsTests`. Bắt đầu từ đây.
- **`DropRouter` và `PageHistory` chứa logic thật, không phải layout.** Tách hai khối này trước, phần layout tách sau.
- **`SettingsCard`/`SettingsRow`/`SettingsDivider` (185 dòng) đã được dùng ngoài `SettingsView.swift`** — ở `AdvancedSettingsPage`, `AboutSettingsPage`, `ExtensionDetailSheet`, `MigrationArchive`. Chúng nên ở `Sources/Design/Components.swift`, nơi đã có `StatusPill` cùng loại.

## Requirements

**Chức năng**
- `userRunEnded` thành mảng observer: `private var runEndObservers: [(RunEnd) -> Void]` cộng `func onRunEnded(_:)`. `ConversionQueue` dùng API mới.
- `RunRecorder` là type riêng, có test riêng, không phụ thuộc SwiftUI.
- `PageHistory` là struct thuần, có test riêng.
- `DropRouter` là `@MainActor struct` nhận `vm` và closure `onRejection`, có test riêng.
- `SettingsCard`/`SettingsRow`/`SettingsDivider` chuyển sang `Sources/Design/Components.swift`.
- `ConverterViewModel` dưới 400 dòng sau khi tách.

**Phi chức năng**
- Không đổi hành vi người dùng thấy được. Đây là refactor, không phải feature.
- Mỗi bước tách là một commit riêng, `bash scripts/test.sh` xanh sau mỗi commit.
- Không tách quá một trách nhiệm mỗi commit.

## Architecture

**Thứ tự thực hiện (quan trọng — mỗi bước độc lập, có thể dừng giữa chừng):**

1. `userRunEnded` → mảng observer. Không tách gì, chỉ đổi cơ chế. Rủi ro thấp, mở đường cho phần còn lại.
2. `RunRecorder` ra khỏi `ConverterViewModel`. Có test riêng ngay.
3. `PageHistory` ra khỏi `SettingsView`. Có test riêng ngay.
4. `DropRouter` ra khỏi `UserModeView`. Có test riêng ngay.
5. `SettingsCard`/`SettingsRow`/`SettingsDivider` sang `Design/Components.swift`.
6. `SigningGate` ra khỏi `ConverterViewModel` (6 `@Published` chữ ký + toàn bộ `+Xcode.swift`).
7. `InputPicker` ra khỏi `ConverterViewModel` (`pickInput`/`selectInput`/`reconvert`/`retry`/`cancel`).
8. `ConversionRunState` ra khỏi `ConverterViewModel` (22 `@Published` + `RunEnd` + các computed `hasActiveAttempt`/`canPickInput`/`canStartNewFlow`).
9. `SettingsExtensionsModel` ra khỏi `SettingsView` (`health`, `resigningIDs`, `bulkStatus`, `storeCheckStatus`, `query`, `onlyProblems` + các action).
10. Tách các trang Settings thành file riêng.

Bước 1–5 làm được trong 1 ngày và đã cắt được phần lớn giá trị. Bước 6–10 là phần còn lại.

**`userRunEnded` → observer:**

```swift
private var runEndObservers: [(RunEnd) -> Void] = []

func onRunEnded(_ observer: @escaping (RunEnd) -> Void) {
    runEndObservers.append(observer)
}

private func notifyRunEnded(_ end: RunEnd) {
    for observer in runEndObservers { observer(end) }
}
```

`ConversionQueue` đổi `vm.userRunEnded = { ... }` thành `vm.onRunEnded { [weak self] end in self?.runEnded(end) }`. Không cần cơ chế gỡ observer vì `ConversionQueue` là singleton sống cùng app — nhưng ghi comment nêu rõ điều đó.

**`RunRecorder`:**

```swift
@MainActor
struct RunRecorder {
    let history: ConversionHistory
    let stats: ConversionStatsStore

    func record(_ end: RunEnd, request: ConversionRequest, ...) { ... }
}
```

Nhận `history` và `stats` qua init, không đọc singleton. Đây là điều kiện để test được.

## Related Code Files

**Sửa**
- `Sources/ConverterViewModel.swift` — giảm xuống dưới 400 dòng
- `Sources/ConverterViewModel+Xcode.swift` — chuyển vào `SigningGate`
- `Sources/ConverterViewModel+Lifecycle.swift` — giữ hoặc chuyển vào `LaunchCoordinator`
- `Sources/SettingsView.swift` — giảm xuống dưới 400 dòng
- `Sources/UserModeView.swift` — giảm xuống dưới 400 dòng
- `Sources/Features/Shared/ConversionQueue.swift` — dùng `onRunEnded`
- `Sources/Design/Components.swift` — nhận ba component Settings

**Tạo**
- `Sources/Conversion/RunRecorder.swift`
- `Sources/Features/Settings/PageHistory.swift`
- `Sources/Features/Main/DropRouter.swift`
- `Sources/Features/Settings/SigningGate.swift`
- `Sources/Features/Main/InputPicker.swift`
- `Sources/Conversion/ConversionRunState.swift`
- `Sources/Features/Settings/SettingsExtensionsModel.swift`
- `Tests/RunRecorderTests.swift`
- `Tests/PageHistoryTests.swift`
- `Tests/DropRouterTests.swift`

**Không sửa**
- `Sources/Features/Shared/ConversionQueueView.swift` — chỉ đổi call site nếu cần

## Implementation Steps

1. **Bước 1.** Đổi `userRunEnded` thành mảng observer. Cập nhật `ConversionQueue.swift:277` và `:391`. Chạy `bash scripts/test.sh`. Commit.
2. **Bước 2.** Tạo `Sources/Conversion/RunRecorder.swift`. Chuyển `recordFinishedRun` và `recordStat` vào. Nhận `history`/`stats` qua init. Tạo `Tests/RunRecorderTests.swift` với ít nhất 4 test. Chạy test. Commit.
3. **Bước 3.** Tạo `Sources/Features/Settings/PageHistory.swift` là struct thuần. Chuyển `recordVisit`/`step` vào. Tạo `Tests/PageHistoryTests.swift` phủ: ghi tuần tự, lùi, tiến, ghi sau khi lùi cắt nhánh. Chạy test. Commit.
4. **Bước 4.** Tạo `Sources/Features/Main/DropRouter.swift`. Chuyển `handleDrop`/`acceptSingleDrop`/`startBatch`/`handleDroppedWebURL`/`handlePaste`/`handlePasteCommand`/`refuseDrop`/`reselect`. Tạo `Tests/DropRouterTests.swift`. Chạy test. Commit.
5. **Bước 5.** Chuyển `SettingsCard`/`SettingsRow`/`SettingsDivider` sang `Sources/Design/Components.swift`. Chạy test. Commit.
6. **Bước 6–10.** Mỗi bước một commit, chạy `bash scripts/test.sh` trước khi commit. Nếu một bước làm đỏ test mà không sửa được trong 30 phút, hoàn nguyên bước đó và ghi lý do vào phase này.
7. Sau bước 10, kiểm `wc -l` trên ba file gốc. Ghi con số vào phase này.

## Todo

- [ ] Bước 1: `userRunEnded` → mảng observer, commit
- [ ] Bước 2: `RunRecorder` + test, commit
- [ ] Bước 3: `PageHistory` + test, commit
- [ ] Bước 4: `DropRouter` + test, commit
- [ ] Bước 5: ba component Settings sang `Design/Components.swift`, commit
- [ ] Bước 6: `SigningGate`, commit
- [ ] Bước 7: `InputPicker`, commit
- [ ] Bước 8: `ConversionRunState`, commit
- [ ] Bước 9: `SettingsExtensionsModel`, commit
- [ ] Bước 10: tách các trang Settings, commit
- [ ] Ghi `wc -l` ba file gốc sau khi xong

## Success Criteria

- `ConverterViewModel` dưới 400 dòng.
- `SettingsView` dưới 400 dòng.
- `UserModeView` dưới 400 dòng.
- `RunRecorder`, `PageHistory`, `DropRouter` mỗi cái có file test riêng, tất cả xanh.
- `grep -c "userRunEnded" Sources` bằng 0.
- Không hành vi người dùng nào thay đổi: chạy app, thực hiện một conversion, một batch hai extension, một re-sign, một lần mở Settings từ chip sức khoẻ — tất cả phải như trước.
- `bash scripts/test.sh` xanh sau mỗi commit.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| Refactor làm thay đổi hành vi mà test không bắt được | **Cao** | Kiểm bằng tay sau mỗi bước 2–5; chạy app thật, không chỉ test |
| Tách `ConversionRunState` làm vỡ binding của view | Cao | Để bước 8 cuối cùng; các bước trước đã giảm tải nên bước này dễ hơn |
| Một bước không sửa được trong 30 phút | Trung bình | Hoàn nguyên bước đó, ghi lý do, chuyển sang bước khác. Không cố ép |
| `userRunEnded` đổi sang observer làm `ConversionQueue` không còn nhận được event | Trung bình | Test `ConversionQueueFlowTests` phải xanh; nếu nó tự gán `userRunEnded`, cập nhật sang `onRunEnded` |
| Phase kéo dài quá 3 ngày | Trung bình | Bước 1–5 là điểm dừng tự nhiên; bước 6–10 lùi sang 2.0.12 |

## Security Considerations

Không có thay đổi bảo mật. Chú ý không vô tình làm lộ dữ liệu qua việc đổi nơi lưu state: `ConversionRunState` vẫn phải là `@MainActor`, và không được đọc singleton trong `body`.

## Next Steps

Sau phase 10, ba file lớn nhất repo đều dưới 400 dòng và logic thuần đã tách ra chỗ test được. Đây là điều kiện để các finding P2 còn lại (gộp button style, dọn `Features/Shared/`, gộp `RecentConversions` với danh sách Settings) làm được mà không chồng chéo.
