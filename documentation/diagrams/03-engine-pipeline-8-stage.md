# 03 — Engine pipeline: 8 stage theo thứ tự bắt buộc

Engine native (`Engine/Sources/EngineCore/Stage.swift`) chạy đúng 8 stage, mỗi stage
có hợp đồng vào/ra và invariant riêng. Stage sau chỉ chạy khi invariant của stage
trước còn đúng.

```mermaid
flowchart LR
    IN(["input: .crx / .zip / .xpi /<br/>thư mục unpacked / link CWS"]) --> S1["1 ingest<br/>giải nén an toàn (SafeUnzip),<br/>kiểm kích thước, Crx3"]
    S1 --> S2["2 parse<br/>đọc manifest + file thô,<br/>KHÔNG parse JavaScript"]
    S2 --> S3["3 model<br/>ExtensionModel đầy đủ"]
    S3 --> S4["4 plan<br/>hàm thuần: danh sách sửa,<br/>không chạm đĩa"]
    S4 --> S5["5 transform<br/>áp từng quirk + shim,<br/>3 post-condition mỗi lần sửa"]
    S5 --> S6["6 emit<br/>packager + xcodebuild + codesign<br/>(stage duy nhất gọi tool ngoài)"]
    S6 --> S7["7 verify<br/>kiểm lại trên staging,<br/>không tin kết quả stage 6"]
    S7 --> S8["8 report<br/>report JSON + Markdown,<br/>mọi degradation đều phải có mặt"]
    S8 --> OUT(["result event<br/>+ cài extension vào Safari"])

    S6 -.->|"invariant quan trọng nhất:<br/>staging phải đủ file trước khi verify"| S7
    S1 & S2 & S3 & S4 & S5 & S6 & S7 & S8 -.->|"mọi stage lỗi: event error<br/>+ exit 1"| ERR(["dừng pipeline"])
```

## Stage phát phase nào cho app

```mermaid
flowchart LR
    subgraph Phases["ConvertPhase mà app hiển thị trên PhaseStepper"]
        P1["extracting"] --> P2["reading"] --> P3["staging"] --> P4["packaging"] --> P5["building"] --> P6["installing"]
    end
    S1["stage 1 ingest"] --> P1
    S2["stage 2 parse"] --> P2
    S4["stage 4 plan"] --> P3
    S6["stage 6 emit"] --> P4 & P5 & P6
    S3["stage 3 model"] -.->|"không có phase riêng"| Phases
    S5["stage 5 transform"] -.->|"không có phase riêng"| Phases
    S7["stage 7 verify"] -.->|"không có phase riêng"| Phases
    S8["stage 8 report"] -.->|"không có phase riêng"| Phases
```

## Đọc như thế nào

- Stage 4 `plan` là hàm thuần — đây là chỗ "cần sửa gì" được quyết định, tách khỏi
  "sửa như thế nào" ở stage 5.
- Stage 6 `emit` là stage đắt nhất và rủi ro nhất: một `.app` thiếu file vẫn có thể
  được cài, nên invariant của nó là quan trọng nhất cả pipeline.
- Stage 7 `verify` kiểm lại trên staging thay vì tin stage 6.

Đọc chi tiết: [docs/architecture/pipeline.md](../../docs/architecture/pipeline.md),
[docs/specs/transform-contract.md](../../docs/specs/transform-contract.md),
[docs/specs/report-format.md](../../docs/specs/report-format.md).

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Đúng 8 stage, đúng thứ tự, đúng tên.
sed -n '/public enum Stage/,/case report/p' Engine/Sources/EngineCore/Stage.swift | grep "case "

# 2. Mỗi stage map đúng phase như sơ đồ (stage 3/5/7/8 không có phase).
grep -n -A3 "case .model: return\|case .transform: return\|case .verify: return\|case .report: return" Engine/Sources/EngineCore/Stage.swift

# 3. Test khẳng định phaseTrack khớp hợp đồng.
grep -rn "phaseTrack" Engine/Tests --include=*.swift | head -3

# 4. Ba post-condition chạy sau MỖI transform.
grep -rn "postCondition\|post-condition" Engine/Sources/EngineCore/TransformRunner.swift | head -5
```
