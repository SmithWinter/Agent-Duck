# Lộ trình migration

Tài liệu này chia việc thay engine thành sáu giai đoạn, mỗi giai đoạn có một điều
kiện thoát kiểm được bằng lệnh. Đây là nơi định nghĩa **Giai đoạn B** mà
[../specs/engine-contract.md](../specs/engine-contract.md) §8 và §10 nhắc tới, và
**Giai đoạn E** mà [../specs/compatibility-model.md](../specs/compatibility-model.md)
§6 nhắc tới.

Kiến trúc đích ở [overview.md](overview.md). Pipeline tám stage ở
[pipeline.md](pipeline.md). Quyết định thay engine ở
[../adr/0001-native-engine.md](../adr/0001-native-engine.md). Ràng buộc không được
vi phạm ở [../constraints.md](../constraints.md).

## 1. Nguyên tắc chia giai đoạn

Bốn nguyên tắc, và một giai đoạn dưới đây vi phạm một trong bốn thì giai đoạn đó
chia sai.

**1. Mỗi giai đoạn ship một thứ đo được.** "Xong 60% engine" không phải điều kiện
thoát. "Lệnh này trả về rỗng" là điều kiện thoát.

**2. Không giai đoạn nào làm app tệ đi với người dùng hiện tại.** Đây là lý do
Giai đoạn B đi trước phần lớn engine: nó là giai đoạn duy nhất chạm vào app mà
không đổi hành vi quan sát được, nên làm sớm không rủi ro.

**3. App và engine tiến độc lập.** Ranh giới là hợp đồng JSONL, không phải tiến độ
của bên kia. App không chờ engine xong mới được sửa, và engine không chờ app.

**4. Cắt engine cũ là giai đoạn riêng, có cổng chất lượng.** Xoá Node là thay đổi
duy nhất người dùng cảm nhận được ngay. Nó không được là hệ quả phụ của một
giai đoạn khác.

## 2. Bảng giai đoạn

| # | Tên | Chạm vào | Người dùng thấy đổi? | Điều kiện thoát | Ước lượng |
|---|---|---|---|---|---|
| A | Hợp đồng và khung engine | `Engine/` | không | binary trả lời `--contract-version 1 --probe`; fixture JSONL decode được | 2–3 tuần |
| B | Adapter: app đọc JSONL | `Sources/` | không | sáu phép parse text biến mất; bốn test ranh giới xanh | 1–2 tuần |
| C | Transform và tokenizer | `Engine/` | không | mọi transform khai đủ ba post-condition | 6–10 tuần |
| D | Report và verify | `Engine/` | không | report ghi cả khi run thất bại; `counts` khớp stdout | 2–3 tuần |
| E | Vòng quirk | `Engine/` | không | mọi bản ghi registry có fixture xanh trên đĩa | liên tục |
| F | Cắt engine cũ | `Sources/`, `project.yml`, `Resources/` | **có** | `Resources/bin/node` biến mất; DMG khoảng 25 MB | 1 tuần |

Tổng 4–6 tháng, khớp với ước lượng ở
[../adr/0001-native-engine.md](../adr/0001-native-engine.md) §Hệ quả. Con số đó
không phải thời gian viết code mà là thời gian học hành vi Safari.

Thứ tự A → B → C → D → E → F là thứ tự **phụ thuộc**, không phải thứ tự lịch.
A và B chạy song song được sau khi hợp đồng chốt. C và D cũng song song được, vì
D chỉ đọc thứ C sinh ra.

## 3. Giai đoạn A — Hợp đồng và khung engine

**Mục tiêu.** Chốt định dạng dòng và dựng được một binary trả lời đúng hợp đồng,
chưa cần convert đúng.

**Việc phải làm.**

- Swift package ở `Engine/`, bảy module theo bảng ở [overview.md](overview.md) §5.
  Module rỗng cũng được, miễn `swift build` xanh.
- `EngineCLI` parse argv, nhận `--contract-version`, ghi JSONL ra stdout, map lỗi
  sang exit code theo [../specs/engine-contract.md](../specs/engine-contract.md) §6.
- Tám stage tồn tại dưới dạng hàm, mỗi hàm phát đúng event `phase` của nó rồi
  trả về "chưa cài đặt". Chạy một lượt phải kết thúc bằng `error` có mã, không
  treo. Thứ tự sáu phase kiểm bằng test trên `Stage.phaseTrack`, **không** bằng
  cách phát phase giả: một stub in `installing` khi chưa cài gì là nói dối trên
  ống, và app sẽ hiện tiến trình đã xong.
- `--probe`: in một dòng JSONL và exit 0. Đây là thứ dùng để kiểm binary có mặt
  trong bundle ở Giai đoạn F.
- Fixture `Engine/Tests/Fixtures/contract/session-ok.jsonl` chứa đúng khối stdout
  ở [../specs/engine-contract.md](../specs/engine-contract.md) §9. Đặt trong
  package chứ không ở `Tests/` của app: engine sở hữu hợp đồng, và test của nó
  phải chạy được bằng `swift test` mà không cần Xcode.
- **Không** đụng `project.yml` ở giai đoạn này. Copy binary vào
  `Contents/Resources/engine/` là việc của Giai đoạn F, cùng lúc với việc app
  thật sự gọi nó. Làm sớm hơn có ba cái giá mà không có lợi ích nào: mỗi lần
  build app phải build cả package, một binary stub nằm trong bundle có thể bị
  đường phân giải engine nhặt nhầm, và `project.yml` phải sửa hai lần.

**Điều kiện thoát.**

1. `swift build --package-path Engine` xanh, không warning về concurrency.
2. Binary build độc lập trả lời `--contract-version 1 --probe` bằng một dòng
   JSONL hợp lệ, exit 0. Chưa cần nằm trong bundle — xem Giai đoạn F.
3. Fixture `session-ok.jsonl` decode được bằng một test trong `Engine/Tests/`:
   mọi dòng parse được, `seq` liên tục từ 1, `v` bằng nhau, `type` thuộc sáu loại.
4. Xin `--contract-version 0` thì binary từ chối bằng `CONTRACT_VERSION_UNSUPPORTED`,
   exit 2. Con số phải là **0**, không phải 99: §7 luật 1 trả version cao nhất
   `<= N`, nên 99 thoả thuận xuống 1 và chạy tiếp ở chế độ degraded. Chỉ khi
   không có version nào `<= N` mới là lỗi.

**Không làm ở giai đoạn này.** Không transform, không report thật, không đụng
`Sources/`. App vẫn chạy Viaduct và không biết engine mới tồn tại.

## 4. Giai đoạn B — Adapter, chạy trên shim JSONL

Đây là giai đoạn quan trọng nhất về mặt thứ tự, và là chỗ dễ làm sai nhất.

**Vấn đề.** Cách hiển nhiên là chờ engine xong rồi mới sửa app. Nhưng như vậy
toàn bộ phần app — sáu phép parse text, bảng `knownFailures`, bốn copy key còn
thiếu — dồn vào cuối, cùng lúc với lần cắt engine. Hai thay đổi lớn trùng một
thời điểm là cách chắc chắn nhất để không biết lỗi thuộc bên nào.

**Cách làm.** Viết một shim mỏng bọc CLI cũ, dịch prose tiếng Anh của Viaduct
thành JSONL đúng hợp đồng ở Giai đoạn A. Sửa app đọc JSONL. App chạy engine cũ
qua shim, hành vi không đổi, nhưng app không còn parse tiếng Anh nữa.

[../adr/0001-native-engine.md](../adr/0001-native-engine.md) đã loại "JSONL trên
engine cũ" làm **đích**, và ghi rõ nó dùng được làm **bước đệm**. Đây chính là
bước đệm đó.

**Vì sao đáng làm.**

- Sáu phép parse text biến mất sớm, khi chưa có engine mới. Đây là nợ kỹ thuật
  lớn nhất trong app và nó độc lập với engine.
- Khi engine mới xong, việc còn lại chỉ là đổi binary. Không sửa app lần hai.
- Shim là thứ **kiểm được hợp đồng**: nếu hợp đồng ở Giai đoạn A sai, shim phát
  hiện ngay, khi sửa còn rẻ.
- Nếu dự án dừng giữa đường, app vẫn sạch hơn hiện tại.

**Giá phải trả.** Khoảng 200 dòng shim phải viết rồi vứt ở Giai đoạn F, và phải
giữ nó đúng suốt từ B tới F. Chấp nhận được: nó vài KB, không đáng kể so với
`dist/cli.js` 38 KB và `Resources/bin/node` 284 MB.

**Việc phải làm.**

- Shim `Resources/bin/engine-jsonl-shim.sh` dịch stdout của `dist/cli.js` thành sáu
  loại event. Đặt ở `Resources/bin/` vì folder reference đó đã có sẵn
  (`project.yml:53-55`), nên shim vào bundle mà không phải sửa `project.yml` lần
  nữa. Nó phải phát `phase` theo đúng thứ tự và `error` có `code` lấy từ bảng ở
  [../specs/engine-contract.md](../specs/engine-contract.md) §5.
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

**Điều kiện thoát.**

1. Lệnh grep ở [../specs/engine-contract.md](../specs/engine-contract.md) §10 mục 2
   trả về rỗng.
2. `bash scripts/test.sh` xanh; `ConversionPipelineTests` vẫn đúng bốn test.
3. `python3 -I scripts/gen-copy.py --check` xanh và đúng năm key `failure.fix.*`.
4. Cancel một run cho ra exit 130 và không có event `error`.
5. Bảng ánh xạ ở [../specs/engine-contract.md](../specs/engine-contract.md) §8
   không còn dòng nào trỏ tới code đã xoá.

**Không làm ở giai đoạn này.** Không xoá Node. Không xoá `Resources/engine`. App
vẫn convert bằng Viaduct, chỉ khác là nó đọc JSON thay vì đọc tiếng Anh.

## 5. Giai đoạn C — Transform và tokenizer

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

**Điều kiện thoát.**

1. Test khẳng định mọi transform đã đăng ký khai đủ ba post-condition.
2. Mỗi transform có ít nhất một fixture, và fixture chạy xanh.
3. Không transform nào ghi file mà không chạy post-condition — kiểm bằng một
   transform cố tình sai, test phải đỏ.
4. Corpus extension thật chạy qua được, tỉ lệ file fail parse check dưới 2%
   (ngưỡng ở [../adr/0002-swift-over-rust.md](../adr/0002-swift-over-rust.md)).

**Không làm ở giai đoạn này.** Không tối ưu tốc độ. Không thêm quirk chưa có
fixture — đó là Giai đoạn E.

## 6. Giai đoạn D — Report và verify

**Mục tiêu.** Engine không im lặng được nữa, và app hiển thị đúng thứ engine báo.

Định dạng ở [../specs/report-format.md](../specs/report-format.md). Ràng buộc C10
ở [../constraints.md](../constraints.md).

**Việc phải làm.**

- Model report và hai dạng render (JSON, Markdown) trong `EngineReport/`.
- Invariant của emit: đọc lại `manifest.json` từ thư mục staging và kiểm từng
  path nó khai báo, trước khi gọi packager. Stage verify kiểm lại sau packager.
  Chi tiết ở [pipeline.md](pipeline.md) §4.
- `counts.transforms` và `counts.degraded` tính từ chính các event đã phát, không
  đếm riêng.
- App: hiển thị "convert được kèm N caveat" thay vì "thất bại" khi
  `convertible: true`. Đây là cách giảm rủi ro R-07 mà không vi phạm C10.
- Report được ghi kể cả khi run thất bại.

**Điều kiện thoát.**

1. Report có mặt trên đĩa sau một run thất bại.
2. `counts.transforms` bằng số dòng `transform` trong stdout của cùng phiên.
3. Xoá một file trong fixture rồi chạy lại: test invariant của emit phải đỏ.
4. Không còn chỗ nào trong app dùng `LogExcerpt` cho report.

**Không làm ở giai đoạn này.** Không đổi UI ngoài phần hiển thị caveat. Không
thêm màn hình report mới.

## 7. Giai đoạn E — Vòng quirk

**Mục tiêu.** Tri thức Safari tích luỹ thành dữ liệu, không thành `if`.

Đây là giai đoạn không có ngày kết thúc. Điều kiện thoát của nó là một trạng thái
được giữ, không phải một cột mốc được đạt. Vòng lặp bốn bước ở
[../specs/compatibility-model.md](../specs/compatibility-model.md) §6.

**Việc phải làm.**

- Registry quirk trong `EngineQuirks/`, chỉ chứa dữ liệu khai báo được. Một bản
  ghi cần logic nghĩa là cần một loại transform mới, không phải một closure
  (rủi ro R-10).
- Mỗi bản ghi có `discoveredBy`, `confidence`, và `testFixture`.
- Test registry chạy **mọi** fixture trong thư mục. Thêm bản ghi là thêm case,
  không thêm code test.
- Bản ghi `inferred` phải xuất hiện trong report với dấu phỏng đoán.

**Điều kiện thoát (giữ liên tục).**

1. Mọi bản ghi có `testFixture` tồn tại trên đĩa.
2. Mọi fixture chạy xanh.
3. Mọi bản ghi `inferred` xuất hiện trong report.

Ba điều kiện này là ba test, không phải ba lời hứa.

**Dấu hiệu giai đoạn này thất bại.** Số bản ghi registry tăng chậm trong khi số
bug Safari được sửa vẫn đều — nghĩa là tri thức đang nằm trong code chứ không
vào registry. Đây là dấu hiệu sớm của R-02, và là lúc dừng lại đánh giá thay vì
tiếp tục.

## 8. Giai đoạn F — Cắt engine cũ

**Cổng chất lượng trước khi vào F.** Không có cổng này thì F là một canh bạc.
Engine mới phải convert đúng trên corpus extension thật ít nhất ngang engine cũ,
đo trên cùng bộ extension, cùng phiên bản. Corpus phải nằm ngoài repo (bản quyền)
và có manifest ghim phiên bản (ràng buộc C5, rủi ro R-06).

Nếu chưa đạt, hoãn F. Hoãn F không chặn gì khác — A đến E đều đã ship giá trị.

**Việc phải làm.**

- Đổi binary trong `Contents/Resources/engine/` từ shim sang `vibeduck-engine`.
- Xoá shim, `Resources/bin/` (gồm `node`, `fetch-node.sh`, `fetch-engine.sh`),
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

**Rollback.** Bản phát hành trước F vẫn còn trên feed. Nếu F hỏng với người dùng,
phát hành lại bản đó và giữ nguyên nhánh engine. Không có migration dữ liệu người
dùng nào để hoàn tác, nên rollback rẻ — đây là lý do F tách thành giai đoạn riêng.

## 9. Cái gì không nằm trong lộ trình này

Ghi ra để không ai tự thêm vào rồi ngạc nhiên vì phạm vi phình.

- **Notarize.** App chưa notarize và lộ trình này không đổi điều đó (ràng buộc C6).
  Đừng viết trong tài liệu rằng app đã được Apple xác nhận.
- **Đổi UI.** Ngoài phần hiển thị caveat ở D, không có thay đổi giao diện nào.
- **Đổi định dạng report của app.** Chỉ thêm trường, không đổi shape cũ.
- **Nâng deployment target.** `project.yml:4-6` chọn 13.5 vì Node. Sau F, Node
  không còn, nên 13.5 thành lựa chọn tự do — nhưng nâng nó là quyết định sản phẩm
  (bỏ người dùng macOS 13), không phải hệ quả kỹ thuật. Không làm trong lộ trình.
- **Sửa `Vibeduck.xcodeproj` hay `Info.plist`.** Cả hai bị `xcodegen generate` ghi
  đè (ràng buộc C8).
- **Đa nền tảng.** macOS-only (ràng buộc C1).

## 10. Rủi ro theo giai đoạn

Bảng đầy đủ ở [../risk-register.md](../risk-register.md). Đây là rủi ro nào cắn
ở giai đoạn nào.

| Giai đoạn | Rủi ro chính | Vì sao ở đây |
|---|---|---|
| A | R-08 (lệch contract version) | Hợp đồng chốt sai thì mọi giai đoạn sau sai theo |
| B | R-08, R-07 | Adapter là chỗ duy nhất đọc hợp đồng; định khung caveat bắt đầu từ đây |
| C | R-03 (tokenizer sai ngữ nghĩa), R-04 (JSC), R-01 (license) | Toàn bộ phần sửa file nằm ở đây |
| D | R-07, R-09 (report quá dài) | Report là sản phẩm của giai đoạn này |
| E | R-02 (thiếu tri thức), R-10 (registry thành code) | Vòng quirk là nơi hai rủi ro đó biểu hiện |
| F | R-02, R-06 (corpus không đủ) | Cổng chất lượng của F dựa hoàn toàn vào corpus |

## Cách kiểm chứng tài liệu này còn đúng

Mỗi lệnh kiểm một điều kiện thoát. Giai đoạn nào chưa làm thì lệnh của nó còn đỏ
— đó là trạng thái đúng, không phải tài liệu sai.

```bash
# A — package engine build được và binary trả lời hợp đồng.
ls Engine/Package.swift
swift build --package-path Engine
Engine/.build/debug/vibeduck-engine --contract-version 1 --probe

# A — fixture hợp đồng decode được.
ls Tests/Fixtures/contract/session-ok.jsonl

# B — không còn parse prose. Phải rỗng sau Giai đoạn B.
grep -rn 'line.contains("Extracting \|line.contains("Loaded \\"\|Installed → \|hasPrefix("✗")' Sources/

# B — bốn test ranh giới vẫn là bốn.
grep -c "func test" Tests/ConversionPipelineTests.swift

# B — đúng năm copy key failure.fix.*.
grep -o '"failure\.fix\.[a-z_]*"' Resources/Localization/copy/copy-main.json | sort -u

# C — mọi transform khai đủ ba post-condition.
grep -rn "postConditions" Engine/Sources/ | wc -l

# D — report ghi cả khi run thất bại. Đường dẫn do engine quyết định và đi ra
# trong event `result`, nên kiểm bằng test chứ không bằng một thư mục cố định.
grep -rn "reportPath" Sources/ | head -3

# E — mọi bản ghi registry có fixture trên đĩa.
ls Engine/Tests/Fixtures/transforms/

# F — Node đã biến mất và bundle đã nhỏ lại.
ls -la Resources/bin/node 2>&1
du -sh Resources/bin/node 2>/dev/null
grep -rn "allow-jit\|allow-unsigned-executable-memory" project.yml
grep -rn "import Vibeduck" Engine/ || echo "sạch"
```

Bốn lệnh cuối là lệnh của Giai đoạn F; chúng đỏ cho tới lúc đó. Nếu một lệnh của
giai đoạn đã xong mà vẫn đỏ, tài liệu này đã lệch và phải sửa trước khi dùng nó
làm căn cứ.
