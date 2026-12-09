# Tester — verify độc lập wave 2 (UI P1 + 2 bug)

Ngày: 2026-12-09 09:55 (Asia/Saigon) · Vai trò: Tester (team 5 vai trò) · Nhánh `main`,
9 commit kể từ `7513b80`, chưa push. KHÔNG sửa code, chỉ chạy lệnh verify.

## Phạm vi đã liệt kê

```
$ git log --oneline 7513b80..HEAD
3c42845 docs(report): wave 2 of the UI audit — six P1 fixes and two bugs
1ad4fac fix(convert): bring the open question forward instead of dropping the click
63a71a1 fix(resign): route the list's re-sign through the one no-race guard
d911d54 fix(motion): let Reduce Motion keep the fade alone in stamps and done marks
31e0bdb fix(main): keep the delivered buttons on screen at the 600 pt minimum
4f1396c fix(updater): fit the log panel inside the window it opens on
b3035ce fix(theme): set the red words and the delete button in the red text token
2f32839 fix(theme): give every tinted pill a text token instead of its own fill
bc0d3f2 fix(theme): hold every text token above AA on all four surface steps
```

Đúng 9 commit, khớp bảng commit trong
`plans/reports/developer-261208-1354-ui-p1-wave.md`.

## Kết quả theo từng criterion

| Criterion | Kết quả | Bằng chứng |
|---|---|---|
| P1-1 Contrast 4 bậc surface (`bc0d3f2`) | PASS | `ContrastTests` xanh trong đợt test hẹp; diff đổi `surfaceElevated`/`surfaceCard` sang `LightHex`/`DarkHex`, 4 token Light đẩy sẫm (`mute` 0x6E6E73→0x646469, `ashText` 0x6C6C73→0x66666D, `accentGreenText` 0x147A46→0x12703F, `accentYellowText` 0x8A680F→0x826108), `mute` Dark 0x98989F→0xA0A0A8, `HealthBanner` dòng tiến độ `mute`→`body` — đúng report. |
| P1-2 Pill/badge tách `tint`/`textTint` (`2f32839`) | PASS | Diff `OriginLabel` nhận `textTint` (`.appStore` bỏ `.blue` hệ thống, `.native` đọc `body`); `SettingsPill` tách `tint`/`textTint`, nền 0.15→0.12; ContrastTests pin `primaryText` trên tint 12–18%. |
| P1-3 `accentRed` làm chữ + nút destructive (`b3035ce`) | PASS | Diff `CompatibilityNotice`, `WebStoreLinkSheet` đổi sang `accentRedText`; `UninstallConfirmSheet` bỏ `.borderedProminent` + `.tint(accentRed)`, dùng `RaycastDestructiveButtonStyle` mới (nền `accentRedText`, chữ `onPrimary`, không Liquid Glass, tôn trọng Reduce Motion). |
| P1-5 Panel log cập nhật (`4f1396c`) | PASS | `UpdaterTerminationRetryTests` 10/10 xanh; diff thêm `logPanelWidth(content:host:)` (sàn 420, kẹp cửa sổ cha), `showsHeader` bỏ titlebar giả, `showInstallingUpdate` bỏ NSAlert trơ và dùng `presentLogPanel(forceFloat: true)`. |
| P1-6 CTA tới được ở minHeight 600 (`31e0bdb`) | PASS theo cơ chế PM đã rule | Diff có đúng hai lớp: `dropCardFloor = dropCardHeight − 26 − 16` ở agent mode (sàn card trả lại chiều cao RouteRow) và `cardBody` dùng `ViewThatFits` giữa nội dung tĩnh và `ScrollView` cho `.done`/`.failed`; `SettingsCarryDetail` kẹp 96pt và cuộn trong. Số đo trong comment code: standard 440pt, agent 440pt, còn dư 32pt trên 472pt. Không có test UI — bằng chứng là số đo layout + đọc code, như report Developer nêu. |
| P1-7 Reduce Motion (`d911d54`) | PASS (đọc code, không test được) | Diff `StampIn` đi qua `Theme.Motion.pick` (fade 150ms, bỏ `delay` ở nhánh Reduce Motion); `DoneMark` đổi `.symbolEffect(.bounce,…)` sang `.bounceSymbol(_:)`. Motion thuần hiển thị, không có seam đo animation — xác nhận bằng đọc code, đúng như Developer đã tuyên bố. |
| Bug A — re-sign từ list qua guard duy nhất (`63a71a1`) | PASS | Diff xoá hàm `resign(_:)` riêng của `RecentConversions` cùng `resigningID`/`resignProgress` riêng; sheet giao cho `bulk.resignOne(rec)`, đọc `bulk.resignBusy`/`resigningGenerations`/`resignProgress`. Test pin `testOnlyBulkActionsStartsAResign` quét `Sources/` và chỉ chấp nhận `BulkActions.swift` gọi `history.resign(`; `testAResignInFlightBlocksTheNextOne` chặn lượt thứ hai khi một lượt đang chạy. |
| Bug B — click Convert đưa câu hỏi mở lên trước (`1ad4fac`) | PASS | Diff thêm `revealWindow` inject được; `testSecondClickBringsThePendingQuestionForward` assert: không convert sau lưng câu hỏi, không thay câu hỏi, và `reveals == 1`; `testAFirstClickDoesNotAskForTheWindow` xác nhận click đầu không reveal. |

## Chạy test

Lệnh test hẹp (lưu log `.build/narrow-test-wave2.log`) — `/Applications/Agent Duck.app`
đang cài nên truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`
như argument của xcodebuild:

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost \
  -only-testing:VibeduckTests/ContrastTests \
  -only-testing:VibeduckTests/BulkActionsTests \
  -only-testing:VibeduckTests/OfficialVersionPromptTests \
  -only-testing:VibeduckTests/UpdaterTerminationRetryTests \
  -only-testing:VibeduckTests/ConversionQueueFlowTests \
  -only-testing:VibeduckTests/ExtensionListFilterTests \
  -only-testing:VibeduckTests/FixAllPathParityTests \
  -only-testing:VibeduckTests/ChromeImportSelectionTests \
  -only-testing:VibeduckTests/UpdateTerminalLogTests \
  -only-testing:VibeduckTests/ConversionQueuePanelTests
```

Kết quả: **TEST SUCCEEDED, 134/134 test case pass, 0 fail**, cả 10 suite pass:
ContrastTests, BulkActionsTests, OfficialVersionPromptTests,
UpdaterTerminationRetryTests, ConversionQueueFlowTests,
ExtensionListFilterTests, FixAllPathParityTests, ChromeImportSelectionTests,
UpdateTerminalLogTests, ConversionQueuePanelTests.

Full gate:

```
$ bash scripts/test.sh          # log .build/full-gate-wave2.log
** TEST SUCCEEDED **  — 1027 test case pass, 0 fail
```

Bốn bước của gate đều tới đích, output cuối: `all green`. Các step phụ cũng ok:
appcast writer, release dry run, re-sign refusal sweep, copy tables (559 keys),
localization literals (107 literal trong 147 file, 373 key vi), batch test picker.

## Verify bằng mắt code

- `grep` Color hệ thống (`.blue`, `.red`, `.green`, `.yellow`, `.orange`) trên toàn bộ
  8 file P1-2/P1-3 đã sửa (`OriginLabel`, `SettingsView`, `WorkspaceGrid`,
  `PhaseStepper`, `ChromeImportView`, `ConversionQueueView`,
  `StoreButtonPromptSheet`, `SetupView`): **không còn** (trừ chính token
  `accentBlue*` mới, đó là token của app chứ không phải Color hệ thống).
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (559 keys)`,
  exit 0. Không có commit nào đụng `Resources/Localization/` (kiểm tra `--stat` cả 9
  commit), không key copy nào bị đổi.
- Không file mới ở gốc `Sources/` (diff từng commit chỉ đụng `Sources/Theme.swift`,
  `Sources/UserModeView.swift`, `Sources/SettingsView.swift` và các thư mục tầng);
  không file test mới, không cần `xcodegen generate`.
- Cơ chế P1-6 khớp đúng quyết định của PM: sàn card trả lại chiều cao RouteRow ở
  agent mode + thân card tự cuộn; tiêu chí "CTA luôn tới được trong minHeight 600 ở cả
  hai mode" được giữ, không hạ xuống "cuộn tới được".

## Bất thường

- Commit message `31e0bdb` viết cột agent mode "10 pt over" còn report Developer viết
  "vượt 18" (26+16+300+16+124 = 490 so với 472). Chỉ là chênh lệch trong lời commit,
  số đo trong comment code (440pt cả hai mode, dư 32pt) nhất quán và là căn cứ của fix.
  Không ảnh hưởng hành vi.
- P1-6 và P1-7 không có test tự động (layout UI và motion thuần hiển thị). Bằng chứng
  của tôi cho hai mục này là đọc diff và đối chiếu số đo, đúng như report Developer đã
  tuyên bố — không phải xác nhận bằng ảnh chụp chạy thật.

## Câu hỏi chưa giải quyết

1. Các phép chứng minh đỏ-trước-fix trong report Developer (revert `mute`,
   `primaryText`, guard Bug B) là Developer tự chạy; tôi không lặp lại vì sẽ phải sửa
   code tạm thời, ngoài vai trò Tester. Nếu QC muốn bằng chứng độc lập cho phần này,
   cần PM cho phép một lượt revert tạm có kiểm soát.
2. Câu hỏi của Developer về việc card Delivered nhận hit test (điều kiện để thân card
   cuộn ở P1-6) và việc hạ sẫm 4 token Light có cần Designer xác nhận lại trên ảnh
   chụp vẫn đang mở; verify của tôi không thay được quyết định thị giác đó.
