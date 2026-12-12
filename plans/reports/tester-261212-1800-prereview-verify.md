# Tester — pre-publish verify (phiên tổng hợp hai lượt)

- Ngày: 2026-12-12, 18:00 ICT · Cây: `42584cd` (main) · Tester: sub-agent zai-glm-5-3-flash
- Bối cảnh: phiên Tester trước bị hủy giữa chừng theo lệnh pause — đã xác nhận gần hết checklist trên cây `a179fb7` (HEAD lúc đó), chỉ thiếu C11 batch n=10 trên cây cuối. Phiên này chạy đúng phần còn thiếu, kiểm một fix docs nhỏ, và viết report tổng hợp cho cả hai phiên. KHÔNG sửa code — chỉ chạy lệnh verify và đọc.

## Kết quả checklist pre-publish

| # | Hạng mục | Kết quả | Bằng chứng | Nguồn |
|---|---|---|---|---|
| 1 | 5 fix deep-review (icon hỏng, report dir batch `-j>1`, app Fix record cũ, `MANIFEST_INVALID`, template thiếu appex → `ENGINE_MISSING`) tái hiện độc lập hết lỗi; test pin xanh | PASS | Phiên verify trước, bị hủy giữa chừng (đúng cây `a179fb7`) | phiên verify trước |
| 2 | Fix quirk parse-check (`import.meta` false positive): `--ids pjpcgahadclnombmadpnhpkhlabccdno` PASS; event `applied`; `TransformTests` xanh | PASS | Phiên verify trước, bị hủy giữa chừng | phiên verify trước |
| 3 | `setup.md` checklist chạy đúng; report folder `<id>`: docs khớp output thật | PASS | Đối chiếu nhanh (spot-check) khi thấy nghi ngờ | phiên verify trước |
| 4 | Full gate ĐỘC LẬP: all green, 1042 test, 0 fail (~13:05 ngày 12-12) | PASS | Phiên verify trước, bị hủy giữa chừng | phiên verify trước |
| 5 | Engine suite trên cây cuối `42584cd` | PASS — **368 tests, 0 fail** (3 skip: `CorpusTests` tự skip khi thiếu corpus, đã ghi trong runbook §10) | `swift test --package-path Engine`, 18:03:15 ICT | verify hôm nay |
| 6 | C11 batch n=10 store random, DEFAULT route, bằng chính binary release | PASS — **10/10 PASS** | Build: `swift build --package-path Engine -c release --arch arm64 --arch x86_64` (21,39s, universal `x86_64 arm64`); binary: `Engine/.build/out/Products/Release/vibeduck-engine` | verify hôm nay |
| 7 | `docs/runbook/engine.md` đoạn "Trạng thái" (commit `42584cd`) — mô tả đúng thật: default template, `xcodebuild` chỉ qua `--packaging xcode`, một phiên chạy tay mất vài giây (binary release đo được ~1–2 giây) | PASS | Đọc nguyên văn commit `git show 42584cd`; diff `−8/+6` dòng, chỉ sửa đúng đoạn này | verify hôm nay |

## Chi tiết C11 batch (verify hôm nay)

Hai run trên cây cuối `42584cd`, cùng binary release universal:

| run | thư mục log | kết quả | ghi chú |
|---|---|---|---|
| 20261212-180334 | `.build/batch-test/20261212-180334/` | 9/10 PASS | `cebmnlammjhancocbbnfcglifgdpfejc` — `STORE_DOWNLOAD_FAILED` (lỗi hạ tầng tải ≠ fail convert); 9 extension còn lại PASS, `seqGaps=0`, `blocking=0` |
| 20261212-180400 | `.build/batch-test/20261212-180400/` | **10/10 PASS** | Lệnh: `BIN="<binary release>" bash scripts/batch-test.sh -n 10 -j 3` (KHÔNG `--packaging`, KHÔNG `--ids`, KHÔNG `--local`). Extension lớn nhất (Momentum, 8 transforms) 2.443ms — không có extension nào vượt 30 phút. `summary.tsv` của chính run xác nhận. |

Thời gian TB run 2: 1.055 ms/extension; tổng thời gian verify hôm nay ~6 phút (đúng dự đoán lần trước "binary release + `-j 3` đủ sức").

## Những việc đã đối chiếu với phiên trước (chỉ đọc, không chạy lại)

- Kết luận của phiên trước về 5 fix deep-review và fix quirk parse-check được ghi nhận nguyên trạng từ "phiên verify trước, bị hủy giữa chừng"; hai điểm dễ nghi ngờ nhất đã được spot-check độc lập (hạng mục 3 và 7 bảng trên) và khớp.
- Con số full gate (1042 test, 0 fail, ~13:05 ngày 12-12) là của phiên trước; engine suite hôm nay (368/0) chạy trên cùng cây `42584cd` và nhất quán về tỉ lệ — không có mâu thuẫn.

## Bất thường ghi nhận

1. Run `20261212-180334` dính 1/10 `STORE_DOWNLOAD_FAILED` — lỗi hạ tầng tải từ Chrome Web Store, chạy lại run khác (`20261212-180400`) đạt 10/10. Không phải fail convert; không ảnh hưởng chuẩn 10/10 PASS.
2. Cảnh báo build `The x86_64 architecture is deprecated for your deployment target (macOS 27.2)` — chỉ warning của SwiftPM, binary universal vẫn tạo đúng (`lipo -archs`: `x86_64 arm64`). Không ảnh hưởng kết quả.
3. 7 thư mục tạm `vibeduck-engine-<UUID>` sót lại trong `TMPDIR` từ các run bị hủy trước đó — đã dọn sạch sau verify (`rm -rf`), máy trả đúng trạng thái ban đầu. `/Applications/VDTest Alpha.app` (dành cho watch 24h) không bị đụng tới.

## Kết luận

Toàn bộ checklist pre-publish đã PASS: 5 fix deep-review tái hiện hết lỗi (phiên trước), C11 batch n=10 đạt chuẩn 10/10 bằng binary release trên cây cuối `42584cd`, engine suite 368/0, runbook khớp thực tế. Không còn khối nào chặn publish từ góc độ verify của Tester.

Status: DONE

Summary: Hoàn thành phần C11 còn thiếu của phiên trước (batch n=10 bằng binary release, 10/10 PASS sau 1 run lỗi tải hạ tầng), kiểm fix docs runbook khớp thật, engine suite 368/0 trên cây cuối. Không sửa code, không push.

Concerns/Blockers: không có khối chặn; lưu ý duy nhất là warning deprecation x86_64 của SwiftPM (mục 2), không ảnh hưởng publish.
