# Kiến trúc tổng quan

Tài liệu này mô tả app Agent Duck đang xếp tầng thế nào, engine chen vào ở đâu, và
engine hiện tại là gì: `vibeduck-engine`, một helper binary Swift native nằm ở
`Contents/Resources/engine/vibeduck-engine`, chạy như subprocess và nói JSONL
theo contract v1. Engine Viaduct chạy bằng Node đã ra khỏi bundle. Pipeline chi
tiết nằm ở [pipeline.md](pipeline.md).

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
│ vibeduck-engine  (Swift native, universal, ~1.6 MB)           │
│ Contents/Resources/engine/vibeduck-engine                     │
│ stdout: JSONL contract v1 · stderr: log thô · không runtime   │
└───────────────────────────────────────────────────────────────┘
```

Điểm nối để chạy engine là protocol `ConversionEngine`
(`Sources/Conversion/ConversionPipeline.swift:9-14`), và engine native là
implementation duy nhất: `NativeEngine` (`Sources/Conversion/NativeEngine.swift:15`).
`CLIRunner` **không còn** conform protocol này — nó đã bị gỡ khỏi vai trò engine và
tự khai mình là legacy ngay ở đầu file (`Sources/CLIRunner.swift:4-18`), kèm một
lệnh cấm rõ ràng: đừng thêm caller.

`CLIRunner` chưa bị xoá vì hai lý do khác nhau, và cả hai đều không phải "chạy
engine":

| Phần còn lại | Vì sao còn | Hôm nay |
|---|---|---|
| Đọc `package.json`, `dist/cli.js`, node (`Sources/CLIRunner.swift:38-119`) | để `ConversionPipeline` vẫn đọc được prose của fixture shell trong `Tests/ConversionPipelineTests.swift` | mọi resolver trả `nil` trong bundle thật |
| Nửa Xcode (`xcodeStatus`, `selectXcode`, `finishXcodeFirstLaunch`, `installedXcodeApp`) | phần này chưa bao giờ thuộc engine; nó đang sống và dùng chung với engine native | chạy thật, chưa chuyển sang `Sources/Core/` |

Ba hệ quả đã thành hình trong code, và chúng thay cho các đường cũ: `MainDashboard`
đọc version từ `NativeEngine.version` (`Sources/Features/Main/MainDashboard.swift:36`);
`CompatibilityCheck.run` trả `nil` **có chủ ý** vì engine cũ không còn trong bundle
và engine native chưa có analyzer (`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:44-55`);
`--logs` bị tắt bằng một hằng số (`DebugLog.isAvailable = false`), và uninstall xoá
`.app` trực tiếp thay vì gọi engine.

Đường chạy thật không còn đọc text. App **decode JSONL**: mỗi dòng stdout là một
event, envelope `v`/`seq` kiểm ở `ConversionPipeline.receiveContractLine`
(`Sources/Conversion/ConversionPipeline.swift:208-231`), rồi `EngineEvent.decode`
(`Sources/Conversion/EngineEvent.swift`) biến dòng đó thành một trong sáu case.
Sáu phép parse text cũ vẫn nằm trong code, nhưng chỉ trên nhánh prose của
`CLIRunner` mà `NativeEngine` không đi qua:

| App suy ra gì | Từ đâu | Ở đâu |
|---|---|---|
| Phase đang chạy | chuỗi tiếng Anh `"Extracting "`, `"Staging clean"`, `"Building ("` | `Sources/ConvertPhase.swift:65-73` |
| Phase chỉ tiến, không lùi | so `rawValue` | `Sources/Conversion/ConversionPipeline.swift:197` |
| Lý do thất bại | dòng bắt đầu bằng `✗` | `Sources/Conversion/ConversionPipeline.swift:298-307` |
| Cause/fix của lỗi | bảng tiền tố tiếng Anh | `Sources/Conversion/ConversionPipeline.swift:327-333` |
| Đường dẫn app đã cài | `"Installed → "` / `"Installed: "` | `Sources/Core/ConversionRequest.swift:160-168` |
| Extension có bị từ chối vì compatibility | dòng `"blocking error(s)"` trong log | `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:87-91` |

Sáu phép parse này là nợ kỹ thuật còn lại, không phải nợ mới. Trên đường native
chúng đã được thay bằng event có kiểu: `.phase`, `.failure` (kèm `code` mà
`knownCodes` ánh xạ sang cùng copy key), `.artifact` kind `app`. Việc còn lại là
xoá chúng, và chúng sống được vì mười test ranh giới dùng fixture in prose —
không phải vì có ai còn đọc prose thật.

## 2. Kiến trúc hiện tại

Engine là một binary Swift native, đóng gói trong app bundle, chạy như subprocess,
nói chuyện bằng JSONL trên stdout.

```
┌─ App (Swift / SwiftUI, macOS 15+) ────────────────────────────┐
│                                                               │
│  Features/ ──► Conversion/ ──► Core/                          │
│                                                               │
│  ConverterViewModel                                           │
│        │  ConversionRequest.nativeArguments()                  │
│        ▼                                                      │
│  ConversionPipeline ──► ConversionEngine (protocol)           │
│        │                        │                             │
│        │                        └──► NativeEngine             │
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

Đường dẫn trong bundle là `Contents/Resources/engine`, và giờ trong đó chỉ có
đúng một binary — `NativeEngine.bundledBinary`
(`Sources/Conversion/NativeEngine.swift:22-28`) là chỗ app tìm ra nó.

Ba thứ đã biến mất khỏi repo, không chỉ khỏi bundle:

- `Resources/bin/` và `Resources/bin/node` — 284 MB trên đĩa — cùng hai script
  `fetch-node.sh` / `fetch-engine.sh`.
- `CLIRunner.resolveNode()` và nhánh fallback sang node hệ thống
  (`/opt/homebrew/bin`, `/usr/local/bin`, `which`). Hàm vẫn còn trong
  `Sources/CLIRunner.swift:97-118` nhưng đường native không gọi nó, và không còn
  gì để nó tìm thấy.
- `Sources/Core/EnginePin.swift` và pin engine lúc build. Version engine giờ là
  version app: binary được build từ chính repo này.

Cái còn lại là `Semver` và `CLIRunner.Feature` — gate flag theo semver của engine
cũ (`Sources/Core/ConversionRequest.swift:93-130`). Đường native không dùng tới
chúng: `ConversionRequest.nativeArguments()`
(`Sources/Core/ConversionRequest.swift:75-82`) chỉ gửi những flag engine native
thật sự nhận. `arguments(cliVersion:)` tự ghi trong comment của nó là "No live run
reaches this" (`:85-91`), và nó sống tiếp chỉ vì nhánh prose của
`ConversionPipeline` còn được test qua nó.

Kích thước: engine release universal là **1 591 200 byte** (`lipo` ra
`x86_64 arm64`). Chưa có DMG nào được tạo sau khi đổi engine, nên ngân sách
khoảng 25 MB vẫn là ngân sách chưa đo lại — điều kiện đo nằm ở
[migration.md](migration.md) §11.

## 3. Ranh giới trách nhiệm

| Việc | App | Engine |
|---|---|---|
| Chọn file, kéo thả, paste link store | ✓ | |
| Kiểm tra archive trước khi mở (số entry, kích thước, path) | ✓ `SafeUnzip` | |
| Hỏi Xcode đã sẵn sàng chưa, máy có team nào | ✓ `ToolchainProbe` | |
| Giữ engine slot, chặn hai instance chạy song song | ✓ `CLILease` | |
| Quyết định chạy hay không (signing gate; Xcode không còn chặn convert) | ✓ | |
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

- **Ký code.** App không ký trong lúc convert. Engine lắp `.appex` và `.app`
  từ host template dựng sẵn rồi ký bằng `codesign` với certificate của người
  dùng — không có `xcodebuild` trên đường chính
  ([../adr/0007-template-packaging.md](../adr/0007-template-packaging.md)) —
  chính vì thế `PATH` bị làm sạch trước khi chạy engine
  (`Sources/Conversion/NativeEngine.swift:174-178`). App
  chỉ *hỏi* xem ký được không (`Sources/Conversion/SigningService.swift:18`) và
  *ký lại* một extension đã cài khi người dùng bấm resign
  (`Sources/Features/Resign/ExtensionResigner.swift:62`). Lần ký thứ ba là lúc
  build và lúc phát hành app: binary engine được ký ad-hoc bởi script `Build
  Engine`, và `sign_app` chỉ ký `.appex` rồi `.app` — chi tiết ở
  [engine-subprocess.md](engine-subprocess.md) §3.3.
- **Kiểm tra archive.** Cả hai bên đều kiểm. App kiểm trước để từ chối sớm và
  báo lỗi bằng tiếng người dùng (`Sources/Core/SafeUnzip.swift:77-91`); engine
  kiểm lại vì nó không được tin app. Trùng lặp này là cố ý.

## 4. Vì sao vẫn là subprocess, không chạy in-process

Chạy engine như một Swift library trong app sẽ bớt được một tiến trình và bớt
được một lớp serialization. Ba lý do dưới đây đắt hơn cái giá đó.

**Cô lập crash.** Engine đọc archive từ ngoài, parse JavaScript của người khác,
và chạy công cụ hệ thống để lắp và ký bundle. Một `fatalError`, một stack
overflow trong tokenizer, hay một `abort()` từ thư viện hệ thống sẽ giết cả
app nếu chạy chung tiến trình. Chạy riêng thì app thấy exit code khác 0 và
một dòng `type: "error"` trong JSONL, rồi hiện failure card. Người dùng mất
một lần convert, không mất app.

**Cancel bằng kill.** `ConversionPipeline.cancel()`
(`Sources/Conversion/ConversionPipeline.swift:172`) đi qua `CLILease.cancel`
xuống `NativeEngine.cancel()` rồi `ProcessRun.cancel()`
(`Sources/Conversion/NativeEngine.swift:139-144`,
`Sources/Core/ProcessSupervisor.swift:426-428`). Kill một process group là huỷ
được thật: mọi thứ engine đã spawn — `codesign`, `security`, `sips`,
`iconutil`, và trên đường fallback `--packaging xcode` là cả `xcodebuild` — chết
theo. Trong-process thì cancel là cooperative: mỗi vòng lặp trong tokenizer và
mỗi bước transform phải tự kiểm tra, và một chỗ quên là app treo ở trạng thái
"đang huỷ" mà không ai cứu được.

**Giữ `ConversionPipelineTests`.** Mười test hiện có
(`Tests/ConversionPipelineTests.swift:17-138`) chạy `ConversionPipeline` với
script shell giả làm engine, không cần node lẫn viaduct. Chúng kiểm đúng phần
app sở hữu: thứ tự phase, đường dẫn đã cài, text lỗi, việc trả lại engine slot
khi launch fail và khi cancel. Giữ ranh giới subprocess nghĩa là mười test này
vẫn là test thật của ranh giới đó, không phải test của một hàm nội bộ. Fixture
của chúng vẫn in prose, nên chúng kiểm nhánh prose; nhánh JSONL có test riêng —
`Tests/EngineEventTests.swift` (11 test) decode từng loại event và hai nhánh
`NativeEngine.arguments`. Phần legacy còn lại của `CLIRunner` có bộ test riêng
của nó, `Tests/LegacyCLIRunnerTests.swift` (17 test): resolver trả gì khi bundle
không có package, và gate flag đóng khi không có version.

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
`Info.plist` — cả hai bị `xcodegen generate` ghi đè. `project.yml:54-57` khai
`Resources/engine` là folder reference; `project.yml:155-187` là pre-build script
`Build Engine`, nó `swift build` cả hai arch, `install -m 755` binary vào
`Resources/engine/vibeduck-engine`, rồi ký ad-hoc với `--options runtime`. Folder
reference chép **cả thư mục** vào bundle, nên nội dung
`Contents/Resources/engine/` đúng bằng những gì script đó để lại. Không còn
script fetch nào và không còn folder reference `Resources/bin`. Chi tiết ở
[engine-subprocess.md](engine-subprocess.md) §3.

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
report) và tự viết lại. `Resources/engine/` hôm nay chỉ còn binary native:
`LICENSE` của Viaduct không còn được ship, vì script `Build Engine` xoá sạch thư
mục trước khi đặt binary vào.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Engine vẫn nằm ngoài bốn tầng: một protocol, và engine native là
#    implementation duy nhất. CLIRunner đã bị gỡ khỏi vai trò engine.
grep -n "protocol ConversionEngine" Sources/Conversion/ConversionPipeline.swift
grep -n "extension CLIRunner: ConversionEngine" Sources/Conversion/ConversionPipeline.swift   # rỗng
grep -n "extension NativeEngine: TimedConversionEngine" Sources/Conversion/NativeEngine.swift

# 2. Engine trong bundle là binary native, và đường dẫn không đổi.
grep -n "engine/vibeduck-engine" Sources/Conversion/NativeEngine.swift
grep -n "path: Resources/engine" project.yml

# 3. Node đã biến mất khỏi bundle và khỏi cấu hình build.
ls Resources/bin 2>&1                       # phải là "No such file or directory"
grep -rn "fetch-node\|fetch-engine\|Resources/bin" project.yml .gitignore scripts/   # phải rỗng
grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml Vibeduck.entitlements   # phải rỗng
# Di tích pin engine đã dọn cùng Giai đoạn F: script không còn để dựng lại
# `Sources/Core/EnginePin.swift`.
ls scripts/pin-engine.sh                    # phải là "No such file or directory"

# 4. Đường chạy thật là NativeEngine, và argv của nó không đi qua semver gate.
grep -n "engine: ConversionEngine = NativeEngine()" Sources/ConverterViewModel.swift Sources/ExtensionUpdater.swift
grep -n "nativeArguments()" Sources/ConverterViewModel.swift Sources/ExtensionUpdater.swift

# 5. Sáu phép parse text chỉ còn trên nhánh prose.
grep -n "detect(from" Sources/ConvertPhase.swift
grep -n "errorReason\|installedPath" Sources/Conversion/ConversionPipeline.swift
grep -n "blocking error" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift

# 6. ConversionPipelineTests 10 test, LegacyCLIRunnerTests 17, và test engine xanh.
grep -c "func test" Tests/ConversionPipelineTests.swift   # phải là 10
grep -c "func test" Tests/LegacyCLIRunnerTests.swift      # phải là 17
swift test --package-path Engine                          # 371 test, 0 fail, 3 skip (CorpusTests)

# 7. Binary trong bundle trả lời contract v1 và là universal.
BIN="$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"
lipo -archs "$BIN"                        # x86_64 arm64
"$BIN" --contract-version 1 --probe       # một dòng JSONL, exit 0

# 8. Engine không import gì từ app.
grep -rn "import Vibeduck" Engine/ || echo "sạch"
```

Hai điều dễ đọc sai trong khối trên. `--probe` **cần** `--contract-version`: thiếu
cờ đó engine rơi vào chế độ prose và thoát 1, nên lệnh ở mục 7 thiếu cờ sẽ đỏ vì
lý do khác với "binary hỏng". Và `swift test --package-path Engine` không nằm
trong `scripts/test.sh` — script đó chạy XCTest của app, appcast, dry run phát
hành và copy table; test engine là một lệnh riêng.

Nếu bất kỳ lệnh nào ở mục 1–8 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
