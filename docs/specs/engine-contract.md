# Contract giữa app và engine

Trạng thái: **v1 chốt; engine implement một phần, app chưa đọc JSONL**. Mục 11 là
bảng trạng thái từng phần, kèm lệnh kiểm. Tài liệu này là ranh giới duy nhất giữa
Agent Duck và engine chuyển đổi; mọi thứ khác trong bộ tài liệu phải khớp với nó,
và khi code lệch với nó thì code là bug (xem ghi chú đầu
`Engine/Sources/EngineCore/Contract.swift`).

Tài liệu liên quan:

- `../architecture/engine-subprocess.md` — engine là helper binary, cách đóng gói và gọi.
- `../specs/transform-contract.md` — quirk Safari là data, ba post-condition.
- `../specs/report-format.md` — report là sản phẩm chính.
- `../architecture/migration.md` §8 — adapter thay chỗ parse text, dựa vào mục 8 ở đây.
- `../runbook/engine.md` — chạy engine tay, đọc JSONL, error code thường gặp.

## 1. Mục tiêu

Hôm nay app suy ra trạng thái bằng cách **đọc prose tiếng Anh** của engine. Ba chỗ:

- `ConvertPhase.detect(from:)` so sáu chuỗi con để biết đang ở phase nào
  (`Sources/ConvertPhase.swift:65-73`).
- `ConversionPipeline.errorReason(in:)` nhận diện lỗi bằng tiền tố `✗` rồi
  prefix-match một bảng năm mục (`Sources/Conversion/ConversionPipeline.swift:298-307`,
  bảng ở `:327-339`).
- `CompatibilityCheck.refusal(inLog:)` dò dòng `blocking error(s)` rồi bóc bullet
  `• [category]` (`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:66-91`).

Cả ba đều là hợp đồng ngầm: đổi một chữ trong một câu `print()` của engine là hỏng
UI, không có test nào bắt được vì test dùng fixture shell tự viết
(`Tests/Fixtures/fake-cli/conversion-ok.sh`).

Contract này thay ba chỗ đó bằng **dữ liệu có kiểu**. Mục tiêu cụ thể:

1. Thay engine mà không sửa một dòng nào trong `Sources/Features/` hay
   `ConverterViewModel`.
2. Lỗi có danh tính ổn định (`code`), không phải một câu tiếng Anh.
3. Mọi thứ engine làm được kể lại được: transform nào chạy, cái gì bị degrade,
   file nào đổi bao nhiêu byte.
4. Không có đường im lặng. Engine không được phép bỏ qua một thay đổi mà không
   phát event.

Điều contract này **không** làm: không mô tả thuật toán transform, không mô tả
cách build/sign. Nó chỉ mô tả bytes đi qua ống.

Contract này được suy ra từ hành vi của chính code trong repo — ba chỗ parse text
ở trên và shape report mà `CompatibilityCheck.verdict(fromLog:)` đã decode sẵn
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:59-91`). Không có
dòng nào ở đây lấy từ source của một engine có sẵn; engine này được viết từ
tài liệu công khai và từ output quan sát được, và output đó là thứ tài liệu này
thay thế.

**Trạng thái hôm nay.** Ba chỗ parse prose ở trên không còn là đường chạy thật:
mặc định là `NativeEngine` (`Sources/ConverterViewModel.swift:250`,
`Sources/ExtensionUpdater.swift:121`), và `ConversionPipeline` chọn cách đọc theo
hình dạng dòng — dòng mở đầu bằng `{` là JSONL
(`Sources/Conversion/ConversionPipeline.swift:184-231`). Nhánh prose còn sống vì
mười test ranh giới dùng fixture in prose, không phải vì có người dùng nào đi qua
nó. Việc còn lại của Giai đoạn F ở
[../architecture/migration.md](../architecture/migration.md) §8.

## 2. Transport

| Thuộc tính | Giá trị |
|---|---|
| Kênh dữ liệu | stdout của engine |
| Định dạng | JSONL: một JSON object trên mỗi dòng, phân tách bằng `\n` |
| Encoding | UTF-8, không BOM |
| Kênh log | stderr, văn bản thô tuỳ ý, app chỉ hiện khi user mở log |
| Kênh vào | argv, không có stdin |
| Thời gian sống | một process cho một lần chạy, không tái sử dụng |

Luật cứng:

- **Khi `--contract-version` có mặt, stdout chỉ chứa JSON object.** Không dòng
  trống, không banner, không tiến trình dạng `Copying 42 files`, không ANSI. Một
  dòng không parse được là vi phạm contract, và app coi cả phiên là hỏng
  (`ENGINE_PROTOCOL_VIOLATION`, mục 5).
- **Không có `--contract-version` thì engine rơi vào chế độ prose — và chế độ đó
  chưa viết.** Engine in hai dòng `prose output is not implemented yet.` /
  `Pass --contract-version 1 for JSONL, or --help.` rồi thoát 1
  (`Engine/Sources/EngineCLI/Runner.swift:64`). Chế độ này là cho người gõ tay
  trong terminal, không phải cho app; hôm nay nó chỉ có `--help` là đọc được.
- Mỗi dòng phải **flushed ngay**. App đọc theo dòng và cập nhật UI theo từng dòng;
  một buffer 4KB giữ lại sẽ làm progress bar đứng im rồi nhảy.
- stderr không bị parse. App gắn nó vào log với tiền tố riêng, không suy ra gì từ nó.
- Engine không được đọc stdin. Nếu nó cần input thì đó là bug thiết kế.

Ghi chú kế thừa: `ConversionOutput.stripANSI` (`Sources/Core/ConversionRequest.swift:136-156`)
và việc `CLIRunner` bỏ nhãn stream để app chỉ thấy một luồng dòng gộp
(`Sources/CLIRunner.swift:497`) là hai thứ phải tách. Contract cần stdout sạch và
riêng.

### Envelope

Mọi event có bốn field chung:

| Field | Kiểu | Bắt buộc | Ý nghĩa |
|---|---|---|---|
| `v` | Int | có | contract version đã thoả thuận (mục 7) |
| `seq` | Int | có | 1-based, tăng nghiêm ngặt, không nhảy cóc |
| `type` | String | có | một trong sáu loại ở mục 3 |
| `phase` | String | không | phase hiện tại tại thời điểm phát event |

`seq` để app phát hiện mất dòng và phát hiện engine phát lại. `phase` trên mọi
event cho phép app dựng lại timeline khi nó bỏ lỡ một event `phase`.

App **phải bỏ qua field lạ** và **phải bỏ qua `type` lạ**. Đó là điều kiện để
thêm field không phá app cũ.

## 3. Event types

Sáu loại, không hơn. Thứ tự trong một phiên điển hình: `phase` mở đầu, `issue` và
`transform` xen giữa các `phase`, rồi `artifact*` và cuối cùng là `result | error`.

### 3.1 `phase`

Engine bước sang một phase mới. Không có payload ngoài tên phase.

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `phase` | String | có | một trong enum ở mục 4 |
| `detail` | String | không | chữ cho log; app **không được parse** |

```json
{"v":1,"seq":1,"type":"phase","phase":"extracting","detail":"demo.zip"}
```

### 3.2 `issue`

Một phát hiện về extension, không nhất thiết chặn. Đây là dữ liệu thay cho việc
app bóc bullet từ log.

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `severity` | String | có | `error` \| `warning` \| `info` |
| `category` | String | có | từ vựng cố định, ví dụ `icons`, `api`, `manifest`, `content-blocker`, `signing` |
| `message` | String | có | tiếng Anh, cho report; app không hiện trực tiếp |
| `file` | String | không | đường dẫn tương đối trong extension |
| `line` | Int | không | chỉ khi `file` là text |
| `autoFixed` | Bool | có | engine đã tự sửa chưa |
| `blocking` | Bool | có | engine đã tính sẵn: `severity == "error" && !autoFixed` |

```json
{"v":1,"seq":4,"type":"issue","severity":"error","category":"icons","message":"manifest.json: icon 128 not found","file":"manifest.json","autoFixed":false,"blocking":true}
```

`blocking` do engine tính, không do app suy ra. Hiện app tự lọc
`severity == "error" && autoFixed != true` (`CompatibilityCheck.swift:83-85`);
sau contract này app chỉ đọc `blocking`. Một nguồn sự thật, không hai.

### 3.3 `transform`

Một thay đổi engine đã thực hiện trên source. Đây là event quan trọng nhất để
report trung thực.

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `id` | String | có | id ổn định của transform, ví dụ `manifest.background.service_worker` |
| `file` | String | có | đường dẫn tương đối |
| `quirk` | String | không | id bản ghi trong registry đã kích hoạt transform này |
| `status` | String | có | `applied` \| `skipped` \| `degraded` \| `failed` |
| `reason` | String | khi `status != applied` | mã lý do, không phải câu |
| `before` | String | không | trích đoạn trước, đã cắt ngắn |
| `after` | String | không | trích đoạn sau, đã cắt ngắn |
| `diffBytes` | Int | có | số byte thay đổi, đo thật |
| `budgetBytes` | Int | có | ngân sách của transform này, lấy từ registry |

```json
{"v":1,"seq":9,"type":"transform","id":"manifest.background.service_worker","file":"manifest.json","quirk":"MV3_SERVICE_WORKER","status":"applied","diffBytes":42,"budgetBytes":4096}
```

```json
{"v":1,"seq":10,"type":"transform","id":"api.webRequest.blocking","file":"background.js","quirk":"WEBREQUEST_BLOCKING","status":"degraded","reason":"NO_SAFARI_EQUIVALENT","diffBytes":0,"budgetBytes":0}
```

`status: "degraded"` là bắt buộc phải phát, kể cả khi `diffBytes` bằng 0. Một
tính năng mất chức năng mà không có event là vi phạm mục 1.4.

Ba post-condition (parse check, idempotency, diff budget) fail thì transform phát
`status: "failed"` **và** một event `error` tương ứng, `blocking: true`. Không
được cài một app có transform failed.

### 3.4 `artifact`

Một file engine đã tạo ra.

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `kind` | String | có | `app` \| `appex` \| `report` \| `log` |
| `path` | String | có | tuyệt đối |
| `bundleID` | String | không | khi `kind` là `app`/`appex` |
| `signed` | Bool | không | |
| `adhoc` | Bool | không | ký ad-hoc, không có team |

```json
{"v":1,"seq":20,"type":"artifact","kind":"app","path":"/Applications/Demo.app","bundleID":"com.agentduck.demo","signed":true,"adhoc":true}
```

`kind: "app"` thay hoàn toàn việc dò chuỗi `Installed → ` /
`Installed: ` (`Sources/Core/ConversionRequest.swift:158-168`). App lấy path từ
đây và ghi vào history.

### 3.5 `result`

Kết thúc thành công. Đúng một event `result` hoặc một event `error` blocking,
không bao giờ cả hai, không bao giờ không có.

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `ok` | Bool | có | luôn `true` trong event này |
| `appPath` | String | có | trùng `path` của `artifact` kind `app` |
| `bundleID` | String | không | |
| `durationMs` | Int | có | |
| `counts` | Object | có | `{transforms, degraded, issues, blockingIssues}` |
| `reportPath` | String | có | report là sản phẩm chính, luôn có |

```json
{"v":1,"seq":30,"type":"result","ok":true,"appPath":"/Applications/Demo.app","bundleID":"com.agentduck.demo","durationMs":41230,"counts":{"transforms":12,"degraded":1,"issues":2,"blockingIssues":0},"reportPath":"/Users/me/Library/Application Support/Vibeduck/reports/2026-01-01T10-00-00.json"}
```

Bất biến kiểm được: `counts` phải bằng số event cùng loại đã phát trong phiên.
App đối chiếu; lệch thì hiện cảnh báo trong report chứ không im lặng.

### 3.6 `error`

Kết thúc thất bại, hoặc một lỗi không chặn giữa phiên.

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `code` | String | có | SCREAMING_SNAKE, mục 5 |
| `message` | String | có | tiếng Anh, cho log và report; app không parse |
| `detail` | String | không | output thô của công cụ, cho report |
| `blocking` | Bool | có | `true` = phiên dừng |
| `fix` | String | không | id gợi ý sửa, app ánh xạ sang copy |
| `phase` | String | không | phase lúc lỗi xảy ra |

```json
{"v":1,"seq":31,"type":"error","code":"BUILD_FAILED","message":"xcodebuild exited 65","detail":"error: No signing certificate ...","blocking":true,"fix":"OPEN_XCODE_SETTINGS","phase":"building"}
```

`blocking: false` cho phép engine báo lỗi đã tự phục hồi (ví dụ một transform
fail nhưng có fallback) mà phiên vẫn đi tiếp. App ghi vào report, không đổi phase.

## 4. Phase

Enum phase của contract **trùng đúng** enum `ConvertPhase`
(`Sources/ConvertPhase.swift:4-5`), cùng thứ tự, cùng `rawValue`. Không thêm,
không bớt, không đổi tên. Lý do: `ConvertPhase` đã là từ vựng của UI, và
`fraction` (`:52-62`) tính tiến trình từ `track` (`:10`).

| `rawValue` | Phase | Ai phát | Có trong `track` |
|---|---|---|---|
| 0 | `idle` | app | không |
| 1 | `checking` | app, engine (tuỳ chọn) | không |
| 2 | `extracting` | engine | có |
| 3 | `reading` | engine | có |
| 4 | `staging` | engine | có |
| 5 | `packaging` | engine | có |
| 6 | `building` | engine | có |
| 7 | `installing` | engine | có |
| 8 | `finishing` | app | không |
| 9 | `done` | app | không |
| 10 | `failed` | app | không |

`checking` hiện do app đặt khi probe Xcode và signing
(`Sources/ConverterViewModel.swift:345`). Engine được phép phát nó nếu nó tự
preflight; app giữ nguyên giá trị đã có nếu engine không phát.

### Phase chỉ tiến, không lùi

Đây là bất biến của contract, không phải quy ước:

- Engine phát `phase` với `rawValue` **tăng nghiêm ngặt**. Không phát lại phase
  đã qua, không quay lại.
- App vẫn giữ guard hiện tại: chỉ nhận `next.rawValue > currentPhase().rawValue`
  (`Sources/Conversion/ConversionPipeline.swift:154`). Guard này ở lại sau khi
  chuyển sang JSONL, vì nó bảo vệ UI khỏi engine hỏng, không phải để bù cho prose.
- Một phase bị bỏ qua là hợp lệ (engine nhảy từ `reading` sang `building` nếu
  không có gì để stage). Phase lùi là vi phạm contract.

## 5. Error codes

Thay hoàn toàn bảng `knownFailures` prefix-match
(`Sources/Conversion/ConversionPipeline.swift:194-200`). Năm mục cũ ánh xạ 1-1
sang năm code đầu tiên dưới đây; phần còn lại là những gì engine native cần mà
prose cũ không phân biệt được.

Cột "fix" là giá trị `error.fix` (engine phát, mặc định suy từ code như
`Contract.swift`). App **không** dùng nó để chọn câu copy — nó chọn theo `code`
(mục 10, điểm 5). Cột "blocking" là giá trị mặc định của `error.blocking`.

| Code | Bắn khi | Message mặc định | Fix | Blocking |
|---|---|---|---|---|
| `BUILD_FAILED` | `xcodebuild` trả về khác 0 | `xcodebuild exited <code>` | `OPEN_XCODE_SETTINGS` | có |
| `PACKAGER_NO_OUTPUT` | `safari-web-extension-packager` chạy xong nhưng không có `.appex` | `the packager produced no appex` | `RETRY_OR_REPORT` | có |
| `BUNDLE_ID_MISMATCH` | bundle id của `.appex` khác id app yêu cầu | `appex bundle id does not match the app` | `RETRY_OR_REPORT` | có |
| `INPUT_NOT_FOUND` | `inputPath` không tồn tại | `input not found: <path>` | `CHOOSE_INPUT` | có |
| `CONVERSION_INCOMPLETE` | engine thoát mà chưa tới `installing` | `conversion did not complete` | `RETRY_OR_REPORT` | có |
| `INPUT_UNREADABLE` | input không đọc được: zip/crx hỏng, không giải nén được; hoặc thư mục unpacked quá giới hạn (số entry / tổng dung lượng) hoặc chứa symlink | `cannot read the archive` | `CHOOSE_INPUT` | có |
| `INPUT_UNSUPPORTED` | không có `manifest.json` ở gốc | `not a browser extension` | `CHOOSE_INPUT` | có |
| `MANIFEST_INVALID` | `manifest.json` không dùng được: hoặc không parse được, hoặc parse được nhưng thiếu field bắt buộc / sai kiểu (ví dụ không có `version`) | nêu đúng lỗi: `manifest.json has no <field>`, `manifest.json's <field> is not <expected>`, `manifest.json is not a JSON object` | `RETRY_OR_REPORT` | có |
| `COMPAT_BLOCKING` | analyzer tìm thấy lỗi blocking | `the extension has blocking errors` | `NONE` | có |
| `SIGNING_NO_IDENTITY` | `xcodebuild` hỏng vì lý do ký (log có "signing certificate" hoặc "signing identity") | `no signing identity for team <id>` | `OPEN_XCODE_SETTINGS` | có |
| `SIGNING_FAILED` | `codesign` khác 0 | `codesign exited <code>` | `OPEN_XCODE_SETTINGS` | có |
| `XCODE_NOT_READY` | Xcode thiếu, chưa chọn, chưa first-launch — chỉ route `--packaging xcode`, route template mặc định không cần Xcode nên không bao giờ phát mã này | `Xcode is not ready` | `OPEN_XCODE_SETTINGS` | có |
| `INSTALL_FAILED` | copy vào `/Applications` thất bại, hoặc PlugInKit không xác nhận đăng ký appex trong ~15 giây | `could not install to <dir>` hoặc `the app was copied but not registered` | `RETRY_OR_REPORT` | có |
| `REPORT_WRITE_FAILED` | không ghi được report | `could not write the report` | `NONE` | có |
| `PARSE_CHECK_FAILED` | kết quả transform không còn parse được | `transform broke <file>` | `RETRY_OR_REPORT` | có |
| `IDEMPOTENCY_FAILED` | chạy transform lần hai vẫn đổi file | `transform is not idempotent: <id>` | `RETRY_OR_REPORT` | có |
| `TRANSFORM_BUDGET_EXCEEDED` | `diffBytes > budgetBytes` | `transform changed <n> bytes, budget <m>` | `RETRY_OR_REPORT` | có |
| `CONTRACT_VERSION_UNSUPPORTED` | không thoả thuận được version (mục 7) | `engine speaks contract <a>, app needs <b>` | `REINSTALL_APP` | có |
| `ENGINE_MISSING` | không tìm thấy helper binary trong bundle | `engine missing from the app bundle` | `REINSTALL_APP` | có |
| `ENGINE_PROTOCOL_VIOLATION` | stdout có dòng không phải JSON, hoặc `seq` nhảy | `engine broke the contract` | `REINSTALL_APP` | có |
| `INTERNAL` | lỗi engine không phân loại được | `internal engine error` | `RETRY_OR_REPORT` | có |

Luật đặt tên: `<ĐỐI TƯỢNG>_<HÀNH ĐỘNG>` hoặc `<ĐỐI TƯỢNG>_<TRẠNG THÁI>`, danh từ
trước. Không dùng tên riêng của một engine có sẵn. Không tái dùng code cho nghĩa khác —
thêm code mới thì thêm dòng, không đổi nghĩa code cũ.

`ENGINE_MISSING` và `ENGINE_PROTOCOL_VIOLATION` do **app** phát, không do engine:
engine không thể báo mình không tồn tại. Chúng nằm trong cùng bảng để UI chỉ có
một đường xử lý lỗi.

## 6. Exit codes

| Code | Nghĩa | App làm gì |
|---|---|---|
| 0 | thành công | đọc `result`, ghi history |
| 1 | lỗi engine | đọc `error` cuối cùng, hiện failure card |
| 2 | lỗi tham số | nếu có `error` với `CONTRACT_VERSION_UNSUPPORTED` thì hiện "cài lại app"; không thì coi là bug của app và hiện `ENGINE_PROTOCOL_VIOLATION` |
| 128 + signal | bị dừng bởi signal (130 cho `SIGINT`, 143 cho `SIGTERM` — cách app dừng một run) | không hiện lỗi, không ghi stats; app tự đánh dấu lần chạy là cancel, không đọc con số này |

Exit 2 có hai nguyên nhân và app phân biệt bằng event, không bằng exit code: một
engine quá cũ không đọc được argv của app cũng thoát 2 mà không phát gì. Trường
hợp đó rơi vào nhánh `ENGINE_PROTOCOL_VIOLATION`, đúng như mong muốn — nó *là*
một vi phạm contract.

Exit code là tín hiệu thô. **Nguồn sự thật là event cuối cùng**, không phải exit
code: một phiên có thể exit 0 mà vẫn có `issue` blocking nếu engine quyết định
cài rồi báo. App đọc event trước, exit code sau, và hai cái lệch nhau thì event
thắng.

### Cancel semantics

1. App gửi `SIGTERM` tới **process group** của engine, không chỉ process
   (`Sources/Core/ProcessSupervisor.swift:475`). Group là bắt buộc vì engine
   spawn `xcodebuild` và `codesign`; giết mỗi engine sẽ bỏ lại con mồ côi.
2. Engine bắt `SIGTERM`/`SIGINT`
   (`Engine/Sources/EngineCore/Subprocess.swift:296`, cài một lần ở
   `EngineMain/main.swift`), signal tiếp vào group của từng tool đang chạy, chờ 2
   giây rồi `exit(128 + signal)` — 143 cho `SIGTERM`. Nó **không** dọn thư mục tạm
   trên đường này: một process chết vì signal không chạy `defer`, nên lần chạy sau
   mới quét thư mục cũ (`Runner.removeStaleWorkspaces`, chỉ xoá thư mục quá một
   ngày để không giết một engine khác đang chạy).
3. App chờ tối đa `ProcessSupervisor.killGrace` = 5 giây
   (`Sources/Core/ProcessSupervisor.swift:71`), sau đó `SIGKILL` cả group.
4. App không hiện lỗi và không ghi `ConversionStat` cho lần bị cancel
   (`Sources/Core/ConversionStats.swift:13-22` — `Outcome` không có case cancel).

Engine **không được** phát `error` khi bị cancel. Nó chỉ thoát bằng `128 + signal`.
Lý do: cancel là hành động của user, không phải sự cố; một event `error` sẽ khiến
app phải phân biệt "lỗi thật" với "lỗi do mình vừa giết", và đó là chỗ bug nằm.

Con số đó là tín hiệu thô cho người chạy engine bằng tay, không phải thứ app đọc:
app biết mình vừa dừng group nên tự đánh dấu lần chạy là cancel, và
`Tests/ExtensionUpdaterCancelTests.swift` pin đúng 143 trên đường đó. `ExitCode`
(`Engine/Sources/EngineCLI/Runner.swift:5-10`) vẫn khai `cancelled = 130`, giá trị
của `SIGINT` — nó là tên gọi, không phải con số duy nhất engine có thể thoát khi bị
dừng.

Nếu engine đã phát `result` rồi mới nhận `SIGTERM`, nó vẫn thoát 143 nhưng app đã
có `result` và coi phiên là xong. Thứ tự này do app xử lý: `result` thắng.

## 7. Version negotiation

App truyền `--contract-version <N>`, N là version cao nhất app biết. Hiện tại
`N = 1`.

Quy tắc:

1. Engine trả lời bằng version cao nhất nó hỗ trợ mà `<= N`. Version đó là giá trị
   `v` trên **mọi** dòng nó phát.
2. Engine không hỗ trợ được N và cũng không có version nào `<= N` thì phát một
   event `error` với `code: "CONTRACT_VERSION_UNSUPPORTED"`, `blocking: true`, rồi
   `exit(2)`. Đây là trường hợp duy nhất engine phát JSONL trước khi biết chắc
   version — nó dùng `v` của chính nó, và app phải đọc được dòng đó dù `v` lạ.
3. App kiểm `v` trên dòng đầu tiên. `v > N` → `ENGINE_PROTOCOL_VIOLATION`, giết
   engine. `v < N` → chạy tiếp ở chế độ degraded (xem dưới).
4. App kiểm `v` trên **mọi** dòng. Một dòng có `v` khác dòng đầu là vi phạm.

### Tương thích ngược

| Thay đổi | Có bump `v` không |
|---|---|
| Thêm field optional vào một event | không |
| Thêm `type` mới | không |
| Thêm `code` mới vào bảng lỗi | không |
| Thêm giá trị mới cho `status`, `severity`, `kind` | không |
| Đổi tên field, đổi kiểu field, bỏ field bắt buộc | có, `v + 1` |
| Đổi nghĩa một `code` đã có | có, `v + 1` |
| Đổi thứ tự hoặc `rawValue` của phase | có, `v + 1` |

App **bắt buộc** bỏ qua field lạ và `type` lạ. Đó là toàn bộ cơ chế cho phép bump
không cần bump.

### Engine cũ hơn app

App và engine nằm cùng một bundle nên lệch version là bất thường — chỉ xảy ra khi
ai đó thay binary hoặc hạ cấp app. Cách xử lý:

- `v < N`: app chạy tiếp nhưng **tắt những tính năng cần field chỉ có ở version
  cao hơn**. Cụ thể, app giữ một bảng `feature → version tối thiểu` và kiểm trước
  khi dùng field đó. Đây chính là cơ chế `CLIRunner.Feature` +
  `CLIRunner.cliAtLeast` hôm nay (`Sources/CLIRunner.swift:36-50`), đổi khoá từ
  số hiệu semver của engine sang số hiệu contract.
- Không có version nào dùng được: `CONTRACT_VERSION_UNSUPPORTED`, exit 2, app hiện
  "cài lại app".

Điều contract này **không** làm: không thương lượng từng field, không có handshake
hai chiều. Một con số, một lần, ở argv.

## 8. Ánh xạ từ code hiện tại

Bảng này là đầu vào cho adapter ở Giai đoạn F. Mỗi dòng là một chỗ đang parse text
và thứ thay thế nó.

| Vị trí hiện tại | Đang làm gì | Thay bằng |
|---|---|---|
| `ConvertPhase.detect(from:)`<br>`Sources/ConvertPhase.swift:65-73` | sáu lần `line.contains` trên prose | event `phase`; hàm này bị xoá |
| `ConversionPipeline.receive(_:generation:)`<br>`Sources/Conversion/ConversionPipeline.swift:145-157` | stripANSI → phát `.line` → dò installed → dò phase | decode JSONL, switch theo `type`, phát `Event` tương ứng |
| `ConversionOutput.stripANSI`<br>`Sources/Core/ConversionRequest.swift:136-156` | xoá CSI escape | xoá hẳn; JSONL không có ANSI |
| `ConversionOutput.installedPath(from:)`<br>`Sources/Core/ConversionRequest.swift:158-168` | dò `Installed → ` / `Installed: ` | event `artifact` với `kind: "app"` |
| `ConversionPipeline.errorReason(in:)`<br>`Sources/Conversion/ConversionPipeline.swift:298-307` | nhận diện tiền tố `✗` | event `error` |
| `ConversionPipeline.knownFailures`<br>`Sources/Conversion/ConversionPipeline.swift:194-200` | prefix-match 5 mục | bảng code ở mục 5 |
| `ConversionPipeline.failureText(for:)`<br>`Sources/Conversion/ConversionPipeline.swift:187-190` | ghép `causeKey` + `fixKey` | `code` → `failure.cause.*`, `fix` → `failure.fix.*` |
| `FailureReason`<br>`Sources/Conversion/ConversionPipeline.swift:18-22` | `raw` + hai copy key | `{code, message, fix}`; `raw` thành `message` |
| `CompatibilityCheck.refusal(inLog:)`<br>`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:66-91` | dò `blocking error(s)`, bóc bullet `• [cat]` | event `issue` với `blocking: true` |
| `CompatibilityCheck.verdict(fromLog:)`<br>`.../CompatibilityCheck.swift:92-94` | như trên | như trên |
| `CompatibilityCheck.verdict(fromLog:)`<br>`.../CompatibilityCheck.swift:59-91` | decode `{issues:[{severity,category,message,autoFixed}]}` | giữ nguyên shape, thêm `blocking`; đây là đường đã đúng sẵn |
| `ConverterViewModel.finishRun(_:)`<br>`Sources/ConverterViewModel.swift:759-779` | đọc `logLines` để tìm refusal | đọc danh sách `issue` đã nhận trong phiên |
| `ConverterViewModel.finishUserPhase(code:failure:)`<br>`Sources/ConverterViewModel.swift:796-830` | `failureSummary` từ `FailureReason` | từ `error.code` + `error.fix` |
| `CLIRunner.Feature` / `cliAtLeast`<br>`Sources/CLIRunner.swift:36-50` | gate flag theo semver engine | gate theo `--contract-version` |
| `CLIRunner.RunError.nodeNotFound`<br>`Sources/CLIRunner.swift:360-375` | thiếu runtime cũ | không còn; binary thiếu → `ENGINE_MISSING` |
| `CLIRunner.resolveNode()`<br>`Sources/CLIRunner.swift:82-95` | tìm runtime cũ, fallback `which` | xoá; engine là binary trong bundle |
| `CLIRunner.resolveCLIScript()`<br>`Sources/CLIRunner.swift:69` | tìm bundle JavaScript cũ | tìm helper binary trong `Contents/Resources/` |
| `CLIRunner.invocation(node:cli:args:)`<br>`Sources/CLIRunner.swift:469-481` | argv = `[cli.js] + args`, cwd = engine root | argv = `args`, cwd = thư mục tạm của phiên |
| `ConversionRequest.arguments(cliVersion:)`<br>`Sources/Core/ConversionRequest.swift:93-109` | dựng argv cho CLI cũ | dựng argv mới, thêm `--contract-version` |

Những gì **giữ nguyên**, không đụng:

- `CLIRunner` — kế hoạch là giữ class spawn subprocess này và chỉ đổi thứ nó
  spawn. Code đã đi khác: `CLIRunner` **không còn conform `ConversionEngine`**,
  đường chạy thật là `NativeEngine`, và các resolver của runtime cũ trả `nil` trong
  một bundle đã build.
- `ConversionEngine` protocol (`ConversionPipeline.swift:9`) — chữ ký đủ dùng,
  `onLine` chỉ đổi nghĩa từ "một dòng log" sang "một dòng JSONL".
- `CLILease` (`Sources/Core/CLILease.swift:16`) — slot engine vẫn là một, vẫn
  `flock` xuyên process.
- `ProcessSupervisor` — vẫn là nơi spawn, vẫn SIGTERM rồi SIGKILL.
- `ConversionPipelineTests` — vẫn là mười test, nhưng fixture **chưa** đổi: chúng
  vẫn in prose, nên mười test đó đang kiểm nhánh prose. Đổi fixture là việc còn lại
  của Giai đoạn F ([../architecture/migration.md](../architecture/migration.md) §8).
- `ConversionStats.Outcome` — `engineLaunchFailed` vẫn dùng cho `ENGINE_MISSING`.

## 9. Một phiên đầy đủ

Phiên dưới đây là **ví dụ chuẩn của hợp đồng**, không phải bản chép nguyên văn:
nó viết tay để cho thấy đủ sáu loại event cùng nhánh `--install`. Một phiên thật
hôm nay đi hết `extracting → reading → staging → packaging → building`, sinh
`.appex`, `.app` và report rồi kết thúc bằng `result` với exit 0; bản chép nguyên
văn ở [../runbook/engine.md](../runbook/engine.md) §3, và chỗ nào hai bên lệch thì
runbook đúng. Nhánh `installing` là phần duy nhất ở đây chưa ai chạy lại trên máy
sạch — chạy nó là cài một app Demo thật vào `/Applications`.

### Input

```
/Applications/Agent Duck.app/Contents/Resources/engine/vibeduck-engine \
  /tmp/demo.zip \
  --install \
  --team auto \
  --app-name Demo \
  --bundle-id com.agentduck.demo \
  --contract-version 1
```

`inputPath` (tham số positional đầu tiên) là **hoặc** một archive `.zip`/`.crx`, **hoặc** một thư mục extension đã giải nén (unpacked) — app stage thư mục như vậy cho luồng nhập từ trình duyệt và cho bản sao có seed cài đặt. Thư mục được copy nguyên cây vào workspace với cùng giới hạn với archive (tối đa 20.000 entry và 500 MB tổng dung lượng, đếm trước khi ghi byte nào) và từ chối symlink giống như entry symlink trong zip (`Engine/Sources/EngineArchive/Archive.swift`, `copyTree`).

`--team` nhận ba dạng: một team id cụ thể, `auto` để lấy identity Apple
Development đầu tiên, và `adhoc` để **ép** ký ad-hoc kể cả khi máy có identity —
`adhoc` được parse thành nil, đúng giá trị mà stage packaging vốn đã hiểu là
ad-hoc.

Team id cụ thể là một **nguyện vọng**, không phải điều kiện: nếu không identity
nào trong keychain khớp (id còn trong cache tài khoản Xcode nhưng certificate đã
mất — cache sống lâu hơn cert), engine rơi về đúng đường của `auto` — identity
Apple Development đầu tiên, không có thì ad-hoc — và bắn một `issue` severity
`warning`, category `signing`, message
`no signing identity for team <id>; signing <ad-hoc | team <id>> instead`. Phiên
vẫn exit 0. Vì vậy `SIGNING_NO_IDENTITY` giờ chỉ còn đến từ một lần build hỏng vì
ký, không còn từ tham số dòng lệnh.

### stdout

```
{"v":1,"seq":1,"type":"phase","phase":"extracting","detail":"demo.zip"}
{"v":1,"seq":2,"type":"phase","phase":"reading"}
{"v":1,"seq":3,"type":"issue","severity":"warning","category":"api","message":"chrome.tabs.executeScript is deprecated","file":"background.js","line":12,"autoFixed":false,"blocking":false}
{"v":1,"seq":4,"type":"phase","phase":"staging"}
{"v":1,"seq":5,"type":"transform","id":"manifest.background.service_worker","file":"manifest.json","quirk":"MV3_SERVICE_WORKER","status":"applied","diffBytes":42,"budgetBytes":4096}
{"v":1,"seq":6,"type":"transform","id":"api.webRequest.blocking","file":"background.js","quirk":"WEBREQUEST_BLOCKING","status":"degraded","reason":"NO_SAFARI_EQUIVALENT","diffBytes":0,"budgetBytes":0}
{"v":1,"seq":7,"type":"phase","phase":"packaging"}
{"v":1,"seq":8,"type":"phase","phase":"building"}
{"v":1,"seq":9,"type":"phase","phase":"installing"}
{"v":1,"seq":10,"type":"artifact","kind":"app","path":"/Applications/Demo.app","bundleID":"com.agentduck.demo","signed":true,"adhoc":true}
{"v":1,"seq":11,"type":"result","ok":true,"appPath":"/Applications/Demo.app","bundleID":"com.agentduck.demo","durationMs":41230,"counts":{"transforms":2,"degraded":1,"issues":1,"blockingIssues":0},"reportPath":"/Users/me/Library/Application Support/Vibeduck/reports/2026-01-01T10-00-00.json"}
```

exit 0.

### App phản ứng

| Dòng | App làm gì |
|---|---|
| `seq 1` | `phase = .extracting`, ring nhảy lên bước 1/7 |
| `seq 2` | `phase = .reading` |
| `seq 3` | ghi `issue` vào danh sách của phiên; không đổi phase, không hiện gì |
| `seq 4` | `phase = .staging` |
| `seq 5` | ghi transform `applied`; report sẽ có dòng này |
| `seq 6` | ghi transform `degraded`; **bắt buộc** hiện trong report là "tính năng bị mất" |
| `seq 7-9` | `phase` tiến tiếp |
| `seq 10` | `installedAppPath = "/Applications/Demo.app"` |
| `seq 11` | `counts` khớp số event đã nhận → ghi history, `phase = .finishing` rồi `.done` |
| exit 0 | không có gì thêm; `result` đã xử lý xong |

### Phiên thất bại

```
{"v":1,"seq":1,"type":"phase","phase":"extracting"}
{"v":1,"seq":2,"type":"phase","phase":"reading"}
{"v":1,"seq":3,"type":"issue","severity":"error","category":"icons","message":"manifest.json: icon 128 not found","file":"manifest.json","autoFixed":false,"blocking":true}
{"v":1,"seq":4,"type":"error","code":"COMPAT_BLOCKING","message":"the extension has blocking errors","blocking":true,"fix":"NONE","phase":"reading"}
```

exit 1. App: `phase = .failed`, failure card đọc `code` → copy
`failure.cause.*`, `fix: "NONE"` → không hiện nút sửa. Không đọc `message`.

### Phiên bị cancel

```
{"v":1,"seq":1,"type":"phase","phase":"extracting"}
{"v":1,"seq":2,"type":"phase","phase":"reading"}
```

`SIGTERM` → engine signal tiếp vào các tool đang chạy rồi `exit(143)`. Không có
`error`, không có `result`. App không hiện lỗi, không ghi stats, đưa `phase` về
`.idle`.

## 10. Cách kiểm chứng tài liệu này còn đúng

Chạy từng mục; mục nào đỏ thì tài liệu đã lệch code.

**1. Enum phase còn khớp không.** Mở `Sources/ConvertPhase.swift:4-5` và đối chiếu
với bảng ở mục 4. Test đã có sẵn, chạy riêng nó:

```bash
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' \
  -only-testing:VibeduckTests/ConvertPhaseDetectTests
```

`ConvertPhaseDetectTests.testTrackRunsInConversionOrder` khẳng định `track` đúng
thứ tự và `rawValue` tăng dần. Nếu ai thêm phase, test này đỏ trước khi tài liệu
kịp sai.

**2. Không còn chỗ nào parse prose.** Sau Giai đoạn F, lệnh này phải không ra gì:

```bash
grep -rn 'line.contains("Extracting \|line.contains("Loaded \\"\|Installed → \|hasPrefix("✗")' Sources/
```

Còn kết quả nghĩa là adapter chưa xong, và mục 8 chưa đúng.

**3. Fixture JSONL khớp contract.** Thêm `Engine/Tests/Fixtures/contract/session-ok.jsonl`
chứa đúng khối stdout ở mục 9. Test decode từng dòng, khẳng định: mọi dòng parse
được, `seq` liên tục từ 1, `v` bằng nhau, `type` thuộc sáu loại, và dựng lại được
`[.extracting, .reading, .staging, .packaging, .building, .installing]`. Đó là sáu
phase của fixture; `ConversionPipelineTests.testSuccessfulRunReportsEachPhaseTheInstalledPathAndTheExit`
chỉ khẳng định năm phase `[.reading, .staging, .packaging, .building, .installing]`
(`Tests/ConversionPipelineTests.swift:17-26`), vì harness đặt `screenPhase = .extracting`
từ đầu nên `.extracting` không được phát lại.

**4. Cancel cho ra 128 + signal.** Fixture `Tests/Fixtures/fake-cli/trap-term-sleep.sh`
trap `SIGTERM` bằng `exit 143`, đúng con số engine tự thoát khi bị dừng. Test khẳng
định exit code 143 trên đường cancel và không có event `error`.

```bash
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' \
  -only-testing:VibeduckTests/ConversionPipelineTests
```

**5. Bảng error code không lệch copy table.** App dựng câu copy cho một failure từ
`code`, không từ `fix`: `ConversionPipeline.knownCodes`
(`Sources/Conversion/ConversionPipeline.swift:340-347`) ánh xạ sáu code sang một cặp
`(failure.cause.*, failure.fix.*)`, và một code không có trong bảng thì card hiện
câu của engine kèm `detail`. `error.fix` được decode vào `Failure.fix`
(`EngineEvent.swift:165`) nhưng hôm nay không nơi nào đọc — nó là dữ liệu cho client
khác, không phải khoá copy.

Nên kiểm là **cặp key có tồn tại**: `copy` trả lại chính key khi bảng không định
nghĩa nó, tức là card hiện một chuỗi có dấu chấm. Hai lệnh:

```bash
python3 -I scripts/gen-copy.py --check
bash scripts/test-localization-literals.sh
```

Lệnh thứ hai quét mọi literal `copy("…")`/`T("…")`/`CopyText("…")` trong `Sources/`
và đỏ khi một key không có trong `Resources/Localization/copy/*.json`. Tên key đi
theo *lỗi* (`build_failed`, `packager`, `input_missing`, `input_unreadable`,
`retry_or_report`), không theo *fix id*: cột Fix ở mục 5 là thứ engine phát trên
dây, không phải tên khoá copy.

**6. Exit code 2 và 128 + signal không bị nuốt.** `ProcessSupervisor` trả `exitCode`
thô; test `ProcessSupervisorTests` đã phủ việc dừng group. Nếu ai thêm một lớp map
exit code ở giữa, mục 6 sai và test đó là chỗ phát hiện.

**7. Version negotiation.** Test một engine giả trả `v: 2` khi app xin `1`: app phải
phát `ENGINE_PROTOCOL_VIOLATION` và giết process. Test ngược lại, engine trả `v: 0`:
app chạy tiếp và tắt tính năng cần `v >= 1`.

**8. Report không im lặng.** Với phiên ở mục 9, `counts.transforms` phải bằng số
dòng `transform` trong stdout (2) và `counts.degraded` bằng số dòng có
`status: "degraded"` (1). Test đối chiếu hai con số này từ chính fixture — nếu
engine bắt đầu bỏ event, test đỏ.

## 11. Trạng thái implement

Bảng này ghi theo cây làm việc ngày 2026-11-24 (HEAD `faa3bfa`, cộng phần docs
chưa commit). Cột "kiểm bằng" là lệnh đọc lại trạng thái thật — khi bảng và lệnh
lệch nhau, lệnh đúng và bảng phải sửa.

### Phía engine

Cột "trạng thái" nói về **cấu trúc**: kiểu dữ liệu đã có, và stage nào phát nó.
Phần nào của pipeline đã chạy được thì đọc bằng lệnh ở cột cuối — cây làm việc đổi
nhanh hơn tài liệu.

| Phần | Trạng thái | Ở đâu | Kiểm bằng |
|---|---|---|---|
| §2 transport: JSONL trên stdout, flush từng dòng, stderr thô, không đọc stdin | có | `Engine/Sources/EngineCore/Emitter.swift`, `Engine/Sources/EngineCLI/Runner.swift` | `swift test --package-path Engine --filter RunnerTests` |
| §2 envelope `v`, `seq`, `type`, `phase` | có | `Engine/Sources/EngineCore/Contract.swift` | `--filter ContractTests` |
| §3.1 `phase` | có | `Engine/Sources/EngineCore/Pipeline.swift` | phiên thật, runbook §3 |
| §3.2 `issue` | có, hai nguồn: plan rỗng, và manifest rewrite | `Pipeline.swift`, `Engine/Sources/EngineCore/Emit.swift` | phiên thật |
| §3.3 `transform` | có, kèm `diffBytes`/`budgetBytes` đo thật | `Pipeline.swift`, `Engine/Sources/EngineCore/TransformRunner.swift` | `--filter TransformTests` |
| §3.4 `artifact` | có; một phiên thật phát ba `kind`: `appex`, `app`, `report`, cả ba ở phase `building` | `Contract.swift`, `Packaging.swift` | phiên thật, runbook §3 |
| §3.5 `result` | có; dòng cuối phiên, phase `building`, kèm `counts` và `reportPath` | `Contract.swift` | phiên thật, runbook §3 |
| §3.6 `error` | có, kể cả `fix` mặc định theo code | `Contract.swift`, `Runner.swift` | `--filter ContractTests` |
| §4 enum phase khớp `ConvertPhase` | có, có test khẳng định thứ tự và `rawValue` | `Contract.swift`, `Stage.swift` | `--filter ContractTests` |
| §5 bảng error code + `fix` + `blocking` | đủ 21 code dạng enum kèm default; code nào gặp được thì đọc theo **stage** ở runbook §7 | `Contract.swift` | `--filter ContractTests` |
| §6 exit 0/1/2 | có | `Engine/Sources/EngineCLI/Runner.swift` | runbook §5 |
| §6 exit 128+signal và workspace của run bị giết | có handler: signal tiếp vào group của tool, chờ 2 giây, `exit(128 + signal)`; workspace không bị xoá trên đường này, lần chạy sau quét thư mục cũ hơn một ngày | `Subprocess.swift:296` (`installStopForwarding`), `EngineMain/main.swift`, `Runner.swift` (`removeStaleWorkspaces`) | `grep -rn "SIGTERM\|DispatchSourceSignal" Engine/Sources/`, `grep -n removeStaleWorkspaces Engine/Sources/EngineCLI/Runner.swift` |
| §7 version negotiation | có | `Runner.swift` | `--filter RunnerTests` |
| §9 fixture phiên đầy đủ | có, và có test decode nó | `Engine/Tests/Fixtures/contract/session-ok.jsonl` | `--filter FixtureTests` |

### Phía app

| Phần | Trạng thái | Ở đâu |
|---|---|---|
| §8 decode JSONL, phát `Event` | **có, và là đường chạy thật** — `receive(_ line:)` chọn nhánh JSONL theo hình dạng dòng; `NativeEngine()` là mặc định | `Sources/Conversion/EngineEvent.swift`, `Sources/Conversion/NativeEngine.swift` |
| §8 xoá sáu phép parse text | **chưa** — `ConvertPhase.detect(from:)`, `knownFailures`, `stripANSI`, `installedPath(from:)` vẫn còn, chỉ chạy trên nhánh prose của fixture | `Sources/ConvertPhase.swift`, `Sources/Conversion/ConversionPipeline.swift`, `Sources/Core/ConversionRequest.swift` |
| §5 `ENGINE_MISSING`, `ENGINE_PROTOCOL_VIOLATION` | **có** — `ENGINE_MISSING` khi bundle không có binary, `ENGINE_PROTOCOL_VIOLATION` khi envelope sai `v`, `seq` nhảy, hoặc dòng không phải envelope | `Sources/Conversion/NativeEngine.swift:54`, `Sources/Conversion/ConversionPipeline.swift:187-219` |
| Gate `CLIRunner.Feature` theo contract version | **không còn trên đường chạy**: `nativeArguments()` chỉ gửi cờ engine có, không đọc semver | `Sources/Core/ConversionRequest.swift:75-82` |

### Ba khẳng định dễ kiểm nhất

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Engine phát đúng sáu loại type trong enum, và chỉ bốn loại có đường phát.
grep -n "case phase\|case issue\|case transform\|case artifact\|case result\|case error" \
  Engine/Sources/EngineCore/Contract.swift

# 2. App chạy engine native: mặc định là NativeEngine ở cả hai chỗ khởi tạo.
grep -rn "engine: ConversionEngine = " Sources/          # kỳ vọng: hai dòng NativeEngine()

# 3. Sáu phép parse prose còn, nhưng chỉ trên nhánh prose của fixture.
grep -n "detect(from" Sources/ConvertPhase.swift
grep -n "errorReason\|knownFailures\|installedPath" Sources/Conversion/ConversionPipeline.swift Sources/Core/ConversionRequest.swift
ls Tests/Fixtures/fake-cli/                     # fixture vẫn in prose: đây là việc còn lại của F
```

Lệnh 2 và 3 khớp trạng thái hôm nay. Khi Giai đoạn F xong (fixture đổi sang JSONL
và nhánh prose bị xoá), lệnh 3 phải rỗng.
