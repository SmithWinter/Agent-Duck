# Developer review — wave 13 sweep — khu vực `core-infra`

- Ngày: 2026-12-14 (Asia/Saigon), branch `main` @ `c429c48f`, cây làm việc sạch.
- Vai: Developer (REVIEW-ONLY). Không sửa code, không commit, không chạy lệnh git ghi.
- Phạm vi: `Sources/Core/` (16 file), `Sources/Conversion/` (8 file), 12 file gốc non-UI
  (`CLIRunner`, `ConversionHistory`, `ConvertOptions`, `ConvertPhase`, `ExtensionInfo`,
  `ExtensionUpdater`, `InstallProgressBridge`, `SigningAccount`, `UpdatePolicy`, `Updater`,
  `UpdaterUserDriver`), `scripts/`, `project.yml`.
- Kết luận nhanh: **không có P1/P2**. Có 2 finding P3, cùng một nguyên nhân gốc (đường
  tải `.crx` từ Chrome Web Store chạy trên `URLSession.shared` mặc định). Phần còn lại
  của khu vực sạch; các nghi vấn đã kiểm chứng và loại bỏ được ghi ở mục DEFERRED.

## FINDINGS

| id | mức | file:line | bằng chứng luồng gọi | hành vi sai | cách sửa đề xuất | test pin nên thêm |
|---|---|---|---|---|---|---|
| F1 | P3 | `Sources/ExtensionUpdater.swift:24`, `:34` | `updateIfNeeded()` (`:339`) hoặc `checkNow()` (`:386`) → `beginFlow()` đặt `isRunning = true` (`:327-332`) → `update()` chờ `ChromeStore.downloadCRX` (`:394`) → `URLSession.shared.download(from:)` (`:34`), không cấu hình session | Tải treo giữ `isRunning == true` tới ~7 ngày (resource timeout mặc định 604 800 s, đã đo). Vì `ConverterViewModel.isBusy` đọc cờ này (`Sources/ConverterViewModel.swift:289-293`), quit guard hỏi "đang có việc chạy" (`Sources/App.swift:103`) và Sparkle hoãn relaunch (`Sources/Updater.swift:235-249`, trần 30 phút ở `:266`); sweep tuần sau bị chặn bởi guard `!isRunning` (`:340`). Không có đường huỷ: `cancelRunningUpdate()` (`:537-541`) chỉ `lease.cancel(rebuildToken)` mà `rebuildToken` là nil suốt giai đoạn tải (chỉ set trong `rebuild`), còn `stopping = true` chỉ có tác dụng sau khi tải trả về (`:423`). | Chạy tải bằng session có biên: dùng lại `ExtensionDownload.configuration(.ephemeral)` (`Sources/Core/ExtensionDownload.swift:63-79`, 60 s/300 s) hoặc tham số `URLSession` injectable; thêm huỷ được (`withTaskCancellationHandler` + `Task.checkCancellation()`) và cho `cancelRunningUpdate` dừng được cả giai đoạn tải, không chỉ lúc engine chạy. | Test với `URLProtocol` stub: (a) khẳng định session dùng cho CWS có `timeoutIntervalForResource <= 300`; (b) một response nhỏ giọt/không kết thúc bị cancel thì `isRunning` trở lại `false` trong thời gian hữu hạn. |
| F2 | P3 | `Sources/ExtensionUpdater.swift:394-398` | Trong `update(_:)`: `guard let crx = try? await ChromeStore.downloadCRX(id: sid) else { history.stampUpdateCheck(id: rec.id); log.append(T("settings.extensions.log.unreachable")); return .unreachable }` | `try?` gộp **mọi** lỗi thành "không tới được store". Lỗi cục bộ có thật: `createDirectory`/`removeItem`/`moveItem` ở `:43-46`, `FileHandle` ở `:36-37` — đĩa đầy, quyền, hoặc `~/Library/Caches` bị macOS dọn giữa hai bước. Khi đó app ghi log "không tới được Chrome Web Store" (sai nguyên nhân) **và** `stampUpdateCheck` đẩy lần kiểm tra kế tiếp ra 7 ngày (`Sources/UpdatePolicy.swift:23-27`), nên bản cập nhật bị bỏ lặng một tuần mà người dùng không biết. | Tách nguyên nhân: bắt `ChromeStore.DownloadError` (HTTP/magic-byte) → stamp + `.unreachable` như hiện tại; lỗi cục bộ (`CocoaError`, `URLError` khi tạo/ghi cache) → không stamp, log riêng, trả `.failed`. Đường tải nên là seam injectable như `Sources/App.swift:399` đã làm cho luồng cài từ store. | Test bơm downloader ném `CocoaError(.fileWriteNoPermission)` → khẳng định **không** gọi `stampUpdateCheck`, kết quả `.failed`, và thông điệp log không phải nhánh "unreachable". |

## DEFERRED / NON-ISSUES

Những mục dưới đây đã kiểm chứng và **không** phải finding; ghi lại để QC khỏi rà lại.

1. **`SigningAccount.signature(of:)` và cast `kSecCodeInfoFlags as? UInt32`** (`Sources/SigningAccount.swift:421-436`) — nghi ngờ: nếu cast thất bại thì mọi bản ad-hoc bị báo `adHoc: false` và toàn bộ chuỗi cảnh báo ad-hoc sai. **Đã chạy bản sao nguyên văn hàm** trên `Resources/engine/vibeduck-engine` (binary ad-hoc thật, `Signature=adhoc`, `flags=0x10002`): kết quả `adHoc=true team=nil`. Cast chạy đúng → NON-ISSUE. Kèm theo: đây là coverage gap (xem OBJECTIONS).
2. **`SafeUnzip` và zip-slip qua symlink** — dựng zip có entry symlink `link -> /tmp/...` rồi entry `link/pwn.txt`, giải nén bằng đúng `/usr/bin/unzip -o -qq` như `SafeUnzip.unzip` (`Sources/Core/SafeUnzip.swift:149-160`): unzip từ chối (`checkdir error` + `unable to process link/pwn.txt.` + `symlink error: Permission denied`), exit 2; các dòng đó **không** nằm trong danh sách tha (`toleratedExit2`, `:202-210`) nên `extract` ném `extractionFailed`, thư mục đích bị xoá, không có byte nào ghi ra ngoài. Fail-closed đúng thiết kế → NON-ISSUE.
3. **`CLILease` deadlock/leak** (`Sources/Core/CLILease.swift`) — `acquire`/`release`/`handOff` đều chạy đồng bộ trong actor, `holder = nil` và `grant` không có điểm `await` xen giữa nên không có cửa sổ "slot trống nhưng còn waiter"; `release` giữ file lock khi còn waiter (`:99-100`); lock file dùng `O_EXLOCK` nên process chết là kernel nhả (`:131-144`); cả ba chỗ gọi (`ConversionPipeline.swift:136`, `CLIRunner.swift:528`, `ExtensionUpdater.swift:477`) đều release trong mọi nhánh, và `ConversionPipeline.start` chờ `releasing?.value` trước khi acquire nên không có release bằng token cũ. `terminateAll` chỉ gọi ở `Sources/App.swift:142` (main, `wait: 2`) — không có vòng khoá main ↔ supervisor queue. Ghi nhận: `acquire` không có timeout (waiter chờ bằng `withCheckedContinuation`), nhưng chưa tìm được đường nào để holder không release, nên chỉ là rủi ro thiết kế đã biết.
4. **`ProcessSupervisor` drain** — cả stdout và stderr đều được đọc bằng `PipeReader` (`Sources/Core/ProcessSupervisor.swift:386-493`), có cắt head/tail; không có pipe nào bị bỏ không đọc → không có bế tắc do pipe đầy.
5. **`whichViaShell` nội suy `tool` vào chuỗi shell** (`Sources/CLIRunner.swift:433-442`) — chỉ có một chỗ gọi với literal `"node"` (`:109`); không phải đường injection.
6. **`.crx` trong `AppPaths.cachesRoot` không được dọn** (`Sources/ExtensionUpdater.swift:43-46`) — nằm dưới `~/Library/Caches/<folder>` mà `Sources/Core/AppPaths.swift:41-45` khai báo rõ là "may be purged by macOS and is rebuilt on demand"; theo hợp đồng đó thì đây không phải rò rỉ.
7. **`ConversionStatsStore.read()` trả `[]` khi file khác schema, rồi `append` ghi đè** (`Sources/Core/ConversionStats.swift:133-151`) — telemetry best-effort, cửa sổ 500 entry, đã ghi rõ trong doc comment; không phải dữ liệu người dùng.
8. **`HistoryStore.open` dời `history.json` không đọc được sang tên khác và settle file rỗng** (`Sources/Core/HistoryStore.swift:209-240`) — bytes luôn được giữ (dời hoặc copy vào `backup/`), trường hợp không dời được thì launch chuyển read-only thay vì ghi đè; đúng như văn bản mô tả. Phần removal/undo của `ConversionHistory` không mở lại theo quyết định đã chốt của wave 12.
9. **`InstallProgressBridge` phát token qua DistributedNotificationCenter** (`Sources/InstallProgressBridge.swift:34-44`) — đã có ghi chú bảo mật nêu rõ bus không xác thực và token không phòng được tiến trình local (chúng vốn chạy cùng quyền user); payload poll chỉ chứa chuỗi/số/bool (`Sources/App.swift:339-352`), `try?` ở `:95` không thể thất bại với dữ liệu đó.
10. **`AppSettingsSnapshot` ghi `updates.betaChannel` thẳng vào defaults trong khi `Updater.betaChannel` là bản `@Published` đọc một lần lúc init** — đã có chỗ đồng bộ sau import: `Sources/Features/Advanced/SettingsSnapshotSection.swift:145-147` gán lại `Updater.shared.betaChannel`; không phải bug.
11. **`UpdatePolicy.versionChanged` so sánh chuỗi tuyệt đối, `dueForUpdateCheck` so mốc thời gian** (`Sources/UpdatePolicy.swift:17-27`) — có chủ ý và có test riêng; chỉ ghi nhận là nếu đồng hồ hệ thống bị lùi thì `lastCheck` ở tương lai làm gate đóng cho tới khi đồng hồ vượt qua, hậu quả không đáng kể.
12. **`ConverterViewModel.isRunning` vs `ExtensionUpdater.isRunning`** — không nhầm lẫn: `isBusy` (`Sources/ConverterViewModel.swift:289-293`) đọc đúng cờ của updater; đó chính là cơ chế làm F1 có tác động.

## OBJECTIONS

1. **Coverage gap nên vá, không phải bug:** không có test nào pin việc nhận diện ad-hoc. `Tests/SigningAccountTests.swift` không nhắc `inspectBuild`, `installedSignature` hay `signature(of:)`. Hành vi hiện đúng (đã kiểm chứng thủ công), nhưng một refactor đổi cách đọc `kSecCodeInfoFlags` sẽ làm cảnh báo ad-hoc tắt lặng lẽ mà không test nào đỏ. Đề nghị PM xếp một test pin dùng chính fixture `Resources/engine/vibeduck-engine` (đã ad-hoc sẵn).
2. **F1/F2 cùng một gốc:** nếu PM muốn gộp thành một việc, sửa F1 (session có biên + huỷ được) là điều kiện tự nhiên để sửa F2 (tách loại lỗi), vì cả hai đụng đúng một hàm `downloadCRX` và một chỗ gọi.
3. **Nhắc lại C11:** F1/F2 đụng đường tải và cài từ store. Khi vá xong, cần chứng minh end-to-end bằng `scripts/batch-test.sh` (mẫu ngẫu nhiên từ store), không chỉ unit test — bản thân tôi không chạy batch-test trong lượt rà này.
4. **Không chạy `scripts/test.sh` full gate và không chạy `xcodebuild`:** ba delegate khác đang rà cùng cây, và cả hai finding đều chứng minh được bằng đọc mã + snippet đo `URLSession` + thí nghiệm `unzip` (xem TESTS), nên tôi không dựng DerivedData riêng. Nếu PM muốn có bằng chứng xanh của `CLILeaseTests` trên cây hiện tại thì cần một lượt chạy riêng.

## TESTS

Không chạy `xcodebuild`/`scripts/test.sh` (lý do ở OBJECTIONS mục 4). Những gì đã chạy để kiểm chứng:

1. Đo cấu hình mặc định của `URLSession.shared` bằng snippet Swift (`/tmp/urlsess.swift`):
   `timeoutIntervalForRequest=60.0`, `timeoutIntervalForResource=604800.0`. Đây là bằng chứng số cho "treo tới ~7 ngày" ở F1.
2. Chạy bản sao nguyên văn `SigningAccount.signature(of:)` trên `Resources/engine/vibeduck-engine`
   (`/tmp/sigcheck.swift`) → `adHoc=true team=nil`, không rơi vào nhánh "flags cast FAILED".
3. Dựng zip độc hại bằng `python3 zipfile` (entry symlink + entry ghi xuyên symlink) và giải nén bằng `/usr/bin/unzip -o -qq`:
   exit 2, stderr gồm `checkdir error`, `unable to process link/pwn.txt.`, `symlink error: Permission denied`;
   thư mục đích rỗng, thư mục ngoài không bị ghi. Đối chiếu `SafeUnzip.toleratedExit2` → kết luận fail-closed.
4. Kiểm tra `set -euo pipefail` + trap: cả 8 script đều có `set -euo pipefail`; các script dùng `mktemp`
   (`release.sh`, `re-sign.sh`, `test-appcast-insert.sh`, `test-release-dry-run.sh`, `test-resign-refusal.sh`) đều có trap EXIT.
   `batch-test.sh` dọn bằng `[ -n "${tmp:-}" ] && rm -rf "$tmp"` không trap; đã thử nghiệm cú pháp đó dưới `set -euo pipefail` → không abort, nên không phải bug.
5. Grep xác nhận: không có `.main.sync` trong `Sources/`; `terminateAll` chỉ gọi từ `Sources/App.swift:142`;
   chỉ một `/bin/zsh` trong `Sources/` (`CLIRunner.swift:435`) và chỉ gọi với literal `"node"`;
   `project.yml` khớp quy ước AGENTS.md (`com.smithwinter.vibeduck`, `.dev`, `.Extension`, `.widget`, `.tests`, `ENABLE_HARDENED_RUNTIME: YES`, deployment target 15.0), `scripts/test.sh:52` truyền đúng `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` như argument.

Status: DONE_WITH_CONCERNS
Summary: Khu vực `core-infra` không có P1/P2; hai finding P3 cùng gốc ở đường tải `.crx` từ Chrome Web Store (session không biên/không huỷ được làm `isRunning` treo tới ~7 ngày, và `try?` gộp lỗi cục bộ thành "store unreachable" rồi đẩy lần kiểm tra ra một tuần).
Concerns/Blockers: Không chạy được full test gate trong lượt này (ba delegate song song trên cùng cây), nên các kết luận dựa trên đọc mã + ba thí nghiệm ở mục TESTS; sau khi vá F1/F2 cần chứng minh end-to-end bằng batch-test theo C11. Ngoài ra thiếu test pin cho nhận diện ad-hoc ở `SigningAccount`.
