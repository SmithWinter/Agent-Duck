# Developer — wave 8 (B): docs repair sweep

- Ngày: 2026-12-13. Repo: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, HEAD vào lúc bắt đầu `665e88b7`.
- Phạm vi: CHỈ sửa docs (`docs/features/*.md`, `docs/user-guide/*.md`) theo danh sách drift của `plans/reports/tester-261213-2045-feature-sweep-verify.md`. Không đụng `Sources/`, `Resources/`, `Tests/`, copy JSON, dữ liệu thật. Commit local, không push.
- Kết quả: 19 file docs sửa, mọi block kiểm chứng của 20 file liên quan (19 file đã sửa + `docs/features/main.md` xác minh không cần sửa) chạy lại đều khớp. `bash -n` 0 lỗi. `gen-copy --check` 588 keys. Full suite 1091 test / 0 failure, `all green`.

## 1. Bốn lệch nội dung — đã sửa

### 1.1 `docs/features/about.md` — neo heading changelog

Claim và lệnh block đổi từ `## 3.0.0 — 2026-11-26` sang heading thật của cả bốn file changelog. Output thật của block:

```
CHANGELOG.md:## 3.0.14-beta — 2026-12-09
CHANGELOG.vi.md:## 3.0.14-beta — 2026-12-09
CHANGELOG.agent.md:## 3.0.14-beta — 2026-12-09
CHANGELOG.agent.vi.md:## 3.0.14-beta — 2026-12-09
```

Số này khớp `MARKETING_VERSION` trong `project.yml`. Kèm theo: neo `SettingsView.swift:222` → `:236` (dòng thật của `resourceName`, in ra `39: static func resourceName…` trong cùng block).

### 1.2 `docs/features/health.md` — `.invalidSignature` đã có bản Việt

Câu "chưa có bản Việt" sai: `Resources/Localization/vi.lproj/Localizable.strings:350` đã dịch. Claim viết lại thành "đã có bản Việt", và mục 6 của block giờ kỳ vọng đúng hành vi hiện tại. Output thật:

```
1
```

Mục 7 (grep cấm khẳng định không notarize) in rỗng là đúng thiết kế, nên block kết thúc `rc=1` — đây là kết quả mong đợi, không phải lỗi. Các mục còn lại của cùng block khớp hết: neo monitor `34, 136, 233, 364, 426`, `InstallFolderWatcher:12`, `warningWindow:25`, `keptReports:41`, `ReportExcerpt 16/19/22`, `ReportEndpoint:17`, start `264` và `268`, số test `17, 22, 7, 30, 9, 10, 11`, vòng key không in `THIEU`.

Trong cùng file, bảng component được re-anchor: `HealthBanner:172`, `CertificateBanner:245`, status `:83`, `renewalResigned:93`, `notifyExpiryIfDue:137`, submit `:164`, `saveInstead:185`, và dialog `snoozeKey :8`, `remindLater :17`, `openXcode :28` (xác nhận bằng `grep -n` trên `CertificateExpiryDialog.swift`).

### 1.3 `docs/features/shared.md` + `docs/user-guide/cai-dat-va-che-do.md` — key submenu

Brief của PM nói nhóm key thật là `menubar.deliveries.*`. Kiểm lại source thì **không đúng hoàn toàn**: submenu "Chuyển đổi gần đây" dùng key `menubar.menu.recent`; các dòng con dùng `menubar.deliveries.empty` / `menubar.deliveries.update_failed`, còn `menubar.deliveries.more` chỉ thuộc phần thông báo. Key ma `menubar.menu.deliveries` bị bỏ khỏi cả hai file; trích dẫn giờ là `menubar.menu.recent` + các key con thật, kèm số item = 5 (`recentCount`).

Vòng key của hai file giờ không in `THIEU`, block in `đã kiểm các key`. Neo submenu: `StatusItemController 185/322`, `MenuBarMark:45-68`, `ExtensionListFilter:43`, `ExtensionRecovery 15/42/93/174/196-247`, `ExtensionResigner 133/323`, `BulkActions:67`, `Lifecycle:18`, `App.swift 249/253/256`.

### 1.4 `docs/features/store-button.md` — block hỏng cú pháp + caller chuyển chỗ

Dấu nháy trong `Couldn't` được escape lại; block chạy được (`bash -n rc=0`, `rc=0`) và in đúng dòng copy:

```
67:"Couldn't reinstall the Safari extension" = "Không thể cài lại extension Safari";
```

Caller `SafariExtensionReinstaller.reinstall` re-anchor từ `SettingsView:1037` sang `Sources/Features/Health/BulkActions.swift:512`:

```
512:            let failures = await SafariExtensionReinstaller.reinstall(appPath: Bundle.main.bundlePath)
```

Nút "Cài lại" trong Settings ghi `SettingsView:562`, nút trong danh sách ghi `BulkActions:508`. Kỳ vọng số key "472 keys" trong file đổi thành 588 (output thật: `ok copy tables match the JSON (588 keys)`).

## 2. Số key copy 588 (AC2)

Đã quét toàn `docs/features` + `docs/user-guide`: không còn chỗ nào assert 585, 472 hay 566. Hai chỗ cuối còn sót trong `docs/features/language.md` (một câu "Trạng thái hiện tại", một comment của block) đã đổi thành 588 và block chạy lại in `ok copy tables match the JSON (588 keys)`. Các số lịch sử trong trích report cũ không bị đổi.

## 3. Anchor/count sweep còn lại — 19 file

Mỗi file dưới đây đã được re-anchor theo output thật của chính block trong file (neo dòng, pin `# :N`, count test, count file). Bảng dưới là kết quả lần chạy tổng hợp cuối cùng trên working tree đã sửa:

| File | Block | `bash -n` | rc block |
|---|---|---|---|
| docs/features/about.md | 68 | 0 | 0 |
| docs/features/agent-mode.md | 93 | 0 | 0 |
| docs/features/animation.md | 61 | 0 | 0 |
| docs/features/chrome-import.md | 67 | 0 | 0 |
| docs/features/compatibility-check.md | 61 | 0 | 0 |
| docs/features/health.md | 176 | 0 | 1 (mục 7 phải rỗng) |
| docs/features/intro.md | 98 | 0 | 0 |
| docs/features/keep-settings.md | 73 | 0 | 0 |
| docs/features/language.md | 101 | 0 | 0 |
| docs/features/main.md | 142 | 0 | 0 |
| docs/features/migration.md | 65 | 0 | 0 |
| docs/features/resign.md | 124 | 0 | 0 |
| docs/features/safari-alternatives.md | 66 | 0 | 0 |
| docs/features/setup.md | 131 | 0 | 0 |
| docs/features/shared.md | 137 | 0 | 0 |
| docs/features/shortcuts.md | 56 | 0 | 0 |
| docs/features/store-button.md | 68 | 0 | 0 |
| docs/user-guide/cai-dat-va-che-do.md | 175 | 0 | 0 |
| docs/user-guide/convert-extension.md | 175 | 0 | 0 |
| docs/user-guide/hoi-dap-su-co.md | 164 | 0 | 0 |

`docs/features/main.md` và `docs/features/safari-alternatives.md` không nằm trong 18 file của lượt trước; kiểm theo danh sách tester thì `main.md` **không cần sửa** (tester ghi `StepBadge` phải là 334, nhưng source hiện tại là `343:struct StepBadge: View {` và doc đã ghi 343 — drift đó đã cũ), còn `safari-alternatives.md` sửa 14 chỗ:

- `OfficialVersionNotice.swift` lần lượt `:6, :37, :72, :105, :68, :146, :177` (banner, prompt, checkBeforeStoreInstall, checkBeforeLocalConvert, presentationDeadline, dropIfUnshown, sheet).
- `MainCards.swift` banner `:73` → `:96`; `ConverterViewModel` `userConvertWithOfficialCheck :308` → `:349`, gọi `checkBeforeLocalConvert :324` → `:367`.
- `ChromeImportView`: `trailingBadges :244` → `:246`, lookup `:247` → `:249`, điều kiện tick `:314` → `:313`; `askedChromeIds :50` → `:60`.

Output thật của block safari-alternatives sau khi sửa: 43 hàng bảng, 9 key mỗi key 1 lần, `6/37/68/72/105/146/177`, `96`, `367`, `66/76`, `249/313`, 60 comment (≥ 43).

Vài output đại diện khác:

```
# setup.md — template + ConvertReadiness
ok copy tables match the JSON (588 keys)
69:    static let templateAppName = "HostTemplate.app"
73:    static let templateVersionKey = "VDTemplateVersion"
76:    static let codesignPath = "/usr/bin/codesign"
84:                 codesignReady: isExecutable(codesignPath))
90:    static func check(resources: URL?, engine: URL?, codesign: URL) -> Snapshot {
12
12
** TEST SUCCEEDED **

# shortcuts.md — bốn intent, không phải hai
47:struct ConvertExtensionIntent: AppIntent {
252:struct ListConvertedExtensionsIntent: AppIntent {
267:    static var appShortcuts: [AppShortcut] {

# shared.md — submenu và count test
249:        MenuBarDiagnostics.start()
253:        if !TestHost.isRunning { StatusItemController.shared.install() }
256:        ActivationPolicy.start()
Tests/StatusItemMenuTests.swift:8
Tests/ExtensionListFilterTests.swift:13
```

## 4. Điểm phải nói rõ: `verdict(fromReport:)` không còn trong source

`docs/features/compatibility-check.md` trước đây mô tả ba đường hỏi, trong đó có `verdict(fromReport:)`. Hàm này đã bị xoá khỏi source (commit `12be9896`), nên tài liệu được viết lại thành **hai** đường hỏi và block mục 3 đổi thành phép khẳng định vắng mặt:

```
grep -rn "verdict(fromReport" Sources/ Tests/     # phải rỗng
```

Chạy thật: lệnh grep đó in rỗng (tự nó rc=1), block tổng thể vẫn `rc=0` vì các lệnh sau khớp. Neo còn lại: `995/1041/925/875`, `:59/:66`, `MainCards:89`, blocking error `:69`, bảng test 9 test (`:10`).

## 5. `shortcuts.md` — bốn intent, không phải hai

Phần mở đầu cũ nói "hai action"; source có bốn intent: `ConvertFromLinkIntent:104`, `ResignExtensionsIntent:178`, `ConvertExtensionIntent:47`, `ListConvertedExtensionsIntent:252`, cùng `appShortcuts:267`. Câu chữ và block sửa theo đúng bốn intent.

## 6. Kiểm chứng cuối

- `bash -n` trên mọi block bash của 19 file đã sửa: 0 lỗi (bảng mục 3).
- `python3 -I scripts/gen-copy.py --check`: `ok copy tables match the JSON (588 keys)`.
- `bash scripts/test.sh`: xanh, exit 0. Trích log:
  ```
  Test Suite 'All tests' passed at 2026-12-13 22:16:04.849.
  	 Executed 1091 tests, with 0 failures (0 unexpected) in 40.588 (40.976) seconds
  ** TEST SUCCEEDED **
  == appcast writer: ok
  == release dry run: ok: a dry run publishes nothing
  == re-sign refusal sweep: ok
  == copy tables: ok copy tables match the JSON (588 keys)
  == localization literals: scanned 108 String(localized:) literals in 150 files; 373 vi keys
                            scanned 443 copy() literals in 150 files; 588 copy keys
  == batch test picker: ok
  all green
  ```
- `git status` chỉ có `docs/` thay đổi; không có file lạ trong repo (công cụ chạy block đặt ở `/tmp`).

## 7. Acceptance criteria

- AC1 — ĐẠT. Bốn lệch nội dung sửa xong, claim và lệnh block khớp nhau và khớp source/copy thật như mục 1.
- AC2 — ĐẠT. Mọi chỗ assert số key copy trong `docs/features` + `docs/user-guide` là 588; không chỗ nào còn 585/472/566.
- AC3 — ĐẠT. 20/20 file có block kiểm chứng đã chạy lại; bảng mục 3 ghi rc thật.
- AC4 — ĐẠT. `bash -n` 0 lỗi trên toàn bộ block của file đã sửa.
- AC5 — ĐẠT. `gen-copy --check` = 588 keys.
- AC6 — ĐẠT. Full suite xanh, exit 0, 1091 test.
- AC7 — Commit local conventional, không trailer AI, không push.

## Câu hỏi chưa giải quyết

1. `docs/features/safari-alternatives.md` có anchor `Sources/Features/ChromeImport/ChromeImportView.swift245` trong câu văn — đã đổi thành `:246`, nhưng nếu giữ quy ước "số ngay sau tên file" thì nên thống nhất thành dạng `` `:246` `` như các file khác. Hiện để nguyên văn phong cũ để diff nhỏ.
2. `docs/features/main.md` từng bị tester ghi drift `StepBadge 324 → 334`, nhưng source hiện tại là 343 và doc đã đúng 343. Nếu muốn, lần sau nên ghi lại mốc commit của lần sweep để khỏi phải kiểm lại thủ công.

---

Status: DONE_WITH_CONCERNS
Summary: Sửa 19 file docs theo danh sách drift (gồm 4 lệch nội dung và toàn bộ anchor/count), mọi block kiểm chứng của 20 file chạy lại khớp, `bash -n` sạch, gen-copy 588 keys, full suite 1091 test xanh exit 0, commit local không push.
Concerns/Blockers: Brief của PM về nhóm key `menubar.deliveries.*` không đúng hoàn toàn — submenu thật dùng `menubar.menu.recent` (5 item) với dòng con `menubar.deliveries.*`, docs đã ghi theo source; ngoài ra `verdict(fromReport:)` trong `compatibility-check.md` đã bị xoá khỏi source nên tài liệu chuyển thành hai đường hỏi kèm phép khẳng định vắng mặt.
