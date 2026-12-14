# ADR 0001 — Thay engine Viaduct bằng engine native

- Trạng thái: đã chốt
- Ngày: 2026-11-19
- Liên quan: [0002](0002-swift-over-rust.md), [0003](0003-subprocess-boundary.md), [0005](0005-license-path.md)

## Trạng thái triển khai

Quyết định đã chốt; việc thực hiện mới đi được một phần. Bảng dưới nói **năm vấn
đề ở mục Bối cảnh đã đo lại được chưa** — không phải tiến độ code, mà là bằng
chứng cho quyết định. Giai đoạn nào đang ở đâu xem
[../architecture/migration.md](../architecture/migration.md) §2.

| # | Vấn đề | Đo lại được chưa | Lệnh |
|---|---|---|---|
| 1 | Kích thước (284 MB Node) | chưa — Node vẫn trong bundle tới Giai đoạn G | `ls -la Resources/bin/node; du -sh Resources/engine` |
| 2 | Cấu hình neo theo Node | chưa — hai entitlement của Node vẫn bật tới G | `grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml` |
| 3 | App parse prose tiếng Anh | chưa — sáu phép parse còn; phía engine đã nói JSONL | `grep -rn "detect(from\|knownFailures\|installedPath\|stripANSI" Sources/` |
| 4 | Engine cũ không hội tụ | một phần — contract version có, nhưng `CLIRunner.Feature` vẫn gate theo semver engine tới F | `grep -n "static let .* = \"1\." Sources/CLIRunner.swift` |
| 5 | License PolyForm Shield | chưa — `Resources/engine/LICENSE` vẫn nằm đó tới G | `head -3 Resources/engine/LICENSE` |

Hai điều bảng này cố ý **không** nói, vì chúng chưa đúng:

- Không nói app đã chạy engine native. `ConverterViewModel` và `ExtensionUpdater`
  vẫn khởi tạo với `CLIRunner.shared`; engine mới có mặt trong bundle và có runner
  riêng, nhưng chưa phải đường chạy thật.
- Không nói bundle đã nhỏ lại. Kích thước chỉ đổi ở Giai đoạn G, khi `Resources/bin`
  và `Resources/engine` biến mất.

### Clean-room: một chỗ dễ hiểu nhầm

`Engine/Tests/EngineCLITests/CorpusTests.swift` đọc JavaScript trong
`Resources/engine/dist` — tức JavaScript của engine cũ — và chạy tokenizer cùng
transform của engine mới trên đó. Đây là **dùng làm input để thử**, không phải
copy: không dòng nào của engine cũ đi vào `Engine/Sources/`, và corpus đó biến mất
cùng `Resources/engine` ở Giai đoạn G. Ràng buộc C3 kiểm bằng
[0005](0005-license-path.md) §Quy trình clean-room, không bằng grep — lý do ở
[../constraints.md](../constraints.md) mục "C3 không kiểm được bằng grep".

## Bối cảnh

App đang bundle engine Viaduct 1.18.0 (`Sources/Core/EnginePin.swift:6`) cùng một
Node binary tự chứa. Năm vấn đề đo được:

**1. Kích thước.** App bundle đã build là 311 MB, trong đó `Contents/Resources/bin`
là 284 MB — chính là `Resources/bin/node` (297.440.688 byte). Engine Viaduct chỉ
1,3 MB (`Contents/Resources/engine`); bỏ Node đi thì phần còn lại khoảng 27 MB,
trong đó binary app là 20 MB và Sparkle 2,7 MB. DMG phát hành là 101.670.827
byte (97 MiB). Nói cách khác: 91% kích thước app là một JavaScript runtime mà
app chỉ dùng để chạy 1,3 MB JavaScript.

**2. Cấu hình bị neo theo Node.** `project.yml:4-6` ghi rõ deployment target
13.5 được chọn vì "bundled Node 26 runtime is built for macOS 13.5".
`project.yml:124-133` phải tắt App Sandbox và bật
`com.apple.security.cs.allow-jit` cùng `allow-unsigned-executable-memory` chỉ để
Node chạy được trong hardened runtime. Đây là hai quyền mà một app không có
JavaScript runtime không cần.

**3. App đọc engine bằng cách parse tiếng Anh.** Đây là chi phí ẩn lớn nhất:

- `Sources/ConvertPhase.swift:65-73` — `ConvertPhase.detect(from:)` suy ra phase
  bằng sáu phép `line.contains`: `"Extracting "`, `"Loaded \""`,
  `"Staging clean"`, `"safari-web-extension-packager"`, `"Building ("`, và
  `"Installed →"` / `"Installed:"`.
- `Sources/Conversion/ConversionPipeline.swift:173-182` — lỗi được nhận ra bằng
  tiền tố `✗`, rồi so khớp tiền tố chuỗi với bảng `knownFailures`
  (`ConversionPipeline.swift:194-200`).
- `Sources/Core/ConversionRequest.swift:115-150` — `ConversionOutput.stripANSI`
  và `installedPath(from:)` dò chuỗi `"Installed → "` / `"Installed: "`.

Mỗi chuỗi trên là một hợp đồng ngầm với engine, không có kiểu, không có version.
Engine đổi một chữ trong thông điệp là app mất một phase hoặc mất lý do lỗi, và
không có test nào bắt được vì test cũng dựa trên chính chuỗi đó
(`Tests/ConvertPhaseDetectTests.swift:7-25`).

**4. Engine cũ không hội tụ.** `Sources/CLIRunner.swift:36-43` liệt kê sáu khả
năng phải gate theo version engine: `backgroundLaunch` 1.11.8, `debugBuild`
1.12.0, `panelQuery` 1.15.0, `uninstall` 1.16.0, `pageScript` 1.18.0,
`bundleID` 1.18.0. Mỗi khả năng mới đến dưới dạng một bản phát hành engine mới,
kéo theo một lần bump pin và một nhánh `cliAtLeast` mới. Năng lực Safari không
được tích luỹ trong app; nó được tích luỹ trong một dependency bên ngoài mà app
chỉ quan sát được qua text.

**5. License.** `Resources/engine/LICENSE` là PolyForm Shield 1.0.0, cấm dùng
phần mềm để làm sản phẩm cạnh tranh. Xem [0005](0005-license-path.md).

## Quyết định

Viết engine mới bằng Swift, native, đóng gói thành **một helper binary riêng**
trong app bundle và gọi qua **subprocess**. Không chạy in-process.

- Giao thức app↔engine: JSONL trên stdout, mỗi dòng một JSON object, có cờ
  `--contract-version` để hai bên thoả thuận phiên bản.
- Giữ nguyên `CLIRunner` và `Tests/ConversionPipelineTests.swift`. Hình dạng
  "một tiến trình, đọc từng dòng, một exit code" không đổi; chỉ nội dung dòng
  đổi từ text tiếng Anh sang JSON.
- Quirk Safari trở thành **data** trong một registry, không phải code. Thêm quirk
  = thêm bản ghi.
- Mỗi transform có ba post-condition bắt buộc: parse check, idempotency, diff
  budget.
- Report là sản phẩm chính: liệt kê mọi thay đổi và mọi degradation.

Mục tiêu kích thước: xoá Node 284 MB, DMG từ 97 MB xuống khoảng 25 MB.

## Hệ quả

**Được:**

- App bundle từ 311 MB xuống khoảng 27 MB; DMG từ 97 MB xuống khoảng 25 MB.
- Bỏ được `allow-jit` và `allow-unsigned-executable-memory`
  (`project.yml:132-133`) — bề mặt tấn công hẹp hơn. Mọi thay đổi cấu hình đi
  qua `project.yml`; `Vibeduck.xcodeproj` và `Info.plist` bị XcodeGen ghi đè
  nên không sửa trực tiếp (`AGENTS.md`).
- Phase và lỗi có kiểu. `ConvertPhase.detect(from:)` biến mất; engine phát
  `{"type":"phase","phase":"staging"}` và app decode thẳng.
- Quirk Safari sửa được mà không cần một bản phát hành engine mới.

**Mất:**

- **Tri thức Safari 4-6 tháng đầu.** Toàn bộ hiểu biết đang nằm trong
  `Resources/engine/README.md:63-175` — analysis, manifest rewrite, toolbar
  button Safari không bao giờ click (`README.md:106-137`), runtime shim
  (`README.md:138-159`), staging/packaging (`README.md:160-175`) — phải viết
  lại từ đầu. Không được copy code (xem [0005](0005-license-path.md)), nên đây
  là 4-6 tháng học lại hành vi Safari bằng thực nghiệm.
- **Tự bảo trì.** Hiện tại một extension mới hỏng là chờ upstream vá. Sau khi
  đổi, không còn upstream. Mỗi quirk mới là việc của mình.
- **Chất lượng tạm thời thấp hơn.** Trong 4-6 tháng đầu, engine mới sẽ convert
  ít extension đúng hơn Viaduct 1.18.0. Đây là đánh đổi đã biết, không phải sự
  cố.
- **Report trở thành hợp đồng.** Vì engine không còn im lặng được, mọi
  degradation phải xuất hiện trong report. Đây là ràng buộc thiết kế, không phải
  tính năng thêm.

## Phương án đã cân nhắc và loại

| Phương án | Vì sao loại |
|---|---|
| Giữ Viaduct, xin commercial license | Vẫn 284 MB Node, vẫn parse text, vẫn phụ thuộc upstream. License chỉ giải quyết một trong năm vấn đề. |
| Fork Viaduct rồi sửa dần | PolyForm Shield cấm dùng để cạnh tranh; fork không làm vấn đề license biến mất. Vẫn là TypeScript + Node. |
| Viết lại bằng TypeScript, bundle runtime nhỏ hơn (Bun, hoặc Node SEA) | Vẫn cần một JS runtime trong bundle, vẫn parse text, vẫn không có kiểu. Giảm được kích thước nhưng không sửa được vấn đề 3 và 4. |
| Giữ engine, chỉ thay lớp giao tiếp (JSONL trên engine cũ) | Sửa được vấn đề 3, không sửa được 1, 2, 4, 5. Có thể làm như bước đệm, nhưng không phải đích. |
| **Engine native, helper binary, subprocess** | **Chọn.** |

## Cách kiểm chứng quyết định này còn đúng

Quyết định này đúng chừng nào năm vấn đề ở trên còn đúng. Kiểm tra lại bằng:

```bash
# 1. Node còn trong bundle không? (kỳ vọng: rỗng sau khi xong)
grep -rn "Resources/bin/node\|bundledNode\|resolveNode" project.yml Sources/

# 2. Kích thước app và DMG
du -sh ".release/<bản mới>/stage/Agent Duck.app"
du -sh ".release/<bản mới>/stage/Agent Duck.app/Contents/Resources/bin" 2>/dev/null
ls -lt Agent-Duck-*.dmg | head -1    # kỳ vọng < 30 MB

# 3. Quyền chỉ Node cần (kỳ vọng: rỗng)
grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml

# 4. App còn parse text tiếng Anh không? (kỳ vọng: rỗng)
grep -rn "Extracting \|Staging clean\|Installed →" Sources/
grep -rn "hasPrefix(\"✗\")" Sources/
```

Và bằng test:

- `Tests/ConvertPhaseDetectTests.swift` phải bị xoá hoặc viết lại — nếu nó còn
  xanh nguyên trạng thì app vẫn đang suy phase từ chuỗi tiếng Anh.
- `Tests/BundledEngineTests.swift:30-51` kiểm tra `dist/cli.js` và
  `package.json`; sau khi đổi, test tương đương phải kiểm tra helper binary và
  `--contract-version`, không phải một package npm.
- `bash scripts/test.sh` xanh, và `Tests/ConversionPipelineTests.swift` vẫn xanh
  mà không sửa dòng nào — đó là bằng chứng ranh giới subprocess được giữ.

Nếu bất kỳ mục nào ở trên cho kết quả ngược lại kỳ vọng, quyết định này đã bị
vi phạm ở đâu đó và cần rà lại.
