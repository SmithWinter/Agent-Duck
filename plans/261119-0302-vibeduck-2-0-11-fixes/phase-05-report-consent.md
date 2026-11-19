---
title: "Phase 5: Consent và redaction của form báo lỗi"
status: done
priority: P1
effort: 1d
---

# Phase 5: Consent và redaction của form báo lỗi

## Overview

Ba lỗi trong cùng một đường: dữ liệu rời máy mà người dùng không biết đầy đủ, và bộ lọc không che được những gì nó tuyên bố đã che.

1. **Sheet chỉ cho xem khối stats, nhưng POST kèm toàn bộ báo cáo chẩn đoán.** `FeedbackSheet.swift:70-80` render đúng `StatsReport.statsBlock(entries)`. `ReportUploader.swift:41-45` dựng payload 7 field, trong đó `report` là toàn bộ `DiagnosticsExport.report(...)` — tên từng extension đã convert, trạng thái Xcode, signing team id, và tối đa 300 dòng log. Không chỗ nào trong app render chuỗi này trước khi gửi.
2. **`LogRedactor` không bịt hostname**, trái với khẳng định ở `DiagnosticsExport.swift:33` ("No account name and no host name reach the file"). Trên macOS mặc định hostname là `<Tên Người>-MacBook-Pro.local` — thường chứa nguyên họ tên.
3. **Path trong `file://` URL thoát khỏi redactor.** Lookbehind `(?<![:/\w])` ở `LogRedactor.swift:33` chặn match khi ký tự trước `/` là `:`, `/`, hoặc word char. `file:///Users/...` có ba dấu `/` liên tiếp nên không vị trí nào thoả — toàn bộ path đứng sau đi nguyên vào báo cáo.

Caption ngay trên khối stats nói *"Nothing here names you or your Mac"*. Câu đó sai ở phạm vi toàn bộ submission.

## Key Insights

- `DiagnosticsExport.report` được gọi ở ba chỗ: gửi đi (`ReportUploader.swift:44`), ghi ra đĩa sau khi gửi thất bại (`FeedbackSheet.swift:143`), và một đường khác cũng chỉ ghi ra đĩa (`UserModeView.swift:530`). Chỉ chỗ đầu tiên thiếu disclosure.
- `LogRedactor.redact` chạy ba luật theo thứ tự: `quotedPath`, `barePath`, rồi `signingName`, rồi thay `accountNames`. Luật hostname phải chạy **trước** luật name, nếu không tên người trong hostname bị cắt vụn trước khi hostname được thay.
- `accountNames` (`:48-53`) chỉ có `NSUserName()` và `lastPathComponent` của home. Thiếu `NSFullUserName()` — họ tên đầy đủ lọt qua mọi ngữ cảnh trừ khi nằm ngay sau `Apple Development: `.
- `ReportEndpoint.url` (`:22-29`) chỉ kiểm `scheme != nil` và `host != nil`, nên `http://` cũng qua. Hiện ATS chặn, nhưng đó là ATS bảo vệ chứ không phải code này.
- `whatHappened` (`ReportUploader.swift:61`) đi thẳng, không qua redactor. Hiện chấp nhận được vì người dùng tự gõ và thấy nó trong `TextEditor` — nhưng `FeedbackSheetState.draftTitle` đã có cơ chế prefill, nên cần một comment chặn người sau prefill luôn `whatHappened`.
- `engineVersion` trong payload là `EnginePin.version` (hằng số ghim), trong khi stats dùng `CLIRunner.cliVersion` (version thật). Hai nguồn sự thật cho cùng một field — report nói dối về engine đã chạy đúng lúc cần dữ liệu đó để chẩn đoán.

## Requirements

**Chức năng**
- `FeedbackSheet` render **đúng chuỗi sẽ gửi** (`DiagnosticsExport.report(DiagnosticsExport.liveInput())`), không phải bản dựng lại, trong một disclosure gập được.
- Caption sửa thành câu đúng phạm vi.
- `LogRedactor` thay hostname (cả dạng có và không có `.local`) bằng `<host>`, chạy trước luật name.
- `LogRedactor` thay path trong `file://` URL bằng `file://<path>`.
- `LogRedactor` che `NSFullUserName()`, tách theo khoảng trắng để che từng token dài ≥ `minimumNameLength`.
- `ReportEndpoint.url` đòi `scheme == "https"`.
- `ReportUploader.payload` dùng `CLIRunner.cliVersion ?? "unknown"` cho `engineVersion`.

**Phi chức năng**
- Disclosure không được làm sheet cao quá màn hình 13 inch. Dùng `DisclosureGroup` gập mặc định.
- Redaction không được làm log khó đọc hơn mức cần: chỉ thay định danh, giữ nguyên phần còn lại.

## Architecture

**Disclosure trong `FeedbackSheet`.** Thêm dưới khối stats:

```swift
DisclosureGroup(isExpanded: $showsFullReport) {
    ScrollView {
        Text(verbatim: DiagnosticsExport.report(DiagnosticsExport.liveInput()))
            .font(Theme.Font.mono())
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(height: 160)
} label: {
    CopyText("feedback.sheet.full_report_label")
        .font(Theme.Font.caption())
}
```

Caption mới: `"These conversions and a redacted log go with it. Nothing here names you or your Mac."` — chỉ đúng sau khi hostname và `file://` đã được bịt.

**Luật hostname trong `LogRedactor`.** Thêm trước vòng lặp path:

```swift
/// The Mac's own name. macOS defaults it to `<Full Name>-MacBook-Pro.local`,
/// so it usually carries the person's name. Replaced before the name rule so
/// the name inside it is not shredded first.
static var hostNames: [String] {
    var names: [String] = []
    if let local = Host.current().localizedName, !local.isEmpty { names.append(local) }
    let host = ProcessInfo.processInfo.hostName
    if !host.isEmpty {
        names.append(host)
        if host.hasSuffix(".local") { names.append(String(host.dropLast(6))) }
    }
    return names
}
```

Thay từng hostname bằng `<host>` bằng `replacingWholeWord` với `minimumNameLength = 1` (hostname luôn đủ dài để không ăn nhầm từ thường).

**Luật `file://`.** Thêm regex chạy **trước** `barePath`:

```swift
private static let fileURL = try! NSRegularExpression(pattern: #"file://[^\s"']*"#)
```

thay bằng `file://<path>`.

**`NSFullUserName`.** Thêm vào `accountNames`, và tách theo khoảng trắng:

```swift
static var accountNames: [String] {
    var names = [NSUserName()]
    let home = FileManager.default.homeDirectoryForCurrentUser.lastPathComponent
    if !home.isEmpty { names.append(home) }
    let full = NSFullUserName()
    if !full.isEmpty {
        names.append(full)
        names.append(contentsOf: full.split(separator: " ").map(String.init))
    }
    return names
}
```

## Related Code Files

**Sửa**
- `Sources/Features/Health/FeedbackSheet.swift` — disclosure, caption, `@State showsFullReport`
- `Sources/Features/Health/LogRedactor.swift` — `hostNames`, luật `file://`, `NSFullUserName`
- `Sources/Features/Health/DiagnosticsExport.swift` — sửa comment ở `:33` cho khớp sự thật
- `Sources/Features/Health/ReportEndpoint.swift` — đòi `https`
- `Sources/Features/Health/ReportUploader.swift` — `engineVersion` thật, comment chặn prefill `whatHappened`
- `Resources/Localization/copy/copy-main.json` — key `feedback.sheet.full_report_label`, sửa `feedback.sheet.stats_caption`
- `Resources/Localization/en.lproj/Copy.strings`, `vi.lproj/Copy.strings` — sinh bởi `gen-copy.py`
- `Tests/LogRedactorTests.swift` — test hostname, `file://`, họ tên đầy đủ
- `Tests/ReportUploaderTests.swift` — test `http://` bị từ chối, test `engineVersion`

**Không sửa**
- `Sources/Features/Health/StatsReport.swift`, `StatsExport.swift` — ngoài phạm vi

## Implementation Steps

1. Viết test đỏ cho `LogRedactor` trước. Ba test:
   - `testHostNameIsReplaced` — `redact("codesign: host Merlins-MacBook-Pro.local rejected", names: [])` phải không còn chứa hostname thật.
   - `testFileURLPathIsReplaced` — `redact("loading file:///Users/x/Projects/secret-ext/manifest.json")` phải không còn `Projects/secret-ext`.
   - `testFullUserNameIsReplaced` — `redact("owner Merlin Dumbledore signed", names: ["Merlin Dumbledore"])` phải không còn `Dumbledore`.
2. Chạy, xác nhận cả ba **đỏ**.
3. Cài `hostNames`, luật `file://`, `NSFullUserName`. Chạy lại, cả ba xanh.
4. Chạy toàn bộ `Tests/LogRedactorTests.swift` — các test cũ phải vẫn xanh. Đặc biệt `testSigningIdentityKeepsTheTeamIdAndDropsTheName` không được vỡ.
5. Thêm test `testHTTPEndpointIsNotConfigured` vào `ReportUploaderTests`. Sửa `ReportEndpoint.url` đòi `https`. Test xanh.
6. Sửa `ReportUploader.payload` dùng `CLIRunner.cliVersion ?? "unknown"`. Thêm test khẳng định `engineVersion` khớp `CLIRunner.cliVersion` khi có, và `"unknown"` khi không.
7. Thêm key `feedback.sheet.full_report_label` vào `copy-main.json` cho cả `en` và `vi`. Sửa `feedback.sheet.stats_caption` cho đúng phạm vi. Chạy `python3 -I scripts/gen-copy.py`.
8. Thêm disclosure vào `FeedbackSheet`. Kiểm bằng mắt: mở sheet, mở disclosure, xác nhận chuỗi hiển thị **giống hệt** chuỗi sẽ gửi (so sánh bằng cách ghi cả hai ra file tạm và `diff`).
9. Sửa comment ở `DiagnosticsExport.swift:33` cho khớp sự thật sau khi đã bịt hostname.
10. Thêm comment ở `ReportUploader.swift:61`: `// User-typed, deliberately not redacted. Do not prefill this from failureSummary.`
11. Chạy `bash scripts/test.sh`.

## Todo

- [x] Viết 3 test đỏ cho `LogRedactor`: hostname, `file://`, họ tên đầy đủ
- [x] Xác nhận cả 3 đỏ ở HEAD
- [x] Cài `hostNames`, luật `file://`, `NSFullUserName`
- [x] `LogRedactorTests` xanh toàn bộ, gồm test signing identity cũ
- [x] Test `http://` bị từ chối, sửa `ReportEndpoint.url`
- [x] `engineVersion` dùng `CLIRunner.cliVersion`, có test
- [x] Thêm key copy mới, sửa caption, chạy `gen-copy.py`
- [x] Thêm disclosure vào `FeedbackSheet`, `diff` chuỗi hiển thị với chuỗi gửi
- [x] Sửa comment `DiagnosticsExport.swift:33`
- [x] Thêm comment chặn prefill `whatHappened`
- [x] `bash scripts/test.sh` xanh

## Success Criteria

- `FeedbackSheet` render đúng chuỗi `DiagnosticsExport.report(...)` sẽ gửi; `diff` giữa chuỗi hiển thị và chuỗi trong payload rỗng.
- Caption không còn khẳng định điều sai.
- `LogRedactor.redact` thay hostname (cả hai dạng), path trong `file://`, và họ tên đầy đủ.
- `ReportEndpoint.isConfigured == false` với `http://`.
- `engineVersion` trong payload khớp `CLIRunner.cliVersion`.
- `bash scripts/test.sh` xanh.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| Luật hostname ăn nhầm từ thường trong log | Trung bình | Chỉ thay hostname khi độ dài ≥ 4 và dùng `replacingWholeWord`; test với log thật |
| Luật `file://` ăn cả `https://` | Thấp | Regex neo vào `file://`; test với `https://` phải không đổi |
| Disclosure làm sheet tràn màn hình 13 inch | Trung bình | `DisclosureGroup` gập mặc định, `frame(height: 160)` cố định |
| `Host.current().localizedName` trả nil trên CI | Cao | `hostNames` trả mảng rỗng khi nil; test không phụ thuộc hostname thật, truyền `names:` tường minh |
| Sửa caption làm lệch `LocalizationParityTests` | Thấp | Chạy `gen-copy.py` và test parity sau khi sửa |

## Security Considerations

Đây là phase về **trung thực của consent**. Nguyên tắc: người dùng phải thấy đúng tập dữ liệu sẽ rời máy, và bộ lọc phải che đúng những gì nó tuyên bố.

Sau phase này, câu trong caption phải đúng theo nghĩa đen. Nếu không bịt được hostname vì lý do nào đó, **sửa caption** chứ không để câu hứa sai — nhưng bịt được thì tốt hơn.

Không log nội dung payload ra console hay file trong lúc test.

## Kết quả đo được

- Năm test mới của `LogRedactor` **đỏ** ở HEAD: `testHostNameIsReplaced`, `testHostNameWithoutTheLocalSuffixIsReplaced`, `testHostNameIsReplacedBeforeTheNameRule`, `testFileURLPathIsReplaced`, `testEachPartOfTheFullNameIsReplaced`. Sau khi sửa: `LogRedactorTests` 30 test xanh.
- Toàn bộ suite: **682 test, 0 failure**.
- Máy này: `NSUserName()` = `merlindumbledore`, `hostName` = `merlindumbledore.local`, `localizedName` = `Merlin's MacBook Air M1`. Vì hostname rút gọn **trùng** tên tài khoản, luật hostname chạy trước đã nuốt luôn tên tài khoản và biến nó thành `<host>`, làm đỏ `ConversionStatsTests.testSubjectDropsTheAccountName`. Sửa: bỏ qua hostname nào trùng một tên trong `names`, để luật tên xử lý — `<user>` nói đúng hơn `<host>`.
- `redact` nhận thêm tham số `hosts:` (mặc định `hostNames`) để test không phụ thuộc hostname thật của máy chạy.
- Disclosure và payload dùng **cùng một biểu thức** `DiagnosticsExport.report(DiagnosticsExport.liveInput())`, nên không có bản dựng lại nào để lệch. Không `diff` được hai chuỗi vì `liveInput()` có timestamp; đây là lý do dùng chung biểu thức thay vì so chuỗi.
- `DiagnosticsExport.swift:33` không cần sửa: câu "No account name and no host name reach the file" giờ đã đúng.

## Next Steps

Phase 06 (năm lỗi nhỏ) độc lập. Sau phase 05, form báo lỗi là đường duy nhất trong app mà người dùng thấy đúng thứ sẽ rời máy trước khi nó rời máy.
