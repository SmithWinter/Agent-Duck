---
title: "Phase 1: Chặn zip-bomb ở SafeUnzip"
status: todo
priority: P0
effort: 1d
---

# Phase 1: Chặn zip-bomb ở SafeUnzip

## Overview

`SafeUnzip` kiểm kích thước giải nén bằng trường *uncompressed size* trong central directory của zip — một giá trị do người tạo archive đặt. `unzip` sau đó ghi toàn bộ nội dung ra đĩa, và `checkExtractedSize` chỉ chạy **sau khi** đã ghi xong. Một archive 200 KB khai báo 1.024 byte giải nén thành 213 MB và `unzip` trả về status 0.

Đây là P0 duy nhất của đợt đánh giá, và nó nằm đúng trên ranh giới input không tin cậy: `.crx` tải từ Chrome Web Store (tác giả extension kiểm soát nội dung) và `.zip`/`.xpi` người dùng kéo thả.

## Key Insights

- Thứ tự hiện tại trong `extract` là `checkListing` → `prepareDestination` → `unzip` → `removeEscapingSymlinks` → `checkExtractedSize`. Chốt chặn kích thước nằm ở bước 1 (dựa trên metadata) và bước 5 (sau khi đã ghi). Không có giới hạn nào **trong lúc** ghi.
- `ProcessSupervisor` đã hỗ trợ `RunHandle.cancel()` và escalation SIGTERM→SIGKILL. Đây là đường rẻ nhất để thêm watchdog mà không phải viết lại bước giải nén.
- `SafeUnzip.run` hiện là một hàm đồng bộ tự gọi `Process` — nó **không** đi qua `ProcessSupervisor`. Đây là lý do không có watchdog.
- Test hiện có `Tests/SafeUnzipTests.swift:170 testArchiveOverTheSizeLimitIsRejected` dùng zip khai báo **thật** (100 byte, limit 10), nên nó không chạm tới đường bypass. Test mới phải dựng central directory nói dối.

## Requirements

**Chức năng**
- `SafeUnzip.extract` phải từ chối archive có tổng kích thước giải nén thực tế vượt `limits.maxUncompressedBytes`, **trước khi** tổng đó vượt giới hạn trên đĩa.
- Ngưỡng vượt phải nhỏ: đỉnh sử dụng đĩa không được vượt `maxUncompressedBytes` cộng một biên nhỏ có tên (ví dụ 16 MB), không phải "vượt bao nhiêu cũng được rồi mới dừng".
- Hành vi hiện có phải giữ nguyên: từ chối entry có đường dẫn tuyệt đối hoặc `..`, từ chối quá `maxEntries`, xoá symlink trỏ ra ngoài, xoá thư mục đích khi lỗi.

**Phi chức năng**
- Không thêm dependency ngoài. `libarchive` có sẵn trên macOS nhưng dùng nó nghĩa là viết lại toàn bộ bước giải nén; ưu tiên phương án watchdog trừ khi nó không đủ.
- Không làm chậm đường thành công: một archive hợp lệ 50 MB phải giải nén trong cùng khoảng thời gian như hiện tại (sai số 10%).

## Architecture

Hai phương án, chọn một khi bắt đầu phase:

**Phương án A — watchdog quanh `unzip` (khuyến nghị).**
Chuyển `SafeUnzip.run` sang dùng `ProcessSupervisor.run` (async). Trong lúc `unzip` chạy, một task phụ đo kích thước thư mục đích mỗi 250 ms bằng `FileManager.enumerator` với `.fileSizeKey`, cộng dồn, và gọi `run.cancel()` ngay khi vượt `maxUncompressedBytes + slack`. `checkExtractedSize` giữ nguyên làm lớp xác nhận sau cùng.

Ưu: không đổi định dạng đầu vào, không thêm dependency, dùng lại cơ chế cancel đã có test.
Nhược: `extract` trở thành `async`, kéo theo call site (`ExtensionInfo.extractArchive`, `Stager`, `BrowserExtensionScanner`). Đo trước khi chọn: `grep -rn "SafeUnzip.extract" Sources Tests`.

**Phương án B — đọc từng entry với ngân sách byte.**
Bỏ `unzip` CLI, dùng `Archive`/`libarchive` để đọc tuần tự, cộng dồn số byte **thực tế đọc được** và dừng ngay khi vượt hạn. Chính xác tuyệt đối, không phụ thuộc timing.

Ưu: đúng về nguyên tắc, không có race với watchdog.
Nhược: viết lại toàn bộ bước giải nén và toàn bộ xử lý symlink; rủi ro regression cao hơn.

Chọn A nếu `SafeUnzip.extract` có ít hơn 6 call site; chọn B nếu nhiều hơn, vì khi đó việc chuyển sang `async` lan rộng hơn việc viết lại một hàm.

## Related Code Files

**Sửa**
- `Sources/Core/SafeUnzip.swift` — `extract`, `checkListing`, `checkExtractedSize`, `run`
- `Tests/SafeUnzipTests.swift` — thêm test central directory nói dối

**Đọc để xác nhận, không sửa**
- `Sources/Core/ProcessSupervisor.swift` — `run`, `RunHandle.cancel`
- `Sources/ExtensionInfo.swift` — call site `extractArchive`
- `Sources/Features/KeepSettings/Stager.swift` — call site
- `Sources/Features/ChromeImport/BrowserExtensionScanner.swift` — call site

## Implementation Steps

1. Đếm call site: `grep -rn "SafeUnzip.extract" Sources Tests`. Ghi con số vào phase này trước khi chọn phương án.
2. Viết test đỏ trước. Trong `Tests/SafeUnzipTests.swift`, thêm `testArchiveThatLiesAboutItsSizeIsRejectedBeforeWriting`. Dựng archive bằng cách tạo một file 200 MB toàn số 0, nén, rồi **sửa trường uncompressed size trong central directory** về 1024. Cách dựng đã được reviewer dùng và xác nhận hiệu quả:
   - tạo file, `zip -q` nó,
   - đọc bytes, tìm signature central directory `PK\x01\x02`, ghi đè 4 byte uncompressed-size tại offset +24,
   - ghi lại file.
   Test khẳng định `extract` ném `Failure.tooLarge` **và** thư mục đích không tồn tại hoặc rỗng sau khi ném.
3. Chạy test, xác nhận nó **đỏ** ở HEAD. Nếu nó xanh, test chưa dựng đúng — sửa test trước khi sửa code.
4. Cài phương án đã chọn ở mục Architecture.
5. Nếu chọn A: thêm hằng số có tên `sizeCheckInterval: Duration = .milliseconds(250)` và `sizeSlack: Int64 = 16 * 1024 * 1024` ở đầu file, kèm comment giải thích vì sao cần slack (watchdog chạy theo nhịp, không theo từng byte).
6. Cập nhật comment đầu `SafeUnzip.swift` để nói rõ hai lớp phòng vệ: watchdog trong lúc ghi, và `checkExtractedSize` xác nhận sau cùng.
7. Chạy toàn bộ `Tests/SafeUnzipTests.swift`. Tất cả phải xanh, gồm cả test cũ `testArchiveOverTheSizeLimitIsRejected`.
8. Chạy `bash scripts/test.sh` nếu phase 02 đã xong; nếu chưa, chạy `xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -only-testing:VibeduckTests/SafeUnzipTests`.

## Todo

- [ ] Đếm call site `SafeUnzip.extract` và ghi vào phase
- [ ] Chọn phương án A hoặc B, ghi lý do vào phase
- [ ] Viết `testArchiveThatLiesAboutItsSizeIsRejectedBeforeWriting`, xác nhận đỏ ở HEAD
- [ ] Cài watchdog (A) hoặc giải nén có ngân sách byte (B)
- [ ] Thêm `sizeCheckInterval` và `sizeSlack` có tên, kèm comment
- [ ] Cập nhật comment đầu file mô tả hai lớp phòng vệ
- [ ] `SafeUnzipTests` xanh toàn bộ
- [ ] Ghi lại đỉnh sử dụng đĩa đo được trong test vào phase này

## Success Criteria

- Test mới đỏ trước khi sửa, xanh sau khi sửa.
- Với archive nói dối 200 KB → 200 MB, đỉnh sử dụng đĩa đo được trong lúc `extract` chạy không vượt `maxUncompressedBytes + sizeSlack`.
- `extract` ném `Failure.tooLarge` và không để lại thư mục đích có nội dung.
- Toàn bộ `Tests/SafeUnzipTests.swift` xanh, gồm 3 test symlink và test kích thước cũ.
- Không file nào ngoài `Sources/Core/SafeUnzip.swift` và `Tests/SafeUnzipTests.swift` bị sửa (trừ khi chọn phương án A và phải đổi chữ ký `extract` — khi đó ghi rõ danh sách call site đã sửa vào phase này).

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| Watchdog 250 ms để lọt quá nhiều byte trước khi cancel | Trung bình | `sizeSlack` 16 MB chặn trần; đo đỉnh thật trong test và ghi lại |
| Phương án A làm `extract` thành `async`, lan sang nhiều call site | Trung bình | Đếm call site ở bước 1; nếu > 6 thì chọn B |
| Test dựng archive nói dối không tái lập được trên CI | Thấp | Dựng bằng Python/`dd` thuần, không phụ thuộc công cụ ngoài; ghi lệnh dựng vào comment test |
| `unzip` phiên bản khác xử lý central directory khác | Thấp | Test khẳng định hành vi của **app**, không khẳng định hành vi của `unzip` |

## Security Considerations

Đây là phase bảo mật. Sau khi xong, `SafeUnzip` phải chịu được archive do kẻ tấn công kiểm soát hoàn toàn về metadata. Kiểm tra thêm một lần rằng đường symlink vẫn fail-closed: reviewer đã xác nhận archive có symlink trỏ ra ngoài bị từ chối toàn bộ (vì `unzip` in `checkdir error:` không nằm trong danh sách dung sai), nhưng nhánh `case 2 where ...` trên thực tế là dead code — sửa comment cho khớp thực tế trong phase này.

## Next Steps

Phase 02 (cổng phát hành) độc lập, làm song song được. Sau phase 01, lỗ P0 duy nhất của đợt đánh giá đã đóng.
