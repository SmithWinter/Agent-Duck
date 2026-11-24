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
| D | Emit, verify, install | `Engine/` | không | một extension thật build ra `.app`, ký, cài được | 4–6 tuần |
| E | Report | `Engine/` | không | report ghi cả khi run thất bại; `counts` khớp stdout | 2–3 tuần |
| F | App đọc JSONL | `Sources/` | không | sáu phép parse text biến mất; bốn test ranh giới xanh | 1–2 tuần |
| G | Cắt engine cũ | `Sources/`, `project.yml`, `Resources/` | **có** | `Resources/bin/node` biến mất; DMG khoảng 25 MB | 1 tuần |

Tổng 4–6 tháng, khớp với ước lượng ở
[../adr/0001-native-engine.md](../adr/0001-native-engine.md) §Hệ quả. Con số đó
không phải thời gian viết code mà là thời gian học hành vi Safari.

Thứ tự A → B → C → D → E → F → G là thứ tự **phụ thuộc**, không phải thứ tự lịch.
B, C, D, E đều nằm trong `Engine/` và chạm các file khác nhau, nên chạy song song
được sau khi B chốt model. F chỉ cần hợp đồng, không cần engine xong — nhưng nó
chỉ có nghĩa khi engine đã phát event thật, nên đặt sau E.

Trạng thái đo được hôm nay (nhánh `feat/native-engine`): A, B, C xong; D, E, F, G
chưa bắt đầu. Bằng chứng: `swift test --package-path Engine` chạy 174 test, 0
fail. Đường chạy thật của người dùng vẫn là engine cũ — pipeline native dừng ở
stage `emit` với `INTERNAL` / `stage emit is not implemented`, đúng như tài liệu
này mô tả cho giai đoạn D.

## 3. Giai đoạn A — Hợp đồng và khung engine

**Trạng thái: xong.** Commit `4289892` trên nhánh `feat/native-engine`.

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
`Engine/Sources/EngineCore/`. 174 test xanh. Bốn điều kiện thoát ở trên đều có
test tương ứng:

| Điều kiện | Test |
|---|---|
| 1 | `TransformTests.testEveryRegisteredTransformDeclaresAllThreePostConditions` |
| 2 | 34 test fixture trong `TransformTests`, cộng `QuirkFixtureTests` cho fixture trên đĩa |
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

**Điều kiện thoát.**

1. Report có mặt trên đĩa sau một run thất bại.
2. `counts.transforms` bằng số dòng `transform` trong stdout của cùng phiên.
3. Xoá một file trong fixture rồi chạy lại: test invariant của emit phải đỏ.
4. Không còn chỗ nào trong app dùng `LogExcerpt` cho report.

**Không làm ở giai đoạn này.** Không đổi UI ngoài phần hiển thị caveat ở F. Không
thêm màn hình report mới.

## 8. Giai đoạn F — App đọc JSONL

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
2. `bash scripts/test.sh` xanh; `ConversionPipelineTests` vẫn đúng bốn test.
3. `python3 -I scripts/gen-copy.py --check` xanh và đúng năm key `failure.fix.*`.
4. Cancel một run cho ra exit 130 và không có event `error`.
5. Bảng ánh xạ ở [../specs/engine-contract.md](../specs/engine-contract.md) §8
   không còn dòng nào trỏ tới code đã xoá.

**Không làm ở giai đoạn này.** Không xoá Node. Không xoá `Resources/engine`. Cả
hai engine vẫn nằm trong bundle, nhưng chỉ engine mới được gọi — cùng tồn tại ở
mức build, không phải mức runtime (§9). Rollback của giai đoạn này ở §10.

## 9. Hai engine cùng tồn tại

Giai đoạn F đổi cách app đọc engine. Câu hỏi đặt ra ngay: trong lúc chuyển, app
có chạy được cả hai engine không?

**Cùng tồn tại ở mức build thì được; cùng tồn tại ở mức runtime thì không.**
Đây là câu trả lời của tài liệu này, và lý do là một bất đối xứng về dữ liệu:
engine cũ chỉ nói prose, engine mới chỉ nói JSONL. Một app đã đọc JSONL mà chạy
engine cũ sẽ nhận zero event rồi kết luận `ENGINE_PROTOCOL_VIOLATION` — đúng luật
hợp đồng, nhưng sai thông điệp cho người dùng. Ngược lại, một app còn parse prose
mà chạy engine mới thì mất cả phase lẫn lý do lỗi.

Ba hệ quả thực tế:

| Việc | Được phép | Vì sao |
|---|---|---|
| Cả hai engine nằm trong bundle | có | Hai đường dẫn khác nhau trong cùng thư mục: `engine/vibeduck-engine` và `engine/dist/cli.js`. Folder reference chép cả hai. |
| Chọn engine lúc build | có | Đây là cách duy nhất còn đúng sau F: một nguồn sự thật cho "spawn cái gì" |
| Fallback lúc runtime từ engine mới sang engine cũ | **không** | Fallback cần prose parser, mà F xoá nó. Fallback sau khi protocol hỏng cũng sai: nó biến một vi phạm hợp đồng thành một lần chạy thứ hai không ai ghi lại. |
| Bật/tắt bằng một preference chọn argv trước khi spawn | có | Khác fallback: quyết định xảy ra **trước** `posix_spawn`, không phải sau khi một engine đã nói sai. Nhưng preference đó cũng cần prose parser, nên nó chỉ sống được nếu F chưa xoá prose. |

### Trong lúc chuyển, ai chạy cái gì

| Thời điểm | App spawn | Engine cũ trong bundle | Dùng để làm gì |
|---|---|---|---|
| Trước F | node + `dist/cli.js` | có | đường chạy thật của người dùng |
| F xong, trước G | `vibeduck-engine` | có, không ai gọi | chạy tay để so kết quả trên cùng extension (cổng chất lượng của G) |
| Sau G | `vibeduck-engine` | không còn | — |

Dòng giữa là toàn bộ giá trị của việc cùng tồn tại: nó cho phép so hai engine
trên cùng một input **trước** khi xoá cái cũ. Không có dòng này thì cổng chất
lượng của G chỉ còn là một lời hứa.

### Luật để cùng tồn tại không thành hai đường code

1. **Đúng một chỗ quyết định engine nào được spawn.** Hôm nay đó là giá trị mặc
   định `engine: ConversionEngine = CLIRunner.shared`
   (`Sources/ConverterViewModel.swift:213`, `Sources/ExtensionUpdater.swift:80`).
   Mỗi runner tự dựng argv và môi trường của nó; thứ không được có là hai nhánh
   rẽ ở hai tầng khác nhau, vì đường thứ hai sẽ không được sửa khi đường thứ
   nhất đổi.
2. **Không có nhánh nào đọc output của engine kia.** Sau F, không còn chỗ nào
   parse prose; sau G, không còn engine nào nói prose. Một `#available`-kiểu
   "nếu engine cũ thì parse text" là chỗ bug nằm.
3. **Engine cũ không được giữ lại để làm dự phòng cho lỗi của engine mới.** Nó
   chỉ ở lại để so sánh trong lúc chuyển. Lý do: hai engine hỏng theo hai kiểu
   khác nhau, nên "thử cái kia" không phải một phép sửa, chỉ là một lần chạy nữa.

## 10. Rollback

Rollback ở đây không phải một cơ chế chung mà là bốn cơ chế khác nhau, vì bốn
giai đoạn chạm vào bốn thứ khác nhau. Điều quan trọng nhất để quyết định: **không
giai đoạn nào trong A–F chạm vào người dùng**, nên rollback của chúng là revert
commit, không phải phát hành bản mới. Chỉ G có giá thật.

| Rollback từ | Cách làm | Thời gian | Người dùng thấy gì |
|---|---|---|---|
| A, B, C | revert commit trên nhánh `feat/native-engine` | phút | không gì — bước build dựng lại binary từ source, nên engine đi theo commit |
| D, E | revert commit; app vẫn chạy engine cũ | phút | không gì |
| F | revert commit adapter; prose parser sống lại vì engine cũ vẫn trong bundle | giờ | không gì, nếu bản phát hành chưa ra |
| G (sau khi phát hành) | phát hành lại bản trước G từ feed (cơ chế ở §11) | ngày | app quay về bản cũ, đã cài sẵn extension vẫn chạy |

### Vì sao F rollback được rẻ

F là giai đoạn duy nhất sau này chạm `Sources/`, nhưng nó không xoá dữ liệu và
không đổi shape nào của dữ liệu người dùng: history giữ đường dẫn app và đường
dẫn report, cả hai là chuỗi tuyệt đối, và shape report mà
`CompatibilityCheck.verdict(fromReport:)` decode
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:72-87`) không đổi
— chỉ thêm trường `blocking` (contract §8). Nghĩa là một bản app trước F đọc được
dữ liệu một bản sau F đã ghi.

### Vì sao G là chỗ duy nhất rollback đắt

Sau G, `Resources/bin/node` và `Resources/engine` biến mất khỏi bundle. Không có
đường nào để "bật lại engine cũ" trong một bản đã phát hành: engine cũ không còn
trên đĩa. Rollback vì thế là **phát hành lại bản trước G**, và bản đó vẫn còn trên
feed.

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

1. `ls Resources/bin/node` không còn file.
2. `du -sh` của `.app` sau build dưới 40 MB; DMG khoảng 25 MB.
3. `grep -rn "allow-jit\|allow-unsigned-executable-memory" project.yml` rỗng.
4. `--probe` trên binary trong bundle trả lời đúng contract version.
5. `grep -rn "import Vibeduck" Engine/` rỗng.
6. Một extension thật convert và cài được trên máy sạch, không có Xcode cache.

**Hệ quả cần biết.** `CorpusTests` dùng chính `Resources/engine/dist` làm corpus
JavaScript thật — 32 bundle do toolchain khác viết
(`Engine/Tests/EngineCLITests/CorpusTests.swift:28`), và nó `XCTSkip` khi thư mục
đó vắng (`:34`). Xoá `Resources/engine` ở G làm test đó im lặng bỏ qua, nên điều
kiện thoát của C mất bằng chứng đúng lúc G cần nó nhất. Cổng chất lượng của G vì
thế phải dựa vào corpus ngoài repo (ràng buộc C5, rủi ro R-06), không dựa vào
`CorpusTests`.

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

Điều kiện 1 và 2 là `QuirkFixtureTests`. Điều kiện 3 chờ report ở Giai đoạn E —
`confidence` đã có trong bản ghi, nhưng chưa có chỗ nào đọc nó ra.

Ba điều kiện này là ba test, không phải ba lời hứa. Điều kiện 3 chưa kiểm được vì
report chưa tồn tại.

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
  (bỏ người dùng macOS 13), không phải hệ quả kỹ thuật. Không làm trong lộ trình.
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
— đó là trạng thái đúng, không phải tài liệu sai.

```bash
# A — package engine build được và binary trả lời hợp đồng.
# Đường ra lấy bằng --show-bin-path: nó đổi khi build có --arch, nên hardcode
# .build/debug là một lệnh đỏ giả.
ls Engine/Package.swift
swift build --package-path Engine
"$(swift build --package-path Engine --show-bin-path)/vibeduck-engine" --contract-version 1 --probe

# A — fixture hợp đồng decode được.
ls Engine/Tests/Fixtures/contract/session-ok.jsonl

# A — toàn bộ test engine xanh (hôm nay: 174 test).
swift test --package-path Engine

# B — ingest giải nén được một zip thật và đi tiếp tới reading.
"$(swift build --package-path Engine --show-bin-path)/vibeduck-engine" /tmp/ext.zip --contract-version 1

# B — zip-slip bị từ chối và không để lại file nào.
swift test --package-path Engine --filter ArchiveTests

# F — không còn parse prose. Phải rỗng sau Giai đoạn F.
grep -rn 'line.contains("Extracting \|line.contains("Loaded \\"\|Installed → \|hasPrefix("✗")' Sources/

# F — bốn test ranh giới vẫn là bốn.
grep -c "func test" Tests/ConversionPipelineTests.swift

# F — đúng năm copy key failure.fix.*.
grep -o '"failure\.fix\.[a-z_]*"' Resources/Localization/copy/copy-main.json | sort -u

# C — mọi transform khai đủ ba post-condition. Ba case dưới đây là ba điều kiện,
# và mặc định trong protocol extension khai đủ cả ba; phép kiểm thật là
# testEveryRegisteredTransformDeclaresAllThreePostConditions.
grep -n "case parses\|case idempotent\|case diffBudget" Engine/Sources/EngineCore/Transform.swift
grep -c "Transform()," Engine/Sources/EngineCore/Transforms.swift

# E — report ghi cả khi run thất bại. Đường dẫn do engine quyết định và đi ra
# trong event `result`, nên kiểm bằng test chứ không bằng một thư mục cố định.
grep -rn "reportPath" Sources/ | head -3

# Vòng quirk — mọi bản ghi registry có fixture trên đĩa. Hai con số phải bằng
# nhau; lệch nghĩa là một bản ghi không ai kiểm lại được.
grep -c "id: QuirkID(" Engine/Sources/EngineQuirks/Registry.swift
ls -d Engine/Tests/Fixtures/transforms/*/ | wc -l

# G — Node đã biến mất và bundle đã nhỏ lại.
ls -la Resources/bin/node 2>&1
du -sh Resources/bin/node 2>/dev/null
grep -rn "allow-jit\|allow-unsigned-executable-memory" project.yml
grep -rn "import Vibeduck" Engine/ || echo "sạch"

# §9 — chỉ một chỗ dựng argv cho engine. Kỳ vọng: đúng một hàm.
grep -rn "static func invocation" Sources/

# §9 — trước G, engine cũ vẫn còn nguyên để so kết quả trên cùng extension.
ls Resources/engine/dist/cli.js Resources/bin/node

# §9 — sau F, không còn đường nào resolve script của engine cũ.
grep -rn "resolveCLIScript\|dist/cli.js" Sources/    # kỳ vọng: rỗng

# §10 — rollback của F không đụng dữ liệu người dùng: shape report giữ nguyên,
# chỉ thêm trường. Kỳ vọng: vẫn đọc severity/category/autoFixed như hợp đồng §8.
grep -n "severity\|category\|autoFixed" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift | head -5
```

Bốn lệnh của khối G đỏ cho tới lúc làm Giai đoạn G. Nếu một lệnh của giai đoạn đã
xong mà vẫn đỏ, tài liệu này đã lệch và phải sửa trước khi dùng nó làm căn cứ.
