# Developer deep-review — toàn bộ codebase Vibeduck

Ngày: 2026-12-08 12:28 (Asia/Saigon) · Vai trò: Developer (team 5 vai trò) · Nhánh: `main`, chưa push.

## Outcome

Tôi tìm được ba bug thật chưa có test nào đếm được, mỗi bug cùng lớp với lỗi vừa fix
ở `bf533a3` (UI/flag bị nuốt khi app chạy menu-bar-only), và đã fix + thêm test hẹp
cho từng bug trong một commit local riêng. Cả ba test mới đều đã được chứng minh
đỏ khi thiếu fix và xanh khi có fix. Không có thay đổi public contract, không có
mock hay dữ liệu giả, không đụng `docs/`, không đụng `project.yml`, không push.

| Bug | Commit | Test |
|---|---|---|
| Spinner "Inspecting…" kẹt vĩnh viễn khi flow đổi input giữa lúc đọc manifest | `f269e3c` | `InputSelectionTests.testAForgottenInspectionStillEndsTheWaiting` |
| Toggle beta channel claim một update check mà Sparkle từ chối chạy → mọi entry update tắt tới lần launch sau | `4186b31` | `UpdateChannelTests.testACheckIsClaimedOnlyWhenSparkleWillRunIt` |
| Scan xếp hàng giữa lúc sweep chạy bị nuốt khi sweep fail, cờ queue kẹt và phát lại muộn với cờ confirming cũ | `b2ab427` | `ExtensionHealthMonitorFlowTests.testAScanQueuedBehindAFailingSweepStillRuns` |

## FINDINGS

### 1. Spinner kiểm tra input không bao giờ tắt khi flow đã rời khỏi input đó

**File:** `Sources/ConverterViewModel.swift:996` (`selectInput(path:)`), cờ ở
`Sources/ConverterViewModel.swift:22`, callback ở `Sources/ConverterViewModel.swift:1025`.

**Vì sao là bug.** `selectInput(path:)` bật `inspecting = true` rồi đọc manifest bất
đồng bộ. Trước bản fix, cờ chỉ được tắt *bên trong* guard
`guard let self, self.options.inputPath == path else { return }`, nên nếu người dùng
reset flow trong lúc manifest còn đang đọc — chọn file khác, chọn lại file vừa cài,
chuyển sang batch, hoặc reconvert khi source đã mất — thì guard fail và `inspecting`
ở lại `true` vĩnh viễn. Hệ quả người dùng thấy: `MainCards.ReadyCard` hiện
"Inspecting…" mãi, và `UserModeView` (chỗ `.disabled(vm.inspecting || …)`) khoá nút
Convert cho tới khi người dùng chọn một file khác. Đây đúng lớp bug "cờ published bị
kẹt ở no-op path" trong brief, và không test nào đếm được vì mọi test hiện có đều
fire completion khi `inputPath` vẫn còn khớp.

**Fix.** Thêm `private var inspectionToken = 0` cạnh `@Published var inspecting`.
`selectInput` tăng token và giữ bản sao cục bộ; callback chỉ tắt `inspecting` khi
token còn khớp (`if self.inspectionToken == inspection { self.inspecting = false }`),
rồi mới tới guard cũ dùng để đóng dấu `extInfo`/`options.appName`. Như vậy một lần
đọc manifest của input đã bị bỏ sẽ không tắt spinner của lần đọc mới hơn, mà cũng
không bị kẹt.

**Test.** `Tests/InputSelectionTests.swift:107`
`testAForgottenInspectionStillEndsTheWaiting` — chọn Alpha với inspection bị hoãn,
gọi `vm.resetUserFlow()`, rồi fire completion; assert `vm.inspecting == false` và
`vm.extInfo == nil`.

**Commit:** `f269e3c fix(main): end the inspection spinner when the flow leaves the input`

### 2. Toggle kênh beta claim một check mà Sparkle không chạy

**File:** `Sources/Updater.swift:31` (`betaChannel.didSet`), rule ở
`Sources/Updater.swift:113`, helper ở `Sources/Updater.swift:119`, đường còn lại ở
`Sources/Updater.swift:163` (`checkForUpdates()`).

**Vì sao là bug.** `betaChannel.didSet` đặt `checkInProgress = true` **không guard**
rồi gọi `controller.checkForUpdatesInBackground()`. Đây đúng failure mode mà
`bf533a3` vừa vá cho `checkForUpdates()`: Sparkle im lặng từ chối khi một check đang
chạy, hoặc khi updater chưa `start()` thành công (build misconfigured / không ký), và
`checkInProgress` chỉ được xoá bởi delegate callback. Nếu Sparkle từ chối, cờ kẹt
`true` và `canOfferUpdateCheck` ở lại `false` suốt phiên: menu item "Check for
Updates" ở `StatusItemController.makeMenu`, item trong app menu (`AppMenuCommands`),
và nút "Check Now" trong Settings đều bị disable tới lần launch sau. Đường tới bug
là thật và dễ chạm: bật/tắt toggle beta trong Settings, hoặc import file settings
(`SettingsSnapshotSection` gán `Updater.shared.betaChannel`).

**Fix.** Một rule thuần `Updater.claimsCheck(started:checking:sparkleCanCheck:)` và
một helper private cùng tên dùng nó, rồi **cả hai** entry point đi qua helper:
`betaChannel.didSet` (`guard claimsCheck() else { return }`) và `checkForUpdates()`.
Nhờ vậy chỉ có một chỗ định nghĩa "khi nào được claim một check", thay vì hai bản
luật lệch nhau như trước.

**Test.** `Tests/UpdateChannelTests.swift:80`
`testACheckIsClaimedOnlyWhenSparkleWillRunIt` — bốn tổ hợp: claim được khi
started + idle + Sparkle đồng ý; không claim khi Sparkle từ chối; không claim khi đã
có check chạy; không claim khi updater chưa start.

**Commit:** `4186b31 fix(updater): stop the beta toggle claiming a check Sparkle declines`

### 3. Scan đến giữa lúc sweep chạy bị nuốt nếu sweep fail, cờ queue kẹt

**File:** `Sources/Features/Health/ExtensionHealthMonitor.swift:155`
(`guard let found else`), helper mới ở
`Sources/Features/Health/ExtensionHealthMonitor.swift:181` (`drainQueuedScan`).

**Vì sao là bug.** `scan(confirming:)` xử lý một request đến giữa lúc scan bằng cách
bật `rescanQueued` (và `rescanConfirming`), rồi phát lại ở cuối task. Nhưng khối phát
lại nằm **dưới** `guard let found else { return }` — nhánh dành cho sweep fail/bị
cancel. Vì vậy một sweep thất bại quay ra sớm và: (a) request đến giữa lúc scan bị
nuốt hoàn toàn, (b) `rescanQueued`/`rescanConfirming` ở lại `true` với không gì xoá,
nên nó phát lại ở một scan *sau* đó mà người dùng không yêu cầu, và (c) nếu cờ
`rescanConfirming` còn `true` thì lần phát lại muộn đó áp một finding `notRegistered`
**chưa được xác nhận**, bỏ qua đúng cơ chế hold tồn tại để tránh một pill đỏ giả
dính hàng giờ (mỗi sweep còn spawn một `pluginkit` cho từng extension đã cài). Đây là
bug lớp 2 (cờ kẹt ở no-op path) và lớp 4 (race giữa Task async và main actor).

**Fix.** Tách phần phát lại thành `private func drainQueuedScan()` (xoá cả hai cờ
trước rồi replay với cờ confirming đã đọc), và gọi nó ở **cả hai** lối ra: nhánh
sweep rỗng và nhánh xử lý xong. Không đổi hành vi nào khác.

**Test.** `Tests/ExtensionHealthMonitorTests.swift:212`
`testAScanQueuedBehindAFailingSweepStillRuns` — sweep đầu throw, sweep thứ hai trả
`[:]`; gọi `scan()` hai lần liên tiếp và assert sweep được gọi 2 lần (và `scanTask`
về `nil`). Thiếu fix thì chỉ có 1 lần.

**Commit:** `b2ab427 fix(health): run the scan that arrived behind a failed sweep`

## TESTS

Chỉ chạy test hẹp theo brief; full suite để Tester chạy sau. Mọi lệnh dùng argument
`PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` vì
`/Applications/Agent Duck.app` đang được cài.

1. `-only-testing:VibeduckTests/InputSelectionTests` — **có fix:** 5/5 pass.
2. Cùng lệnh với `git stash push -- Sources/ConverterViewModel.swift` — **thiếu fix:**
   1 fail đúng test mới (`XCTAssertFalse failed - the card kept waiting on an input the
   flow had already left`), 4 test cũ vẫn pass. `git stash pop` khôi phục.
3. `-only-testing:VibeduckTests/UpdateChannelTests` — **có fix:** 9/9 pass (0.009 s).
4. Cùng lệnh với `git stash push -- Sources/Updater.swift` — **thiếu fix:** target test
   không build, `Tests/UpdateChannelTests.swift:81: error: type 'Updater' has no member
   'claimsCheck'`. `git stash pop` khôi phục.
5. `-only-testing:VibeduckTests/ExtensionHealthMonitorFlowTests` — **có fix:** 5/5 pass
   (0.452 s).
6. Cùng lệnh với `git stash push -- Sources/Features/Health/ExtensionHealthMonitor.swift`
   — **thiếu fix:** 1 fail đúng test mới
   (`Tests/ExtensionHealthMonitorTests.swift:229: error: XCTAssertTrue failed - the
   queued scan never ran after the sweep failed`), 4 test cũ vẫn pass. `git stash pop`
   khôi phục.

Không lần chạy nào khác ngoài sáu lần trên; không chạy `bash scripts/test.sh`.

## OBJECTIONS

- **Test của finding 2 là test mức rule, không phải mức hành vi.** Đọc `Updater.shared`
  trong test sẽ khởi động Sparkle (xem ghi chú trong `StatusItemController`), nên
  không thể dựng `Updater` thật để chạy đường `didSet`. Test pin rule mà cả hai entry
  point giờ đều đi qua; thiếu fix thì nó đỏ ở mức biên dịch, không phải ở mức assert.
  Nếu QC muốn bằng chứng mức hành vi thì phải thêm seam khởi tạo cho `Updater`
  (`ExtensionHealthMonitor` đã có tiền lệ này) — tôi cố ý không làm vì đó là thay đổi
  init của singleton, lớn hơn phạm vi bug này.
- **Finding 3 hiếm khi chạm trong production** vì đường `scan` không bao giờ cancel
  `scanTask`: nhánh sweep fail chủ yếu đến từ `ProcessSupervisor.offPool` không dựng
  được thread, hoặc `pluginkit` chết trước khi đọc gì. Fix nhỏ và an toàn, nhưng giá
  trị thực tế của nó thấp hơn hai fix kia.
- **Hai chỗ cùng lớp tôi cố ý không sửa**, vì chúng đổi hành vi UI mà chưa có bằng
  chứng bug và sẽ vượt phạm vi "fix bug thật":
  - `Sources/UserModeView.swift` — `RecentConversions` gọi `resign(_:)` trực tiếp,
    không qua `BulkActions.canResignOne`; đây là ứng viên cho race ký code (một item
    đang ký vẫn resign được), nhưng tôi chưa dựng được repro nên chưa dám đụng.
  - `OfficialVersionPrompt.checkBeforeLocalConvert` nuốt cú click Convert khi đang có
    một câu hỏi khác mở; người dùng thấy nút không phản ứng. Cần PM quyết định thông
    điệp (hàng đợi hay thông báo) trước khi sửa.
- **Không thêm file test mới** ở lượt này. Thêm file mới đòi chạy `xcodegen generate`
  và commit lại `Vibeduck.xcodeproj`; tôi đặt cả ba test vào file test sẵn có đúng
  đơn vị để tránh rủi ro đó. Nếu Tester muốn tách file thì cần một commit riêng kèm
  project đã regenerate.
- `Resources/engine/` được tạo cục bộ (đã gitignore) để xcodegen dựng được project;
  không nằm trong commit nào.

## Câu hỏi chưa giải quyết

1. Hai ứng viên cùng lớp ở `UserModeView` (`resign` bỏ qua `canResignOne`) và
   `OfficialVersionPrompt` (nuốt click Convert) có nằm trong scope đợt này không, hay
   để một wave riêng?
2. QC có muốn bằng chứng mức hành vi cho bug beta channel (thêm seam init cho
   `Updater`) hay chấp nhận test mức rule kèm ghi chú trên?
