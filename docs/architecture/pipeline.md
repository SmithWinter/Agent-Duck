# Pipeline

Tài liệu này mô tả pipeline đích của engine native: tám stage theo thứ tự, hợp
đồng vào/ra của từng stage, lỗi có thể xảy ra và cách báo, các invariant bắt buộc,
và luồng dữ liệu từ lúc người dùng bấm Convert tới lúc app cài xong.

Bối cảnh tầng và ranh giới app/engine ở [overview.md](overview.md). Định dạng
JSONL đầy đủ ở [../specs/engine-contract.md](../specs/engine-contract.md).

## 1. Tám stage

```
ingest → parse → model → plan → transform → emit → verify → report
```

| # | Stage | Vào | Ra | Hỏng thì | Loại lỗi |
|---|---|---|---|---|---|
| 1 | ingest | đường dẫn archive (zip/crx) hoặc thư mục extension đã giải nén | cây file trong thư mục tạm | dừng | input |
| 2 | parse | cây file | `manifest.json` thô + danh sách file JS/CSS/HTML | dừng | input |
| 3 | model | manifest thô | `ExtensionModel` đã validate | dừng | input |
| 4 | plan | `ExtensionModel` | `Plan` — danh sách bước có thứ tự | dừng | nội bộ |
| 5 | transform | `Plan` + cây file | cây file đã sửa + danh sách `Change` | dừng | nội bộ |
| 6 | emit | cây file đã sửa | thư mục staging + `.appex` + `.app` | dừng | nội bộ |
| 7 | verify | thư mục staging | pass/fail từng post-condition | dừng | nội bộ |
| 8 | report | mọi thứ trên | report trên đĩa + JSONL `report` | vẫn ghi report | nội bộ |

Cột "Loại lỗi" là chỗ **duy nhất** phân biệt input xấu với bug của engine, và nó
nằm trong `error.code`, không nằm trong exit code. Stage 1-3 hỏng vì archive
hoặc manifest của người dùng; stage 4-8 hỏng vì engine. Người dùng cần biết hai
thứ đó khác nhau — cái đầu là "file của bạn", cái sau là "lỗi của chúng tôi".

Exit code theo [../specs/engine-contract.md](../specs/engine-contract.md) §6:
0 = xong, 1 = lỗi engine, 2 = dùng sai hoặc vi phạm contract, 130 = bị cancel.
Mọi lỗi stage đều exit 1, nên exit code **không** nói được stage nào hỏng hay
input hay nội bộ — nó chỉ nói "hỏng". App đọc event trước, exit code sau, và hai
cái lệch nhau thì event thắng. Exit code chỉ còn quyết định hai nhánh mà event
không nói được: 130 là cancel, 2 là vi phạm contract.

## 2. Từng stage

### Stage 1 — ingest

Input là archive (zip/crx) hoặc thư mục extension đã giải nén (unpacked) — app
stage thư mục như vậy cho luồng nhập từ trình duyệt và bản sao có seed cài đặt.
Với archive: mở archive, liệt kê entry, kiểm trước khi ghi byte nào: số entry,
tổng kích thước khai báo, hình dạng path. Với thư mục: walk cả cây và kiểm
cùng ngưỡng (số entry, tổng dung lượng) trước khi copy byte nào. Cả hai đều
ghi vào một thư mục mới, không ghi đè.

Đây là bản sao phía engine của `SafeUnzip` (`Sources/Core/SafeUnzip.swift:18-22`:
20 000 entry, 500 MB). Engine không tin app đã kiểm, nên nó kiểm lại bằng cùng
ngưỡng.

Lỗi: input không đọc được (file hoặc thư mục không đọc được quyền),
archive hỏng/không giải nén được, quá nhiều entry, quá lớn, entry có path
thoát ra ngoài thư mục đích, hoặc symlink (bị từ chối cả trong archive lẫn
trong thư mục). Mỗi lỗi là một dòng:

```json
{"v":1,"type":"error","stage":"ingest","code":"archive.too_large","message":"…","fix":"…"}
```

### Stage 2 — parse

Đọc `manifest.json`, xác định MV2 hay MV3, và lập danh sách file cần phân tích:
mọi file `.js` được manifest tham chiếu (background, content script, service
worker, web accessible resources) cộng mọi `.html` có `<script>`.

Không parse JavaScript ở stage này. Chỉ đọc byte và ghi nhớ đường dẫn.

Lỗi: không có `manifest.json`, JSON hỏng, `manifest_version` không phải 2 hay 3.
Báo bằng `error` với `stage:"parse"`.

### Stage 3 — model

Dựng `ExtensionModel`: tên, phiên bản, permissions, host permissions, content
scripts, background, action, icons, web accessible resources. Validate những
ràng buộc Safari cần biết trước khi sửa gì: permission nào Safari không có, API
nào không tồn tại, `manifest_version` nào được hỗ trợ.

Stage này **không sửa gì**. Nó chỉ trả lời "extension này là gì". Mọi phán đoán
"cần sửa gì" thuộc về stage 4.

Lỗi: manifest thiếu trường bắt buộc, permission không nhận dạng được, MV1. Báo
bằng `error` với `stage:"model"`.

### Stage 4 — plan

Xem mục 3 bên dưới.

### Stage 5 — transform

Chạy từng bước trong `Plan`, theo thứ tự plan đã chốt. Mỗi bước là một
`Transform` thuần: nhận nội dung file, trả nội dung mới và danh sách `Change`.

Xử lý JavaScript: tokenizer tự viết bằng Swift tìm span cần sửa (không dùng
parser JS ngoài, không bundle acorn). Sau khi sửa, `JSContext` chỉ được dùng để
xác nhận file vẫn parse được — nó là post-condition, không phải công cụ tìm span.

Mỗi transform phải qua ba post-condition, kiểm ngay sau khi transform đó chạy
xong, không đợi tới stage 7:

1. **Parse check** — file kết quả vẫn parse được. `JSCheckScriptSyntax` cho JS;
   với ES module, khai báo `import`/`export` được trung hoà trước rồi phần còn
   lại parse như script. `JSONSerialization` cho JSON. CSS kiểm cấu trúc — ngoặc,
   chuỗi, comment cân bằng. HTML không có parser nên ghi
   `PARSE_CHECK_UNAVAILABLE`, và đó là ngôn ngữ duy nhất ở trạng thái đó.
2. **Idempotency** — chạy transform lần hai trên kết quả phải không đổi gì.
3. **Diff budget** — số byte thay đổi không vượt ngưỡng khai báo của transform.

Trượt post-condition nào thì transform đó bị **huỷ**: file giữ nguyên byte cũ,
không byte nào của nó được ghi. Nhưng run không dừng ngay — nó chạy tiếp để report
liệt kê **mọi** chỗ hỏng, rồi mới ném lỗi đầu tiên. Đây là điểm khác biệt lớn
nhất so với engine cũ: một transform sai không làm mất phần chẩn đoán, và cũng
không được im lặng.

Phân biệt hai thứ, vì chúng khác nhau về hậu quả:

- **Rejection** — trượt parse check, trượt idempotency, hoặc vượt diff budget.
  Phát `transform` với `status: failed` cộng một event `error`, và **run thất
  bại**. Một file không sửa được nghĩa là `.app` sinh ra sẽ thiếu đúng phép sửa
  đó, nên không có đường nào để coi là thành công.
- **Degradation** — phép sửa đã làm nhưng không kiểm được, ví dụ
  `PARSE_CHECK_UNAVAILABLE` trên một ES module. Phát `transform` với
  `status: degraded` và `reason`, và **run vẫn thành công**. Đây là chỗ duy nhất
  mà "không kiểm được" không đồng nghĩa với "hỏng".

### Stage 6 — emit

Ghi cây file đã sửa vào thư mục staging, rồi lắp `.appex` và `.app` từ host
template dựng sẵn: copy template, ghi hai `Info.plist`, dựng `.icns` bằng
`sips`/`iconutil`, ký bằng `codesign`. Đường chính không gọi `xcodebuild` và
không gọi `safari-web-extension-packager` — quyết định ở
[../adr/0007-template-packaging.md](../adr/0007-template-packaging.md); route
build lại từng lần còn sau cờ `--packaging xcode`.

Đây là stage duy nhất gọi ra công cụ ngoài. Nó cũng là
stage mà một lỗi im lặng gây hậu quả nặng nhất: một `.app` thiếu file vẫn cài
được, vẫn mở được, và chỉ hỏng khi người dùng dùng tới tính năng thiếu file đó.
Vì thế invariant của stage này là invariant quan trọng nhất của cả pipeline —
xem mục 4.

Lỗi: ghi đĩa thất bại, phần lắp template không ra được sản phẩm, dựng icon
thất bại, ký thất bại. Báo bằng `error` với `stage:"emit"` và `code` phân
biệt được từng nguyên nhân trên, vì mỗi nguyên nhân có một cách sửa khác nhau.

### Stage 7 — verify

Kiểm lại trên thư mục staging, không tin kết quả của stage 6. Bốn nhóm kiểm:

- Mọi path manifest khai báo đều tồn tại trên đĩa (kiểm lại lần hai).
- `.appex` có `Info.plist` với `NSExtension` đúng hình dạng Safari cần.
- Chữ ký hợp lệ: `codesign --verify --deep`.
- Không còn file tạm, không còn đường dẫn tuyệt đối của máy build lọt vào bundle.

Lỗi: bất kỳ kiểm nào fail. Báo bằng `error` với `stage:"verify"` và liệt kê
chính xác cái gì fail — không gộp thành "verify failed".

### Stage 8 — report

Ghi report ra đĩa và phát một dòng `report` trong JSONL mang đường dẫn tới nó.

Report là sản phẩm chính, không phải file phụ. Nó phải liệt kê:

- Mọi file đã đọc và mọi file đã sửa, kèm số byte thay đổi.
- Mọi transform đã chạy, kể cả transform chạy mà không đổi gì.
- Mọi transform đã bị huỷ, kèm post-condition nào trượt.
- Mọi degradation: symlink bị xoá, permission bị bỏ, API không có tương đương.
- Mọi quirk đã áp, kèm id bản ghi trong registry.

Không có đường nào để engine bỏ qua một bước mà không nói. Nếu report thiếu một
thay đổi đã xảy ra, đó là bug của report, không phải chi tiết nhỏ. Stage này
chạy **kể cả khi run thất bại**: một run hỏng vẫn phải để lại report nói nó hỏng
ở đâu.

## 3. Stage plan, và vì sao cần

Engine cũ chạy cả 14 rewrite vô điều kiện trên mọi extension. Hệ quả: một
extension không dùng `chrome.storage` vẫn bị sửa phần storage; một extension MV3
vẫn đi qua nhánh MV2; và không ai biết rewrite nào thực sự đã làm gì, vì không
có bản ghi nào nói cái nào đã chạy.

`Plan` là một hàm thuần:

```
plan(model: ExtensionModel, quirks: QuirkRegistry) -> Plan
```

`Plan` là một mảng có thứ tự các `Step`, mỗi `Step` gồm: id transform, file đích,
lý do được chọn, và id quirk đã kích hoạt nó (nếu có).

Ba tính chất làm nó đáng có:

**Chỉ chạy cái cần.** Một bước chỉ vào plan khi model thoả điều kiện của nó.
Extension không có `chrome.storage` thì không có bước storage, và report nói
"không áp dụng" thay vì im lặng.

**Test được không cần đĩa.** Vì là hàm thuần, test chỉ cần một `ExtensionModel`
dựng trong bộ nhớ và một registry, rồi so `Plan` với kỳ vọng. Không archive,
không `codesign`, không JavaScriptCore. Đây là chỗ đặt phần lớn test của engine.

**In ra được.** Plan được phát thành một dòng JSONL trước khi transform chạy:

```json
{"v":1,"type":"plan","steps":[
  {"id":"mv3.service-worker","file":"background.js","why":"manifest.background.service_worker"},
  {"id":"quirk.safari-no-chrome-storage-sync","file":"background.js","why":"quirk:safari.storage-sync"}
]}
```

Nghĩa là khi người dùng báo "extension của tôi hỏng", câu hỏi "engine đã định
làm gì" có câu trả lời bằng dữ liệu, không phải bằng cách đọc lại code.

Plan rỗng là kết quả hợp lệ và phải nói ra: extension này không cần sửa gì.

## 4. Invariant sau mỗi stage

Invariant là điều kiện phải đúng thì stage kế mới được chạy. Vi phạm là dừng
ngay, không phải cảnh báo.

| Sau stage | Invariant |
|---|---|
| ingest | thư mục tạm chỉ chứa đường dẫn tương đối, không có `..`, không có symlink trỏ ra ngoài |
| parse | `manifest.json` tồn tại và parse được; mọi file manifest tham chiếu đều nằm trong cây |
| model | `ExtensionModel` validate sạch; không có permission nào chưa được phân loại |
| plan | mọi `Step` trỏ tới file có thật; không hai `Step` nào sửa cùng một span |
| transform | mỗi transform đã chạy đều qua đủ ba post-condition, hoặc đã bị huỷ và ghi degradation |
| **emit** | **mọi path manifest khai báo đều tồn tại trên đĩa trong thư mục staging** |
| verify | chữ ký hợp lệ; `.appex` có `NSExtension`; không còn file tạm |
| report | mọi `Change` và mọi `Degradation` trong bộ nhớ đều có mặt trong report trên đĩa |

### Invariant của emit, nói rõ

Đây là invariant đáng viết thành một mục riêng vì nó bắt được loại lỗi tệ nhất:
`.app` cài được nhưng thiếu file.

Sau khi emit xong, engine đọc lại `manifest.json` **từ thư mục staging** (không
phải từ bản trong bộ nhớ) và kiểm từng path mà nó khai báo:

- `background.service_worker` / `background.scripts[]`
- `content_scripts[].js[]`, `content_scripts[].css[]`
- `action.default_popup`, `action.default_icon`
- `icons`
- `web_accessible_resources[].resources[]` (glob phải khớp ít nhất một file)
- `options_page` / `options_ui.page`
- `chrome_url_overrides.*`
- `declarative_net_request.rule_resources[].path`

Path nào không tồn tại là fail, kèm tên trường manifest và path cụ thể:

```json
{"v":1,"type":"error","stage":"emit","code":"emit.manifest_path_missing",
 "field":"content_scripts[0].js[1]","path":"content/inject.js"}
```

Kiểm này chạy **trước** khi lắp template, để một lỗi rẻ không tốn bước lắp
và ký. Stage 7 kiểm lại lần nữa sau khi lắp xong, vì bước copy từ template có
thể bỏ sót file.

Lý do phải kiểm cả hai lần: lần đầu bắt lỗi của transform, lần sau bắt lỗi của
bước lắp template. Hai nguyên nhân khác nhau, hai chỗ sửa khác nhau.

## 5. Luồng dữ liệu từ Convert tới cài xong

```
Người dùng bấm Convert
        │
        ▼
ConverterViewModel.userConvert()       Sources/ConverterViewModel.swift:388
        │  signing gate (SigningService); ToolchainProbe chỉ đọc trạng thái Xcode
        │  cho thẻ tạo chứng chỉ — Xcode không chặn convert
        │  → gate fail thì dừng ở đây, engine chưa từng chạy
        ▼
ConversionRequest.nativeArguments()    Sources/Core/ConversionRequest.swift:75
        │  [inputPath, "--install", "--team", "--app-name", "--bundle-id"]
        │  NativeEngine.arguments thêm --contract-version 1
        ▼
ConversionPipeline.beginAttempt() → generation
        │
        ▼
CLILease.acquire(owner: .conversion)   Sources/Core/CLILease.swift:81
        │  flock trên engine.lock — chặn instance thứ hai
        ▼
NativeEngine.run(args:)                Sources/Conversion/NativeEngine.swift:103
        │  ProcessSupervisor.start → posix_spawn
        ▼
┌───────────────────── vibeduck-engine ─────────────────────┐
│ ingest → parse → model → plan → transform → emit → verify │
│                                                           │
│ stdout, mỗi dòng một JSON object:                         │
│   {"type":"phase","phase":"extracting"}                   │
│   {"type":"issue","severity":"warning",…}                 │
│   {"type":"transform","id":"…","status":"applied"}        │
│   {"type":"artifact","kind":"app","path":"…"}             │
│   {"type":"result","ok":true,"reportPath":"…"}            │
│   {"type":"error","code":"…","fix":"…"}                   │
└───────────────────────────┬───────────────────────────────┘
                            │ mỗi dòng → một Event
                            ▼
ConversionPipeline.receive(_:generation:)   ConversionPipeline.swift:184
        │  dòng "{" → receiveContractLine (:208) → EngineEvent.decode
        │  guard generation; guard phase chỉ tiến
        ▼
ConverterViewModel.handle(event:)      ConverterViewModel.swift:864
        │  phase → PhaseStepper, log → LogRingBuffer
        ▼
ConversionPipeline.finish(_:args:token:generation:)   ConversionPipeline.swift:282
        │  trả engine slot TRƯỚC, rồi mới báo exit
        ▼
ConverterViewModel.finishRun(exit:)    ConverterViewModel.swift:895
        │  exit 0 → .finishing → .done
        │  exit ≠ 0 → failure card, đọc .error đã nhận
        ▼
completeFinishing() → openConvertedApp()   ConverterViewModel.swift:994
        │  NSWorkspace mở .app để Safari hiện sheet bật extension
        ▼
Người dùng bật extension trong Safari → xong
```

Ba chi tiết trong luồng này dễ làm sai khi thay engine:

- **Engine slot được trả trước khi báo exit.** `finish` release slot rồi mới
  phát `.exited` (`Sources/Conversion/ConversionPipeline.swift:282`). Giữ
  nguyên thứ tự này, nếu không một run bị cancel sẽ giữ slot mãi.
- **Generation chặn event của run cũ.** Mọi event đi qua kiểm
  `generation == self.generation` (`Sources/Conversion/ConversionPipeline.swift:185`).
  Engine mới không được làm thay đổi cơ chế này.
- **Phase chỉ tiến.** `next.rawValue > currentPhase().rawValue`
  (`Sources/Conversion/ConversionPipeline.swift:247`). Với JSONL, engine phát
  phase theo đúng thứ tự nên điều kiện này thành thừa — nhưng giữ nó lại là
  một lớp chặn miễn phí nếu engine phát sai thứ tự.

## Cách kiểm chứng tài liệu này còn đúng

```bash
# 1. Tám stage có thật trong code engine, đúng thứ tự.
grep -n "case ingest\|case parse\|case model\|case plan\|case transform\|case emit\|case verify\|case report" \
  Engine/Sources/EngineCore/*.swift

# 2. Plan là hàm thuần: không tham số nào chạm đĩa, không async.
grep -n "func plan(" Engine/Sources/EngineCore/*.swift
swift test --package-path Engine --filter PlanTests

# 3. Ba post-condition chạy sau MỖI transform, không chỉ ở stage verify.
grep -rn "parseCheck\|idempotency\|diffBudget" Engine/Sources/EngineCore/ | wc -l   # ≥ 3

# 4. Invariant của emit: test phải tồn tại và phải fail khi thiếu file.
swift test --package-path Engine --filter ManifestPathInvariantTests
# Kiểm chứng ngược: xoá một file trong fixture rồi chạy lại, test phải đỏ.

# 5. Report không được im lặng: mọi degradation đều có trong report.
swift test --package-path Engine --filter ReportCompletenessTests

# 6. Phía app, ranh giới subprocess vẫn nguyên.
grep -c "func test" Tests/ConversionPipelineTests.swift   # phải là 10
bash scripts/test.sh

# 7. Trước migration: sáu phép parse text vẫn còn, đây là danh sách phải xoá.
grep -n "detect(from" Sources/ConvertPhase.swift
grep -n "errorReason\|installedPath" Sources/Conversion/ConversionPipeline.swift
```

Kiểm bằng tay một lần sau migration: convert một extension có content script,
mở report, đối chiếu từng dòng `change` với `git diff` của thư mục staging. Nếu
report thiếu một thay đổi có thật, stage 8 sai.
