# ADR 0001 — Thay engine ngoài bằng engine native

- Trạng thái: đã chốt và đã thi hành
- Ngày: 2026-11-19
- Liên quan: [0002](0002-swift-over-rust.md), [0003](0003-subprocess-boundary.md), [0005](0005-license-path.md)

## Trạng thái triển khai

Quyết định này đã đi hết đường. Engine chuyển đổi hiện tại là
`vibeduck-engine`, một helper binary Swift native nằm ở
`Contents/Resources/engine/vibeduck-engine`, chạy như subprocess và nói JSONL
theo contract v1. Không còn engine nào khác trong bundle.

| Điều đã hứa | Số đo hôm nay | Kiểm bằng |
|---|---|---|
| Một binary nhỏ, không runtime | bản release universal **1 591 200 byte**, `lipo` ra `x86_64 arm64` | `du -h "$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"` |
| Đóng gói nhanh, không cần Xcode | template dựng sẵn cộng `codesign`, khoảng **1,25 giây** một lần đóng gói | [../architecture/pipeline.md](../architecture/pipeline.md) §stage 6 |
| Không còn runtime thông dịch trong bundle | `Resources/bin/` không còn; `ls Resources/bin` trả "No such file or directory" | `ls Resources/bin` |
| Không còn entitlement chỉ runtime lạ cần | `allow-jit` và `allow-unsigned-executable-memory` không còn trong `project.yml` lẫn `Vibeduck.entitlements` | `grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml Vibeduck.entitlements` |
| Tám stage có tên và hợp đồng | ingest → parse → model → plan → transform → emit → verify → report | [../architecture/pipeline.md](../architecture/pipeline.md) §1 |

Một việc còn mở, và nó thuộc phía app chứ không phải engine: `CLIRunner` giữ
nhánh đọc prose tiếng Anh cho fixture test, nên `CompatibilityCheck`, `--logs`
và uninstall chưa có đường native. Nhánh đó không phải đường chạy của người
dùng, nhưng nó vẫn là code sống.

## Bối cảnh

App từng bundle **một engine ngoài viết bằng JavaScript**, chạy trên một Node
binary tự chứa — khoảng **284 MB** trong một app bundle chưa tới 30 MB phần
còn lại. Năm vấn đề đo được, và bốn trong số đó là hệ quả trực tiếp của việc
đó:

**1. Kích thước.** Gần như toàn bộ app bundle là một JavaScript runtime mà app
chỉ dùng để chạy hơn một megabyte JavaScript. DMG phát hành khi đó nặng 97 MiB.

**2. Cấu hình bị neo theo runtime.** Deployment target bị chọn theo bản Node
đi kèm, và `project.yml` phải tắt App Sandbox cộng bật hai entitlement
(`allow-jit`, `allow-unsigned-executable-memory`) chỉ để runtime đó chạy được
trong hardened runtime. Một app không có runtime thông dịch không cần quyền
nào trong hai quyền đó.

**3. App đọc engine bằng cách parse prose tiếng Anh.** `ConvertPhase.detect(from:)`
suy phase từ sáu phép `line.contains` (`Sources/ConvertPhase.swift:65-73`),
lỗi được nhận ra bằng tiền tố `✗` rồi so khớp tiền tố với bảng
`knownFailures` (`Sources/Conversion/ConversionPipeline.swift:173-200`), và
`ConversionOutput.stripANSI`/`installedPath(from:)` dò chuỗi `"Installed → "`
(`Sources/Core/ConversionRequest.swift:115-150`). Mỗi chuỗi là một hợp đồng
ngầm, không kiểu, không version; engine đổi một chữ là app mất một phase hoặc
mất lý do lỗi, và test cũng dựa trên chính chuỗi đó nên không bắt được.

**4. Năng lực Safari không tích luỹ trong app.** Mỗi khả năng mới đến dưới
dạng một bản phát hành engine mới, kéo theo một lần bump pin và một nhánh gate
theo semver (`CLIRunner.Feature`, `Sources/Core/ConversionRequest.swift:93-130`).
Năng lực Safari nằm trong một dependency bên ngoài mà app chỉ quan sát được
qua text.

**5. License bên thứ ba.** Engine ngoài phát hành dưới một license cấm dùng nó
để làm sản phẩm cạnh tranh — đúng thứ Agent Duck làm. Chi tiết đường đi ở
[0005](0005-license-path.md).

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
- Tám stage, mỗi transform có ba post-condition bắt buộc: parse check,
  idempotency, diff budget.
- Report là sản phẩm chính: liệt kê mọi thay đổi và mọi degradation.
- Đóng gói bằng host template dựng sẵn cộng `codesign`, để convert không cần
  Xcode ([0007](0007-template-packaging.md)).

## Hệ quả

**Được:**

- App bundle nhỏ lại còn phần Swift cộng Sparkle và binary engine; DMG rời khỏi
  mức 97 MiB. Ngân sách đích là khoảng 25 MB.
- Bỏ được `allow-jit` và `allow-unsigned-executable-memory`; bề mặt
  tấn công hẹp hơn. Mọi thay đổi cấu hình đi qua `project.yml` —
  `Vibeduck.xcodeproj` và `Info.plist` bị XcodeGen ghi đè nên không sửa trực
  tiếp (`AGENTS.md`).
- Phase và lỗi có kiểu. Engine phát `{"type":"phase","phase":"staging"}` và app
  decode thẳng, thay vì dò chuỗi.
- Convert nhanh: đóng gói khoảng 1,25 giây thay cho route `xcodebuild` 21,6
  giây, và người dùng cuối không phải cài thêm 6 GB Xcode.
- Tự chủ: thêm khả năng Safari là sửa repo này, không chờ ai phát hành gì.

**Mất:**

- **Tri thức Safari phải học lại.** Hiểu biết về analysis, manifest rewrite,
  toolbar button Safari không bao giờ click, runtime shim, staging và packaging
  phải viết lại bằng thực nghiệm, vì không được copy code
  ([0005](0005-license-path.md)). Đây là 4-6 tháng, không phải vài tuần.
- **Tự bảo trì.** Một extension mới hỏng thì không còn ai vá hộ; mỗi quirk mới
  là việc của mình.
- **Chất lượng tạm thời thấp hơn** trong giai đoạn đầu, khi engine mới còn
  convert ít extension đúng hơn engine cũ. Đây là đánh đổi đã biết, không phải
  sự cố.
- **Report trở thành hợp đồng.** Vì engine không được im lặng, mọi degradation
  phải xuất hiện trong report. Đây là ràng buộc thiết kế, không phải tính năng
  thêm.

## Phương án đã cân nhắc và loại

| Phương án | Vì sao loại |
|---|---|
| Giữ engine ngoài, xin license thương mại | Vẫn giữ nguyên runtime nặng, vẫn parse text, vẫn phụ thuộc upstream. License chỉ giải quyết một trong năm vấn đề. |
| Fork engine ngoài rồi sửa dần | License cấm dùng để cạnh tranh; fork không làm vấn đề đó biến mất. Vẫn là TypeScript chạy trên một runtime thông dịch. |
| Viết lại bằng TypeScript, bundle runtime nhỏ hơn (Bun, hoặc Node SEA) | Vẫn cần một JS runtime trong bundle, vẫn parse text, vẫn không có kiểu. Giảm được kích thước nhưng không sửa được vấn đề 3 và 4. |
| Giữ engine, chỉ thay lớp giao tiếp (JSONL trên engine cũ) | Sửa được vấn đề 3, không sửa được 1, 2, 4, 5. Có thể làm như bước đệm, nhưng không phải đích. |
| **Engine native, helper binary, subprocess** | **Chọn.** |

## Cách kiểm chứng quyết định này còn đúng

```bash
# 1. Không còn runtime thông dịch trong bundle (kỳ vọng: No such file or directory)
ls Resources/bin

# 2. Quyền chỉ runtime thông dịch cần (kỳ vọng: rỗng)
grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml Vibeduck.entitlements

# 3. Binary là universal và đúng cỡ release
BIN="$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"
lipo -archs "$BIN"     # x86_64 arm64
du -h "$BIN"           # 1,5M

# 4. Engine trả lời contract v1
"$BIN" --contract-version 1 --probe    # một dòng JSONL, exit 0
```

Và bằng test:

- `bash scripts/test.sh` xanh, và `Tests/ConversionPipelineTests.swift` vẫn xanh
  mà không sửa dòng nào — đó là bằng chứng ranh giới subprocess được giữ.
- `swift test --package-path Engine` xanh, gồm `InvocationTests` cho
  `--contract-version` và `ContractTests` cho shape JSONL.

Nếu bất kỳ mục nào ở trên cho kết quả ngược lại kỳ vọng, quyết định này đã bị
vi phạm ở đâu đó và cần rà lại.
