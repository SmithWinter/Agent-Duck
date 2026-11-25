# 01 — Kiến trúc tổng quan: bốn tầng + engine subprocess

App Agent Duck xếp đúng bốn tầng một chiều `Features → Conversion → Core`, cộng tầng
`Design` chỉ chứa token/component/copy. Engine **không phải một tầng**: nó là một
tiến trình ngoài app, chạm vào app qua đúng một protocol duy nhất.

```mermaid
flowchart TB
    subgraph App["Agent Duck.app — Swift / SwiftUI"]
        direction TB
        F["Features/ — 22 feature có UI riêng<br/>Main, BatchConvert, ChromeImport,<br/>Health, Resign, KeepSettings, Setup..."]
        C["Conversion/ — ConversionPipeline,<br/>SigningService, ConversionLog, NativeEngine"]
        K["Core/ — ProcessSupervisor, CLILease,<br/>AppPaths, SafeUnzip, ToolchainProbe,<br/>InputValidation, khoá"]
        D["Design/ — token, component,<br/>copy, contrast"]
        F -->|"gọi xuống, không có chiều ngược"| C
        C --> K
        D -.->|"chỉ token và component"| F
    end

    K -->|"spawn subprocess qua ProcessSupervisor<br/>PATH giới hạn: /usr/bin:/bin:/usr/sbin:/sbin"| E

    subgraph EngineProc["vibeduck-engine — Swift native, universal (arm64 + x86_64)"]
        E["helper binary nằm trong bundle<br/>Contents/Resources/engine/vibeduck-engine<br/>stdout: JSONL contract v1 · stderr: log thô<br/>không bundle runtime nào"]
    end

    E -->|"stage 6 emit gọi ra ngoài"| X["xcodebuild + codesign<br/>(toolchain thật của máy, từ Xcode)"]
    X -->|"stage 8"| S["Safari Web Extension<br/>đã ký, đã cài vào Safari"]

    P["Protocol ConversionEngine<br/>Sources/Conversion/ConversionPipeline.swift:9-14"] -.->|"điểm nối duy nhất"| C
    NE["NativeEngine — implementation duy nhất<br/>Sources/Conversion/NativeEngine.swift:15"] -.-> P
```

## Đọc như thế nào

- Mũi `Features → Conversion → Core` là chiều phụ thuộc duy nhất; không có vòng.
  `Core/` và `Conversion/` không được tham chiếu type của `Features/`.
- Engine nằm **ngoài** đồ thị phụ thuộc Swift: app không `import` gì của engine, chỉ
  nói chuyện qua subprocess và JSONL. Đó là ranh giới an ninh (ADR-0003).
- `CLIRunner` ở gốc `Sources/` là code legacy, không còn conform `ConversionEngine`;
  nó chỉ còn để đọc fixture prose trong test. Không thêm caller mới cho nó.

Đọc chi tiết: [docs/architecture/overview.md](../../docs/architecture/overview.md),
[docs/architecture/engine-subprocess.md](../../docs/architecture/engine-subprocess.md),
[docs/adr/0003-subprocess-boundary.md](../../docs/adr/0003-subprocess-boundary.md).

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Bốn tầng tồn tại đúng tên.
ls -d Sources/Features Sources/Conversion Sources/Core Sources/Design

# 2. Protocol và implementation đúng chỗ như sơ đồ ghi.
grep -n "protocol ConversionEngine" Sources/Conversion/ConversionPipeline.swift
grep -n "struct NativeEngine\|final class NativeEngine" Sources/Conversion/NativeEngine.swift

# 3. Engine là subprocess, PATH bị giới hạn.
grep -rn "usr/bin:/bin" Sources/Conversion/NativeEngine.swift Sources/Core/*.swift | head -3

# 4. Engine không import gì từ app.
grep -rn "import Vibeduck" Engine/ || echo "sạch"

# 5. CLIRunner tự khai mình là legacy.
sed -n '1,20p' Sources/CLIRunner.swift | grep -n "legacy"
```
