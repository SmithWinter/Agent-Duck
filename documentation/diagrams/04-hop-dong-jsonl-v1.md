# 04 — Hợp đồng JSONL contract v1 giữa app và engine

Mỗi dòng stdout của engine là **một event JSON** độc lập. App đọc event trước, exit
code sau; nguồn sự thật là event cuối cùng, không phải exit code.

```mermaid
flowchart TB
    CLI["vibeduck-engine --contract-version 1 &lt;args&gt;"] --> ENV["mỗi dòng stdout:<br/>{\"v\":1, \"seq\":n, \"type\":...}"]

    ENV --> T1["type = phase<br/>đang ở phase nào + detail"]
    ENV --> T2["type = issue<br/>warning/error từng file,<br/>có blocking hay không"]
    ENV --> T3["type = transform<br/>mỗi sửa: id, quirk,<br/>status applied/degraded"]
    ENV --> T4["type = artifact<br/>.app/.appex đã ký ở đâu"]
    ENV --> T5["type = result<br/>kết quả cuối: ok, appPath,<br/>counts, reportPath"]
    ENV --> T6["type = error<br/>code + message + fix gợi ý<br/>(ví dụ OPEN_XCODE_SETTINGS)"]

    T5 --> X0["exit 0 — thành công"]
    T6 --> X1["exit 1 — lỗi ở một stage"]
    T6 --> X2["exit 2 — contract version không dùng được<br/>(CONTRACT_VERSION_UNSUPPORTED)"]
    T6 --> X3["exit 130 — bị SIGINT (huỷ tay)"]
```

## Version negotiation

```mermaid
sequenceDiagram
    participant App
    participant Engine as vibeduck-engine
    App->>Engine: --contract-version 1 --probe
    alt hợp lệ
        Engine-->>App: 1 dòng JSONL result + exit 0
    else không khớp
        Engine-->>App: error CONTRACT_VERSION_UNSUPPORTED + exit 2
    end
    Note over App,Engine: --probe BẮT BUỘC kèm --contract-version,<br/>thiếu cờ thì engine hiểu nhầm là chế độ cũ
```

## Ví dụ event thật (rút từ spec)

```json
{"v":1,"seq":9,"type":"transform","id":"manifest.background.service_worker","file":"manifest.json","quirk":"MV3_SERVICE_WORKER","status":"applied","diffBytes":42,"budgetBytes":4096}
{"v":1,"seq":31,"type":"error","code":"BUILD_FAILED","message":"xcodebuild exited 65","detail":"error: No signing certificate ...","blocking":true,"fix":"OPEN_XCODE_SETTINGS","phase":"building"}
```

## Đọc như thế nào

- Envelope `v`/`seq` được kiểm ở
  `Sources/Conversion/ConversionPipeline.swift:178-203` rồi decode thành 6 case ở
  `Sources/Conversion/EngineEvent.swift:8-18`.
- Bảng error code đầy đủ (BUILD_FAILED, SIGNING_FAILED, ...) ở
  [docs/specs/engine-contract.md](../../docs/specs/engine-contract.md).
- App chạy engine với PATH giới hạn `/usr/bin:/bin:/usr/sbin:/sbin` — engine muốn gọi
  `xcodebuild` phải đi qua đường Xcode đã chọn của app.

Đọc chi tiết: [docs/specs/engine-contract.md](../../docs/specs/engine-contract.md),
[docs/runbook/engine.md](../../docs/runbook/engine.md).

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Sáu case event đúng như sơ đồ.
grep -n "case phase\|case issue\|case transform\|case artifact\|case result\|case failure" Sources/Conversion/EngineEvent.swift

# 2. Sáu type trên wire đúng tên.
grep -n 'case "phase"\|case "issue"\|case "transform"\|case "artifact"\|case "result"\|case "error"' Sources/Conversion/EngineEvent.swift

# 3. Exit code 0/1/2/130 có thật trong engine.
grep -rn "exit(130)\|exit(2)\|exit(1)\|EXIT_" Engine/Sources/EngineCLI/*.swift Engine/Sources/EngineMain/*.swift 2>/dev/null | head -6

# 4. --probe bắt buộc kèm --contract-version.
grep -rn "probe" Engine/Sources/EngineCLI/Invocation.swift | head -5

# 5. App kiểm envelope v/seq.
grep -n '"v"\|"seq"' Sources/Conversion/ConversionPipeline.swift | head -4
```
