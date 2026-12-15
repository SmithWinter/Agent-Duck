# Runbook — engine native

Dùng khi cần chạy `vibeduck-engine` bằng tay: engine trả lời sai, một extension
convert hỏng mà app chỉ hiện failure card, hoặc cần biết engine thật sự phát ra
dòng gì trước khi sửa app hoặc sửa engine.

Hợp đồng dòng ở [../specs/engine-contract.md](../specs/engine-contract.md). Cách
engine vào bundle và cách app gọi nó ở
[../architecture/engine-subprocess.md](../architecture/engine-subprocess.md).
Giai đoạn nào đang làm ở [../architecture/migration.md](../architecture/migration.md).

Trạng thái ghi ngày 2026-12-12 (HEAD `a15f390`). Engine đi hết pipeline:
`extracting → reading → staging → packaging → building`, lắp app từ host
template có sẵn trong bundle rồi ký (ad-hoc hoặc identity đã chọn), ghi report,
rồi kết thúc bằng `result` với exit 0 — `xcodebuild` chỉ chạy khi gọi với
`--packaging xcode`. Đường chạy thật của app là engine này (`NativeEngine`),
không còn là engine node. Một phiên chạy tay mất vài giây (binary release
đo được ~1–2 giây), và nó ghi report vào
`~/Library/Application Support/Vibeduck/reports/<yyyyMMdd-HHmmss>-<id>/`.

## 1. Build binary

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# Debug, đủ để chạy tay và để swift test dùng chung.
swift build --package-path Engine

# Đường ra: ĐỪNG hardcode .build/debug — nó đổi khi build có --arch.
BIN="$(swift build --package-path Engine --show-bin-path)/vibeduck-engine"
echo "$BIN"

# Bản giống bản phát hành: release, universal, đúng thứ script build trong
# project.yml tạo ra.
swift build --package-path Engine -c release --arch arm64 --arch x86_64
lipo -archs "$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"
# kỳ vọng: x86_64 arm64
```

`--show-bin-path` in ra thư mục sản phẩm của **cùng** bộ cờ, nên luôn truyền cùng
cờ cho cả `build` và `--show-bin-path`. Trộn hai bộ cờ là cách nhanh nhất để chạy
một binary cũ mà không biết.

## 2. Bốn lệnh nền

```bash
BIN="$(swift build --package-path Engine --show-bin-path)/vibeduck-engine"

"$BIN" --help                          # prose, exit 0
"$BIN" --contract-version 1 --probe    # một dòng JSONL, exit 0
"$BIN" /tmp/demo.zip --contract-version 1   # một phiên thật, JSONL
"$BIN" /tmp/demo.zip                   # prose — xem mục 6
```

`--probe` là phép kiểm sức khoẻ rẻ nhất. Nó trả lời đúng một câu: binary này chạy
được trên máy này và nói được contract version này. Nguyên văn:

```
{"v":1,"seq":1,"type":"phase","phase":"checking","detail":"probe"}
```

exit 0.

## 3. Chạy một phiên thật

Input là một `.zip`, một `.crx`, hoặc một thư mục đã giải nén (thư mục phải chứa
`manifest.json`, hoặc chứa đúng một thư mục con chứa nó). Dựng một fixture nhỏ:

```bash
rm -rf /tmp/demo-ext /tmp/demo.zip && mkdir -p /tmp/demo-ext
cat > /tmp/demo-ext/manifest.json <<'JSON'
{ "manifest_version": 3, "name": "Demo", "version": "1.0",
  "background": { "service_worker": "background.js" } }
JSON
printf 'chrome.runtime.getURL("x");\n' > /tmp/demo-ext/background.js
(cd /tmp/demo-ext && zip -qr /tmp/demo.zip .)

"$BIN" /tmp/demo.zip --contract-version 1
```

Phiên đó in ra (nguyên văn, chép ngày 2026-11-24; chỉ đoạn UUID và timestamp
trong đường dẫn tạm được rút gọn thành `…`):

```
{"v":1,"seq":1,"type":"phase","phase":"extracting","detail":"demo.zip"}
{"v":1,"seq":2,"type":"phase","phase":"reading"}
{"v":1,"seq":3,"type":"phase","phase":"staging","detail":"6 transforms, 1 files"}
{"v":1,"seq":4,"type":"transform","phase":"staging","id":"mv3.service-worker","file":"manifest.json","status":"applied","before":"\"background.js\"","after":"{\"scripts\":[\"background.js\"],\"persistent\":false}","diffBytes":63,"budgetBytes":5}
{"v":1,"seq":5,"type":"transform","phase":"staging","id":"manifest.safari-settings","file":"manifest.json","status":"applied","after":"{\"strict_min_version\":\"16.4\"}","diffBytes":29,"budgetBytes":5}
{"v":1,"seq":6,"type":"issue","phase":"staging","severity":"warning","category":"background","message":"\"background.js\" runs as a non-persistent background page: Safari has no service worker for extensions, so state held in memory is lost when it is unloaded","file":"manifest.json","autoFixed":false,"blocking":false}
{"v":1,"seq":7,"type":"phase","phase":"packaging"}
{"v":1,"seq":8,"type":"phase","phase":"building"}
{"v":1,"seq":9,"type":"artifact","phase":"building","kind":"appex","path":"…/T/vibeduck-engine-…/build/Build/Products/Release/Demo.app/Contents/PlugIns/Demo Extension.appex","bundleID":"com.agentduck.demo.appex","signed":true,"adhoc":true}
{"v":1,"seq":10,"type":"artifact","phase":"building","kind":"app","path":"…/T/vibeduck-engine-…/build/Build/Products/Release/Demo.app","bundleID":"com.agentduck.demo","signed":true,"adhoc":true}
{"v":1,"seq":11,"type":"artifact","phase":"building","kind":"report","path":"/Users/…/Library/Application Support/Vibeduck/reports/20261124-154001-3f9a2c/CONVERSION_REPORT.json"}
{"v":1,"seq":12,"type":"result","phase":"building","ok":true,"appPath":"…/T/vibeduck-engine-…/build/Build/Products/Release/Demo.app","bundleID":"com.agentduck.demo","durationMs":30824,"counts":{"transforms":2,"degraded":0,"issues":1,"blockingIssues":0},"reportPath":"/Users/…/Library/Application Support/Vibeduck/reports/20261124-154001-3f9a2c/CONVERSION_REPORT.json"}
```

exit 0.

Năm thứ đáng đọc trong đó:

- `seq` tăng 1, không nhảy. Nhảy nghĩa là có dòng bị mất giữa engine và người đọc.
- `detail` của `staging` cho biết plan đã chọn bao nhiêu transform trên bao nhiêu
  file. Plan rỗng là hợp lệ và đi kèm một `issue` category `plan`.
- `transform` có `diffBytes` và `budgetBytes` **đo thật**. `diffBytes` lớn hơn
  `budgetBytes` là `TRANSFORM_BUDGET_EXCEEDED`, không phải một cảnh báo.
- `issue` với `blocking: false` không làm phiên hỏng. App phải hiện nó như caveat,
  không phải như lỗi (ràng buộc C10).
- `counts` của `result` khớp số dòng `transform` và số `issue` đã phát (2 và 1).
  Lệch nghĩa là engine bỏ event, và app không có cách nào biết ngoài con số này.

Phiên này **không** có `installing`: không truyền `--install` thì engine dừng ở
một `.app` trong thư mục tạm. Thêm `--install` là nó cài vào `/Applications` và
phát thêm `artifact` `kind: "app"` trỏ tới đó — đừng thêm cờ đó khi chỉ đang đọc
JSONL.

Mở `.app` đó ra thì tên trên menu bar và tiêu đề cửa sổ là tên của lần convert,
không phải `HostTemplate`: engine ghi `CFBundleDisplayName` và `CFBundleName` vào
`Info.plist` của `.app` (appex nhận cùng tên kèm hậu tố `Extension`), và template
đọc đúng key đó lúc launch. Hai
chuỗi tên nằm trong nib đã biên dịch (keyed archive, không thay được như trang
chào), nên template tự thay title của item menu và title cửa sổ — chỉ title, không
đụng cấu trúc menu hay key equivalent. Template chạy từ thư mục build của chính nó
thì vẫn mang tên cũ, vì bundle của nó là `HostTemplate`.

Cùng fixture, ba kiểu hỏng hay gặp:

```bash
"$BIN" /tmp/does-not-exist.zip --contract-version 1   # INPUT_NOT_FOUND, exit 1
head -c 200 /dev/urandom > /tmp/bad.zip
"$BIN" /tmp/bad.zip --contract-version 1              # INPUT_UNREADABLE, exit 1
zip -q /tmp/nomani.zip /tmp/nomani/a.txt
"$BIN" /tmp/nomani.zip --contract-version 1           # INPUT_UNSUPPORTED, exit 1
```

## 4. Đọc JSONL bằng jq

`jq` là công cụ của người đọc, không phải dependency của engine (ràng buộc C2 nói
về runtime trong bundle). Không có `jq` thì `grep` cũng đủ cho phần lớn câu hỏi.

```bash
# Chỉ các dòng error.
"$BIN" /tmp/demo.zip --contract-version 1 2>/dev/null | jq -c 'select(.type=="error")'

# Đúng một field, để so hai phiên.
… | jq -r 'select(.type=="phase") | "\(.seq) \(.phase)"'

# Transform nào đã đổi file, bao nhiêu byte.
… | jq -r 'select(.type=="transform") | "\(.status) \(.id) \(.diffBytes)/\(.budgetBytes)"'

# Đối chiếu bất biến của contract: seq phải là 1..n, không nhảy.
… | jq -s 'map(.seq) as $s | {count: ($s|length), first: $s[0], last: $s[-1], gaps: ([range(0; ($s|length)-1) | select($s[.]+1 != $s[.+1])]|length)}'
```

Kiểm bất biến bằng mắt cũng được, nhưng hãy kiểm: một `seq` nhảy cóc là
`ENGINE_PROTOCOL_VIOLATION` trong app, và app sẽ giết phiên chứ không bỏ qua dòng.

## 5. Version negotiation

```bash
"$BIN" --contract-version 1 --probe   # v:1, exit 0
"$BIN" --contract-version 0 --probe   # CONTRACT_VERSION_UNSUPPORTED, exit 2
"$BIN" --probe                        # prose warning, exit 1
```

| App xin | Engine trả | Exit | Nghĩa |
|---|---|---|---|
| `1` | `v:1` | 0 | bình thường |
| `999` | `v:1` | 0 | luật 1: trả version cao nhất `<= N`, nên xin cao hơn là hợp lệ |
| `0` | `v:1` cộng `error` `CONTRACT_VERSION_UNSUPPORTED` | 2 | không version nào `<= 0` |
| không cờ | không JSONL | 1 | chế độ prose, chưa viết xong |

Con số phải nhớ là **0**, không phải 999: xin 999 **không** phải lỗi. Engine hỗ
trợ đúng `[1]` (`Engine/Sources/EngineCore/Contract.swift:9-16`), nên phép kiểm
"từ chối version lạ" phải dùng 0.

## 6. Chế độ prose chưa có

Gọi engine mà không có `--contract-version` sẽ in:

```
vibeduck-engine: prose output is not implemented yet.
Pass --contract-version 1 for JSONL, or --help.
```

exit 1. Đây là trạng thái có chủ ý: chế độ prose trong hợp đồng §2 là để con người
ở terminal đọc, và nó sẽ được viết cùng lúc hoặc sau khi pipeline xong. Đừng dùng
sự tồn tại của nó như dấu hiệu engine đã xong.

## 7. Error code

Cột "stage" nói **stage nào** phát ra code đó — đó là thông tin ổn định của kiến
trúc ([../architecture/pipeline.md](../architecture/pipeline.md) §1). Stage chưa
viết thì code của nó chưa gặp được; đừng đọc bảng này như bảng tiến độ.

| Code | Phát khi | Stage | Xử lý |
|---|---|---|---|
| `INPUT_NOT_FOUND` | đường dẫn input không tồn tại | CLI, trước pipeline | kiểm lại đường dẫn; app hiện nút chọn file |
| `CONTRACT_VERSION_UNSUPPORTED` | không thoả thuận được version (§5) | CLI | cài lại app, hoặc sửa cờ khi chạy tay |
| `INPUT_UNREADABLE` | zip/crx hỏng không giải nén được; hoặc thư mục unpacked quá giới hạn (entry / dung lượng) hoặc chứa symlink; hoặc file/thư mục tồn tại nhưng không đọc được (quyền/TCC) | ingest | đọc `detail` trong dòng `error` — nó ghi rõ nguyên nhân (`notAnArchive`, `truncated`, `checksumMismatch`, `unsupportedCompression`, `symlink`, `tooManyEntries`, `tooLarge`, `cannot read <path>`); với `cannot read <path>` kiểm tra quyền ở System Settings → Privacy & Security |
| `INPUT_UNSUPPORTED` | không có `manifest.json` ở gốc (hoặc trong thư mục con duy nhất) | parse | kiểm lại đây có phải extension không |
| `MANIFEST_INVALID` | `manifest.json` không parse được, hoặc parse được nhưng thiếu field bắt buộc / sai kiểu (ví dụ không có `version`) | parse | đọc `message`: nó nêu đúng lỗi; `detail` ghi thêm tên case (`invalidJSON`, `missingField("version")`, `wrongType(...)`, `notAnObject`). Engine chấp nhận comment và trailing comma (JSONC), nên lỗi cú pháp ở đây là lỗi thật |
| `PARSE_CHECK_FAILED` | kết quả transform không còn parse được | transform | regression của tokenizer; lấy `before`/`after` trong dòng `transform` |
| `IDEMPOTENCY_FAILED` | chạy transform lần hai vẫn đổi file | transform | transform đó không idempotent; là bug của engine |
| `TRANSFORM_BUDGET_EXCEEDED` | `diffBytes > budgetBytes` | transform | budget trong registry quá chặt, hoặc transform sửa quá nhiều |
| `XCODE_NOT_READY` | Xcode thiếu, chưa chọn, chưa first-launch | emit | chỉ route `--packaging xcode`; route template mặc định (và app, vốn không truyền cờ này) không bao giờ cần Xcode |
| `BUILD_FAILED` | `xcodebuild` trả khác 0 | emit | đọc `detail`: thường là signing hoặc DerivedData |
| `PACKAGER_NO_OUTPUT` | packager chạy xong mà không có `.appex` | emit | xem log `xcodebuild` cùng phiên |
| `BUNDLE_ID_MISMATCH` | bundle id của `.appex` khác id app yêu cầu | emit | sai `--bundle-id` khi chạy tay |
| `SIGNING_NO_IDENTITY`, `SIGNING_FAILED` | không có certificate ký được, hoặc `codesign` khác 0 | emit | mở Xcode, kiểm team; app hiện nút mở Settings |
| `INSTALL_FAILED` | copy vào `/Applications` thất bại | emit | kiểm quyền ghi `/Applications` |
| `REPORT_WRITE_FAILED` | không ghi được report | report | kiểm dung lượng đĩa; report là sản phẩm chính nên đây là blocking |
| `COMPAT_BLOCKING` | analyzer tìm thấy lỗi blocking | model | đọc các dòng `issue` có `blocking: true` cùng phiên |
| `INTERNAL` | lỗi chưa phân loại. Không còn nghĩa "stage chưa viết": mọi stage đã có đường phát | mọi stage | đọc `message` và `detail`; nếu chúng trống, đó là bug engine |
| `ENGINE_MISSING`, `ENGINE_PROTOCOL_VIOLATION` | app không tìm thấy binary, hoặc stdout có dòng không phải JSON | app phát | xem mục 9 và 3; engine không tự phát hai code này |

Code nào thật sự gặp được hôm nay thì đọc từ một phiên thật (mục 3) hoặc từ test,
đừng đọc từ bảng này.

## 8. Cancel, và thư mục tạm bị bỏ lại

Hợp đồng §6 yêu cầu: `SIGTERM` → engine dọn workspace → `exit(130)`, **không**
phát `error`. App gửi `SIGTERM` cho cả process group rồi `SIGKILL` sau 5 giây
(`Sources/Core/ProcessSupervisor.swift:71`, `:475-479`).

Hôm nay engine **chưa cài signal handler** — chỉ có `case cancelled = 130` trong
enum exit code (`Engine/Sources/EngineCLI/Runner.swift:9`). Hệ quả khi chạy tay:

```bash
"$BIN" /tmp/demo.zip --contract-version 1 & PID=$!; sleep 0.5; kill -TERM $PID; wait $PID
echo "exit=$?"     # 143 hôm nay (128+15), không phải 130
ls -d "${TMPDIR:-/tmp}"/vibeduck-engine-* 2>/dev/null
```

Thư mục `vibeduck-engine-<UUID>` nằm lại, vì `defer` dọn nó không chạy sau
`SIGTERM`. Dọn bằng tay:

```bash
rm -rf "${TMPDIR:-/tmp}"/vibeduck-engine-*
```

Đừng dọn khi app đang convert: engine đang chạy dùng đúng thư mục đó.

## 9. Chạy tay khi app đang chạy

Một lần chạy tay **không** lấy `engine.lock` (`Sources/Core/CLILease.swift:16-81`
— chỉ app lấy). Hai điều đó kéo theo:

- Chạy tay song song với app là an toàn cho các stage đọc (`ingest`, `parse`,
  `model`, `plan`, `transform`) vì mỗi lần chạy có workspace riêng dưới `TMPDIR`.
- Route `--packaging xcode` **không** an toàn để chạy song song: hai `xcodebuild`
  trên cùng máy giành DerivedData và cùng ký một `.appex`. Route template mặc định
  chỉ copy host template rồi `codesign`, nên hai phiên song song vẫn dùng workspace
  riêng dưới `TMPDIR`. Muốn chắc chắn, dừng app trước khi chạy tay một phiên đầy đủ.

Chạy tay cũng **không** đi qua preflight của app (signing gate), nên một phiên tay
có thể đi xa hơn phiên app rồi hỏng ở chỗ app đã chặn từ đầu. Đó là hành vi đúng:
gating là việc của app (`Sources/Conversion/SigningService.swift`). Xcode không phải
preflight của convert nữa; trạng thái Xcode chỉ còn dùng cho thẻ tạo chứng chỉ ký
(`Sources/Core/ToolchainProbe.swift`).

## 10. Test

```bash
# Toàn bộ suite của engine. Hôm nay: 375 test, 0 fail, 3 skip.
swift test --package-path Engine

# Một nhóm.
swift test --package-path Engine --filter InvocationTests
swift test --package-path Engine --filter ArchiveTests
swift test --package-path Engine --filter QuirkFixtureTests
swift test --package-path Engine --filter CorpusTests
```

`swift test` **không** nằm trong `scripts/test.sh` — script đó chỉ chạy XCTest của
app, appcast, dry-run release và parity copy. Chạy cả hai khi sửa ranh giới:

```bash
bash scripts/test.sh
swift test --package-path Engine
```

`CorpusTests` đọc `Resources/engine/dist` làm corpus JavaScript thật
(`Engine/Tests/EngineCLITests/CorpusTests.swift:28`) và tự `XCTSkip` khi thư mục
đó vắng (`:34`). Hôm nay thư mục đó **đã bị gỡ** cùng đường node, nên ba test của
nó là ba dòng skip trong con số 375 — đừng đọc "xanh" thành "đã kiểm".

## 11. Sự cố thường gặp

| Triệu chứng | Nguyên nhân thường gặp | Kiểm bằng |
|---|---|---|
| Không có dòng nào trên stdout, exit 1 | thiếu `--contract-version` | mục 6 |
| Dòng đầu `v` khác dòng sau | hai nguồn ghi vào cùng stdout, hoặc engine bị thay giữa phiên | `jq -s 'map(.v)|unique'` |
| `seq` nhảy | output bị cắt (ai đó `head`, hoặc pipe chết) | mục 4 |
| `phase` lùi | engine phát sai thứ tự; là bug, không phải tính năng | so `seq` của các dòng `phase` |
| `ENGINE_MISSING` trong app | binary không có trong bundle, hoặc không có bit thực thi | `ls -l "<app>/Contents/Resources/engine/vibeduck-engine"` |
| Engine chết ngay khi spawn, không in gì | Mach-O không ký (Apple Silicon từ chối), hoặc sai arch | `codesign -dv <binary>`, `lipo -archs <binary>` |
| Convert hỏng mà report không nói gì | vi phạm C10 — report phải liệt kê mọi thay đổi | mục 3, đối chiếu `transform` với `git diff` của thư mục staged |
| `INTERNAL` | lỗi engine chưa phân loại — không còn nghĩa "stage chưa viết", vì mọi stage đã có đường phát | `message` của dòng đó, cộng `Engine/Sources/EngineCore/` |

## 12. Cách kiểm chứng runbook này còn đúng

Mỗi lệnh ở trên chạy được trên nhánh này, trừ những chỗ ghi rõ "chưa". Kiểm lại
bốn khẳng định dễ lệch nhất:

```bash
cd /Users/merlindumbledore/Projects/Vibeduck
BIN="$(swift build --package-path Engine --show-bin-path)/vibeduck-engine"

# 1. --probe trả đúng một dòng JSONL, exit 0.
"$BIN" --contract-version 1 --probe; echo "exit=$?"

# 2. Xin version 0 bị từ chối bằng CONTRACT_VERSION_UNSUPPORTED, exit 2.
"$BIN" --contract-version 0 --probe; echo "exit=$?"

# 3. Prose mode vẫn chưa có.
"$BIN" /tmp/demo.zip >/dev/null; echo "exit=$?"   # kỳ vọng 1

# 4. Engine chưa cài signal handler, nên cancel chưa ra 130.
grep -rn "SIGTERM\|DispatchSourceSignal" Engine/Sources/ || echo "chưa có handler — mục 8 còn đúng"
```

Lệnh 4 là lệnh duy nhất ở đây mà kết quả **được phép** đổi mà không phải sửa tài
liệu: khi Giai đoạn D cài handler, nó sẽ ra handler và mục 8 phải viết lại. Ba
lệnh còn lại đổi nghĩa là runbook này đã lệch.
