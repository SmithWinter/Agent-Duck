# ADR 0004 — JavaScriptCore chỉ để validate, không để parse

- Trạng thái: đã chốt
- Ngày: 2026-11-19
- Liên quan: [0001](0001-native-engine.md), [0002](0002-swift-over-rust.md), [0003](0003-subprocess-boundary.md)

## Bối cảnh

Engine phải sửa JavaScript của extension: đổi lời gọi `chrome.*`, vá tham chiếu
manifest, chèn shim. Để sửa đúng, nó cần biết **span** — vị trí byte của đoạn
cần thay — chứ không chỉ biết file có hợp lệ hay không.

Có hai việc khác nhau và ADR này tách chúng ra:

1. **Tìm span** để sửa. Cần hiểu cấu trúc file ở mức đủ để không sửa vào giữa
   một string literal hay một comment.
2. **Kiểm tra kết quả còn hợp lệ.** Sau khi sửa, file phải còn parse được.

Cám dỗ là dùng một parser JavaScript thật cho cả hai. Nhưng:

- **Không bundle acorn.** Acorn là JavaScript; bundle nó nghĩa là bundle một JS
  runtime — đúng thứ [0001](0001-native-engine.md) đang xoá bỏ.
- **JavaScriptCore có sẵn, 0 MB.** Đây là framework hệ thống trên macOS. Hiện
  repo chưa import nó ở đâu (`grep -rn "JavaScriptCore" Sources/` rỗng), nên nó
  là dependency mới nhưng không phải byte mới trong bundle.
- **JSC không cho AST.** Đây là giới hạn quyết định. API công khai của
  JavaScriptCore là `JSContext` / `JSValue` / `JSStringRef` và bản C
  `JSGlobalContextRef`. Nó cho bạn **chạy** script và bắt exception. Nó không
  cho bạn cây cú pháp. Không có `ASTNode`, không có visitor, không có span.
  Muốn AST từ JSC phải dùng private API — không ổn định giữa các bản macOS và
  không dùng được trong app phát hành.

Vậy JSC không giải được việc 1. Nó chỉ giải được việc 2, và giải rất tốt: JSC
chính là engine JavaScript của WebKit, tức là **cùng bộ parser với Safari**.
Một file parse được trong JSC là file Safari sẽ chấp nhận, ở mức cú pháp.

## Quyết định

**Tokenizer tự viết bằng Swift để tìm span. JavaScriptCore chỉ dùng để kiểm tra
kết quả còn parse được.**

- Tokenizer là code của mình, trong engine, không phụ thuộc thư viện ngoài.
- JSC được gọi qua `JSCheckScriptSyntax` — API C công khai **parse mà không
  chạy**. Đây là điểm quan trọng: không dùng `evaluateScript`, vì evaluate sẽ
  thực thi code của extension, gây side effect và có thể treo.
- Không bundle acorn, không cần JS parser ngoài.
- Parse check là **một trong ba** post-condition bắt buộc của mỗi transform
  (parse check, idempotency, diff budget). Không phải post-condition duy nhất.

## Hệ quả

**Được:**

- 0 MB thêm vào bundle. JSC là framework hệ thống.
- Parse check trung thực với Safari: cùng parser family.
- Tokenizer chỉ cần mức hiểu đủ cho span, không cần AST đầy đủ — phạm vi nhỏ
  hơn nhiều so với viết một parser.
- Không có dependency JavaScript nào trong engine.

**Mất / giới hạn phải nói rõ:**

- **Parse check không bắt lỗi ngữ nghĩa.** Đây là giới hạn lớn nhất và phải ghi
  trong tài liệu, không được giấu. `var x = 1; x.foo()` parse hoàn hảo và ném
  lỗi khi chạy. `chrome.storage.sync.get()` parse hoàn hảo và trả `undefined`
  nếu shim không được chèn. Parse check nói "file này là JavaScript hợp lệ",
  không nói "extension này chạy được". Vì vậy nó không thể là post-condition duy
  nhất, và report phải nói rõ nó đã kiểm cái gì.
- **Tokenizer phải xử lý đúng các ca khó của JavaScript.** Cụ thể: string
  literal với escape, template literal lồng nhau, regex literal so với phép
  chia (`/` là hai nghĩa tuỳ ngữ cảnh), comment dòng và comment khối, và ASI.
  Đây là nơi tokenizer tự viết sẽ sai, và sai ở đây nghĩa là sửa vào giữa một
  string — hỏng file theo cách parse check **không** bắt được nếu kết quả vẫn
  là cú pháp hợp lệ.
- **Không có type information.** Không biết `chrome` là object gì. Tokenizer chỉ
  thấy token.
- **JSC là dependency của macOS, không phải của mình.** Nếu Apple đổi hành vi
  parse (hiếm nhưng có, theo chuẩn ECMAScript), parse check đổi theo. Đó là
  điều mong muốn — nhưng là điều phải biết.

## Phương án đã cân nhắc và loại

| Phương án | Vì sao loại |
|---|---|
| Bundle acorn (hoặc esprima, meriyah) | Là JavaScript, nên cần một JS runtime để chạy — đúng thứ [0001](0001-native-engine.md) xoá. Nếu port sang Swift thì thành viết parser, không còn là "dùng acorn". |
| Dùng JSC để lấy AST qua private API | Private API, không ổn định giữa các bản macOS, không dùng được trong app phát hành. |
| Viết parser JavaScript đầy đủ bằng Swift | Đúng nhưng quá lớn cho nhu cầu. Cần AST đầy đủ chỉ khi cần phân tích ngữ nghĩa; ở đây chỉ cần span. Tokenizer là tập con đủ dùng. |
| Dùng `evaluateScript` để kiểm tra thay vì `JSCheckScriptSyntax` | Chạy code của extension: side effect, có thể treo, có thể gọi API không tồn tại. `JSCheckScriptSyntax` parse mà không chạy, đúng nhu cầu. |
| Không kiểm tra gì, tin vào tokenizer | Không có post-condition nào bắt lỗi tokenizer. Đây chính là kiểu im lặng mà [0001](0001-native-engine.md) cấm. |
| Rust + `oxc` (parser thật, có AST) | Đây là lựa chọn đúng nếu tokenizer Swift không đủ tốt. Xem điều kiện B ở [0002](0002-swift-over-rust.md). |

## Cách kiểm chứng quyết định này còn đúng

**1. JSC vẫn là 0 MB và vẫn được dùng đúng API:**

```bash
# Kỳ vọng: JavaScriptCore xuất hiện, không có JS engine nào khác phải bundle
otool -L ".release/<bản mới>/stage/Agent Duck.app/Contents/Resources/<engine-binary>" | grep -i javascript
# Kỳ vọng: rỗng — không có acorn, không có quickjs, không có v8
find ".release/<bản mới>/stage/Agent Duck.app" -iname "*acorn*" -o -iname "*quickjs*" -o -iname "*v8*"
```

**2. Chỉ parse, không chạy — test bắt buộc phải tồn tại:**

Test phải chứng minh `JSCheckScriptSyntax` được dùng chứ không phải
`evaluateScript`. Cách kiểm: đưa vào một file JS có side effect quan sát được
(ví dụ `throw new Error("chạy rồi")` ở top level, hoặc ghi ra một file), chạy
parse check, và assert rằng **không có** side effect nào xảy ra và kết quả là
"hợp lệ".

```bash
bash scripts/test.sh
```

**3. Giới hạn ngữ nghĩa được ghi nhận, không bị che:**

Test phải có một ca **cố ý** cho thấy parse check chấp nhận code sai nghĩa:

```swift
// Kỳ vọng: parse check trả "hợp lệ" cho đoạn này.
// Nếu test này bị xoá, tài liệu đang ngầm hiểu parse check mạnh hơn thực tế.
XCTAssertTrue(parseCheck("var x = 1; x.foo()"))
```

**4. Tokenizer xử lý đúng các ca khó:**

Test phải có, cho mỗi ca, một input và một span kỳ vọng:

- string có escape: `"a\"b"` — span không được cắt ở dấu `"` bên trong
- template literal lồng: `` `a${`b${c}`}d` ``
- regex so với chia: `a / b` và `/re/g` — hai kết quả token khác nhau
- comment: `// chrome.x` và `/* chrome.x */` — không được sửa bên trong

```bash
grep -rn "template\|regex\|comment" Tests/ | grep -i token
```

Nếu không có test cho bốn ca này, tokenizer chưa được kiểm chứng ở đúng chỗ nó
sẽ sai.

**5. Ba post-condition đều chạy, không chỉ parse check:**

```bash
# Kỳ vọng: mỗi transform có ba assert, không phải một
grep -rn "idempot\|diffBudget\|parseCheck" Sources/Engine/ 2>/dev/null
```

Nếu chỉ thấy `parseCheck`, quyết định "ba post-condition" đang bị vi phạm.
