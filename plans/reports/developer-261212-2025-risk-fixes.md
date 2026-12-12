# Developer — wave "loại bỏ remaining risks"

Ba fix theo brief, ba commit local trên `main`, chưa push. Mỗi commit một ý:

| commit | nội dung |
|---|---|
| `3a9ea8e` | `fix(localization): drop a vi string that names another converter` |
| `4dd157f` | `docs(core): correct what the bundle id prefix comment claims` |
| `1b933c7` | `fix(batch-test): judge the exit code on the run that finished` |

## FINDINGS

### FIX 1 — chuỗi mồ côi nhắc tên đối thủ

Xác minh trước khi xoá, không tin vào kết luận có sẵn. Chiếu `viaduct` (không phân
biệt hoa thường) lên `Sources/`, `Resources/` và `Engine/Sources/` chỉ ra đúng một
dòng: `Resources/Localization/vi.lproj/Localizable.strings:20`, cả khoá lẫn giá
trị. Ba mẫu gần đúng của chuỗi nguồn (`gone missing`, `just came over`, `opengui`)
cũng chỉ khớp chính dòng đó, nên không có call site nào bị bỏ lại.

`en.lproj` không có `Localizable.strings` để xoá: thư mục này chỉ chứa
`Copy.strings`, `CopyAgent.strings` và `InfoPlist.strings`. Bảng EN của pipeline
`String(localized:)` chính là khoá tiếng Anh, nên không tồn tại bản dịch EN của
entry này. Bước (c) của brief vì thế không có gì để làm.

`Localizable.strings` là bảng viết tay: `scripts/gen-copy.py` chỉ sinh bốn bảng
`Copy*.strings`, không đụng `Localizable.strings`, nên xoá tay không bị ghi đè ở
lần generate sau.

Bước (d) không cần sửa. Giá trị VI của `settings.extensions.store_button.reinstall_hint`
trong `Resources/Localization/copy/copy-settings.json:182` đã sạch ở cả hai biến
thể, đúng giọng bản EN ("app convert Safari khác"):

- standard VI: "Dùng khi nút Add to Safari biến mất khỏi Chrome Web Store, hoặc bạn vừa chuyển từ một công cụ chuyển Safari khác."
- agent VI: "Dùng khi nút Add to Safari biến mất khỏi store, hoặc bạn vừa chuyển từ một công cụ chuyển Safari khác."

Vì không sửa bảng copy, `gen-copy.py --check` vẫn chạy để chứng minh không có lệch
nào khác. Các identifier chức năng giữ nguyên: `com.viaduct.` trong
`ExtensionRecovery.swift:174,181`, `legacyIdentifier` trong
`SafariExtensionReinstaller.swift`, `legacyBundleID` trong `LegacyMigration.swift`,
legacy folder trong `AdvancedConversionSettings.swift`, `"$ viaduct"` trong
CompatibilityCheck/LogRedactor.

### FIX 2 — comment sai sự thật

Đọc lại nguồn sự thật trước khi viết: `Engine/Sources/EngineCore/Packaging.swift:818-826`
(`resolveBundleID`) trả `com.vibeduck.<slug>` khi không có id được yêu cầu, đúng
như brief nói. Việc nhận diện app cũ nằm ở `ExtensionRecovery.swift:174` và `:181`,
nơi `com.viaduct.` được nhận cùng `ConversionRequest.bundleIDPrefix`. Comment mới
nói đúng ba điều đó và không đụng dòng code nào.

### FIX 3 — exit code phải thuộc về run hiện tại

`write_stats` vẫn đếm `p/f/e` trên toàn bộ `rows` cho bảng STATS.md, nhưng thêm
`cur` (lọc `r["run"] == basename(run_dir)`, chỉ dựng khi `mode == "run"` và có
`run_dir`) và `cur_passed`. Exit code đổi thành `cur_passed != len(cur)`, và thêm
một dòng in `run hiện tại: <passed>/<total> passed` để output khớp điều exit code
trả về. Doc comment của hàm cũng được sửa cho khớp ("... khi anything **in that
run** did not pass"). Không đổi hàm parse, không đổi cách dựng bảng, không đổi
`summary.tsv`, không đổi phạm vi lịch sử của STATS.md.

## TESTS

### FIX 1

```
$ grep -rni "viaduct" Resources/Localization/ | wc -l
0

$ diff cũ→mới: Resources/Localization/vi.lproj/Localizable.strings | 1 deletion(-)
```

Quét literal (bước "localization literals" của `scripts/test.sh`):

```
$ bash scripts/test-localization-literals.sh
scanned 108 String(localized:) literals in 147 files; 373 vi keys
ok: every String(localized:) literal has a vi entry
LITERALS_EXIT=0
```

Vẫn xanh vì phép quét chỉ đòi mỗi literal có entry VI, không đòi ngược lại; số key
VI giảm từ 374 xuống 373, đúng một entry đã xoá.

```
$ python3 -I scripts/gen-copy.py --check
ok copy tables match the JSON (562 keys)
gen-copy EXIT=0
```

### FIX 2

`git show 4dd157f -- Sources/Core/ConversionRequest.swift`, đếm dòng thay đổi không
phải comment (`///`):

```
$ git show 4dd157f -- Sources/Core/ConversionRequest.swift | grep -E "^[+-]" \
    | grep -v "^[+-][+-][+-]" | grep -vc "///"
0
```

Không có dòng code nào đổi; diff là 4 dòng comment thay 4 dòng comment.

### FIX 3

Chạy thật, không dùng fixture. Run dir `.build/batch-test/20261212-205301`,
extension `ofobaelkgcpicbdoabokjlnmdcbjellg` (Weather Forecast 0.6.4), engine Debug
có sẵn trong `Engine/.build`:

```
$ bash scripts/batch-test.sh --ids ofobaelkgcpicbdoabokjlnmdcbjellg
[...] ofobaelkgcpicbdoabokjlnmdcbjellg 0.6.4 PASS 1235ms transforms=2 issues=1 blocking=0 seqGaps=0 report=...
== stats: /Users/merlindumbledore/Projects/Vibeduck/.build/batch-test/STATS.md
   73/79 passed, TB 52307 ms, errors: PARSE_CHECK_FAILED, STORE_DOWNLOAD_FAILED, no-result
   run hiện tại: 1/1 passed
BATCH_EXIT=0
```

Đây là bằng chứng cho cả fix lẫn triệu chứng: bảng tổng hợp vẫn ghi 73/79 vì lịch
sử còn run lỗi, còn exit code trả 0 vì run hiện tại 1/1. Cùng run dir đó, code cũ
lấy từ `HEAD~1` cho ra exit 1:

```
$ python3 write_stats_old.py /tmp/x_old.md run .build/batch-test/20261212-205301 .build/batch-test
   73/79 passed, TB 52307 ms, errors: PARSE_CHECK_FAILED, STORE_DOWNLOAD_FAILED, no-result
EXIT_OLD=1

$ python3 write_stats_new.py /tmp/x_new.md run .build/batch-test/20261212-205301 .build/batch-test
   73/79 passed, TB 52307 ms, errors: PARSE_CHECK_FAILED, STORE_DOWNLOAD_FAILED, no-result
   run hiện tại: 1/1 passed
EXIT_NEW=0
```

Lặp lại trên một run lịch sử 10/10 PASS (`.build/batch-test/20261212-093248`): cũ
exit 1, mới exit 0, `run hiện tại: 10/10 passed`. Chiều ngược lại — run thật có
ERROR (`.build/batch-test/20261212-180334`, 9/10) — vẫn phải đỏ:

```
$ python3 write_stats_new.py ... run .build/batch-test/20261212-180334 .build/batch-test
   run hiện tại: 9/10 passed
EXIT=1   (kỳ vọng 1)
```

Ba mode còn lại không đổi hành vi: `mode=all` exit 0, `mode=single` exit 0. Nội
dung STATS.md do code cũ và code mới sinh ra giống nhau từng byte, khác duy nhất
dòng timestamp; `summary.tsv` của run không đổi sau khi ghi lại. Các bước smoke
hermetic mà `scripts/test.sh` chạy cho batch-test (`--stats-dir` ra bảng có dòng
`| PASS |` và link store, `--reports-dir` ra heading, link và block log thô) vẫn
xanh sau khi sửa.

### Build app

```
$ xcodebuild build -project Vibeduck.xcodeproj -scheme Vibeduck \
    -destination "platform=macOS" -derivedDataPath .build/test-dd
** BUILD SUCCEEDED **
BUILD_EXIT=0
```

Build xong trước khi chạy test tay; không chạy lại suite trong lượt này.

## OBJECTIONS

**Run `-n 1` ngẫu nhiên đầu tiên không hoàn tất.** Nó bốc trúng
`ofpnmcalabcbjgholdjcjblkibolbppb` (Monica AI Assist, 31 MB) và sau 21 phút vẫn ở
phase `staging`. Nguyên nhân là do tôi: tôi đã khởi động `xcodebuild build` song
song, mà script phase "Build Engine" của nó chạy `swift build` trên cùng engine,
nên tranh CPU với conversion. Lịch sử trong
`.build/batch-test/20261212-093248` cho thấy chính extension đó convert xong trong
17,5 s. Tôi dừng run, giữ log bị cắt ở `/tmp/interrupted-run.jsonl`, và xoá run dir
dở dang để STATS.md không mang thêm một dòng ERROR ma do tôi tự tạo. Hệ quả: bằng
chứng end-to-end ở trên là một run `--ids` thật (tải `.crx` thật từ store, engine
thật, exit code thật) chứ không phải run ngẫu nhiên. Fix không liên quan tới việc
chọn extension, nhưng kỳ vọng "random" trong brief thì không đạt.

**Một run hỏng vì lý do của store, không phải của engine.** Lần thử đầu với
uBlock Origin (`cjpalhdlnbpafiamejdnhcphjbkeiagm`) trả `STORE_DOWNLOAD_FAILED`:
"the Chrome Web Store returned no CRX for this id (delisted or MV2-blocked)". Tôi
giữ run dir `20261212-205239` vì nó là bản ghi thật, và nó tiện làm dòng lịch sử
mà exit code mới phải bỏ qua.

**Chưa chạy full `scripts/test.sh`.** Brief chỉ đòi build xanh; phần suite app để
PM chạy. Trong lượt này tôi chạy hai gate nhanh mà suite có (`gen-copy.py --check`,
`test-localization-literals.sh`) cộng các check smoke của batch-test.

**File phát sinh ngoài phạm vi.** `STATS.md` và `REPORTS.md` dưới `.build/` bị
ghi lại bởi các run thật; chúng là artifact build, không tracked, không nằm trong
commit. Tôi không `git add` gì ngoài ba file của mình; `docs/adr/0005-license-path.md`,
`plans/261212-2000-engine-gap-closure/`, `.archify/`, `default.profraw` và các
report của session song song vẫn để nguyên.

## Câu hỏi còn mở

1. Run `-n 1` ngẫu nhiên có cần chạy lại cho đủ chữ "random" trong bằng chứng
   không, hay run `--ids` thật ở trên đã đủ? Nếu cần, nên chạy một mình, không
   kèm build.
2. C11 (`docs/constraints.md`) có bắt wave này chạy batch-test lấy mẫu ngẫu nhiên
   trước khi coi là xong không? Ba fix không đổi đầu ra convert — FIX 1 là chuỗi
   chết, FIX 2 là comment, FIX 3 là exit code của script test — nên tôi đọc là
   không thuộc diện C11.

Status: DONE_WITH_CONCERNS
Summary: Ba fix đã landed thành ba commit local với bằng chứng thật: chuỗi mồ côi đã xoá (0 hit `viaduct` trong `Resources/Localization/`), comment đã đúng engine default `com.vibeduck.<slug>`, và exit code của batch-test giờ chỉ tính run hiện tại (run PASS thật exit 0, run có ERROR vẫn exit 1).
Concerns/Blockers: Run `-n 1` ngẫu nhiên bốc trúng extension 31 MB và bị tôi làm chậm bằng `xcodebuild` chạy song song, nên bằng chứng end-to-end là run `--ids` thật thay vì run ngẫu nhiên; full `scripts/test.sh` chưa chạy.
