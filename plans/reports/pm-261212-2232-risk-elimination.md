# PM chốt wave 3 — loại bỏ remaining risk + thay bản cài

Ngày 2026-12-12, branch `main`, toàn bộ local (không push). QC ruling: **SHIP** —
[qc-261212-2151-risk-elimination-ruling.md](qc-261212-2151-risk-elimination-ruling.md).

## Kết quả từng risk

| # | Risk (từ QC wave trước + Tester) | Kết quả | Bằng chứng |
|---|---|---|---|
| 1 | Commit mang trailer AI | ĐÓNG trong phần chưa push | 20 commit unpushed có trailer được rewrite message-only (commit-tree plumbing); 0 trailer còn lại trong 59 commit unpushed; HEAD tree `5ee6093` giữ nguyên tuyệt đối; 24 file report/plan cập nhật tham chiếu SHA — commit `52395c5` |
| 2 | Chuỗi mồ côi nêu tên đối thủ trong localization | ĐÓNG | `9e2d7a6` xoá khỏi `vi.lproj/Localizable.strings`; grep 0 hit trong `Resources/Localization/`; identifier chức năng migration giữ có chủ đích |
| 3 | Comment sai engine default bundle prefix | ĐÓNG | `32b8488` — comment giờ nói đúng `com.vibeduck.<slug>` như `Engine/Sources/EngineCore/Packaging.swift` |
| 4 | batch-test exit code phản ánh lịch sử thay vì run hiện tại | ĐÓNG | `2af5096` — Tester chạy convert thật exit 0 với `run hiện tại: 1/1 passed` trong khi STATS giữ phạm vi lịch sử ([tester-261212-2059](tester-261212-2059-risk-fixes-verify.md)) |
| 5 | Chưa từng nhìn setup UI bằng mắt | ĐÓNG | Designer round 3: **SETUP_SCREEN** trên 3 frame chụp từ instance verify-fresh (Dev build, folder/domain sạch, reopen event) — [designer-261212-2121](designer-261212-2121-setup-eyeball.md) |
| 6 | GUI convert sau setup | CHƯA TỰ ĐỘNG HOÁ ĐƯỢC | Không CFBundleDocumentTypes, chỉ scheme `vibeduck://`; synthetic click cần accessibility. Fallback: engine smoke PASS + 1065 test full gate xanh; còn ~30 giây thao tác tay maintainer |
| 7 | Absolute paths trong plans/ + docs/ | INVENTORIED | 49 file `plans/` + 15 file `docs/` chứa `/Users/` — danh mục đính cuối report này; dọn là việc trước khi chuyển repo public |
| 8 | Trailer trong history ĐÃ PUSH | RANH GIỚI CHẤP NHẬN | 342 commit đã publish tới origin còn trailer; rewrite history đã push cần force-push + di chuyển tag — để cho quyết định maintainer |

## Thay bản cài trên máy

`/Applications/Agent Duck.app` đã được thay bằng Release build `3.0.14-beta` từ
cây HEAD hiện tại, ký lại đúng recipe `sign_app()` của `scripts/release.sh` với
cert Apple Development trên máy: `codesign --verify --deep --strict` xanh,
hardened runtime giữ, cùng TeamIdentifier `DVCPG68JM5` với bản cũ nên privacy
grants không reset. Bản cũ backup tại `.build/installed-backup-3.0.14-beta.app`
(37 MB). App chạy lại bình thường sau thay. Đây là thay đổi máy, không phải
thay đổi repo.

## Eyeball setup — 3 vòng, bài học kỹ thuật

Vòng 1-2 sai vì hai việc: (a) smoke app bundle `.smoke` dùng chung production
folder "Vibeduck" nên đọc history thật của app cài, setup không bao giờ mở; (b)
window chỉ hiện qua reopen event, không phải activate, và helper list-window cũ
hỏng API. Vòng 3 dùng Dev configuration chính thức (bundle `.dev` — folder riêng,
migration tự skip theo thiết kế), xác nhận không còn process Dev nào khác, mở
window qua `open` lần hai (reopen) và chụp 3 frame +2s/+4.5s/+8.5s. Folder
"Vibeduck Dev" và domain test đã khôi phục/dọn sạch sau mỗi vòng (history.json
md5 khớp gốc).

Designer ghi nhận một finding cosmetic (pill "Open Full Disk Access" wrap xuống
dòng riêng, thẳng lề trái thay vì thụt theo text bước): QC phán là follow-up
polish, không fix trong wave vì state thoáng qua và sửa SetupView sẽ mở lại
audit UI.

## Test status

Full gate cuối xanh trên cùng nội dung cây hiện tại
(`.build/full-gate-riskfix2.log`, 1065 test, 0 failure). Trailer strip là
message-only — tree không đổi — nên gate không cần chạy lại; Tester verify
độc lập 3/3 fix PASS. Chưa push: toàn bộ 59 commit unpushed chờ quyết định
của maintainer.

## Remaining risks chuyển tiếp

1. GUI convert sau setup: ~30 giây thao tác tay maintainer trên máy sạch.
2. Dọn absolute paths (danh mục dưới) trước khi repo public.
3. Trailer trong 342 commit đã push: cần quyết maintainer (force-push + tags).

## Đính kèm: absolute-path inventory (tracked files chứa `/Users/`)

### plans/ — 49 file

```
plans/261119-0302-vibeduck-2-0-11-fixes/phase-02-release-gate.md
plans/261119-0302-vibeduck-2-0-11-fixes/phase-05-report-consent.md
plans/261125-2356-v30-workspace-command-palette/design/README.md
```

Danh mục đầy đủ 69 dòng (49 plans + 15 docs) lưu ở `/tmp/abs-path-inventory.txt`;
không liệt kê lặp lại ở đây để giữ report ngắn — chạy lại bất cứ lúc nào bằng
`grep -rl "/Users/" plans/ docs/`.

## Câu hỏi chưa giải quyết

- Có cần rewrite trailer trên phần history đã push không, hay chấp nhận như
  đã publish? (Quyết của maintainer.)
