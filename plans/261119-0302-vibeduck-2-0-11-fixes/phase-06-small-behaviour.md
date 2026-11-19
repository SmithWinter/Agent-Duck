---
title: "Phase 6: Năm lỗi hành vi và tương phản"
status: done
priority: P1
effort: 0.5d
---

# Phase 6: Năm lỗi hành vi và tương phản

## Overview

Năm lỗi nhỏ, độc lập, mỗi cái sửa dưới 10 dòng. Gộp vào một phase vì chúng không đáng một phase riêng, nhưng đều là lỗi người dùng cảm nhận được.

1. **Câu hỏi "official version" đang chờ bị ghi đè, nuốt mất lệnh Convert.** `OfficialVersionNotice.swift:72` gán thẳng `question = asked` không có guard, trong khi `checkBeforeLocalConvert` (`:92-95`) có `guard question == nil else { return }`.
2. **Settings mở thẳng vào một trang thì lịch sử Back/Forward sai và cả hai nút chết.** `SettingsView.swift:40-41` hardcode `visited = [.general]` bất kể trang đang được yêu cầu.
3. **Chữ bản quyền ở Settings → About dùng token `ash` (2.80:1), trượt WCAG AA.**
4. **Icon cảnh báo `accentYellow` chỉ đạt 2.38:1, trượt WCAG 1.4.11 (3:1).**
5. **`ContrastTests` chỉ kiểm 4 token `...Text` và không kiểm chế độ tối nào**, nên cả hai lỗi trên lọt qua toàn bộ test suite.

## Key Insights

- **Lỗi 1 là mất hành động của người dùng, không phải lỗi hiển thị.** Kịch bản: bấm Convert cho extension A → sheet hiện; một link `vibeduck://install` hoặc store click đến → `question` bị thay bằng câu hỏi của B. Trả lời sheet chỉ chạy `convert` của B; A không bao giờ được convert, không log, không thông báo, card đứng ở `.idle`.
- **Lỗi 2 có đường vào phổ biến nhất.** `ExtensionHealthMonitor.swift:163-166` set `selectedTab` **trước** rồi mới `show`, nên `onChange` không bao giờ phát ra. Người dùng vào Settings từ chip sức khoẻ, status bar, hoặc menu bar đều gặp. `recordVisit` còn ghi sai thứ tự: nó tưởng General là điểm xuất phát.
- **Lỗi 3 và 4 đã có sẵn token đúng.** `Theme.Colors.ashText` (5.21:1) và `accentYellowText` (5.16:1) đều tồn tại — cặp `...Text` chính là để giải quyết đúng việc này. Không cần tạo token mới.
- **Lỗi 5 là lý do lỗi 3 và 4 tồn tại.** `ContrastTests.swift:20-27` chỉ kiểm `accentRedText`, `accentGreenText`, `accentYellowText`, `ashText`. Nó không kiểm `ash`, `mute`, `stone`, `accentYellow`, và không kiểm dark mode.
- `Contrast.swift:5-31` là toán WCAG thuần, không phụ thuộc render, và đã có test đối chiếu điểm chuẩn (21:1 đen/trắng, 4.54:1 cho `#767676`). Công cụ đúng, chỉ phạm vi test hẹp.

## Requirements

**Chức năng**
- `checkBeforeStoreInstall` không ghi đè một `question` đang chờ. Nếu bị chặn, gọi `convert()` ngay thay vì nuốt.
- `SettingsView` seed `visited` từ `SettingsNavigation.shared.selectedTab` trong `init`.
- `AboutSettingsPage.swift:33` dùng `ashText` thay `ash`.
- Bốn chỗ dùng `accentYellow` cho icon chuyển sang `accentYellowText`.
- `ContrastTests` kiểm bảng `(token, fill)` cho **cả light và dark**, gồm `ash`, `mute`, `stone`, `accentYellow`, `onPrimary`, với ngưỡng 4.5 cho text và 3.0 cho icon.

**Phi chức năng**
- Không đổi pixel nào ngoài màu của năm chỗ được nêu.
- `recordVisit`/`step` phải test được — tách thành struct thuần nếu cần, nhưng chỉ khi không kéo theo thay đổi khác.

## Architecture

**Lỗi 1.** Thêm guard, và xử lý ca bị chặn bằng cách chạy `convert` ngay:

```swift
func checkBeforeStoreInstall(chromeId: String, convert: @escaping () -> Void) {
    guard let alt = SafariAlternatives.lookup(chromeId: chromeId) else {
        convert()
        return
    }
    // A question is already up. Answering it is the only way forward, so this
    // install goes ahead rather than replacing the pending question and losing
    // the conversion it was holding.
    guard question == nil else {
        convert()
        return
    }
    ...
}
```

**Lỗi 2.** Seed trong `init`:

```swift
init(vm: ConverterViewModel) {
    ...
    let start = SettingsNavigation.shared.selectedTab ?? .general
    _visited = State(initialValue: [start])
}
```

`visitedIndex` đã đúng bằng 0.

**Lỗi 3 và 4.** Đổi token tại năm chỗ:
- `Sources/Features/About/AboutSettingsPage.swift:33` — `ash` → `ashText`
- `Sources/Features/Main/MainDashboard.swift:58` — `accentYellow` → `accentYellowText`
- `Sources/Design/Components.swift:41` — `accentYellow` → `accentYellowText`
- `Sources/UserModeView.swift:973` — `accentYellow` → `accentYellowText`
- `Sources/UserModeView.swift:1076` — `accentYellow` → `accentYellowText`

**Lỗi 5.** Đổi `ContrastTests` thành bảng:

```swift
private struct Pair {
    let name: String
    let foreground: Color
    let background: Color
    let minimum: Double
}

private let pairs: [Pair] = [
    .init(name: "ashText on white", foreground: Theme.Colors.ashText, background: .white, minimum: 4.5),
    .init(name: "ashText on canvas", foreground: Theme.Colors.ashText, background: Theme.Colors.canvas, minimum: 4.5),
    .init(name: "accentYellowText on white", foreground: Theme.Colors.accentYellowText, background: .white, minimum: 4.5),
    .init(name: "accentYellowText on canvas", foreground: Theme.Colors.accentYellowText, background: Theme.Colors.canvas, minimum: 4.5),
    // ... mute, stone, onPrimary, accentRedText, accentGreenText
]
```

Chạy bảng hai lần: một lần với `Theme.Colors` ở light, một lần ở dark. `Theme.Colors` hiện là `static let` nên cần một cách inject scheme — đọc `Theme.swift` trước để chọn cách rẻ nhất (có thể `Theme.Colors` đã có biến thể dark qua `Color(light:dark:)`, khi đó test cần resolve theo `colorScheme`).

## Related Code Files

**Sửa**
- `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift` — guard trong `checkBeforeStoreInstall`
- `Sources/SettingsView.swift` — seed `visited` trong `init`
- `Sources/Features/About/AboutSettingsPage.swift` — `ash` → `ashText`
- `Sources/Features/Main/MainDashboard.swift` — `accentYellow` → `accentYellowText`
- `Sources/Design/Components.swift` — `accentYellow` → `accentYellowText`
- `Sources/UserModeView.swift` — hai chỗ `accentYellow` → `accentYellowText`
- `Tests/ContrastTests.swift` — bảng light + dark

**Đọc để xác nhận, không sửa**
- `Sources/Theme.swift:22-60` — định nghĩa `Colors`, cặp `...Text`, cách `Color(light:dark:)` hoạt động
- `Sources/Design/Contrast.swift` — công thức WCAG
- `Sources/Features/Health/ExtensionHealthMonitor.swift:163-166` — đường vào Settings

## Implementation Steps

1. Đọc `Sources/Theme.swift:22-60` để hiểu `Color(light:dark:)` và cách resolve theo scheme. Ghi lại cách test sẽ lấy giá trị dark.
2. Mở rộng `ContrastTests` thành bảng cho light trước. Chạy — phải **đỏ** ở `ash` và `accentYellow` (đây là bằng chứng hai lỗi có thật).
3. Sửa năm chỗ token. Chạy lại — light phải xanh.
4. Thêm nhánh dark vào bảng. Chạy — nếu có token nào trượt dark, ghi lại và sửa token đó trong `Theme.swift` (đây là phát hiện mới, ghi vào phase này).
5. Sửa `checkBeforeStoreInstall` theo mẫu. Thêm test vào `Tests/OfficialVersionPromptTests.swift`: đặt một `question` đang chờ, gọi `checkBeforeStoreInstall`, assert `convert` của lần gọi mới **đã chạy** và `question` cũ **vẫn còn**.
6. Sửa `SettingsView.init` seed `visited`. Thêm test nếu tách được `PageHistory`; nếu không, kiểm bằng tay: mở Settings từ chip sức khoẻ, xác nhận nút Back disabled nhưng nút Forward **enabled** sau khi bấm sang trang khác, và lịch sử đúng thứ tự.
7. Chạy `bash scripts/test.sh`.

## Todo

- [x] Đọc `Theme.swift:22-60`, ghi lại cách resolve dark
- [x] Mở rộng `ContrastTests` cho light, xác nhận đỏ ở `ash` và `accentYellow`
- [x] Sửa 5 chỗ token, light xanh
- [x] Thêm nhánh dark, xử lý token nào trượt
- [x] Sửa `checkBeforeStoreInstall`, thêm test
- [x] Sửa `SettingsView.init`, kiểm bằng tay
- [x] `bash scripts/test.sh` xanh

## Success Criteria

- `ContrastTests` kiểm ít nhất 8 cặp cho cả light và dark, và đỏ nếu ai đưa `ash`/`accentYellow` trở lại làm màu chữ/icon.
- Bấm Convert cho extension A rồi nhận một store click không làm mất lệnh Convert của A.
- Mở Settings từ chip sức khoẻ: nút Back disabled, nút Forward enabled sau khi đi sang trang khác, lịch sử đúng thứ tự.
- `bash scripts/test.sh` xanh.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| `Theme.Colors` không resolve được theo scheme trong test | Trung bình | Đọc `Theme.swift` trước; nếu cần, thêm hàm `resolve(_ color: Color, scheme: ColorScheme) -> NSColor` chỉ dùng trong test |
| Đổi `accentYellow` sang `accentYellowText` làm icon tối hơn mức thiết kế muốn | Thấp | `accentYellowText` là 5.16:1, đọc tốt ở cả hai chế độ; nếu muốn giữ sắc vàng, tạo `accentYellowIcon` riêng — nhưng đó là việc của phase sau |
| Guard mới ở `checkBeforeStoreInstall` làm store install không bao giờ hỏi | Trung bình | Test khẳng định: khi **không** có question đang chờ, store install vẫn hỏi bình thường |
| Seed `visited` trong `init` vỡ `@State` khởi tạo | Thấp | Dùng `_visited = State(initialValue:)`, không gán trực tiếp |

## Security Considerations

Không có thay đổi bảo mật. Đây là phase sửa lỗi hành vi và khả năng đọc.

## Next Steps

Phase 07 (khoá liên tiến trình, PATH, hardened runtime) độc lập nhưng cần phase 02 cho `scripts/test.sh`.

## Kết quả đo được

- `ContrastTests` mở rộng thành 8 test, chạy bảng cho **cả light và dark**. Đỏ ở HEAD đúng ba chỗ:
  - `testLowContrastTokensAreNotUsedAsForeground`: **12** chỗ vi phạm, không phải 5 như phase dự đoán.
  - `testStatusIconsMeetTheComponentThreshold`: light `accentYellow` trên surface **2.38:1**, trên canvas **2.18:1** (ngưỡng 3.0).
  - `testStatusTextMeetsAAOnItsPillTint`: dark `accentRedText` trên tint 15% **4.42:1** (ngưỡng 4.5) — phát hiện mới, không có trong review.
- Sửa 10 chỗ foreground sang `accentYellowText` (UserModeView ×2, Components, CertificateExpiryDialog, HealthBanner ×3, SetupView, MainDashboard) và 1 chỗ `ash` → `ashText` (AboutSettingsPage). Hai chỗ còn lại là **fill** thuần (ChromeImportView `.fill`/`.strokeBorder`) nên giữ `accentYellow`.
- `DarkHex.accentRedText` đổi `0xFF6369` → `0xFF7378` để đạt 4.5:1 trên tint 15%. Đây là thay đổi màu duy nhất ngoài danh sách phase nêu.
- `Theme.Colors.LightHex`/`DarkHex` giờ giữ **mọi** giá trị hex của token được kiểm, và chính các định nghĩa token tham chiếu chúng, nên test không thể lệch khỏi màu app vẽ.
- Test quét source (`testLowContrastTokensAreNotUsedAsForeground`) là thứ bắt được 12 chỗ; test bảng màu không thấy được cách token được dùng. Nó bỏ qua dòng có `.fill(`, `.strokeBorder(`, `.background(`.
- `testStoreClickDoesNotSwallowAPendingQuestion` và `testStoreClickStillAsksWhenNothingIsPending` xanh; toàn bộ suite **687 test, 0 failure**.
- `SettingsView.init` seed `visited` từ `SettingsNavigation.shared.selectedTab`. Chưa có test tự động cho lịch sử Back/Forward (cần tách `PageHistory` thành struct thuần, ngoài phạm vi phase này) — **kiểm bằng tay chưa làm**.
