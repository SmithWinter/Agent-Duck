# Hợp đồng Transform

Một transform được phép sửa source của extension khi nào, và phải chứng minh gì
trước khi byte của nó được ghi xuống đĩa.

Phạm vi: engine native (`Engine/Sources/EngineCore/`). App không link tới bất kỳ
type nào ở đây — nó chỉ đọc report qua JSONL
([../specs/engine-contract.md](../specs/engine-contract.md)). Vị trí stage transform trong
tám stage ở [../architecture/pipeline.md](../architecture/pipeline.md#stage-5--transform);
ranh giới app/engine ở [../architecture/overview.md](../architecture/overview.md).

---

## 1. Vấn đề: engine cũ sửa source bằng regex và không kiểm lại

Engine hiện tại (Viaduct 1.18.0, `Resources/engine/dist/`) sửa source extension
bằng cách thay chuỗi. `input/stage.js` export 16 hàm, **14 hàm trong đó ghi lại
file**:

| Hàm | Dòng |
|---|---|
| `guardLocaleTailMessage` | `input/stage.js:172` |
| `stripDanglingSourcemaps` | `input/stage.js:243` |
| `inlineImmutableEnums` | `input/stage.js:295` |
| `rewriteChromeSchemeLiterals` | `input/stage.js:349` |
| `rewriteNativeMessagingCalls` | `input/stage.js:377` |
| `rewriteExtensionIdPlaceholderUrls` | `input/stage.js:410` |
| `rewriteRuntimeIdUrlMatchers` | `input/stage.js:449` |
| `guardAncestorOriginsAccess` | `input/stage.js:525` |
| `guardGeckoSettingsAccess` | `input/stage.js:579` |
| `rewriteExtensionOriginFromRuntimeId` | `input/stage.js:638` |
| `idempotentContentScriptGlobals` | `input/stage.js:692` |
| `guardContentScriptReruns` | `input/stage.js:744` |
| `rewriteSelfPageExtensionUrls` | `input/stage.js:798` |
| `rewriteBackgroundContextChecks` | `input/stage.js:862` |

Mẫu chung, lấy `rewriteChromeSchemeLiterals` (`input/stage.js:349`):

```js
const next = content.replace(CHROME_SCHEME_RE, "safari-web-extension:");
writeFileSync(file, next, "utf-8");
```

Không có bước nào kiểm `next` còn là JavaScript hợp lệ. Trong toàn bộ `dist/`
không có `acorn`, `node:vm`, `compileFunction` hay bất kỳ lời gọi parse nào —
chỉ có comment nhắc tới `SyntaxError` để giải thích vì sao một regex được viết
theo cách nào đó (`input/stage.js:293`, `input/stage.js:498`).

Thành công được báo bằng **số file đã ghi**, không bằng tính đúng của kết quả:
`convert.js:146`, `convert.js:184`, `convert.js:192`, `convert.js:262`. Nghĩa
là engine ghi byte, đếm file, in `ok(…)`, và tuyên bố thắng.

Chính comment của engine ghi lại failure mode này (`input/stage.js:498`):

> a `)`/`]` in the class lets the match START mid-expression … and the `|| ""`
> wrap then emits unbalanced `foo((…))` — a SyntaxError that kills the whole file.

Đó là một lỗi cú pháp mà engine biết có thể xảy ra, được ghi lại bằng comment, và
không có gì chặn nó ngoài việc tác giả viết đúng regex.

Phía app không có kênh nào để phát hiện. App suy ra phase bằng cách tìm chuỗi
tiếng Anh trong output (`Sources/ConvertPhase.swift:65`) và suy ra lỗi bằng tiền
tố `✗` (`Sources/Conversion/ConversionPipeline.swift:173`). Một file `.js` hỏng
cú pháp không tạo ra dòng `✗` nào: extension cài xong, mở lên trắng, và app báo
thành công.

## 2. Transform là gì

Một transform là một hàm thuần trên nội dung một file. Nó không đọc đĩa, không
ghi đĩa, không giữ state. Nó trả về nội dung mới **và** danh sách `Change` — mọi
span đã đổi, kèm lý do. Report lấy từ danh sách đó, và diff budget đo từ đó
([../specs/report-format.md](../specs/report-format.md)).

```swift
/// Một thay đổi có thể kiểm chứng trên một file của extension đã stage.
/// `apply` là hàm thuần: không I/O, không state, không phụ thuộc thứ tự gọi.
protocol Transform: Sendable {
    var id: TransformID { get }

    /// Ngôn ngữ transform này xử lý được. Rỗng thì nó không chạy ở đâu cả.
    var languages: Set<ScriptLanguage> { get }

    /// Lọc thô theo đuôi file và sự kiện manifest, không đọc nội dung. Dùng để
    /// dựng `plan` mà không phải mở từng file.
    func mayApply(to path: String, language: ScriptLanguage, facts: ManifestFacts) -> Bool

    /// Chỉ những file mà transform này có việc. False thì runner bỏ qua,
    /// không gọi `apply`, và report ghi "không áp dụng".
    func appliesWhen(_ input: TransformInput) -> Bool

    func apply(_ input: TransformInput) throws -> TransformOutput

    /// Bắt buộc đủ ba. Registry từ chối transform thiếu (xem §6).
    var postConditions: [PostCondition] { get }
}

struct TransformID: RawRepresentable, Hashable, Sendable {
    let rawValue: String   // "mv3.service-worker", "quirk.safari-ancestor-origins"
}

struct TransformInput: Sendable {
    /// Đường dẫn tương đối trong staged root; cũng là khoá trong report.
    let path: String
    let bytes: [UInt8]
    let language: ScriptLanguage        // .javascript, .module, .css, .html, .json
    /// Sự kiện manifest mà transform được phép đọc: content_scripts, world,
    /// matches, background.type. Không phải cả manifest — chỉ phần đã chuẩn hoá.
    let facts: ManifestFacts
}

struct TransformOutput: Sendable {
    let bytes: [UInt8]
    let changes: [Change]
    /// Những chỗ phép sửa này không kiểm được. Rỗng nghĩa là đã kiểm hết.
    /// Không rỗng **không** phải lỗi, nhưng cũng không phải pass — report phải
    /// ghi ra (xem §3.1).
    let degradations: [Degradation]
}

struct Change: Sendable, Equatable {
    let file: String
    let range: Range<Int>   // byte offset trong input
    let before: String
    let after: String
    let transform: TransformID
    let quirk: QuirkID?     // bản ghi trong registry đã kích hoạt nó
}

enum PostCondition: Sendable, Equatable {
    case parses(ScriptLanguage)
    case idempotent
    case diffBudget(fraction: Double)
}
```

Runner là nơi duy nhất biết cả ba post-condition, và là nơi duy nhất **không**
được ghi đĩa:

```swift
struct TransformRunner {
    /// Trả về output đã qua đủ ba post-condition, hoặc ném lỗi.
    /// Không có quyền ghi file — chữ ký hàm không nhận URL.
    ///
    /// `quirkBudget` là ngân sách quirk khai; bỏ trống thì runner tự tra registry.
    /// Ngân sách thực thi là `max(fraction × kích thước file, quirkBudget)` —
    /// xem §3.3.
    func run(
        _ transform: some Transform,
        on input: TransformInput,
        quirkBudget: Int? = nil
    ) throws -> TransformOutput
}

enum TransformRejection: Error, Equatable {
    case doesNotParse(path: String, offset: Int)
    case notIdempotent(path: String, secondPassChanges: Int)
    /// `changed` và `budget` đi kèm để thông điệp `TRANSFORM_BUDGET_EXCEEDED`
    /// điền được mà không phải tính lại.
    case diffBudgetExceeded(path: String, fraction: Double, changed: Int, budget: Int)
}
```

Đây là điều kiện **cấu trúc** cho quy tắc "không parse được thì TỪ CHỐI GHI",
không phải một lời hứa trong tài liệu: `TransformRunner.run` không có tham số
đường dẫn để ghi, nên nó không thể ghi. Người gọi chỉ ghi khi `run` trả về. Trượt
post-condition thì transform đó bị huỷ, file giữ nguyên byte cũ, và một
`Degradation` được ghi vào report — không phải `error`, trừ khi không còn
transform nào chạy được
([../architecture/pipeline.md](../architecture/pipeline.md#stage-5--transform)).

**Hai edit chồng lên nhau là contract violation, không phải degradation.** Một
transform dựng output qua `EditList`, và `EditList` từ chối áp nếu hai edit giành
cùng một byte. Bỏ qua edit thứ hai sẽ ship một extension thiếu đúng phép sửa đó
trong khi run báo thành công — đúng cái thất bại mà engine này tồn tại để chặn.
Nên nó ném `TransformContractViolation.overlappingEdits` và run dừng. Hai
transform chồng nhau là bug ở `plan`; một transform tự chồng là bug ở transform.
Cả hai đều là "sửa code", không phải "extension này có tính chất lạ".

## 3. Ba post-condition bắt buộc

### 3.1 Parse check — bắt lỗi cú pháp

Kết quả phải parse được. Không parse được thì transform bị huỷ và không byte nào
được ghi.

Bắt được gì: mọi trường hợp một span sinh ra không khớp cú pháp. Ví dụ đúng loại
lỗi engine cũ tự mô tả: `inlineImmutableEnums` khớp `chrome.scripting.ExecutionWorld.ISOLATED`
nhưng nếu regex bắt đầu từ `chrome` trong `self.chrome.scripting…` thì kết quả là
`self."ISOLATED"` — một `SyntaxError` (`input/stage.js:290-293`). Cùng loại:
`guardAncestorOriginsAccess` bọc `(expr || "")` quanh một biểu thức mà nó cắt
sai chỗ, sinh ra `foo((…))` mất cân bằng ngoặc (`input/stage.js:498`).

Cách kiểm: `JSCheckScriptSyntax` của JavaScriptCore — API C công khai parse mà
không chạy, nên code của extension không được thực thi trong tiến trình engine.

**ES module.** Không có API JavaScriptCore công khai nào parse cú pháp module mà
không chạy nó, và `JSCheckScriptSyntax` từ chối `import`/`export` thẳng thừng.
Nhưng **không transform nào trong engine chạm vào một khai báo module** — chúng
sửa idiom `chrome.*` bên trong biểu thức. Nên khai báo được thay bằng dấu cách
cùng độ dài, rồi phần còn lại parse như script. Đó đúng là vùng mà một phép sửa
có thể làm hỏng.

Thay bằng dấu cách cùng độ dài, không phải xoá: mọi byte offset trong kết quả vẫn
là offset trong bản gốc, nên một lỗi được báo vẫn trỏ đúng byte.

`import.meta` là cú pháp **biểu thức** chỉ hợp lệ trong module, không phải khai
báo, nên nó sống sót qua phép thay khai báo và script parse từ chối cả file — cùng
một thất bại giả, lần này trên một file hoàn toàn đúng (SFDC Police 1.1.20,
`assets/salesforce-urls.*.js`: `function f(e){return import.meta.resolve?…}`). Nó
được thay trước, ở mọi độ sâu, bằng `globalThis ` — đúng 11 byte như `import.meta`,
nên offset không đổi, và một member access phía sau (`globalThis .resolve`) vẫn
parse được.

Dạng duy nhất không xử lý được là `export default function () {}` và
`export default class {}` ẩn danh — payload của chúng chỉ hợp lệ như một khai báo.
Những file đó ghi `PARSE_CHECK_UNAVAILABLE` như một degradation, không được báo
pass và cũng không được báo fail (§6, và C10 ở
[../constraints.md](../constraints.md)).

Giới hạn còn lại: `await` ở top level cũng chỉ hợp lệ trong module, nên một bundle
dùng nó sẽ bị báo sai theo đúng cách này. Chưa gặp file thật nào như vậy; khi gặp,
cách xử lý phải giữ được offset chứ không được bỏ qua parse check.

**Byte NUL.** `JSCheckScriptSyntax` nhận nguồn dưới dạng chuỗi C, kết thúc ở byte
NUL đầu tiên, nên một file chứa NUL chỉ được parse tới đó — lỗi cú pháp phía sau
sẽ trả về pass giả. Nguồn chứa `0x00` vì vậy bị từ chối thẳng với offset của byte
đó và thông điệp `source contains a NUL byte`; đây là fail-closed, không phải
`PARSE_CHECK_UNAVAILABLE`.

Nhận diện module phải theo **nội dung**, không theo đuôi file: một `.js` có
`import`/`export` ở top level là module, và nếu đọc nó như script cổ điển thì
`JSCheckScriptSyntax` từ chối **mọi** phép sửa hợp lệ trên đó — biến một
degradation trung thực thành một thất bại giả, và chặn mọi extension hiện đại.
`ScriptLanguage.detect(path:bytes:)` làm việc đó; `import(` động và `obj.import`
không tính.

**CSS.** Không có parser CSS ở đây, nhưng một phép sửa vẫn phá được cấu trúc của
stylesheet: một `{`, `(`, `[`, dấu nháy hay comment không cân bằng làm trình duyệt
bỏ phần còn lại của file, im lặng. `ParseCheck.checkCSS` kiểm đúng chuyện đó —
ngoặc, chuỗi và comment cân bằng, bỏ qua nội dung chuỗi và comment.

**HTML.** Không có parser, và một phép đếm thẻ cân bằng không phải parser: nó sẽ
cho qua một tài liệu sai cấu trúc và đánh trượt một tài liệu đúng. Nên HTML ghi
`PARSE_CHECK_UNAVAILABLE`. Đây là ngôn ngữ duy nhất còn lại ở trạng thái đó.

### 3.2 Idempotency — bắt pattern khớp vào chính output của nó

Chạy transform lần hai trên kết quả của lần một phải không đổi gì: `changes`
rỗng, `bytes` giống hệt.

Bắt được gì: pattern tự khớp lại. Engine cũ phải tự chống lỗi này bằng tay ở
từng chỗ, và mỗi chỗ là một cơ hội quên. `guardGeckoSettingsAccess` cần `(?!\?)`
để không biến `bss.gecko?.update_url` thành `bss.gecko??.update_url` ở lần chạy
thứ hai (`input/stage.js:577`). `guardContentScriptReruns` cần hẳn một phép kiểm
`content.includes(RERUN_GUARD_KEY)` để không chèn guard hai lần
(`input/stage.js:764`). Hai kiểu chống khác nhau, không kiểu nào được kiểm bởi
máy.

Idempotency quan trọng vì hai lần chạy là chuyện có thật, không phải giả định:
người dùng convert lại cùng một extension, và hai transform trong cùng `Plan` có
thể chồng span lên nhau.

### 3.3 Diff budget — bắt regex ăn sai chỗ

Tỉ lệ byte nằm trong các span bị sửa không được vượt ngưỡng transform khai báo.
Mặc định và trần là **5%**. Transform cần hơn 5% thì phải tách thành nhiều
transform nhỏ hơn, không được nâng ngưỡng.

Đo bằng `tổng độ dài các span trong changes / số byte gốc`, không phải net size
delta: thay 100 byte bằng 100 byte khác có net delta bằng 0 và vẫn là một thảm
hoạ.

**Ngân sách của quirk là sàn, không phải trần.** Ngân sách thực thi là
`max(fraction × kích thước file, budgetBytes của quirk)`. Lý do: 5% của một file
26 byte là 1 byte, sẽ từ chối mọi phép sửa hợp lệ — một fixture 26 byte với một
phép thay 40 byte là 150%. Trên file lớn thì tỉ lệ lấn át và sàn thành vô nghĩa,
nên quy tắc 5% vẫn giữ nguyên tác dụng ở đúng chỗ nó cần. Trần 5% vẫn do registry
ép trên `fraction` mà transform khai trong `postConditions`; `budgetBytes` của
quirk là một khoản tuyệt đối riêng, không đi qua phép kiểm đó.

Bắt được gì: trường hợp parse check cho pass nhưng kết quả sai về nghĩa.
`TOPLEVEL_LEXICAL_RE = /^(const|let)([ \t]+[$A-Za-z_])/gm` (`input/stage.js:691`)
chỉ khớp ở cột 0, nên nó bỏ qua `const` trong hàm và bỏ qua bundle đã minify. Nếu
mất neo `^`, một bundle minify một dòng vài megabyte sẽ bị demote **mọi** `const`
— file vẫn parse hoàn hảo, và nghĩa đã đổi toàn bộ. Parse check không thấy gì;
diff budget thấy ngay.

Cùng loại: `CHROME_SCHEME_RE` chạy trên một file mà phần lớn nội dung là bảng dữ
liệu URL.

## 4. Giới hạn của parse check

Parse check chỉ chứng minh chuỗi byte là một chương trình hợp lệ. Nó không biết
chương trình đó có còn làm đúng việc cũ. Ba ví dụ, cả ba đều lấy từ chính engine
cũ:

**Sửa vào trong template literal.** `rewriteChromeSchemeLiterals` cố ý bỏ qua
`chrome-extension://<id>/…` vì đó thường là OAuth `redirect_uri` đã đăng ký với
provider (`input/stage.js:339-346`). Nếu một transform thay scheme trong template
literal đó, kết quả vẫn parse hoàn hảo — và đăng nhập hỏng, với thông báo
"Redirect URI … is not supported by client" từ phía provider, không phải từ app.

**Sửa vào trong string literal.** `guardAncestorOriginsAccess` bọc `(expr || "")`.
Nếu `expr` nằm trong `${…}` của một template literal, `(x || "")` vẫn là cú pháp
hợp lệ, nhưng chuỗi sinh ra đã khác.

**Sửa vào text của template.** Demote `const` → `var` bên trong phần text của một
template literal: parse được, nhưng chuỗi mà extension đem so sánh đã đổi.

Cả ba đều là lỗi ngữ nghĩa, và không có post-condition nào trong ba cái ở §3 phát
hiện được một mình. Cách giảm, ba lớp, theo thứ tự quan trọng:

1. **Tokenizer đúng.** Span chỉ được sinh ra khi tokenizer đã phân loại vị trí đó
   là code, không phải string, template, regex hay comment
   ([../architecture/overview.md](../architecture/overview.md)). Đây là lớp
   chính. Parse check chỉ là lưới an toàn cho trường hợp tokenizer sai.
2. **Diff budget.** Chặn hậu quả hàng loạt khi tokenizer sai ở một idiom phổ
   biến.
3. **Fixture.** Mỗi quirk có một cặp `before`/`after` trong
   `Engine/Tests/Fixtures/transforms/<quirk-id>/`, cộng một fixture **âm**:
   file chứa đúng idiom đó nhưng nằm trong string hoặc template, mà transform
   phải trả về nguyên vẹn. Fixture âm là fixture quan trọng hơn: một transform
   chỉ đúng khi nó không sửa file mà nó không được sửa.

## 5. Bảy nguồn sửa bất khả kháng

Đây là những chỗ **buộc** phải sửa source, vì không thể patch ở runtime. Mỗi mục
gồm hiện tượng, vì sao runtime không làm được, và cách sửa.

Các trích dẫn `input/stage.js` dưới đây là bằng chứng về **hành vi engine cũ** và
các failure mode của nó, không phải đặc tả để port. Theo C3
([../constraints.md](../constraints.md)), engine mới viết từ hành vi quan sát được
của extension đầu ra; cột "cách sửa" mô tả **hình dạng output phải có**, không
mô tả thuật toán của engine cũ.

### 5.1 `chrome.runtime.id` dùng dựng URL hoặc origin

**Hiện tượng.** Bundle nhận ra trang của chính nó bằng cách dựng lại origin từ
`runtime.id` rồi so với `new URL(sender.url).origin`. Trên Safari `runtime.id` là
bundle id của app-extension (`com.viaduct.MetaMask.Extension (V8K8L3ZSD5)`) còn
host của trang là UUID mỗi máy một khác, nên phép so luôn sai. MetaMask: popup
nhận ping nhưng không bao giờ nhận `BACKGROUND_INITIALIZED`, chờ 16 giây rồi báo
"Background initialization timeout" (`input/stage.js:596-620`). Dạng `RegExp` của
cùng idiom (`new RegExp(runtime.id + "/src/popup.html")`) làm port của popup
không được route (`input/stage.js:448`).

**Vì sao không runtime.** `runtime.id` là exotic slot bị đóng băng; shim không
ghi đè được (`input/stage.js:605-606`).

**Cách sửa.** Thay biểu thức origin bằng `new URL(ns.runtime.getURL("/")).origin`
— `new URL()` lowercase host cả hai vế nên cũng xử lý luôn lệch case của UUID.
Với dạng `RegExp`, bỏ tiền tố `runtime.id +` để matcher không phụ thuộc host.
Chỉ sửa khi literal là **origin thuần**: không có gì sau phần nội suy, vì URL có
path thường là token gắn với server.

### 5.2 `chrome.scripting.ExecutionWorld` / `RegistrationWorld`

**Hiện tượng.** Bundle đọc `chrome.scripting.ExecutionWorld.ISOLATED` và nhận
`undefined.ISOLATED` → `TypeError` làm hỏng cả lời gọi (Bitwarden:
`undefined is not an object (evaluating 'chrome.scripting.ExecutionWorld.ISOLATED')`)
(`input/stage.js:270-278`).

**Vì sao không runtime.** `chrome.scripting` là exotic host slot **immutable**:
`assign`, `defineProperty` đều im lặng không làm gì, `delete` thì slot native
xuất hiện lại (`input/stage.js:272-276`).

**Cách sửa.** Inline member thành string literal của nó. Hai enum này có
`value === member`, nên chỉ cần allowlist `ISOLATED`/`MAIN`; member lạ để nguyên.
Nếu một enum tương lai có `value !== name` thì phải chuyển sang bảng name→value.

### 5.3 Literal `chrome-extension:` trong string

**Hiện tượng.** Bundle hardcode scheme của trang mình trong bảng dữ liệu và trong
phép kiểm tiền tố: `INTERNAL_PAGE_PROTOCOLS: ["chrome-extension:"]`,
`sender.url.startsWith("chrome-extension://")`. Trên Safari mọi trang extension là
`safari-web-extension://`, nên mọi phép kiểm này trả false. Thiệt hại im lặng và
mang tính cấu trúc: dispatcher nào gate RPC của popup/options sau câu hỏi "sender
có phải trang của tôi không" sẽ từ chối tất cả, và trang chờ reply render ra
trắng (Tampermonkey: action popup trắng) (`input/stage.js:318-330`).

**Vì sao không runtime.** Đó là string literal trong data của bundle. Không có API
nào chặn được một phép so sánh chuỗi.

**Cách sửa.** Ba hình dạng, ba cách:
- Token scheme trong string → `safari-web-extension:`, **trừ** URL có host cụ thể
  (`chrome-extension://<id>/…`, id literal hoặc nội suy) vì đó thường là
  `redirect_uri` đã đăng ký (`input/stage.js:348`).
- Dạng placeholder `chrome-extension://__MSG_@@extension_id__/…` trong CSS và
  HTML → đổi scheme, vì host placeholder không bao giờ là token của provider
  (`input/stage.js:409-410`).
- Template literal mà **toàn bộ** giá trị là `chrome-extension://${id}/<path>`
  (một điều hướng self-page, không phải `redirect_uri`) → `chrome.runtime.getURL(<path>)`
  (`input/stage.js:797-798`).

### 5.4 Call site của `connectNative` / `sendNativeMessage`

**Hiện tượng.** Safari không cho ghi đè hai slot này, nên shim công bố bridge của
nó dưới hai member mới mà runtime native chấp nhận, và call site của bundle phải
được trỏ tới đó (`input/stage.js:367-377`).

**Vì sao không runtime.** Đây là custom-value slot: `assign`, `defineProperty`,
`delete` đều báo thành công và native vẫn đọc ra giá trị cũ. Binding duy nhất ghi
đè được là global `chrome`/`browser`, nhưng nó **phải** giữ native, nếu không
WebKit bỏ qua frame lúc dispatch message (Safari Quirks E15).

**Cách sửa.** Đổi `.connectNative(` / `.sendNativeMessage(` thành member của
bridge. Call site dạng destructure hoặc bracket access không khớp được và sẽ rơi
vào slot native — đó là một degradation phải ghi vào report, không phải im lặng.

### 5.5 `location.ancestorOrigins[0]`

**Hiện tượng.** Trên Chrome trang extension nằm trong browsing context lồng nhau,
nên bundle đọc `location.ancestorOrigins[0]` để biết ai frame mình. Trên Safari
popup/options là top-level, nên `ancestorOrigins` là `DOMStringList` **rỗng**:
có mặt (guard `?.` pass) nhưng `[0]` là `undefined`, và `.includes(…)` phía sau
ném ngay ở top level của module. Module ném trước khi render → popup trắng
(Salesforce Inspector Reloaded) (`input/stage.js:476-487`).

**Vì sao không runtime.** Đây là property của `location`, không phải API extension.
Shim không patch được `location` của một frame trước dòng đầu tiên của bundle.

**Cách sửa.** Bọc index read để method call nhận `""` thay vì `undefined`:
`(location.ancestorOrigins[0] || "").includes(x)`. `""` falsy và trả lời đúng mọi
string method (`.includes` → false, `.indexOf` → -1), khớp đúng ý định "không bị
frame". Chỉ sửa hình dạng có method call ngay sau; một `ancestorOrigins[0]` gán
vào biến thì đã chịu được `undefined`.

### 5.6 `browser_specific_settings.gecko`

**Hiện tượng.** Bundle đa trình duyệt đọc block Firefox của manifest qua idiom chỉ
guard container chứ không guard block:
`manifest.browser_specific_settings && manifest.browser_specific_settings.gecko.update_url`.
Trên Chrome container vắng nên `&&` short-circuit. Nhưng converter **thêm**
`browser_specific_settings.safari` (chỗ duy nhất đặt được `strict_min_version`,
`manifest/manifest.js:250-258`), nên sau convert container tồn tại mà không có
`gecko`, và phép đọc ném. Ở top level của background script nó giết mọi câu lệnh
sau: Bypass Paywalls Clean không đăng ký được DNR rule nào trong 802 rule và
không inject content script nào (`input/stage.js:557-570`).

**Vì sao không runtime.** Phép đọc nằm trên một object JSON mà bundle tự parse.
Không có bề mặt API nào để chặn.

**Cách sửa.** Optional-chain block: `bss.gecko?.update_url`. `undefined` là câu
trả lời đúng trên Safari ("không có thiết lập Firefox"), và giữ phép kiểm
"`bss.gecko` có tồn tại không" là false. **Không** được thay bằng cách chèn
`gecko: {}` vào manifest: nó lật phép kiểm đó thành true và đẩy bundle vào nhánh
Firefox.

### 5.7 Top-level `const`/`let` trong content script

**Hiện tượng.** Safari đánh giá lại một content-script group `document_end`/
`document_idle` lần thứ hai vào đúng isolated world đã chạy nó (subframe
`about:blank`/`about:srcdoc`, và một số điều hướng same-origin). Lần đánh giá thứ
hai chết ở chỗ khai báo lại lexical binding: "Can't create duplicate variable",
và phần còn lại của group không chạy (TWP: `const twpI18n` trong `i18n.js` rồi
`const startMark` trong `pageTranslator.js`) (`input/stage.js:665-680`).

**Vì sao không runtime.** Lỗi xảy ra ở bước declaration instantiation của lần đánh
giá thứ hai, trước khi bất kỳ dòng code nào của file chạy. Không có dòng shim nào
đứng trước được.

**Cách sửa.** Demote `const`/`let` ở cột 0 thành `var` trong những file được một
entry `content_scripts` isolated-world tham chiếu. `var` khai báo lại là no-op
im lặng, và giữ binding ở global — đúng như bundle cần, vì các file trong group
chia sẻ nhau. Top-level `class` để nguyên: `var C = class {…}` cần tokenizer xử lý
thêm, và nếu gặp thì ghi degradation chứ không đoán.

## 6. Transform không khai được post-condition thì không ship

Ba post-condition ở §3 là bắt buộc cho **mọi** transform. Registry từ chối đăng
ký một transform có `postConditions` rỗng hoặc thiếu một trong ba, và
`Engine/Tests/` có một test khẳng định mọi transform đã đăng ký đều khai đủ.

Lý do không phải hình thức. Một transform không nói được "kết quả của tôi đúng
nghĩa là gì" là một transform mà tác giả không mô tả được tác dụng của nó — tức
là một phỏng đoán được ghi xuống đĩa người dùng. Engine cũ có 14 hàm như vậy, và
cách duy nhất chúng được kiểm là đọc lại regex.

Hệ quả thực tế: một transform có thể khai **thêm** post-condition (ví dụ
`preservesStringLiterals`), nhưng không được bỏ bớt. Và nếu một transform không
kiểm được parse check vì lý do kỹ thuật (§3.1, ES module), nó phải ghi
`parseCheckUnavailable` như một degradation — không được coi là đã pass.

## 7. Runtime-first: mặc định đẩy vào shim

Mặc định là **shim**, không phải source edit. Chỉ sửa source khi đã chứng minh
shim không làm được.

Vì sao: mỗi lần sửa source là một cơ hội phá code, và cơ hội đó lặp lại trên mọi
extension mà app từng gặp. Engine cũ có 14 hàm ghi file, mỗi hàm là một regex
chạy trên một corpus không giới hạn. Comment của chính nó ghi lại ba sự cố:
output mất cân bằng ngoặc (`input/stage.js:498`), một `redirect_uri` bị sửa làm
hỏng đăng nhập (`input/stage.js:339-346`), và backtracking bậc hai trên Floccus
khiến "conversion sat in this step for over half an hour"
(`input/stage.js:502-505`).

Shim thì ngược lại: nó chạy trong một môi trường engine kiểm soát, sửa một lần là
đúng cho mọi extension, không đụng vào byte của người dùng, và không cần
post-condition nào vì nó không viết lại code của ai.

Một quirk chỉ được giải bằng source edit khi đối tượng bị ảnh hưởng rơi vào một
trong ba loại:

1. Một exotic slot không ghi đè được (§5.2, §5.4).
2. Một string literal hoặc một phép đọc nằm trong data của bundle, không đi qua
   API nào (§5.1, §5.3, §5.6).
3. Một biểu thức chạy trước dòng đầu tiên của shim, hoặc trên một object mà shim
   không với tới (§5.5, §5.7).

Cả bảy mục ở §5 rơi vào một trong ba loại đó. Một quirk không rơi vào loại nào
thì thuộc về shim, và nếu ai đó vẫn muốn sửa source thì đó là một quyết định cần
ghi thành ADR, không phải một bước trong pipeline.

---

## Cách kiểm chứng tài liệu này còn đúng

### A. Khẳng định về engine cũ — kiểm được ngay

```bash
# §1: 16 hàm export, 14 trong đó ghi file. Số khác 16 thì bảng ở §1 đã cũ.
grep -c "^export function" Resources/engine/dist/input/stage.js

# §1: không có parse check nào. Kết quả phải rỗng.
grep -rn "acorn\|node:vm\|compileFunction\|checkSyntax" Resources/engine/dist

# §1: mẫu "replace rồi write ngay". Phải ra 8 dòng.
grep -c "writeFileSync(file, next" Resources/engine/dist/input/stage.js

# §1: thành công báo bằng số file đã ghi.
grep -n "ok(\`Rewrote chrome-extension\|ok(\`Guarded location\|ok(\`Made top-level" \
  Resources/engine/dist/convert.js

# §1: app suy ra trạng thái bằng tiếng Anh.
grep -n "static func detect" Sources/ConvertPhase.swift
grep -n "hasPrefix(\"✗\")" Sources/Conversion/ConversionPipeline.swift
```

Nếu lệnh thứ hai trả về bất kỳ dòng nào, engine đã có parse check và §1 sai.

### B. Khẳng định về hợp đồng mới — chỉ đúng khi các test này tồn tại và xanh

Các test dưới đây đã tồn tại trong `Engine/Tests/EngineCLITests/TransformTests.swift`
và `CorpusTests.swift`. Chúng là căn cứ cho §2-§7: nếu một cái biến mất, mục tương
ứng ở trên mất căn cứ.

```bash
swift test --package-path Engine
```

- `TransformTests.testEveryRegisteredTransformDeclaresAllThreePostConditions`
  — §6.
- `TransformTests.testRunnerRejectsOutputThatDoesNotParse` — §3.1, và quy tắc
  "TỪ CHỐI GHI" ở §2.
- `TransformTests.testRunnerRejectsATransformThatIsNotIdempotent` — §3.2.
- `TransformTests.testRunnerRejectsATransformOverItsDiffBudget` — §3.3.
- `TransformTests.testOverlappingEditsAreAContractViolationNotADegradation` — §2.
- `TransformTests.testAnUncheckedRewriteIsReportedAsADegradation` — §3.1: một
  rewrite không kiểm được thì phải ra degradation, không được ra pass.
- `TransformTests.testACheckedModuleRewriteCarriesNoDegradation` — §3.1: và một
  module kiểm được thì **không** được mang degradation.
- `TransformTests.testModuleNeutralisationPreservesEveryByteOffset` — §3.1: offset
  báo lỗi phải trỏ đúng byte.
- `TransformTests.testRunnerHasNoWritePath` — §2: `run` không nhận URL.
- `TransformTests` — 66 test, mỗi idiom một cặp dương/âm.
- `QuirkFixtureTests` — §5 và `migration.md` §10: mọi bản ghi registry có fixture
  trên đĩa, và fixture đó vẫn sinh ra đúng thứ bản ghi khai.
- `CorpusTests.testRealBundlesSurviveEveryTransform` — §3.1 trên code thật.
- `CorpusTests.testEveryRewriteIsConfinedToItsReportedSpans` — §2: `changes` phải
  mô tả đúng byte đã đổi, kiểm bằng cách dựng lại output chỉ từ các span.

### C. Khẳng định về kích thước

```bash
du -h "$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"   # 1,5M — không phải 284M node
ls Resources/bin 2>&1                         # "No such file or directory": node đã bị gỡ
ls -lh Agent-Duck-*.dmg | tail -1             # hôm nay: 97 MiB — DMG đó build TRƯỚC khi đổi engine
```

Phần nguồn đã đúng: node không còn trong repo lẫn trong bundle. Phần **chưa đo**
là DMG sau khi đổi engine — chưa có bản nào như vậy, nên ngân sách khoảng 25 MB
vẫn là mục tiêu chứ không phải kết quả. Khi có DMG mới, nếu nó vẫn trên 50 MB thì
một thứ khác đang phình và mục "Bối cảnh" của
[../adr/0001-native-engine.md](../adr/0001-native-engine.md) cần đọc lại.
