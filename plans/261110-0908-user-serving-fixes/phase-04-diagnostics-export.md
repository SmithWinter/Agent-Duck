---
phase: 04
title: Xuất một file chẩn đoán để gửi kèm báo lỗi
priority: P2
status: ready
effort: 0.5d
owner: subagent-deepseek
---

# Phase 04: Xuất chẩn đoán

## Context

Khi conversion hỏng, người dùng có đúng hai thứ: nút "Copy Log" (chỉ log của lần chạy đó) và một link `help.menu.troubleshooting` mở trang web. Không có gói nào gồm phiên bản app, phiên bản engine, trạng thái Xcode, danh sách extension và tình trạng chữ ký — tức là toàn bộ thứ người nhận báo lỗi cần để chẩn đoán.

App không có telemetry (lựa chọn đúng về privacy). Bù lại phải có đường **người dùng chủ động** gửi chẩn đoán.

## Requirements

### 1. File mới `Sources/Features/Health/DiagnosticsExport.swift`

```swift
import AppKit

/// Gom trạng thái máy thành một báo cáo văn bản để người dùng gửi kèm khi báo lỗi.
/// Không tự gửi đi đâu: chỉ ghi ra file người dùng chọn.
enum DiagnosticsExport {
    struct Input {
        let appVersion: String
        let build: String
        let macOS: String
        let arch: String
        let engineVersion: String?
        let xcodeStatus: String
        let signingTeam: String?
        let records: [ConversionRecord]
        let issues: [ConversionRecord.ID: ExtensionResigner.Health]
        let log: [String]
    }

    /// Báo cáo dạng text. Hàm thuần: không đọc state toàn cục, test được.
    static func report(_ input: Input) -> String

    /// Gom state sống, hỏi chỗ lưu, ghi file. Gọi từ menu Help.
    static func save()
}
```

`report(_:)` xuất ra đúng các mục sau, mỗi mục cách nhau một dòng trống:

```
Vibeduck Diagnostics
Generated: 2026-11-10T09:15:00Z

App
  Version: 2.0.2 (2.0.2)
  macOS: 14.5 (arm64)

Engine
  Version: 1.4.2

Xcode
  Status: ready
  Signing team: ABCDE12345

Extensions (3)
  - Dark Reader — ok
  - 1Password — adHoc: No Apple signature: Safari turns it off every time it quits
  - uBlock Origin — notRegistered: Safari doesn't know about it — Fix to register it again

Recent log (last 200 lines)
  ...
```

Quy tắc:

- `engineVersion == nil` → `Version: not installed`.
- `signingTeam == nil` → `Signing team: none`.
- Record không có trong `issues` → `ok`.
- Log lấy **200 dòng cuối**, giữ nguyên thứ tự. Log rỗng → `(empty)`.
- Không đưa vào báo cáo: đường dẫn tuyệt đối trong home, email, hay bất kỳ thứ gì nhận dạng được người dùng ngoài tên extension. Nếu `record.installedPath` cần thiết, chỉ ghi tên file cuối, không ghi cả đường dẫn.

`save()`:

1. Gom state: `Bundle.main` cho version/build, `ProcessInfo.processInfo.operatingSystemVersionString` cho macOS, `ConverterViewModel.shared.xcodeStatus` (dùng đúng mô tả mà `XcodeGateMessage` đang dùng), `ConverterViewModel.shared.signingTeam`, `CLIRunner.cliVersion`, `ConverterViewModel.shared.history.records`, `ExtensionHealthMonitor.shared.issues`, `ConverterViewModel.shared.logLines`.
2. `NSSavePanel`: tên mặc định `Vibeduck-Diagnostics-<yyyy-MM-dd>.txt`, `allowedContentTypes = [.plainText]`.
3. Ghi UTF-8. Thành công → `NSAlert` với `diagnostics.saved.title` + `diagnostics.saved.body` (đối số là đường dẫn). Lỗi → `diagnostics.failed.title` + `diagnostics.failed.body`.
4. Huỷ panel → không làm gì, không báo.

### 2. `Sources/App.swift`

Trong `CommandGroup(replacing: .help)` (khoảng dòng 528), thêm một `Button` **sau** nút troubleshooting:

```swift
Button(copy("help.menu.export_diagnostics", mode: modes.mode)) {
    DiagnosticsExport.save()
}
```

Không đổi gì khác trong file. Không thêm menu mới.

### 3. File mới `Resources/Localization/copy/copy-diagnostics.json`

| key | standard.en | standard.vi |
|---|---|---|
| `help.menu.export_diagnostics` | `Export Diagnostics…` | `Xuất chẩn đoán…` |
| `diagnostics.saved.title` | `Diagnostics saved` | `Đã lưu chẩn đoán` |
| `diagnostics.saved.body` | `Saved to %@. Attach it when you report a problem.` | `Đã lưu tại %@. Gửi kèm khi bạn báo lỗi.` |
| `diagnostics.failed.title` | `Couldn't write the file` | `Không ghi được tệp` |
| `diagnostics.failed.body` | `Pick another location and try again.` | `Chọn vị trí khác rồi thử lại.` |

Agent mode: cùng nghĩa, giọng đặc vụ. `diagnostics.saved.body` có `%@` — phải giống nhau ở cả 4 biến thể.

### 4. File mới `Tests/DiagnosticsExportTests.swift`

Năm test, dựng `Input` bằng tay:

1. Báo cáo chứa đủ 5 tiêu đề mục: `App`, `Engine`, `Xcode`, `Extensions`, `Recent log`.
2. `engineVersion == nil` → chứa `not installed`.
3. `signingTeam == nil` → chứa `Signing team: none`.
4. Record không có trong `issues` → dòng của nó kết thúc bằng `ok`; record có issue → chứa mô tả của issue đó.
5. Log 250 dòng → báo cáo chỉ chứa 200 dòng cuối (kiểm dòng đầu bị cắt, dòng cuối còn).

## Files

- `Sources/Features/Health/DiagnosticsExport.swift` (mới)
- `Sources/App.swift` (một `Button` trong menu Help)
- `Resources/Localization/copy/copy-diagnostics.json` (mới)
- `Tests/DiagnosticsExportTests.swift` (mới)

**Không sửa:** `Sources/SettingsView.swift`, `Sources/UserModeView.swift`, `Sources/ConversionHistory.swift`, `Sources/Features/Setup/SetupView.swift`, `Resources/Localization/copy/copy.json`, mọi file `.strings`.

## Validation

```bash
python3 -I scripts/gen-copy.py
python3 -I scripts/gen-copy.py --check
xcodegen generate
xcodebuild -scheme Vibeduck -destination 'platform=macOS' test 2>&1 | tail -20
```

Điều kiện đạt:

1. `gen-copy.py --check` exit 0. Số key tuyệt đối phụ thuộc các phase chạy song song — không đối chiếu con số, chỉ cần 5 key của phase này có mặt ở cả 4 bảng.
2. `Tests/DiagnosticsExportTests` chạy 5 test, 0 failure.
3. Toàn suite xanh, zero warning.
4. `grep -c "DiagnosticsExport.save()" Sources/App.swift` → `1`.

Kiểm tay trên Dev build: Help → Export Diagnostics… → lưu ra Desktop → mở file, thấy đủ 5 mục, version đúng 2.0.2, danh sách extension khớp Settings.

## Risks và rollback

- **Rò rỉ thông tin.** Đây là file người dùng sẽ gửi cho người khác. Không ghi đường dẫn tuyệt đối, không ghi email, không ghi tên máy. Test không bắt được điều này — người review phải đọc `report(_:)` một lượt.
- **`NSSavePanel` trong app không có Dock icon thường trực.** `App.swift` đã xử lý việc này ở các luồng khác (`NSApp.setActivationPolicy(.regular)` trước khi hiện panel). Làm theo đúng pattern đó, nếu không panel có thể hiện sau cửa sổ khác.
- Rollback: revert commit. Không phase nào phụ thuộc.
