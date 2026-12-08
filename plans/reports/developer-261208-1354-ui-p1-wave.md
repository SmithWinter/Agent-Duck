# Developer wave 2 — 6 finding P1 của Designer + 2 ứng viên bug

Ngày: 2026-12-08 13:54 (Asia/Saigon) · Vai trò: Developer (team 5 vai trò) · Nhánh: `main`, chưa push.

## Outcome

Cả sáu finding P1 của Designer đã được sửa và cả hai ứng viên bug đều được chứng minh là
bug thật rồi sửa, mỗi mục một commit conventional local. Phần chứng minh không dừng ở
"code trông đúng": mọi test mới đều được chạy đỏ khi thiếu fix và xanh khi có fix, và
mọi ngưỡng màu đều do test chạy thật quyết định chứ không đo tay. Không có thay đổi
copy, không đụng `Resources/Localization/`, không thêm file ở gốc `Sources/`, không
thêm file test mới nên không phải `xcodegen generate`, không sửa `docs/`, không push.

| Mục | Commit | Test |
|---|---|---|
| P1-1 Contrast lõi: 4 bậc surface, `mute` | `bc0d3f2` | `ContrastTests.testTextTokensMeetAAOnEverySurfaceStep` |
| P1-2 Pill/badge tách `tint` / `textTint` | `2f32839` | `ContrastTests.testPrimaryTextMeetsAAOnItsBadgeTint` |
| P1-3 `accentRed` làm chữ + nút destructive | `b3035ce` | `ContrastTests.testOnPrimaryMeetsAAOnTheDestructiveFill` |
| P1-5 Panel log cập nhật | `4f1396c` | `UpdaterTerminationRetryTests.testTheLogPanelFitsInsideANarrowHost` (và 3 test cùng nhóm) |
| P1-6 `actionColumn` tràn ở 600pt | `31e0bdb` | không có test UI; chứng minh bằng số đo layout bên dưới |
| P1-7 Reduce Motion | `d911d54` | không test được (motion thuần hiển thị) |
| Bug A re-sign từ list bỏ qua guard | `63a71a1` | `BulkActionsTests.testOnlyBulkActionsStartsAResign`, `testAResignInFlightBlocksTheNextOne` |
| Bug B Convert nuốt click | `1ad4fac` | `OfficialVersionPromptTests.testSecondClickBringsThePendingQuestionForward` (và `testAFirstClickDoesNotAskForTheWindow`) |

## FINDINGS

### P1-1 — Text token chưa từng được kiểm trên hai bậc surface thấp nhất

`surfaceElevated` và `surfaceCard` là hex viết thẳng trong `Theme.Colors` nên
`ContrastTests` không có hằng nào để so, và bảng test chỉ đi `canvas` + `surface`. Đo
thật cho thấy `mute` đạt 4.46:1 trên `surfaceElevated` và 4.22:1 trên `surfaceCard` ở
Light, 4.45:1 trên `surfaceCard` ở Dark — đúng ba con số Designer báo.

Sửa: đưa `surfaceElevated`/`surfaceCard` vào `LightHex`/`DarkHex`, thêm thuộc tính
`ladder` trả cả bốn bậc, và `testTextTokensMeetAAOnEverySurfaceStep` đi hết bốn bậc cho
mọi text token. Mở rộng ra bốn bậc làm lộ thêm ba token Light nữa nằm dưới 4.5:1 trên
`surfaceCard` — `ashText` 4.34, `accentGreenText` 4.48, `accentYellowText` 4.30 — nên
bốn token Light được đẩy sẫm một nấc (`mute` 0x646469, `ashText` 0x66666D,
`accentGreenText` 0x12703F, `accentYellowText` 0x826108) và `mute` Dark sáng lên
0xA0A0A8. Đây là hệ quả bắt buộc của tiêu chí "mọi text token đạt 4.5:1 trên đủ bốn
bậc", không phải mở rộng scope tự phát.

`HealthBanner` dòng tiến độ đổi `mute` → `body` (banner nền vàng 12% trên `canvas`,
`mute` chỉ 4.00:1 ở đó).

### P1-2 — Pill tự tô chữ bằng chính màu nền của nó

Đây là mẫu số chung của cả nhóm: `accentGreen` trên nền 12% của nó chỉ 3.05:1,
`mute` 4.21:1, `.blue` hệ thống 3.44:1, `primary` trên nền `primary` 12–18% còn
3.86–4.15:1. `StatusPill` đã có sẵn cặp `tint`/`textTint`; các pill còn lại thì chưa.

Thêm `Theme.Colors.primaryText` (Light 0x0F5551 / Dark 0x3FCBBD) và cặp
`accentBlue`/`accentBlueText` (Light 0x0A6FD8 / 0x0A57B0, Dark 0x4A9BFF / 0x64A8FF).
`OriginLabel` nhận thêm tham số `textTint`: `.own` dùng `accentGreenText`,
`.converted` dùng `primaryText`, `.appStore` bỏ `.blue` hệ thống để dùng cặp mới,
`.native` dùng `body` cho chữ. `SettingsPill` tách `tint`/`textTint` và nền hạ về 12%.
Sáu badge nền `primary` (settingsBadge, vòng tròn số bước, hàng active của hàng đợi,
pill Converting, busyChip, và cả nhãn "converting" trong `PhaseStepper` vốn cùng lỗi)
đổi chữ sang `primaryText` và nền về 12%. `TagPill` tự giữ cặp cảnh báo bên trong thay
vì nhận một màu cho hai việc.

Tôi chọn giữ `SettingsPill` (tách tint) thay vì xoá để dùng `StatusPill`, vì `StatusPill`
gắn biểu tượng với từng kind — dùng `.adHoc` cho trạng thái "store button off" sẽ đổi
biểu tượng `circle` thành `shield.lefthalf.filled`, một thay đổi thị giác PM không yêu
cầu.

### P1-3 — `accentRed` vừa làm chữ vừa làm nền nút chữ trắng

`CompatibilityNotice` và `WebStoreLinkSheet` đổi sang `accentRedText`. Nút xoá ở
`UninstallConfirmSheet` bỏ `.borderedProminent` + `.tint(accentRed)`, dùng
`RaycastDestructiveButtonStyle` mới: nền đặc `accentRedText`, chữ `onPrimary`
(5.49:1 Light / 6.76:1 Dark). Style cố ý không dùng Liquid Glass, vì kính sẽ đặt lại
chữ trắng lên một bề mặt sáng trong suốt — đúng cái lỗi đang sửa.

### P1-5 — Panel log rộng cứng 600pt, lặp titlebar, và NSAlert trơ ở đường cài

Ba lỗi riêng biệt trong cùng một panel. Panel nay lấy bề rộng từ content rồi kẹp vào
cửa sổ cha (`logPanelWidth(content:host:)`, sàn 420, chừa `Theme.Space.xxl`), nên trên
Setup (540) và cửa sổ intro/what's-new (560) sheet nằm gọn trong cha thay vì thò ra
ngoài. `TerminalLogView` và `TerminalLogPanel` nhận `showsHeader` để bỏ thanh tiêu đề
giả khi đã có titlebar thật. `showInstallingUpdate` không còn dựng `NSAlert` trơ: AppKit
tự thêm nút OK cho alert không nút, và nút đó đóng mất thứ duy nhất đang nói "đang cài";
đường này giờ dùng `presentLogPanel(forceFloat: true)` như các đường cài khác.

### P1-6 — Cột trái vượt ngân sách chiều cao ngay cả khi chưa mở chi tiết

Đo lại thay vì tin report cũ: header 67pt (BrandMark 36 nhưng khối chữ 42 + padding
2×12 + divider 1), `MainStatusBar` 29pt, padding ngoài 2×`Theme.Space.lg` = 32pt, nên
cột trái có 472pt ở cửa sổ 600pt. CTA `.done` khi build ad-hoc và có nút mở danh sách
settings là 124pt (36 + 8 + 36 + 8 + 36) và một khoảng cách 16pt, còn lại 332pt cho card.

Standard: 300 + 16 + 124 = 440, dư 32. Agent: 26 (RouteRow) + 16 + 300 + 16 + 124 = 490,
vượt 18 — tức vượt ngay cả khi danh sách settings còn đóng. Vì vậy chỉ bọc `ScrollView`
cho phần mở rộng là chưa đủ.

Sửa hai lớp: (a) sàn của card trả lại chiều cao RouteRow ở agent mode
(`dropCardFloor` = 300 − 26 − 16 = 258), và (b) thân card `ViewThatFits` giữa nội dung
tĩnh và `ScrollView` cho hai trạng thái có thể nở (`.done`, `.failed`), nên khi cửa sổ
chật thì thân card tự cuộn thay vì đè lên nút. `SettingsCarryDetail` được kẹp 96pt và
cuộn bên trong như `LogExcerpt` (140pt).

Số sau khi sửa: standard 300 + 16 + 124 = 440; agent 26 + 16 + 258 + 16 + 124 = 440;
cả hai cùng dư 32pt trên 472pt.

Card `.done` phải nhận hit test (bỏ `.allowsHitTesting(false)`) thì thân cuộn mới kéo
được; card vẫn không chạy hành động nào, và ở `.done` không có nút chọn input nằm sau
nó nên không có cú click nào bị đổi đích.

### P1-7 — Reduce Motion chỉ được tôn trọng một nửa

`StampIn` tắt scale và tilt nhưng vẫn chạy spring cứng kèm `delay` cho opacity, nên thứ
duy nhất được giữ lại dưới Reduce Motion là một cú fade chạy sai nhịp và đến muộn. Nay
đi qua `Theme.Motion.pick`: spring bouncy bình thường, fade 150ms khi giảm chuyển động,
và bỏ `delay` ở nhánh đó. `DoneMark` gọi `.symbolEffect(.bounce, …)` trần nên ai bật
giảm chuyển động vẫn thấy nảy; đổi sang `.bounceSymbol(_:)` như card Delivered.

### Bug A — Re-sign từ danh sách chạy bằng một luật yếu hơn

`RecentConversions.resign(_:)` gọi thẳng `history.resign` và chỉ chặn bằng
`resigningID == nil` của chính view đó, không đi qua `BulkActions.canResignOne`
(`!resignBusy && noFlowRunning`). Hệ quả: danh sách có thể bắt đầu một lượt codesign
trong khi một lượt convert, một batch đang chờ trả lời, một lượt store rebuild hoặc một
lượt bulk re-sign đang ký cùng bundle; và vì danh sách không báo mình đang bận, chiều
ngược lại cũng hở — Settings lại bắt đầu lượt thứ hai.

Sửa: danh sách giao cho `BulkActions.resignOne(rec)` và đọc `resignBusy` /
`resigningGenerations` / `resignProgress` từ đó. Xoá luôn task, phần báo cáo và lần quét
health trùng lặp.

### Bug B — Click Convert bị nuốt khi đang có câu hỏi mở

`checkBeforeLocalConvert` gặp `question != nil` thì `return` im lặng. Convert còn đi từ
menu command và phím tắt, nên cửa sổ nằm sau app khác sẽ tạo ra một cú click chết;
tệ hơn, câu hỏi chưa hiện bị bỏ sau 5 giây, và trong khoảng đó nút trông như hỏng hẳn.

Theo quyết định của PM: click không convert sau lưng câu hỏi và không thay câu hỏi, mà
đưa cửa sổ chứa sheet ra trước (`revealWindow`, inject được để test thấy yêu cầu này mà
không phải mở cửa sổ trong test host).

## TESTS

Chỉ chạy test hẹp; không chạy `bash scripts/test.sh`. Mọi lệnh dùng
`PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` vì
`/Applications/Agent Duck.app` đang được cài.

Có fix, xanh:

1. `-only-testing:VibeduckTests/ContrastTests` — 8/8, sau đó 9/9, sau đó 10/10 qua các
   bước của P1-1 → P1-3.
2. `-only-testing:VibeduckTests/UpdaterTerminationRetryTests` — 10/10 (P1-5).
3. `-only-testing:VibeduckTests/BulkActionsTests` — 14/14 (Bug A).
4. `-only-testing:VibeduckTests/OfficialVersionPromptTests` — 19/19 (Bug B).
5. Nhóm liên quan cho chắc không vỡ chỗ khác — `ConversionQueueFlowTests`,
   `ExtensionListFilterTests`, `FixAllPathParityTests`, `ChromeImportSelectionTests`,
   `UpdateTerminalLogTests`, `ConversionQueuePanelTests` — 81/81 pass.

Thiếu fix, đỏ đúng chỗ:

6. Trả `LightHex.mute` về 0x6E6E73 và `DarkHex.mute` về 0x98989F rồi chạy
   `testTextTokensMeetAAOnEverySurfaceStep`: đỏ đúng ba dòng Designer báo —
   `light: mute on surfaceElevated is 4.46:1`, `light: mute on surfaceCard is 4.22:1`,
   `dark: mute on surfaceCard is 4.45:1`.
7. Trả `primaryText` về chính `primary` rồi chạy `testPrimaryTextMeetsAAOnItsBadgeTint`:
   17 assert đỏ, ví dụ `dark: primaryText on 12% tint over surfaceCard is 3.92:1`. Đây
   là bằng chứng `primaryText` là cặp token cần thiết chứ không phải làm đẹp.
8. Đổi `guard question == nil else` về bản cũ (return trơ) rồi chạy
   `testSecondClickBringsThePendingQuestionForward`: đỏ với
   `XCTAssertEqual failed: ("0") is not equal to ("1") - the click puts the open
   question back in front of the user`.
9. Bug A: trước commit `63a71a1`, quét `history.resign(` trong `Sources/` ra hai file
   (`UserModeView.swift:1081` và `BulkActions.swift:203`); sau fix còn một. Chính phép
   quét đó là `testOnlyBulkActionsStartsAResign`, nên đỏ trước fix là đỏ ở mức dữ
   liệu, không phải mức biên dịch.

Không chạy full suite, không chạy `scripts/batch-test.sh`.

## OBJECTIONS

- **P1-6 không thể đạt bằng cách chỉ bọc `ScrollView` cho phần mở rộng như brief mô tả.**
  Số đo cho thấy agent mode đã vượt 18pt khi danh sách settings còn đóng, nên nếu chỉ
  kẹp phần mở rộng thì tiêu chí "ctaBlock luôn thấy trọn" vẫn sai. Tôi giữ đúng ý định
  của PM (CTA luôn hiện) nhưng thêm hai thay đổi cơ chế: sàn card trả lại chiều cao của
  RouteRow ở agent mode, và thân card tự cuộn khi chật. Nếu PM muốn giữ nguyên cơ chế
  cũ thì tiêu chí phải hạ xuống "cuộn được tới CTA", không phải "luôn thấy".
- **Card Delivered giờ nhận hit test.** Đây là điều kiện để thân card cuộn được; card
  vẫn không có hành động riêng, và ở `.done` không có nút chọn input nằm sau nó. Nếu
  Designer thấy việc này làm mất cảm giác "kết quả đứng yên", cách thay thế là bỏ cuộn ở
  `.done` và chấp nhận cắt nội dung.
- **Bốn text token Light bị đổi giá trị** (`ashText`, `accentGreenText`,
  `accentYellowText` cùng `mute`). Brief chỉ nêu `mute`, nhưng tiêu chí "mọi text token
  đạt 4.5:1 trên đủ bốn bậc" áp lên cả bốn. Đổi theo hướng sẫm hơn nên mọi cặp cũ vẫn
  đạt; không giá trị nào sáng lên ngoài `mute` ở Dark.
- **Test của Bug A gồm một phép quét source** (chỉ `BulkActions.swift` được gọi
  `history.resign`). Đây là cách duy nhất pin được "một chủ sở hữu" khi đường cũ không
  có seam để dựng hành vi; repo đã có tiền lệ `ContrastTests` quét `Sources/`.
- **P1-7 không có test.** Motion là thuần hiển thị, không có seam đo animation trong test
  bundle hiện tại; tôi xác nhận bằng đọc code và biên dịch, và nêu rõ ở đây thay vì nói
  "đã verify".
- **`PhaseStepper` được sửa dù không có trong danh sách của brief.** Nhãn
  "converting" ở đó là cùng một pill `primary` trên nền `primary` 15%; để nguyên thì
  cùng một lỗi còn sót trong cùng một màn hình. Nếu PM muốn giữ đúng danh sách, revert
  riêng dòng đó là đủ.
- **Panel log vẫn có thể cuộn lồng** khi cả card lẫn danh sách settings cùng chật; hiếm
  nhưng có. Cách tránh hoàn toàn là bỏ `ScrollView` bên trong `SettingsCarryDetail`,
  nhưng như vậy danh sách dài sẽ bị cắt thay vì cuộn.
- `Resources/engine/` vẫn là thư mục cục bộ đã gitignore để xcodegen dựng được project;
  không nằm trong commit nào.

## Câu hỏi chưa giải quyết

1. PM có chấp nhận cơ chế của P1-6 (sàn card co theo agent mode + thân card tự cuộn)
   thay cho "chỉ bọc ScrollView phần mở rộng" không? Nếu không, tiêu chí cần hạ xuống
   "cuộn tới được CTA" và tôi sẽ revert phần thân card.
2. Designer có đồng ý để card Delivered nhận hit test (điều kiện để cuộn được danh sách
   settings) không, hay muốn phương án khác cho danh sách dài?
3. Việc hạ sẫm bốn text token Light (`mute`, `ashText`, `accentGreenText`,
   `accentYellowText`) có cần Designer xác nhận lại trên ảnh chụp trước khi ship không?
