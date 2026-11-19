---
title: "Khắc phục các điểm nghẽn phục vụ người dùng của Vibeduck 2.0.2"
description: "Bốn sửa đổi nhắm đúng chỗ người dùng rơi: kỳ vọng sai về chi phí Xcode, không tìm được extension trong danh sách dài, gỡ extension không hoàn tác được, và không có đường gửi chẩn đoán khi hỏng."
status: complete
completed: 2026-11-19
priority: P1
effort: 2d
branch: feat/2-1
tags: [macos, swiftui, ux, onboarding, accessibility]
blockedBy: []
blocks: []
created: 2026-11-10
---

# Khắc phục điểm nghẽn phục vụ người dùng

## Outcome

Bốn thay đổi, mỗi cái đóng một lỗ rò đã xác định bằng bằng chứng trong code:

1. Người dùng mới biết mình đang đổi lấy gì **và** trả giá bao nhiêu trước khi bấm tải Xcode.
2. Tìm được một extension cụ thể trong danh sách 20+ mục, và lọc được riêng những cái đang có vấn đề.
3. Gỡ nhầm một extension thì hoàn tác được trong vài giây.
4. Khi hỏng, xuất được một file chẩn đoán để gửi kèm báo lỗi.

## Bối cảnh và bằng chứng (scout 2026-11-10)

Đánh giá đầy đủ đã trình bày trước đó. Các dữ kiện plan dựa vào:

- **Chi phí Xcode không được nói ra.** `setup.step.xcode.desc` (`Resources/Localization/copy/copy.json`) chỉ nói *"Free on the App Store"*. Không một chữ về ~10 GB hay 30–60 phút. `setup.header.subtitle` chỉ nói *"Complete these quick steps"* — cũng không nói app làm gì.
- **Intro bị chặn có chủ đích.** `IntroWindow.showIfDue()` (`Sources/Features/Intro/IntroView.swift:241`) nhận `setupReady: SetupFlow.shared.isComplete && !SetupFlow.shared.isActive`. Đảo intro lên trước setup là **phá hợp đồng này**, không phải đổi thứ tự gọi. Xem "Quyết định 1".
- **Không có tìm kiếm.** `grep searchable` trong `Sources/SettingsView.swift` và `Sources/ConversionHistory.swift` → 0 kết quả. `healthMonitor.issues` đã có sẵn dữ liệu "cái nào đang lỗi" nhưng không có filter nào dùng nó.
- **Gỡ là mất.** `ConversionHistory.remove(_:)` (`Sources/ConversionHistory.swift:236`) xoá record, xoá icon, persist, rồi gỡ app khỏi đĩa. Không có đường về.
- **Không có chẩn đoán.** Có `vm.copyLog()` nhưng không có gói nào gồm phiên bản app, engine, trạng thái Xcode, health. `help.menu.troubleshooting` chỉ mở một trang web.
- **Copy là file sinh tự động.** `scripts/gen-copy.py` sinh 4 bảng `.strings` từ `Resources/Localization/copy/*.json`. Sửa `.strings` trực tiếp sẽ bị ghi đè. Baseline hiện tại: `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (423 keys)`.

## Quyết định thiết kế

1. **Không đảo Intro lên trước Setup.** Cổng `setupReady` là có chủ đích: intro không được chồng lên setup. Đảo thứ tự đòi một màn hình pre-setup mới, copy mới, và đổi hợp đồng `IntroRecords` — đắt và rủi ro cho lợi ích mà copy giải quyết được. Thay vào đó: **nói thẳng giá và giá trị ngay trong header setup**. Đây là sửa đúng chỗ hại (người dùng trả giá mà không biết), không phải sửa triệu chứng.
2. **Mỗi phase một file copy JSON riêng.** `gen-copy.py` merge mọi `*.json` trong `Resources/Localization/copy/` và báo lỗi nếu một key xuất hiện ở hai file. Nhờ vậy 4 subagent chạy song song mà không giẫm file copy. Chỉ phase 01 sửa `copy.json` (vì phải *viết lại* key đã có); ba phase còn lại tạo file mới.
3. **Undo nằm trong sheet xác nhận, không phải toast toàn cục.** Toast cần một host view, mà cả `SettingsView` và `UserModeView` đều đã thuộc phase 02. Giữ undo trong `UninstallConfirmSheet` + `ConversionHistory` để phase 03 sở hữu trọn vẹn hai file đó. Đánh đổi: sheet ở lại thêm vài giây thay vì đóng ngay — chấp nhận được, và ghi ở phase 03.
4. **Chẩn đoán đi qua menu Help, không qua Settings.** `SettingsView.swift` đã thuộc phase 02. Menu Help là chỗ tự nhiên cho "Export Diagnostics…" và chỉ chạm `App.swift`.
5. **Không thêm dependency, không đổi schema lưu trữ.** Mọi thứ dùng `UserDefaults`, `ConversionHistory`, `CLIRunner` sẵn có.

## Phân công subagent (DeepSeek)

Model: `deepseek-v4-1-flash-1017` (provider `acpRegistry_mistral_vibe`). Bốn phase chạy **song song**, không phase nào chạm file của phase khác.

| Phase | Tác vụ | File sở hữu (độc quyền) | Test mới |
|---|---|---|---|
| 01 | Giá và giá trị của Xcode | `Resources/Localization/copy/copy.json`, `Sources/Features/Setup/SetupView.swift` | — (validate bằng `gen-copy --check`) |
| 02 | Tìm kiếm + lọc danh sách | `Sources/SettingsView.swift`, `Sources/UserModeView.swift`, `Resources/Localization/copy/copy-search.json` (mới) | `Tests/ExtensionListFilterTests.swift` |
| 03 | Hoàn tác gỡ extension | `Sources/ConversionHistory.swift`, `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift`, `Resources/Localization/copy/copy-undo.json` (mới) | `Tests/RemovalUndoTests.swift` |
| 04 | Xuất chẩn đoán | `Sources/App.swift`, `Sources/Features/Health/DiagnosticsExport.swift` (mới), `Resources/Localization/copy/copy-diagnostics.json` (mới) | `Tests/DiagnosticsExportTests.swift` |

**Bất biến chung cho cả bốn subagent:**

- Không sửa `Resources/Localization/*.lproj/*.strings` — file sinh tự động. Sửa JSON rồi chạy `python3 -I scripts/gen-copy.py`.
- Không sửa `project.yml` hay `Vibeduck.xcodeproj` — XcodeGen glob `Sources/` nên file mới tự vào target. Nếu build báo thiếu file, chạy `xcodegen generate`.
- Không đụng file của phase khác. Nếu thấy cần sửa file ngoài danh sách, **dừng và báo**, không tự mở rộng.
- Chạy `xcodebuild -scheme Vibeduck -destination 'platform=macOS' test` trước khi báo xong. Suite hiện tại: 480 test, phải xanh và zero warning.
- Commit riêng một commit cho phase, message theo conventional commit, kết thúc bằng trailer của repo.

## Phases

- `phase-01-xcode-cost.md` — nói rõ giá và giá trị trước khi người dùng trả giá.
- `phase-02-extension-search.md` — tìm kiếm và lọc "cần chú ý" trong hai danh sách.
- `phase-03-undo-removal.md` — hoàn tác gỡ extension trong cửa sổ vài giây.
- `phase-04-diagnostics-export.md` — một file chẩn đoán để gửi kèm báo lỗi.

## Validation tổng

```bash
python3 -I scripts/gen-copy.py --check          # copy tables khớp JSON
xcodegen generate                                # nếu có file mới
xcodebuild -scheme Vibeduck -destination 'platform=macOS' test 2>&1 | tail -20
```

Kỳ vọng: `ok copy tables match the JSON (N keys)` với N = 423 + số key mới; test suite xanh; zero warning.

Kiểm tay trên Dev build (`com.smithwinter.vibeduck.dev`):

1. Xoá `setupDone` khỏi defaults → mở app → header nói app làm gì, bước Xcode nói ~10 GB / 30–60 phút.
2. Convert 3 extension → Settings → Extensions → gõ tên một cái → danh sách thu còn đúng mục đó; bật "Needs attention" → chỉ còn mục lỗi.
3. Gỡ một extension → sheet hiện Undo → bấm Undo → record quay lại danh sách, app vẫn còn trên đĩa.
4. Help → Export Diagnostics… → lưu file → mở ra thấy phiên bản app, engine, trạng thái Xcode, danh sách health.

## Risks và rollback

- **Giả định lớn nhất:** người dùng bỏ cuộc vì *không biết* chi phí, chứ không phải vì chi phí quá cao. Nếu sai (họ đọc rồi vẫn bỏ), phase 01 không cứu được gì và phải tính đường thay thế Xcode — việc đó ngoài scope plan này. Fail-first ở đây rẻ: revert một commit copy.
- **Phase 03 rủi ro nhất.** `remove(_:)` hiện vừa xoá record vừa gỡ app khỏi đĩa. Tách đôi hai việc đó là thay đổi hành vi thật. Nếu undo không ổn định, rollback về `remove(_:)` nguyên trạng — không phase nào khác phụ thuộc.
- **Phase 02 đụng hai file lớn** (`SettingsView.swift` 1045 dòng, `UserModeView.swift` 1039 dòng). Rủi ro là subagent sửa lan. Brief ghi rõ: chỉ thêm, không refactor.
- Mỗi phase một commit trên `feat/2-1`; `main` đang ở 2.0.2 đã phát hành, không bị ảnh hưởng.
