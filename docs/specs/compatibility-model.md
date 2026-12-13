# Mô hình tương thích

Tài liệu này chốt cách hệ thống trả lời một câu hỏi duy nhất: **extension này chạy
được bao nhiêu phần trên Safari, và phần mất đi là gì**. Nó định nghĩa capability,
bốn trạng thái, ma trận phiên bản Safari, và định dạng bản ghi quirk.

Liên quan: [./engine-contract.md](./engine-contract.md) (giao thức JSONL và
`--contract-version`), [./report-format.md](./report-format.md) (report là sản phẩm
chính).

---

## 1. Vì sao cần model

### Hiện tại app biết gì

Engine cũ là Viaduct 1.18.0, ghim tại `Sources/Core/EnginePin.swift:6`, chạy qua
subprocess. App **không** nhận được mô tả có cấu trúc về việc engine đã làm gì. Nó
suy ra bằng cách parse text tiếng Anh:

| Việc app suy ra | Cách suy ra | Vị trí |
|---|---|---|
| Đang ở phase nào | `line.contains("Extracting ")`, `contains("Loaded \"")`, … | `Sources/ConvertPhase.swift:65-73` |
| Vì sao fail | dòng bắt đầu bằng `✗` | `Sources/Conversion/ConversionPipeline.swift:173-182` |
| Fail thuộc loại nào | so khớp **tiền tố tiếng Anh** với bảng 5 mục | `Sources/Conversion/ConversionPipeline.swift:194-200` |
| Extension có bị từ chối không | tìm dòng `blocking error(s)` rồi parse `• [category]` | `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:99-124` |

Ba đường đầu đều gãy nếu engine đổi một chữ trong thông điệp. Đường thứ tư còn tệ
hơn: nó là **parse text của chính engine**, nên engine và app phải cùng sửa.

### Hiện tại app trả lời được gì

Chỉ một câu: chạy được hay không. `CompatibilityVerdict` được dựng từ **blocking
error** và bỏ hết warning, có chủ đích — comment tại
`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:15-18` nói rõ warning
bị loại vì "a list of them reads as *this won't work*". Hệ quả: một extension mất
nửa tính năng vẫn hiện verdict sạch, và người dùng chỉ phát hiện khi tính năng đó
không chạy.

### Vì sao 20 patch không mở rộng được

Engine cũ xử lý tương thích bằng một tập patch gắn với từng extension cụ thể — con
số 20 là con số trong bản quyết định; repo này không chứa source engine nên **không
kiểm chứng được ở đây**, chỉ thấy được hệ quả. Hệ quả đó là ba vấn đề:

1. **Thêm extension = sửa engine.** Mỗi extension mới là một nhánh code mới trong
   pipeline. Patch thứ 21 có thể đổi hành vi của patch thứ 3.
2. **App không biết engine đã vá gì.** Không có kênh nào để engine nói "tôi đã
   thay X bằng Y", nên app không thể báo cho người dùng.
3. **Người dùng không được báo cái gì mất.** Vì (2), report không thể đầy đủ.

Model mới thay "patch gắn extension" bằng **quirk dùng chung**: một hiện tượng Safari
được ghi lại một lần, áp dụng cho mọi extension gặp nó.

---

## 2. Capability model

### Capability là gì

Một **capability** là một đơn vị tương thích độc lập. Nó là một trong hai thứ:

- một API `chrome.*` — ví dụ `chrome.declarativeNetRequest`, `chrome.webRequest`,
  `chrome.storage.local`;
- một tính năng manifest — ví dụ `side_panel`, `content_scripts` với
  `world: "MAIN"`, `host_permissions` dạng `<all_urls>`.

Nó **không** phải một extension, không phải một file, không phải một dòng log. Đơn
vị này là thứ hai extension khác nhau thật sự chia sẻ, nên một quirk viết cho
capability đó dùng lại được ngay.

Đây cũng là chỗ trống trong model dữ liệu hiện tại: `ChromeExtensionID`
(`Sources/Core/InputValidation.swift:8-21`) định danh extension, `ExtensionInfo`
(`Sources/ExtensionInfo.swift:5-10`) chỉ giữ `name`, `icon`, `version`. Không có
chỗ nào giữ "extension này dùng API gì". Capability là chỗ đó.

### Bốn trạng thái

| Trạng thái | Nghĩa | Engine làm gì | Người dùng thấy gì | Report |
|---|---|---|---|---|
| `supported` | Safari có sẵn, hành vi khớp Chrome | không can thiệp | tính năng chạy đúng | liệt kê ở mục supported, không phải cảnh báo |
| `shimmed` | Safari không có, nhưng dựng lại được từ API khác | sinh code tương đương | tính năng chạy, có thể khác chi tiết | **bắt buộc** liệt kê, kèm cơ chế |
| `degraded` | Chạy được nhưng chỉ còn một phần hành vi | sửa để không crash, bỏ phần không làm được | tính năng có mặt nhưng thiếu | **bắt buộc** liệt kê, nêu rõ mất gì |
| `blocked` | Không thể làm cho chạy | từ chối convert, hoặc bỏ hẳn tính năng | convert thất bại kèm lý do | **bắt buộc**, là lý do từ chối |

Hai trạng thái cuối là phần mới. `blocked` tương ứng `CompatibilityVerdict` hôm nay
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:19-41`). `degraded` là
đúng thứ hôm nay bị lọc bỏ — khoảng trống mà model này lấp.

Một ngoại lệ đã có trong code phải giữ nguyên: content blocker dựng trên blocking
`webRequest` được convert và **không** cảnh báo trên card, vì nó cài được và phần
element hiding vẫn chạy
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:8-12`).

Ngoại lệ này chỉ đụng tới **card**, không đụng tới **report**. Report vẫn phải liệt
kê nó như mọi `degraded` khác — quyết định 6 không có ngoại lệ. Khác biệt duy nhất
là card không hiện cảnh báo đỏ, vì một extension vẫn chạy được phần chính thì không
nên bị chặn ở màn hình chờ. Trong model mới đây là một record `degraded` bình
thường; thứ thay đổi là cách card chọn hiển thị, không phải việc report có ghi hay
không.

---

## 3. Ma trận phiên bản Safari

### Hình dạng

Ma trận là bảng hai chiều: capability × phiên bản Safari. Năm cột, chọn theo mốc
thay đổi thật của WebExtensions trên Safari:

- **15.4** — mốc MV3 đầu tiên dùng được;
- **16.x** — MV3 được lấp dần;
- **17.x** — MV3 gần đủ;
- **18.4** — dòng đang phổ biến;
- **26+** — dòng mới, đánh số theo năm.

| Capability | 15.4 | 16.x | 17.x | 18.4 | 26+ | Confidence |
|---|---|---|---|---|---|---|
| `chrome.storage.local` | supported | supported | supported | supported | supported | measured |
| `chrome.declarativeNetRequest` (static rules) | shimmed | shimmed | supported | supported | supported | inferred |
| `chrome.declarativeNetRequest` (dynamic rules) | blocked | degraded | degraded | supported | supported | inferred |
| `chrome.webRequest` (blocking) | blocked | blocked | blocked | blocked | blocked | inferred |
| `chrome.scripting.executeScript` (`world: "MAIN"`) | degraded | degraded | supported | supported | supported | inferred |
| `manifest.side_panel` | blocked | blocked | blocked | blocked | blocked | inferred |

**Bảng trên minh hoạ hình dạng của ma trận, không phải dữ liệu chuẩn.** Dữ liệu
chuẩn nằm trong registry và đi kèm engine qua `--contract-version`
([./engine-contract.md](./engine-contract.md)). Chỉ dòng `chrome.storage.local` là
`measured`, vì app đã ship tính năng migrate storage và nó chạy
(`README.md:33`, `Sources/Features/KeepSettings/Stager.swift`). Mọi ô `inferred` phải
được report đánh dấu là phỏng đoán cho tới khi có fixture — xem mục 5.

### Engine quyết định trạng thái thế nào

Bốn bước; bước 2 và 3 độc lập thứ tự:

1. **Baseline.** `kết quả = matrix[capability][targetVersion]`. `targetVersion` là
   phiên bản Safari sẽ cài vào, đọc từ hệ thống đang chạy, giữ **major.minor** —
   cùng độ phân giải mà `Sources/Core/ConversionStats.swift:36-38` đã chọn cho
   stats, và vì lý do y hệt: patch level không đổi hành vi API.
2. **Áp quirk `constrains`.** Với mọi quirk khai báo Safari làm *tệ hơn* baseline:
   `kết quả = worse(kết quả, quirk.stateAfter)`.
3. **Áp quirk `mitigates`.** Với mọi quirk khai báo engine *cứu được*:
   `kết quả = better(kết quả, quirk.stateAfter)`.
4. **Kết quả** là trạng thái đưa vào report.

Thứ tự chất lượng: `supported > shimmed > degraded > blocked`. Hai bước 2 và 3 tách
riêng để một quirk ghi nhận lỗi Safari không thể vô tình bị một quirk khác che mất.
Cả hai bước đều là `min`/`max` trên một tập, nên **thứ tự record trong registry
không ảnh hưởng kết quả** — đây là tính chất kiểm chứng được, xem mục 8.

### Phiên bản chưa biết

Nếu `targetVersion` mới hơn ô mới nhất trong ma trận (ví dụ Safari 27 khi engine chỉ
biết tới 26), engine dùng ô mới nhất **và** đánh dấu toàn bộ kết quả là `inferred`.
Không được báo một phiên bản chưa từng đo như thể đã đo.

---

## 4. Định dạng bản ghi quirk

Đây là phần quan trọng nhất của tài liệu: nó là hợp đồng giữa người phát hiện quirk
và engine.

| Field | Kiểu | Ý nghĩa |
|---|---|---|
| `id` | string, kebab-case | định danh ổn định, không đổi sau khi phát hành |
| `capability` | string | capability mà record này nói về (mục 2) |
| `symptom` | string | **người dùng thấy gì**, viết bằng ngôn ngữ người dùng |
| `cause` | string | **Safari làm gì khác** Chrome, ở mức kỹ thuật |
| `mechanism` | string | **engine xử lý thế nào** — transform nào, sửa gì |
| `effect` | `constrains` \| `mitigates` | record này kéo trạng thái xuống hay đẩy lên |
| `stateAfter` | một trong bốn trạng thái | trạng thái sau khi áp record này |
| `safariVersions` | semver range | dải phiên bản bị ảnh hưởng, ví dụ `">=15.4 <17.0"` |
| `confidence` | `measured` \| `inferred` | đã đo hay mới suy |
| `discoveredBy` | string | extension nào làm lộ ra quirk này |
| `testFixture` | string (đường dẫn) | fixture chứng minh record còn đúng |

`effect` và `stateAfter` là hai field tài liệu này thêm so với danh sách gốc, vì
mục 3 cần chúng để quyết định trạng thái. Không có chúng thì bước 2 và 3 không
chạy được.

`mechanism` nêu tên một transform. Transform đó vẫn phải qua ba post-condition bắt
buộc — parse check, idempotency, diff budget
([./transform-contract.md](./transform-contract.md) §3). Một quirk không miễn trừ
transform khỏi ba điều kiện đó; nó chỉ nói *vì sao* transform cần tồn tại.

**Bản ghi trong code hôm nay là một tập con.** `EngineQuirks.Quirk` có `id`,
`title`, `transform`, `budgetBytes`, `evidence`, `discoveredBy`, `confidence`,
`testFixture`, `degradation`. Bảy trường còn lại của bảng trên — `capability`,
`symptom`, `cause`, `mechanism`, `effect`, `stateAfter`, `safariVersions` — thuộc
ma trận khả năng và report, và chưa có chỗ nào đọc chúng. Chúng vào cùng Giai đoạn
E, khi report tồn tại; thêm bây giờ là thêm trường không ai kiểm.

### Ví dụ đầy đủ

```json
{
  "id": "webrequest-blocking-absent",
  "capability": "chrome.webRequest (blocking)",
  "symptom": "Extension cài được, icon hiện trong Safari, nhưng không chặn được request nào. Trang vẫn tải quảng cáo như chưa cài gì.",
  "cause": "Safari không có chrome.webRequest ở chế độ blocking. onBeforeRequest chỉ quan sát được, không trả về blocking response, nên mọi listener trả {cancel: true} bị bỏ qua mà không báo lỗi.",
  "mechanism": "Đọc rule tĩnh trong extension, sinh declarativeNetRequest rule tĩnh tương đương. Rule dựng động lúc chạy (từ xhr, từ storage) thì không chuyển được — hạ xuống degraded và ghi vào report.",
  "effect": "mitigates",
  "stateAfter": "degraded",
  "safariVersions": ">=15.4",
  "confidence": "measured",
  "discoveredBy": "gighmmpiobklfepjocnamgkkbiglidom (AdBlock)",
  "testFixture": "Engine/Tests/Fixtures/transforms/webrequest-blocking-absent/"
}
```

Record này khớp với ngoại lệ đã có trong code
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:8-12`): content blocker
dựng trên blocking `webRequest` được convert, không bị từ chối. Khác biệt là hôm nay
đó là một `if` trong Swift; trong model mới nó là một dòng dữ liệu, và `mechanism`
giải thích được *vì sao* nó chỉ `degraded` chứ không `blocked`.

---

## 5. Quy tắc confidence

`confidence` chỉ có hai giá trị. Không có giá trị thứ ba, không có "probably".

- **`measured`** — có fixture chạy được, hoặc đã đo trên Safari thật và ghi lại
  phiên bản + ngày đo. Bằng chứng phải nằm ở `testFixture`.
- **`inferred`** — suy từ tài liệu Apple, từ hành vi một extension khác, hoặc từ
  chính `cause`. Chưa có gì chạy được chứng minh.

Ba quy tắc bắt buộc:

1. **Report phải đánh dấu `inferred`.** Một record `inferred` không được trình bày
   như sự thật. Report viết "có khả năng" / "chưa đo", không viết "Safari không hỗ
   trợ X".
2. **Không nâng cấp bằng tay.** `inferred` → `measured` chỉ khi `testFixture` tồn
   tại và chạy xanh. Đó là điều kiện của dữ liệu, không phải quyết định của người
   viết.
3. **Không xoá record `inferred` vì thiếu bằng chứng.** Một phỏng đoán được đánh
   dấu trung thực vẫn hữu ích hơn một khoảng trống; xoá nó là làm mất lịch sử.

Một record `measured` là một record **tự đo**. Không dòng nào được chép từ danh sách
patch của Viaduct: license PolyForm Shield cấm dùng để cạnh tranh, nên registry phải
là clean-room — mỗi dòng đến từ fixture của chính repo này. Đây không chỉ là yêu cầu
pháp lý; nó trùng với quy tắc 2 ở trên, vì một dòng chép lại không có fixture thì
cũng không thể là `measured`.

Kỷ luật này đã có tiền lệ trong repo. `SafariAlternatives.table`
(`Sources/Features/SafariAlternatives/SafariAlternatives.swift:17-31`) là bảng dữ
liệu tay với đúng quy tắc: "don't add rows from memory: verify both ids first", và
lý do được nêu rõ — chỉ sai một dòng còn tệ hơn không có dòng nào. Quirk registry
theo cùng nguyên tắc, chỉ khác là hậu quả của một dòng sai là một report nói dối về
tính năng người dùng đang dùng.

---

## 6. Một quirk mới đi vào hệ thống thế nào

Đây là vòng lặp của **vòng quirk** (§10 của [../architecture/migration.md](../architecture/migration.md)). Bốn bước, và bước 2 tách khỏi bước 3 có chủ đích.

```
phát hiện → ghi bản ghi → thêm fixture → test ─┐
    ↑                                          │
    └──────────────────────────────────────────┘
```

1. **Phát hiện.** Một extension thật convert ra kết quả sai. Ba nguồn: report của
   engine, stats (`Sources/Core/ConversionStats.swift:50` đã giữ category của lần bị
   từ chối), hoặc người dùng báo. Ghi lại extension nào — đó là `discoveredBy`.
2. **Ghi bản ghi.** Thêm một entry vào registry. **Không sửa pipeline.** Nếu chưa đo
   được, ghi `confidence: "inferred"` và đi tiếp. Được phép ghi trước khi có bằng
   chứng; nếu bắt buộc phải có fixture mới được ghi, người ta sẽ không ghi gì và
   bug biến mất khỏi lịch sử.
3. **Thêm fixture.** `Engine/Tests/Fixtures/transforms/<quirk-id>/` chứa input tối thiểu và output
   mong đợi. Fixture là thứ duy nhất biến `inferred` thành `measured`.
4. **Test.** Registry test chạy **mọi** fixture trong thư mục. Thêm record = thêm
   một case, không thêm code test.

**Điều kiện giữ của vòng quirk:** mọi record có `testFixture` tồn tại trên đĩa;
mọi fixture chạy xanh; mọi record còn `inferred` đều xuất hiện trong report với dấu
phỏng đoán. Ba điều kiện này là ba test, không phải ba lời hứa.

---

## 7. Vì sao quirk là data

Thêm một quirk là thêm một dòng JSON. Pipeline không đổi. Hệ quả:

- **Diff nhỏ, bề mặt regression nhỏ.** Một record mới không chạm vào code đường đi
  của record cũ. Với 20 patch thì ngược lại: patch thứ 21 là code trong cùng
  pipeline, nó *có thể* đổi hành vi patch thứ 3, và chỉ test tích hợp mới bắt được.
- **Test độc lập theo fixture.** Mỗi fixture là một case riêng. Một record mới
  không thể làm đỏ fixture của record khác — trừ khi nó thật sự đổi hành vi, và khi
  đó cái đỏ chính là tín hiệu đúng.
- **Sửa được mà không cần hiểu pipeline.** Người phát hiện quirk chỉ cần mô tả
  `symptom`/`cause`/`mechanism`; người viết transform không phải có mặt.
- **Đã có tiền lệ vận hành.** `SafariAlternatives.table`
  (`Sources/Features/SafariAlternatives/SafariAlternatives.swift:32`) là data + test
  bảo dưỡng, không phải code, và nó đã chạy qua nhiều bản phát hành.

**Điều kiện để tính chất này đúng:** registry phải **khai báo**, không **thực thi**.
Nếu một record cần code mới để chạy, nó là một transform mới, không phải quirk — và
phải qua review như code. Ranh giới này là thứ giữ cho "thêm quirk = thêm dữ liệu"
không thành khẩu hiệu rỗng.

---

## 8. Cách kiểm chứng tài liệu này còn đúng

### Phần model (test phải tồn tại)

| Điều tài liệu khẳng định | Chứng minh hôm nay |
|---|---|
| Mọi record có `testFixture` tồn tại trên đĩa, fixture chạy xanh, record ↔ transform một-một, `id` không trùng | `QuirkFixtureTests` (`Engine/Tests/EngineCLITests/QuirkFixtureTests.swift`) — ba test, chạy mọi record trong `Quirks.all`, không có danh sách case viết tay |
| `confidence` chỉ có hai giá trị | Kiểu dữ liệu, không phải test: `Confidence` là enum hai case (`Engine/Sources/EngineQuirks/Registry.swift`), nên giá trị thứ ba không biên dịch được |
| Kết quả ma trận không phụ thuộc thứ tự record (mục 3) | **Chưa có** — chưa có ma trận capability trong code. Mục 3 là thiết kế của giai đoạn E, cùng với các field `capability`/`effect`/`stateAfter` mà mục 4 nói là chưa có chỗ đọc |
| Report liệt kê đủ mọi degradation và đánh dấu mọi `inferred` (mục 5) | **Chưa có** — report chưa tồn tại, nên chưa có gì để đối chiếu |

Hai dòng "chưa có" không phải nợ kỹ thuật bị bỏ quên: mục 4 đã ghi rõ bản ghi trong
code hôm nay là một tập con của bảng field, và phần còn lại vào cùng giai đoạn E.
Ghi ở đây để người đọc không đi tìm một test không tồn tại.

### Phần "hiện tại" (chạy để xác nhận mục 1 chưa lỗi thời)

Mục 1 mô tả trạng thái **trước** khi engine native lên: `Sources/Core/EnginePin.swift`
đã bị xoá cùng engine cũ, nên mục 1 là lịch sử của lần migrate chứ không phải trạng
thái hôm nay. Bốn đường parse prose thì vẫn còn, và đó là thứ bốn lệnh dưới đây canh:

```bash
grep -n "static func detect" Sources/ConvertPhase.swift                    # phải còn ở 65
grep -n 'hasPrefix("✗")' Sources/Conversion/ConversionPipeline.swift       # phải còn ở 300
grep -n "knownFailures" Sources/Conversion/ConversionPipeline.swift        # phải còn ở 303 và 327
grep -n "isContentBlocker" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift  # phải còn ở 12
```

Lệnh nào không còn khớp thì mục 1 đã lỗi thời và phải viết lại trước khi tin phần
còn lại.

### Phần mục tiêu kích thước (quyết định 8)

```bash
ls Resources/bin 2>&1                    # "No such file or directory": node đã bị gỡ
du -h "$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"   # 1,5M: engine native thay chỗ node
ls -l Agent-Duck-*.dmg                   # mới nhất 101.814.518 byte (~97 MiB), build TRƯỚC khi đổi engine
```

Node đã ra khỏi bundle; cái còn thiếu là phép đo trên một DMG build **sau** khi
đổi engine — chưa có bản nào như vậy. Mục tiêu vẫn là khoảng 25 MB
([../constraints.md](../constraints.md)); nếu DMG mới vẫn trên 90 MB thì model
chưa được nối vào, hoặc có thứ khác phình.

### Phần nối vào app

```bash
bash scripts/test.sh
```

Hai test pin đường đọc **prose** là `Tests/ConvertPhaseDetectTests.swift` và
`Tests/CompatibilityRefusalTests.swift`. Chúng vẫn xanh trên cây hôm nay, và điều đó
không còn nói gì về việc model đã được nối hay chưa: engine native là đường chạy
mặc định, còn hai hàm prose (`ConvertPhase.detect(from:)`,
`ConversionPipeline.knownFailures`) chỉ chạy trên nhánh prose của fixture. Trạng thái
thật của việc nối vào app đọc ở mục 11 của [engine-contract.md](./engine-contract.md),
nơi có lệnh đọc lại từng dòng; khi nhánh prose bị xoá thì hai test này đi theo.
