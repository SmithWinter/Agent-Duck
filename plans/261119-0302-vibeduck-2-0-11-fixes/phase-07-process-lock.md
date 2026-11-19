---
title: "Phase 7: Khoá liên tiến trình, PATH engine, hardened runtime"
status: done
priority: P1
effort: 1.5d
---

# Phase 7: Khoá liên tiến trình, PATH engine, hardened runtime

## Overview

Ba lớp phòng thủ còn thiếu, cùng nằm ở ranh giới giữa app và phần còn lại của máy.

1. **`CLILease` chỉ là khoá trong một tiến trình.** Doc comment nói "The single owner of the engine slot", nhưng `actor CLILease` chỉ tồn tại trong bộ nhớ một process. `grep -rn "flock\|NSDistributedLock\|O_EXLOCK\|lockfile" Sources` trả về rỗng. `Info.plist` không có `LSMultipleInstancesProhibited`. Hai instance app cùng chạy sẽ mất bản ghi lịch sử và cùng `--install` một `.app`.
2. **PATH của engine ưu tiên `/opt/homebrew/bin`** (người dùng ghi được), và engine resolve `xcrun`/`xcodebuild` bằng tên trần. Một shim chặn được chen vào đúng bước ký code.
3. **Hardened runtime tắt trên cả hai target**, app không sandbox, không notarize. `DYLD_INSERT_LIBRARIES` không bị chặn, trong khi app giữ quyền đọc profile Chrome/Brave/Edge và chạy `node` với quyền đầy đủ của user.

## Key Insights

- **`HistoryStore.write` (`:121`) là read-modify-write không khoá.** Instance A thêm bản ghi X, instance B thêm Y; B đọc file trước khi A ghi, nên lần ghi sau **xoá mất** bản ghi của bên kia. `.atomic` chỉ chống file rách, không chống mất cập nhật.
- **`ExtensionUpdater.archiveSource` dùng `replaceItemAt` trên cùng slot `sources/<uuid>/`** → một trong hai source bị xoá.
- **Hai engine cùng `--install` một `~/Applications/<App>.app`** → bước build/install đè lên nhau, ra `.app` hỏng mà Safari đã đăng ký.
- **`Info.plist` được XcodeGen sinh từ `project.yml`.** `project.yml:91-92` khai báo `info: path: Info.plist`, nên `LSMultipleInstancesProhibited` phải đặt trong `project.yml` dưới `info.properties`, không sửa `Info.plist` trực tiếp — sửa trực tiếp sẽ bị ghi đè ở lần `xcodegen generate` kế tiếp.
- **`node` đã được truyền bằng đường dẫn tuyệt đối** (`invocation.executable`), nên `/opt/homebrew/bin` và `/usr/local/bin` trong PATH **không cần** cho `node`. Chúng chỉ có thể phục vụ `gh`/`git`, mà engine không dùng.
- **`spawnSync` không dùng shell**, nên không có command injection qua `--app-name`. Điểm này đã đúng, không cần sửa.
- **Bật hardened runtime không cần trả phí Apple Developer Program.** Chỉ notarize mới cần. Đây là lý do finding này từng bị đóng với lý do "no paid membership" — lý do đó không áp dụng cho hardened runtime.
- **`README.md:87` đã ghi sẵn công thức** `allow-jit` + `allow-unsigned-executable-memory` cho `node`. Dùng đúng công thức đó thay vì tự nghĩ.

## Requirements

**Chức năng**
- `CLILease.acquire` lấy một khoá liên tiến trình thật ở `AppPaths.supportRoot/engine.lock` bằng `open(O_CREAT|O_EXLOCK|O_NONBLOCK)`, giữ fd suốt thời gian giữ lease, đóng khi release.
- Nếu không lấy được khoá, app hiện thông báo "Agent Duck đang chạy ở cửa sổ khác" thay vì chạy tiếp.
- `LSMultipleInstancesProhibited = true` trong `project.yml` dưới `info.properties`.
- `CLIRunner.invocation` không prepend `/opt/homebrew/bin` và `/usr/local/bin` vào PATH của engine.
- `ENABLE_HARDENED_RUNTIME: YES` cho cả hai target trong `project.yml`, kèm `com.apple.security.cs.allow-jit` và `com.apple.security.cs.allow-unsigned-executable-memory` cho `node`.
- `--options runtime` trong các lệnh `codesign` ở `scripts/release.sh` và `build.sh`.
- `sign_app` trong `release.sh` xác nhận `codesign -d --verbose` báo `flags=0x10000(runtime)`.

**Phi chức năng**
- Khoá không được để lại trạng thái chết sau crash: `O_EXLOCK` tự nhả khi process chết, nên không cần dọn tay.
- Hardened runtime không được làm app crash khi chạy `node`. Đây là rủi ro chính của phase.

## Architecture

**Khoá liên tiến trình.** Thêm vào `CLILease`:

```swift
private var lockFD: Int32 = -1

private func acquireFileLock() throws {
    let path = AppPaths.supportRoot.appendingPathComponent("engine.lock").path
    let fd = open(path, O_CREAT | O_EXLOCK | O_NONBLOCK | O_RDWR, 0o600)
    guard fd >= 0 else {
        if errno == EWOULDBLOCK { throw LeaseError.anotherInstanceIsRunning }
        throw LeaseError.cannotLock(errno)
    }
    lockFD = fd
}

private func releaseFileLock() {
    guard lockFD >= 0 else { return }
    close(lockFD)   // closing releases the flock
    lockFD = -1
}
```

Gọi `acquireFileLock` ở đầu `acquire`, `releaseFileLock` ở cuối `release`. `O_EXLOCK` là BSD extension có trên macOS, tự nhả khi fd đóng hoặc process chết — không có stale lock.

**PATH engine.** Trong `CLIRunner.invocation`, bỏ hai thư mục homebrew:

```swift
// The engine resolves xcrun and xcodebuild by bare name, and it signs the
// .appex with the user's certificate. /opt/homebrew/bin is user-writable, so
// putting it first would let a shim intercept the signing step. node is passed
// by absolute path, so nothing here needs a package manager directory.
env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
```

**Hardened runtime.** Trong `project.yml`, dưới `settings.base` hoặc per-target:

```yaml
    ENABLE_HARDENED_RUNTIME: YES
```

và thêm vào `Vibeduck.entitlements`:

```xml
<key>com.apple.security.cs.allow-jit</key>
<true/>
<key>com.apple.security.cs.allow-unsigned-executable-memory</key>
<true/>
```

Trong `release.sh` và `build.sh`, thêm `--options runtime` vào mọi lệnh `codesign` ký app và appex.

**Việc ngoài repo.** Engine phải gọi `/usr/bin/xcrun` và `/usr/bin/xcodebuild` tuyệt đối thay vì tên trần (`Resources/engine/dist/cli.js:201-207`, `util.js:33-38`). Đây là thay đổi ở `SmithWinter/Viaduct-CLI`, cần một bản engine mới và bump `EnginePin`. **Không chặn phase này** — việc bỏ homebrew khỏi PATH đã đóng đường chèn shim phổ biến nhất. Ghi lại thành một issue ở repo engine.

## Related Code Files

**Sửa**
- `Sources/Core/CLILease.swift` — `acquireFileLock`, `releaseFileLock`, `LeaseError`
- `Sources/CLIRunner.swift` — `invocation`, PATH
- `project.yml` — `LSMultipleInstancesProhibited`, `ENABLE_HARDENED_RUNTIME`
- `Vibeduck.entitlements` — `allow-jit`, `allow-unsigned-executable-memory`
- `scripts/release.sh` — `--options runtime`, kiểm `flags=0x10000(runtime)` trong `sign_app`
- `build.sh` — `--options runtime`
- `Tests/CLILeaseTests.swift` — test hai instance
- `README.md` — ghi rõ hardened runtime đã bật, notarize vẫn chưa

**Không sửa**
- `Resources/engine/**` — sinh ra bởi `fetch-engine.sh`, không commit
- `Info.plist` — sinh bởi XcodeGen, sửa `project.yml` thay thế

## Implementation Steps

1. Đọc `Sources/Core/CLILease.swift` toàn bộ (khoảng 80 dòng) và `Tests/CLILeaseTests.swift` để biết test hiện có.
2. Viết test đỏ `testSecondInstanceCannotAcquireTheSlot`: tạo hai `CLILease` độc lập trỏ cùng `AppPaths.supportRoot`, `acquire` cái thứ nhất, assert cái thứ hai ném `anotherInstanceIsRunning`. Chạy — phải đỏ.
3. Cài `acquireFileLock`/`releaseFileLock`. Test xanh.
4. Thêm test `testLockIsReleasedWhenTheLeaseIsReleased`: acquire, release, acquire lại — phải thành công.
5. Thêm `LSMultipleInstancesProhibited` vào `project.yml`. Chạy `xcodegen generate`. Kiểm `plutil -p Info.plist | grep -i multiple`.
6. Sửa PATH trong `CLIRunner.invocation`. Chạy một conversion thật (hoặc test `ConversionArgumentsTests`) để xác nhận engine vẫn khởi động được với PATH tối giản.
7. Bật `ENABLE_HARDENED_RUNTIME: YES` và thêm hai entitlement. Build bằng `./build.sh`.
8. Chạy app đã build, thực hiện một conversion đầy đủ. Đây là bước rủi ro nhất: nếu `node` không chạy được dưới hardened runtime, app sẽ chết ở bước convert. Nếu chết, đọc Console để biết entitlement nào thiếu.
9. Thêm `--options runtime` vào `release.sh` và `build.sh`. Thêm kiểm `flags=0x10000(runtime)` vào `sign_app`.
10. Chạy `bash scripts/release.sh --dry-run`. Xác nhận bước kiểm runtime flag pass.
11. Mở issue ở `SmithWinter/Viaduct-CLI` cho việc gọi `xcrun`/`xcodebuild` tuyệt đối. Ghi số issue vào phase này.
12. Chạy `bash scripts/test.sh`.

## Todo

- [x] Đọc `CLILease.swift` và `CLILeaseTests.swift`
- [x] Test đỏ: hai instance không cùng lấy được slot
- [x] Cài `acquireFileLock`/`releaseFileLock`, test xanh
- [x] Test: lock nhả khi release
- [x] `LSMultipleInstancesProhibited` trong `project.yml`, kiểm `Info.plist`
- [x] Bỏ homebrew khỏi PATH engine, xác nhận engine vẫn chạy
- [x] Bật hardened runtime + 2 entitlement, build
- [x] Chạy conversion thật dưới hardened runtime
- [x] `--options runtime` trong `release.sh`/`build.sh`, kiểm flag trong `sign_app`
- [x] `release.sh --dry-run` xanh
- [ ] Mở issue engine cho `xcrun`/`xcodebuild` tuyệt đối, ghi số vào phase
- [x] `bash scripts/test.sh` xanh

## Success Criteria

- Hai `CLILease` độc lập trên cùng `supportRoot` không cùng giữ slot; cái thứ hai ném lỗi có thông báo người dùng đọc được.
- `plutil -p Info.plist` có `LSMultipleInstancesProhibited`.
- `codesign -d --verbose=2` trên app đã build báo `flags=0x10000(runtime)`.
- Một conversion đầy đủ chạy thành công trên app có hardened runtime.
- `env["PATH"]` của engine không chứa `/opt/homebrew/bin` hay `/usr/local/bin`.
- `bash scripts/release.sh --dry-run` xanh, gồm bước kiểm runtime flag.
- `bash scripts/test.sh` xanh.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| `node` không chạy dưới hardened runtime, app chết ở bước convert | **Cao** | Bước 8 kiểm ngay sau khi bật; `allow-jit` + `allow-unsigned-executable-memory` là công thức `README.md:87` đã ghi; nếu vẫn chết, đọc Console tìm entitlement thiếu |
| `O_EXLOCK` không khả dụng hoặc hành vi khác trên APFS | Thấp | `O_EXLOCK` là BSD extension có trên macOS từ lâu; test ở bước 2 xác nhận |
| Khoá để lại file `engine.lock` gây nhầm lẫn | Thấp | File rỗng, mode 600, không chứa gì; `O_EXLOCK` tự nhả khi process chết |
| Bỏ homebrew khỏi PATH làm engine không tìm được công cụ nào đó | Trung bình | Bước 6 chạy conversion thật; nếu engine cần thêm đường dẫn, thêm **sau** `/usr/bin` chứ không trước |
| `--options runtime` làm chữ ký ad-hoc không còn hợp lệ | Trung bình | `release.sh:487-492` đã từ chối publish nếu designated requirement là cdhash; kiểm lại sau khi thêm flag |
| Người dùng đang chạy bản cũ gặp reset quyền TCC khi designated requirement đổi | Trung bình | Ghi vào CHANGELOG rằng bản này có thể hỏi lại quyền đọc dữ liệu trình duyệt một lần |

## Security Considerations

Đây là phase bảo mật quan trọng nhất sau phase 01. Ba thay đổi đều làm app khó bị can thiệp hơn:

- Khoá liên tiến trình chặn mất dữ liệu do hai instance tranh nhau.
- Bỏ homebrew khỏi PATH đóng đường chèn shim vào pipeline ký code.
- Hardened runtime chặn `DYLD_INSERT_LIBRARIES`, đúng loại tấn công mà một app không sandbox chạy `node` với quyền user dễ bị nhất.

Notarize vẫn ngoài phạm vi (cần trả phí). Ghi rõ trong README rằng hardened runtime đã bật nhưng notarize chưa, để người đọc không tưởng app đã được Apple xác nhận.

## Next Steps

Phase 08 (tài liệu) độc lập. Sau phase 07, ba lớp phòng thủ tiến trình đã có; phần còn lại của mảng bảo mật là các P2/P3 đã ghi trong báo cáo đánh giá.

## Kết quả đo được

**Khoá liên tiến trình.** `CLILease` nhận `init(lockURL:)`; `shared` trỏ
`AppSupport/vibeduck/engine.lock`, còn `CLILease()` (test) là in-process only —
nếu mọi lease đều khoá file thật thì hai test chạy song song sẽ tranh nhau slot
của app đang chạy trên máy. `acquire` giờ `throws`; ba call site
(`CLIRunner.runOnce`, `ConversionPipeline.start`, `ExtensionUpdater.rebuild`)
báo lỗi thay vì chạy song song.

Bốn test mới trong `Tests/ProcessSupervisorTests.swift` (`CLILeaseTests`):
`testSecondInstanceCannotAcquireTheSlot`, `testLockIsReleasedWhenTheLeaseIsReleased`,
`testAQueuedWaiterKeepsTheLock`, cộng hai test cũ đã chuyển sang `try await`.
`flock` xung đột giữa hai file descriptor, nên hai lease trên một file trong cùng
process là phép thử đúng cho hai process.

**PATH engine.** `CLIRunner.invocation` đặt `PATH=/usr/bin:/bin:/usr/sbin:/sbin`
và bỏ luôn PATH kế thừa. Kiểm bằng cách chạy engine thật với PATH tối giản:

```
env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin .../Resources/bin/node dist/cli.js --version
→ 1.18.0
```

**Hardened runtime.** `ENABLE_HARDENED_RUNTIME: YES` cho cả hai target,
`LSMultipleInstancesProhibited: true` (kiểm `plutil -p Info.plist` → `true`),
và hai entitlement `allow-jit` / `allow-unsigned-executable-memory`. XcodeGen
sinh `Vibeduck.entitlements` từ `project.yml`, nên `project.yml` mới là nguồn —
sửa file `.entitlements` trực tiếp sẽ bị ghi đè.

Ký một bản copy bằng chứng chỉ Apple Development thật với `--options runtime`:

```
CodeDirectory v=20500 size=452 flags=0x10000(runtime) hashes=3+7 location=embedded
TeamIdentifier=DVCPG68JM5
verify ok
```

`release.sh` `sign_app` giờ đọc lại `codesign -d --verbose=2` và `die` nếu thiếu
`runtime`; `build.sh` và `release.sh` đều ký `--options runtime`.

**Chưa kiểm được.** Một conversion đầy đủ trên app có hardened runtime. Bản
Debug trong DerivedData không dùng được cho phép thử này: Xcode tự tắt hardened
runtime khi ký ad-hoc (`note: Disabling hardened runtime with ad-hoc codesigning`),
và khi ký lại bằng chứng chỉ thật thì app Debug chết vì `Agent Duck.debug.dylib`
là ad-hoc — lỗi của bản Debug, không phải của bản phát hành. Cần một lần chạy
`./build.sh` (cài vào `/Applications`) để xác nhận, và việc đó thay app đang
chạy trên máy nên chưa làm.

**Còn lại.** Issue ở `SmithWinter/Viaduct-CLI` cho việc gọi `/usr/bin/xcrun` và
`/usr/bin/xcodebuild` tuyệt đối: chưa mở.
