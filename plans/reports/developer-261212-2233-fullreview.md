# Deep-review toàn bộ trước publish — Developer

Vai trò: Developer (deep-review nhánh code của diff `v3.0.13-beta..HEAD`, không
verify lại acceptance đã xanh). Base `v3.0.13-beta` → làm việc trên `d9cc179` (3
commit của tôi: `fe65d37`, `9fee255`, `d9cc179`), rồi commit chính report này lên
trên. Máy macOS 27.3 arm64, timezone Asia/Saigon. Không push, không bump version.

Phạm vi đã đọc hết: `Engine/Sources/EngineCore/{HostTemplate,Install,Packaging,
ParseCheck,Pipeline,Contract,Subprocess}.swift`, `EngineCLI/{Invocation,Runner}`,
`HostTemplate/` (project + app/appex sources + tài nguyên đóng băng),
`Sources/Features/Setup/*`, `Sources/Conversion/ConvertReadiness.swift`,
`Sources/ConverterViewModel*.swift`, `Sources/App.swift`,
`Sources/Features/Resign/ExtensionResigner.swift`, `Sources/UpdaterUserDriver.swift`,
`Sources/Features/BatchConvert/ConversionQueue(+View)`,
`Sources/Features/Main/MainCards.swift`, `Sources/UserModeView.swift`,
`Sources/Features/Shared/StatusItemController.swift`, `scripts/batch-test.sh`,
`project.yml`, và `docs/features/setup.md` + `docs/runbook/engine.md`.

## Kết luận ngắn

Hai bug thật, mỗi bug có test hẹp chạy đỏ trước khi sửa và xanh sau, cộng một
comment sai mô tả hành vi đã bị xoá:

| Commit | Nội dung | Vùng |
|---|---|---|
| `fe65d37` | fix(engine): script welcome ghi tên app, không chỉ trang HTML | Engine assembly (C11) |
| `9fee255` | fix(setup): template có hai appex là bản cài hỏng | App ↔ engine contract |
| `d9cc179` | docs(queue): bỏ câu mô tả "Xcode stop" không còn tồn tại | Comment lệch code |

Còn một finding **chưa fix** (OBJECTION O1) mà tôi cho là finding nặng nhất về
mặt người dùng thấy: app đã convert mở ra với tiêu đề cửa sổ và menu bar ghi
"HostTemplate". Nó nằm trong nib đã biên dịch, không thể vá bằng thay chuỗi, và
không có test tự động nào bắt được — cần quyết định của PM.

---

## FINDINGS

### F1 — App đã convert mở ra đọc "HostTemplate's extension is currently on"

**Mức độ:** cao về mặt người dùng thấy (mọi app convert ra đều sai tên), không
làm hỏng chức năng convert.

**File:dòng:** [HostTemplate.swift:335](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/HostTemplate.swift:335)
(`renameExtensionPage`), cùng
[ViewController.swift:43](/Users/merlindumbledore/Projects/Vibeduck/HostTemplate/HostTemplate/ViewController.swift:43)
và [Script.js](/Users/merlindumbledore/Projects/Vibeduck/HostTemplate/HostTemplate/Resources/Script.js).

**Cách phát hiện:** đọc `HostTemplate/` (vùng 2 của brief) thay vì chỉ đọc engine.
`assemble` gọi `renameExtensionPage`, hàm này lọc `pathExtension == "html"`. Nhưng
copy của trang chào nằm ở **hai** file: `Base.lproj/Main.html` và `Script.js`.
Template đóng băng trong repo có 3 lần "HostTemplate" trong `Script.js`, và
`ViewController.didFinish` gọi `show(<state>, true)` (nhánh `#available(macOS 13,*)`,
deployment target 15.0 nên luôn đúng), tức script ghi đè **cả ba** đoạn text của
trang bằng literal của chính nó. Kết quả: trang HTML đã được đổi tên đúng, rồi bị
script ghi đè lại thành "HostTemplate’s extension is currently on" ngay khi cửa sổ
mở. Comment ngay trên hàm đã nêu đúng ý định ("naming the wrong one while the user
is looking at Safari's settings is worse than saying nothing") — implementation bỏ
sót một file, và không test nào đếm file thứ hai.

**Fix:** `renameExtensionPage` nhận thêm `.js`, và escape theo ngữ cảnh:
`markupName` (entity HTML, như cũ) cho `.html`, `scriptLiteral` (`\"`, `\\`, `\'`,
`\n`, `\r`) cho `.js`. Hai escape khác nhau là bắt buộc: entity trong literal JS
sẽ hiện `&quot;` trên màn hình, còn dấu `"` trần trong literal sẽ kết thúc chuỗi
và làm chết script của trang (nút "Quit and Open Safari Settings" mất theo).
`resolveAppName` chỉ loại `/ \ : \n \r` nên dấu `"` trong tên app là có thật
(đường `--app-name`).

**Test đi kèm**
([HostTemplateTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/HostTemplateTests.swift)):
fixture `makeTemplate` nay dựng thêm `Contents/Resources/Script.js` đúng hình dạng
template ship.

- `testAssemblyNamesTheAppInTheScriptThatRewritesTheWelcomePage` — đỏ trước fix
  (`XCTAssertTrue(script.contains("Demo’s extension is currently on."))` và
  `XCTAssertFalse(script.contains("HostTemplate"))` đều fail), xanh sau.
- `testANameWithAQuoteIsWrittenAsTextInThePageAndAsALiteralInTheScript` — app name
  `Say "Hi"`: trang phải có `Say &quot;Hi&quot;’s …`, script phải có
  `"Say \"Hi\"’s …"`. Trước fix phần script fail.

**C11: đụng đầu ra convert** — fix nằm trong assembly của `.app` (packaging). Tester
cần chạy `scripts/batch-test.sh` lấy mẫu store ngẫu nhiên trước khi coi là xong;
unit test với fixture không thay được bằng chứng đó.

### F2 — Setup báo "Sẵn sàng" cho template mà engine chắc chắn từ chối

**Mức độ:** thấp (cần một template hỏng kiểu rất hẹp), nhưng đúng loại lệch
contract app ↔ engine mà brief yêu cầu săn.

**File:dòng:** [ConvertReadiness.swift:119](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConvertReadiness.swift:119)
so với [HostTemplate.swift:204](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/HostTemplate.swift:204).

**Cách phát hiện:** đối chiếu từng bước kiểm template giữa hai phía. Engine
`HostTemplate.open` đòi **đúng một** appex (`guard appexes.count == 1`); app chỉ đòi
**ít nhất một** (`!appexes.isEmpty`). Template có hai appex → dòng readiness xanh,
`isDone(.engine) == true`, `preparing` cho setup đi tiếp; lần convert đầu tiên chết
với `ENGINE_MISSING` thay vì màn setup chỉ đúng thành phần hỏng.

**Fix:** `guard appexes.count == 1 else { return .broken(.noAppex) }`, doc của case
`.noAppex` nói rõ "không có đúng một". `docs/features/setup.md` (mục ConvertReadiness
và bảng trạng thái của `templateState`) sửa theo, vì câu cũ ghi "ít nhất một".

**Test đi kèm**
([ConvertReadinessTests.swift:189](/Users/merlindumbledore/Projects/Vibeduck/Tests/ConvertReadinessTests.swift:189),
`testAnAppWithTwoAppexesIsBroken`): đỏ trước fix (`("ok") is not equal to
("broken(…noAppex)")`), xanh sau.

C11: không đụng đầu ra convert — chỉ là check read-only trong app.

### F3 — Comment còn mô tả "Xcode stop" đã bị xoá

**File:dòng:** [ConversionQueue.swift:434](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueue.swift:434).

`runEnded` ghi "except for an Xcode stop, which ends the batch", trong khi
`StopReason.needsXcode` và `RunEnd.needsXcode` đã bị xoá khỏi diff này; thứ duy
nhất kết thúc lô là cancel của người dùng. Comment sửa lại đúng hành vi (commit
`d9cc179`, không có test — comment-only).

---

## OBJECTIONS

### O1 — Tiêu đề cửa sổ và menu bar của app đã convert ghi "HostTemplate" (chưa fix)

Finding nặng nhất về mặt người dùng thấy mà tôi **không** tự fix trong đợt này.

**Bằng chứng**

- Template đóng băng: `strings Resources/engine/host-template/HostTemplate.app/Contents/Resources/Base.lproj/NSWindowController-B8D-0N-5wS.nib`
  → 2 lần `HostTemplate` (title cửa sổ + autosave name);
  `…/MainMenu.nib` → `HostTemplate`, `About HostTemplate`, `Hide HostTemplate`,
  `Quit HostTemplate`, `HostTemplate Help`.
- Nguồn: [Main.storyboard:80](/Users/merlindumbledore/Projects/Vibeduck/HostTemplate/HostTemplate/Base.lproj/Main.storyboard:80)
  (`<window … title="HostTemplate" …>`) và `:15-56` (các `menuItem`).
- Assembly chỉ ghi `Info.plist` và tài nguyên của appex; nib là **đã biên dịch**,
  thay chuỗi trong nib không an toàn (keyed archive, độ dài chuỗi nằm trong dữ liệu).
- Đường xcodebuild cũ **không** có lỗi này: packager sinh storyboard với tên app
  đã điền sẵn. Đây là regression của route template (ADR-0007), đúng vùng 1-2 của
  brief.

**Vì sao chưa fix:** không có test tự động nào pin được một nib đã biên dịch, nên
nó không thoả tiêu chí "fix + test hẹp xanh". Hai hướng fix đều cần thêm một vòng
Designer (đổi UI hiển thị) và một lần rebuild template:

1. (nhỏ nhất) `HostTemplate/HostTemplate/AppDelegate.swift`: trong
   `applicationDidFinishLaunching`, đổi `NSApp.mainMenu` — thay chuỗi placeholder
   trong title của các item — và đặt `title` cửa sổ từ
   `CFBundleDisplayName`/`CFBundleName` của bundle. ~12 dòng, không sửa storyboard.
2. Sửa `Main.storyboard` để title cửa sổ rỗng và đặt tên lúc launch; menu vẫn phải
   đổi ở (1).

Đề nghị PM quyết: đưa vào đợt này (kèm Designer eyeball + rebuild template) hay
thành follow-up trước bản public đầu tiên. Nếu chỉ chọn một nửa, (1) phủ cả tiêu đề
cửa sổ lẫn menu.

### O2 — Giả định "add mới ⇒ UUID mới" chưa có bằng chứng daemon thật

`Installer.confirm` / `ExtensionResigner.confirmRegistration` chỉ nhận record có
UUID **không** nằm trong tập stale đọc trước khi `pluginkit -r` + `-a`. Nếu daemon
tái dùng UUID cho cùng path sau `-r`, mọi lần `--install` lại (đúng ca re-convert
thường gặp) sẽ chờ hết cửa sổ rồi fail `INSTALL_FAILED`. Trong range này **không**
có lần chạy thật nào chứng minh điều ngược lại: Tester 2026-12-10 chỉ chứng minh
`-a` sau khi record đã biến mất sinh UUID mới, còn cặp `-r` rồi `-a` thì chưa.
Tôi đã định tự kiểm bằng một bundle giả trong `/tmp` + `pluginkit -a/-r` nhưng bị
policy chặn (đụng PlugInKit của máy) nên không làm — không muốn đụng state máy của
maintainer mà chưa xin phép.

Đề nghị Tester: convert **hai lần** cùng một extension với `--install` trên máy
thật (hoặc batch-test `--install` với `-n 2 --ids <cùng id>`), xác nhận lần thứ hai
exit 0 trong vài giây chứ không treo 15s. Nếu treo: fix nằm ở chỗ so sánh, không
phải chỗ chờ.

### O3 — Đường re-sign vẫn add trước `lsregister` và không đọc lại (đã biết, ngoài scope)

[ExtensionResigner.swift:186](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift:186)
(`resignBlocking`) và `SafariExtensionReinstaller` vẫn giữ thứ tự cũ. Hệ quả: sau
re-sign, dòng sức khoẻ có thể báo `.notRegistered` cho tới khi người dùng bấm Fix
(đường Fix đã confirm được). Đã ghi ở report registration trước; tôi không đụng vì
cùng lý do — sửa nó là mở lại vòng verify registration. Chuyển tiếp.

### O4 — `markupName`/`scriptLiteral` chỉ thay tên trong app bundle, không trong appex

Cố ý: file của extension người dùng không được sửa. Nếu một extension có file
`.js`/`.html` chứa chuỗi "HostTemplate" thì nó nằm trong appex, không bị chạm.

---

## Những vùng đã rà và vì sao tin là đã được test che

Ghi lại để PM/QC biết chỗ nào không có finding vì đã có test, không phải vì bỏ qua:

- **`Install.register`/`confirm`** — thứ tự lsregister → remove → add → read-back,
  midpoint re-add, fail path: pin bởi `InstallerTests` (đọc lại lệnh, số read-back,
  mã lỗi + detail). Phần không pin được là hành vi daemon thật (O2).
- **`PackagingStage` hai route** — route template không spawn `xcodebuild`/`xcrun`,
  ký appex trước app và appex có entitlements, fallback ad-hoc, từ chối template
  sai version/thiếu appex/thiếu plist: `HostTemplateTests` pin từng cái. `finish`
  dùng chung nên artifact và `PackagedApp` không thể lệch giữa hai route.
- **`ParseCheck` + `import.meta`** — stand-in cùng độ dài, `import` trước `.` không
  bị blank: `TransformTests` và fixture `sfdc-police-salesforce-urls.js`.
- **`Runner.reportDirectory`** — mỗi lượt một thư mục trong cùng một giây:
  `RunnerTests`. **`Pipeline.sentence(for:)`** — mỗi `ManifestError` một câu, và
  `MANIFEST_INVALID` giữ detail: `PipelineTransformTests` + docs `engine.md`.
- **`ConvertReadiness`** — engine/template/stamp/appex/codesign, đo một lần rồi
  cache, và "install của chính test host là ready": `ConvertReadinessTests` (12
  test, gồm test mới của F2).
- **`SetupFlow`** — thứ tự bước, skip disk khi không có browser, `preparing` mở
  đúng bước, mọi thứ xong thì vào welcome, "Để sau" ở bước cuối: `SetupFlowTests`
  (11 test). `SetupView` là view thuần, không có logic mới ngoài `diagnosticKey`
  (thuần, đọc theo thứ tự engine → template → codesign).
- **Bỏ Xcode gate** — `RunEnd`/`StopReason` đã xoá case, `panelTakesColumn` bỏ tham
  số, không còn copy key mồ côi (`queue.finish.xcode`, `queue.summary.xcode`,
  `queue.reason.needs_xcode`, `queue.reason.xcode_required`: 0 hit trong
  `Sources/` + `Resources/`); `ConversionQueueFlowTests`/`ConversionQueuePanelTests`
  cập nhật theo và xanh.
- **`UpdaterUserDriver`** — panel không dùng modal session (đúng: Sparkle chỉ fetch
  sau khi `showUserInitiatedUpdateCheck` return), `checkCancellation` chỉ chạy một
  lần, terminal callback nào cũng đi qua `dismissCheckAlert`: `UpdaterCheckAlertTests`.
- **`batch-test.sh`** — `EXTRA_ARGS` đi bằng argument (bash không export được array),
  `write_stats` exit theo run hiện tại: Tester đã chạy convert thật exit 0 với
  `run hiện tại: 1/1 passed`.
- **Localization** — mọi key `copy(...)`/`CopyText(...)` trong file `Sources/**` bị
  đổi đều tồn tại trong 562 key của `Resources/Localization/copy/*.json` (kiểm bằng
  script đối chiếu, 0 key thiếu).

## TESTS ĐÃ CHẠY

| Lệnh | Kết quả |
|---|---|
| `cd Engine && swift test` (baseline trước khi sửa) | PASS — 368 test, 3 skip, 0 fail |
| `cd Engine && swift test --filter HostTemplateTests` (trước fix F1) | **FAIL đúng dự kiến** — 3 assertion ở 2 test mới |
| `cd Engine && swift test --filter HostTemplateTests` (sau fix F1) | PASS — 20 test, 0 fail |
| `xcodebuild test … -only-testing:VibeduckTests/ConvertReadinessTests` (trước fix F2, chạy lại với guard cũ) | **FAIL đúng dự kiến** — `("ok") is not equal to ("broken(…noAppex)")` |
| `xcodebuild test … -only-testing:VibeduckTests/{ConvertReadinessTests,SetupFlowTests,ConversionQueueFlowTests}` (sau fix) | PASS — 57 test, 0 fail |
| `cd Engine && swift test` (sau cả hai fix) | PASS — 370 test, 3 skip, 0 fail |
| `DD=.build/dd-devreview bash scripts/test.sh` | PASS — 1066 test, 0 fail, `** TEST SUCCEEDED **`, rồi các bước appcast/release/re-sign/copy-tables/literals/picker đều ok, exit 0 |

Mọi lệnh `xcodebuild` đều truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`
như argument; chỉ dùng DerivedData `.build/dd-devreview`, không chạm `.build/test-dd`.

## C11

`fe65d37` đụng đầu ra convert (assembly `.app`: nội dung `Script.js` của app được
đóng). Cần batch-test lấy mẫu store ngẫu nhiên trước khi coi là xong. `9fee255` và
`d9cc179` không đụng đầu ra.

## Status

Status: DONE_WITH_CONCERNS
Summary: Hai bug thật đã fix kèm test hẹp (script welcome của app convert không còn ghi "HostTemplate"; setup không còn báo sẵn sàng cho template hai appex), engine 370 test và full gate 1066 test xanh trên `.build/dd-devreview`.
Concerns/Blockers: O1 — tiêu đề cửa sổ và menu bar của app đã convert vẫn ghi "HostTemplate" (nằm trong nib đã biên dịch, không có test tự động, cần PM quyết + Designer eyeball + rebuild template); O2 — giả định "add mới ⇒ UUID mới" của bước confirm registration chưa có bằng chứng daemon thật, cần Tester convert hai lần với `--install`; `fe65d37` thuộc C11 nên cần batch-test store trước khi ship.
