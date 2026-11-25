# 02 — Luồng convert end-to-end: từ thả file tới extension trong Safari

```mermaid
sequenceDiagram
    autonumber
    actor U as Người dùng
    participant M as MainDashboard<br/>(Features/Main)
    participant VM as ConverterViewModel
    participant P as ConversionPipeline<br/>(Conversion/)
    participant NE as NativeEngine
    participant E as vibeduck-engine<br/>(subprocess)
    participant X as xcodebuild + codesign
    participant SF as Safari

    U->>M: thả .crx / .zip / .xpi / thư mục,<br/>dán link Chrome Web Store, hoặc batch import
    M->>VM: convert(request)
    VM->>P: run(request)
    P->>NE: nativeArguments() rồi spawn subprocess
    NE->>E: exec --contract-version 1<br/>(PATH an toàn, không runtime kèm theo)
    loop 8 stage — mỗi stage phát event
        E-->>P: JSONL: type=phase / issue / transform
    end
    E->>X: stage 6 emit: safari-web-extension-packager + xcodebuild + codesign
    X-->>E: .app đã ký (Developer ID hoặc ad-hoc)
    E-->>P: JSONL: type=artifact + type=result {ok:true, appPath, reportPath}
    P-->>VM: decode EngineEvent, cập nhật PhaseStepper theo từng event
    VM-->>M: hiển thị report + trạng thái đã cài
    E->>SF: stage 8 install: extension vào Safari

    alt có lỗi ở bất kỳ stage nào
        E-->>P: JSONL: type=error {code, message, fix} rồi exit 1
        P-->>VM: hiện lỗi kèm gợi ý fix (ví dụ OPEN_XCODE_SETTINGS)
        VM-->>M: banner lỗi + nút xem log
    end
```

## Đọc như thế nào

- App **không bao giờ parse text** của engine ở luồng thật: mỗi dòng stdout là một
  event JSON, được decode ở `ConversionPipeline.receiveContractLine`
  (`Sources/Conversion/ConversionPipeline.swift:178-203`) thành một trong sáu case của
  `EngineEvent` (`Sources/Conversion/EngineEvent.swift`).
- `result` là nguồn sự thật cuối cùng; exit code chỉ là tín hiệu thô (xem sơ đồ 04).
- Report chi tiết nằm ở
  `~/Library/Application Support/Vibeduck/reports/<timestamp>.json`.

Đọc chi tiết: [docs/architecture/pipeline.md](../../docs/architecture/pipeline.md) §5,
[docs/features/main.md](../../docs/features/main.md),
[docs/user-guide/convert-extension.md](../../docs/user-guide/convert-extension.md).

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Điểm vào app và view chính.
grep -n "ConversionEngine" Sources/ConverterViewModel.swift | head -3
grep -n "func convert\|func run" Sources/Conversion/ConversionPipeline.swift | head -4

# 2. JSONL được decode đúng chỗ.
grep -n "receiveContractLine" Sources/Conversion/ConversionPipeline.swift | head -2
grep -n "case phase\|case issue\|case transform\|case artifact\|case result\|case failure" Sources/Conversion/EngineEvent.swift

# 3. nativeArguments tồn tại và được dùng.
grep -rn "nativeArguments()" Sources/ConverterViewModel.swift Sources/ExtensionUpdater.swift

# 4. Engine stage 6 gọi xcodebuild thật.
grep -rn "xcodebuild" Engine/Sources/EngineCore/Packaging.swift | head -3
```
