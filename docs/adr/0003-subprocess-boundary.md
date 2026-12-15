# ADR 0003 — Engine là helper binary riêng, gọi qua subprocess

- Trạng thái: đã chốt
- Ngày: 2026-11-19
- Liên quan: [0001](0001-native-engine.md), [0002](0002-swift-over-rust.md), [0004](0004-jsc-for-validation.md)

## Bối cảnh

Đề xuất ban đầu cho engine native là **in-process**: viết engine như một Swift
package, link thẳng vào app target, gọi hàm trực tiếp. Lý do khi đó rất tự
nhiên — app đã là Swift, engine cũng Swift, vậy tại sao phải qua tiến trình
trung gian? Không IPC, không serialize, không framing, gọi hàm là xong.

ADR này ghi lại việc **đề xuất đó đã bị loại**. Đây là một sửa đổi so với quyết
định ban đầu, không phải phần mở rộng của nó.

Ba tính chất của code hiện tại khiến in-process là lựa chọn sai:

**1. App đã có một ranh giới tiến trình hoàn chỉnh và đang dùng nó.**
`Sources/Core/ProcessSupervisor.swift` spawn bằng `posix_spawn`
(`ProcessSupervisor.swift:354`), cho mỗi con một process group riêng
(`ProcessSupervisor.swift:339`), hút cả hai pipe trên một queue tuần tự, và dừng
cả group bằng `killpg` với SIGTERM rồi SIGKILL sau `killGrace = 5` giây
(`ProcessSupervisor.swift:71`, `:475-479`). Nó còn có `eofGrace = 2` giây
(`ProcessSupervisor.swift:76`) cho trường hợp cháu giữ pipe mở. Đây không phải
hạ tầng phải viết mới; nó đã ở đó và đã có test
(`Tests/ProcessSupervisorTests.swift`).

**2. Cancel là yêu cầu thật, và in-process cancel là cooperative.**
`ConversionPipeline.cancel()` (`ConversionPipeline.swift:131-136`) huỷ một lượt
đang chạy. Với subprocess, cancel là `killpg` — engine không có cơ hội phản đối,
và nó chết ngay cả khi đang kẹt trong một vòng lặp. Với in-process, cancel chỉ
là một cờ mà engine phải tự kiểm tra; một tokenizer kẹt trong vòng lặp trên một
file JS bệnh hoạn sẽ không bao giờ thấy cờ đó, và app treo theo.

**3. Test harness hiện có giả định một tiến trình.**
`Tests/ConversionPipelineTests.swift:1-65` chạy `ConversionPipeline` với
`ScriptEngine` — một engine giả chạy **shell script fixture** qua đúng
`ProcessSupervisor` mà `CLIRunner` dùng
(`Tests/ConversionPipelineTests.swift:67-80`). Fixture là
`Tests/Fixtures/fake-cli/conversion-ok.sh`, `conversion-fail.sh`,
`trap-term-sleep.sh`. Cả bộ test này kiểm tra đúng những thứ khó: phase theo
thứ tự, đường dẫn cài đặt, lý do lỗi, cancel không báo exit, slot được trả lại.
Nếu engine thành in-process, `ScriptEngine` không còn chỗ đứng — không có tiến
trình để chạy script — và toàn bộ lớp test này phải viết lại.

## Quyết định

Engine là **một helper binary riêng** trong app bundle, gọi qua **subprocess**.

- Giao thức: JSONL trên stdout, mỗi dòng một JSON object.
- Có cờ `--contract-version` để hai bên thoả thuận phiên bản trước khi chạy.
- App giữ nguyên `CLIRunner` và `Tests/ConversionPipelineTests.swift`.
- `ConversionEngine` (`ConversionPipeline.swift:7-12`) và `TimedConversionEngine`
  (`CLIRunner.swift:502-509`) là ranh giới; engine mới chỉ cần thoả protocol đó.

## Hệ quả

**Được:**

- **Cô lập crash.** Tokenizer hoặc manifest rewriter gặp input lạ có thể crash.
  Subprocess chết, app sống, và app báo một lỗi có kiểu. In-process thì crash
  của engine là crash của app — với một app đang chạy `xcodebuild` và ký code
  bằng chứng chỉ của người dùng, đó là mất mát thật.
- **Cancel thật.** `killpg` không cần engine hợp tác.
- **Test harness giữ nguyên.** `ConversionPipelineTests` xanh mà không sửa dòng
  nào là bằng chứng ranh giới đúng.
- **Engine test được độc lập.** Chạy binary với stdin/stdout, không cần app.
- **Khớp với `CLILease`.** `Sources/Core/CLILease.swift:1-16` đã mô hình hoá
  "một slot engine, một job một lúc", có `flock` trên `engine.lock` để hai bản
  app không chạy song song. Một tiến trình engine khớp mô hình đó; một hàm
  in-process thì không có gì để khoá.

**Mất:**

- **Thêm vài MB.** Binary riêng nghĩa là Swift runtime đi kèm (nếu link tĩnh)
  hoặc ít nhất là một Mach-O nữa. Trong ngân sách 25 MB của
  [0001](0001-native-engine.md) thì chấp nhận được, nhưng đây là chi phí thật
  so với in-process.
- **Thêm một lớp IPC.** Phải định nghĩa framing (mỗi dòng một JSON object, dòng
  cuối không có newline thì sao), encoding (UTF-8, và JSON không cho phép byte
  không hợp lệ), backpressure (engine ghi nhanh hơn app đọc), và version
  negotiation (`--contract-version` lệch thì báo gì).
- **Debug khó hơn.** Không đặt breakpoint xuyên ranh giới. Phải có log hai phía
  và một cách chạy engine bằng tay.
- **Khởi động chậm hơn.** Mỗi lượt convert là một lần `posix_spawn` cộng đọc
  binary từ đĩa. Với một lượt convert đã mất hàng chục giây vì `xcodebuild` thì
  không đáng kể, nhưng không phải 0.

## Phương án đã cân nhắc và loại

| Phương án | Vì sao loại |
|---|---|
| **In-process (Swift package link vào app)** — đề xuất ban đầu | Crash lan sang app; cancel phải cooperative và có thể treo; `ConversionPipelineTests` phải viết lại; không có gì để `CLILease` khoá. Đây chính là quyết định bị đảo trong ADR này. |
| XPC service | Cô lập tốt hơn subprocess, nhưng cần cấu trúc bundle riêng, đăng ký với launchd, và khó test ngoài app. Đổi lấy lợi ích mà subprocess đã có (cô lập crash, cancel) bằng nhiều phức tạp hơn. |
| Chạy engine như một tiến trình thường trực, giao tiếp hai chiều | Giữ được trạng thái giữa các lượt, nhưng thêm vòng đời (khởi động, health check, restart sau crash) và làm `CLILease` phức tạp hơn. Một lượt convert đã là một đơn vị công việc trọn vẹn; không cần tiến trình thường trực. |
| Giữ engine đang bundle, chỉ đổi output sang JSONL | Sửa được lớp giao tiếp nhưng không sửa được kích thước, license, hay việc phải tự bảo trì. Xem [0001](0001-native-engine.md). |

## Cách kiểm chứng quyết định này còn đúng

**1. Ranh giới vẫn là tiến trình, không phải library:**

```bash
# Kỳ vọng: engine là một file thực thi trong Resources, không phải .framework/.dylib
find ".release/<bản mới>/stage/Agent Duck.app" -type f -perm -111 | grep -i engine
# Kỳ vọng: rỗng — app không import module engine
grep -rn "import .*Engine" Sources/
```

**2. Crash được cô lập — test bắt buộc phải tồn tại:**

```bash
# Chạy engine, kill -9 nó giữa lượt, assert app vẫn sống và báo lỗi có kiểu.
bash scripts/test.sh
```

Test cụ thể: một test trong `Tests/` spawn engine thật, gửi `SIGKILL` giữa
chừng, và assert `ConversionPipeline` phát `.exited` với code 137 (128+9) chứ
không phải app chết. Nếu test này không tồn tại, lý do "cô lập crash" chưa được
kiểm chứng.

**3. Cancel vẫn là `killpg`:**

```bash
# Kỳ vọng: ConversionPipelineTests vẫn xanh, đặc biệt
# testCancelStopsTheRunSilentlyAndGivesTheEngineSlotBack
grep -n "testCancelStopsTheRunSilentlyAndGivesTheEngineSlotBack" Tests/ConversionPipelineTests.swift
```

**4. Test harness không bị viết lại:**

```bash
# Kỳ vọng: file này không đổi so với trước khi thay engine
git log --oneline -- Tests/ConversionPipelineTests.swift
git diff <commit-trước-khi-thay-engine> -- Tests/ConversionPipelineTests.swift
```

Nếu `ConversionPipelineTests.swift` phải sửa để engine mới chạy được, ranh giới
đã bị rò và quyết định này đang bị vi phạm.

**5. Contract version được kiểm:**

```bash
# Kỳ vọng: engine từ chối một version nó không biết, với lỗi có kiểu
".release/<bản mới>/stage/Agent Duck.app/Contents/Resources/<engine>" --contract-version 999
```
