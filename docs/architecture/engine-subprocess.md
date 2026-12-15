# Engine như một helper binary

Tài liệu này trả lời bốn câu về engine: nó nằm ở đâu trong bundle, ai đóng gói nó
vào đó, app tìm nó bằng cách nào, và app gọi nó với môi trường gì. Phần giao thức
dòng nằm ở [../specs/engine-contract.md](../specs/engine-contract.md); phần tám
stage nằm ở [pipeline.md](pipeline.md).

Trạng thái ghi theo cây làm việc ngày 2026-11-24 trên nhánh `feat/native-engine`.
Hai mức, đừng gộp:

| Mức | Trạng thái | Ở đâu |
|---|---|---|
| Đường chạy thật của người dùng | `vibeduck-engine`, JSONL contract v1 | `Sources/Conversion/NativeEngine.swift`, mặc định ở `Sources/ConverterViewModel.swift:250` và `Sources/ExtensionUpdater.swift:121` |
| Phần còn lại của engine cũ | `CLIRunner` **không còn conform `ConversionEngine`**; nó giữ resolver node (trả `nil` trong bundle đã build), `RunError.cliNotFound` cho fixture prose, và nửa Xcode vẫn đang sống | `Sources/CLIRunner.swift:4-40`, `Sources/Core/ConversionRequest.swift:84-130` |

Mục 8 là các lệnh đọc lại đúng hai mức đó. Chỗ nào dưới đây nói về phần chưa có
thì nói rõ, để không ai đọc tài liệu này rồi tưởng app đã đi hết.

## 1. Vì sao là binary riêng, không phải library

Xem [../adr/0003-subprocess-boundary.md](../adr/0003-subprocess-boundary.md). Tóm
tắt phần ảnh hưởng tới tài liệu này: engine phải giữ được ba tính chất mà một
library link vào app không giữ được — crash của engine không giết app, cancel là
`killpg` chứ không phải cooperative, và `CLILease` giữ một slot thật
(`Sources/Core/CLILease.swift:81`). Đổi lại, phải trả giá bằng một lớp IPC, và
tài liệu này là cái giá đó.

## 2. Trong bundle có gì

| Đường dẫn | Là gì | Ai tạo |
|---|---|---|
| `Contents/Resources/engine/vibeduck-engine` | Một file thực thi, universal, không cần runtime | Script `Build Engine` (`project.yml:155-187`), chạy trước pha copy resource |
| `Contents/Resources/engine/` | Thư mục chứa **đúng** binary đó | Folder reference `Resources/engine` (`project.yml:58-60`) |

Thư mục **không** chứa `package.json`, `dist/cli.js` hay `LICENSE` của Viaduct
nữa, vì script build `rm -rf` thư mục trước khi `install` binary vào. Hệ quả cần
nhớ khi đọc checkout: `Resources/engine/` trên đĩa của một máy chưa build lại có
thể còn di tích của engine cũ bên cạnh binary — chúng không được ship, vì folder
reference chỉ chép những gì còn lại sau bước `rm -rf` đó.

Hai thứ đã biến mất cùng engine cũ, và không có gì thay thế chúng:

- `Contents/Resources/bin/node`, 284 MB trên đĩa, cùng hai script
  `Resources/bin/fetch-node.sh` và `Resources/bin/fetch-engine.sh`.
- `CLIRunner.resolveNode()` (`Sources/CLIRunner.swift:98-111`) — tìm node hệ thống
  qua `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin` rồi `which node`. Hàm còn
  trong code nhưng không còn đường nào trong bundle trả về một node.

Engine hiện tại **không có đường dự phòng**. Không có binary thì đó là
`ENGINE_MISSING`, không phải "thử một chỗ khác".

## 3. Cách đóng gói

### 3.1 Binary phải universal

`project.yml:31` khai `ARCHS: arm64 x86_64` với lý do ghi ngay trong file: Intel
Mac là target được hỗ trợ và một thay đổi mặc định của Xcode không được phép bỏ
nó. `scripts/release.sh` biến điều đó thành điều kiện phát hành — nó `die` nếu
`Contents/MacOS/Agent Duck` không có cả hai slice.

Hệ quả cho engine: `swift build` mặc định chỉ ra slice của máy đang build. Một
helper arm64-only nằm trong app universal **vẫn build xanh, vẫn ký được, và chỉ
hỏng khi người dùng Intel bấm Convert** — lúc đó `posix_spawn` trả `EBADARCH`. Vì
vậy bước build engine phải khai cả hai arch:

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

Engine được build bởi pre-build script tên `Build Engine` (`project.yml:155-187`).
Nó làm năm việc, theo thứ tự:

1. Map `CONFIGURATION` sang config của SwiftPM: `Release` → `release`, còn lại →
   `debug` (`:161-164`). Một bản app Debug chạy engine Debug là đúng ý: engine
   Debug nhanh hơn khi lặp và cùng symbol hoá được.
2. Gọi `swift build -c <config> --package-path "$SRCROOT/Engine" --arch arm64
   --arch x86_64` (`:166-167`), rồi lấy đường ra bằng `--show-bin-path`.
3. `rm -rf "$SRCROOT/Resources/engine"` rồi `mkdir -p` lại (`:172-173`). Bước xoá
   là bắt buộc chứ không phải dọn dẹp: folder reference chép **cả thư mục**, nên
   một file do engine cũ để lại sẽ được ship cùng binary mới.
4. `install -m 755` binary đó vào `$SRCROOT/Resources/engine/vibeduck-engine`
   (`:174`). `install -m 755` chứ không `cp` để quyền thực thi không phụ thuộc
   quyền của nguồn.
5. Ký ad-hoc với `--options runtime` (`:175`).

**Vì sao là pre-build, không phải post-build.** Folder reference `Resources/engine`
(`project.yml:58-60`) chép thư mục vào bundle trong pha copy resource. Binary phải
có mặt trước pha đó, nên nó phải được đặt vào thư mục nguồn trước — một post-build
script sẽ copy sau khi folder reference đã copy xong, và binary sẽ không vào
bundle.

**Hệ quả cần biết:** script ghi vào checkout. `Resources/engine/` đã bị gitignore
(`.gitignore:9-10`), nên binary không vào history và không làm bẩn `git status`,
nhưng nó **có** trên đĩa sau lần build đầu tiên.

Bước này là bước duy nhất: hai pre-build script cũ (`Fetch Node`, `Fetch Engine`)
đã bị xoá, cùng folder reference `Resources/bin`.

### 3.3 Ký ad-hoc trong build, và ký thật khi phát hành

Hai lần ký khác nhau, và đừng nhầm chúng:

| Lần ký | Ai ký | Dùng cho | Có đủ cho phát hành? |
|---|---|---|---|
| Build | script `Build Engine`, `--sign -` (`project.yml:186`) | chạy được trên máy dev | không |
| Phát hành | `scripts/release.sh` `sign_app` | bản phát hành | cần kiểm |

Ad-hoc là **bắt buộc tối thiểu**, không phải tuỳ chọn: Apple Silicon từ chối chạy
một Mach-O không có chữ ký nào, và Xcode không ký file resource. Thiếu bước này
thì app build xanh, cài được, và engine chết ở lần Convert đầu tiên với
`ENGINE_MISSING`-hoặc-tệ-hơn: `posix_spawn` trả lỗi không rõ nghĩa.

`sign_app` ký theo thứ tự trong-ra: các item lồng của Sparkle, rồi
`Sparkle.framework`, rồi `.appex`, rồi `.app`, cuối cùng
`codesign --verify --deep --strict`. Không có mục nào trong danh sách đó chạm
`Contents/Resources/`. Với `dist/cli.js` và `package.json` điều đó không thành vấn
đề vì chúng không phải Mach-O; một helper binary thì có.

Đây là chỗ **phải kiểm bằng lệnh, không bằng suy luận**: lần build phát hành đầu
tiên có engine trong bundle, chạy `sign_app` rồi đọc kết quả bước
`codesign --verify --deep --strict`. Nếu `--deep --strict` từ chối chữ ký ad-hoc
lồng trong bundle, cách sửa là một lệnh
`codesign --force --sign "$SIGN_IDENTITY" --options runtime` cho binary đó, đặt
trước lệnh ký `.app` — không phải thiết kế lại cách đóng gói.

Bù lại, phía kiểm tra đã có sẵn: `check_native_engine` (`scripts/release.sh:510`)
đọc `lipo -archs` của binary trong app và chạy chính binary đó. Nó là điều kiện
của cả `sign_app` lẫn `check_mounted_app`.

### 3.4 Quyền của app

Hai entitlement chỉ tồn tại vì Node đã bị xoá:

```
com.apple.security.cs.allow-jit
com.apple.security.cs.allow-unsigned-executable-memory
```

`Vibeduck.entitlements` hôm nay chỉ còn `com.apple.security.app-sandbox: false`
và `com.apple.security.network.client: true`, và `project.yml:130-131` khai đúng
hai dòng đó. Ràng buộc C2 ghi rõ vì sao không được thêm lại.

Engine native không cần JIT để chạy, nhưng nó **link JavaScriptCore** cho parse
check (`Engine/Sources/EngineCore/ParseCheck.swift`, chỉ gọi
`JSCheckScriptSyntax` — parse mà không chạy, xem
[../adr/0004-jsc-for-validation.md](../adr/0004-jsc-for-validation.md)). Parse-only
không xin executable memory, nhưng điều đó phải được kiểm trên một bản build
hardened thật, không được suy ra từ việc đọc API. Mục 8 đặt phép kiểm đó.

## 4. Cách app tìm engine

Chỗ code: `NativeEngine.bundledBinary` (`Sources/Conversion/NativeEngine.swift:22-28`),
cộng bản dùng cho test `binary(inBundle:)` (`:31-38`). Đây **là** engine mặc định:
`ConverterViewModel` và `ExtensionUpdater` khởi tạo với `NativeEngine()`
(`Sources/ConverterViewModel.swift:250`, `Sources/ExtensionUpdater.swift:121`).

Đường resolve có hai bước bắt buộc, không bước nào tra PATH:

| Bước | Kiểm gì | Hỏng thì |
|---|---|---|
| 1 | `Bundle.main.resourceURL/engine/vibeduck-engine` dựng được URL | `ENGINE_MISSING` |
| 2 | File có bit thực thi (`isExecutableFile`) | `ENGINE_MISSING` |

Bước thứ ba không bắt buộc trên mọi lượt convert: `--contract-version N --probe`
trả lời trong thời hạn. Nó là phép kiểm sức khoẻ, dùng ở màn Health, ở lần chạy
đầu, và ở `scripts/release.sh`. Cái bắt buộc trên mọi lượt là version negotiation
trong chính phiên (mục 5.4).

Khác biệt so với engine cũ, và đây là điều dễ làm ẩu: `resolveNode()` **được
phép** rơi về Homebrew rồi tới `which node` trong login shell, vì engine cũ cần
một runtime mà app không mang theo. Engine mới không có nhu cầu đó, nên mọi
fallback là một lỗ hổng: nó biến "bundle hỏng" thành "chạy một binary không rõ
nguồn gốc".

## 5. Cách app gọi engine

### 5.1 Dạng lệnh

```bash
"Agent Duck.app/Contents/Resources/engine/vibeduck-engine" \
  /Users/me/Downloads/demo.zip \
  --install --team auto --app-name Demo --bundle-id com.agentduck.demo \
  --contract-version 1
```

Tham số đầu tiên là đường dẫn input: một archive `.zip`/`.crx` hoặc một **thư
mục extension đã giải nén** (app stage thư mục như vậy cho nhập từ trình duyệt
và cho bản sao seed cài đặt) — engine copy cả cây với cùng giới hạn với archive.

`--contract-version` không phải tuỳ chọn khi app gọi: `NativeEngine.arguments`
(`Sources/Conversion/NativeEngine.swift:71-74`) thêm nó vào argv nếu caller chưa
nêu. Thiếu nó, engine rơi vào chế độ prose (`Engine/Sources/EngineCLI/Runner.swift`)
và app đọc JSONL sẽ thấy zero event — đúng loại im lặng mà ràng buộc C10 cấm.

Engine **từ chối flag lạ** thay vì bỏ qua (`Engine/Sources/EngineCLI/Invocation.swift:61-64`),
và điều đó quyết định argv hôm nay: `ConversionRequest.nativeArguments()`
(`Sources/Core/ConversionRequest.swift:75-82`) chỉ gửi bốn flag engine nhận —
`--install`, `--team`, `--app-name`, `--bundle-id`. Bốn tuỳ chọn chưa có flag
tương ứng nên chưa được gửi: `--force`, `--background-launch`, `--debug`,
`--panel-query`, `--page-script`. Đây là phần việc còn lại, không phải một lựa
chọn thiết kế — chi tiết ở [migration.md](migration.md) §8.

### 5.2 Thư mục làm việc

`cwd` là thư mục tạm của phiên, **không** phải thư mục engine
(`Sources/Conversion/NativeEngine.swift:128`, `FileManager.default.temporaryDirectory`).
Engine native không có template tương đối: nó nhận đường dẫn tuyệt đối và tạo
workspace riêng dưới `TMPDIR` (`vibeduck-engine-<UUID>`,
`Engine/Sources/EngineCLI/Runner.swift`). Một bundle đã ký là chỗ không được ghi,
và một `cwd` bên trong nó là chỗ engine sẽ cố ghi khi có sự cố.

### 5.3 Môi trường và PATH

App kế thừa môi trường của chính nó, nhưng **đặt lại PATH** thành bốn thư mục hệ
thống — không giữ PATH của người dùng:

```
PATH=/usr/bin:/bin:/usr/sbin:/sbin
```

Đó là toàn bộ thay đổi môi trường, ở đúng một chỗ:
`NativeEngine.environment` (`Sources/Conversion/NativeEngine.swift:174-178`). Phần
còn lại của môi trường được giữ, vì `HOME` là cách engine tìm certificate của
người dùng và `TMPDIR` là nơi nó staging.

Lý do: engine **ký `.appex` bằng certificate của người dùng**, nên môi trường
mà công cụ ký nhìn thấy là một phần của biên giới bảo mật. `/opt/homebrew/bin`
là thư mục người dùng ghi được, nên đặt nó lên PATH nghĩa là một shim ở đó có
thể chen vào bước ký. Engine gọi công cụ bằng đường dẫn tuyệt đối và tự ghim
lại PATH này cho mọi tiến trình con của nó
(`Engine/Sources/EngineCore/Subprocess.swift`), vì nó không được tin môi
trường do app truyền xuống; đường fallback `--packaging xcode`
([../adr/0007-template-packaging.md](../adr/0007-template-packaging.md)) cũng
chỉ nhận PATH đã ghim này.

Bốn thư mục đó đủ vì mọi công cụ engine cần trên đường chính đều nằm trong
`/usr/bin`: `codesign`, `security`, `sips`, `iconutil`. Chỉ đường fallback
`--packaging xcode` mới cần thêm `xcodebuild` và `xcrun`.

### 5.4 Version negotiation

App truyền version cao nhất nó biết (`NativeEngine.contractVersion = 1`,
`Sources/Conversion/NativeEngine.swift:18`); engine trả lời bằng version cao nhất
nó hỗ trợ mà `<=` số đó, và dùng nó làm `v` trên mọi dòng. Engine hỗ trợ đúng
`[1]` (`Engine/Sources/EngineCore/Contract.swift:15`), nên app xin 1 thì được 1.

Ba nhánh, và nhánh thứ ba là nhánh dễ quên:

| App xin | Engine trả lời | App làm gì |
|---|---|---|
| 1 | `v:1` trên mọi dòng | chạy bình thường |
| 0 (không version nào `<=` 0) | một dòng `error` `CONTRACT_VERSION_UNSUPPORTED`, exit 2 | hiện "cài lại app" |
| thiếu cờ | prose, exit 1 | coi là vi phạm contract |

Phía app, vi phạm được phát hiện chứ không bị bỏ qua: `v` đổi giữa phiên, `v` cao
hơn `NativeEngine.contractVersion`, hay `seq` nhảy, đều thành
`ENGINE_PROTOCOL_VIOLATION` (`Sources/Conversion/ConversionPipeline.swift:208-231`).
Chi tiết đầy đủ ở [../specs/engine-contract.md](../specs/engine-contract.md) §7.

### 5.5 Hai kênh, hai số phận

| Kênh | Nội dung | App làm gì |
|---|---|---|
| stdout | JSONL, mỗi dòng một object, flush từng dòng | decode, phát `Event` |
| stderr | text thô, không định dạng | gắn vào log với tiền tố riêng, không parse |
| stdin | không dùng | đóng |

`stdout` phải sạch tuyệt đối khi có `--contract-version`: không banner, không
dòng trống, không ANSI. Một dòng mở đầu bằng `{` mà không phải envelope hợp lệ là
`ENGINE_PROTOCOL_VIOLATION` cho cả phiên, không phải một dòng bị bỏ qua — bỏ qua
là cách một lỗi thành hai.

### 5.6 Cancel

App gửi `SIGTERM` tới **process group** (`Sources/Core/ProcessSupervisor.swift:475`),
chờ `killGrace` = 5 giây (`:71`), rồi `SIGKILL` (`:478`). Group là bắt buộc vì
engine spawn `codesign` (và trên đường fallback `--packaging xcode` là cả
`xcodebuild`); giết mỗi engine sẽ bỏ lại con mồ côi đang giữ bước ký.

Phía engine, hợp đồng nói nó bắt `SIGTERM`, dọn workspace, `exit(130)`, và
**không** phát `error` (contract §6). Hôm nay engine chưa cài signal handler nào:
`Engine/Sources/EngineCLI/Runner.swift:9` chỉ khai `case cancelled = 130` trong
enum exit code, và `Engine/Sources/` không có `signal`/`sigaction` nào. Hệ quả
thật: `SIGTERM` giết engine ngay với exit 143 (128+15), `defer` dọn workspace
không chạy, và thư mục `vibeduck-engine-<UUID>` nằm lại trong `TMPDIR`. Đó là lý
do runbook có một mục về thư mục tạm bị bỏ lại, và là một việc còn mở — không
phải tài liệu sai.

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

```text
Người dùng bấm Convert
        │
        ▼
① ConverterViewModel.userConvert()            Sources/ConverterViewModel.swift:388
        │  signing gate (SigningService); Xcode không chặn convert (ADR-0007)
        │  fail → dừng, engine chưa từng chạy
        ▼
② ConversionRequest.nativeArguments()         Sources/Core/ConversionRequest.swift:75
        │  [input, --install, --team …, --app-name …, --bundle-id …]
        │  NativeEngine.arguments thêm --contract-version 1
        ▼
③ ConversionPipeline.beginAttempt() → generation
        │
        ▼
④ CLILease.acquire(owner: .conversion)        Sources/Core/CLILease.swift:81
        │  flock trên engine.lock — một job một lúc, xuyên process
        ▼
⑤ NativeEngine.run(args:)                     Sources/Conversion/NativeEngine.swift:103
        │  env: PATH bốn thư mục hệ thống · cwd: TMPDIR
        │  ProcessSupervisor → posix_spawn, process group riêng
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
⑥ ConversionPipeline.receive(_:generation:)   ConversionPipeline.swift:184
        │  dòng mở đầu bằng "{" → receiveContractLine (:208)
        │  decode JSON theo `type`; `seq` phải liền, `v` phải bằng nhau
        │  guard generation == self.generation
        │  guard next.rawValue > currentPhase().rawValue
        ▼
⑦ ConverterViewModel.handle(_:)               ConverterViewModel.swift:864
        │  phase → PhaseStepper (ring, fraction)
        │  issue/transform/result → report của phiên
        ▼
⑧ ConversionPipeline.finish(_:args:token:generation:)   ConversionPipeline.swift:282
        │  release engine slot TRƯỚC, rồi mới phát .exited
        ▼
⑨ ConverterViewModel.finishRun(exit:)         ConverterViewModel.swift:895
        │  exit 0 + `result` → .finishing
        │  exit ≠ 0 → failure card từ `error.code` + `error.fix`
        ▼
⑩ completeFinishing() → openConvertedApp()     ConverterViewModel.swift:994, :1005
        │  NSWorkspace mở .app; Safari hiện sheet bật extension
        ▼
⑪ Đã cài: history ghi path từ `artifact` kind app + reportPath từ `result`
```

Bốn chi tiết trong sơ đồ dễ làm sai khi sửa engine — slot trả trước khi báo exit,
`generation` chặn event của run cũ, phase chỉ tiến, và `ConversionPipelineTests`
không được sửa — nằm ở [pipeline.md](pipeline.md) §5.

Một chỗ trong sơ đồ còn lệch với engine native, và nó không nằm ở đường ống:
⑨ có một nhánh tự chạy lại khi extension bị từ chối chỉ vì là content blocker
(`Sources/ConverterViewModel.swift:906-914`). Nhánh đó nối `--force` vào argv của
lần chạy trước, mà `--force` chưa có trong `Invocation.parse` — engine trả exit 2
(usage). Trên engine native, một lần tự chạy lại như vậy không cứu được gì. Đó là
việc của Giai đoạn F, ghi ở [migration.md](migration.md) §8.

## 8. Cách kiểm chứng tài liệu này còn đúng

```bash
# 1. Chỉ còn một nơi dựng môi trường cho engine, và PATH là bốn thư mục hệ thống.
grep -n "PATH" Sources/Conversion/NativeEngine.swift
grep -n "PATH" Sources/CLIRunner.swift        # đường cũ, không dùng cho convert

# 2. Không còn node, không còn script fetch, không còn folder reference Resources/bin.
ls Resources/bin 2>&1                                      # "No such file or directory"
grep -rn "fetch-node\|fetch-engine\|Resources/bin" project.yml scripts/ .gitignore   # rỗng

# 3. Engine vẫn là binary, không phải framework.
grep -rn "import .*Engine" Sources/ || echo "sạch — app không import module engine"
grep -n "executable(name:" Engine/Package.swift

# 4. Binary là universal và trả lời contract v1.
BIN="$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"
lipo -archs "$BIN"                    # x86_64 arm64
"$BIN" --contract-version 1 --probe   # một dòng JSONL, exit 0
"$BIN" --probe                        # exit 1: prose không được implement

# 5. Binary trong bundle được ký, và script phát hành kiểm đúng nó.
APP="/Applications/Agent Duck.app"
codesign --verify --strict "$APP/Contents/Resources/engine/vibeduck-engine"
grep -n "vibeduck-engine" scripts/release.sh              # check_native_engine

# 6. Không còn entitlement JIT.
codesign -d --entitlements :- "$APP" 2>/dev/null | grep -c allow-jit   # kỳ vọng: 0
grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml Vibeduck.entitlements  # rỗng

# 7. Engine chưa bắt SIGTERM: exit 143, không có event error.
"$BIN" /tmp/demo.zip --contract-version 1 & PID=$!; sleep 1; kill -TERM $PID; wait $PID; echo "exit=$?"
```

`/tmp/demo.zip` ở mục 7 dựng theo [../runbook/engine.md](../runbook/engine.md) §3.

Nếu mục 1–6 cho kết quả khác mô tả ở trên, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ để sửa `project.yml`. Mục 7 mô tả một việc **chưa
làm**, nên nó đỏ là đúng; khi engine cài signal handler, mục 7 phải đổi thành
`exit=130` và không còn thư mục tạm bị bỏ lại.
