# Kiến trúc tổng quan

Tài liệu này mô tả app Agent Duck đang xếp tầng thế nào, engine chen vào ở đâu, và
kiến trúc đích sau khi thay engine TypeScript bằng một helper binary Swift native.
Pipeline chi tiết nằm ở [pipeline.md](pipeline.md).

## 1. Bốn tầng hiện tại và chỗ engine chen vào

`AGENTS.md` chốt bốn tầng với chiều phụ thuộc một chiều:

```
Features → Conversion → Core → (không phụ thuộc gì)
```

Engine **không phải một tầng**. Nó là một tiến trình bên ngoài app, nằm ngoài
đồ thị phụ thuộc Swift, và chỉ chạm vào app qua đúng một protocol.

```
┌─ Features/ ───────────────────────────────────────────────────┐
│ Main/  BatchConvert/  ChromeImport/  Health/  KeepSettings/   │
│ CompatibilityCheck/  Setup/  Shared/  Resign/  ...            │
└───────────────────────────┬───────────────────────────────────┘
                            │ gọi xuống, không có chiều ngược
┌─ Conversion/ ─────────────▼───────────────────────────────────┐
│ ConversionPipeline   SigningService   ConversionLog           │
│ RunRecording         LogRingBuffer                            │
└───────────────────────────┬───────────────────────────────────┘
┌─ Core/ ───────────────────▼───────────────────────────────────┐
│ AppPaths  CLILease  ProcessSupervisor  SafeUnzip              │
│ ToolchainProbe  ConversionRequest  InputValidation  Semver    │
└───────────────────────────┬───────────────────────────────────┘
                            │ subprocess (ProcessSupervisor)
┌───────────────────────────▼───────────────────────────────────┐
│ node 284 MB  +  viaduct 1.18.0 (Resources/engine, 1.3 MB)      │
│ in ra text tiếng Anh có mã màu ANSI                           │
└───────────────────────────────────────────────────────────────┘
```

Điểm nối để chạy engine là protocol `ConversionEngine`
(`Sources/Conversion/ConversionPipeline.swift:7-12`), và `CLIRunner` conform nó
bằng một dòng extension rỗng (`Sources/Conversion/ConversionPipeline.swift:14`).
Đó không phải điểm nối duy nhất: `Features/` gọi thẳng `CLIRunner` để đọc
`cliVersion` (`Sources/Features/Main/MainDashboard.swift:36`), để resolve node và
`cli.js` (`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:50-51`),
và để chạy `runOnce`
(`Sources/Features/Advanced/AdvancedConversionSettings.swift:47`). Thay engine
vẫn lan vào `Features/`.

Nhưng thực tế app **đọc text** của engine để suy ra trạng thái, và đó là phần
đắt nhất khi thay engine:

| App suy ra gì | Từ đâu | Ở đâu |
|---|---|---|
| Phase đang chạy | chuỗi tiếng Anh `"Extracting "`, `"Staging clean"`, `"Building ("` | `Sources/ConvertPhase.swift:65-73` |
| Phase chỉ tiến, không lùi | so `rawValue` | `Sources/Conversion/ConversionPipeline.swift:143` |
| Lý do thất bại | dòng bắt đầu bằng `✗` | `Sources/Conversion/ConversionPipeline.swift:162-171` |
| Cause/fix của lỗi | bảng tiền tố tiếng Anh | `Sources/Conversion/ConversionPipeline.swift:183-189` |
| Đường dẫn app đã cài | `"Installed → "` / `"Installed: "` | `Sources/Core/ConversionRequest.swift:140-148` |
| Extension có bị từ chối vì compatibility | dòng `"blocking error(s)"` trong log | `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:99-119` |

Sáu phép parse text này là nợ kỹ thuật chính. Chúng không sai, nhưng chúng biến
mỗi thay đổi câu chữ trong engine thành một thay đổi hành vi UI, và không có
test nào bắt được vì engine thật không chạy trong test.

## 2. Kiến trúc đích

Engine mới là một binary Swift native, đóng gói trong app bundle, chạy như
subprocess, nói chuyện bằng JSONL trên stdout.

```
┌─ App (Swift / SwiftUI, macOS 13.5+) ──────────────────────────┐
│                                                               │
│  Features/ ──► Conversion/ ──► Core/                          │
│                                                               │
│  ConverterViewModel                                           │
│        │  ConversionRequest.arguments()                       │
│        ▼                                                      │
│  ConversionPipeline ──► ConversionEngine (protocol)           │
│        │                        │                             │
│        │                        └──► CLIRunner                │
│        │                                 │                    │
│  CLILease (flock engine.lock)            │ ProcessSupervisor  │
└────────┼─────────────────────────────────┼────────────────────┘
         │                                 │
         │  argv: --contract-version 1 …   │  stdout: JSONL
         │                                 │  stderr: log thô
┌────────▼─────────────────────────────────▼────────────────────┐
│ vibeduck-engine  (Swift, native, universal)                   │
│ Contents/Resources/engine/vibeduck-engine                     │
│                                                               │
│  ingest → parse → model → plan → transform → emit → verify    │
│                                              → report         │
└───────────────────────────────────────────────────────────────┘
```

Đường dẫn trong bundle **không đổi**: `CLIRunner.bundledEngineDir` đã trỏ vào
`Contents/Resources/engine` (`Sources/CLIRunner.swift:25-27`). Chỉ nội dung thư
mục đó thay đổi — từ `package.json` + `dist/cli.js` sang một binary.

Cái biến mất là `Contents/Resources/bin/node` (`Sources/CLIRunner.swift:73-77`),
284 MB trên đĩa. Cùng với nó là `resolveNode()` và nhánh fallback sang node hệ
thống (`Sources/CLIRunner.swift:82-95`), và `EnginePin` + `Semver` — pin bản
engine lúc build và gate flag theo phiên bản engine
(`Sources/Core/EnginePin.swift:6`, `Sources/Core/ConversionRequest.swift:78-107`).

Mục tiêu kích thước: DMG từ 97 MB xuống khoảng 25 MB.

## 3. Ranh giới trách nhiệm

| Việc | App | Engine |
|---|---|---|
| Chọn file, kéo thả, paste link store | ✓ | |
| Kiểm tra archive trước khi mở (số entry, kích thước, path) | ✓ `SafeUnzip` | |
| Hỏi Xcode đã sẵn sàng chưa, máy có team nào | ✓ `ToolchainProbe` | |
| Giữ engine slot, chặn hai instance chạy song song | ✓ `CLILease` | |
| Quyết định chạy hay không (Xcode gate, signing gate) | ✓ | |
| Hiển thị tiến trình, log, lỗi | ✓ | |
| Mở app vừa cài, ghi history | ✓ | |
| Đọc archive, kiểm path lần hai | | ✓ |
| Parse `manifest.json`, dựng model | | ✓ |
| Quyết định transform nào cần chạy | | ✓ (plan) |
| Sửa JS / CSS / HTML / manifest | | ✓ |
| Đóng gói `.appex` + `.app` | | ✓ |
| Ký `.appex` bằng certificate người dùng | | ✓ |
| Sinh report | | ✓ |

Hai chỗ dễ nhầm:

- **Ký code.** App không ký trong lúc convert. Engine chạy `xcodebuild` và ký
  `.appex` bằng certificate của người dùng — chính vì thế `PATH` bị làm sạch
  trước khi chạy engine (`Sources/CLIRunner.swift:469-481`). App chỉ *hỏi* xem
  ký được không (`Sources/Conversion/SigningService.swift:18`) và *ký lại* một
  extension đã cài khi người dùng bấm resign
  (`Sources/Features/Resign/ExtensionResigner.swift:62`).
- **Kiểm tra archive.** Cả hai bên đều kiểm. App kiểm trước để từ chối sớm và
  báo lỗi bằng tiếng người dùng (`Sources/Core/SafeUnzip.swift:77-91`); engine
  kiểm lại vì nó không được tin app. Trùng lặp này là cố ý.

## 4. Vì sao vẫn là subprocess, không chạy in-process

Chạy engine như một Swift library trong app sẽ bớt được một tiến trình và bớt
được một lớp serialization. Ba lý do dưới đây đắt hơn cái giá đó.

**Cô lập crash.** Engine đọc archive từ ngoài, parse JavaScript của người khác,
và gọi `xcodebuild`. Một `fatalError`, một stack overflow trong tokenizer, hay
một `abort()` từ thư viện hệ thống sẽ giết cả app nếu chạy chung tiến trình.
Chạy riêng thì app thấy exit code khác 0 và một dòng `error` trong JSONL, rồi
hiện failure card. Người dùng mất một lần convert, không mất app.

**Cancel bằng kill.** `ConversionPipeline.cancel()` hiện đi qua
`CLILease.cancel` xuống `CLIRunner.cancel()` rồi `ProcessRun.cancel()`
(`Sources/Conversion/ConversionPipeline.swift:125-130`,
`Sources/CLIRunner.swift:485-490`, `Sources/Core/ProcessSupervisor.swift:364`).
Kill một process group là huỷ được thật: mọi thứ engine đã spawn — `xcodebuild`,
`codesign`, `ditto` — chết theo. Trong-process thì cancel là cooperative: mỗi
vòng lặp trong tokenizer và mỗi bước transform phải tự kiểm tra, và một chỗ quên
là app treo ở trạng thái "đang huỷ" mà không ai cứu được.

**Giữ `ConversionPipelineTests`.** Bốn test hiện có
(`Tests/ConversionPipelineTests.swift:17-50`) chạy `ConversionPipeline` với
script shell giả làm engine, không cần node lẫn viaduct. Chúng kiểm đúng phần
app sở hữu: thứ tự phase, đường dẫn đã cài, text lỗi, việc trả lại engine slot
khi launch fail và khi cancel. Giữ ranh giới subprocess nghĩa là bốn test này
vẫn là test thật của ranh giới đó, không phải test của một hàm nội bộ.

Cái giá phải trả: một lần serialize/deserialize mỗi dòng, và một protocol phải
version hoá. Cả hai đều rẻ và đã có chỗ: `--contract-version`.

## 5. Thành phần của engine

Engine là một Swift package riêng ở `Engine/`, build ra một binary. Nó không
import gì từ app và app không import gì từ nó — hai bên chỉ chia sẻ định dạng
JSONL, được mô tả ở [../specs/engine-contract.md](../specs/engine-contract.md).

| Thư mục | Trách nhiệm |
|---|---|
| `Engine/Sources/EngineCLI/` | `main`, parse argv, `--contract-version`, ghi JSONL ra stdout, map lỗi thành exit code |
| `Engine/Sources/EngineCore/` | Điều phối 8 stage, `Plan`, `Report`, invariant |
| `Engine/Sources/EngineArchive/` | Đọc/ghi zip và crx, kiểm path, giữ nguyên entry không sửa |
| `Engine/Sources/EngineManifest/` | Model `manifest.json` (MV2 và MV3), validate |
| `Engine/Sources/EngineJSTokenizer/` | Tokenizer tự viết bằng Swift, tìm span cần sửa |
| `Engine/Sources/EngineQuirks/` | Registry quirk Safari — **dữ liệu**, không phải code |
| `Engine/Sources/EngineReport/` | Model report và render ra text/JSON |
| `Engine/Tests/` | Test cho từng module, chạy bằng `swift test` |

Bảng trên là **bảy module của thiết kế**. Package có thêm target thứ tám,
`Engine/Sources/EngineMain/`, chỉ chứa `main.swift` gọi vào `EngineCLI`. Lý do là
kỹ thuật chứ không phải kiến trúc: một target executable của SwiftPM không được
target test import, nên toàn bộ phần đáng test — parse argv, ghi JSONL, exit
code — nằm ở `EngineCLI` dưới dạng library, và `EngineMain` chỉ là vỏ ba dòng.

Cách binary vào bundle: sửa `project.yml`, không sửa `Vibeduck.xcodeproj` hay
`Info.plist` — cả hai bị `xcodegen generate` ghi đè. Hiện `project.yml:53-59`
khai `Resources/bin` và `Resources/engine` là folder reference, và
`project.yml:155-166` chạy `fetch-node.sh` + `fetch-engine.sh` ở preBuild. Sau
migration, hai script đó và folder reference `Resources/bin` biến mất; thay vào
đó là một bước build engine và một bước copy binary vào
`Contents/Resources/engine/`.

Ba quyết định định hình cách chia này:

- **Tokenizer tự viết, JavaScriptCore chỉ để kiểm.** Tokenizer tìm span; sau khi
  sửa, `JSContext` được dùng để xác nhận file vẫn parse được. Không bundle
  acorn, không cần JS parser ngoài. Chi tiết ở
  [pipeline.md](pipeline.md#stage-5--transform).
- **Quirk là data.** Thêm một quirk Safari là thêm một bản ghi vào registry, không
  sửa pipeline. Nếu phải sửa code để thêm quirk thì thiết kế đã sai.
- **Report là sản phẩm chính.** Mọi thay đổi và mọi degradation đều phải xuất
  hiện trong report. Không có đường nào để engine im lặng bỏ qua một bước.

## 6. License

Engine viết clean-room. Không copy một dòng code nào từ Viaduct: giấy phép
PolyForm Shield cấm dùng để cạnh tranh. Điều này cũng có nghĩa không đọc
`dist/cli.js` để chép thuật toán — chỉ đọc hành vi quan sát được (input, output,
report) và tự viết lại. `Resources/engine/LICENSE` hiện là license của Viaduct
và biến mất cùng engine cũ.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Engine vẫn nằm ngoài bốn tầng: chỉ một protocol, một extension rỗng.
grep -n "protocol ConversionEngine" Sources/Conversion/ConversionPipeline.swift
grep -n "extension CLIRunner: ConversionEngine" Sources/Conversion/ConversionPipeline.swift

# 2. Đường dẫn engine trong bundle chưa đổi.
grep -n "Contents/Resources/engine\|appendingPathComponent(\"engine\"" Sources/CLIRunner.swift

# 3. Node đã biến mất (sau migration lệnh này phải không ra gì).
ls -la Resources/bin/node 2>&1; du -sh Resources/bin/node 2>/dev/null

# 4. Sáu phép parse text vẫn còn (trước migration) — đây là danh sách phải xoá.
grep -n "detect(from" Sources/ConvertPhase.swift
grep -n "errorReason\|installedPath" Sources/Conversion/ConversionPipeline.swift
grep -n "blocking error" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift

# 5. Bốn test ranh giới vẫn xanh và vẫn là bốn.
grep -c "func test" Tests/ConversionPipelineTests.swift   # phải là 4
bash scripts/test.sh

# 6. Kích thước: hôm nay và sau migration.
du -sh Resources/bin/node Resources/engine
ls -lh Agent-Duck-*.dmg | tail -1
```

Sau migration, thêm hai lệnh:

```bash
# 7. Binary engine có mặt trong bundle và trả lời đúng contract version.
ls -l "$(xcodebuild -showBuildSettings 2>/dev/null | awk '/BUILT_PRODUCTS_DIR/{print $3}')/Agent Duck.app/Contents/Resources/engine/vibeduck-engine"
"…/vibeduck-engine" --contract-version 1 --probe   # in một dòng JSONL, exit 0

# 8. Engine không import gì từ app.
grep -rn "import Vibeduck" Engine/ || echo "sạch"
```

Nếu bất kỳ lệnh nào ở mục 1-6 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
