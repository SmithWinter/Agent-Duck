# Tester Verify Report — Progress Track Copy (5 Keys)

- **Ngày:** 2026-12-12 (20:19–20:26 ICT)
- **Vai trò:** Tester (verify độc lập, không sửa code, không push)
- **Đối tượng verify:** commit `8a87897` (`fix(copy): tell the truth about the template route phases`) + commit `6274419` (`docs(copy): stop quoting a phase title that no longer exists`)
- **Chuẩn đối chiếu:** `plans/reports/designer-261212-2013-progress-copy-brief.md` (bảng giá trị là gốc)
- **Kết luận chung:** **PASS cả 5 mục.** Đủ bằng chứng: diff khớp brief 20/20 giá trị, `gen-copy.py --check` xanh ở 562 key, `LocalizationParityTests` 4/4 pass trên môi trường chạy thật, 4 bảng `.strings` khớp JSON từng cặp, không còn "Xcode" trong 5 key, không còn chuỗi cũ trong `Sources/`.

---

## Mục 1 — Đối chiếu diff `8a87897` với brief — **PASS**

### 1a. File scope

`git show 8a87897 --stat`:

```
 Resources/Localization/copy/copy-main.json        | 36 +++++++++++------------
 Resources/Localization/en.lproj/Copy.strings      | 10 +++----
 Resources/Localization/en.lproj/CopyAgent.strings |  8 ++---
 Resources/Localization/vi.lproj/Copy.strings      | 10 +++----
 Resources/Localization/vi.lproj/CopyAgent.strings |  8 ++---
 5 files changed, 36 insertions(+), 36 deletions(-)
```

Chỉ đúng `copy-main.json` + 4 bảng `.strings` (`Copy`/`CopyAgent` × en/vi). KHÔNG file nào ngoài phạm vi.

### 1b. 20 giá trị khớp bảng brief

Script so JSON tại commit `8a87897` với bảng brief, cả 4 biến thể (`standard.vi/en`, `agent.vi/en`) cho 5 key:

```
brief cells checked: 20, mismatches: 0
```

### 1c. Không key nào khác bị đổi

So toàn bộ JSON `8a87897~1` vs `8a87897`:

```
added keys  : []
removed keys: []
total keys parent/after: 84 84
changed keys: ['progress.phase.building.subtitle', 'progress.phase.building.title',
               'progress.phase.checking.title', 'progress.phase.packaging.subtitle',
               'progress.phase.packaging.title']
```

Đúng 5 key đổi, đúng theo brief. Ghi chú khớp developer report: `packaging.title` nhánh `agent` không đổi giá trị (`Đang chuẩn bị giấy tờ Safari` / `Preparing Safari papers` vốn đã đúng) nên diff là 36 dòng (18 cặp) chứ không phải 40.

### 1d. `checking.subtitle` giữ nguyên

So `git show 8a87897~1:...copy-main.json` vs `git show 8a87897:...`:

```
checking.subtitle identical: True
```

Giá trị tại commit: `standard` = "Đảm bảo máy sẵn sàng để convert" / "Making sure your Mac is ready to convert"; `agent` = "Đảm bảo xưởng có thể đóng thùng hàng" / "Making sure the workshop can pack the crate" — nguyên vẹn như trước wave.

## Mục 2 — `gen-copy.py --check` + `LocalizationParityTests` — **PASS**

### 2a. `--check` (chạy tay, exit 0)

```
$ python3 -I scripts/gen-copy.py --check
ok copy tables match the JSON (562 keys)
```

562 key — không thêm/xoá key (khớp developer report; con số 562 là tổng entry qua các bảng sinh ra, không phải 84 key top-level của `copy-main.json`).

### 2b. Test chạy thật (DerivedData riêng `.build/test-verify`, bundle id truyền như ARGUMENT)

```
$ defaults write com.smithwinter.vibeduck.testhost AppleLanguages -array en
$ xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
    -destination 'platform=macOS' -derivedDataPath .build/test-verify \
    -only-testing:VibeduckTests/LocalizationParityTests \
    PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
```

Kết quả (trích log thật, exit 0):

```
Test Suite 'LocalizationParityTests' passed at 2026-12-12 20:20:48.237.
	 Executed 4 tests, with 0 failures (0 unexpected) in 0.043 (0.045) seconds
** TEST SUCCEEDED **
XCODEBUILD_EXIT=0
```

4/4 pass: `testGeneratedCopyTablesHaveTheSameKeysInBothLanguages`, `testInfoPlistStringsHaveTheSameKeysInBothLanguages`, `testTheFixAllResultIsKeyedAsSwiftLooksItUp`, `testVietnameseTablesDoNotUseTheOldProductName`. xcresult: `.build/test-verify/Logs/Test/Test-Vibeduck-2026.12.12_20-20-24-+0700.xcresult`.

## Mục 3 — 5 key trong 4 bảng `.strings` khớp JSON, hết "Xcode" — **PASS**

Script parse từng `.strings`, so từng cặp với JSON theo mode/lang đúng (`Copy` = standard, `CopyAgent` = agent; thư mục = ngôn ngữ):

```
checked 5 keys x 4 files = 20 pairs; failures: 0
```

Không MISSING, không MISMATCH, không value nào chứa "xcode" (case-insensitive). Grep raw bổ sung:

```
$ grep -n 'progress.phase.(checking|packaging|building)' <4 file .strings> | grep -i xcode
→ không dòng nào (exit 1)
```

## Mục 4 — `Sources/` hết chuỗi hiển thị cũ "Checking Xcode" — **PASS**

```
$ grep -rn 'Checking Xcode' Sources/
→ không dòng nào (exit 1)
```

Comment PM (commit `6274419`, 1 file +1/-1) xác nhận tại `Sources/ConverterViewModel.swift:391-392`:

```swift
// The Xcode and signing answers are measured off the main actor, so the
// card shows the checking phase's title while they are read.
```

Không còn trích chuỗi copy cũ. (Chữ "Xcode" còn trong dòng đầu là tên công cụ được đo, không phải chuỗi hiển thị — đúng mục đích comment.)

## Mục 5 — Phân loại C11: không cần batch-test — **LUẬN GIẢI (không chạy, đúng luật)**

`docs/constraints.md` (C11) yêu cầu batch-test end-to-end cho "mọi thay đổi đụng tới đầu ra convert — transform, packaging, ký, install, register". Wave này:

- `8a87897` chỉ đổi bảng localization hiển thị (`copy-main.json` + 4 `.strings` sinh); engine không đổi file nào (diff stat chứng minh).
- `6274419` chỉ đổi 1 dòng comment Swift — không ảnh hưởng runtime, không ảnh hưởng đầu ra convert.

Do đó KHÔNG có thay đổi đụng đầu ra convert → C11 không kích hoạt, batch-test không bắt buộc. Fixture/unit + parity tests là bằng chứng đủ cho thay đổi thuần copy.

**Bằng chứng sống (không bắt buộc theo task, tôi không chạy):** task ghi rõ mục này "TUYỆN KHÔNG BẮT BUỘC". Tôi bỏ qua vì: (1) C11 không yêu cầu như luận giải trên; (2) chạy `batch-test -n 1` phải tải `.crx` thật từ Chrome Web Store — tốn phút, phụ thuộc mạng, và kết quả thứ tự phase (`extracting → reading → staging → packaging → building → installing`) do engine emit, vốn không hề bị đụng tới trong wave này; bất kỳ pass/fail nào của nó cũng không thêm thông tin về copy hiển thị. Nếu PM muốn bằng chứng sống, chạy sau: `bash scripts/batch-test.sh -n 1` và kiểm JSONL stream có đủ 6 phase đúng thứ tự.

---

## Bảng tổng kết

| # | Mục | Kết quả | Bằng chứng chính |
|---|---|---|---|
| 1 | Diff 8a87897 khớp brief, đúng scope, checking.subtitle nguyên | **PASS** | 20/20 cells, 0 mismatch; changed keys = đúng 5; subtitle identical |
| 2 | `--check` 562 key + LocalizationParityTests | **PASS** | exit 0; 4/4 tests passed, TEST SUCCEEDED |
| 3 | `.strings` khớp JSON, hết "Xcode" trong 5 key | **PASS** | 20 pairs, 0 failures; grep exit 1 |
| 4 | Sources/ hết "Checking Xcode", comment PM đã sửa | **PASS** | grep exit 1; sed 391-392 xác nhận |
| 5 | C11 phân loại + bằng chứng sống | **N/A (đúng luật, bỏ qua có lý)** | Diff chỉ copy; không đụng engine |

## Những gì KHÔNG verify được / giới hạn

- Bằng chứng sống batch-test `-n 1`: không chạy (không bắt buộc, lý do ở Mục 5).
- Tôi không chạy toàn bộ `scripts/test.sh` (ngoài phạm vi task; task chỉ yêu cầu `LocalizationParityTests` thu hẹp).
- Kết luận "commit chưa push" của developer không verify lại bằng mạng — chỉ ghi nhận từ report (không cần thiết cho gate này).

**Status:** DONE
**Summary:** Verify độc lập PASS 5/5: diff `8a87897` khớp đúng bảng brief Designer (20/20 giá trị, đúng 5 key, `checking.subtitle` nguyên vẹn), `gen-copy.py --check` xanh 562 key, `LocalizationParityTests` 4/4 pass chạy thật, 4 bảng `.strings` khớp JSON và sạch chữ "Xcode" trong 5 key, `Sources/` hết chuỗi copy cũ; C11 không kích hoạt vì wave chỉ đổi copy hiển thị, không đụng đầu ra convert.
**Concerns/Blockers:** Không có. (Bằng chứng sống batch-test `-n 1` bị bỏ qua vì không bắt buộc — hướng chạy nếu PM muốn ở Mục 5.)
