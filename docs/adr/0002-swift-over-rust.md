# ADR 0002 — Engine viết bằng Swift, không phải Rust

- Trạng thái: đã chốt
- Ngày: 2026-11-19
- Liên quan: [0001](0001-native-engine.md), [0003](0003-subprocess-boundary.md), [0004](0004-jsc-for-validation.md)

## Bối cảnh

[0001](0001-native-engine.md) chốt rằng engine mới là native, đóng gói thành
helper binary riêng và gọi qua subprocess. Câu hỏi còn lại là ngôn ngữ.

Hai ứng viên thật sự: Swift và Rust. Cả hai đều cho binary native, không cần
runtime ngoài, và đều gọi được từ app qua subprocess.

Sự thật cần nói thẳng, vì nó chống lại lựa chọn đã chốt:

- **Rust cho binary nhỏ hơn.** Một binary Rust tĩnh cho tác vụ này thường rơi
  vào khoảng 5-10 MB. Swift link tĩnh các thư viện chuẩn thường lớn hơn; nếu
  link động vào Swift runtime của OS thì binary nhỏ nhưng phụ thuộc phiên bản
  macOS.
- **Rust có parser JavaScript tốt hơn.** `oxc` là một parser JS/TS viết bằng
  Rust, nhanh, có AST đầy đủ, đã dùng trong production. Swift không có tương
  đương. Nếu chọn Rust, bài toán "tìm span trong JS" ([0004](0004-jsc-for-validation.md))
  gần như biến mất: parser cho AST, AST cho span.

Đây là hai lợi thế thật, không phải lợi thế tưởng tượng. Quyết định dưới đây
không phủ nhận chúng; nó nói rằng chúng không đủ để thắng.

## Quyết định

Engine viết bằng **Swift**, cùng ngôn ngữ với app.

Ba lý do, theo thứ tự quan trọng:

**1. Engine chạy subprocess, nên ngôn ngữ engine không ảnh hưởng app.** Đây là
lý do mạnh nhất và nó đến từ [0003](0003-subprocess-boundary.md). App không link
engine, không import module của engine, không chia sẻ kiểu dữ liệu. Ranh giới là
JSONL trên stdout. Vì vậy "app đã là Swift" **không** phải lý do để engine là
Swift — nếu chỉ có thế thì Rust thắng, vì Rust cho binary nhỏ hơn và parser tốt
hơn mà app không phải đổi gì.

Lý do thật là: vì ranh giới đã là subprocess, ngôn ngữ engine không mua được gì
cho app. Không có lợi ích tích hợp nào để đánh đổi. Vậy tiêu chí còn lại là chi
phí bảo trì, và ở đó Swift thắng.

**2. Một ngôn ngữ giảm gánh bảo trì.** App là Swift 5 (`project.yml:19`), bốn
tầng Features → Conversion → Core (`AGENTS.md`), test chạy qua `xcodebuild`
(`scripts/test.sh`). Thêm Rust nghĩa là: toolchain thứ hai trên mọi máy dev và
trên CI, một hệ build thứ hai (Cargo) cạnh XcodeGen, một bộ quy ước thứ hai
(format, lint, dependency), và một người phải giỏi cả hai. Với một dự án mà
[0001](0001-native-engine.md) đã ghi nhận phải tự bảo trì toàn bộ tri thức
Safari, thêm một ngôn ngữ là thêm đúng loại chi phí không sinh lợi.

**3. Swift có JavaScriptCore miễn phí và có sẵn.** `JavaScriptCore` là framework
hệ thống trên macOS, 0 MB thêm vào bundle, gọi được từ Swift bằng một dòng
`import`. Đây là thứ [0004](0004-jsc-for-validation.md) cần cho parse check.
Từ Rust, gọi JSC nghĩa là tự viết FFI binding hoặc dùng một crate bọc ngoài —
thêm một dependency và một lớp có thể vỡ khi Apple đổi ABI.

## Hệ quả

**Được:**

- Một toolchain, một CI, một bộ quy ước. `scripts/test.sh` vẫn là cửa duy nhất.
- JSC dùng trực tiếp, không binding.
- Người bảo trì engine và người bảo trì app là cùng một người, cùng một ngôn ngữ.

**Mất:**

- **Phải tự viết tokenizer JavaScript.** Không có `oxc`. Đây là chi phí thật và
  nó rơi vào [0004](0004-jsc-for-validation.md). Tokenizer chỉ cần tìm span,
  không cần AST đầy đủ, nên phạm vi nhỏ hơn một parser — nhưng vẫn là việc phải
  làm và phải test trên corpus extension thật.
- **Binary lớn hơn Rust.** Vài MB. Trong ngân sách 25 MB của [0001](0001-native-engine.md)
  thì chấp nhận được, nhưng không phải con số 0.
- **Phụ thuộc macOS framework.** Binary Swift link vào Swift runtime và các
  framework hệ thống. Nó không chạy trên Linux. Với app macOS-only thì không
  sao; nếu một ngày cần engine chạy trên CI Linux thì đây là chỗ vỡ.

## Điều kiện để quyết định này sai

Ghi rõ để lần sau không phải tranh luận lại từ đầu. Quyết định này sai nếu một
trong hai điều sau thành đúng:

**A. Cần binary không phụ thuộc macOS framework.** Ví dụ: muốn chạy engine trên
CI Linux để test conversion mà không cần máy Mac, hoặc muốn một bản Windows.
Swift trên Linux tồn tại nhưng không có JavaScriptCore, không có AppKit, và
không có `xcodebuild` — tức là mất luôn phần nửa chức năng. Khi đó Rust đúng.

**B. Tokenizer Swift không đủ tốt.** Đây là rủi ro cụ thể nhất và phải đo, không
được đoán. Cách đo: chạy tokenizer trên corpus extension thật, đếm tỉ lệ file mà
sau khi transform không qua được parse check của JSC. Nếu tỉ lệ đó vượt ngưỡng
chấp nhận được (đề xuất: 2% số file JS trong corpus), thì vấn đề là tokenizer,
và lúc đó `oxc` của Rust là câu trả lời đúng — không phải viết tokenizer Swift
giỏi hơn.

Cả hai điều kiện đều kiểm tra được, không phải phán đoán. Xem mục dưới.

## Phương án đã cân nhắc và loại

| Phương án | Vì sao loại |
|---|---|
| **Rust + `oxc`** | Binary nhỏ hơn và parser JS tốt hơn — hai lợi thế thật. Loại vì: ranh giới subprocess khiến lợi thế tích hợp bằng 0, còn chi phí hai toolchain là thật; và JSC từ Rust cần binding tự viết. Đây là phương án dự phòng chính thức nếu điều kiện B thành đúng. |
| Swift + một parser JS viết bằng Swift có sẵn | Không có parser JS Swift nào đủ trưởng thành để dựa vào. Tự viết tokenizer nhỏ hơn là phụ thuộc một thư viện non. |
| C / Objective-C | Không có lợi thế nào so với Swift: cùng phụ thuộc macOS framework, cùng gọi được JSC, nhưng an toàn bộ nhớ kém hơn và không dùng chung quy ước với app. |
| Giữ TypeScript + Node | Xem [0001](0001-native-engine.md). |
| Chạy engine in-process để tận dụng "app đã là Swift" | Xem [0003](0003-subprocess-boundary.md). Đây chính là đề xuất ban đầu và nó đã bị loại. |

## Cách kiểm chứng quyết định này còn đúng

**Kiểm tra lý do 1 (ranh giới subprocess vẫn còn):**

```bash
# App không được import module của engine. Kỳ vọng: rỗng.
grep -rn "import .*Engine" Sources/
# Engine phải là một executable riêng trong bundle, không phải framework.
find ".release/<bản mới>/stage/Agent Duck.app" -name "*engine*" -o -name "*.framework" | grep -i engine
```

Nếu app bắt đầu link engine như một library, lý do 1 mất hiệu lực và lựa chọn
ngôn ngữ phải được cân nhắc lại từ đầu.

**Kiểm tra lý do 3 (JSC vẫn miễn phí):**

```bash
# Kỳ vọng: chỉ JavaScriptCore, không có framework bên thứ ba.
otool -L ".release/<bản mới>/stage/Agent Duck.app/Contents/Resources/<engine-binary>"
```

Nếu xuất hiện một JS engine phải bundle (QuickJS, Duktape, V8), lý do 3 mất hiệu
lực.

**Kiểm tra điều kiện B (tokenizer đủ tốt) — đây là phép đo bắt buộc:**

```bash
# Chạy corpus extension thật qua engine, đếm file fail parse check.
# Ngưỡng: < 2% số file JS trong corpus.
bash scripts/test.sh          # phải có test corpus, không chỉ unit test
```

Test cụ thể cần tồn tại: một test chạy tokenizer trên mọi file `.js` trong
`Tests/Fixtures/` và assert rằng mọi kết quả transform đều qua JSC parse check.
Nếu test đó không tồn tại, điều kiện B chưa được kiểm chứng và quyết định này
đang dựa trên niềm tin, không dựa trên bằng chứng.

**Kiểm tra điều kiện A (không cần Linux):**

```bash
# Kỳ vọng: rỗng. Nếu có, ai đó đang cố chạy engine ngoài macOS.
grep -rn "ubuntu\|linux\|Linux" .github/ scripts/ 2>/dev/null | grep -i engine
```
