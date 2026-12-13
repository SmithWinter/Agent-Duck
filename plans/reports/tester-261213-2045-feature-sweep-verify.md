# Tester — feature sweep verify-only (wave 6)

- Ngày: 2026-12-13. Repo: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, HEAD `34e0ffd1`.
- Phạm vi: chạy lại từng block kiểm chứng trong 23 file `docs/features/*.md` + 6 file `docs/user-guide/*.md`, rồi `gen-copy --check` và full suite. Verify-only: không sửa code/docs, không commit, không push, không đụng dữ liệu thật, không chạy GUI.
- Sau toàn bộ lần chạy: `git status --porcelain` sạch — không có thay đổi nào trên working tree.

## Phương pháp và ghi chú

- Block được trích tự động từ fence ``` trong từng file, chạy bằng `bash -c` trong thư mục repo, ghi rc + stdout + stderr thật. Kỳ vọng (số anchor dòng, count, key) trong comment của từng block được so với output thật, gồm cả pin cùng dòng (`grep … # :324`) và pin ở comment sau lệnh.
- **Các lệnh `xcodebuild` hẹp trong 5 block (`about`, `advanced`, `agent-mode`, `language` b2, `setup`) KHÔNG chạy lại** — thay bằng đọc kết quả của run full-suite gần nhất: `.build/test-dd/Logs/Test/Test-Vibeduck-2026.12.13_20-35-08-+0700.xcresult` (1078 passed / 0 failed). Bảy class test được block trích tên (`ChangelogSourceTests`, `ChangelogBundleTests`, `PageScriptsDirectoryTests`, `RevealMotionTests`, `LocalizationParityTests`, `ConvertReadinessTests`, `SetupFlowTests`) đều hiện diện và `Passed` trong xcresult đó.
- Block `widget.md` chứa sẵn `xcodegen generate` + `bash scripts/test.sh`: cả hai đã chạy thật trong block. `xcodegen generate` không tạo diff (`git status` sạch sau đó — `project.yml` không đổi). `scripts/test.sh` trong block pass, và còn được chạy lần độc lập riêng ở bước 3 dưới.
- Block `language.md` #1 **không phải block bash** — nó là ví dụ schema copy (fence `json`). Ghi SKIP, không tính fail.
- Block `store-button.md` **lỗi cú pháp bash ngay trong tài liệu** (quote không đóng quanh `Couldn't`) nên cả block không chạy được như đã viết; nội dung được kiểm lại lệnh-từng-lệnh (xem bảng).

## Kết quả step 2 — `python3 -I scripts/gen-copy.py --check`

```
ok copy tables match the JSON (585 keys)   — exit 0
```
ĐẠT (đúng kỳ vọng 585 keys).

## Kết quả step 3 — `bash scripts/test.sh` (full suite)

- Script chạy đủ 4 bước, kết thúc `all green`, các hậu kiểm đều `ok`: appcast writer, release dry run, copy tables (585 keys), localization literals (108 `String(localized:)` / 373 vi keys; 441 `copy()` literal), batch test picker.
- xcresult của chính lần chạy này (`Test-Vibeduck-2026.12.13_20-53-01-+0700.xcresult`): **result Passed — 1078 passed, 0 failed, 0 skipped**. Đúng kỳ vọng 1078 test / 0 failure. ĐẠT.

## Bảng 29 file — kết quả từng block

### docs/features/ (23 file)

| File | Block | Kết quả | Ghi chú / lệnh lệch (output thật) |
|---|---|---|---|
| README.md | 1 | ĐẠT | rc=1 là kỳ vọng (`ls Sources/Features/AgentChrome` phải không tồn tại). 21 thư mục, 22 hàng bảng, 21 tài liệu link, plan 3.0 tồn tại. |
| about.md | 1 | LỆCH | Kỳ vọng heading changelog `## 3.0.0 — 2026-11-26` ở cả 4 file, thực tế cả 4 là `## 3.0.14-beta — 2026-12-09`. Phần còn lại ĐẠT (4 file + 4 dòng `CHANGELOG` trong `project.yml`, `resourceName` đúng, 7 test pass — đọc từ xcresult 20:35). |
| advanced.md | 1 | ĐẠT | `DebugLog.isAvailable = false` đúng (đang tắt); `PageScriptsDirectoryTests` pass (xcresult). |
| agent-mode.md | 1 | ĐẠT* | Timeline đúng (landing 2.16, suitDownEnd 1.90, crossfade 0.15); dock marks có trong bundle; `RevealMotionTests` pass (xcresult). Anchor lệch: `AgentModeCoordinator.shared.start()` pin `# 240` → thực tế `270:` trong `App.swift` (bảng doc còn ghi `App.swift242` — thiếu dấu `:`). |
| animation.md | 1 | ĐẠT* | `RouteRun` đúng 1 dòng `AgentChrome.swift:47` ✓. Drift call-site: Pulse pin `HealthBanner:51`/`AgentChrome:66` → thực tế `UserModeView.swift:370,380,…`; helper MainMotion pin `MainCards:109,189,221`/`PhaseStepper:200,204` → thực tế `MainCards:213`, `SettingsView:550`, `ConversionQueueView:348,…`; count Reduce Motion pin `4, 1, 2` → thực tế `5, 1, 3`. |
| batch-convert.md | 1 | ĐẠT | Anchor `:67,:82,:250,:310,:367,:398,:428` khớp hết; `accept` `:26`/`:34` ✓; `UserModeView` không gọi `start` trực tiếp ✓. |
| chrome-import.md | 1 | ĐẠT* | 4/8 anchor khớp (`:15,:23,:42,:59`); drift: `:298,:322,:270,:279` → thực tế `272,281,297,321`. Browser list `:74,:80,:88,:103` ✓. |
| compatibility-check.md | 1 | ĐẠT* | `refusal`/`verdict`/`run` hiện diện; drift: `"blocking error(s)"` pin `:89` → `:69`; `CompatibilityNotice` trong `MainCards` pin `:66` → `:89`. |
| extension-detail.md | 1 | ĐẠT | Toàn bộ anchor khớp (`:7,:156,:293,:300`; `:9,:25,:82,:87`; `:406,:425,:440,:488`; callers `152,161,1133` / `1058,1065,1069`); keys uninstall/undo đủ. |
| health.md | 1 | LỆCH | Mục 6 FAIL: `grep -c "no longer matches the app" vi.lproj/Localizable.strings` kỳ vọng `0`, thực tế **1** (`:350` — `.invalidSignature` giờ đã có bản Việt). Anchors khác khớp hết (34,136,223,354,416; counts test 16,22,7,30,9,10,11). |
| intro.md | 1 | ĐẠT | Anchors `:33,:36,:46,:56,:70` ✓; counts 22/11 ✓; keys đủ. |
| keep-settings.md | 1 | ĐẠT* | Drift: `pendingSettingsCarry = SettingsCarry` không còn ở `App.swift:424` (chỉ còn `ConversionQueue.swift:416`); `:53→56`, `:373→419`, `:562→592`, `:34→33`; `SeedScriptBuilderTests` 12→13. Counts khác khớp (16,16,4,23,7). |
| language.md | 1 | SKIP | Không phải block bash — ví dụ schema copy (fence `json`). |
| language.md | 2 | ĐẠT | `LocalizationParityTests` pass (xcresult); `InfoPlist.strings`/`Localizable.strings` tồn tại; excludes đúng. |
| main.md | 1 | ĐẠT* | 6 phase khớp `track`; keys tồn tại đúng 1 lần; checklist 12 key ✓. Drift: `StepBadge` pin `Components.swift:324` → `:334`. |
| migration.md | 1 | ĐẠT* | Anchors `:27,:77,:145,:228,:274` ✓; counts 7/8 ✓, 2 ✓. Drift: `LegacyMigration.run()` `App.swift:175→:202`; `MigrationSection` `:32→:36`; copy.json `:602→:612`, `:612→:622`. |
| resign.md | 1 | ĐẠT* | `SigningAccount` `:40,:283,:417` ✓. Drift `ExtensionResigner.swift`: pin `10,11,52,83,90,282,336,433` → thực tế `10,11,59,116,123,317,565,682`; `sandboxEnabled` `184→217`; `resign(` `277→281`; script pin `SANDBOX_KEY :25` → `:30`; `ExtensionResignerTests` 13→**22**. |
| safari-alternatives.md | 1 | ĐẠT* | Keys đủ. Drift anchors: pin `:6,:35,:62,:95,:58,:131,:162` → `6,37,68,105,72,146,177`; `OfficialVersionBanner` `:73→:96`; `checkBeforeLocalConvert` `:324→:367`. |
| setup.md | 1 | ĐẠT* | Phần lớn anchor khớp chính xác (`:13,:113,:123,:135,:153`; `:126`/`:37`; `:352,:452,:462`; `:69,:73,:76`); drift nhỏ `:90→:84` (codesignReady). `ConvertReadinessTests`+`SetupFlowTests` (24 test) pass — đọc từ xcresult 20:35. |
| shared.md | 1 | LỆCH | Key ma: `menubar.menu.deliveries` **không tồn tại** trong `copy/`, `Sources/`, lẫn `.strings` (block in `THIEU menubar.menu.deliveries`); submenu thực tế dùng nhóm `menubar.deliveries.*`. Drift anchors: `32→33, 85→185, 184→322`; `isNative` `100→133`, `288→323`; `222,226,229→249,253,256`; `convertedBundleIDPrefixes 78→174`; kỳ vọng count test `22, 7` không khớp thực tế (`8,7,16,8,42,13` cho 6 file). |
| shortcuts.md | 1 | ĐẠT* | Cấu trúc đúng (2 intent, `AppShortcutsProvider`, guard busy). Drift anchors: pin `12,79,93,65,94,15` → thực tế `47,50,86,107,181,220,252,266,267`. |
| sound.md | 1 | ĐẠT | 5 cue ↔ 5 file `.caf` ✓; 5 tuple trong `gen-sounds.py` khớp ✓. |
| store-button.md | 1 | LỆCH | Block bash lỗi cú pháp trong doc: `grep -n '"Couldn't reinstall…'` — quote không đóng → `bash: syntax error near unexpected token '('` (rc=2, cả block không chạy). Kiểm lại từng lệnh: anchors drift `:119→146`, `:244/:247→264/267`, `:362→642`, `:68→67`, `:95→96`; **caller `SafariExtensionReinstaller.reinstall` không còn ở `SettingsView:1037` — chuyển sang `BulkActions.swift:512`**; kỳ vọng comment "472 keys" stale (thực tế 585). |
| widget.md | 1 | ĐẠT | `xcodegen generate` chạy không tạo diff; appex tồn tại (`VibeduckExtension.appex`, `VibeduckWidget.appex`), sandbox + `com.apple.widgetkit-extension` ✓; 17 test ✓; 6 chuỗi vi ✓; `scripts/test.sh` trong block pass. |

### docs/user-guide/ (6 file)

| File | Block | Kết quả | Ghi chú / lệnh lệch (output thật) |
|---|---|---|---|
| README.md | 1 | ĐẠT | Links đúng hết ("mọi liên kết đều đúng"), deployment 15.0, engine path ✓, "sạch, không emoji" ✓. |
| cai-dat-va-che-do.md | 1 | LỆCH | Key ma: `THIẾU: menubar.menu.deliveries` (không tồn tại trong copy/ — giống shared.md). Drift: `isAvailable` pin `:65` → `:78`. Còn lại ĐẠT (phím tắt ⌘O/⇧⌘I, 2 intent, gen-copy 585). |
| cai-dat-va-lan-chay-dau.md | 1 | ĐẠT | Marker migrate folder cũ→mới ✓; link `macappstore://…xcode` ✓; gen-copy 585 ✓. |
| convert-extension.md | 1 | ĐẠT* | Sheet không còn ✓ (count 0); keys đủ; gen-copy 585 ✓. Drift: `handleDrop` `727→827,893`; `pickInput` `943→1044`; `reports` `188→228`; `showsWorkspaceGrid` `204→225,245`. |
| hoi-dap-su-co.md | 1 | ĐẠT* | `XcodeStatus` enum `:195` ✓; bản dịch `"This extension won't work in Safari"` có mặt ✓. Drift: `SUFeedURL` `project.yml:98→:100`; `sources` `ExtensionUpdater:115→:134`. |
| suc-khoe-ky-lai-go-cai.md | 1 | ĐẠT | Toàn bộ anchor khớp (`:305,:345,:390,:508`; `recoverMoved :332`; `removed :51`; pluginkit `-r`/`-a` `:41-42`); keys đủ; gen-copy 585 ✓. |

## Tổng hợp — feature nào lệch hợp đồng (xếp theo mức độ)

1. **LỆCH — about.md (changelog)**: doc neo heading changelog ở `3.0.0 — 2026-11-26`; thực tế cả 4 file đang `3.0.14-beta — 2026-12-09`. Lệnh fail: `grep -m1 '^## ' CHANGELOG*.md` ≠ kỳ vọng.
2. **LỆCH — health.md (mục localization)**: doc khẳng định `.invalidSignature` "chưa có bản Việt"; thực tế đã có bản dịch tại `vi.lproj/Localizable.strings:350`. Lệnh fail: `grep -c "no longer matches the app" …` → 1 (kỳ vọng 0).
3. **LỆCH — shared.md + cai-dat-va-che-do.md (key ma)**: cả hai trích `menubar.menu.deliveries` như copy key của submenu "Extension đã chuyển đổi", nhưng key không tồn tại trong `copy/`, `Sources/`, lẫn `.strings`. Lệnh fail: vòng `grep -rq "\"$k\":"` in `THIẾU/THIEU menubar.menu.deliveries`.
4. **LỆCH — store-button.md (block hỏng + caller chuyển chỗ)**: block bash không chạy được do quote `Couldn't` không escape; caller `SafariExtensionReinstaller.reinstall` không còn ở `SettingsView:1037` (giờ ở `BulkActions.swift:512`); kỳ vọng comment "472 keys" stale (thực tế 585).
5. **ĐẠT* — drift anchor dòng/count (cấu trúc còn đúng, cần re-anchor)**: `resign.md`, `shortcuts.md`, `shared.md` (anchors), `keep-settings.md`, `animation.md`, `chrome-import.md`, `compatibility-check.md`, `main.md`, `migration.md`, `setup.md` (1 anchor), `agent-mode.md` (1 anchor), `convert-extension.md`, `hoi-dap-su-co.md`.

## Residual

- 5 block `xcodebuild` hẹp không chạy lại — bằng chứng là đọc xcresult full-suite (20:35 và 20:53), không phải chạy hẹp độc lập như doc mô tả (kể cả chú ý truyền `PRODUCT_BUNDLE_IDENTIFIER` testhost khi app đang cài — không áp dụng vì không chạy hẹp).
- Block `widget.md` đã tự chạy `xcodegen generate` + `scripts/test.sh` (không tạo diff git; kết quả pass) — ghi rõ vì đây là lệnh duy nhất trong sweep có khả năng ghi workspace.
- Không chạy GUI, không đụng dữ liệu thật (history, extension đã cài, `/Applications`, profile browser) — không block nào trong 29 file yêu cầu các thao tác đó, nên không có SKIP vì lý do an toàn ngoài `language.md` b1 (không phải block bash).
- Việc so pin tự động tập trung vào kỳ vọng tường minh (số dòng, count, key); kỳ vọng dạng văn xuôi thuần (mô tả UX) không kiểm được bằng lệnh và nằm ngoài phạm vi sweep này.

## Câu hỏi chưa giải quyết

1. `menubar.menu.deliveries`: sửa docs trỏ về nhóm key `menubar.deliveries.*` đang dùng thật, hay thêm key mới vào copy? (quyết định PM — hiện submenu dùng `menubar.deliveries.empty/more/update_failed`.)
2. `about.md`: kỳ vọng heading changelog nên neo "heading mới nhất = version hiện tại trong `project.yml`" thay vì pin cứng `3.0.0` để không stale lại ở lần bump tiếp theo?
3. `store-button.md`: sửa block (escape quote `Couldn't`) và re-anchor caller sang `BulkActions.swift:512` — xác nhận PM có muốn kèm re-anchor các drift mục 5 trong cùng một đợt sửa docs?

---

Status: DONE_WITH_CONCERNS
Summary: 29/29 file docs đã chạy block kiểm chứng; full suite 1078/0 xanh, gen-copy 585 keys xanh; 3 lệch nội dung thật (heading changelog stale, key ma `menubar.menu.deliveries` ở 2 file, block store-button hỏng cú pháp + caller đã chuyển chỗ) và drift anchor dòng phổ biến ở ~13 file còn lại.
Concerns/Blockers: các lệch nêu trên đều ở tầng docs (anchor/kỳ vọng stale), không có lệch hành vi code nào được phát hiện.
