# Engine như một helper binary

Tài liệu này trả lời bốn câu về engine native: nó nằm ở đâu trong bundle, ai
đóng gói nó vào đó, app tìm nó bằng cách nào, và app gọi nó với môi trường gì.
Phần giao thức dòng nằm ở [../specs/engine-contract.md](../specs/engine-contract.md);
phần tám stage nằm ở [pipeline.md](pipeline.md).

Trạng thái ghi theo cây làm việc ngày 2026-11-24 (HEAD `018170d`, cộng phần Giai
đoạn D và F chưa commit). Ba mức khác nhau, đừng gộp:

| Mức | Trạng thái | Ai đang dùng |
|---|---|---|
| Đường chạy thật của người dùng | engine cũ (node + `dist/cli.js`) | `Sources/ConverterViewModel.swift:213` vẫn mặc định `CLIRunner.shared` |
| Cơ chế của engine mới | có: build+ký helper ở pre-build, resolve binary, spawn với env sạch, decode JSONL | `Sources/Conversion/NativeEngine.swift`, `Sources/Conversion/EngineEvent.swift` |
| Phần còn thiếu | nửa đóng gói của `emit` (`.appex`, `.app`, ký), `verify`, `report`, và việc chọn engine mới làm mặc định | — |

Mục 8 là các lệnh đọc lại đúng ba mức đó. Chỗ nào dưới đây nói về tương lai thì
nói rõ, để không ai đọc tài liệu này rồi tưởng app đã chạy engine mới.

## 1. Vì sao là binary riêng, không phải library

Xem [../adr/0003-subprocess-boundary.md](../adr/0003-subprocess-boundary.md). Tóm
tắt phần ảnh hưởng tới tài liệu này: engine phải giữ được ba tính chất mà một
library link vào app không giữ được — crash của engine không giết app, cancel là
`killpg` chứ không phải cooperative, và `CLILease` giữ một slot thật
(`Sources/Core/CLILease.swift:16`). Đổi lại, phải trả giá bằng một lớp IPC, và
tài liệu này là cái giá đó.

## 2. Trong bundle có gì

| Đường dẫn | Là gì | Ai tạo |
|---|---|---|
| `Contents/Resources/engine/vibeduck-engine` | Một file thực thi, universal, không cần runtime | Script `Build Engine` (`project.yml:168-190`), chạy trước pha copy resource |
| `Contents/Resources/engine/` | Thư mục chứa đúng binary đó | Folder reference `Resources/engine` trong `project.yml` |

Đường dẫn thư mục **không đổi** so với hôm nay: `CLIRunner.bundledEngineDir` đã
trỏ vào `Contents/Resources/engine` (`Sources/CLIRunner.swift:25-27`). Cái đổi là
nội dung: hôm nay là `package.json` + `dist/cli.js` + `LICENSE` của Viaduct, sau
Giai đoạn G là một binary.

Hai thứ biến mất cùng lúc và không có gì thay thế chúng:

- `Contents/Resources/bin/node` (`Sources/CLIRunner.swift:73-77`), 284 MB.
- `CLIRunner.resolveNode()` (`Sources/CLIRunner.swift:82-95`) — tìm node hệ thống
  qua `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin` rồi `which node`.

Sau khi đổi, engine **không có đường dự phòng**. Không có binary thì đó là
`ENGINE_MISSING`, không phải "thử một chỗ khác".

## 3. Cách đóng gói

### 3.1 Binary phải universal

`project.yml:28` khai `ARCHS: arm64 x86_64` với lý do ghi ngay trong file: Intel
Mac là target được hỗ trợ và một thay đổi mặc định của Xcode không được phép bỏ
nó. `scripts/release.sh:578-579` biến điều đó thành điều kiện phát hành — nó
`die` nếu `Contents/MacOS/Agent Duck` không có cả hai slice.

Hệ quả cho engine: `swift build` mặc định chỉ ra slice của máy đang build. Một
helper arm64-only nằm trong app universal **vẫn build xanh, vẫn ký được, và chỉ
hỏng khi người dùng Intel bấm Convert** — lúc đó `posix_spawn` trả `EBADARCH`.
Vì vậy bước build engine phải khai cả hai arch:

```bash
swift build --package-path Engine -c release --arch arm64 --arch x86_64
```

Đường ra không cố định giữa các phiên bản SwiftPM, nên lấy bằng `--show-bin-path`
thay vì hardcode:

```bash
swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path
# hôm nay: Engine/.build/out/Products/Release
```

### 3.2 Bước build trong `project.yml`

Engine được build bởi một pre-build script tên `Build Engine`
(`project.yml:168-190`). Nó làm bốn việc, theo thứ tự:

1. Map `CONFIGURATION` sang config của SwiftPM: `Release` → `release`, còn lại →
   `debug`. Một bản app Debug chạy engine Debug là đúng ý: engine Debug nhanh hơn
   khi lặp và cùng symbol hoá được.
2. Gọi `swift build -c <config> --package-path "$SRCROOT/Engine" --arch arm64
   --arch x86_64` (`:182`), rồi lấy đường ra bằng `--show-bin-path`.
3. `install -m 755` binary đó vào `$SRCROOT/Resources/engine/vibeduck-engine`
   (`:189`). `install -m 755` chứ không `cp` để quyền thực thi không phụ thuộc
   quyền của nguồn.
4. Ký ad-hoc với `--options runtime` (`:190`).

**Vì sao là pre-build, không phải post-build.** Folder reference `Resources/engine`
(`project.yml:58`) chép **cả thư mục** vào bundle trong pha copy resource. Binary
phải có mặt trước pha đó, nên nó phải được đặt vào thư mục nguồn trước — một
post-build script sẽ copy sau khi folder reference đã copy xong, và binary sẽ không
vào bundle.

**Hệ quả cần biết:** script ghi vào checkout. `Resources/engine/` đã bị gitignore
(`.gitignore:13`), nên binary không vào history và không làm bẩn `git status`,
nhưng nó **có** trên đĩa sau lần build đầu tiên. Ai đọc `Resources/engine/` để tìm
engine cũ phải nhớ nó có thể đã bị binary mới nằm cạnh.

Bước này chưa xoá hai bước cũ (`Fetch Node`, `Fetch Engine` ở `project.yml:156-166`).
Chúng tồn tại tới Giai đoạn G, khi `Resources/bin` và engine cũ biến mất; trong
khoảng giữa, cả hai engine cùng nằm trong bundle và chỉ engine mới được gọi
([migration.md](migration.md) §9).

### 3.3 Ký ad-hoc trong build, và ký thật khi phát hành

Hai lần ký khác nhau, và đừng nhầm chúng:

| Lần ký | Ai ký | Dùng cho | Có đủ cho phát hành? |
|---|---|---|---|
| Build | script `Build Engine`, `--sign -` (`project.yml:190`) | chạy được trên máy dev | không |
| Phát hành | `scripts/release.sh:542-557` | bản phát hành | cần kiểm |

Ad-hoc là **bắt buộc tối thiểu**, không phải tuỳ chọn: Apple Silicon từ chối chạy
một Mach-O không có chữ ký nào, và Xcode không ký file resource. Thiếu bước này
thì app build xanh, cài được, và engine chết ở lần Convert đầu tiên với
`ENGINE_MISSING`-hoặc-tệ-hơn: `posix_spawn` trả lỗi không rõ nghĩa.

`sign_app` (`scripts/release.sh:542-557`) ký theo thứ tự trong-ra: các item lồng
của Sparkle, rồi `Sparkle.framework`, rồi `.appex`, rồi `.app`, cuối cùng
`codesign --verify --deep --strict` (`:557`). Không có mục nào trong danh sách đó
chạm `Contents/Resources/`. Với `dist/cli.js` và `package.json` điều đó không
thành vấn đề vì chúng không phải Mach-O; một helper binary thì có.

Đây là chỗ **phải kiểm bằng lệnh, không bằng suy luận**: lần build phát hành đầu
tiên có engine trong bundle, chạy `sign_app` rồi đọc kết quả bước `:557`. Nếu
`--verify --deep --strict` từ chối chữ ký ad-hoc lồng trong bundle, cách sửa là
một lệnh `codesign --force --sign "$SIGN_IDENTITY" --options runtime` cho binary
đó, đặt trước lệnh ký `.app` tại `:553` — không phải thiết kế lại cách đóng gói.

### 3.4 Quyền của app

Hai entitlement chỉ tồn tại vì Node (`project.yml:132-133`:
`com.apple.security.cs.allow-jit` và
`com.apple.security.cs.allow-unsigned-executable-memory`) bị xoá ở Giai đoạn G.
Ràng buộc C2 ghi rõ điều này.

Engine native không cần JIT để chạy, nhưng nó **link JavaScriptCore** cho parse
check (`Engine/Sources/EngineCore/ParseCheck.swift:3`, chỉ gọi
`JSCheckScriptSyntax` — parse mà không chạy, xem
[../adr/0004-jsc-for-validation.md](../adr/0004-jsc-for-validation.md)). Đây là
chỗ duy nhất mà việc xoá `allow-jit` có thể cắn: parse-only không xin executable
memory, nhưng điều đó phải được kiểm trên một bản build hardened thật, không
được suy ra từ việc đọc API. Mục 8 đặt phép kiểm đó vào đúng giai đoạn.

## 4. Cách app tìm engine

Chỗ code: `NativeEngine.engineBinary(inBundle:)`
(`Sources/Conversion/NativeEngine.swift:41`). Nó **chưa** là engine mặc định:
`ConverterViewModel` và `ExtensionUpdater` vẫn khởi tạo với `CLIRunner.shared`
(`Sources/ConverterViewModel.swift:213`, `Sources/ExtensionUpdater.swift:80`), tức
đường chạy thật hôm nay vẫn là node. Đổi chỗ mặc định đó là Giai đoạn F.

Đường resolve có ba bước, không có bước nào tra PATH:

| Bước | Kiểm gì | Hỏng thì |
|---|---|---|
| 1 | `Bundle.main.resourceURL/engine/vibeduck-engine` tồn tại | `ENGINE_MISSING` |
| 2 | File có bit thực thi (`isExecutableFile`) | `ENGINE_MISSING` |
| 3 | `--contract-version N --probe` trả lời trong thời hạn | `ENGINE_PROTOCOL_VIOLATION` |

Bước 3 không bắt buộc trên mọi lượt convert — nó là phép kiểm sức khoẻ, dùng ở
màn Health và ở lần chạy đầu. Cái bắt buộc trên mọi lượt là version negotiation
trong chính phiên (mục 5.4).

Khác biệt so với hôm nay, và đây là điều dễ làm ẩu: `resolveNode()` **được phép**
rơi về Homebrew rồi tới `which node` trong login shell, vì engine cũ cần một
runtime mà app không mang theo. Engine mới không có nhu cầu đó, nên mọi fallback
là một lỗ hổng: nó biến "bundle hỏng" thành "chạy một binary không rõ nguồn gốc".

## 5. Cách app gọi engine

### 5.1 Dạng lệnh

```bash
"Agent Duck.app/Contents/Resources/engine/vibeduck-engine" \
  /Users/me/Downloads/demo.zip \
  --install --team auto --app-name Demo --bundle-id com.vibeduck.demo \
  --contract-version 1
```

`--contract-version` không phải tuỳ chọn khi app gọi. Thiếu nó, engine rơi vào
chế độ prose (`Engine/Sources/EngineCLI/Runner.swift`), và app đọc JSONL sẽ thấy
zero event — đúng loại im lặng mà ràng buộc C10 cấm.

### 5.2 Thư mục làm việc

`cwd` là thư mục tạm của phiên, **không** phải thư mục engine. Hôm nay
`CLIRunner.invocation(node:cli:args:)` đặt `cwd` là thư mục engine
(`Sources/CLIRunner.swift:469-481`) vì `cli.js` cần resolve template tương đối.
Engine native không có template tương đối: nó nhận đường dẫn tuyệt đối và tạo
workspace riêng dưới `TMPDIR` (`vibeduck-engine-<UUID>`,
`Engine/Sources/EngineCLI/Runner.swift`). Vì thế `cwd` cũng đổi sang thư mục tạm
(`Sources/Conversion/NativeEngine.swift`) — một bundle đã ký là chỗ không được ghi,
và một `cwd` bên trong nó là chỗ engine sẽ cố ghi khi có sự cố.

### 5.3 Môi trường và PATH

App kế thừa môi trường của chính nó, nhưng **đặt lại PATH** thành bốn thư mục hệ
thống — không giữ PATH của người dùng:

```
PATH=/usr/bin:/bin:/usr/sbin:/sbin
```

Lý do nằm ngay trong code hôm nay (`Sources/CLIRunner.swift:469-481`): engine
resolve `xcrun` và `xcodebuild` bằng tên trần và **ký `.appex` bằng certificate
của người dùng**. `/opt/homebrew/bin` là thư mục người dùng ghi được, nên đặt nó
lên PATH nghĩa là một shim ở đó có thể chen vào bước ký. Engine native thừa
hưởng nguyên quy tắc này, và nó nặng hơn với engine mới, vì engine mới gọi
`codesign` trực tiếp chứ không qua một runtime trung gian.

Bốn thư mục đó đủ vì mọi công cụ engine cần đều nằm trong `/usr/bin`:
`xcrun`, `xcodebuild`, `codesign`, `security`, `ditto`, `lsregister` (thực ra
`lsregister` nằm trong Safari framework, gọi bằng đường dẫn tuyệt đối).

### 5.4 Version negotiation

App truyền version cao nhất nó biết; engine trả lời bằng version cao nhất nó hỗ
trợ mà `<=` số đó, và dùng nó làm `v` trên mọi dòng. Hôm nay engine hỗ trợ đúng
`[1]` (`Engine/Sources/EngineCore/Contract.swift:9-16`), nên app xin 1 thì được 1.

Ba nhánh, và nhánh thứ ba là nhánh dễ quên:

| App xin | Engine trả lời | App làm gì |
|---|---|---|
| 1 | `v:1` trên mọi dòng | chạy bình thường |
| 0 (không version nào `<=` 0) | một dòng `error` `CONTRACT_VERSION_UNSUPPORTED`, exit 2 | hiện "cài lại app" |
| thiếu cờ | prose, exit 1 hôm nay | coi là vi phạm contract |

Chi tiết đầy đủ ở [../specs/engine-contract.md](../specs/engine-contract.md) §7.

### 5.5 Hai kênh, hai số phận

| Kênh | Nội dung | App làm gì |
|---|---|---|
| stdout | JSONL, mỗi dòng một object, flush từng dòng | decode, phát `Event` |
| stderr | text thô, không định dạng | gắn vào log với tiền tố riêng, không parse |
| stdin | không dùng | đóng |

`stdout` phải sạch tuyệt đối khi có `--contract-version`: không banner, không
dòng trống, không ANSI. Một dòng không parse được là `ENGINE_PROTOCOL_VIOLATION`
cho cả phiên, không phải một dòng bị bỏ qua — bỏ qua là cách một lỗi thành hai.

### 5.6 Cancel

App gửi `SIGTERM` tới **process group** (`Sources/Core/ProcessSupervisor.swift:409-417`),
chờ `killGrace` = 5 giây (`:65`), rồi `SIGKILL`. Group là bắt buộc vì engine
spawn `xcodebuild` và `codesign`; giết mỗi engine sẽ bỏ lại con mồ côi đang giữ
khoá build.

Phía engine, hợp đồng nói nó bắt `SIGTERM`, dọn workspace, `exit(130)`, và
**không** phát `error` (contract §6). Hôm nay engine chưa cài signal handler nào
— `Engine/Sources/EngineCLI/Runner.swift` chỉ khai `case cancelled = 130` trong
enum exit code. Hệ quả thật: `SIGTERM` giết engine ngay, `defer` dọn workspace
không chạy, và thư mục `vibeduck-engine-<UUID>` nằm lại trong `TMPDIR`. Đây là
việc của Giai đoạn D, và là lý do runbook có một mục về thư mục tạm bị bỏ lại.

## 6. PATH safety, phát biểu thành luật

Bốn luật, không phải bốn gợi ý:

1. **Engine không tra PATH của người dùng.** Nó nhận PATH từ app và không đọc
   `~/.zshrc`, không gọi login shell, không `which`.
2. **Engine không gọi `env`, `sh -l`, hay bất cứ thứ gì resolve được từ PATH
   người dùng.** Muốn chạy một công cụ thì gọi bằng đường dẫn tuyệt đối.
3. **App không bao giờ đặt thư mục người dùng ghi được lên PATH của engine.**
   `/opt/homebrew/bin`, `/usr/local/bin`, `~/bin`, `~/.nvm/...` đều vi phạm.
4. **Không có fallback sang binary ngoài bundle.** Thiếu engine là
   `ENGINE_MISSING`; không có "thử cái khác".

Luật 2 và 3 tồn tại vì cùng một lý do: bước ký trong engine chạy với quyền của
người dùng và tiêu thụ một certificate. Một `codesign` bị thay bằng shim là một
chữ ký giả trên một app người dùng sẽ mở.

## 7. Luồng một lần Convert

Sơ đồ dưới đây là luồng **đích**, tức sau Giai đoạn F. Chỗ nào hôm nay chưa có
thì đánh dấu, để không ai đọc tài liệu này rồi tưởng app đã chạy như vậy.

```
Người dùng bấm Convert
        │
        ▼
① ConverterViewModel.userConvert()            Sources/ConverterViewModel.swift:328
        │  Xcode gate + signing gate (ToolchainProbe, SigningService)
        │  fail → dừng, engine chưa từng chạy
        ▼
② ConversionRequest.arguments()               Sources/Core/ConversionRequest.swift:73
        │  [input, --install, --team …, --contract-version 1]
        ▼
③ ConversionPipeline.beginAttempt() → generation
        │
        ▼
④ CLILease.acquire(owner: .conversion)        Sources/Core/CLILease.swift:81
        │  flock trên engine.lock — một job một lúc, xuyên process
        ▼
⑤ ConversionEngine.run(args:)                 ConversionPipeline.swift:7-12
        │  cài đặt: NativeEngine (engine mới) hoặc CLIRunner (engine cũ).
        │  Hôm nay mặc định là CLIRunner — Sources/ConverterViewModel.swift:213.
        │  NativeEngine: env đặt lại PATH, cwd là thư mục tạm, thêm
        │  --contract-version vào argv. CLIRunner: cwd là thư mục engine.
        │  Cả hai đi qua ProcessSupervisor → posix_spawn.
        ▼
        vibeduck-engine — subprocess, một lần chạy, không tái sử dụng
          stage:  ingest → parse → model → plan → transform → emit → verify → report
          event:  phase · issue · transform · artifact · result · error
          kênh:   stdout = JSONL, mỗi dòng một object, flush ngay
                  stderr = text thô cho log, không ai parse
                  stdin  = không dùng
                                │
                                │ mỗi dòng → một Event
                                ▼
⑥ ConversionPipeline.receive(line:)            ConversionPipeline.swift:134
        │  decode JSON theo `type`; `seq` phải tăng, `v` phải bằng nhau
        │  guard generation == self.generation
        │  guard next.rawValue > currentPhase().rawValue
        ▼
⑦ ConverterViewModel.handle(_:)                 ConverterViewModel.swift:732
        │  phase → PhaseStepper (ring, fraction)
        │  issue/transform → report của phiên
        ▼
⑧ ConversionPipeline.finish(code:)             ConversionPipeline.swift:150
        │  release engine slot TRƯỚC, rồi mới phát .exited
        ▼
⑨ ConverterViewModel.finishRun(exit:)          ConverterViewModel.swift:759
        │  exit 0 + `result` → .finishing
        │  exit ≠ 0 → failure card từ `error.code` + `error.fix`
        ▼
⑩ completeFinishing() → openConvertedApp()     ConverterViewModel.swift:836, :847
        │  NSWorkspace mở .app; Safari hiện sheet bật extension
        ▼
⑪ Đã cài: history ghi path từ `artifact` kind app + reportPath từ `result`
```

Hôm nay luồng này dừng ở ⑥: ⑤ vẫn spawn `node + dist/cli.js`, và ⑥ vẫn parse
prose. Engine native đã đi được tới ⑤ nếu gọi tay (runbook), và ⑥ là Giai đoạn
F. Bốn chi tiết trong sơ đồ dễ làm sai khi thay engine — slot trả trước khi báo
exit, `generation` chặn event của run cũ, phase chỉ tiến, và `ConversionPipelineTests`
không được sửa — nằm ở [pipeline.md](pipeline.md) §5.

## 8. Cách kiểm chứng tài liệu này còn đúng

```bash
# 1. Đường thư mục engine trong bundle chưa đổi, và chưa có fallback nào khác.
grep -n "Resources/engine\|appendingPathComponent(\"engine\"" Sources/CLIRunner.swift
# Kỳ vọng sau G: rỗng — resolveNode và bundledNode đã biến mất.
grep -n "resolveNode\|/opt/homebrew/bin/node\|whichViaShell(\"node\")" Sources/

# 2. Engine vẫn là binary, không phải framework.
grep -rn "import .*Engine" Sources/ || echo "sạch — app không import module engine"
grep -n "executable(name:" Engine/Package.swift

# 3. PATH của engine vẫn là bốn thư mục hệ thống, không hơn.
grep -n "PATH" Sources/CLIRunner.swift

# 4. Binary là universal. Lệnh này đỏ cho tới khi bước build engine có --arch.
BIN="$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"
lipo -archs "$BIN"        # kỳ vọng: "x86_64 arm64" (thứ tự tuỳ lipo)

# 5. Binary trong bundle được ký. APP lấy từ build.sh (cài vào /Applications) hoặc
#    từ bản release: .release/<version>/stage/Agent Duck.app (release.sh:71, :179).
APP="/Applications/Agent Duck.app"
codesign --verify --strict "$APP/Contents/Resources/engine/vibeduck-engine"

# 6. Engine xử lý cancel đúng hợp đồng: SIGTERM → exit 130, không có event error.
#    Hôm nay lệnh này cho 143 (128+15) vì engine chưa cài signal handler — đó là
#    trạng thái đúng của giai đoạn đang làm, không phải tài liệu sai.
BIN="$(swift build --package-path Engine --show-bin-path)/vibeduck-engine"
"$BIN" /tmp/demo.zip --contract-version 1 & PID=$!; sleep 1; kill -TERM $PID; wait $PID; echo "exit=$?"

# 7. Xoá allow-jit không làm JavaScriptCore chết trên bản hardened (Giai đoạn G).
#    Chạy trên bản .app đã build với hardened runtime, convert một extension có
#    background.js, rồi kiểm report không có PARSE_CHECK_UNAVAILABLE.
codesign -d --entitlements :- "$APP" 2>/dev/null | grep -c allow-jit   # kỳ vọng: 0
```

`/tmp/demo.zip` ở mục 6 dựng theo [../runbook/engine.md](../runbook/engine.md) §3.

Nếu mục 1–5 cho kết quả khác mô tả ở trên, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ để sửa `project.yml`.
