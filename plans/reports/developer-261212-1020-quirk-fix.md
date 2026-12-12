# Developer — sửa lỗi parse check coi module dùng `import.meta` là file hỏng

Đợt rà soát đa agent trước khi publish. Tester bắt được extension SFDC Police
(`pjpcgahadclnombmadpnhpkhlabccdno`, v1.1.20) convert FAIL với
`PARSE_CHECK_FAILED` trong run `.build/batch-test/20261212-105133`.

Kết luận: đây là **giả thuyết 2 — parse-check false positive**. Bản thân engine đã
phân loại đúng file là module và transform đã sửa đúng chỗ; lỗi nằm ở chỗ parse
check không parse được một module có `import.meta` trong thân, rồi báo file hỏng.
Đã fix ở đúng chỗ đó, thêm test pin rút từ file thật, và kiểm chứng end-to-end
bằng batch-test trên chính extension này.

## 1. Bằng chứng từ run thất bại

Log `.build/batch-test/20261212-105133/pjpcgahadclnombmadpnhpkhlabccdno-SFDC_Police.jsonl`:

```
{"seq":4,"type":"transform","id":"quirk.chrome-scheme-literal",
 "file":"assets/salesforce-urls.D7tpEDx1.js","status":"failed",
 "reason":"PARSE_CHECK_FAILED","diffBytes":0,"budgetBytes":6908}
{"seq":5,"type":"error","code":"PARSE_CHECK_FAILED",
 "message":"transform broke assets/salesforce-urls.D7tpEDx1.js",
 "detail":"quirk.chrome-scheme-literal at byte 0 in assets/salesforce-urls.D7tpEDx1.js",
 "blocking":true}
```

Hai dấu hiệu đọc được ngay từ log:

- `at byte 0`: thông điệp `SyntaxError` không có `line N`, nên
  `ParseCheck.lineOffset` trả 0 ([ParseCheck.swift:358](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/ParseCheck.swift:358)).
  Một lỗi cú pháp thật ở dòng 1 của file 138 KB gần như không xảy ra; một thông
  điệp không kèm số dòng thì có.
- `diffBytes: 0` không có nghĩa là transform không đổi gì: nhánh lỗi trong
  [Pipeline.swift:280](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Pipeline.swift:280)
  ghi cứng `diffBytes: 0` cho mọi transform bị từ chối. Vào tới nhánh đó nghĩa là
  `output.changes` **không rỗng** — `TransformRunner.run` trả về sớm khi không có
  thay đổi ([TransformRunner.swift:51](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/TransformRunner.swift:51)).
  Nên transform có sửa file, rồi parse check từ chối kết quả.

File thật (`/tmp/vdverify/sfdc/unz/assets/salesforce-urls.D7tpEDx1.js`, 138 161
byte, ASCII, 54 dòng) là một ES module của Vite:

- `export{…}` thật ở byte 137 520.
- `function f(e){return import.meta.resolve?new URL(import.meta.resolve(e)):new URL(e,import.meta.url)}`
  — ba lần `import.meta` trong thân hàm, byte 710 trở đi.
- `var al=()=>typeof location<`u`&&location.protocol===`chrome-extension:`` ở byte
  106 800 — đây là chỗ duy nhất transform `quirk.chrome-scheme-literal` chạm vào.
  Không có `//` sau dấu hai chấm, nên `isConcreteHost` sai và phép thay được áp
  dụng; `location.protocol` trên trang extension Safari trả
  `safari-web-extension:`, nên phép thay là **đúng về ngữ nghĩa**.

## 2. Chẩn đoán: ba giả thuyết, phân biệt bằng đo

Test chẩn đoán tạm (đã xoá) gọi thẳng `ScriptLanguage.detect`,
`ParseCheck.check` và `neutraliseModuleSyntax` trên file thật:

```
DIAG language          = .module
DIAG looksLikeModule   = true
DIAG check(script)     = failed(offset: 0, "SyntaxError: import.meta is only valid inside modules.")
DIAG check(module)     = failed(offset: 0, "SyntaxError: import.meta is only valid inside modules.")
DIAG neutralised nil?  = false
DIAG neutralised has import.meta = true
DIAG check(neutralised as script) = failed(offset: 0, same message)
```

- **Giả thuyết 1 (transform làm hỏng file): sai.** `neutraliseModuleSyntax` chạy
  xong, và lỗi còn nguyên khi parse **chính bản đã neutralise**. Lỗi không nằm
  trong vùng transform sửa.
- **Giả thuyết 3 (edge case `chrome-extension:`): sai.** Chỗ match là template
  literal so sánh `location.protocol`, phép thay đúng và vẫn nằm trong budget.
- **Giả thuyết 2 (parse-check false positive): đúng.** Nguyên nhân chính xác:
  `ParseCheck.checkModule` thay khai báo `import`/`export` bằng dấu cách rồi parse
  phần còn lại như **script**. `import.meta` là cú pháp **biểu thức** chỉ hợp lệ
  trong module, không phải khai báo, nên nó sống sót qua phép thay và
  `JSCheckScriptSyntax` từ chối cả file. Không có API JavaScriptCore công khai nào
  parse module mà không chạy, nên không thể "parse đúng kiểu module" — phải xử lý
  `import.meta` trong bước neutralise.

Đây đúng là kiểu thất bại mà spec đã cảnh báo: "biến một degradation trung thực
thành một thất bại giả, và chặn mọi extension hiện đại"
([transform-contract.md §3.1](/Users/merlindumbledore/Projects/Vibeduck/docs/specs/transform-contract.md:181)).
Spec mới chỉ nói tới khai báo module, chưa nói tới `import.meta`.

Kèm theo đó là một lỗi tiềm ẩn cùng gốc: nhánh khai báo `import` chạy ở mọi chỗ có
`import` với độ sâu ngoặc nhọn bằng 0, nên một `import.meta` ở top level (ví dụ
`const u = import.meta.url;`) bị coi là khai báo và bị blank tới hết câu — tức là
xoá code thật khỏi vùng được kiểm.

## 3. Fix

Một chỗ, [ParseCheck.swift:119](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/ParseCheck.swift:119):

- Thêm lượt thay `import.meta` **trước** lượt thay khai báo: mỗi token
  `import` + `.` + `meta` (không đứng sau dấu `.`) được thay bằng `globalThis ` —
  đúng 11 byte, nên mọi offset giữ nguyên, và member access phía sau
  (`globalThis .resolve`) vẫn parse được. Áp dụng ở mọi độ sâu, vì `import.meta`
  trong thân hàm chính là trường hợp thật.
- Nhánh khai báo `import` bỏ qua `import.meta` (`import` + `.`), nên lỗi tiềm ẩn ở
  trên cũng hết. Không có chỗ nào khác phải sửa: kết quả vẫn đi qua
  `JSCheckScriptSyntax`, nên vùng transform sửa vẫn được kiểm như cũ.
- `nil` vẫn là câu trả lời khi span không dài đúng 11 byte — thành
  `PARSE_CHECK_UNAVAILABLE` degradation theo C10, không báo pass giả.

Không đổi public API, không đổi wire event, không đổi thông điệp lỗi.

## 4. Test pin

Fixture rút từ file thật:
[Engine/Tests/Fixtures/modules/sfdc-police-salesforce-urls.js](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/Fixtures/modules/sfdc-police-salesforce-urls.js)
— hai đoạn verbatim (`function f(e){…import.meta…}` và phép so `location.protocol`
với `` `chrome-extension:` ``) cộng dạng `export{…}` của chính file, kèm ghi chú
offset gốc.

Năm test mới trong [TransformTests.swift:803](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/TransformTests.swift:803):

| Test | Khoá điều gì |
|---|---|
| `testAModuleUsingImportMetaIsChecked` | module có `import.meta` phải pass parse check |
| `testImportMetaNeutralisationPreservesEveryByteOffset` | độ dài không đổi, `import.meta` không còn trong bản neutralise |
| `testABrokenExpressionNextToImportMetaIsStillRejected` | không nới lỏng: lỗi cú pháp cạnh `import.meta` vẫn bị bắt |
| `testAPropertyNamedImportIsNotImportMeta` | `obj.import.meta` không bị đụng |
| `testChromeSchemeLiteralIsRewrittenInAModuleUsingImportMeta` | pin: fixture thật qua `TransformRunner` — thay được, không degradation, không lỗi |

Test cuối chạy qua `TransformRunner`, nên nó cũng kiểm luôn diff budget và
idempotency trên fixture.

## 5. Kiểm chứng

- **Unit.** `swift test --package-path Engine` → 368 test, 0 failure, 3 skip
  (`.build/engine-test-quirk-importmeta.log`). Riêng `TransformTests`: 89 test,
  0 failure.
- **End-to-end đúng extension đã fail.** `bash scripts/batch-test.sh --ids
  pjpcgahadclnombmadpnhpkhlabccdno` → run `.build/batch-test/20261212-115648`,
  `PASS`, `transforms=4 issues=1 blocking=0`, 162 s. Event cho đúng file từng bị
  từ chối giờ là:

  ```
  {"seq":4,"type":"transform","id":"quirk.chrome-scheme-literal",
   "file":"assets/salesforce-urls.D7tpEDx1.js","status":"applied",
   "before":"chrome-extension:","after":"safari-web-extension:",
   "diffBytes":17,"budgetBytes":6908}
  ```

  Issue duy nhất còn lại là cảnh báo có sẵn của extension: service worker chạy
  thành background page không persistent (`background`, `autoFixed:false`), không
  liên quan tới parse check.
- **Route mặc định, mẫu ngẫu nhiên mới.** `bash scripts/batch-test.sh -n 3` → run
  `.build/batch-test/20261212-115948`, 3/3 `PASS` (Extensity 1.16.0, The Switcher
  …, Dualless 0.4.1), không có `PARSE_CHECK_FAILED` trong run này hay run `--ids`.
  `STATS.md` gộp mọi run: 51/54 passed; các lỗi còn lại là lịch sử từ run trước
  (`PARSE_CHECK_FAILED` của chính SFDC Police, `STORE_DOWNLOAD_FAILED`, `no-result`).
- **Gate app.** `bash scripts/test.sh` → `** TEST SUCCEEDED **`, "all green",
  exit 0 (`.build/test-full-gate-importmeta.log`): xcodebuild test, appcast writer,
  release dry run, re-sign refusal sweep, copy tables (558 key), localization
  literals, batch test picker.

## 6. Ghi chú

- `diffBytes: 0` trên event của transform bị từ chối là chỗ dễ đọc sai: nó luôn
  bằng 0 vì `TransformRejection` không mang số byte đã đổi. Không sửa trong commit
  này (không liên quan nguyên nhân), nhưng nó đã làm chậm chẩn đoán.
- Giới hạn còn lại, đã ghi vào spec: `await` ở top level cũng chỉ hợp lệ trong
  module và sẽ bị báo sai theo cùng một cách. Chưa gặp file thật nào như vậy.
- Cây hiện tại chỉ có thay đổi của đợt này; commit local, không push, không bump
  version.

Status: DONE
Summary: Parse check coi module dùng `import.meta` là file hỏng vì nó parse phần
thân như script sau khi thay khai báo; đã thay `import.meta` ở mọi độ sâu bằng
`globalThis ` cùng độ dài, thêm test pin rút từ file thật của SFDC Police, và
kiểm chứng end-to-end trên chính extension đó (giờ PASS) cùng một mẫu ngẫu nhiên
n=3 và full gate.
Concerns/Blockers: không có blocker. `await` ở top level là giới hạn còn lại cùng
loại (đã ghi vào spec, chưa gặp file thật); event của transform bị từ chối vẫn ghi
`diffBytes: 0` bất kể số byte đã đổi — ngoài phạm vi commit này.
