# Định dạng report

Report là **sản phẩm chính** của một lần convert, không phải phụ lục của log.
Engine sửa code của người khác; report là thứ duy nhất khiến việc đó chấp nhận
được.

Tài liệu này định nghĩa **nội dung file report**. Ba tài liệu khác sở hữu phần
còn lại, và ở đây chỉ nói report chứa gì:

| Phần | Tài liệu sở hữu |
|---|---|
| Transport, envelope, event, `result.reportPath` | [engine-contract.md](engine-contract.md) |
| Bốn trạng thái, `confidence`, bản ghi quirk | [compatibility-model.md](compatibility-model.md) |
| Ba post-condition, `Change`, diff budget | [transform-contract.md](transform-contract.md) |

Ràng buộc C10 ở [../constraints.md](../constraints.md) là nguồn của tài liệu này.
Rủi ro R-03, R-07 và R-09 ở [../risk-register.md](../risk-register.md) là lý do
các quy tắc dưới đây có hình dạng như vậy.

---

## 1. Nguyên tắc: không bao giờ im lặng về một thay đổi

Một câu, không có ngoại lệ: **nếu engine sửa một byte trong extension, report
phải nói ra.** Kể cả khi thay đổi đó hiển nhiên đúng. Kể cả khi người dùng sẽ
không hiểu. Kể cả khi nó làm report dài thêm.

Ba hệ quả trực tiếp:

- Không transform nào được chạy mà không xuất hiện trong `transforms[]`, kể cả
  transform chạy mà không đổi gì (`status: "skipped"`).
- Không file nào được đọc hoặc sửa mà không xuất hiện trong `files[]`.
- Không degradation nào được bỏ qua vì "chắc người dùng không quan tâm".

Điều này khác hẳn hành vi hiện tại. Hiện app suy ra kết quả bằng cách **parse
text tiếng Anh** do engine in ra: `Sources/ConvertPhase.swift:65-71` dò các chuỗi
`"Extracting "`, `"Loaded \""`, `"Staging clean"`, `"Building ("`;
`Sources/Core/ConversionRequest.swift:161-162` dò `"Installed → "`;
`Sources/Conversion/ConversionPipeline.swift:173-178` nhận lỗi bằng tiền tố `✗`;
`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:66-91` bóc bullet
`• [icons]` từ log để đoán lỗi chặn. Không cấu trúc nào ở đó đảm bảo một thay đổi
được báo cáo — chỉ đảm bảo một số chuỗi xuất hiện. Report thay thế toàn bộ cơ chế
đó.

---

## 2. Hai dạng, một nguồn

| Dạng | Định dạng | Cho ai | Ở đâu |
|---|---|---|---|
| Machine-readable | JSON | App, để hiển thị và lưu lịch sử | File trên đĩa, đường dẫn trong `result.reportPath` |
| Human-readable | Markdown | Người dùng, để đọc và giữ | File cạnh file JSON, cùng tên, đuôi `.md` |

Đừng lẫn với report của form báo lỗi. `ReportStore`
(`Sources/Features/Health/ReportStore.swift:35`) ghi `Agent Duck Report-<ngày>.txt`
vào `~/Library/Application Support/Vibeduck/Reports/` — đó là file người dùng gửi
kèm khi báo lỗi, không phải report của một lần convert. Tài liệu này chỉ nói về
report của convert, và đường dẫn của nó do engine quyết định, đi ra ngoài qua
`result.reportPath`.

Hai dạng **cùng một nguồn**: Markdown được render từ JSON, không được viết tay
song song. Nếu hai dạng lệch nhau, JSON là bản đúng và Markdown là bug.

Report được ghi **kể cả khi run thất bại** — một run hỏng vẫn phải để lại report
nói nó hỏng ở đâu (`architecture/pipeline.md:146`). Vì vậy `output` là trường
duy nhất được phép vắng mặt.

Đường dẫn trong report chia làm hai loại, và không được lẫn:

- `run.input.path` và `run.output.appPath` là **tuyệt đối**, vì chúng trỏ tới
  file trên máy người dùng và app cần mở được.
- Mọi `path` khác là **tương đối trong extension**, vì report có thể rời máy
  người dùng (ràng buộc C7 ở [../constraints.md](../constraints.md)).

---

## 3. Nội dung bắt buộc

Bảy mục. Thiếu một mục là report không hợp lệ, và app phải từ chối hiển thị nó
như một thành công.

1. **Mọi file đã đọc và mọi file đã sửa**, kèm số byte thay đổi. File đọc mà
   không sửa vẫn phải có mặt với `changed: false` — nó chứng minh engine đã thấy
   file đó.
2. **Mọi transform đã chạy**, kể cả transform không đổi gì, kèm file và mọi
   `Change` nó sinh ra. Transform bị huỷ phải ghi rõ post-condition nào trượt.
3. **Mọi permission bị nới hoặc bị bỏ.** Nới nguy hiểm hơn bỏ: nới nghĩa là
   extension có quyền mà tác giả không định cấp.
4. **Mọi degradation kèm trạng thái.** Dùng đúng bốn trạng thái của
   [compatibility-model.md](compatibility-model.md) mục 2: `supported`, `shimmed`,
   `degraded`, `blocked`. Một degradation chỉ có thể mang ba trạng thái sau —
   `supported` không phải degradation.
5. **Mọi mục `confidence: "inferred"` phải đánh dấu rõ là phỏng đoán.** Hai giá
   trị, không có thứ ba: `measured` (có fixture chạy được) và `inferred` (suy
   luận). Mức `inferred` phải hiện trong cả JSON lẫn Markdown, **bằng chữ**, không
   bằng màu và không bằng icon.
6. **Kết luận `convertible` kèm lý do.** Không phải boolean trần. `true` đi kèm
   số caveat; `false` đi kèm danh sách lý do chặn.
7. **Ba post-condition của mỗi transform**, mỗi cái một trong ba kết quả:
   `pass`, `fail`, `unavailable`. `unavailable` **không phải** `pass` — nó bắt
   buộc kèm một degradation, đúng quy tắc ở
   [transform-contract.md](transform-contract.md) §6.

---

## 4. Schema JSON

### 4.1 Hình dạng

```
Report
├── v: Int                        # contract version, khớp envelope
├── engine: { name, version }
├── run: { id, startedAt, durationMs, input, output? }
├── verdict: { convertible, caveatCount, reasons[] }
├── files[]: { path, read, changed, diffBytes }
├── transforms[]: { id, quirk?, status, confidence, files[], changes[],
│                   diffFraction, budgetFraction, diffBytes, postConditions }
├── issues[]: { severity, category, message, file?, line?, autoFixed, blocking }
├── permissions: { widened[], dropped[] }
├── degradations[]: { id, state, confidence, capability, symptom, files[],
│                     detail, userImpact, mitigation? }
├── postConditions: { parseCheck, idempotency, diffBudget }
└── unparsed[]: { path, reason, action }
```

Trường bắt buộc: tất cả, trừ `output`, `mitigation`, `quirk`, `file`, `line`.
Mảng rỗng hợp lệ và **phải có mặt** — `transforms: []` nói "không sửa gì", vắng
`transforms` nói "không biết", và hai điều đó khác nhau.

Ba từ vựng dễ lẫn, cố ý khác nhau. Mỗi cái do một tài liệu khác định nghĩa, và
report chỉ dùng lại nguyên văn:

| Field | Thuộc về | Giá trị | Nghĩa |
|---|---|---|---|
| `transforms[].status` | engine-contract §3.3 | `applied` \| `skipped` \| `degraded` \| `failed` | transform đã làm gì |
| `degradations[].state` | compatibility-model §2 | `shimmed` \| `degraded` \| `blocked` | tính năng còn lại bao nhiêu |
| `issues[].severity` | engine-contract §3.2 | `error` \| `warning` \| `info` | mức của một phát hiện |

`transforms[].id` là `TransformID` dạng chấm, ví dụ `mv3.service-worker`.
`transforms[].quirk` là `id` của bản ghi registry, nguyên văn, ví dụ
`webrequest-blocking-absent`. Hai id này khác nhau và không được trộn.

`changes[]` là `Change` của [transform-contract.md](transform-contract.md) §2:
`{ file, range: [start, end], before, after }`, `range` là byte offset trong
input. Report không tự nghĩ ra span — nó lấy đúng danh sách transform trả về.

### 4.2 Ví dụ đầy đủ

Extension MV2 dùng background page và `webRequest` blocking, convert thành công
kèm bốn caveat.

```json
{
  "v": 1,
  "engine": { "name": "vibeduck-engine", "version": "1.0.0" },
  "run": {
    "id": "01JC4Z9K2M7Q8R3T5V6W7X8Y9Z",
    "startedAt": "2026-11-19T09:41:02Z",
    "durationMs": 38412,
    "input": {
      "path": "/Users/example/Downloads/foo-2.4.1.crx",
      "kind": "crx",
      "chromeId": "abcdefghijklmnopabcdefghijklmnop",
      "version": "2.4.1",
      "manifestVersion": 2
    },
    "output": {
      "appPath": "/Users/example/Applications/Foo.app",
      "bundleId": "com.smithwinter.agentduck.foo",
      "signed": "team"
    }
  },
  "verdict": {
    "convertible": true,
    "caveatCount": 5,
    "reasons": [
      {
        "code": "degraded.webrequest_blocking",
        "confidence": "measured",
        "text": "Phần chặn request bằng webRequest không chạy trong Safari."
      },
      {
        "code": "degraded.background_state_loss",
        "confidence": "measured",
        "text": "Background page chạy thành service worker, nên state trong bộ nhớ mất khi Safari cho worker ngủ."
      },
      {
        "code": "degraded.native-messaging-call",
        "confidence": "measured",
        "text": "Extension dùng native messaging — Safari không hỗ trợ, các lời gọi sẽ bị bỏ qua."
      },
      {
        "code": "inferred.dynamic_rule_rewrite",
        "confidence": "inferred",
        "text": "Có thể còn rule động chưa chuyển được. Đây là phỏng đoán từ pattern trong background.js, chưa đo."
      },
      {
        "code": "degraded.parse_check_unavailable",
        "confidence": "measured",
        "text": "Một file quá lớn nên không kiểm được cú pháp sau khi sửa."
      }
    ]
  },
  "files": [
    { "path": "manifest.json", "read": true, "changed": true, "diffBytes": 96 },
    { "path": "background.js", "read": true, "changed": true, "diffBytes": 1052 },
    { "path": "content.js", "read": true, "changed": false, "diffBytes": 0 },
    { "path": "vendor/bundle.min.js", "read": true, "changed": false, "diffBytes": 0 }
  ],
  "transforms": [
    {
      "id": "mv3.service-worker",
      "quirk": "mv2-background-page",
      "status": "applied",
      "confidence": "measured",
      "files": ["manifest.json"],
      "changes": [
        {
          "file": "manifest.json",
          "range": [412, 450],
          "before": "\"page\": \"background.html\"",
          "after": "\"service_worker\": \"background.js\""
        }
      ],
      "diffFraction": 0.004,
      "budgetFraction": 0.05,
      "diffBytes": 38,
      "postConditions": { "parseCheck": "pass", "idempotency": "pass", "diffBudget": "pass" }
    },
    {
      "id": "mv3.permissions-split",
      "quirk": "mv3-permissions-split",
      "status": "applied",
      "confidence": "measured",
      "files": ["manifest.json"],
      "changes": [
        {
          "file": "manifest.json",
          "range": [188, 246],
          "before": "\"permissions\": [\"storage\", \"https://example.com/*\"]",
          "after": "\"permissions\": [\"storage\"], \"host_permissions\": [\"https://example.com/*\"]"
        }
      ],
      "diffFraction": 0.006,
      "budgetFraction": 0.05,
      "diffBytes": 58,
      "postConditions": { "parseCheck": "pass", "idempotency": "pass", "diffBudget": "pass" }
    },
    {
      "id": "api.webrequest-blocking",
      "quirk": "webrequest-blocking-absent",
      "status": "degraded",
      "confidence": "inferred",
      "files": ["background.js"],
      "changes": [
        {
          "file": "background.js",
          "range": [1204, 2016],
          "before": "chrome.webRequest.onBeforeRequest.addListener(block, {urls: [\"<all_urls>\"]}, [\"blocking\"]);",
          "after": "chrome.declarativeNetRequest.updateDynamicRules({addRules: STATIC_RULES});"
        }
      ],
      "diffFraction": 0.031,
      "budgetFraction": 0.05,
      "diffBytes": 1052,
      "postConditions": { "parseCheck": "pass", "idempotency": "pass", "diffBudget": "pass" }
    },
    {
      "id": "manifest.icons",
      "quirk": "icon-size-absent",
      "status": "skipped",
      "confidence": "measured",
      "files": ["manifest.json"],
      "changes": [],
      "diffFraction": 0,
      "budgetFraction": 0.05,
      "diffBytes": 0,
      "postConditions": { "parseCheck": "pass", "idempotency": "pass", "diffBudget": "pass" }
    }
  ],
  "issues": [
    {
      "severity": "warning",
      "category": "api",
      "message": "chrome.webRequest blocking has no Safari equivalent",
      "file": "background.js",
      "line": 41,
      "autoFixed": false,
      "blocking": false
    }
  ],
  "permissions": {
    "widened": [
      {
        "name": "host_permissions",
        "from": ["https://example.com/*"],
        "to": ["<all_urls>"],
        "confidence": "measured",
        "reason": "declarativeNetRequest cần khai báo host ở cấp manifest, không đặt theo rule được."
      }
    ],
    "dropped": [
      {
        "name": "webRequestBlocking",
        "confidence": "measured",
        "reason": "Safari không cung cấp webRequest blocking."
      }
    ]
  },
  "degradations": [
    {
      "id": "webrequest-blocking-absent",
      "state": "degraded",
      "confidence": "measured",
      "capability": "chrome.webRequest (blocking)",
      "symptom": "Extension cài được, icon hiện trong Safari, nhưng không chặn được request nào.",
      "files": ["background.js"],
      "detail": "Safari không có webRequest blocking. Content script và element hiding vẫn chạy; chỉ phần chặn request là không.",
      "userImpact": "Quảng cáo mà extension này chặn sẽ hiện lại.",
      "mitigation": "12 rule tĩnh đã chuyển sang declarativeNetRequest. 3 rule động cần người dùng xử lý tay."
    },
    {
      "id": "background-state-loss",
      "state": "degraded",
      "confidence": "measured",
      "capability": "background page state",
      "symptom": "Cấu hình tạm trong phiên có thể mất; cấu hình đã lưu vào storage thì không.",
      "files": ["background.js"],
      "detail": "Service worker bị Safari cho ngủ sau khoảng 30 giây không hoạt động, nên biến toàn cục mất giá trị.",
      "userImpact": "Thiết lập vừa đổi trong phiên có thể quay về mặc định."
    },
    {
      "id": "NATIVE_MESSAGING_CALL",
      "state": "degraded",
      "confidence": "measured",
      "capability": "quirk.native-messaging-call",
      "symptom": "1 native-messaging call site(s) redirected to stubs — Safari Web Extensions cannot reach third-party native hosts; the calls are no-ops",
      "files": ["background.js"],
      "detail": "NATIVE_MESSAGING_CALL_UNSUPPORTED: 1 native-messaging call site(s) redirected to stubs — Safari Web Extensions cannot reach third-party native hosts; the calls are no-ops",
      "userImpact": "Tính năng native messaging không hoạt động trong Safari; các lời gọi tới native host bên thứ ba bị bỏ qua (no-op)."
    },
    {
      "id": "dynamic-rules-unverified",
      "state": "degraded",
      "confidence": "inferred",
      "capability": "declarativeNetRequest dynamic rules",
      "symptom": "Chưa rõ. Cần người dùng thử tính năng chặn theo trang.",
      "files": ["background.js"],
      "detail": "Phỏng đoán: 3 rule được thêm lúc chạy có thể không tương đương sau khi chuyển. Chưa đo được vì cần chạy extension thật.",
      "userImpact": "Chưa xác định."
    },
    {
      "id": "parse-check-unavailable",
      "state": "degraded",
      "confidence": "measured",
      "capability": "kiểm chứng cú pháp",
      "symptom": "Không có gì bất thường thấy được, nhưng một file chưa được kiểm.",
      "files": ["vendor/bundle.min.js"],
      "detail": "File 4.1 MB, vượt ngưỡng 2 MB nên không đưa vào JavaScriptCore. File này không bị sửa, nhưng cũng không được xác nhận là còn parse được.",
      "userImpact": "Không quan sát được trực tiếp. Rủi ro nằm ở chỗ không có bằng chứng, không ở chỗ có lỗi."
    }
  ],
  "postConditions": {
    "parseCheck": {
      "passed": true,
      "engine": "JavaScriptCore",
      "checked": 2,
      "unavailable": [
        { "path": "vendor/bundle.min.js", "reason": "4.1 MB, vượt ngưỡng 2 MB" }
      ]
    },
    "idempotency": { "passed": true, "secondRunChanges": 0 },
    "diffBudget": { "passed": true, "filesOverBudget": [] }
  },
  "unparsed": [
    {
      "path": "vendor/bundle.min.js",
      "reason": "Vượt ngưỡng kích thước nên không đưa vào tokenizer",
      "action": "left untouched"
    }
  ]
}
```

Các con số byte trong ví dụ trên (`diffBytes`, `diffFraction`) là **minh hoạ**. Hai
trường đó nhất quán với nhau và với bất biến `diffFraction <= budgetFraction`,
nhưng không suy ra được từ chuỗi `before`/`after`: chuỗi đó chỉ là **span đã sửa**
của một file `background.js` khoảng 34 KB, không phải toàn bộ file. Đừng dùng ví dụ
này làm fixture — fixture phải được trích từ chính khối JSON này rồi kiểm bằng
test, và khi đó test kiểm bất biến, không kiểm con số.

### 4.3 Bất biến kiểm được

Mỗi dòng dưới đây là một assertion, không phải một lời khuyên. Test phải kiểm
chúng trên mọi fixture.

| Bất biến | Vì sao |
|---|---|
| `verdict.caveatCount == degradations.length` | Lệch là bug. App coi report không hợp lệ |
| `verdict.convertible == false` ⇒ `verdict.reasons` khác rỗng | Không có "thất bại không lý do" |
| `counts.degraded` (từ event `result`) `==` số degradation có `state == "degraded"` | Hai nguồn phải khớp; lệch thì app cảnh báo chứ không im lặng |
| Mọi `files[].changed == true` xuất hiện trong ít nhất một `transforms[].files[]` | Không có file bị sửa mà không có transform nhận |
| Mọi `transforms[].status == "failed"` có ít nhất một post-condition `"fail"` **và** một degradation tương ứng | Transform bị huỷ là một degradation, không phải im lặng (transform-contract §2) |
| Mọi post-condition `"unavailable"` có một degradation tương ứng | `unavailable` không được đọc thành `pass` (transform-contract §6) |
| `diffFraction <= budgetFraction` với mọi transform `status == "applied"` | Diff budget là điều kiện, không phải chỉ số trang trí |
| Mọi `degradations[].confidence == "inferred"` render ra chữ "phỏng đoán" | Ràng buộc C10, và quy tắc 1 của compatibility-model §5 |
| `postConditions` luôn có mặt, kể cả khi `passed: false` | `false` phải hiện, không được nuốt |
| `postConditions.parseCheck.checked + unavailable.length ==` số file JS đã đọc | `checked` đếm file **đã kiểm**, không đếm file đã đọc. Lệch nghĩa là có file lọt qua mà không ai kiểm và cũng không ai ghi là không kiểm |

---

## 5. Dạng Markdown

Render từ JSON, cùng thứ tự. Mẫu:

```markdown
# Foo 2.4.1 → Safari

**Convert được, kèm 4 caveat.**

- 4 transform đã chạy (1 không đổi gì)
- 1 permission bị nới, 1 bị bỏ
- 5 degradation: 5 degraded, 0 blocked
- 1 trong 5 degradation là **phỏng đoán**, chưa đo

## Thay đổi đã thực hiện

| Transform | File | Byte | Trạng thái | Độ tin cậy |
|---|---|---|---|---|
| mv3.service-worker | manifest.json | 412–450 | applied | đã đo |
| mv3.permissions-split | manifest.json | 188–246 | applied | đã đo |
| api.webrequest-blocking | background.js | 1204–2016 | degraded | **phỏng đoán** |
| manifest.icons | manifest.json | — | skipped | đã đo |

## Permission

**Bị nới:** `host_permissions` từ `https://example.com/*` thành `<all_urls>`.
declarativeNetRequest cần khai báo host ở cấp manifest.

**Bị bỏ:** `webRequestBlocking`. Safari không cung cấp.

## Degradation

### degraded — Chặn request
Extension cài được, icon hiện trong Safari, nhưng không chặn được request nào.
Safari không có webRequest blocking; content script và element hiding vẫn chạy.
*Bạn sẽ thấy:* quảng cáo mà extension này chặn sẽ hiện lại.

### degraded — State trong background
Service worker bị cho ngủ sau ~30 giây không hoạt động.
*Bạn sẽ thấy:* thiết lập vừa đổi trong phiên có thể quay về mặc định.

### degraded — Native messaging
Extension dùng native messaging nhưng Safari không thể kết nối tới native host bên thứ ba.
*Bạn sẽ thấy:* tính năng native messaging không hoạt động.

### degraded — Rule động (**phỏng đoán**)
Phỏng đoán: 3 rule thêm lúc chạy có thể không tương đương. Chưa đo được.

### degraded — Một file chưa được kiểm cú pháp
`vendor/bundle.min.js` nặng 4.1 MB nên không kiểm được. File không bị sửa, nhưng
cũng không được xác nhận là còn hợp lệ.

## Tự kiểm

- Parse check: đạt, 14 file (1 file không kiểm được vì quá lớn)
- Idempotency: đạt, chạy lần hai không đổi gì
- Diff budget: đạt, cao nhất 3.1% trên trần 5%
```

Quy tắc cho Markdown:

- Kết luận ở dòng đầu, không ở cuối.
- `inferred` luôn đi kèm chữ "phỏng đoán" in đậm. Không dùng màu, không dùng icon.
- Mỗi degradation có mục "Bạn sẽ thấy" — hệ quả quan sát được, không phải thuật ngữ.
- Không cắt bớt. Nếu dài, phân tầng bằng tiêu đề, không bằng cách bỏ mục.

---

## 6. Quy tắc hiển thị trong app

Đây là phần dễ làm sai nhất, vì phản xạ tự nhiên là rút gọn.

### 6.1 "Convert được kèm N caveat", không phải "Thất bại"

Hiện tại `Sources/Features/Main/MainCards.swift:491` (`FailedCard`) là trạng thái
duy nhất khi có vấn đề, và `:610` hiển thị `CopyText("main.failed.title")`. Với
engine mới, một run có degradation `degraded` **không** phải thất bại — nó là
thành công có điều kiện, và phải hiện như vậy.

| Tình huống | Hiện tại | Phải là |
|---|---|---|
| Không degradation | Delivered | Delivered |
| Có degradation, `convertible: true` | Failed | **"Convert được, kèm N caveat"** + nút xem chi tiết |
| `convertible: false` | Failed | "Không convert được" + lý do chặn cụ thể |
| Engine crash | Failed | "Engine dừng giữa chừng" + report một phần nếu có |

Lý do: rủi ro R-07 ở [../risk-register.md](../risk-register.md). Report trung
thực sẽ phơi ra nhiều degradation hơn một bản tóm tắt. Nếu mỗi degradation bị hiển thị
thành "thất bại", người dùng sẽ kết luận app tệ đi, trong khi tỉ lệ convert thành
công không đổi.

Một ngoại lệ đã có trong code phải giữ: content blocker dựng trên blocking
`webRequest` được convert và **không** cảnh báo trên card
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:8-12`). Ngoại lệ
này chỉ đụng tới card, không đụng tới report — report vẫn liệt kê nó như mọi
`degraded` khác.

### 6.2 Luôn có đường `--force`

Người dùng là người quyết định. Khi `convertible: false`, app vẫn phải cho họ
chạy tiếp bằng `--force`, với ba điều kiện:

- Nút ghi rõ hệ quả, không chỉ ghi "vẫn tiếp tục".
- Report của run `--force` ghi `forced: true` và giữ nguyên mọi lý do chặn.
- Không có `--force` nào bỏ qua report. Force bỏ qua *quyết định*, không bỏ qua
  *ghi chép*.

### 6.3 Phân tầng, không cắt bớt

Ba mức hiển thị, cùng một nguồn dữ liệu:

1. **Thẻ kết quả**: một dòng kết luận + số caveat.
2. **Bấm "Xem chi tiết"**: danh sách degradation theo trạng thái, mỗi mục một câu.
3. **"Copy Report"**: toàn bộ Markdown, không cắt.

Log hiển thị tại chỗ bị cắt: `Sources/Features/Shared/LogExcerpt.swift` đặt
`lineCount = 150`, và `FailedCard` dùng nó cho phần log của lần chạy lỗi (bản
đầy đủ vẫn nằm sau Copy Log). Với report, con số đó không được áp dụng — report
không phải log.

### 6.4 Lưu lại, không chỉ hiển thị

`Sources/Core/ConversionStats.swift:47` (`failureKind`) và `:50`
(`compatibility`) đã có chỗ cho dữ liệu có cấu trúc. Report bổ sung hai trường
cùng tinh thần: `caveatCount` và `degradationStates`. Nhờ vậy đo được riêng
"convert thành công" và "convert thành công không caveat" — đúng phép đo mà
R-07 cần.

---

## Cách kiểm chứng tài liệu này còn đúng

Report là thứ dễ trôi nhất, vì nó là văn bản. Kiểm bằng test, không bằng đọc.

Chưa có test nào trong danh sách dưới đây; chúng là điều kiện để §3-§6 có hiệu
lực, không phải mô tả hiện trạng.

```bash
# 1. Ví dụ JSON ở mục 4.2 là JSON hợp lệ và thoả bất biến quan trọng nhất
#    (fixture phải được trích từ chính khối JSON này, không chép tay)
awk '/^```json$/{f=1;next} /^```$/{if(f){f=0}} f' docs/specs/report-format.md \
  | jq -e '.verdict.caveatCount == (.degradations|length)'
awk '/^```json$/{f=1;next} /^```$/{if(f){f=0}} f' docs/specs/report-format.md \
  | jq -e '[.transforms[]|select(.status=="applied")|.diffFraction <= .budgetFraction] | all'

# 2. Test về report tồn tại và xanh
grep -rn "ReportCompletenessTests\|ReportSchemaTests" Tests/
bash scripts/test.sh

# 3. Bất biến caveatCount được kiểm trong code, không chỉ trong tài liệu
grep -rn "caveatCount" Sources/ Tests/

# 4. Ba post-condition có mặt trong code và có test
grep -rn "parseCheck\|idempotency\|diffBudget" Sources/ Tests/

# 5. Không còn parse text tiếng Anh để suy ra kết quả
grep -n "static func detect" Sources/ConvertPhase.swift
grep -n 'hasPrefix("✗")' Sources/Conversion/ConversionPipeline.swift
grep -n 'hasPrefix("• \["' Sources/Features/CompatibilityCheck/CompatibilityCheck.swift
#   Ba lệnh trên phải trả về rỗng sau khi engine mới lên

# 6. App hiển thị "kèm caveat", không phải "thất bại", khi convertible: true
grep -rn "main.failed.title" Sources/Features/Main/MainCards.swift
grep -rn "caveat" Sources/Features/Main/ Sources/Features/Shared/

# 7. Report không bị cắt khi copy
grep -n "lineCount" Sources/Features/Shared/LogExcerpt.swift
#   LogExcerpt chỉ được dùng cho log, không được dùng cho report

# 8. Report được ghi kể cả khi run thất bại
grep -rn "reportPath" Sources/ Tests/
```

Phép kiểm quan trọng nhất không phải grep mà là chạy corpus thật rồi đọc report
bằng mắt: nếu đọc xong vẫn không biết extension đã bị sửa gì và hỏng chỗ nào, thì
report sai, kể cả khi mọi test xanh.
