# PM chốt wave — rà soát toàn bộ trước publish

Ngày 2026-12-13, branch `main`, toàn bộ local (không push). Yêu cầu maintainer:
"Rà soát và test lại toàn bộ, make no mistakes". Wave điều phối qua đủ năm vai trò
theo pipeline AGENTS.md, phạm vi diff `v3.0.13-beta..HEAD`. QC verdict: **SHIP** —
[qc-261213-1557-fullreview-ruling.md](qc-261213-1557-fullreview-ruling.md).

## Kết quả từng tiêu chí

| # | Tiêu chí | Kết quả | Bằng chứng |
|---|---|---|---|
| 1 | Full suite chạy lại toàn bộ | XANH x3 | Baseline 1065/0 trước wave (`.build/full-gate-fullreview-baseline.log`); Tester độc lập 1066/0 all green (`.build/dd-tester`); PM gate cuối 1066/0 all green, exit 0 (`.build/full-gate-fullreview-final.log`) trên cùng cây code |
| 2 | Developer deep-review toàn bộ range | 2 bug thật + 1 comment lệch được fix | [developer-261212-2233-fullreview.md](developer-261212-2233-fullreview.md) — mỗi bug có test đỏ-trước-xanh-sau; engine 368 → 370 test |
| 3 | Fix O1 (tên "HostTemplate" trên menu bar/title app convert) | XANH | PM ruling fix trong wave; `d882675` runtime rename trong AppDelegate, không vá nib; template staged rebuild (hash `fc44a62e…`, symbol `AppDelegate.displayName`, universal); Designer eyeball PASS bằng 3 ảnh (`/tmp/o1-eyeball-shots/`); Tester đối chiếu hash khớp |
| 4 | Designer UI audit toàn bộ diff | PASS, không regression chặn ship | [designer-261212-2302-fullreview-audit.md](designer-261212-2302-fullreview-audit.md) — 4 điểm polish nhẹ, QC xác nhận có thật nhưng không chặn |
| 5 | Tester verify độc lập | 6/7 PASS + 2 carry-forward hợp lệ | [tester-261213-1455-fullreview-verify.md](tester-261213-1455-fullreview-verify.md) — O2 và tiêu chí 7 (codesign app cài) bị policy/daemon chặn, đều có ruling của QC |
| 6 | QC audit read-only toàn bộ diff + fixes | SHIP | 4/4 fix PASS trên diff thật; quy ước thoả; C11 QC tự đọc lại 10 file `.exit` của run cuối — tất cả exit 0 |
| 7 | C11 — bằng chứng batch-test store cho mọi fix đụng convert output | THOẢ | Run `.build/batch-test/20261213-145746/`: 10/10 extension thật random PASS, 0 blocking, 0 seqGaps, exit 0 — chạy sau CẢ `1b3613c` lẫn `d882675` |
| 8 | Working tree sạch, quy ước commit | ĐẠT | 0 trailer AI trong 78 commit unpushed (Tester + QC kiểm riêng); subject conventional; không plan-ID trong code/test/commit; bốn tầng AGENTS.md giữ nguyên; clean-room sạch |

## Bốn fix của wave

| Commit | Nội dung | C11 |
|---|---|---|
| `1b3613c` | fix(engine): app convert mở lên đọc đúng tên app trên trang welcome — `renameExtensionPage` nay xử lý cả `Script.js` (escape theo ngữ cảnh HTML/JS) | đụng — có batch-test |
| `0c9117d` | fix(setup): template hai appex được tính là broken (khớp guard `count == 1` của engine) thay vì báo sẵn sàng rồi chết `ENGINE_MISSING` | không |
| `caee36e` | docs(queue): bỏ comment mô tả "Xcode stop" đã không còn | không |
| `d882675` | fix(template): menu bar + tiêu đề cửa sổ của app convert hiển thị đúng tên app (runtime rewrite trong AppDelegate) | đụng — có batch-test |

Cùng 8 commit docs/records của wave: `e357d09`, `0186e07`, `7d88ef1` (gói plan
engine-gap-closure + ADR amendment + .gitignore, Phase 0 của plan mới), `3b6c288`,
`0fd9490`, `aa1d062`, `4ffc510`, QC ruling này và report PM này.

## Remaining risks (hợp nhất, theo QC mục 5)

1. GUI convert sau setup: ~30 giây thao tác tay maintainer trên máy sạch — chưa tự
   động hoá được.
2. Absolute paths trong `plans/` + `docs/` (49 + 15 file) — dọn trước khi repo public.
3. Trailer AI trong history ĐÃ push (~342 commit ở origin) — quyết maintainer.
4. **O2**: giả định "pluginkit -r rồi -a lại ⇒ UUID mới" chưa được daemon thật xác
   nhận (daemon macOS 27.3 từ chối mọi bundle giả). Recipe:
   `bash scripts/batch-test.sh --install -n 2 --ids <cùng một id>` — kỳ vọng lần hai
   exit 0 trong vài giây. Đây là mục duy nhất cần maintainer chủ động chạy.
5. Codesign app cài chưa kiểm lại ở wave này (policy) — dựa verify QC wave trước
   (codesign xanh, hardened runtime, 3.0.14-beta) + wave này không chạy `--install`.
6. O3: re-sign add trước lsregister — health line có thể báo `.notRegistered` tạm
   thời sau re-sign (đã biết, cố ý ngoài scope).
7. 4 polish Designer: pill wrap `SetupView.swift:176-182`; StepBadge contrast
   (pre-existing); `UpdaterUserDriver.swift:123` thiếu `.withAppMode()`; dấu thanh
   "tuỳ chọn"/"Tùy chọn" lệch giữa copy-settings và copy-onboarding.

## Ghi chú

- App đang cài ở `/Applications` vẫn là bản `3.0.14-beta` build từ tối 12/12 —
  wave này chỉ đổi repo, không thay bản cài. Bốn fix nằm trong repo, chưa nằm
  trong app đang chạy. Thay bản cài là việc của đợt release.
- Không push (78 commit unpushed chờ maintainer), không bump version, không
  release — không nằm trong yêu cầu của wave này.

## Câu hỏi chưa giải quyết

- O2: maintainer có muốn chạy recipe `batch-test --install -n 2 --ids <cùng id>`
  trước khi publish không? (Lệnh đụng máy thật: cài app vào /Applications + đăng ký
  PlugInKit.)
- Push 78 commit unpushed lên origin giờ hay chờ?
- Có muốn thay bản app đang cài bằng Release build từ cây này không (như wave 3
  từng làm)?
- Trailer trong phần history đã push: giữ nguyên hay rewrite (force-push + tag)?
