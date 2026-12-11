# Runbook — test đồng loạt (batch-test)

Dùng khi cần trả lời câu hỏi "engine convert được bao nhiêu trong số extension
thật của Chrome Web Store": `scripts/batch-test.sh` lấy ngẫu nhiên N extension
thật từ store (quét trang listing/search, tải `.crx` về theo id), convert từng
cái sang Safari bằng `vibeduck-engine`, stream log JSONL ra terminal và ghi lại
toàn bộ vào một thư mục run để đọc sau. `--local` quay về hành vi cũ chọn từ
extension đã cài trong profile Chrome. Không nằm trong `scripts/test.sh` — chạy
tay khi cần.

Theo ràng buộc C11 ([../constraints.md](../constraints.md)): mọi thay đổi đụng
tới đầu ra convert phải có một batch-test run lấy mẫu ngẫu nhiên từ store trước
khi coi như xong; fixture tự chế chỉ đủ cho unit test.

## Lệnh

```bash
bash scripts/batch-test.sh                 # random 10 extension, chạy tuần tự
bash scripts/batch-test.sh -n 20 -j 3      # 20 extension, 3 chạy song song
bash scripts/batch-test.sh -s 42           # seed cố định để tái hiện một bộ pick
bash scripts/batch-test.sh --dry-run       # chỉ liệt kê 10 cái được chọn
bash scripts/batch-test.sh --install       # thêm --install cho engine (cài vào /Applications — mặc định KHÔNG)
BIN=/Applications/"Agent Duck.app"/Contents/Resources/engine/vibeduck-engine \
  bash scripts/batch-test.sh               # test đúng binary đang ship trong app
```

Cờ và biến môi trường:

| Cờ / biến | Ý nghĩa | Mặc định |
|---|---|---|
| `-n COUNT` | số extension lấy ngẫu nhiên | 10 |
| `-j JOBS` | số conversion chạy song song (mặc định route template, mỗi phiên không spawn `xcodebuild`; chỉ route `--packaging xcode` mới spawn một `xcodebuild` mỗi phiên. Ở `-j 1` log được stream live, ở `-j > 1` chỉ ghi file) | 1 |
| `-s SEED` | seed cho random pick, để tái hiện đúng bộ extension | ngẫu nhiên |
| `--install` | truyền `--install` cho engine — cẩn thận, thật sự cài `.app` vào `/Applications` | tắt |
| `--dry-run` | chỉ in danh sách được chọn, không build engine, không convert | tắt |
| `--local` | KHÔNG dùng store: chọn từ extension đã cài trong profile Chrome (hành vi cũ) | tắt — store là mặc định |
| `--from-store` | no-op tường minh: store đã là nguồn mặc định | bật |
| `--ids ID,ID,...` | convert đúng các store id cho trước thay vì random pick (tái kiểm một regression đã biết, không phải để chứng minh thay đổi mới) | random pick |
| `--chrome-dir DIR` | đọc profile từ DIR thay vì `~/Library/Application Support/Google/Chrome` (chỉ có ý nghĩa với `--local`) | profile Chrome thật |
| `BIN=...` | dùng engine binary chỉ định thay vì build `Engine/` | build debug của `Engine/` |

## Cách nó chọn và chạy

1. (mặc định, store) Quét các trang listing/search của Chrome Web Store để gom
   mọi id thật; `--ids` dùng đúng danh sách cho trước; `--local` quay về hành vi
   cũ — tìm mọi extension đã cài: `<profile>/Extensions/<id>/<version>/manifest.json`
   với mọi profile trong Chrome root.
2. `random.sample` đúng COUNT (python3, để `-s` tái hiện được), in id + name +
   nguồn khi `--dry-run`.
3. Extension store được tải `.crx` về `<run>/store/<id>.crx`; extension local
   được zip tạm (engine chỉ nhận archive: `.zip`/`.crx`, không nhận thư mục —
   xem [engine.md](engine.md) §3) rồi chạy `"$BIN" --contract-version 1`, log
   JSONL được `tee` ra cả terminal
   lẫn file `.build/batch-test/<timestamp>/<id>-<name>.jsonl`.
4. Mỗi log kèm một file `.exit` (exit code của engine), một file `.meta` (id, tên,
   version, đường dẫn nguồn) và một dòng verdict (`PASS`/`FAIL`/`ERROR` +
   duration, counts, seqGaps, reportPath). Cuối run còn ghi `summary.tsv` của run.

Exit code của script: `0` nếu mọi extension đều `ok`, `1` nếu có bất kỳ cái
nào fail, `2` nếu không tìm thấy extension nào trong Chrome root.

## File báo cáo duy nhất: `.build/batch-test/STATS.md`

Sau mỗi lần chạy, script viết lại **một file** `.build/batch-test/STATS.md` tổng
hợp mọi run đã có: bảng tổng hợp (pass rate, thời gian TB/max/tổng, tổng
transforms/issues/blocking/seqGaps, error codes), bảng theo từng lần chạy, chi
tiết từng extension (verdict, id, tên, version, exit, ms, counts, gaps, report),
mục **"Extension theo từng lần test"** — mỗi lần test liệt kê các extension đã
chọn kèm link Chrome Web Store (`https://chromewebstore.google.com/detail/<id>`,
id chính là tên thư mục trong profile) và đường dẫn nguồn — rồi các issue
theo category. `--dry-run` cũng in link Web Store của từng extension được chọn.
Làm mới file mà không convert lại:

```bash
bash scripts/batch-test.sh --stats-only          # cả mọi run -> .build/batch-test/STATS.md
bash scripts/batch-test.sh --stats-dir .build/batch-test/20261126-214413   # 1 run -> <run>/STATS.md
```

## Đọc kết quả

```bash
open .build/batch-test/STATS.md                 # file thống kê để theo dõi
RUN=.build/batch-test/$(ls .build/batch-test | tail -1)
column -t -s$'\t' "$RUN/summary.tsv"             # bảng của riêng lần chạy cuối
cat "$RUN"/*.jsonl | python3 -I -c '             # mọi issue của cả đợt
  import json,sys
  for line in sys.stdin:
    line=line.strip()
    if not line.startswith("{"): continue
    e=json.loads(line)
    if e.get("type")=="issue": print(e.get("severity"), e.get("category"), e.get("message"))'
ls "$RUN"                                        # mỗi extension một log + .exit + .meta
```

`seqGaps > 0` trong verdict là dấu hiệu engine bỏ event (theo bất biến của
contract, xem [engine.md](engine.md) §4) — điều tra trước khi đổ lỗi cho
extension.

## Kiểm chứng

- `bash scripts/test.sh` có bước `batch test picker` smoke-test phần chọn và
  phần thống kê: fixture 12 extension trong thư mục tạm, `--dry-run -n 10 -s 42`
  phải chọn đúng 10, cùng seed phải ra cùng bộ, Chrome root rỗng phải exit 2,
  và một run dir giả với một log PASS phải sinh ra `STATS.md` có dòng PASS và
  link `chromewebstore.google.com/detail/<id>`.
- Chạy thật trên máy có Chrome: `bash scripts/batch-test.sh -n 2 -s 1` — kỳ
  vọng thấy log JSONL stream trực tiếp, verdict `PASS`/`FAIL` từng dòng và
  `summary.tsv` trong thư mục run (đã kiểm ngày 2026-11-26 bằng fixture 12
  extension giả lập: 2/2 PASS, mỗi phiên ~16–20 giây).
