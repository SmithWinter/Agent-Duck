# Designer Audit Pre-Publish (`3.0.17` / Wave 13)

- **Ngày:** 2026-12-14 14:18 (Asia/Saigon)
- **Vai trò:** Designer — **READ-ONLY tuyệt đối** với code, changelog, localization và git (chỉ đọc, grep, chạy `gen-copy.py --check` và xuất report).
- **Mốc kiểm tra:** `HEAD` `95285122` (`main`, `tag: v3.0.17`, `origin/main`).
- **Chuỗi bằng chứng đối chiếu:** [developer-261214-1233-wave13-fix.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-1233-wave13-fix.md), [developer-261214-1236-rename.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-1236-rename.md), [designer-261214-1254-wave13-audit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-1254-wave13-audit.md), [tester-261214-1355-wave13-verify.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/tester-261214-1355-wave13-verify.md), [qc-261214-1400-wave13.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/qc-261214-1400-wave13.md).

---

## Tóm tắt verdict từng vùng

| # | Vùng audit | Verdict | Tóm tắt |
|---|---|---|---|
| 1 | Section `## 3.0.17 — 2026-12-14` trong 4 file `CHANGELOG*.md` | **MINOR** | Nội dung khớp 9/9 fix thật, đúng giọng 4 biến thể, không `notarize`, không overclaim, cảnh báo Safari re-enable và 3 bullet rename rõ ràng. Phát hiện 1 typo thiếu chữ ở `CHANGELOG.agent.vi.md:16` (`"đeo phù"` → `"đeo phù hiệu"`), nhãn `"Convert Again"` chưa khớp bản địa hoá ở VI/Agent, và lưu ý khớp heading với `scripts/release.sh` khi chốt kênh beta/version. |
| 2 | Nhãn nút chứng chỉ `cert.expired.action.renew` (`5f6b1a43`) | **PASS** | `"Renew"` / `"Gia hạn"` (agent: `"Renew the Certificate"` / `"Gia hạn chứng chỉ"`) đúng mục đích cho cả hai nhánh (mở Xcode hoặc App Store), đồng bộ 4 bảng `.strings` (597 keys), không mâu thuẫn với `CertificateExpiryDialog` hay `CertificateBanner`. |
| 3 | Bề mặt publish-facing còn lại (`appcast*.xml`, localization, display names) | **PASS** | `appcast-beta.xml` dùng `"Agent Duck Beta Changelog"`; 0 chuỗi `"Vibeduck"` user-facing sót trong `Resources/Localization/`, `Extension/_locales/`, `project.yml` (`APP_DISPLAY_NAME` = `"Agent Duck"`). Ghi chú `appcast.xml:4` (`"Vibeduck Changelog"`) ngoài phạm vi kênh beta. |

**Verdict tổng thể: `SHIP WITH FIXES`**
*(Không có lỗi kiến trúc hay blocker chức năng; chỉ cần vá typo `"đeo phù hiệu"` ở `CHANGELOG.agent.vi.md:16` — và nếu user chốt phát hành qua kênh `--beta` như các bản `3.x` trước, cập nhật heading `## <version>` ở cả 4 CHANGELOG khớp `MARKETING_VERSION` mới trước khi chạy `scripts/release.sh`.)*

---

## Chi tiết từng vùng

### 1. Audit section `## 3.0.17 — 2026-12-14` trong cả 4 file CHANGELOG — **MINOR**

Tệp kiểm tra:
- [CHANGELOG.md](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.md#L5-L23) (Standard EN)
- [CHANGELOG.vi.md](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.vi.md#L5-L23) (Standard VI)
- [CHANGELOG.agent.md](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.agent.md#L5-L23) (Agent EN)
- [CHANGELOG.agent.vi.md](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.agent.vi.md#L5-L23) (Agent VI)

#### 1.1. Giọng văn từng biến thể & format
- **Standard EN (`CHANGELOG.md`)**: Ngắn gọn, chủ động, thuật ngữ đồng nhất với `3.0.16`/`3.0.15` (`folder`, `dossier`, `Settings`, `VoiceOver`).
- **Standard VI (`CHANGELOG.vi.md`)**: Tự nhiên, giữ thuật ngữ quen thuộc (`app`, `extension`, `preference`, `dossier`, `Settings`, `VoiceOver`).
- **Agent EN (`CHANGELOG.agent.md`)**: Đúng thế giới quan đặc vụ/kho bãi (`crate`, `label-art`, `bay`, `store front`, `operator`, `control`, `post`, `on the floor`, `back office`, `dossier`, `first-shift briefing`, `line`, `roster`, `callsign`, `quartermaster`, `locker`).
- **Agent VI (`CHANGELOG.agent.vi.md`)**: Đúng cặp thuật ngữ (`crate`, `tranh dán`, `kho riêng`, `mặt bằng store`, `người trực`, `cú điều khiển`, `trạm`, `phòng sau`, `dossier`, `briefing ca đầu`, `bảng phân ca`, `danh hiệu gọi`, `thùng`, `quản kho`, `tủ đồ`, `crate của trạm`).

#### 1.2. Đối chiếu từng bullet `Fixed` / `Sửa` với commit thật (Wave 13)

| # | Bullet trong `3.0.17` | Commit ghi trong log | Đối chiếu code thực tế | Kết luận |
|---|---|---|---|---|
| 1 | Icon không thể trỏ ra ngoài thư mục riêng | `010722f5` | `HostTemplate.largestIcon` đi qua `ReferencedPaths.normalise`, collapse `..` và trả `nil` khi vượt root | Khớp, không overclaim |
| 2 | Script chứa NUL byte không lọt parse-check | `5642042c` | `ParseCheck.checkScript` (`ParseCheck.swift:61-64`) tìm `0x00` trên toàn `source.utf8` và trả `.failed(offset:message:)` trước khi đưa vào JSC | Khớp, không overclaim |
| 3 | Store page không repaint lặp trong lúc convert | `a60c8aff` | `renderProgress` (`content.js:554,557,558`) guard `!==` cho `.vd-title`, `.vd-sub`, `sub.title` (không claim có JS test) | Khớp, không overclaim |
| 4 | Gửi lỗi giữ đủ title, description, stats từ cả form & thẻ lỗi; path chọn được + VoiceOver đọc | `ca82ec81`, `8d72fa83`, `1122955e` | `FeedbackSheet.saveInstead` & `UserModeView.sendReport` đều qua `ReportStore.text(...)`; cả hai đặt path dưới nút với `.textSelection(.enabled)`, riêng `FeedbackSheet` gọi `Announcer.say(problem)` | Khớp (nhánh VoiceOver gọi `Announcer.say` ở `FeedbackSheet`) |
| 5 | Nút Renew chứng chỉ mở App Store khi thiếu Xcode + đổi nhãn | `f6c8485b`, `5f6b1a43` | `CertificateExpiryDialog.openXcodeDestination` rẽ `.app(url)` / `.installPage` (`openXcodeInstall()`); `cert.expired.action.renew` đổi sang nhãn theo mục đích | Khớp |
| 6 | "Convert Again" dim khi conversion đang chạy | `fcbfaead` | `UserModeView:1652-1653` thêm `\|\| !vm.canStartNewFlow` (khớp `reconvert`) | Khớp, không overclaim |
| 7 | First-run briefing chờ sheet import đóng | `a96d2e77` | `SetupFlow.importClosed()` kích hoạt qua `onDismiss` của sheet import trong `App.swift` | Khớp |
| 8 | Store download bị treo không giữ app bận cả tuần, nút dừng tới được | `818b8b91` | `ExtensionDownload.configuration()` (60s/300s thay `URLSession.shared` 7 ngày) + `Task.checkCancellation()` + `downloadTask.cancel()` | Khớp |
| 9 | Lỗi ghi cục bộ không đẩy lịch kiểm tra ra 1 tuần | `818b8b91` | `DownloadFailure` tách `.local` khỏi `.store`; chỉ `.store` gọi `stampUpdateCheck` | Khớp |

#### 1.3. Kiểm tra an toàn & `Changed` / `Thay đổi`
- **Không có chữ `notarize`:** `rg -n -i "notariz" CHANGELOG*.md` trả về 0 hit trong phần `## 3.0.17` của cả 4 file (các hit duy nhất nằm ở dòng 347/351 của release cũ, ghi *"Notarization is still not done"*).
- **Cảnh báo Safari re-enable (bullet 4 mục Changed):** Còn nguyên ở cả 4 file và giữ văn phong hedged chuẩn:
  - `md`: *"may list"*, *"may need setting up again"*
  - `vi`: *"có thể hiển thị"*, *"có thể phải thiết lập lại"*
  - `agent.md`: *"may log"*, *"may need packing in again"*
  - `agent.vi`: *"có thể ghi crate của trạm đang tắt"*, *"có thể phải xếp lại"* — đã tách bạch *"crate của trạm"* khỏi *"thùng"* (extension đã chuyển đổi).
- **Ba bullet rename cho người dùng cũ:** Nêu đủ và rõ ràng: (1) bundle id mới `com.smithwinter.agentduck` cho app/appex/widget; (2) bản chuyển mới mang tiền tố `com.agentduck.<extension>`, extension đã chuyển trước giữ nguyên id cũ và vẫn được danh sách nhận ra; (3) preference từ id cũ mang sang một lần ở lần chạy đầu và giữ nguyên thay đổi sau đó.

#### 1.4. Các điểm MINOR cần lưu ý ở Vùng 1
1. **Typo thiếu chữ ở [CHANGELOG.agent.vi.md:16](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.agent.vi.md#L16):**
   - Hiện tại: `...thay vì đeo phù "không tới store", và bảng phân ca giữ đúng.`
   - Đề xuất sửa: `...thay vì đeo phù hiệu "không tới store", và bảng phân ca giữ đúng.`
2. **Tên nút `"Convert Again"` ở 3 bản không phải Standard EN ([CHANGELOG.vi.md:13](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.vi.md#L13), [CHANGELOG.agent.md:13](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.agent.md#L13), [CHANGELOG.agent.vi.md:13](/Users/merlindumbledore/Projects/Vibeduck/CHANGELOG.agent.vi.md#L13)):**
   - UI thực tế theo [copy-main.json:502-511](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-main.json#L502-L511) hiển thị `"Chuyển đổi lại"` (`vi`), `"Smuggle It Again"` (`agent.en`), và `"Tuồn lại chuyến này"` (`agent.vi`). Nếu muốn người dùng tìm đúng dòng menu trong ngôn ngữ/chế độ họ đang bật, có thể cân nhắc dùng đúng nhãn từng biến thể (không chặn ship nếu giữ nguyên theo thói quen trích tên lệnh gốc tiếng Anh như một số bản cũ).
3. **Điều kiện heading với [scripts/release.sh](/Users/merlindumbledore/Projects/Vibeduck/scripts/release.sh#L448-L465):**
   - Hiện cả 4 file đều dùng heading `## 3.0.17 — 2026-12-14`, khớp `MARKETING_VERSION: "3.0.17"` trong [project.yml:20](/Users/merlindumbledore/Projects/Vibeduck/project.yml#L20), nhưng `tag v3.0.17` đã tồn tại ở `95285122`.
   - Khi chạy `scripts/release.sh` với kênh `--beta` (bắt buộc `-beta`, ví dụ `3.0.18-beta` hoặc `3.0.17-beta`) — hoặc bất kỳ số phiên bản nào khác — `preflight()` kiểm `^## <VERSION>` trong **cả 4** file CHANGELOG (và `ChangelogBundleTests` kiểm khớp `CFBundleShortVersionString`). Cần đổi heading của section này (hoặc thêm heading tương ứng) khớp đúng version được chốt trước khi chạy `release.sh`.

---

### 2. Audit nhãn nút chứng chỉ cuối cùng (`cert.expired.action.renew`) — **PASS**

- **Giá trị thực tế** tại [copy.json:1252-1261](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json#L1252-L1261) và 4 bảng `.strings` (`python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (597 keys)`):
  - `standard.en`: `"Renew"`
  - `standard.vi`: `"Gia hạn"`
  - `agent.en`: `"Renew the Certificate"`
  - `agent.vi`: `"Gia hạn chứng chỉ"`
- **Tính chính xác theo cả hai đích mở** ([CertificateExpiryDialog.swift:26-57](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift#L26-L57)):
  - Nhánh `.app(URL)`: mở `Xcode.app` đã cài để người dùng vào màn hình tài khoản gia hạn chứng chỉ.
  - Nhánh `.installPage`: gọi `ConverterViewModel.shared.openXcodeInstall()` mở trang Xcode trên Mac App Store (khi máy không có `Xcode.app`).
  - Nhãn mới đặt tên theo **mục đích hành động** (`Renew` / `Gia hạn`), nên không còn tạo kỳ vọng sai kiểu "Open Xcode" khi nút dẫn tới App Store để cài Xcode phục vụ việc gia hạn.
- **Đối chiếu câu chữ xung quanh:**
  - [CertificateExpiryDialog.swift:78-116](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift#L78-L116): `cert.expiry.headline_*` nêu hạn chứng chỉ; `cert.expiry.description` / `cert.expiry.description_expired` ([copy-settings.json:332-350](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L332-L350)) giải thích *"Renew it in Xcode..."* / *"Hãy gia hạn trong Xcode..."* kèm đường dẫn thao tác trong box `cert.expiry.path`. Nhãn nút `"Renew"` / `"Gia hạn"` nối tiếp trực tiếp động từ hướng dẫn ở đoạn mô tả và đối xứng với nút phụ `"Remind Me Later"` / `"Nhắc lại sau"` (`"Later"` / `"Để sau"`).
  - [HealthBanner.swift:282-314](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L282-L314): `CertificateBanner` cho trạng thái `.expiring` và `.expired` dùng chung `cert.expiry.*` và `cert.expired.action.renew` trên nút `.raycastTertiary` `.fixedSize()`, không gây tràn hay mâu thuẫn với trạng thái `.renewed` (dùng nút `"Re-sign All"`).
  - *Ghi chú nhỏ không chặn:* `openXcodeButton` chưa gắn `.accessibilityHint` động trước khi bấm cho trường hợp thiếu Xcode — chấp nhận giữ backlog như đã nêu ở wave 13.

---

### 3. Rà nhanh bề mặt publish-facing còn lại — **PASS**

- **Appcast feeds:**
  - [appcast-beta.xml:4](/Users/merlindumbledore/Projects/Vibeduck/appcast-beta.xml#L4): `<title>Agent Duck Beta Changelog</title>` — đúng tên app.
  - [appcast.xml:4](/Users/merlindumbledore/Projects/Vibeduck/appcast.xml#L4): `<title>Vibeduck Changelog</title>` — nằm ở feed chính thức cũ (dừng ở `3.0.2`), không bị `--beta` chạm vào. Ghi chú: nếu sau này phát hành bản chính thức qua `appcast.xml`, nên đổi title này sang `Agent Duck Changelog`.
- **Localization & Bundle display metadata:**
  - `rg -n -i "vibeduck" Resources/Localization/`: **0 hit** trong toàn bộ `copy/*.json`, `Copy.strings`, `CopyAgent.strings`, `Localizable.strings`, và `InfoPlist.strings` (cả `en.lproj` lẫn `vi.lproj` đều dùng `"Agent Duck"`).
  - [project.yml](/Users/merlindumbledore/Projects/Vibeduck/project.yml#L113-L139): `APP_DISPLAY_NAME` cho app, Safari extension và widget đều là `"Agent Duck"` (`"Agent Duck Dev"` cho cấu hình `Dev`); `NSHumanReadableCopyright` = `"Copyright © 2026 Agent Duck."`; `NSAppDataUsageDescription` dùng `"Agent Duck"`.
  - [Extension/Resources/_locales/en/messages.json](/Users/merlindumbledore/Projects/Vibeduck/Extension/Resources/_locales/en/messages.json) và [Extension/Resources/_locales/vi/messages.json](/Users/merlindumbledore/Projects/Vibeduck/Extension/Resources/_locales/vi/messages.json): toàn bộ chuỗi hiển thị cho người dùng đều dùng `"Agent Duck"` (chỉ giữ key JSON nội bộ `contactingVibeduck`).
- **Source UI literals:** Rà chuỗi literal trong `Sources/` chỉ còn tham chiếu kỹ thuật/URL/legacy không hiển thị UI (`SmithWinter/Vibeduck-releases`, URL scheme `vibeduck://`, `vibeduck-engine`, `AppPaths` / `LegacyMigration`, `SeedScriptBuilder.seedMarker`, `DispatchQueue` label). Không phát hiện chuỗi UI nào còn sót `"Vibeduck"`.

---

## Kiểm chứng đã chạy trong phiên (read-only)

- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (597 keys)`, exit `0`.
- Kiểm tra `rg` trực tiếp trên `CHANGELOG*.md`, `Resources/Localization/`, `Sources/`, `Extension/`, `project.yml`, `appcast*.xml` và `git show` các commit `010722f5`, `818b8b91`, `5642042c`, `f6c8485b`, `5f6b1a43`, `95285122`.

---

Status: DONE_WITH_CONCERNS
Summary: Đã hoàn tất audit pre-publish read-only cho section 3.0.17 trên 4 CHANGELOG, nhãn nút chứng chỉ cert.expired.action.renew và các bề mặt publish-facing; nhãn nút chứng chỉ và bề mặt app/appcast-beta đạt PASS, CHANGELOG ở mức MINOR với tổng verdict SHIP WITH FIXES.
Concerns/Blockers: 1 typo thiếu chữ tại CHANGELOG.agent.vi.md:16 ("đeo phù" -> "đeo phù hiệu"); ngoài ra heading ## 3.0.17 trong 4 CHANGELOG và tag v3.0.17 tại 95285122 cần được đồng bộ với số version có hậu tố -beta khi user chốt kênh publish --beta để scripts/release.sh preflight và tag_release không từ chối.
