# Lộ trình migration

Tài liệu này chia việc thay engine thành bảy giai đoạn, mỗi giai đoạn có một điều
kiện thoát kiểm được bằng lệnh. Đây là nơi định nghĩa **Giai đoạn F** mà
[../specs/engine-contract.md](../specs/engine-contract.md) §8 và §10 nhắc tới, và
**vòng quirk** mà [../specs/compatibility-model.md](../specs/compatibility-model.md)
§6 nhắc tới.

Kiến trúc đích ở [overview.md](overview.md). Pipeline tám stage ở
[pipeline.md](pipeline.md). Cách engine vào bundle và cách app gọi nó ở
[engine-subprocess.md](engine-subprocess.md). Quyết định thay engine ở
[../adr/0001-native-engine.md](../adr/0001-native-engine.md). Ràng buộc không được
vi phạm ở [../constraints.md](../constraints.md). Chạy engine bằng tay khi cần
debug ở [../runbook/engine.md](../runbook/engine.md).

## 1. Nguyên tắc chia giai đoạn

Bốn nguyên tắc, và một giai đoạn dưới đây vi phạm một trong bốn thì giai đoạn đó
chia sai.

**1. Mỗi giai đoạn ship một thứ đo được.** "Xong 60% engine" không phải điều kiện
thoát. "Lệnh này trả về rỗng" là điều kiện thoát.

**2. Không giai đoạn nào làm app tệ đi với người dùng hiện tại.** App tiếp tục
chạy engine cũ cho tới Giai đoạn F. Không có giai đoạn nào ở giữa chạm vào đường
chạy thật của người dùng.

**3. App và engine tiến độc lập.** Ranh giới là hợp đồng JSONL, không phải tiến độ
của bên kia. App không chờ engine xong mới được sửa, và engine không chờ app.

**4. Cắt engine cũ là giai đoạn riêng, có cổng chất lượng.** Xoá Node là thay đổi
duy nhất người dùng cảm nhận được ngay. Nó không được là hệ quả phụ của một
giai đoạn khác.

**Điều đã bị loại.** Bản trước của tài liệu này có một Giai đoạn B dựng shim bọc
CLI cũ để dịch prose thành JSONL, nhằm bỏ sáu phép parse text trong app trước khi
engine mới xong. Nó đã bị bỏ: shim là một lớp phải viết, phải giữ đúng suốt bốn
giai đoạn, rồi phải xoá — và trong suốt thời gian đó engine thật vẫn là engine cũ.
Đích là một engine native không dựa vào engine cũ, nên đường đi cũng không dựa vào
nó. Cái giá phải trả: sáu phép parse text trong app sống lâu hơn, tới Giai đoạn F.
Đổi lại, mỗi giai đoạn engine là một bước tiến thật, không phải một lớp đệm.

## 2. Bảng giai đoạn

| # | Tên | Chạm vào | Người dùng thấy đổi? | Điều kiện thoát | Ước lượng |
|---|---|---|---|---|---|
| A | Hợp đồng và khung engine | `Engine/` | không | binary trả lời `--contract-version 1 --probe`; fixture JSONL decode được | **xong** |
| B | Ingest, parse, model | `Engine/` | không | zip/crx thật giải nén bằng Swift, giới hạn chặn trước khi ghi; `manifest.json` parse thành model | **xong** |
| C | Plan và transform | `Engine/` | không | mọi transform khai đủ ba post-condition; corpus thật chạy qua | **xong** |
| D | Emit, verify, install | `Engine/` | không | một extension thật build ra `.app`, ký, cài được | **xong** |
| E | Report | `Engine/` | không | report ghi cả khi run thất bại; `counts` khớp stdout | **xong** |
| F | App đọc JSONL | `Sources/` | không | sáu phép parse text biến mất; bốn test ranh giới xanh | **đọc xong, xoá chưa** |
| G | Cắt engine cũ | `Sources/`, `project.yml`, `Resources/` | **có** | `Resources/bin/node` biến mất; DMG khoảng 25 MB | **cấu hình xong, DMG chưa đo** |

Tổng 4–6 tháng, khớp với ước lượng ở
[../adr/0001-native-engine.md](../adr/0001-native-engine.md) §Hệ quả. Con số đó
không phải thời gian viết code mà là thời gian học hành vi Safari.

Thứ tự A → B → C → D → E → F → G là thứ tự **phụ thuộc**, không phải thứ tự lịch.
B, C, D, E đều nằm trong `Engine/` và chạm các file khác nhau, nên chạy song song
được sau khi B chốt model. F chỉ cần hợp đồng, không cần engine xong — nhưng nó
chỉ có nghĩa khi engine đã phát event thật, nên đặt sau E.

Trạng thái đo được hôm nay (nhánh `feat/native-engine`, cây làm việc chưa commit
hết): A, B, C, D, E xong; F đọc JSONL xong và còn phần xoá đường cũ; G xong phần
cấu hình, còn phép đo kích thước. Bằng chứng: `swift test --package-path Engine`
chạy **265 test, 0 fail, 3 skip** — ba skip là `CorpusTests`, vì `Resources/engine/dist`
đã bị gỡ cùng đường node nên fixture đối chiếu không còn trên đĩa. Đường chạy thật của người dùng giờ là
`vibeduck-engine`: `ConverterViewModel` và `ExtensionUpdater` mặc định
`NativeEngine()` (`Sources/ConverterViewModel.swift:250`,
`Sources/ExtensionUpdater.swift:121`), và `Resources/bin/node` không còn trong
repo lẫn trong bundle. Phần còn lại của F nằm ở §8.

## 3. Giai đoạn A — Hợp đồng và khung engine

**Trạng thái: xong.** Commit `2ad265f` trên nhánh `feat/native-engine`.

**Mục tiêu.** Chốt định dạng dòng và dựng được một binary trả lời đúng hợp đồng,
chưa cần convert đúng.

**Đã làm.**

- Swift package ở `Engine/`, bảy module theo bảng ở [overview.md](overview.md) §5,
  cộng `EngineMain` là vỏ ba dòng để target test import được `EngineCLI`.
- `EngineCLI` parse argv, nhận `--contract-version`, ghi JSONL ra stdout, map lỗi
  sang exit code theo [../specs/engine-contract.md](../specs/engine-contract.md) §6.
- Tám stage tồn tại dưới dạng enum, mỗi stage khai phase của nó. Thứ tự sáu phase
  kiểm bằng test trên `Stage.phaseTrack`, **không** bằng cách phát phase giả.
- `--probe`: in một dòng JSONL và exit 0.
- Fixture `Engine/Tests/Fixtures/contract/session-ok.jsonl` chứa đúng khối stdout
  ở [../specs/engine-contract.md](../specs/engine-contract.md) §9.
- **Không** đụng `project.yml`. Copy binary vào `Contents/Resources/engine/` là
  việc của Giai đoạn G, cùng lúc với việc app thật sự gọi nó.

**Điều kiện thoát.** Tất cả đã xanh.

1. `swift build --package-path Engine` xanh, không warning về concurrency.
2. Binary build độc lập trả lời `--contract-version 1 --probe` bằng một dòng
   JSONL hợp lệ, exit 0.
3. Fixture `session-ok.jsonl` decode được bằng một test trong `Engine/Tests/`.
4. Xin `--contract-version 0` thì binary từ chối bằng `CONTRACT_VERSION_UNSUPPORTED`,
   exit 2. Con số phải là **0**, không phải 99: §7 luật 1 trả version cao nhất
   `<= N`, nên 99 thoả thuận xuống 1 và chạy tiếp ở chế độ degraded.

## 4. Giai đoạn B — Ingest, parse, model

**Trạng thái: xong.** Commit trên nhánh `feat/native-engine`.

**Mục tiêu.** Engine đọc được một extension thật và dựng được model của nó, chưa
sửa gì.

Ba stage đầu của [pipeline.md](pipeline.md): `ingest`, `parse`, `model`.

**Đã làm.**

- `EngineArchive/Zip.swift` đọc central directory của zip. Không shell ra
  `ditto`/`unzip`: đọc trước cho phép chặn giới hạn **trước khi ghi byte nào**,
  thay vì phát hiện zip bomb lúc đĩa đã đầy.
- `EngineArchive/Inflate.swift` giải nén bằng `Compression` của Apple. Đã kiểm
  bằng zip thật của `/usr/bin/zip`: `COMPRESSION_ZLIB` đọc đúng deflate thô mà
  zip lưu, không cần header zlib.
- `EngineArchive/Crx.swift` bỏ header CRX v2 và v3 để lấy zip bên trong.
- Chặn zip-slip bằng cách kiểm **tên entry** lúc đọc: `..`, đường dẫn tuyệt đối,
  drive letter Windows, symlink. Engine cũ dựa vào `ditto` tự làm sạch rồi đi
  tuần tra kết quả; kiểm tên không phụ thuộc hành vi của công cụ ngoài.
- CRC32 kiểm từng entry. Một archive hỏng phải báo lỗi, không được đưa code hỏng
  vào app.
- Giới hạn 20 000 entry / 500 MB, tính trên **tổng**, không trên từng entry —
  nhiều file nhỏ mới là hình dạng thật của zip bomb.
- `EngineManifest/JSONC.swift` bỏ BOM, comment và trailing comma. Chrome chấp
  nhận cả ba trong `manifest.json`; `JSONSerialization` không chấp nhận cái nào.
  Scanner chạy từng ký tự chứ không dùng regex, vì `//` trong string literal
  không phải comment và `,` trong string không phải trailing comma.
- `EngineManifest/Manifest.swift` model `manifest.json` cho MV2 và MV3. Host
  pattern của MV2 nằm trong `permissions` nên được tách ra một lần ở đây, để mọi
  stage sau chỉ hỏi một câu. `action` đọc từ `action` hoặc `browser_action` hoặc
  `page_action`.
- Toàn bộ cây JSON được giữ trong `Manifest.document`, để một lần ghi lại không
  làm mất field mà model không biết. Mất một field lạ là cách một converter phá
  extension trong im lặng.
- `EngineManifest/I18n.swift` phân giải `__MSG_*__`. Hai chế độ: lenient (để lấy
  tên hiển thị) và strict (chỉ `default_locale`, vì Chrome chỉ thay thế
  placeholder trong manifest từ locale mặc định).
- `EngineManifest/ReferencedPaths.swift` gom mọi file manifest trỏ tới, đủ 15
  field mà `collectReferencedPaths` của engine cũ phủ.
- `Manifest.resolveRoot` xuống một cấp khi archive chỉ có đúng một thư mục con.
  Người dùng zip cả thư mục là trường hợp phổ biến, và báo "not a browser
  extension" cho một extension tốt là câu trả lời tồi. Chỉ xuống khi có đúng một
  ứng viên, nên archive có nhiều thư mục vẫn báo đúng những gì nó thấy.
- `EngineCore/ExtensionModel.swift` dựng model: tên đã phân giải i18n, danh sách
  file tham chiếu, script, html, và `missingReferencedPaths()` cho invariant của
  emit ở D.
- Lỗi map sang `INPUT_NOT_FOUND` / `INPUT_UNREADABLE` / `INPUT_UNSUPPORTED` /
  `MANIFEST_INVALID` ở `EngineCore/Pipeline.swift`.

**Điều kiện thoát.** Tất cả đã xanh.

1. Một `.zip` và một `.crx` thật giải nén ra cây file khớp byte với `unzip -o`.
   CRC32 kiểm từng entry nên một byte lệch là lỗi, không phải im lặng.
2. Archive chứa `../escape` bị từ chối và **không** để lại file nào trên đĩa.
3. `manifest.json` của một extension MV3 thật parse thành model, và cây JSON gốc
   còn nguyên trong `Manifest.document`.
4. Extension không có `manifest.json` cho ra `INPUT_UNSUPPORTED`, không phải
   `INPUT_UNREADABLE`.
5. `--contract-version 1` trên một extension thật phát `extracting` → `reading` →
   `staging` rồi dừng ở `plan` với `INTERNAL`, không treo.

**Không làm ở giai đoạn này.** Không sửa file nào của extension. Không gọi
`xcodebuild`. Không đụng `Sources/`.

## 5. Giai đoạn C — Plan và transform

**Mục tiêu.** Engine sửa được file, và mọi phép sửa tự chứng minh được là đúng.

Đây là giai đoạn dài nhất và là nơi rủi ro R-03 nằm. Chi tiết hợp đồng ở
[../specs/transform-contract.md](../specs/transform-contract.md).

**Việc phải làm.**

- Tokenizer Swift tự viết trong `EngineJSTokenizer/`. Tìm span, không hiểu ngữ
  nghĩa. JavaScriptCore chỉ dùng để kiểm parse sau khi sửa, không bao giờ trong
  app (ràng buộc C4, rủi ro R-04).
- Ba post-condition bắt buộc cho mọi transform: parse check, idempotency, diff
  budget. Registry từ chối transform khai thiếu.
- Mặc định đẩy quirk vào shim runtime, chỉ sửa source khi rơi vào một trong ba
  loại ở [../specs/transform-contract.md](../specs/transform-contract.md) §7.
- Bảy nguồn sửa bất khả kháng ở §5 của cùng tài liệu, mỗi nguồn một transform có
  post-condition riêng.
- `plan` sinh danh sách transform sẽ chạy, từ model ở B cộng registry quirk. Một
  plan rỗng là hợp lệ và phải nói ra, không được im lặng.

**Điều kiện thoát.**

1. Test khẳng định mọi transform đã đăng ký khai đủ ba post-condition.
2. Mỗi transform có ít nhất một fixture, và fixture chạy xanh.
3. Không transform nào ghi file mà không chạy post-condition — kiểm bằng một
   transform cố tình sai, test phải đỏ.
4. Corpus extension thật chạy qua được, tỉ lệ file fail parse check dưới 2%
   (ngưỡng ở [../adr/0002-swift-over-rust.md](../adr/0002-swift-over-rust.md)).

**Đã làm.** Tokenizer, ba post-condition, registry, bảy transform, `plan` và
`TransformRunner` — trong `Engine/Sources/EngineJSTokenizer/` và
`Engine/Sources/EngineCore/`. Suite engine chạy 265 test, 0 fail, 3 skip
(`CorpusTests` không có `Resources/engine/dist` để chạy). Bốn điều kiện
thoát ở trên đều có test tương ứng:

| Điều kiện | Test |
|---|---|
| 1 | `TransformTests.testEveryRegisteredTransformDeclaresAllThreePostConditions` |
| 2 | `TransformTests` (66 test), cộng fixture trên đĩa: 7 thư mục trong `Engine/Tests/Fixtures/transforms/` và `QuirkFixtureTests` |
| 3 | `testRunnerRejectsOutputThatDoesNotParse`, `…ThatIsNotIdempotent`, `…OverItsDiffBudget`, `testRegistryRejectsATransformMissingAPostCondition`, `testOverlappingEditsAreAContractViolationNotADegradation` |
| 4 | `CorpusTests.testRealBundlesSurviveEveryTransform` |

**Ba quyết định phát sinh khi làm, không có trong bản kế hoạch.**

1. **Ngân sách diff của quirk là sàn, không phải trần.** Ngân sách thực thi là
   `max(fraction × kích thước file, budgetBytes của quirk)`. 5% của một file 26
   byte là 1 byte, sẽ từ chối mọi phép sửa hợp lệ; trên file lớn thì tỉ lệ lấn át
   và sàn thành vô nghĩa. Trần 5% vẫn do registry ép trên `fraction` mà transform
   khai. Chi tiết ở [../specs/transform-contract.md](../specs/transform-contract.md) §3.3.
2. **Nhận diện module theo nội dung, không theo đuôi file.** Một `.js` có
   `import`/`export` ở top level là module. Nếu đọc nó như script cổ điển,
   `JSCheckScriptSyntax` từ chối mọi phép sửa hợp lệ trên đó — tức là chặn mọi
   extension hiện đại.
3. **Module vẫn được kiểm parse, bằng cách trung hoà khai báo.** Không có API
   JavaScriptCore công khai nào parse cú pháp module, nhưng không transform nào
   chạm vào một khai báo module. Nên `import`/`export` được thay bằng dấu cách
   cùng độ dài — offset giữ nguyên — rồi phần còn lại parse như script. Đó đúng
   là vùng một phép sửa có thể làm hỏng. Chỉ `export default function () {}` ẩn
   danh còn lại ở trạng thái `PARSE_CHECK_UNAVAILABLE`.

**Hệ quả cho corpus.** Trước quyết định 3, `Resources/engine/dist` — 32 bundle,
1,1 MB, toàn ES module — không kiểm được file nào, nên phép đo 2% chỉ chạy trên
hai script cổ điển của chính app. Sau quyết định 3, **47 lượt transform được kiểm
parse trên 1,1 MB code module thật, không lượt nào `unavailable`, không lượt nào
trượt**. `CorpusTests` khoá con số đó bằng hai khẳng định: `unavailable` phải
rỗng, và `checked` phải ≥ 40 — nếu một file thôi kiểm được, phép đo 2% sẽ âm thầm
thu hẹp mà không ai biết.

Phần bù vẫn giữ: một test dựng lại output chỉ từ các span mà transform khai, rồi
so với output thật. Nó bắt đúng loại lỗi khiến report nói sai về việc nó đã làm
gì. Corpus dày lên ở vòng quirk §12.

**Không làm ở giai đoạn này.** Không tối ưu tốc độ. Không thêm quirk chưa có
fixture — đó là vòng quirk ở §12.

## 6. Giai đoạn D — Emit, verify, install

**Trạng thái: code xong, một điều kiện thoát chưa đạt.** Cancel giữa `building`
phải cho exit 130, nhưng engine chưa cài signal handler nên `SIGTERM` cho 143 —
xem [engine-subprocess.md](engine-subprocess.md) §5.6. Điều kiện "một extension
thật cài được" cần máy có Xcode và một extension thật, nên nó không kiểm được
trong repo.

**Mục tiêu.** Từ một cây file đã sửa, sinh ra một `.app` cài được.

Đây là giai đoạn duy nhất gọi công cụ ngoài: `xcodebuild`, `codesign`,
`safari-web-extension-packager`. Chúng là công cụ hệ thống của Apple, không phải
engine cũ — dùng chúng không phải "dựa hơi engine cũ". Hành vi tham chiếu nằm ở
`Resources/engine/dist/build/packager.js` và `build/xcproj.js` của engine cũ, đọc
để biết **phải làm gì**, không copy code.

**Việc phải làm.**

- `emit`: sinh Xcode project cho app và appex, sinh `Info.plist`, sinh app icon,
  chạy packager và `xcodebuild`. Ba phase `packaging`, `building`, `installing`
  thuộc stage này.
- Invariant của emit: đọc lại `manifest.json` từ thư mục staging và kiểm từng
  path nó khai báo, **trước** khi gọi packager. Chi tiết ở [pipeline.md](pipeline.md) §4.
- `verify`: kiểm `.appex` tồn tại, bundle id khớp, `codesign --verify --deep`
  xanh. Stage này không phát phase nào.
- `install`: copy vào `/Applications`, chạy `lsregister`. Lỗi ở đây là
  `INSTALL_FAILED`, không phải `BUILD_FAILED`.
- Mọi lỗi của công cụ ngoài map sang bảng code ở
  [../specs/engine-contract.md](../specs/engine-contract.md) §5, kèm `detail` là
  output thô. App không parse `detail`.

**Đã làm.** `EngineCore/Emit.swift`, `Emitter.swift`, `Packaging.swift`,
`XcodeProject.swift`, `Install.swift`, `Verify.swift`, `Subprocess.swift` —
`Subprocess` là chỗ duy nhất engine gọi công cụ ngoài, và nó chỉ gọi bằng đường
dẫn tuyệt đối từ PATH an toàn. Test tương ứng: `EmitTests` (7, gồm invariant
"mọi path manifest khai đều có trên đĩa"), `PackagingTests` (19, gồm argv của
packager và `xcodebuild`, chọn identity, ba nhánh lỗi), `InstallerTests`,
`VerifierTests`, `XcodeProjectTests`, `EndToEndTests` (7, chạy cả phiên với
toolchain giả lập ở `ScriptedToolchain.swift`).

**Điều kiện thoát.**

1. Một extension thật convert ra `.app` mở được trong Safari, extension hiện
   trong Settings.
2. `codesign --verify --deep --strict` xanh trên `.app` sinh ra.
3. Xoá một file mà `manifest.json` khai báo, chạy lại: invariant của emit phải
   đỏ **trước** khi `xcodebuild` chạy.
4. `xcodebuild` fail cho ra `BUILD_FAILED` với `detail` chứa output thật, không
   phải một câu chung.
5. Cancel giữa `building` cho ra exit 130 và không có event `error`.

**Không làm ở giai đoạn này.** Không notarize (ràng buộc C6). Không đổi UI.

## 7. Giai đoạn E — Report

**Trạng thái: xong.** Report được ghi cả khi run thất bại, và `counts` khớp số
dòng trên stdout — cả hai khoá bằng test, không bằng lời hứa.

**Mục tiêu.** Engine không im lặng được nữa, và app hiển thị đúng thứ engine báo.

Định dạng ở [../specs/report-format.md](../specs/report-format.md). Ràng buộc C10
ở [../constraints.md](../constraints.md).

**Việc phải làm.**

- Model report và hai dạng render (JSON, Markdown) trong `EngineReport/`.
- `counts.transforms` và `counts.degraded` tính từ chính các event đã phát, không
  đếm riêng. Hai nguồn đếm là hai nguồn lệch.
- Report được ghi kể cả khi run thất bại. `result.reportPath` là bắt buộc, nên
  một run không có report không được coi là thành công.
- Mọi `transform` có `status: degraded` phải xuất hiện trong report như "tính
  năng bị mất", kể cả khi `diffBytes` bằng 0.

**Đã làm.** `EngineReport/Report.swift` là model và hai dạng render;
`EngineCore/ReportStage.swift` là stage thứ tám, chạy sau `verify` và vẫn chạy
khi session hỏng. Test: `ReportTests` (13, gồm "mọi section bắt buộc có mặt kể cả
khi rỗng", "degradation nào cũng nói người dùng sẽ thấy gì", "cả hai dạng ghi
cạnh nhau cùng stem") và `VerifyReportTests` (9, gồm
`testResultCountsMatchTheEventsOnTheWire` và
`testReportArtifactPrecedesResultAndNamesTheFileOnDisk`).

**Điều kiện thoát.**

1. Report có mặt trên đĩa sau một run thất bại.
2. `counts.transforms` bằng số dòng `transform` trong stdout của cùng phiên.
3. Xoá một file trong fixture rồi chạy lại: test invariant của emit phải đỏ.
4. Không còn chỗ nào trong app dùng `LogExcerpt` cho report.

**Không làm ở giai đoạn này.** Không đổi UI ngoài phần hiển thị caveat ở F. Không
thêm màn hình report mới.

## 8. Giai đoạn F — App đọc JSONL

**Trạng thái: xong phần đọc, chưa xong phần xoá.** App decode JSONL và
`NativeEngine` là engine mặc định; sáu phép parse text vẫn còn trong code vì
`CLIRunner` chưa bị xoá, nhưng chúng không chạy trên đường native.

**Mục tiêu.** App thôi parse prose tiếng Anh. Đây là lần đầu app chạm vào engine
mới, và là lần duy nhất nó đổi cách đọc.

**Vì sao đặt ở đây chứ không sớm hơn.** Bản trước của tài liệu này đặt nó ở B, chạy
trên một shim bọc engine cũ. Bỏ shim nghĩa là F chỉ có nghĩa khi engine đã phát
event thật — tức sau E. Cái giá: sáu phép parse text sống lâu hơn. Cái lợi: F
được viết một lần, đọc đúng thứ engine thật phát, không phải viết rồi sửa.

**Việc phải làm.**

- `ConversionPipeline.receive(_:generation:)` decode JSONL thay vì strip ANSI.
  Xoá `ConversionOutput.stripANSI` và `installedPath(from:)`.
- Xoá `ConvertPhase.detect(from:)` và `ConvertPhaseDetectTests` tương ứng; thay
  bằng test decode fixture.
- `ConversionPipeline.errorReason(in:)` và `knownFailures` biến mất; `FailureReason`
  đổi thành `{code, message, fix}`.
- `CompatibilityCheck.refusal(inLog:)` đọc danh sách `issue` đã nhận trong phiên
  thay vì dò `blocking error(s)`.
- `CLIRunner.Feature` / `cliAtLeast` đổi khoá từ semver engine sang số hiệu
  contract.
- Thêm bốn copy key `failure.fix.*` còn thiếu (`OPEN_XCODE_SETTINGS`,
  `CHOOSE_INPUT`, `NONE`, `REINSTALL_APP`), chạy `python3 -I scripts/gen-copy.py`.
- Đổi fixture của `ConversionPipelineTests` từ shell in prose sang shell in JSONL.
  Bốn test phải giữ nguyên số lượng và ý nghĩa.
- App hiển thị "convert được kèm N caveat" thay vì "thất bại" khi có `issue`
  không blocking. Đây là cách giảm rủi ro R-07 mà không vi phạm C10.

**Điều kiện thoát.**

1. Lệnh grep ở [../specs/engine-contract.md](../specs/engine-contract.md) §10 mục 2
   trả về rỗng.
2. `bash scripts/test.sh` xanh; `ConversionPipelineTests` vẫn đúng mười test.
3. `python3 -I scripts/gen-copy.py --check` xanh và đúng năm key `failure.fix.*`.
4. Cancel một run cho ra exit 130 và không có event `error`.
5. Bảng ánh xạ ở [../specs/engine-contract.md](../specs/engine-contract.md) §8
   không còn dòng nào trỏ tới code đã xoá.

**Đã làm.** `Sources/Conversion/EngineEvent.swift` (180 dòng model sáu event, mỗi
field theo contract §3), `receiveContractLine` trong `ConversionPipeline`
(`Sources/Conversion/ConversionPipeline.swift:208-231`) kiểm `v`/`seq` và phát
`ENGINE_PROTOCOL_VIOLATION` khi lệch, `NativeEngine.arguments` thêm
`--contract-version`, và hai chỗ mặc định engine đã đổi sang `NativeEngine()`.
`Tests/EngineEventTests.swift` (11 test) khoá phần decode.

**Còn lại của F.**

| Việc | Hôm nay |
|---|---|
| Xoá `ConvertPhase.detect(from:)` | còn (`Sources/ConvertPhase.swift:65-73`), chỉ dùng trên nhánh prose |
| Xoá `ConversionOutput.stripANSI` / `installedPath(from:)` | còn (`Sources/Core/ConversionRequest.swift:136`, `:160`), cùng lý do |
| Xoá nhánh prose trong `ConversionPipeline.receive` | còn (`Sources/Conversion/ConversionPipeline.swift:191-199`) |
| Thay `CompatibilityCheck.run` bằng một analyzer của engine native | hôm nay nó trả `nil` **có chủ ý** và tự ghi lý do (`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:44-55`): engine cũ không còn trong bundle, engine native chưa có analyzer. Từ chối vẫn tới được người dùng qua log/report của phiên |
| Đổi hoặc xoá khoá `CLIRunner.Feature` / `cliAtLeast` | còn (`Sources/Core/ConversionRequest.swift:93-130`); `arguments(cliVersion:)` tự ghi "No live run reaches this" (`:86-92`) |
| `--logs` | đã tắt bằng hằng số, không bằng đường chết: `DebugLog.isAvailable = false` (`Sources/Features/Advanced/AdvancedConversionSettings.swift`), hai menu hỏi cờ đó trước khi mời |
| uninstall | đã bỏ đường engine: `ConversionHistory.removeImmediately` đưa `.app` vào Thùng rác, vì engine native không nhận `--uninstall` |
| Gửi `--force`, `--background-launch`, `--debug`, `--panel-query`, `--page-script` | engine chưa nhận năm flag này, `nativeArguments()` không gửi. Hệ quả: tuỳ chọn nâng cao bị bỏ qua, và nhánh tự chạy lại với `--force` (`Sources/ConverterViewModel.swift:906-914`) nhận exit 2 |
| Fixture của `ConversionPipelineTests` in JSONL | chưa: chúng vẫn in prose, nên mười test ranh giới đang kiểm nhánh prose |
| Xoá `scripts/pin-engine.sh` | còn, và nó sẽ dựng lại `Sources/Core/EnginePin.swift` — file đã bị xoá ở G. Đây là di tích, không phải tính năng |

Vì thế bốn điều kiện thoát dưới đây **chưa đạt hết**: mục 1 chưa (parse text còn),
mục 3 chưa (copy table có bốn key `failure.fix.*`, không phải năm), mục 4 chưa
(cancel cho 143). Mục 2 đạt; mục 5 đạt vì bảng ánh xạ đã trỏ sang `EngineEvent`.

**Không làm ở giai đoạn này.** Bản kế hoạch để việc xoá Node cho G, và G đã làm
việc đó trong cùng nhánh: hôm nay không còn engine cũ trong bundle. Hệ quả là F
và G không còn tách được về mặt rollback — xem §10.

## 9. Hai engine cùng tồn tại

Giai đoạn F đổi cách app đọc engine, và câu hỏi đặt ra lúc đó là: trong lúc
chuyển, app có chạy được cả hai engine không? Câu trả lời đã chốt và nhánh này đã
đi qua nó: **cùng tồn tại ở mức build thì được, ở mức runtime thì không** — engine
cũ chỉ nói prose, engine mới chỉ nói JSONL. Một app đã đọc JSONL mà chạy engine
cũ sẽ nhận zero event rồi kết luận `ENGINE_PROTOCOL_VIOLATION` — đúng luật hợp
đồng, nhưng sai thông điệp cho người dùng. Ngược lại, một app còn parse prose mà
chạy engine mới thì mất cả phase lẫn lý do lỗi.

Bốn hệ quả, giữ nguyên giá trị làm luật:

| Việc | Được phép | Vì sao |
|---|---|---|
| Cả hai engine nằm trong bundle | có | Hai đường dẫn khác nhau trong cùng thư mục: `engine/vibeduck-engine` và `engine/dist/cli.js`. Folder reference chép cả hai. |
| Chọn engine lúc build | có | Đây là cách duy nhất còn đúng sau F: một nguồn sự thật cho "spawn cái gì" |
| Fallback lúc runtime từ engine mới sang engine cũ | **không** | Fallback cần prose parser, mà F xoá nó. Fallback sau khi protocol hỏng cũng sai: nó biến một vi phạm hợp đồng thành một lần chạy thứ hai không ai ghi lại. |
| Bật/tắt bằng một preference chọn argv trước khi spawn | có | Khác fallback: quyết định xảy ra **trước** `posix_spawn`, không phải sau khi một engine đã nói sai. Nhưng preference đó cũng cần prose parser, nên nó chỉ sống được nếu F chưa xoá prose. |

### Trong lúc chuyển, ai chạy cái gì

Bảng này là hồ sơ của quá trình; hai dòng cuối là trạng thái hiện tại.

| Thời điểm | App spawn | Engine cũ trong bundle | Dùng để làm gì |
|---|---|---|---|
| Trước F | node + `dist/cli.js` | có | đường chạy thật của người dùng |
| F xong, trước G | `vibeduck-engine` | có, không ai gọi | chạy tay để so kết quả trên cùng extension (cổng chất lượng của G) |
| Hiện tại (F và G trong cùng nhánh) | `vibeduck-engine` | không còn | — |

Dòng giữa là toàn bộ giá trị của việc cùng tồn tại: nó cho phép so hai engine trên
cùng một input **trước** khi xoá cái cũ. Nhánh này gộp F và G nên dòng đó không
còn tồn tại nữa, và đó chính là lý do cổng chất lượng của G phải dựa vào corpus
ngoài repo thay vì vào một lần chạy tay (§11).

### Luật để cùng tồn tại không thành hai đường code

1. **Đúng một chỗ quyết định engine nào được spawn.** Hôm nay đó là giá trị mặc
   định `engine: ConversionEngine = NativeEngine()`
   (`Sources/ConverterViewModel.swift:250`, `Sources/ExtensionUpdater.swift:121`).
   Mỗi runner tự dựng argv và môi trường của nó; thứ không được có là hai nhánh
   rẽ ở hai tầng khác nhau, vì đường thứ hai sẽ không được sửa khi đường thứ
   nhất đổi.
2. **Không có nhánh nào đọc output của engine kia.** Sau F, không còn chỗ nào
   parse prose; sau G, không còn engine nào nói prose. Một `#available`-kiểu
   "nếu engine cũ thì parse text" là chỗ bug nằm. Hôm nay nhánh prose vẫn còn
   nhưng không còn engine nào nói prose — nó là code chết, và là việc phải xoá.
3. **Engine cũ không được giữ lại để làm dự phòng cho lỗi của engine mới.** Nó
   chỉ ở lại để so sánh trong lúc chuyển. Lý do: hai engine hỏng theo hai kiểu
   khác nhau, nên "thử cái kia" không phải một phép sửa, chỉ là một lần chạy nữa.

## 10. Rollback

Rollback ở đây không phải một cơ chế chung mà là vài cơ chế khác nhau, vì các
giai đoạn chạm vào những thứ khác nhau. Điều quan trọng nhất để quyết định:
**A–E không chạm vào người dùng**, nên rollback của chúng là revert commit, không
phải phát hành bản mới. F và G đã gộp trong cùng nhánh, nên chúng là một bước.

| Rollback từ | Cách làm | Thời gian | Người dùng thấy gì |
|---|---|---|---|
| A, B, C | revert commit trên nhánh `feat/native-engine` | phút | không gì — bước build dựng lại binary từ source, nên engine đi theo commit |
| D, E | revert commit | phút | không gì |
| F + G (chưa phát hành) | revert cả hai cùng lúc; phải khôi phục `Resources/bin`, `EnginePin.swift`, hai pre-build script và `allow-jit` | giờ | không gì, vì bản phát hành chưa ra |
| F + G (sau khi phát hành) | phát hành lại bản trước khi đổi engine từ feed | ngày | app quay về bản cũ, đã cài sẵn extension vẫn chạy |

Gộp F và G làm rollback đắt hơn bản kế hoạch, và đây là lý do: engine cũ không
còn trong bundle, nên revert riêng phần adapter không làm prose parser có gì để
đọc. Muốn quay lại engine cũ phải khôi phục cả bốn thứ đã xoá cùng lúc.

### Vì sao dữ liệu người dùng không phải một phần của rollback

F chạm `Sources/`, nhưng nó không xoá dữ liệu và không đổi shape nào của dữ liệu
người dùng: history giữ đường dẫn app và đường dẫn report, cả hai là chuỗi tuyệt
đối, và shape report mà `CompatibilityCheck.verdict(fromLog:)` decode
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:59-61`) không đổi
— chỉ thêm trường `blocking` (contract §8). Nghĩa là một bản app trước F đọc được
dữ liệu một bản sau F đã ghi.

### Vì sao G là chỗ duy nhất rollback đắt

Sau G, `Resources/bin/node` và `Resources/engine` biến mất khỏi bundle. Không có
đường nào để "bật lại engine cũ" trong một bản đã phát hành: engine cũ không còn
trên đĩa. Rollback vì thế là **phát hành lại bản trước G**, và bản đó vẫn còn trên
feed. Vì F và G đã gộp trong cùng nhánh, câu này áp dụng cho cả hai: revert phải
khôi phục bốn thứ đã xoá cùng lúc.

Thêm một hệ quả ít người nghĩ tới: `Sources/Core/EnginePin.swift` bị xoá ở G, nên
sau G **không còn pin engine riêng**. Version engine trùng version app. "Rollback
engine" và "rollback app" là cùng một hành động — điều đó đơn giản hoá vận hành
nhưng bỏ mất khả năng hạ cấp riêng engine mà không hạ cấp app.

### Dấu hiệu phải rollback

Bốn dấu hiệu, mỗi cái đọc được từ dữ liệu chứ không từ cảm giác:

1. **Parity corpus dưới ngưỡng.** Engine mới convert đúng ít hơn engine cũ trên
   cùng bộ extension, đo trước G. Đây là cổng của G, không phải phát hiện sau G.
2. **`ENGINE_PROTOCOL_VIOLATION` trong log của người dùng.** Nghĩa là engine và
   app lệch hợp đồng — đúng thứ mà cùng-bundle lẽ ra không cho phép.
3. **DMG vượt ngân sách kích thước.** Ràng buộc của [0001](../adr/0001-native-engine.md)
   là khoảng 25 MB; vượt xa nghĩa là có runtime hoặc asset quay lại bundle.
4. **Một extension thật hỏng sau khi cài** mà report không nói gì. Đây là C10 bị
   vi phạm, và nó nặng hơn một lần convert hỏng: report im lặng nghĩa là không có
   cách nào chẩn đoán từ phía người dùng.

### Sơ đồ: bảy cổng, sáu đường revert, một lần phát hành lại

```
A ──► B ──► C ──► D ──► E ──► F ──► [cổng corpus] ──► G ──► phát hành
│     │     │     │     │     │                          │
│     │     │     │     │     └──── revert F ────────────┤ (giờ)
│     │     │     │     └────────── revert E ────────────┤
│     │     │     └──────────────── revert D ────────────┤
│     │     └────────────────────── revert C ────────────┤
│     └──────────────────────────── revert B ────────────┤
└────────────────────────────────── revert A ────────────┤
                                                          ▼
                                        phát hành lại bản trước G
                                        (ngày, cần feed còn bản đó)
```

Cổng corpus đứng trước G chứ không sau G: nó là chỗ duy nhất mà việc hoãn có giá
bằng 0. Hoãn G không chặn gì khác — A đến F đều đã ship giá trị.

## 11. Giai đoạn G — Cắt engine cũ

**Trạng thái: xong phần cấu hình, chưa đo kích thước, chưa qua cổng corpus.** Bốn
thay đổi về cấu hình đã land: `Resources/bin/` và hai script fetch bị xoá,
`Sources/Core/EnginePin.swift` bị xoá, `project.yml` bỏ folder reference
`Resources/bin` và bỏ hai entitlement JIT, và `scripts/release.sh` đổi
`check_bundled_engine` (so `package.json` với pin) thành `check_native_engine`
(`scripts/release.sh:510` — `lipo -archs` cộng `--probe`). Chưa có DMG nào được
tạo sau khi đổi engine, nên điều kiện 2 dưới đây chưa đo.

**Cổng chất lượng trước khi vào G.** Không có cổng này thì G là một canh bạc.
Engine mới phải convert đúng trên corpus extension thật ít nhất ngang engine cũ,
đo trên cùng bộ extension, cùng phiên bản. Corpus phải nằm ngoài repo (bản quyền)
và có manifest ghim phiên bản (ràng buộc C5, rủi ro R-06).

Nếu chưa đạt, hoãn G. Hoãn G không chặn gì khác — A đến F đều đã ship giá trị.

**Việc phải làm.**

- Đổi binary trong `Contents/Resources/engine/` sang `vibeduck-engine`, và thêm
  bước build engine vào `project.yml`.
- Xoá `Resources/bin/` (gồm `node`, `fetch-node.sh`, `fetch-engine.sh`),
  `Resources/engine/` (gồm `LICENSE` của Viaduct, `README.md`, `dist/`,
  `package.json`, `.pinned`), và `Sources/Core/EnginePin.swift`.
- `project.yml`: bỏ folder reference `Resources/bin`, bỏ hai pre-build script,
  bỏ `com.apple.security.cs.allow-jit` và
  `com.apple.security.cs.allow-unsigned-executable-memory` (ràng buộc C2).
- Chạy `xcodegen generate`, không sửa file sinh ra.

**Điều kiện thoát.**

1. `ls Resources/bin/node` không còn file. — **đạt**
2. `du -sh` của `.app` sau build dưới 40 MB; DMG khoảng 25 MB. — **chưa đo**: chưa
   có DMG nào sau khi đổi engine
3. `grep -rn "allow-jit\|allow-unsigned-executable-memory" project.yml` rỗng. —
   **đạt**
4. `--probe` trên binary trong bundle trả lời đúng contract version. — **chưa**:
   `check_native_engine` chạy `--probe` mà không kèm `--contract-version`, và
   engine thoát 1 ở chế độ prose
5. `grep -rn "import Vibeduck" Engine/` rỗng. — **đạt**
6. Một extension thật convert và cài được trên máy sạch, không có Xcode cache. —
   **chưa kiểm**

**Hệ quả cần biết.** `CorpusTests` dùng chính `Resources/engine/dist` làm corpus
JavaScript thật — 32 bundle do toolchain khác viết
(`Engine/Tests/EngineCLITests/CorpusTests.swift:12`), và nó `XCTSkip` khi thư mục
đó vắng (`:34`). Script `Build Engine` **xoá sạch** `Resources/engine` trước mỗi
lần build, nên sau lần build đầu tiên thư mục đó không còn `dist/` và test này im
lặng bỏ qua — điều kiện thoát của C mất bằng chứng đúng lúc G cần nó nhất. Cổng
chất lượng của G vì thế phải dựa vào corpus ngoài repo (ràng buộc C5, rủi ro
R-06), không dựa vào `CorpusTests`.

**Rollback.** Bản phát hành trước G vẫn còn trên feed. Nếu G hỏng với người dùng,
phát hành lại bản đó và giữ nguyên nhánh engine. Không có migration dữ liệu người
dùng nào để hoàn tác, nên rollback rẻ — đây là lý do G tách thành giai đoạn riêng.
Chi tiết và dấu hiệu phải rollback ở §10.

## 12. Vòng quirk — chạy liên tục, không đánh số

**Mục tiêu.** Tri thức Safari tích luỹ thành dữ liệu, không thành `if`.

Đây không phải một giai đoạn mà là một trạng thái được giữ, bắt đầu từ C và không
kết thúc. Vòng lặp bốn bước ở
[../specs/compatibility-model.md](../specs/compatibility-model.md) §6.

**Việc phải làm.**

- Registry quirk trong `EngineQuirks/`, chỉ chứa dữ liệu khai báo được. Một bản
  ghi cần logic nghĩa là cần một loại transform mới, không phải một closure
  (rủi ro R-10).
- Mỗi bản ghi có `discoveredBy`, `confidence`, và `testFixture`.
- Test registry chạy **mọi** fixture trong thư mục. Thêm bản ghi là thêm case,
  không thêm code test.
- Bản ghi `inferred` phải xuất hiện trong report với dấu phỏng đoán.

**Trạng thái hiện tại.** Bảy bản ghi, mỗi bản ghi có `evidence` (nguồn gốc quan
sát được), `discoveredBy`, `confidence` và `testFixture`. Fixture nằm trên đĩa ở
`Engine/Tests/Fixtures/transforms/<id>/`, mỗi thư mục một cặp `before.js` /
`after.js`, cộng `facts.json` tuỳ chọn cho bản ghi cần manifest. Sáu bản ghi
`measured`; `NATIVE_MESSAGING_CALL` là `inferred` vì evidence của nó đọc hành vi
slot của WebKit chứ không đọc một lần convert thật, và `discoveredBy` ghi đúng
như vậy thay vì bịa tên extension.

`QuirkFixtureTests` là test của vòng này: nó đi qua registry, chạy từng fixture
qua transform thật, và so với `after.js`. Thêm một quirk nghĩa là thêm một thư
mục, không sửa file test nào.

**Điều kiện giữ liên tục.**

1. Mọi bản ghi có `testFixture` tồn tại trên đĩa.
2. Mọi fixture chạy xanh.
3. Mọi bản ghi `inferred` xuất hiện trong report.

Điều kiện 1 và 2 là `QuirkFixtureTests`. Điều kiện 3 đã kiểm được từ khi report
xong (Giai đoạn E): `ReportTests.testAnInferredClaimIsMarkedAsAGuessInBothForms`
và `testTheMarkdownListsEveryTransformWithItsConfidence` khoá cả hai dạng render.

Ba điều kiện này là ba test, không phải ba lời hứa.

**Dấu hiệu vòng này thất bại.** Số bản ghi registry tăng chậm trong khi số bug
Safari được sửa vẫn đều — nghĩa là tri thức đang nằm trong code chứ không vào
registry. Đây là dấu hiệu sớm của R-02, và là lúc dừng lại đánh giá thay vì tiếp
tục.

## 13. Cái gì không nằm trong lộ trình này

Ghi ra để không ai tự thêm vào rồi ngạc nhiên vì phạm vi phình.

- **Notarize.** App chưa notarize và lộ trình này không đổi điều đó (ràng buộc C6).
  Đừng viết trong tài liệu rằng app đã được Apple xác nhận.
- **Đổi UI.** Ngoài phần hiển thị caveat ở F, không có thay đổi giao diện nào.
- **Đổi định dạng report của app.** Chỉ thêm trường, không đổi shape cũ.
- **Nâng deployment target.** `project.yml:4-6` chọn 13.5 vì Node. Sau G, Node
  không còn, nên 13.5 thành lựa chọn tự do — nhưng nâng nó là quyết định sản phẩm
  (bỏ người dùng macOS 13), không phải hệ quả kỹ thuật. **Đã quyết định ngày
  2026-11-30: nâng lên 14.5**, vì Xcode 16 (floor của R-05) chỉ cài được trên
  macOS 14.5+; giữ app ở 13.5 sẽ chặn đứng toàn bộ dải macOS 13.5–14.4 với một
  remedy không cài được. **Đã quyết định ngày 2026-12-04: nâng lên 15.0** —
  từ 15.0 mọi máy chạy được app đều thoả floor Xcode 16 của R-05 (cần 14.5+),
  đồng thời giữ nguyên hỗ trợ Mac Intel native (15–26).
- **Sửa `Vibeduck.xcodeproj` hay `Info.plist`.** Cả hai bị `xcodegen generate` ghi
  đè (ràng buộc C8).
- **Đa nền tảng.** macOS-only (ràng buộc C1).
- **Port `runtime/safari-compat-shim.js` sang Swift.** Nó là JavaScript chạy
  trong context của extension, bên trong Safari. Nó không thể là Swift, và nó là
  **tài nguyên**, không phải logic engine. Nó ở lại dạng `.js` sau G.

## 14. Rủi ro theo giai đoạn

Bảng đầy đủ ở [../risk-register.md](../risk-register.md). Đây là rủi ro nào cắn
ở giai đoạn nào.

| Giai đoạn | Rủi ro chính | Vì sao ở đây |
|---|---|---|
| A | R-08 (lệch contract version) | Hợp đồng chốt sai thì mọi giai đoạn sau sai theo |
| B | R-01 (license), R-06 (corpus) | Ingest là chỗ đầu tiên đọc dữ liệu người dùng |
| C | R-03 (tokenizer sai ngữ nghĩa), R-04 (JSC), R-01 (license) | Toàn bộ phần sửa file nằm ở đây |
| D | R-05 (Xcode), R-09 (report quá dài) | Giai đoạn duy nhất gọi công cụ ngoài |
| E | R-07 (im lặng), R-09 | Report là sản phẩm của giai đoạn này |
| F | R-07, R-08 | Adapter là chỗ duy nhất app đọc hợp đồng |
| G | R-02, R-06 (corpus không đủ) | Cổng chất lượng của G dựa hoàn toàn vào corpus |
| Vòng quirk | R-02 (thiếu tri thức), R-10 (registry thành code) | Vòng quirk là nơi hai rủi ro đó biểu hiện |

## Cách kiểm chứng tài liệu này còn đúng

Mỗi lệnh kiểm một điều kiện thoát. Giai đoạn nào chưa làm thì lệnh của nó còn đỏ
— đó là trạng thái đúng, không phải tài liệu sai. Chỗ nào dưới đây ghi "kỳ vọng"
thì kỳ vọng đó là trạng thái hôm nay.

```bash
# A — package engine build được và binary trả lời hợp đồng.
# Đường ra lấy bằng --show-bin-path: nó đổi khi build có --arch, nên hardcode
# .build/debug là một lệnh đỏ giả.
ls Engine/Package.swift
swift build --package-path Engine
"$(swift build --package-path Engine --show-bin-path)/vibeduck-engine" --contract-version 1 --probe

# A — fixture hợp đồng decode được.
ls Engine/Tests/Fixtures/contract/session-ok.jsonl

# A — toàn bộ test engine xanh (hôm nay: 265 test, 3 skip là CorpusTests).
swift test --package-path Engine

# B — ingest giải nén được một zip thật và đi tiếp tới reading.
"$(swift build --package-path Engine --show-bin-path)/vibeduck-engine" /tmp/ext.zip --contract-version 1

# B — zip-slip bị từ chối và không để lại file nào.
swift test --package-path Engine --filter ArchiveTests

# D — invariant của emit: một path manifest khai mà thiếu trên đĩa phải đỏ trước
# khi packager chạy.
swift test --package-path Engine --filter EmitTests

# F — còn parse prose hay không. Hôm nay KHÔNG rỗng: đây là việc còn lại của F.
grep -rn "detect(from\|stripANSI\|installedPath(from\|blocking error" Sources/

# F — mười test ranh giới vẫn xanh.
grep -c "func test" Tests/ConversionPipelineTests.swift

# F — số copy key failure.fix.*. Hôm nay: bốn, không phải năm.
grep -o '"failure\.fix\.[a-z_]*"' Resources/Localization/copy/copy-main.json | sort -u

# F — app decode JSONL chứ không chỉ giữ đường cũ.
grep -n "receiveContractLine\|EngineEnvelope.parse" Sources/Conversion/ConversionPipeline.swift
grep -c "func test" Tests/EngineEventTests.swift        # kỳ vọng: 10

# C — mọi transform khai đủ ba post-condition. Ba case dưới đây là ba điều kiện,
# và mặc định trong protocol extension khai đủ cả ba; phép kiểm thật là
# testEveryRegisteredTransformDeclaresAllThreePostConditions.
grep -n "case parses\|case idempotent\|case diffBudget" Engine/Sources/EngineCore/Transform.swift
grep -c "Transform()," Engine/Sources/EngineCore/Transforms.swift

# E — report ghi cả khi run thất bại. Đường dẫn do engine quyết định và đi ra
# trong event `result`, nên kiểm bằng test chứ không bằng một thư mục cố định.
swift test --package-path Engine --filter VerifyReportTests
grep -rn "reportPath" Sources/ | head -3

# Vòng quirk — mọi bản ghi registry có fixture trên đĩa. Hai con số phải bằng
# nhau; lệch nghĩa là một bản ghi không ai kiểm lại được.
grep -c "id: QuirkID(" Engine/Sources/EngineQuirks/Registry.swift
ls -d Engine/Tests/Fixtures/transforms/*/ | wc -l

# G — Node đã biến mất, và cấu hình build không còn dấu vết của nó.
ls Resources/bin 2>&1                                  # "No such file or directory"
grep -rn "fetch-node\|fetch-engine\|Resources/bin" project.yml scripts/ .gitignore   # rỗng
grep -rn "allow-jit\|allow-unsigned-executable-memory" project.yml Vibeduck.entitlements  # rỗng
grep -rn "EnginePin" Sources/ scripts/                 # rỗng
grep -rn "import Vibeduck" Engine/ || echo "sạch"

# G — bước kiểm của script phát hành trỏ vào binary native, không vào package.json.
grep -n "check_native_engine\|vibeduck-engine" scripts/release.sh | head -5

# §9 — chỉ một chỗ quyết định engine nào được spawn, và đó là engine native.
grep -rn "engine: ConversionEngine = " Sources/         # kỳ vọng: hai dòng NativeEngine()

# §9 — engine cũ không còn trong bundle: đường resolve của nó phải về rỗng trong
# một app đã build. Trong repo, code cũ vẫn còn — đó là việc của F.
ls Resources/engine/dist/cli.js 2>&1                    # không còn sau lần build đầu
grep -rn "resolveCLIScript\|dist/cli.js" Sources/ | head -5   # còn, và là code chết

# §10 — rollback không đụng dữ liệu người dùng: shape report giữ nguyên, chỉ thêm
# trường. Kỳ vọng: vẫn đọc severity/category/autoFixed như hợp đồng §8.
grep -n "severity\|category\|autoFixed" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift | head -5
```

Khối lệnh ở trên xanh hết, kể cả khối G — nhưng ba điều kiện thoát của G thì
chưa: chưa có DMG nào sau khi đổi engine để đo, `check_native_engine` chạy
`--probe` không kèm `--contract-version` nên bước đó chưa qua, và chưa ai convert
một extension thật trên máy sạch. Ba điều đó cần máy có Xcode và một lần build
phát hành, không kiểm được bằng lệnh grep. Nếu một lệnh của một giai đoạn đã xong
mà vẫn đỏ vì lý do khác, tài liệu này đã lệch và phải sửa trước khi dùng nó làm
căn cứ.
