# Tester — wave 8 verify-only, docs repair (lần 2)

- Ngày: 2026-12-13. Repo: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, HEAD `76a1e213`.
- Phạm vi: verify độc lập hai commit docs `8e4e2f25` (Developer, sweep 19 file theo drift của `tester-261213-2045-feature-sweep-verify.md`) và `76a1e213` (PM, re-anchor intro.md). Verify-only: không sửa code/docs, không commit, không push, không đụng dữ liệu thật, không GUI.
- Lần trước (delegate này) chết giữa chừng vì lỗi hạ tầng ReadError trước khi kịp ghi report; lần này chạy lại trọn bộ 7 AC trên working tree sạch.
- Sau toàn bộ lần chạy: `git status --porcelain` chỉ có file report này.

## Phương pháp

- Trích từng fence ```bash``` từ 29 file docs (23 `docs/features` + 6 `docs/user-guide`) bằng script Python, chạy bằng `bash -c` trong thư mục repo, ghi rc + stdout + stderr thật. Kỳ vọng (anchor dòng, count, key) ghi trong comment của từng block được so với output thật.
- Lần này **tất cả các block chạy thật**, kể cả 5 block có `xcodebuild test` hẹp (`about`, `advanced`, `agent-mode`, `language`, `setup`) và block `widget.md` (chứa sẵn `xcodegen generate` + `bash scripts/test.sh`) — không dùng shortcut đọc xcresult như lần trước.

## AC1 — 29 file docs, mọi block khớp kỳ vọng: ĐẠT

Tổng: **29 block bash** (mỗi file một block) + 1 fence `json` ở `language.md` (ví dụ schema copy, không phải block kiểm chứng — SKIP).

- **27 block rc=0, mọi neo/count/key khớp kỳ vọng ghi trong doc.** Kết quả chốt từng file:

| File | rc | Kết quả thật khớp kỳ vọng |
|---|---|---|
| README.md | 1 | Kỳ vọng: 21 thư mục `Sources/Features/`, 22 hàng bảng, 21 tài liệu link, plan 3.0 tồn tại; `ls Sources/Features/AgentChrome` **phải** fail → rc=1 là thiết kế. |
| about.md | 0 | 4 heading changelog `## 3.0.14-beta — 2026-12-09`; `resourceName` `:39-47` đúng bảng; `Executed 7 tests, with 0 failures` + `TEST SUCCEEDED`; counts 5/2. |
| advanced.md | 0 | `DebugLog.isAvailable = false` đúng; `Executed 4 tests, 0 failures`, `TEST SUCCEEDED`; count 4. |
| agent-mode.md | 0 | `AgentModeCoordinator.shared.start()` pin `# 270` ✓ (lần trước drift 240); dock marks đủ; 6 test pass. |
| animation.md | 0 | RouteRun 1 dòng `AgentChrome.swift:47`; 12 call site modifier đúng hết (`UserModeView:370,380,1619`, `HealthBanner:51`, `MainCards:165,213,357,394`, `PhaseStepper:196,198,202`, `ConversionQueueView:39,331`, `DropGlyph:45`, `IntroTourPages:43`, `IntroView:65`, `Theme:553`); `available` = 0; counts `5, 1, 3`. |
| batch-convert.md | 0 | Anchors `:67,:82,:250,:310,:367,:398,:428` khớp; keys đều 1 lần; gen-copy 588. |
| chrome-import.md | 0 | 9 browser `:6`; anchors `:15,:23,:42,:59,:272,:281,:297,:321` khớp (lần trước drift 298/322/270/279); keys đều 1. |
| compatibility-check.md | 0 | `run` trả `nil` có chủ ý; callers `:875,:925,:1041`; `verdict(fromReport` grep rỗng ✓; `blocking error(s)` `:69`; `CompatibilityNotice` `:89`. |
| extension-detail.md | 0 | Toàn bộ anchor khớp; keys removed/undo đủ, mỗi key 1 lần. |
| health.md | 1 | Mục 6 in `1` — đúng kỳ vọng mới (`.invalidSignature` đã có bản Việt tại `:350`); mục 7 grep cấm-khẳng-định-notarize rỗng → rc=1 là thiết kế. 15 file nhóm Health đủ; neo `34,136,233,364,426` khớp. |
| intro.md | 0 | `showIfDue` `:467`, `recordLaunchLineage` `:459`, `show()` `:482` (PM re-anchor `76a1e213`); `IntroTourPages` `:12/:57`; `goTo` `:234`; keys briefing 4 dòng `:1102,:1112,:1122,:1132`; counts 22/11; gen-copy 588. |
| keep-settings.md | 0 | Counts khớp; gen-copy 588; strings vi khớp (`:33`, `:232`). |
| language.md | 0 | Block bash: `LocalizationParityTests` + `PageScriptsDirectoryTests` chạy thật (`Executed 4 tests, 0 failures`), `TEST SUCCEEDED`. |
| main.md | 0 | 15 file Main; `StepBadge` `:343` (lần trước drift 334); 17 key mỗi key 1 lần; 6 phase; 6 case event; 12 key checklist. |
| migration.md | 0 | Anchors `:27,:77,:145,:228,:274` khớp; counts 7/8/2; copy keys `:612,:622` ✓; gen-copy 588. |
| resign.md | 0 | `SigningAccount` `:40,:283,:417` ✓; `ExtensionResignerTests` 22 test ✓ (lần trước 13); `SigningAccountTests` 30. |
| safari-alternatives.md | 0 | Keys đủ, mỗi key 1; count 60 khớp. |
| setup.md | 0 | Block chạy `xcodebuild test` thật (`ConvertReadinessTests` + `SetupFlowTests`), `TEST SUCCEEDED`, xcresult `Test-Vibeduck-2026.12.13_22-35-53-+0700.xcresult`. |
| shared.md | 0 | Vòng key in `đã kiểm các key`, không còn `THIEU`; submenu `menubar.menu.recent`; neo `33/185/322`, `174`, `15/42/93`, `249/253/256`, `18/55`; counts `8,7,16,8,42,13` ✓. |
| shortcuts.md | 0 | 9 anchor `47,50,86,107,181,220,252,266,267` ✓ (lần trước drift); `ConversionQueue.shared` trong perform; 5 test tên file. |
| sound.md | 0 | 5 tuple trong `gen-sounds.py` khớp (`suit-down, stamp, chime, error` + 1). |
| store-button.md | 0 | Block giờ chạy được (quote `Couldn't` đã escape, rc=0); caller `BulkActions.swift:512` ✓; copy `:67` khớp; gen-copy `ok (588 keys)` ✓. |
| widget.md | 0 | `xcodegen generate` không tạo diff; 2 appex tồn tại; `app-sandbox` và `com.apple.widgetkit-extension` khớp; `0 và 0` application-groups ✓; 17 test ✓; `test.sh` trong block pass (`all green`); 6 chuỗi vi ✓. |
| user-guide/README.md | 0 | `macOS: 15.0` khớp; engine path khớp; checklist emoji sạch. |
| user-guide/cai-dat-va-che-do.md | 0 | Vòng key `đã kiểm các key`, không còn key ma; intents `:47/:252/:267` khớp; gen-copy 588. |
| user-guide/cai-dat-va-lan-chay-dau.md | 0 | Keys đều 1 lần; gen-copy 588; link App Store `:43` khớp. |
| user-guide/convert-extension.md | 0 | `WorkspaceGrid` `:11/:225/:245` khớp; link docs khớp. |
| user-guide/hoi-dap-su-co.md | 0 | Vòng key `đã kiểm các key`; `XcodeStatus` `:195`; strings khớp (`:282`). |
| user-guide/suc-khoe-ky-lai-go-cai.md | 0 | `removed` set `:51`; vòng key sạch; gen-copy 588; pluginkit lines khớp. |

- Kết luận: **29/29 file ĐẠT** (27 rc=0 khớp, 2 rc=1 đúng thiết kế theo chính doc ghi).

## AC2 — `bash -n` các file bị đụng: ĐẠT

20 file bị đụng (19 của `8e4e2f25` + `intro.md` của `76a1e213`, nằm sẵn trong danh sách): `bash -n` trên mọi block bash → **20 block, 0 lỗi cú pháp**. Block `store-button.md` hỏng cú pháp lần trước giờ rc=0 cả `-n` lẫn chạy thật.

## AC3 — Hai caveat của Developer: ĐẠT

- **(a) `menubar.menu.recent` là key submenu thật**: tồn tại ở `Resources/Localization/copy/copy-sheets.json:838` và được dùng thật ở `Sources/Features/Shared/StatusItemController.swift:262` (`NSMenuItem(title: T("menubar.menu.recent")…`). Key ma: `grep -rn 'menubar\.menu\.deliveries\|menubar\.menu\.desc_deliveries' docs/` → **0 match** (các match còn lại chỉ nằm trong `plans/` — record lịch sử của các report cũ, không phải docs hiện hành).
- **(b) `verdict(fromReport:)`**: `grep -rn 'verdict(fromReport' Sources/ Tests/` → rc=1, **vắng mặt hoàn toàn**. `docs/features/compatibility-check.md:7` mô tả đúng: "Đường đọc verdict từ report JSON (`verdict(fromReport:)`) đã bị xoá khỏi code" và khẳng định vắng mặt; lệnh assert-absence trong block (mục 3, dòng `grep -rn "verdict(fromReport" Sources/ Tests/  # phải rỗng`) chạy ra rỗng như kỳ vọng.

## AC4 — Quét số key cũ: ĐẠT

`grep -rn '585\|472\|566' docs/` → **0 match**. Không còn số key cũ mang nghĩa assert hiện tại trong docs/ (các số lịch sử nằm trong report cũ ở `plans/reports/` là record, không bị đổi).

## AC5 — `gen-copy.py --check`: ĐẠT

```
ok copy tables match the JSON (588 keys)   — exit 0
```

## AC6 — Full suite: ĐẠT

`bash scripts/test.sh` chạy một lần độc lập (log thật `/tmp/wave8-verify/test-run.log`, bắt đầu 22:39:53 +0700):

- `Executed 1091 tests, with 0 failures (0 unexpected) in 45.896 (46.479) seconds` — đúng kỳ vọng 1091 / 0.
- `** TEST SUCCEEDED **`, script exit 0.
- Hậu kiểm all green: appcast writer ok, release dry run ok ("a dry run publishes nothing"), re-sign sweep ok, copy tables 588 keys ok, localization literals ok (108 `String(localized:)` / 373 vi keys; 443 `copy()` literal / 588 keys), batch test picker ok, kết thúc `all green`.
- Xcresult của lần chạy: `.build/test-dd/Logs/Test/Test-Vibeduck-2026.12.13_22-39-53-+0700.xcresult`.

## AC7 — Bức xạ hai commit: ĐẠT

- `git show --stat 8e4e2f25`: 20 file — 19 `docs/features/*.md` / `docs/user-guide/*.md` + `plans/reports/developer-261213-2204-wave8-docs.md` (report developer, đúng phạm vi cho phép). **Không** có `Sources/`, `Resources/`, `Tests/`.
- `git show --stat 76a1e213`: duy nhất `docs/features/intro.md` (+11/−11). **Không** có file nào ngoài docs.
- Commit message: `docs(features): realign verification blocks with current source` và `docs(features): re-anchor the intro verification lines` — conventional, thể mệnh lệnh, scope rõ; **không** có `Generated by Mistral Vibe`, **không** có `Co-Authored-By`.
- Không push: sau cả hai lượt verify, `git log --oneline -3` vẫn kết thúc ở `76a1e213` và working tree chỉ có file report này (chưa track).

## Kết luận từng AC

| AC | Kết quả |
|---|---|
| AC1 — 29 file docs block kiểm chứng | **PASS** (27 rc=0 khớp; README + health rc=1 đúng thiết kế; 1 fence json SKIP) |
| AC2 — `bash -n` file bị đụng | **PASS** (20/20, 0 lỗi) |
| AC3 — hai caveat Developer | **PASS** |
| AC4 — quét 585/472/566 trong docs/ | **PASS** (0 match) |
| AC5 — gen-copy 588 keys | **PASS** |
| AC6 — full suite 1091/0, exit 0 | **PASS** |
| AC7 — phạm vi commit + message + không push | **PASS** |

```text
Status: DONE
Summary: Cả 7 AC PASS — 29/29 file docs khớp block kiểm chứng (27 rc=0, 2 rc=1 đúng thiết kế), bash -n sạch 20 block, hai caveat Developer xác minh đúng bằng source thật, 0 số key cũ trong docs/, gen-copy 588 keys, full suite 1091 test / 0 failure / all green / exit 0, hai commit chỉ đụng docs + report developer với message conventional sạch và không push.
Concerns/Blockers: không có. Ghi chú: key ma `menubar.menu.deliveries`/`menubar.menu.desc_deliveries` vẫn được nhắc trong các report cũ dưới plans/ — đó là record lịch sử có chủ ý, không phải drift docs.
```
