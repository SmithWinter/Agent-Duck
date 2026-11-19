# Agent Duck — quy ước làm việc

App macOS native (Swift 5 / SwiftUI, macOS 13.5+) chuyển extension Chrome thành
Safari Web Extension. Project sinh bằng XcodeGen: sửa `project.yml`, không sửa
`Vibeduck.xcodeproj` hay `Info.plist` (cả hai bị ghi đè ở lần `xcodegen generate`).

## Bốn tầng và chiều phụ thuộc

```
Features → Conversion → Core → (không phụ thuộc gì)
```

Một chiều, không vòng. `Core/` và `Conversion/` không được tham chiếu type của
`Features/`.

Gốc `Sources/` còn 21 file: `App.swift`, hai view gốc (`SettingsView`,
`UserModeView`), `ConverterViewModel` (chia phần bằng extension trong
`ConverterViewModel+*.swift`), và một nhóm type cũ chưa chuyển vào bốn tầng —
`CLIRunner`, `ConvertPhase`, `ConversionHistory`, `ConvertOptions`,
`ExtensionInfo`, `ExtensionUpdater`, `Feedback`, `InstallProgressBridge`,
`SettingsWindowController`, `SigningAccount`, `StoreButton`, `Theme`,
`UpdatePolicy`, `Updater`. Đừng thêm file mới ở gốc: file mới vào một trong bốn
tầng theo bảng dưới.

## File mới vào đâu

| Loại | Thư mục |
|---|---|
| Chạy tiến trình, đọc/ghi đĩa, validate input, khoá | `Sources/Core/` |
| Pipeline convert, ký code, log | `Sources/Conversion/` |
| Token, component, copy, contrast | `Sources/Design/` |
| Một tính năng có UI riêng | `Sources/Features/<Tên>/` |
| Test | `Tests/`, một file cho một đơn vị |

## Hai pipeline localization

- Chuỗi cần biến thể agent mode → `Resources/Localization/copy/*.json`, đọc bằng
  `copy()` / `T()`. Sửa xong chạy `python3 -I scripts/gen-copy.py`.
- Chuỗi chỉ một biến thể → `String(localized:)` với
  `Resources/Localization/<lang>.lproj/Localizable.strings`.
- `LocalizationParityTests` và `scripts/gen-copy.py --check` giữ hai bảng khớp nhau.

## Chạy test

```bash
bash scripts/test.sh
```

Bốn bước, dừng ở bước đỏ đầu tiên. `DD=/đường/dẫn` để dùng lại DerivedData.
Test bundle link XCTest của macOS 14 nên chạy test cần macOS 14+, dù app cần 13.5.

## Commit

Conventional commits, thể mệnh lệnh, scope rõ, mỗi commit một ý.
Ví dụ: `fix(history): stop losing records when a read fails`

## Singleton

Singleton mới phải có `init` injectable, như `ToolchainProbe` và `CLILease`.
View nhận phụ thuộc qua `@EnvironmentObject` hoặc `init`, không đọc `.shared`
trong `body`.

## Bảo mật

- Không commit `sparkle-private-key.txt` (đã gitignore, chưa từng vào history).
- `plans/` được track và chứa đường dẫn tuyệt đối của máy người viết. Repo đang
  private; **rà `plans/reports/` trước khi chuyển sang public**.
- App bật hardened runtime nhưng **chưa notarize**. Đừng viết trong tài liệu rằng
  app đã được Apple xác nhận.
