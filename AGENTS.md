# Agent Duck — quy ước làm việc

App macOS native (Swift 5 / SwiftUI, macOS 15+) chuyển extension Chrome thành
Safari Web Extension. Project sinh bằng XcodeGen: sửa `project.yml`, không sửa
`Vibeduck.xcodeproj` hay `Info.plist` (cả hai bị ghi đè ở lần `xcodegen generate`).

## Bốn tầng và chiều phụ thuộc

```
Features → Conversion → Core → (không phụ thuộc gì)
```

Một chiều, không vòng. `Core/` và `Conversion/` không được tham chiếu type của
`Features/`.

Gốc `Sources/` còn 22 file: `App.swift`, hai view gốc (`SettingsView`,
`UserModeView`), `ConverterViewModel` (chia phần bằng extension trong
`ConverterViewModel+*.swift`), và một nhóm type cũ chưa chuyển vào bốn tầng —
`CLIRunner`, `ConvertPhase`, `ConversionHistory`, `ConvertOptions`,
`ExtensionInfo`, `ExtensionUpdater`, `Feedback`, `InstallProgressBridge`,
`SettingsWindowController`, `SigningAccount`, `StoreButton`, `Theme`,
`UpdatePolicy`, `Updater`, `UpdaterUserDriver`. Đừng thêm file mới ở gốc: file mới
vào một trong bốn tầng theo bảng dưới.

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
Test bundle đặt ở cùng deployment target 15.0 với app nên chạy test cần macOS 15+.

Test đồng loạt theo yêu cầu (không nằm trong gate): `bash scripts/batch-test.sh`
lấy ngẫu nhiên 10 extension đã cài trong Chrome, zip từng cái và convert bằng
engine, stream log JSONL và ghi report vào `.build/batch-test/<timestamp>/`.
File thống kê duy nhất để theo dõi là `.build/batch-test/STATS.md` (tự viết lại
sau mỗi lần chạy; làm mới tay bằng `--stats-only`). Xem `docs/runbook/batch-test.md`.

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

## Điều phối đa agent (trước khi publish)

Trước mỗi lần publish bản mới, bắt buộc chạy một vòng rà soát đa agent:

1. **DeepSeek thực thi** (`delegate_task`, provider `acpRegistry_mistral_vibe`,
   model `deepseek-v4-1-flash-1017`): deep-review diff kể từ tag bản trước, săn
   bug chưa được test nào đếm, fix + thêm test, commit **local, không push**,
   chạy app + engine tests, báo cáo FINDINGS/TESTS/OBJECTIONS.
2. **GLM 5.3 giám sát/QC** (model `zai-glm-5-3`, cùng provider): audit các fix ở
   trên, **read-only** (không sửa code), chấm từng fix, ruling các objection, ra
   verdict SHIP/NO-SHIP + danh sách remaining risks.
3. **Mistral Large 4 làm quản lý dự án**: tổng hợp verdict, tự fix các finding
   nhỏ của QC (không tách thêm delegate cho fix nhỏ), chạy lại full suite, rồi
   mới bump version + changelog + `xcodegen generate` + `scripts/release.sh`.

Quy tắc mechanics: gọi `orchestrator_capabilities` một lần mỗi thread trước
`delegate_task` đầu tiên; delegate chạy `mode: "async"`, không poll — completion
tự đánh thức thread; child không bao giờ push hay watch PR. Lệnh test app khi
`/Applications/Agent Duck.app` đang chạy phải truyền
`PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` như một **argument**
của xcodebuild (env var không ăn). `scripts/test.sh` tự truyền argument này khi
app đang được cài ở `/Applications/Agent Duck.app`.

## Clean-room với Viaduct (cả code lẫn UI/UX)

ADR-0005 chọn clean-room cho engine: không dùng Viaduct (đối thủ) làm tài liệu
tham chiếu hành vi. Quy tắc này áp dụng cả với giao diện: không soi/sao chép
UI của Viaduct để né hay để làm khác — khác biệt phải đến từ token/design gốc
của app. Không để tên đối thủ lọt vào artifact ship: không identifier
`__viaduct*` trong JS convert, không path `~/.viaduct` trong hướng dẫn,
không script/CI/secret còn móc vào repo `SmithWinter/Viaduct-CLI`.
