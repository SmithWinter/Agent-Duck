# Đánh giá tổng thể dự án — Agent Duck / Vibeduck 2.0.10-beta

- **Ngày:** 2026-11-19 09:46 (Asia/Saigon)
- **HEAD:** `179329c` (main, working tree sạch)
- **Quy mô:** 132 file Swift / 22.785 dòng trong `Sources/`, 65 file / 664 hàm test / 10.227 dòng trong `Tests/`, 820 dòng JS trong `Extension/`, 7 script trong `scripts/`
- **Phương pháp:** chia 6 mảng, mỗi mảng một reviewer độc đáo đọc toàn văn file thật và trích `path:dòng`. Sau đó người tổng hợp **tự kiểm chứng lại toàn bộ finding P0 và P1** bằng cách đọc trực tiếp source ở HEAD — 15/15 finding P1 dưới đây đã được xác nhận độc lập, không có finding nào chỉ dựa vào báo cáo của subagent.
- **Báo cáo chi tiết từng mảng:** `/tmp/vibeduck-eval/01-core-process.md` … `06-architecture-docs.md`
- **Không báo lại** các finding đã sửa ở HEAD (rebuild timeout, `pruneDeleted`, `--uninstall` thiếu `SafeName`, `HistoryStore.write` ghi đè, `xcodeTeamPresent`) và các finding đã có trong `plans/reports/review-261111-1656-*.md`.

---

## 1. Kết luận tổng thể

Đây là một codebase **trên mặt bằng chung của app macOS solo**, và ở một số trục thì trên cả app thương mại: chuỗi cung ứng được pin thật kèm checksum, `ProcessSupervisor` xử lý đúng những race khó nhất, 664 test phủ đúng các seam khó, và kỷ luật comment giải thích *vì sao* ở mức hiếm gặp.

Vấn đề không nằm ở chất lượng code mà ở **ba khoảng trống có tính hệ thống**:

1. **Không có cổng kiểm soát nào giữa code và người dùng.** 664 test tồn tại nhưng không CI, không git hook, `build.sh` không test, và `release.sh` — script 922 dòng tự động phát hành qua Sparkle auto-update — không có bước test. Đây là rủi ro lớn nhất của dự án, lớn hơn mọi bug cụ thể.
2. **Chẩn đoán sức khoẻ extension báo xanh cho bundle hỏng.** `ExtensionResigner.health` không kiểm tính hợp lệ của chữ ký, và phép kiểm sandbox là so khớp chuỗi nên `app-sandbox = false` vẫn "đạt". Đúng những ca "Safari không load được" mà tính năng này sinh ra để bắt lại bị bỏ qua.
3. **Ranh giới input không tin cậy còn một lỗ thật.** `SafeUnzip` kiểm kích thước bằng metadata do kẻ tấn công kiểm soát — đây là P0 duy nhất của đợt đánh giá.

| Mảng | Điểm | Nhận xét một dòng |
|---|---|---|
| Lõi xử lý tiến trình (`Core/`, `CLIRunner`) | **8/10** | `ProcessSupervisor` xuất sắc; `SafeUnzip` có lỗ P0; `CLILease` không phải khoá liên tiến trình |
| Pipeline convert & ký (`Conversion/`, `SigningAccount`, `ExtensionUpdater`) | **6/10** | Parse binary (LevelDB/Snappy) rất chắc; chẩn đoán sức khoẻ và rollback khi ký là điểm yếu |
| UI/UX & design system | **7/10** | Localization và Reduce Motion gần như tuyệt đối; hai God View và design system chẻ đôi |
| Bảo mật & riêng tư | **7/10** | Không có bí mật bị commit, extension surface rất hẹp; consent của form báo lỗi chưa trung thực, hardened runtime tắt |
| Test & build/release | **6/10** | Bộ test tốt, quy trình phát hành không có cổng test, khoá EdDSA không được đối chiếu |
| Kiến trúc & tài liệu | **6/10** | Ranh giới tầng đúng chiều ở chỗ khó; `plans/` (toàn bộ hồ sơ quyết định) không nằm trong git |

**Tổng: 6.7/10.** Không có nợ "rác" (0 TODO/FIXME, 0 code comment-out, 0 binary bị track, commit message conventional rất kỷ luật). Nợ còn lại là nợ **cấu trúc và quy trình**, không phải nợ vệ sinh.

---

## 2. P0 — 1 finding

### P0-1 · `SafeUnzip` kiểm kích thước bằng metadata do kẻ tấn công kiểm soát → archive 200 KB làm đầy đĩa

**Vị trí:** `Sources/Core/SafeUnzip.swift:84` (chốt chặn trước), `:56-64` (thứ tự thực thi), `:172-186` (chốt chặn sau)

**Đã kiểm chứng độc lập.** Toàn bộ phòng vệ kích thước trước khi ghi là một dòng:

```swift
guard declared <= limits.maxUncompressedBytes else { throw Failure.tooLarge }
```

`declared` đến từ `zipinfo -t`, tức trường *uncompressed size* trong central directory — hoàn toàn do người tạo archive đặt. `checkExtractedSize` chỉ chạy **sau** khi `unzip` đã ghi xong toàn bộ. Không có giới hạn nào trong lúc giải nén.

Reviewer đã dựng lại và xác nhận: archive 200 KB khai báo 1.024 byte, `unzip` giải nén đủ 213 MB và trả về **status 0**. Tỉ lệ nén của zip cho phép ~1000:1, nên một `.crx` 1 MB có thể đòi hàng trăm GB.

**Vì sao quan trọng:** Đây đúng là ranh giới mà `SafeUnzip` tồn tại để bảo vệ — `.crx` tải từ Chrome Web Store (tác giả extension kiểm soát nội dung) và `.zip`/`.xpi` người dùng kéo thả. Khi đĩa đầy, chính app không ghi được `history.json`, và mọi app khác đang ghi dở cũng hỏng theo. Test hiện có (`Tests/SafeUnzipTests.swift:170`) dùng zip **khai báo thật** nên không chạm tới đường bypass này.

**Đề xuất:** Bỏ `unzip` CLI cho bước ghi, chuyển sang `libarchive`/`Archive` với ngân sách byte cứng (đọc từng entry, cộng dồn kích thước **thực tế đọc được**, dừng ngay khi vượt hạn). Nếu giữ `unzip`: chạy nó qua `ProcessSupervisor.run` kèm task đo kích thước thư mục đích mỗi 250 ms và `run.cancel()` khi vượt hạn — supervisor đã hỗ trợ sẵn. Thêm test dựng zip có central directory khai báo sai.

---

## 3. P1 — 15 finding (đã kiểm chứng toàn bộ)

### Nhóm A · Chẩn đoán sức khoẻ extension báo sai (3 finding)

**P1-1 · `health` không kiểm tính hợp lệ của chữ ký**
`Sources/Features/Resign/ExtensionResigner.swift:190`, `:237-247`. `grep -rn "SecStaticCodeCheckValidity" Sources/` → **rỗng**. Một bundle bị sửa nội dung sau khi ký (seal gãy), hoặc appex ký bằng identity khác app bao ngoài, vẫn trả `.ok`. Người dùng thấy hàng xanh, `Fix All` không có gì để sửa, không có đường tự cứu ngoài convert lại từ đầu.
→ Thêm `SecStaticCodeCheckValidity(staticCode, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), nil)` và một case `.invalidSignature`.

**P1-2 · Phép kiểm sandbox là so khớp chuỗi, nên `app-sandbox = false` vẫn "đạt"**
`ExtensionResigner.swift:95` (`entitlements(of: appex).contains(sandboxKey)` — so khớp chuỗi con trên XML), `:109` (cùng lý do, entitlements sandbox=false được ghi lại nguyên trạng), `:254-257` (`hasSandbox` = `entitlements?[sandboxKey] != nil` — `false` là `NSNumber` khác nil). Comment ở `:92-93` nói rõ ý định "Safari hides an extension that isn't sandboxed, so fail here" — cả ba chỗ đều không thực hiện được. `grep -rln sandbox Tests/` → rỗng.
→ Parse entitlements thành `[String: Any]` bằng `PropertyListSerialization`, kiểm `(dict[sandboxKey] as? Bool) == true` ở cả ba chỗ.

**P1-3 · Re-sign thất bại giữa chừng không có rollback**
`ExtensionResigner.swift:82-90`. Vòng lặp ký appex từng cái rồi mới ký app. Nếu appex thứ hai ném lỗi, appex thứ nhất **đã** ký lại bằng identity mới còn app bao ngoài giữ chữ ký cũ → seal gãy, Safari từ chối load, và vì P1-1 nên UI vẫn báo `.ok`. Đường dễ chạm: hết dung lượng đĩa, keychain khoá giữa hai lần `codesign`.
→ Ký vào bản copy (`ditto` sang `workDir`, ký, `codesign --verify --deep`, rồi `replaceItemAt`) — đúng pattern `ExtensionUpdater.archiveSource` đã dùng.

### Nhóm B · Consent và riêng tư của form báo lỗi (3 finding)

**P1-4 · Form gửi kèm báo cáo chẩn đoán mà người dùng chưa từng nhìn thấy**
`Sources/Features/Health/FeedbackSheet.swift:70-80` chỉ render `StatsReport.statsBlock(entries)`. Nhưng `ReportUploader.swift:41-45` dựng payload 7 field, trong đó `report` là toàn bộ `DiagnosticsExport.report(...)` — chứa tên từng extension đã convert, trạng thái Xcode, signing team id, và **tối đa 300 dòng log**. Không chỗ nào trong app render chuỗi này trước khi POST. Caption ngay trên khối stats nói *"Nothing here names you or your Mac"* — câu đó sai ở phạm vi toàn bộ submission.
→ Thêm disclosure gập được render đúng chuỗi sẽ gửi, hoặc bỏ field `report` khỏi payload mặc định và chỉ đính kèm khi người dùng tick checkbox có nhãn rõ. Sửa caption cho đúng phạm vi.

**P1-5 · `LogRedactor` không bịt hostname, trái với khẳng định trong code**
`Sources/Features/Health/DiagnosticsExport.swift:33` khẳng định "No account name and no host name reach the file". `LogRedactor.swift:48-53` chỉ có `NSUserName()` + tên thư mục home. Không có luật nào cho hostname. Trên macOS mặc định hostname là `<Tên Người>-MacBook-Pro.local` — thường **chứa nguyên họ tên**. Finding này đã nêu một lần ở `review-261111-1656-features-core-flows.md:128-136`; phần signing identity đã được vá, phần hostname **chưa**.
→ Thêm luật thay `Host.current().localizedName` và `ProcessInfo.processInfo.hostName` (cả hai dạng, có/không `.local`) bằng `<host>`, chạy **trước** luật name.

**P1-6 · Path trong `file://` URL thoát khỏi redactor**
`LogRedactor.swift:33` — lookbehind `(?<![:/\w])`. `file:///Users/...` có ba dấu `/` liên tiếp: dấu thứ nhất sau `:`, hai dấu sau bị chặn bởi `/`. Không vị trí nào trong `file:///` thoả lookbehind, nên toàn bộ path đứng sau không bao giờ được match. Chỉ tên user bị thay (nhờ luật tên), còn `Projects/secret-ext/manifest.json` đi nguyên vào báo cáo. Log của `xcodebuild`/`codesign`/`pluginkit` có xu hướng in `file://` URL.
→ Thêm luật `file://[^\s"']*` → `file://<path>` chạy trước `barePath`.

### Nhóm C · Quy trình phát hành (2 finding)

**P1-7 · Không có bước chạy test nào trước khi phát hành, và không có CI**
`scripts/release.sh:901-922` — driver duy nhất `preflight → build_app → sign_dmg → write_appcast → publish`, không có bước test. `build.sh:18-94` cũng không. `grep -n "xcodebuild test\|VibeduckTests" scripts/release.sh build.sh` → **rỗng**. Không `.github/`, không `.gitlab-ci.yml`, `.git/hooks/` chỉ có `.sample`. `preflight()` kiểm 12 thứ nhưng không kiểm code có đúng không.
→ Chèn `xcodebuild test` vào `preflight()` trước `build_app` (kể cả `--dry-run`), tạo `scripts/test.sh`, và dựng CI tối thiểu trên GitHub Actions `macos-14`.

**P1-8 · `release.sh` không đối chiếu khoá EdDSA với `SUPublicEDKey`**
`grep -rn "SUPublicEDKey" scripts/ build.sh dmg/` → **rỗng**. `verify_appcast` (`release.sh:688-692`) chỉ `grep -qF "$SIG"` — xác nhận **chuỗi chữ ký có mặt trong feed**, không xác nhận chữ ký hợp lệ với khoá công khai. Nếu file khoá bị thay (rotate, copy nhầm máy, restore backup cũ), `sign_update` vẫn sinh chữ ký hợp lệ về định dạng, script vẫn in `Released Agent Duck $VERSION`, nhưng mọi client Sparkle từ chối với `EdDSA signature does not match`. Không ai nhận được update, và không có rollback.
→ Trong `preflight`, suy khoá công khai từ `sparkle-private-key.txt` (seed Ed25519 32 byte) và `die` nếu khác `project.yml:102`. Dùng CryptoKit (`Curve25519.Signing.PrivateKey`) — repo đã dùng CryptoKit ở `SigningAccount.swift:3`.

### Nhóm D · Mất hành động của người dùng (2 finding)

**P1-9 · Câu hỏi "official version" đang chờ bị ghi đè, nuốt mất lệnh Convert**
`Sources/Features/SafariAlternatives/OfficialVersionNotice.swift:72` (`checkBeforeStoreInstall` gán thẳng `question = asked`) so với `:92-95` (`checkBeforeLocalConvert` có `guard question == nil else { return }`). Kịch bản: người dùng bấm Convert cho extension A → sheet hiện; một link `vibeduck://install` hoặc store click đến → `question` bị thay bằng câu hỏi của B. Trả lời sheet chỉ chạy `convert` của B; A không bao giờ được convert, không log, không thông báo.
→ Thêm `guard question == nil` vào `checkBeforeStoreInstall`, hoặc gọi `question.convert()` của câu hỏi cũ trước khi thay.

**P1-10 · Settings mở thẳng vào một trang thì lịch sử Back/Forward sai và cả hai nút chết**
`Sources/SettingsView.swift:40-41` — `@State private var visited: [SettingsTab] = [.general]` hardcode, bất kể trang đang được yêu cầu. `recordVisit()` chỉ chạy từ `.onChange`, mà `selectedTab` đã được set **trước khi view tồn tại** (`ExtensionHealthMonitor.swift:163-166`), nên không có `onChange` nào phát ra. Đây là đường vào Settings phổ biến nhất (chip sức khoẻ, status bar, menu bar): người dùng luôn thấy hai nút điều hướng vô dụng, và lịch sử sau đó ghi sai thứ tự.
→ Seed `visited` từ `SettingsNavigation.shared.selectedTab` trong `init`. Tách `recordVisit`/`step` thành struct `PageHistory` thuần để test được.

### Nhóm E · Tương phản WCAG (2 finding)

**P1-11 · Chữ bản quyền ở Settings → About dùng token `ash` (2.80:1)**
`Sources/Features/About/AboutSettingsPage.swift:33` dùng `Theme.Colors.ash` — token định nghĩa tại `Theme.swift:43` với chú thích `// disabled`. Đo lại theo đúng công thức WCAG trong `Contrast.swift:7-19`: `ash` trên trắng = **2.80:1**, trên `canvas` = **2.57:1**. Trượt cả AA (4.5:1) lẫn AA-large (3:1). `Theme.Colors` đã có sẵn `ashText` (5.21:1) chính là để giải quyết việc này. `ContrastTests` chỉ kiểm 4 token `...Text` và **không kiểm chế độ tối nào cả**, nên lỗi lọt qua toàn bộ test suite.
→ Đổi sang `ashText`; mở rộng `ContrastTests` thành bảng `(token, fill)` cho cả light và dark.

**P1-12 · Icon cảnh báo `accentYellow` chỉ đạt 2.38:1, trượt WCAG 1.4.11 (3:1)**
`Sources/Features/Main/MainDashboard.swift:58`, `Sources/Design/Components.swift:41`, `Sources/UserModeView.swift:973`, `:1076`. `accentYellow` light = `0xD4A017` → **2.38:1** trên trắng. Đây là icon mang nghĩa (tam giác cảnh báo), không phải trang trí. `accentGreen` (3.49:1) và `accentRed` (3.91:1) đều qua; chỉ `accentYellow` trượt. Đây chính là icon báo "extension của bạn đang hỏng" — thông tin cần thấy nhất lại khó thấy nhất trong light mode.
→ Dùng `accentYellowText` (`0x8A680F`, 5.16:1) cho icon — đã tồn tại và đọc tốt ở cả hai chế độ.

### Nhóm F · Tính nguyên tử ngoài tiến trình (1 finding)

**P1-13 · `CLILease` chỉ là khoá trong một tiến trình; hai instance app cùng chạy sẽ mất bản ghi lịch sử**
`Sources/Core/CLILease.swift:9-11` — doc comment nói "The single owner of the engine slot", nhưng `actor CLILease` chỉ tồn tại trong bộ nhớ một process. `grep -rn "flock\|NSDistributedLock\|O_EXLOCK\|lockfile" Sources` → **rỗng**. `Info.plist` không có `LSMultipleInstancesProhibited`. Hệ quả: (1) `HistoryStore.write` (`:121`) là read-modify-write không khoá → instance B xoá mất bản ghi của A (`.atomic` chỉ chống file rách, không chống mất cập nhật); (2) `ExtensionUpdater.archiveSource` dùng `replaceItemAt` trên cùng slot → một source bị xoá; (3) hai engine cùng `--install` một `.app` → ra `.app` hỏng.
→ Thêm khoá liên tiến trình thật ở `AppPaths.supportRoot/engine.lock` bằng `open(O_CREAT|O_EXLOCK|O_NONBLOCK)`. Tối thiểu: `LSMultipleInstancesProhibited = true`.

### Nhóm G · Hồ sơ quyết định không nằm trong git (1 finding)

**P1-14 · Toàn bộ `plans/` bị gitignore và chưa từng được track, trong khi code dẫn nó làm nguồn sự thật**
`.gitignore:26` có `plans/`. `git ls-files plans` → **0 file**. Thư mục chứa **187 file / 19 MB / 6.132 dòng markdown**: 7 plan, 28 report review, 2 journal, và `plans/261106-2105-v170-ui-ux-redesign/design/design-system.md` — chính là file mà `Sources/Design/Tokens.swift:3` gọi là nguồn của design token. Không có `design/` ở root repo. Cùng lỗi ở `Sources/Features/Intro/IntroView.swift:5` dẫn `design/mockups/briefing-*`.
**Vì sao quan trọng:** đây là dự án bus factor 1. Mọi lý do "vì sao `Theme.Space.section` là 96", "vì sao `ReportEndpoint` dùng Formspree", "vì sao `SafariAlternatives` cấm tự động dò row" đều nằm trong `plans/`. Một lần `rm -rf`, đổi máy, hoặc `git clone` sạch là mất toàn bộ.
→ Bỏ `plans/` khỏi `.gitignore` và commit (loại `agent-duck-portfolio.pdf` và các `*.png`/`*.html` sinh tự động nếu ngại dung lượng). Hoặc chuyển `design-system.md` vào `docs/` được track và sửa hai comment dẫn đường dẫn.

### Nhóm H · Đường chèn code vào pipeline ký (1 finding)

**P1-15 · PATH của engine ưu tiên `/opt/homebrew/bin` (người dùng ghi được), engine resolve `xcrun`/`xcodebuild` bằng tên trần**
`Sources/CLIRunner.swift:462-471` prepend `/opt/homebrew/bin:/usr/local/bin` vào PATH. Engine gọi `xcrun`/`xcodebuild` bằng tên trần qua `spawnSync` (`Resources/engine/dist/cli.js:201-207`, `util.js:33-38`). `/opt/homebrew/bin` thuộc sở hữu người dùng, nên bất kỳ tiến trình nào chạy dưới tài khoản đó đều ghi được `/opt/homebrew/bin/xcodebuild`. Engine ký `.appex` bằng Apple Development certificate của người dùng → một shim chặn được chen vào đúng bước ký và bước đóng gói. Không phải leo thang đặc quyền, nhưng biến "ghi được vào thư mục homebrew" thành "chèn được code vào bundle đã ký mà Safari cài".
→ Bỏ `/opt/homebrew/bin` và `/usr/local/bin` khỏi PATH của engine (`node` đã được truyền bằng đường dẫn tuyệt đối). Sửa engine gọi `/usr/bin/xcrun`, `/usr/bin/xcodebuild` tuyệt đối.

---

## 4. P2 — các chủ đề lớn

### 4.1 · Ba god object

| | Dòng | `@State`/`@Published` | Member private | Trách nhiệm |
|---|---|---|---|---|
| `ConverterViewModel` (+3 extension) | 1.230 | 22 | 62 | state UI, điều phối engine, ghi lịch sử+stats, gate Xcode, vòng đời app, chọn file/retry/cancel |
| `SettingsView` | 915 | 17 | 74 | sidebar, page history, 4 trang, cert dialog, re-sign đơn, re-sign all, fix all, store check, search, 2 sheet |
| `UserModeView` | 810 | 11 | 54 | header, drop card 5 trạng thái, CTA 6 nhánh, Xcode gate 4 nhánh, report upload, drop/paste routing, batch, store-link |

`ConverterViewModel` tự đọc 4 singleton trong thân hàm (`WebStoreDownloadState.shared`, `ConversionQueue.shared`, `OfficialVersionPrompt.shared`, `ExtensionHealthMonitor.shared`) nên **không thể test** — 8 file test có tham chiếu nó nhưng không file nào test chính nó. `SettingsView` re-render toàn bộ 915 dòng mỗi lần `bulkStatus` đổi; một lần "Fix All" với 20 extension gây ~20 lần invalidate toàn cây.

### 4.2 · Design system chẻ đôi

- **5 button style cho 3 vai trò.** `SecondaryButtonStyle` (`Design/Components.swift:67`) và `RaycastTertiaryButtonStyle` (`Theme.swift:253`) **giống nhau từng dòng**, khác duy nhất token animation. `PrimaryButtonStyle` và `RaycastPrimaryButtonStyle` khác nhau thật (bản Raycast dùng `liquidGlass` trên macOS 26) → hai nút "primary" trông khác nhau tuỳ call site. Số call site: `.primary` 58, `.secondary` 24, `.raycastPrimary` 7, `.raycastTertiary` 18, `.raycastGhost` 6.
- **3 text-field style**, `.glass` chỉ dùng đúng 1 lần.
- **35 chỗ hardcode `.font(.system(size:))`** bỏ qua type scale; `grep '\.font(\.body)\|\.font(\.title)'` → **0**; `grep dynamicTypeSize` → **0**. Toàn bộ chữ là point size cố định, nên thiết lập "Text size" của macOS không có tác dụng.
- **Token chết:** `Theme.Space.block` (0 chỗ dùng), `Theme.Space.section` (0 chỗ dùng, nhưng comment ở `Tokens.swift:9-10` khẳng định "existing views depend on" — sai sự thật), `Theme.Colors.stone` (0), `Theme.Colors.accentBlue` (1 chỗ, là bản sao y hệt `primary`).
- **`Theme.swift` 72% là view code** (301/421 dòng), trùng vai trò với `Design/Components.swift`.

### 4.3 · Trùng lặp và đặt sai chỗ

- **`RecentConversions` (`UserModeView.swift:825-1094`, 270 dòng) nhân bản gần như toàn bộ danh sách extension của Settings** — cùng `query`/`onlyProblems`, cùng `ExtensionListFilter.apply`, cùng 2 nhánh rỗng, cùng `ExtensionDetailSheet`/`UninstallConfirmSheet`. Khác nhau ở mô hình busy (`resigningID: UUID?` vs `resigningIDs: Set`), và `RecentConversions` tự gọi `history.resign` trong khi Settings đi qua `resignRecord` có xử lý `adHoc`/`failed` → hai hành vi báo lỗi cho cùng một thao tác.
- **`Sources/Features/Shared/` là bãi rác: 1.905 dòng, 4 nhóm trách nhiệm, chỉ 163 dòng thật sự dùng chung.** Menu bar 716 dòng (một subsystem), quét browser 336 dòng (domain logic), engine batch 690 dòng (một feature hoàn chỉnh có UI + singleton + state machine), helper view 163 dòng. `ConversionQueue` nằm trong `Shared/` nên không ai tìm thấy khi tìm feature batch; `BatchConvert/` (32 dòng) chỉ là vỏ gọi vào nó.
- **`Sources/Core/` không phải tầng gốc:** 3/13 file phụ thuộc ngược lên top-level (`HistoryStore` → `ConversionRecord` ở `ConversionHistory.swift:4`; `ToolchainProbe` → `CLIRunner` + `SigningAccount`; `ConversionRequest` → `CLIRunner`). Lịch sử cho thấy `Theme.swift`/`ConversionHistory.swift` đến từ commit đầu tiên, `Core/`/`Features/` tạo sau và chưa bao giờ di chuyển file.
- **Component dùng chung bị chôn trong `SettingsView.swift`:** `SettingsCard` (`:945`), `SettingsRow` (`:976`), `SettingsDivider` (`:1052`) — 185 dòng, được dùng ở `AdvancedSettingsPage`, `AboutSettingsPage`, `ExtensionDetailSheet`, `MigrationArchive`.

### 4.4 · Vòng phụ thuộc singleton

`ConversionQueue` ↔ `ConverterViewModel` phụ thuộc hai chiều, cả hai đều global. `ConversionQueue.swift:277` chiếm `vm.userRunEnded` — một callback chỉ có **một slot**. Bất kỳ ai sau này muốn quan sát "một lần chạy kết thúc" sẽ ghi đè slot đó và **batch im lặng dừng tiến** — không crash, không log. `ConversionQueueFlowTests` tự gán `userRunEnded` nên không bao giờ chạy qua đường này. Tổng cộng **24 singleton `static let shared`**, 206 chỗ `.shared`; nhóm hạ tầng có init injectable (tốt), nhóm UI thì không.

### 4.5 · Test coverage

**54/132 file `Sources/` không có type nào được test tham chiếu.** Phần lớn là view SwiftUI thuần (không đáng test), nhưng nhóm logic nghiệp vụ nặng thì đáng:

| File | Dòng | Rủi ro |
|---|---|---|
| `Features/Migration/LegacyMigration.swift` | 148 | Migration từ 1.6.x — sai là mất lịch sử, không có đường lấy lại |
| `Features/KeepSettings/Stager.swift` | 149 | `holdsSeed` quyết định dữ liệu nào bị loại khỏi export |
| `Features/Health/ExtensionHealthMonitor.swift` | 176 | Quyết định extension nào "cần chú ý" |
| `UpdatePolicy.swift` | 31 | Hàm thuần, dễ test nhất repo, **0 test** |

`dmg/update-policy-selfcheck.swift` là bản sao logic production, **không script nào chạy nó**, và comment trong cả hai file (`selfcheck:5-8`, `UpdatePolicy.swift:8-10`) đều khẳng định "the app has no test target" — sai ở HEAD (664 test). Đây là file test trông như đang bảo vệ logic nhưng thực tế không chạy và có thể lệch âm thầm.

### 4.6 · Localization: hai pipeline song song

`T()`/`copy()` → `Copy.strings`/`CopyAgent.strings` (464 khoá, sinh bởi `gen-copy.py`, có agent-mode override) và `String(localized:)` → `Localizable.strings` (333 khoá). **0 khoá trùng** giữa hai bảng, nên không nhân bản nội dung — nhưng không tài liệu nào nói tiêu chí chọn, và `LocalizationParityTests` chỉ kiểm parity **trong từng** hệ thống. Kết quả: **10 chuỗi lỗi dùng `String(localized:)` không có bản tiếng Việt** — đúng những thông báo người dùng gặp khi mọi thứ hỏng (zip hỏng, engine mất, file sai định dạng). Chiều `Copy` thì sạch: 262 key dùng trong code vs 464 key của `en.lproj` → 0 thiếu.

### 4.7 · `ProcessSupervisor` — ba điểm còn lại

- **Bộ đệm output không giới hạn, gấp đôi:** `PipeReader` cộng dồn vào `captured`, `ProcessRun` cộng dồn **lần nữa** vào `output`. `CLIRunner.run` chỉ dùng `exitCode` — `stdout`/`stderr`/`output` bị bỏ đi hoàn toàn. Một lượt `xcodebuild` 15 phút giữ hàng chục MB trong RAM gấp đôi mà không ai đọc.
- **Không dọn orphan:** cơ chế dọn duy nhất là `applicationWillTerminate` → `terminateAll(wait: 2)`, không chạy khi SIGKILL/crash/mất điện. Mỗi con ở process group riêng nên **không** chết theo app — thành orphan được `launchd` nhận nuôi. `xcodebuild` mồ côi giữ lock `DerivedData` làm lượt build kế tiếp thất bại khó hiểu.
- **Conversion của người dùng không có timeout**, trong khi `ExtensionUpdater.rebuild` đã có (`TimedConversionEngine`). Nếu engine treo, `awaitExit` block vô hạn, `CLILease` bị giữ vĩnh viễn, mọi conversion sau đứng ở "Waiting for a background update to finish…".

### 4.8 · Auto-update có thể phá app đang chạy

- `ExtensionUpdater.swift:371-372` xoá bản source đang chạy được **trước** khi rebuild thành công → mất khả năng dựng lại version đang chạy nếu bản mới hỏng vĩnh viễn.
- `ConversionRequest.swift:65` đặt `force: true` vô điều kiện cho mọi rebuild → một version mới có blocking error được ép cài đè lên app đang chạy tốt, rồi `markUpdated` ghi nhận thành công.
- `SigningAccount.swift:398-405` `inspectBuild` chỉ soi appex **đầu tiên** theo thứ tự không xác định, trong khi `health` lặp tất cả → app có nhiều appex mà appex thứ hai ad-hoc vẫn được ghi là team-signed.
- `SigningAccount.swift:274-278` `developmentCertificateExpiry` trả chứng chỉ **hợp lệ đầu tiên** theo thứ tự keychain, không phải mới nhất → sau khi gia hạn, banner "đã gia hạn, hãy Re-sign all" **không bao giờ hiện**.

### 4.9 · Build & release

- `build.sh:20` gọi `xcodegen generate` mà không `cd "$ROOT"` → `bash /path/to/build.sh` từ thư mục khác chết với "spec not found" (hoặc tệ hơn, sinh project từ spec sai).
- **Không có shared scheme** — `git ls-files Vibeduck.xcodeproj` không có file `.xcscheme` nào; scheme `Vibeduck` là do Xcode tự tạo trong bộ nhớ. Đây là điều kiện tiên quyết để thêm cổng test.
- `xcodegen` không được ghim phiên bản (không Mintfile/Brewfile), trong khi `project.pbxproj` + `Info.plist` sinh bởi nó lại được commit → điểm chặn release không xác định (fail-safe, nhưng thông báo không nói file nào).
- Chứng chỉ ký chọn bằng `head -1` ở cả `build.sh:34`, `release.sh:299`, `re-sign.sh:14` → trên máy nhiều cert, team có thể khác team mong đợi, làm reset quyền TCC cho mọi người dùng đang nâng cấp.
- `make-dmg.sh` ghi DMG vào repo root (hiện 6 file ≈ 610 MB) và cần quyền Automation của Finder → chặn cứng cho CI headless.
- `fetch-engine.sh` cần `gh` đã đăng nhập vào repo private `SmithWinter/Viaduct-CLI`; `resolve_gh` chỉ thử 2 đường dẫn hardcode, không fallback `command -v gh`.

### 4.10 · Tài liệu

- **README lệch thực tế:** cây thư mục liệt kê `Sources/` chỉ có `App.swift`, `ConverterViewModel.swift`, `SettingsView.swift`, `Features/` — thiếu `Core/` (13 file), `Conversion/` (5), `Design/` (6), và **thiếu hoàn toàn `Tests/`** (65 file, 664 test, gần một nửa codebase). Dòng `scripts/ # release.sh, re-sign.sh` nhưng có 7 file. **Không có lệnh chạy test ở bất kỳ đâu.**
- **Không có `AGENTS.md`/`CLAUDE.md`/`ARCHITECTURE.md`/`CONTRIBUTING.md`.** Repo có 22.785 dòng Swift chia 4 tầng không được tài liệu hoá, 2 pipeline localization, 24 singleton, quy ước commit rất kỷ luật — nhưng không file nào ghi lại quy ước nào. Đây là dự án được viết chủ yếu bởi agent, nên mỗi agent mới phải suy ra quy ước từ 132 file và sẽ suy sai.
- **Trạng thái trong `plans/` sai ở 3/7 plan** (`v170-ui-ux-redesign` ghi "Code: not started", `vibeduck-2-0-hardening` ghi `pending`, `user-serving-fixes` ghi `ready` — cả ba đã xong ở HEAD). Người đọc để biết "còn gì phải làm" sẽ làm lại việc đã xong.
- **README gọi engine là "Vibeduck Engine"** nhưng repo/CLI thật là `Viaduct-CLI`/`viaduct`; chính README dòng 44 dùng `viaduct`. Hai tên cho cùng một thứ trong một file.

### 4.11 · Bảo mật — các điểm còn lại

- **Hardened runtime tắt trên cả hai target** (`project.yml:127`, `:199`), app không sandbox, không notarize. Hệ quả cụ thể: `DYLD_INSERT_LIBRARIES` không bị chặn, trong khi app giữ quyền đọc profile Chrome/Brave/Edge và chạy `node` với quyền đầy đủ của user. Chuỗi "tự cập nhật + không hardened runtime + không notarize" là ba lớp giảm phòng thủ chồng lên nhau. Bật hardened runtime **không cần trả phí** Apple Developer Program — chỉ notarize mới cần.
- `ReportEndpoint.swift:22-29` chấp nhận mọi scheme, không chỉ `https` (hiện ATS chặn, nhưng đó là ATS bảo vệ chứ không phải code này).
- `CLIRunner.swift:311-319` `runAdmin(_ command: String)` nhận chuỗi shell thô và chạy bằng root. Hiện an toàn (2 caller đều literal), nhưng chữ ký hàm mời gọi truyền dữ liệu động vào.
- `StoreSnapshotReader.swift:54-56` dọn thư mục tạm LevelDB bằng `try?` → nếu fail, bản copy `chrome.storage` (token, API key, session) nằm lại trong `$TMPDIR`.
- `~/.viaduct/page-scripts/<id>.js` là thư mục JS user ghi được, không kiểm tra toàn vẹn — app chủ động hướng người dùng đặt JS vào đây.
- `VibeduckIntents.swift:50-58` Shortcuts trả `fileURL` tuỳ ý không kiểm tra, và `ConvertExtensionIntent` có `openAppWhenRun = true` không có bước xác nhận.
- `manifest.json:16` `matches` dùng `*://` (bao gồm `http`), nên là `https://`.
- `fetch-engine.sh:99` giải nén tar không chặn path traversal (rủi ro thấp vì sha512 đã verify trước).

---

## 5. Điểm mạnh (có dẫn chứng)

- **`ProcessSupervisor` là code khó và làm đúng.** Mô hình ba sự kiện (stdout EOF, stderr EOF, child exit) qua `DispatchGroup` loại bỏ hoàn toàn race "mất dòng cuối". `eofGrace` 2 giây cho grandchild giữ pipe là quyết định đúng và có test riêng. `retire` trước `reap` giữ pid/pgid được reserve nên `killpg` không bao giờ bắn nhầm group tái sử dụng — chi tiết rất dễ làm sai. Escalation SIGTERM→SIGKILL, cancel trước khi run tồn tại, và nối cancellation của Swift Task vào cùng đường đều đúng, có test cho hai ca khó nhất.
- **Chuỗi cung ứng được pin thật, không phải pin hình thức.** `fetch-node.sh` pin SHA-256 cho từng slice kiến trúc, kiểm cả pin lẫn `SHASUMS256.txt`, kiểm chữ ký GPG và **fail** (không warn) khi chữ ký sai; `VIBEDUCK_NODE_VERSION` bị từ chối nếu khác pin. `fetch-engine.sh` kiểm sha512 SRI **trước khi** giải nén, và cache cũ cũng phải qua lại bước verify. `Package.resolved` ghim Sparkle 2.10.1 chính xác dù `project.yml` chỉ nói `from: "2.9.5"`.
- **Không có bí mật trong git.** `sparkle-private-key.txt` chưa từng vào history (`git log --all --full-history` rỗng), nằm trong `.gitignore`, mode 600, và `release.sh:318-323` từ chối chạy nếu mode lỏng hơn 600/400. Quét toàn repo không tìm thấy credential thật.
- **Bề mặt extension rất hẹp và có ý thức.** `manifest.json` chỉ có một content script trên đúng một host, quyền chỉ `activeTab` + `nativeMessaging`. `content.js` không đọc nội dung trang, cookie, hay storage — chỉ `location.pathname` và `document.title`. `SafariWebExtensionHandler.swift:30-32` whitelist đúng 6 key trả về trang.
- **Parse binary tự viết nhưng kiểm biên rất chặt.** `Snappy.decompress` giới hạn `shift <= 28` và `declared <= srcEnd * 32` trước khi cấp phát; mọi literal/copy kiểm `count <= length - op` và `offset <= op`. `LevelDBReader` luôn tiến ít nhất 7 byte mỗi vòng, kiểm `restarts <= (block.count - 4) / 4` trước khi cắt slice, kiểm 5 byte trailer trước khi đọc CRC. Không tìm được input gây crash hay vòng lặp vô hạn.
- **`HistoryStore` xử lý hỏng file tốt hơn hẳn mức thường thấy.** Decode từng record độc lập (`LossyHistoryElement`), copy file gốc vào `backup/` trước khi entry hỏng bị bỏ, từ chối ghi đè file schema mới hơn, và đọc lại để xác nhận sau khi import. Bốn test riêng cho bốn đường này.
- **`SafeName` và `ChromeExtensionID` là boundary validation mẫu mực.** `SafeName` bỏ cả tiền tố `.` và `-`, cắt theo `Character` chứ không theo byte. `ChromeExtensionID` đếm **byte** chứ không đếm ký tự nên mọi input non-ASCII bị từ chối mà không cần check riêng; 20 test phủ cả ca URL-encoded traversal.
- **Kỷ luật localization gần như tuyệt đối.** `grep 'Text("' / Button("' / .help("'` trên `Sources/` chỉ trả về tên key, không có chuỗi tiếng Anh hardcode nào trong view. 262 key dùng trong code vs 464 key của `en.lproj` → 0 thiếu. Không có ký tự tiếng Việt nào lọt vào `Sources/*.swift`.
- **Reduce Motion được xử lý có hệ thống.** `Theme.Motion.pick(_:reduceMotion:reduced:)` là điểm nghẽn duy nhất; `Pulse`/`Squash`/`Shake` zero hoá biên độ; `DuckScene.beats` thu timeline 4.5 s còn cross-fade 150 ms; `MenuBarIconState` tắt hẳn pulse timer.
- **Chi phí render được giới hạn có ý thức.** `WindowVisibilityReader` dùng `NSWindow.occlusionState` để dừng blink khi cửa sổ bị che; `ElapsedLine` bọc `TimelineView` **chỉ quanh dòng thời gian** để phần còn lại của card không re-render mỗi giây.
- **`release.sh` có thiết kế an toàn thật.** `dry_run_skip` được gọi ở **mọi** hàm có side effect; `cleanup` trap restore appcast về byte gốc nếu chưa commit; `publish()` từ chối publish nếu cây làm việc bẩn khác dự kiến; `verify_dmg_download` so `cmp` byte-for-byte; `publish_feeds` verify feed **không cần credential**. `scripts/test-release-dry-run.sh` chứng minh điều đó bằng cách stub `git`/`gh`/`curl`/`hdiutil` — đã chạy, xanh.
- **Fixture sinh tại chỗ, không commit binary.** `LevelDBFixtureWriter` tự viết LevelDB byte-for-byte với CRC-32C viết riêng khỏi bản của reader ("so the two can disagree if either is wrong"). `Tests/Fixtures/` chỉ 28 KB, 7 script shell.
- **Ranh giới tầng đúng chiều ở chỗ khó nhất.** Không file nào trong `Core/` hay `Conversion/` tham chiếu tới bất kỳ type nào của `Features/`. Với 132 file, đây là kỷ luật thật.
- **Không có nợ "rác".** 0 TODO/FIXME/HACK, 0 code comment-out, 0 binary bị track, `git status` sạch, 234 commit conventional nhất quán, không có commit `wip`/`fix`/`update`.
- **Kỷ luật comment giải thích *vì sao*.** `SafariAlternatives.swift:19-31` ghi rõ quy trình bảo dưỡng bảng 43 row và cấm tự động dò row vì "matching by name is how look-alikes get in"; `ReportEndpoint.swift:3-15` giải thích vì sao form id nằm trong binary và không phải secret; `project.yml:12-16` giải thích vì sao `MARKETING_VERSION` có `-beta` nhưng `CURRENT_PROJECT_VERSION` thì không.

---

## 6. Lộ trình ưu tiên

### Đợt 1 — Trước lần phát hành tới (khoảng 1–2 ngày)

1. **Đóng lỗ zip-bomb ở `SafeUnzip`** (P0-1). Thay `unzip` CLI bằng giải nén có ngân sách byte cứng, hoặc chạy `unzip` qua supervisor kèm task đo kích thước + `cancel()`. Thêm test với central directory khai báo sai.
2. **Thêm cổng test vào `release.sh`** (P1-7). Chèn `xcodebuild test` vào `preflight()` trước `build_app`, kể cả `--dry-run`. Commit một shared scheme có `testTargets: [VibeduckTests]` trước (điều kiện tiên quyết).
3. **Đối chiếu khoá EdDSA với `SUPublicEDKey` trong `preflight`** (P1-8). Ngăn kiểu hỏng im lặng duy nhất có thể làm mọi người dùng ngừng nhận update mà script vẫn báo thành công.
4. **Bịt hostname và `file://` trong `LogRedactor`** (P1-5, P1-6), và **cho người dùng xem báo cáo chẩn đoán trước khi gửi** (P1-4). Ba việc rẻ, xoá khoảng cách consent lớn nhất của app.
5. **Sửa `SecStaticCodeCheckValidity` + parse entitlements** (P1-1, P1-2). Đây là lỗ hổng chẩn đoán lớn nhất: mọi finding khác về sức khoẻ extension đều đổ về việc health báo xanh cho bundle hỏng.

### Đợt 2 — Trong 2–4 tuần

6. **Ký vào bản copy rồi swap** trong `resignBlocking` (P1-3) để re-sign lỗi giữa chừng không để lại app chữ ký hỗn hợp.
7. **`guard question == nil` trong `checkBeforeStoreInstall`** (P1-9) — 3 dòng, chặn việc nuốt lệnh Convert.
8. **Seed `visited` từ `SettingsNavigation`** (P1-10) — 3 dòng, sửa lỗi hành vi ở đường vào Settings phổ biến nhất.
9. **Sửa hai lỗi tương phản** (P1-11, P1-12) và mở rộng `ContrastTests` sang cả light/dark + `mute`/`ash`/`stone`.
10. **Khoá liên tiến trình cho engine slot** (P1-13) bằng `O_EXLOCK`; tối thiểu `LSMultipleInstancesProhibited`.
11. **Bỏ `/opt/homebrew/bin` khỏi PATH của engine** (P1-15) và cho engine gọi `/usr/bin/xcrun`, `/usr/bin/xcodebuild` tuyệt đối.
12. **Bỏ `plans/` khỏi `.gitignore` và commit** (P1-14); sửa 2 comment dẫn `design/…`.
13. **Bật `ENABLE_HARDENED_RUNTIME: YES`** kèm `allow-jit` + `allow-unsigned-executable-memory` cho `node`, và `--options runtime` cho các lệnh `codesign`.
14. **Dựng CI tối thiểu** trên GitHub Actions `macos-14`: `xcodegen generate` → `xcodebuild test` → 2 script test shell → `gen-copy.py --check`. Cần secret `VIADUCT_TOKEN` (read-only PAT cho `Viaduct-CLI`).

### Đợt 3 — Nợ cấu trúc (1–2 tháng)

15. **Viết `AGENTS.md` ở root** (~60 dòng): 4 tầng + quy tắc phụ thuộc một chiều, file mới vào đâu, hai pipeline localization, lệnh chạy test, quy ước commit, quy tắc singleton. Đây là việc rẻ nhất chặn được phần lớn finding P2.
16. **Sửa README**: cây thư mục đủ 4 thư mục con + `Tests/`, sửa dòng `scripts/`, thêm mục chạy test, thống nhất tên engine thành Viaduct.
17. **Tách `ConverterViewModel`**, bắt đầu từ `RunRecorder` (`recordFinishedRun` + `recordStat`) — phần ít phụ thuộc UI nhất và đang có test sẵn. Trước đó đổi `userRunEnded` thành mảng observer.
18. **Tách `DropRouter` khỏi `UserModeView` và `PageHistory` khỏi `SettingsView`** — hai khối chứa logic thật và hiện không test được.
19. **Gộp 5 button style còn 3, 3 text-field style còn 1**, thêm `Theme.Layout.textMinWidth`/`pillHeight`, xoá `Space.block`/`Space.section`/`Colors.stone`/`accentBlue`.
20. **Dọn `Features/Shared/`**: menu bar → `Features/MenuBar/`, `ConversionQueue` → `BatchConvert/`, nhóm browser → `Core/`. Song song chuyển `CLIRunner`/`SigningAccount`/`ConversionRecord` vào `Core/`.
21. **Viết test cho `LegacyMigration`, `Stager.holdsSeed`, `ExtensionHealthMonitor`, `UpdatePolicy`** (~500 dòng, phủ phần rủi ro cao nhất của khoảng trống). Xoá `dmg/update-policy-selfcheck.swift`.
22. **Thêm test phủ `String(localized:)`** vào `LocalizationParityTests` (trích literal từ `Sources/**/*.swift`, chuẩn hoá interpolation, so với `vi.lproj/Localizable.strings`), rồi dịch 10 key đang thiếu.
23. **Thêm `CapturePolicy` cho `ProcessSupervisor`** (`.all`/`.none`/`.tail(bytes)`), timeout mặc định cho `ConversionPipeline`, và dọn orphan lúc launch bằng `proc_pidpath` + `killpg`.
24. **Giữ source cũ tới khi rebuild xong** và **bỏ `force: true` khỏi `ConversionRequest.rebuild`** — hai thay đổi nhỏ, cùng bảo vệ app đang chạy khỏi auto-update hỏng.
