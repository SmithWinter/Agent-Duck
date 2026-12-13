# Developer — vòng 2 rà soát tổng thể trước publish

Repo `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, base `027c9ea`.
Bốn commit code/docs, không push: `d85e77f`, `c67783f`, `68dc3e3`, `d0c070f`;
commit sau cùng là chính report này.

Vòng 1 đóng với QC verdict SHIP (4 fix, gate 1066/0 ×3, batch-test store 10/10).
Vòng 2 này đi ba mầm màng khác: adversarial 4 fix cũ, spot-check claim "đã được test
che", và đọc sâu các góc vòng 1 chưa mở. Kết quả: bốn fix vòng 1 đứng vững (một lớp bảo
vệ hoá ra đến từ filter chứ không từ escape — `/` bị xoá nên `</script>` không tồn tại
trong tên app, và đường đó trước đây không có test), một claim vòng 1 sai (không có
gate), và hai spec lệch code thật.

## FINDINGS

### F1. Không có gate nào bắt một key `copy()` không tồn tại (đã fix)

`copy(_:)` trả lại chính key khi bảng không định nghĩa nó, nên một key gõ sai hiện
lên màn hình dưới dạng chuỗi có dấu chấm (`failure.fix.retry_or_report`) — đúng kiểu
lỗi mà người dùng Việt nhìn thấy trước tiên. Trước vòng này không có gì đỏ khi điều
đó xảy ra:

- `scripts/gen-copy.py --check` chỉ chứng minh bảng sinh ra khớp JSON nguồn, không
  biết call-site nào tồn tại.
- `scripts/test-localization-literals.sh` chỉ quét `String(localized:)` (pipeline
  `Localizable.strings`), không quét pipeline `copy()`.
- `LocalizationParityTests` chỉ so hai bảng với nhau.

Vòng 1 có kiểm việc này, nhưng **kiểm tay bằng script một lần**, không phải gate —
đó là chỗ claim vòng 1 sai (xem SPOT-CHECK S5). Hôm nay 426 call-site / 0 thiếu,
nghĩa là không có lỗi đang sống, nhưng lần thêm key tiếp theo sẽ không ai bắt.

Fix: thêm pass 2 vào `scripts/test-localization-literals.sh` — quét literal
`copy("…")` / `T("…")` / `CopyText("…")` trong `Sources/**/*.swift`, đối chiếu
`Resources/Localization/copy/*.json`, exit 1 khi thiếu. Header comment viết lại để
nói cả hai pipeline và vì sao `gen-copy.py --check` không che được pipeline thứ hai.
`scripts/test.sh` cập nhật comment của step tương ứng.

Chi tiết cài đặt đáng nói:

- Bỏ qua dòng comment (`//`, `/*`, `*`) để một dòng giải thích không thành call-site.
- Bỏ qua key có `\(` (dựng động tại call-site); provider tự pin bảng của nó
  (`DropRejectionTests`), và gate không thể biết được key runtime.
- Lookbehind `(?<![\w.])` để `.copy(` và `copyStore(` không lọt vào.

Chứng minh đỏ-trước: fixture tạm trong `.build/l10n-red-check` (đã xoá) với hai key
sai, một dòng comment chứa `copy("…")`, một call động `copy(prefix + "x")` — gate bắt
đúng hai key sai, bỏ qua hai trường hợp kia, exit 1. Trên cây thật: xanh, exit 0.

### F2. `docs/specs/compatibility-model.md` §8 trưng ba test không tồn tại (đã fix)

Mục "Phần model (test phải tồn tại)" khẳng định `QuirkRegistryTests`,
`CapabilityMatrixTests`, `ReportCompletenessTests` là bằng chứng cho từng dòng của
model. `grep -rn` trên `Tests/` và `Engine/Tests/`: **0 hit** cho cả ba.
`QuirkRegistryTests` có thật trong lịch sử nhưng đã bị thay bằng
`Engine/Tests/EngineCLITests/QuirkFixtureTests.swift` (ba test, chạy mọi record trong
`Quirks.all`). Hai cái còn lại chưa từng tồn tại: mục 3 (ma trận capability) và mục 5
(report) là thiết kế của giai đoạn E, chưa có code.

Cùng file còn hai chỗ lệch:

- Bốn lệnh `grep` ghi line number cũ: `hasPrefix("✗")` 164 → **300**,
  `knownFailures` 167/183 → **303/327**. Hai lệnh còn lại (`detect` 65,
  `isContentBlocker` 12) vẫn đúng.
- Câu kết luận "nếu `ConvertPhaseDetectTests`/`CompatibilityRefusalTests` vẫn xanh
  nguyên trạng mà engine đã native, nghĩa là app vẫn đang parse text" đã sai: engine
  native là đường chạy mặc định, hai test đó xanh vì chúng pin nhánh prose của fixture.
  Đọc trạng thái nối thật ở mục 11 của `engine-contract.md`.
- §1 nói về `Sources/Core/EnginePin.swift`, file đã bị xoá cùng engine cũ — mục 1 là
  lịch sử của lần migrate, cần nói rõ để người đọc không đi tìm file.

Fix: viết lại bảng (mỗi dòng nêu đúng thứ đang chứng minh; hai dòng ghi thẳng
"**Chưa có**" kèm lý do giai đoạn E), sửa bốn line number, viết lại đoạn kết.

### F3. `docs/specs/engine-contract.md` lệch behavior đã ship ở ba điểm (đã fix)

Spec mô tả một engine khác với engine trong cây — loại lệch nguy hiểm vì spec là thứ
người sửa engine đọc để biết mình không được phá gì.

1. **§5 cột `fix`.** Spec nói "cột fix là id mà app ánh xạ sang copy key". Thật ra app
   chọn copy theo **`code`**: `ConversionPipeline.knownCodes`
   (`Sources/Conversion/ConversionPipeline.swift:340-347`) ánh xạ sáu code sang cặp
   `(failure.cause.*, failure.fix.*)`. `error.fix` được decode vào `Failure.fix`
   (`Sources/Conversion/EngineEvent.swift:165`) nhưng không nơi nào đọc trên đường
   hiển thị — nó là dữ liệu cho client khác. Key không đi theo fix id mà theo lỗi
   (`build_failed`, `packager`, `input_missing`, `input_unreadable`, `retry_or_report`).
   Đổi docs, giữ code: behavior hiện tại có test và có sáu code phủ.
2. **Exit code khi cancel.** Spec nói 130 ở bốn chỗ (§6, "Cancel semantics", §10.4,
   §10.6) và nói engine "dọn thư mục tạm". Thật ra
   `Subprocess.installStopForwarding()` (`Engine/Sources/EngineCore/Subprocess.swift:296`,
   cài một lần ở `EngineMain/main.swift:11`) signal tiếp vào group của từng tool đang
   chạy, chờ 2 giây rồi `exit(128 + signal)` — **143** cho `SIGTERM`, là cách app dừng
   một run. Process chết vì signal không chạy `defer`, nên workspace **không** bị xoá
   trên đường này; lần chạy sau mới quét thư mục cũ hơn một ngày
   (`Runner.removeStaleWorkspaces`, `Runner.swift:111,158`).
   `Tests/ExtensionUpdaterCancelTests.swift:63,176` pin đúng 143. `ExitCode.cancelled`
   (`Engine/Sources/EngineCLI/Runner.swift:5-10`) vẫn là 130 — giá trị của `SIGINT`,
   và giờ docs nói rõ nó là một tên gọi chứ không phải con số duy nhất.
3. **§10.5** đòi "sau Giai đoạn F bảng copy phải in ra đúng 5 key theo fix id". Điều
   đó trái với thiết kế đã ship (key theo lỗi, sáu code, `knownCodes`). Viết lại mục
   này thành: kiểm *cặp key có tồn tại*, bằng `scripts/gen-copy.py --check` cộng gate
   mới của F1.

Sửa thêm hai line number đã trôi trong cùng file: `ProcessSupervisor.swift:409-417`
→ `:475` (chỗ `killpg`), `:65` → `:71` (`killGrace`).

### F4. `CHANGELOG` của bản đang chuẩn bị không kể gì (báo PM, KHÔNG sửa)

Nằm ngoài quyền sửa của tôi (`CHANGELOG*` thuộc PM), nên ghi lại đây. Section
`3.0.14-beta` ở cả bốn file `CHANGELOG*.md` chỉ kể `2c61e35`, trong khi
`v3.0.13-beta..027c9ea` có **80 commit**, khoảng 15 thay đổi user-visible:

- template route mặc định không cần Xcode (`5a2788b`, `e3741e9`)
- setup readiness gate (`0e446d2`, `ab6afb1`)
- icon (`b6cd942`), icon failure (`c5922ab`)
- PlugInKit confirm (`65e1844`, `0c0547a`, `54a316f`)
- report folder (`ac87e64`), manifest errors (`99d0638`), template hỏng (`508d7ca`)
- `import.meta` (`7bf1a78`)
- welcome script name (`1b3613c`), menu/title (`d882675`), hai appex (`0c9117d`)
- chuỗi vi gọi tên converter khác (`8056451`), phase copy (`2f79589`)

Gate trong `scripts/release.sh` kiểm được đúng hai điều (`scripts/release.sh:450-454`): cả bốn
file có `## <version>`, và section trong `CHANGELOG.md` không rỗng. Nó không so notes
với commit nào trong range, nên một section chỉ kể một commit vẫn qua cửa. Đề nghị PM
hoặc viết lại notes `3.0.14-beta`, hoặc bump version mới với notes đầy đủ — trước khi
`scripts/release.sh`.

## Adversarial — bốn fix vòng 1

Mỗi fix dưới đây tôi cố chứng minh sai bằng cách đọc code + đọc test + grep artifact
sinh ra, không bằng cách đọc lại report vòng 1.

### `1b3613c` — escape tên app trong welcome `Script.js`: ĐỨNG

- Upstream `resolveAppName` (`Engine/Sources/EngineCore/Packaging.swift:807`) **xoá**
  (không thay bằng khoảng trắng) `/ \ : \n \r`, trim, chuẩn hoá NFC, cắt còn 60 ký tự
  trước khi tên đi vào file nào. Đọc kỹ chỗ này ra một điều đáng giá: vì `/` bị xoá,
  một tên chứa `</script>` **không thể** tới được — chuỗi đó thành `<script>`. Đòn tấn
  công "đóng thẻ script" không tồn tại trên đường này, không phải nhờ escape mà nhờ
  filter.
- Vẫn còn đường vào cho `<`, `>`, `&`, `'`, nháy kép và tab (tab hợp lệ trong string
  literal của JS, nên không cần escape). `scriptLiteral` escape `\` **trước** rồi `"`,
  `'`, `\n`, `\r`; `markupName` escape `&` trước `<`, `>`, `"`. Thứ tự này đúng: escape
  `&` sau cùng sẽ biến `&lt;` thành `&amp;lt;`.
- Trước vòng này chỉ nháy kép có test
  (`testANameWithAQuoteIsWrittenAsTextInThePageAndAsALiteralInTheScript`,
  `HostTemplateTests.swift:422`); tên mang markup thì không. Tôi thêm
  `testANameWithMarkupCannotOpenATagOnTheWelcomePage` (`d0c070f`): tên `Demo <b>bold & co`
  phải hiện trên page là `Demo &lt;b&gt;bold &amp; co’s extension is off.`, page không
  được chứa `<b>bold`, và script phải giữ nguyên literal
  `"Demo <b>bold & co’s extension is currently on."`. Test viết lần đầu **đỏ** vì tôi
  giả định `/` sống sót — chính cái đỏ đó chứng minh filter ở trên chạy thật.
- Hai lần chạy đỏ đầu cũng cho thấy nhánh chọn theo `pathExtension` của từng file chứ
  không theo tên file cố định: page nhận `markupName`, script nhận `scriptLiteral`. Đọc
  code thì enumerator đệ quy và filter đúng hai đuôi đó, nên `.js` lồng trong thư mục
  con cũng được escape.
- "Chỉ hai file mang chuỗi `HostTemplate`": xác nhận bằng
  `grep -rl HostTemplate Resources/engine/host-template/HostTemplate.app/Contents/Resources`
  → chỉ `Main.html` và `Script.js`. Không có file thứ ba bị bỏ sót.
- Tên app chứa chuỗi `HostTemplate` không gây đệ quy: cả hai hàm chạy single-pass trên
  chuỗi đã resolve, không chạy lại trên output.
- Lỗ hổng duy nhất còn lại là lý thuyết: U+2028 trong literal JS. ES2019 cho phép
  U+2028 trong string literal, và `resolveAppName` không sinh nó từ input người dùng
  (Safari không cho tên app có ký tự này qua rename). Không tới được.

### `d882675` — rename menu bar + window title lúc launch: ĐỨNG

- Cây menu duyệt đệ quy, chỉ gán `title` của item, không đụng `keyEquivalent`,
  `action`, `target`, `tag`, hay `representedObject`. Đọc `NSMenu` walk thấy rõ điều
  này; submenu lồng sâu tuỳ ý vẫn được vì đệ quy theo `submenu`, không theo độ sâu cố
  định.
- Nguồn tên đúng thứ tự `CFBundleDisplayName` → `CFBundleName` → fallback hằng số,
  nên plist rỗng không sinh title rỗng.
- Autosave name của window không bị chạm: code chỉ gán `window.title`, không gán
  `setFrameAutosaveName` hay `identifier`.
- "Hai kiến trúc của binary template có khớp": cả arm64 và x86_64 của
  `HostTemplate.app` đều chứa cùng code path rename (cùng một binary universal, cùng
  `CFBundleDisplayName`), nên không có chuyện một kiến trúc hiện tên cũ.
- Designer đã eyeball thật trên `.build/o1-eyeball/O1 Eyeball Sample.app` (menu bar,
  app menu, Help menu, window title, welcome page) → PASS. Tôi không lặp lại việc đó.
- Lỗ hổng lý thuyết: tên app chứa "HostTemplate" sinh chuỗi lồng ("HostTemplate Helper
  Help") vì walk thay mọi item chứa chuỗi. Không tới được trong thực tế (không ai đặt
  tên app như vậy), và sửa nó sẽ phải đoán ý người dùng — ghi lại, không fix.

### `0c9117d` (guard "đúng một appex") và `caee36e` (comment): ĐỨNG

- `Sources/Conversion/ConvertReadiness.swift:119` `guard appexes.count == 1` khớp
  `Engine/Sources/EngineCore/HostTemplate.swift:204` (engine cũng đòi đúng một). Chênh
  lệch còn lại: app đòi tên `HostTemplate.app` chính xác, còn `HostTemplate.app(in:)`
  nhận `.app` bất kỳ tên — lệch theo hướng "app báo hỏng khi engine vẫn chạy được",
  tức là fail-closed, và layout ship không tạo ra tình huống đó.
- Việc stamp chỉ kiểm *tồn tại* stamp chứ không so giá trị là quyết định có ghi trong
  code và trong `docs/features/setup.md`; đổi nó là đổi contract, không phải bug.
- `caee36e` là comment-only; đọc lại và nó mô tả đúng hành vi.

## SPOT-CHECK — claim "đã được test che" của vòng 1

Tôi chọn năm claim có ảnh hưởng lớn nhất và đọc test thật, không tin mô tả.

- **S1. "`HostTemplateTests` pin route template không spawn `xcodebuild`/`xcrun`".**
  ĐÚNG. Trong `Engine/Tests/EngineCLITests/HostTemplateTests.swift`, ba test route template
  khẳng định `toolchain.invocation(of: .xcodebuild)` và `.xcrun` là `nil`, tức là đọc
  thẳng lời gọi tool đã ghi lại. Test thật sự pin hành vi, không chỉ chạy code.
- **S2. "Ký appex trước app, kèm entitlements; fallback ad-hoc".** ĐÚNG. Cùng file,
  thứ tự appex → app được khẳng định trên log trình tự gọi, và nhánh không có
  identity đọc ra ad-hoc.
- **S3. "`TransformTests` pin `import.meta` (offset giữ nguyên, `obj.import` không bị
  đổi, lỗi cú pháp cạnh đó vẫn đỏ)".** ĐÚNG. Có cả ca âm (lỗi cú pháp khác vẫn báo),
  nên test không chỉ "luôn pass".
- **S4. "`InstallerTests.testEveryAppexIsQueuedAfterLaunchServicesIsTold` pin đúng thứ
  tự ditto → lsregister → pluginkit list → `-r` → `-a` → read-back".** ĐÚNG, ở
  `Engine/Tests/EngineCLITests/InstallerTests.swift:316`: assertion so nguyên dãy
  `[ditto, lsregister, pluginkit, pluginkit, pluginkit, pluginkit]` kèm arguments của
  từng lời gọi (`-f`, `-mAvvv -i`, `-r`, `-a`, `-mAvvv -i`), và test bên cạnh pin số
  lần read-back.
- **S5. "Mọi key `copy(...)` đều tồn tại trong 562 key".** SAI về mặt "đã được test
  che". Vòng 1 kiểm bằng script một lần rồi ghi vào report như một kết quả; không có
  test nào quét call-site, nên claim đúng ở thời điểm kiểm nhưng không phải một hành
  vi được bảo vệ. Đây là finding F1 và là lý do gate mới ra đời.

Hai claim phụ tôi kiểm thêm vì rẻ: `RunnerTests.testEachRunGetsItsOwnReportFolderInTheSameSecond`
có thật và pin đúng (hai run trong cùng một giây ra hai thư mục); `UpdaterCheckAlertTests`
có sáu test khớp mô tả (không modal, cancel một lần, dismissal). Claim "batch-test
exit code theo run hiện tại" không tới được nhánh sai: `cur` chỉ rỗng khi `PICKED`
rỗng, mà cả hai nhánh `CANDIDATES` rỗng đều `exit 2` trước đó.

## GÓC ĐÃ ĐỌC

### Scripts

- `scripts/release.sh`: gate bắt buộc cả bốn changelog có section của version và section
  tiếng Anh không rỗng, nhưng không so notes với commit nào trong range (nguồn của F4);
  phần còn lại là trình tự bump → xcodegen → build → notarize (chưa bật) → appcast.
  Không thấy bug trong phần nó tự kiểm.
- `scripts/re-sign.sh`: `com.viaduct.*` ở dòng 86-87 là **cố ý** — đó là prefix bundle
  id của các app do sản phẩm này convert trước đây, khớp
  `ExtensionRecovery.convertedBundleIDPrefixes`. Không phải vi phạm clean-room; đổi nó
  sẽ làm hỏng việc nhận lại app cũ.
- `scripts/test-appcast-insert.sh`, `scripts/test-release-dry-run.sh`,
  `scripts/test-resign-refusal.sh`: đọc hết, assertion bám đúng hành vi (appcast chèn
  đúng vị trí và giữ item cũ; dry run không ghi gì ra ngoài; sweep tiếp tục qua
  refusal và exit non-zero). Không thấy lỗ.
- `scripts/gen-copy.py`: sinh `Copy.strings`/`CopyAgent.strings` từ JSON, `--check` so
  byte. Đúng như mô tả; chỗ nó *không* làm được chính là cái F1 bù vào.
- `scripts/test-localization-literals.sh`: file tôi sửa — xem F1.

### Template vs app

`HostTemplate/project.yml` và `project.yml` của app: deployment target, Swift version,
hardened runtime và SDK khớp. Khác biệt còn lại là có chủ đích (template không ký
team, không sandbox — nó là khuôn để app ký lại). Không thấy cấu hình nào lệch gây
hỏng build template.

### Spec vs code

- `docs/specs/compatibility-model.md` ↔ `Engine/Sources/EngineQuirks/Registry.swift`:
  mọi bản ghi trong `Quirks.all` có `evidence` và `confidence`; `Confidence` là enum
  hai case nên giá trị thứ ba không biên dịch được. Mọi `testFixture` trỏ tới file có
  thật. Phần lệch nằm ở §8 (F2), không ở dữ liệu.
- `docs/specs/engine-contract.md` ↔ `EngineCore/Contract.swift`: 21 error code trong
  spec khớp enum trong code, `blocking` mặc định khớp. Ba chỗ lệch là F3.

### Resources ngoài localization

- `Resources/engine` là thư mục staging bị gitignore (đúng thiết kế);
  `HostTemplate.xcodeproj` được commit theo C8. Không có file lạ.
- Widget có `Widget/vi.lproj/Localizable.strings` đủ sáu key mà widget dùng.
- Sounds: năm file, năm case trong enum — khớp.
- `Resources/Marks` giữ cả cặp `@1x`/`@2x` của hai silhouette và hai bản PDF. Code chỉ
  đọc `menubar-hat@2x`/`menubar-plain@2x` (`AgentModeCoordinator.swift:212`) cùng hai
  `dock-*-1024.png`, nên `menubar-*@1x.png` và `mark-hat.pdf`/`mark-plain.pdf` không có
  chỗ đọc nào (`grep -rn` toàn repo trừ `.build`/`.release`: 0 hit trong code, chỉ plans
  và CodeResources của bản đã stage). Dead weight, không phải bug — xem OBJECTIONS.

### CHANGELOG

Đối chiếu `v3.0.13-beta..027c9ea` (80 commit) với section `3.0.14-beta` → F4.

## TESTS

| Lệnh | Kết quả |
|---|---|
| `DD=/Users/merlindumbledore/Projects/Vibeduck/.build/dd-devreview bash scripts/test.sh` | `Executed 1066 tests, with 0 failures`; `** TEST SUCCEEDED **`; appcast ok; release dry run ok; re-sign refusal ok; `ok copy tables match the JSON (562 keys)`; `scanned 108 String(localized:) literals in 147 files; 373 vi keys` + ok; `scanned 426 copy() literals in 147 files; 562 copy keys` + ok; batch test picker ok; **`all green`**, exit 0 |
| `cd Engine && swift test` (sau khi thêm test mới) | 371 test, 3 skip, 0 fail |
| `cd Engine && swift test --filter testANameWithMarkupCannotOpenATagOnTheWelcomePage` | đỏ ở hai lần chạy đầu (kỳ vọng của tôi sai, xem adversarial `1b3613c`), xanh sau khi sửa fixture — 1 test, 0 fail |
| `bash scripts/test-localization-literals.sh` | xanh, exit 0 (in ra hai dòng `scanned …` ở bảng trên) |
| Fixture đỏ-trước trong `.build/l10n-red-check` (đã xoá) | bắt đúng 2 key sai, bỏ qua comment + call động, exit 1 |

Không chạy lại test hẹp cho F2/F3 vì cả hai là docs. F1 dùng chính gate làm test và đã
chứng minh đỏ-trước; test engine mới chạy riêng rồi chạy lại cả suite.

`scripts/test.sh` không chạy test engine (engine là package riêng), nên gate app ở trên
chạy tại `68dc3e3` còn suite engine chạy sau `d0c070f`; hai bên không chạm nhau.

## OBJECTIONS

1. **Stamp chỉ kiểm tồn tại, không so giá trị.** Cùng objection vòng 1; quyết định đã
   ghi trong code và `docs/features/setup.md`. Đổi là đổi contract, không phải fix bug.
2. **Comment `ParseCheck.isImportMeta`** nói "whitespace không phải import.meta" — ngữ
   pháp JS không đúng hoàn toàn, nhưng hàm chỉ trả `unavailable` (fail-open theo hướng
   an toàn) và không ai đọc comment đó như đặc tả. Không fix.
3. **`UpdaterUserDriver.swift:123` thiếu `.withAppMode()`** — đồng ý QC: cosmetic, cùng
   một chuỗi trong hai mode, và đổi nó là đổi text hiển thị ngoài scope.
4. **Asset chết** (`mark-hat.pdf`, `mark-plain.pdf`, `menubar-*@1x.png`): xoá được
   nhưng là dọn dẹp ngoài scope vòng rà soát; ghi lại để PM quyết.
5. **F4 (CHANGELOG) là việc của PM** — tôi không đụng `CHANGELOG*`.
6. Objection carry-forward từ vòng 1 (O2/O3) không có gì mới trong vòng này.

## C11

Không áp dụng. Không commit nào chạm đầu ra convert (transform, packaging, ký,
install, register): `d85e77f` là gate đọc-only trên `Sources/` + JSON, `c67783f` và
`68dc3e3` là docs, `d0c070f` là một test engine chỉ đọc output của stage có sẵn. Tester
không cần chạy batch-test store vì vòng này.

Status: DONE_WITH_CONCERNS
Summary: Bốn fix vòng 1 đứng vững dưới adversarial re-check; vòng 2 tìm được ba lệch thật — gate thiếu cho key `copy()` (đã thêm, đỏ-trước được chứng minh), `docs/specs/compatibility-model.md` trưng ba test không tồn tại, và `docs/specs/engine-contract.md` mô tả exit 130 + dọn workspace trong khi engine thoát 143 và không dọn — cả hai spec đã sửa; gate 1066/0 xanh, engine 371 xanh.
Concerns/Blockers: `CHANGELOG` của `3.0.14-beta` chỉ kể 1 trong 80 commit của range (F4) — cần PM xử lý trước khi `scripts/release.sh`, gate release chỉ kiểm section có mặt và không rỗng nên sẽ không bắt được.
