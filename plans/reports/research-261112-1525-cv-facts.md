# Agent Duck — Dữ kiện cho CV / Portfolio

**Ngày thu thập:** 2026-11-12 (Asia/Saigon)
**Phạm vi:** sản phẩm, tech stack, số liệu, lịch sử phát hành, tác giả. Kiến trúc chi tiết do một agent khác phụ trách.
**Phương pháp:** chỉ đọc. Mọi con số đều kèm lệnh tạo ra nó. Không có email, không có credential, không có tên upstream của engine.

---

## 1. Tóm tắt dự án

Agent Duck là ứng dụng macOS native (SwiftUI) chuyển extension của Google Chrome thành Safari Web Extension. Người dùng là những người dùng Mac có sẵn một bộ extension quen thuộc trên Chrome/Brave/Edge/Arc/Vivaldi/Opera nhưng muốn dùng chúng trong Safari — trước đây việc này đòi hỏi thao tác dòng lệnh với `safari-web-extension-packager` và `xcodebuild`, hiểu về chứng chỉ ký, và tự xử lý khi Safari âm thầm tắt extension vì chữ ký hỏng. Agent Duck gói toàn bộ pipeline đó vào một app kéo-thả: nhận `.crx`/`.zip`/thư mục unpacked/link Chrome Web Store, chạy **Agent Duck Engine** (một component bên thứ ba được bundle sẵn, ghim phiên bản), ký lại bằng chứng chỉ Apple của chính người dùng, cài vào `~/Applications`, rồi theo dõi sức khoẻ các extension đã cài và tự sửa khi Safari từ chối tải. Phần tác giả dự án viết là lớp app quanh engine: GUI, bundling, ký và notarize-quy-trình, health check, extension Safari đồng hành, và pipeline phát hành tự động.

---

## 2. Tính năng theo nhóm

Mỗi mục ghi rõ nguồn kiểm chứng (file trong `Sources/` hoặc mục trong `CHANGELOG.md`).

### 2.1 Convert

| Tính năng | Kiểm chứng |
|---|---|
| Kéo-thả `.crx`, `.zip`, thư mục unpacked | `Sources/Features/KeepSettings/Stager.swift:42` ("an unpacked folder, .crx or .zip"), `Sources/Core/SafeUnzip.swift:3` |
| Convert từ link Chrome Web Store (dán ⌘V, kéo-thả, hoặc menu File) | `Sources/Core/InputValidation.swift` (`ChromeExtensionID`, `VibeduckURLRequest`), `CHANGELOG.md` mục 2.0.0 |
| Kiểm tra tương thích trước khi convert | `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift`, `CompatibilityNotice.swift` |
| Gợi ý bản Safari chính thức nếu extension đã có trên App Store | `Sources/Features/SafariAlternatives/SafariAlternatives.swift`, `OfficialVersionNotice.swift` |
| Convert hàng loạt (batch) | `Sources/Features/BatchConvert/BatchConvert.swift` |
| Mang theo settings (`chrome.storage.local` / `storage.sync`) | `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift`, `LevelDBReader.swift`, `Snappy.swift`, `SeedScriptBuilder.swift` |
| Bỏ qua settings quá lớn (> 5 MB) và ghi vào log | `CHANGELOG.md` mục 2.0.0 ("Very large extension settings (over 5 MB) are skipped") |
| Import extension từ profile các browser Chromium | `Sources/Features/ChromeImport/BrowserExtensionScanner.swift`, `ChromeImportView.swift` |
| Từ chối input không hợp lệ với thông báo rõ ràng | `Sources/Features/Main/DropRejection.swift` |

### 2.2 Health check & re-sign

| Tính năng | Kiểm chứng |
|---|---|
| Quét sức khoẻ extension khi mở app, sau mỗi lần convert, và mỗi 6 giờ | `Sources/Features/Health/ExtensionHealthMonitor.swift:31` (`interval: TimeInterval = 6 * 3600`) |
| Phát hiện 4 loại lỗi: mất sandbox, ký ad-hoc, chưa ký, Safari không đăng ký | `Sources/Features/Health/ExtensionHealthMonitor.swift:8-13` (`case .adHoc, .missingSandbox, .unsigned, .notRegistered`) |
| Thông báo + chấm đỏ trên menu bar + banner trong Settings | `Sources/Features/Health/HealthBanner.swift`, `ExtensionHealthMonitor.swift` |
| "Fix All" sửa toàn bộ bằng một nút | `Sources/SettingsView.swift:888` (`private func fixAll()`), `HealthBanner.swift:187` |
| Ký lại (re-sign) bằng chứng chỉ Apple Development, fallback ad-hoc | `Sources/Features/Resign/ExtensionResigner.swift:59` (`static func resign(appPath:)`) |
| Giữ nguyên entitlements khi ký lại | `Sources/Features/Resign/ExtensionResigner.swift`, `CHANGELOG.md` mục 1.5.0 |
| Nhắc chứng chỉ hết hạn trước 30 ngày, và nhắc lại khi đã hết hạn | `Sources/Features/Health/CertificateExpiryMonitor.swift:27`, `CertificateExpiryDialog.swift:5` |
| Gia hạn xong thì đề nghị ký lại toàn bộ | `Sources/SettingsView.swift:878` (`CertificateExpiryMonitor.shared.renewalResigned()`) |
| Cài lại extension Safari đồng hành khi nút "Add to Safari" biến mất | `Sources/Features/StoreButton/SafariExtensionReinstaller.swift` |
| Gỡ extension và dọn login item cũ | `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift`, `CHANGELOG.md` mục 1.5.0 |
| Undo sau khi gỡ (cửa sổ 15 giây) | `Sources/Features/ExtensionDetail/UndoRemovalWindow.swift`, `CHANGELOG.md` mục 2.0.4 |

### 2.3 Extension Safari đồng hành ("Add to Safari")

| Tính năng | Kiểm chứng |
|---|---|
| Safari Web Extension bundle trong app, chèn nút "Add to Safari" lên trang Chrome Web Store | `Extension/Resources/manifest.json` (`content_scripts` match `*://chromewebstore.google.com/*`), `Extension/Resources/content.js` |
| Native messaging giữa extension và app | `Extension/Resources/background.js` (`sendNativeMessage`), `Extension/SafariWebExtensionHandler.swift` |
| Cơ chế token để trang web không tự ý cài/gỡ mà không hỏi | `Sources/Core/InputValidation.swift` (`InstallAuthorization`), `content.js` (`installToken`) |
| Custom URL scheme `vibeduck://install` và `vibeduck://remove` | `Info.plist` (`CFBundleURLSchemes: vibeduck`), `InputValidation.swift` |
| Hiển thị tiến trình convert ngay trên trang store | `Extension/Resources/content.js` (`startProgressPolling`), `Sources/InstallProgressBridge.swift` |
| Song ngữ cho extension (`_locales`) | `Extension/Resources/_locales/`, `project.yml` (folder reference) |

### 2.4 Auto-update

| Tính năng | Kiểm chứng |
|---|---|
| Sparkle 2, kiểm tra và cài tự động | `project.yml` (`packages: Sparkle`, `SUAutomaticallyUpdate: true`, `SUEnableAutomaticChecks: true`) |
| Chữ ký Ed25519 cho feed | `project.yml` (`SUPublicEDKey`), `scripts/release.sh:574-577` (`sign_update`) |
| Beta channel tách feed riêng | `project.yml` (`SUBetaFeedURL`), `CHANGELOG.md` mục 2.0.5-beta |
| Appcast chính thức + appcast beta | `appcast.xml`, `appcast-beta.xml` |
| Mirror appcast sang Gist cũ cho bản 1.4.0–1.6.2 | `scripts/release.sh` (comment dòng 64-65) |

### 2.5 Trải nghiệm & nền tảng

| Tính năng | Kiểm chứng |
|---|---|
| Song ngữ Anh / Tiếng Việt, đổi trong Settings | `Resources/Localization/en.lproj`, `vi.lproj`, `Sources/Features/Language/AppLanguage.swift` |
| Hai phong cách giao diện: Standard và Agent (duck đội fedora) | `Sources/Features/AgentMode/AgentModeCoordinator.swift`, `DuckScene.swift`, `CHANGELOG.md` mục 2.0.0 |
| Menu bar app, menu mở được trên desktop khác và trên app full-screen | `Sources/App.swift`, `CHANGELOG.md` mục 2.0.10-beta |
| App Intents / Shortcuts | `Sources/Features/Shortcuts/VibeduckIntents.swift:12` (`ConvertExtensionIntent`), `:79` (`ListConvertedExtensionsIntent`) |
| Export diagnostics | `Sources/Features/Health/DiagnosticsExport.swift` |
| Form báo lỗi trong app, gửi một lần bấm tới form endpoint | `Sources/Features/Health/FeedbackSheet.swift`, `ReportEndpoint.swift`, `ReportUploader.swift` |
| Log gửi kèm được redact mọi absolute path | `Sources/Features/Health/LogRedactor.swift`, `ReportExcerpt.swift` |
| Thống kê convert (không định danh máy/người), export được | `Sources/Core/ConversionStats.swift`, `Sources/Features/Health/StatsExport.swift` |
| Migration từ bản cũ (Viaduct OpenGUI / Vibeduck 1.x) | `Sources/Features/Migration/LegacyMigration.swift`, `MigrationArchive.swift` |
| Setup flow hướng dẫn cài Xcode | `Sources/Features/Setup/SetupFlow.swift`, `SetupView.swift` |
| Âm thanh UI (chime / stamp) | `Sources/Features/Sound/SoundCue.swift`, `Resources/Sounds/` |

---

## 3. Tech stack

| Hạng mục | Giá trị | Nguồn |
|---|---|---|
| Ngôn ngữ chính | Swift | `find Sources -name '*.swift'` |
| Ngôn ngữ phụ | JavaScript (extension Safari), Python (script sinh copy/âm thanh), Bash (build/release) | `Extension/Resources/*.js`, `scripts/gen-copy.py`, `scripts/gen-sounds.py`, `build.sh` |
| UI framework | SwiftUI | `project.yml`, toàn bộ `Sources/Features/` |
| App framework | AppKit (menu bar, `NSApplication`, window controller) | `Sources/App.swift`, `Sources/SettingsWindowController.swift` |
| Swift version | 5.0 | `project.yml` (`SWIFT_VERSION: "5.0"`) |
| Strict concurrency | `targeted` (không bật full Swift 6) | `project.yml` (`SWIFT_STRICT_CONCURRENCY: targeted`) |
| Deployment target (app) | macOS 13.5 | `project.yml` (`deploymentTarget.macOS: "13.5"`), `Info.plist` (`LSMinimumSystemVersion`) |
| Deployment target (test bundle) | macOS 14.0 | `project.yml` (`VibeduckTests.deploymentTarget: "14.0"`) |
| Kiến trúc | Universal: `arm64` + `x86_64` | `project.yml` (`ARCHS: arm64 x86_64`), `build.sh` (`lipo -archs`) |
| Auto-update | Sparkle 2 — resolved **2.10.1**, yêu cầu từ 2.9.5 | `Vibeduck.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`, `project.yml` |
| Project generation | XcodeGen (`project.yml`) | `project.yml`, `build.sh` (`xcodegen generate`) |
| Safari extension | Safari Web Extension, Manifest V3, `NSExtensionPointIdentifier: com.apple.Safari.web-extension` | `Extension/Resources/manifest.json`, `project.yml` |
| Test framework | XCTest (không dùng Swift Testing) | `grep -rl 'import XCTest' Tests` → 63 file; `import Testing` → 0 |
| Đóng gói | DMG dựng bằng `hdiutil` + AppleScript, không dùng tool bên thứ ba | `dmg/make-dmg.sh:3` |
| Ký | Apple Development cert nếu có, fallback ad-hoc (`-`), ký inside-out | `build.sh` (bước 4) |
| Notarization | **Chưa có trong code.** README mô tả kế hoạch chuyển sang Developer ID + hardened runtime + `notarytool`/`stapler` khi có Apple Developer Program trả phí | `README.md` mục "Build từ source"; `grep -rn 'notarytool\|stapler' scripts/ build.sh dmg/` → không có kết quả |
| Hardened runtime | Tắt (`ENABLE_HARDENED_RUNTIME: false`) | `project.yml` |
| App sandbox | Tắt ở app (cần exec `node`/`xcodebuild`), bật ở appex | `Vibeduck.entitlements`, `project.yml` |
| Runtime bundle | Node universal bundle sẵn trong app, tải lúc build | `Resources/bin/fetch-node.sh`, `project.yml` (preBuildScript "Fetch Node") |
| Engine | **Agent Duck Engine** (Vibeduck Engine), ghim `1.18.0` + SRI integrity, tải lúc build | `Sources/Core/EnginePin.swift`, `Resources/bin/fetch-engine.sh`, `scripts/pin-engine.sh` |
| Release tooling | `scripts/release.sh` (922 dòng): build, ký, DMG, ký Sparkle, publish public release, cập nhật 2 appcast, mirror Gist, verify không credential, tag + release repo nguồn; có `--dry-run`, `--beta`, `--resume`, `--skip-github` | `scripts/release.sh`, `wc -l scripts/release.sh` |
| Test cho release script | `scripts/test-release-dry-run.sh`, `scripts/test-appcast-insert.sh` | `ls scripts/` |

---

## 4. Số liệu cứng

Tất cả lệnh chạy tại `/Users/merlindumbledore/Projects/Vibeduck`.

### 4.1 Dòng code Swift

| Hạng mục | Số | Lệnh |
|---|---|---|
| LOC `Sources/` | **22.785** | `find Sources -name '*.swift' -exec cat {} + \| wc -l` |
| LOC `Tests/` | **10.227** | `find Tests -name '*.swift' -exec cat {} + \| wc -l` |
| LOC `Extension/` (Swift) | **114** | `find Extension -name '*.swift' -exec cat {} + \| wc -l` |
| LOC `Extension/` (JavaScript) | **706** | `find Extension -name '*.js' -exec cat {} + \| wc -l` |
| Tổng LOC Swift (Sources + Tests + Extension) | **33.126** | `find Sources Tests Extension -name '*.swift' -exec cat {} + \| wc -l` |

### 4.2 Số file

| Hạng mục | Số | Lệnh |
|---|---|---|
| File Swift trong `Sources/` | **132** | `find Sources -name '*.swift' \| wc -l` |
| — file ở gốc `Sources/` | 21 | `find Sources -maxdepth 1 -name '*.swift' \| wc -l` |
| — `Sources/Core/` | 13 | `find Sources/Core -maxdepth 1 -name '*.swift' \| wc -l` |
| — `Sources/Conversion/` | 5 | `find Sources/Conversion -maxdepth 1 -name '*.swift' \| wc -l` |
| — `Sources/Design/` | 6 | `find Sources/Design -maxdepth 1 -name '*.swift' \| wc -l` |
| — `Sources/Features/` (21 thư mục con) | 87 | `find Sources/Features -name '*.swift' \| wc -l` |
| File Swift trong `Tests/` | **65** | `find Tests -name '*.swift' \| wc -l` |
| File Swift trong `Extension/` | **1** | `find Extension -name '*.swift' \| wc -l` |
| File JS trong `Extension/` | **2** | `find Extension -name '*.js' \| wc -l` |
| Tổng file Swift toàn repo | **198** | `find Sources Tests Extension -name '*.swift' \| wc -l` |

### 4.3 Test

| Hạng mục | Số | Lệnh |
|---|---|---|
| Test case (`func test…`) | **664** | `grep -rhc '^\s*func test' Tests --include='*.swift' \| awk '{s+=$1} END {print s}'` |
| File test (`*Tests.swift`) | **63** | `find Tests -name '*Tests.swift' \| wc -l` |
| Test class (`XCTestCase`) | **67** | `grep -rho 'class [A-Za-z0-9_]*: XCTestCase' Tests --include='*.swift' \| wc -l` |
| File helper không phải test | 2 (`FakeTrash.swift`, `LevelDBFixtureWriter.swift`) | `for f in $(find Tests -name '*.swift'); do grep -q 'import XCTest' "$f" \|\| echo "$f"; done` |
| Tỉ lệ LOC test / LOC source | **0,45** (10.227 / 22.785) | suy ra từ hai lệnh mục 4.1 |

### 4.4 Git

| Hạng mục | Số | Lệnh |
|---|---|---|
| Tổng commit | **234** | `git rev-list --count HEAD` |
| Commit đầu tiên | **2026-10-27** (`54b2c79 Initial commit`) | `git log --reverse --format='%ad %h %s' --date=short \| head -1` |
| Commit mới nhất | **2026-11-11** (`179329c`) | `git log -1 --format='%ad %h %s' --date=short` |
| Số ngày có commit | **7** (27/10, 06/11, 07/11, 08/11, 09/11, 10/11, 11/11) | `git log --format='%ad' --date=short \| sort \| uniq -c` |
| Ngày nhiều commit nhất | **2026-11-08 — 65 commit** | cùng lệnh trên |
| Merge commit | **28** | `git log --merges --oneline \| wc -l` |
| Merge pull request | **1** | `git log --oneline \| grep -c 'Merge pull request'` |
| Dòng thêm / xoá (toàn lịch sử) | **63.772 thêm / 15.592 xoá** | `git log --numstat --format='' \| awk '{a+=$1; d+=$2} END {print a, d}'` |
| Tag | **18** | `git tag \| wc -l` |

### 4.5 Phát hành

| Hạng mục | Số | Lệnh |
|---|---|---|
| Tag release | **18** (v1.4.0 → v2.0.10-beta) | `git tag \| sort -V` |
| Item trong `appcast.xml` (kênh chính thức) | **8** (1.6.1 → 2.0.4) | `grep -c '<item>' appcast.xml` |
| Item trong `appcast-beta.xml` (kênh beta) | **5** (2.0.5-beta → 2.0.10-beta) | `grep -c '<item>' appcast-beta.xml` |
| Phiên bản trong CHANGELOG | **17** | `grep -c '^## ' CHANGELOG.md` |
| Chênh lệch tag vs CHANGELOG | 1 — `v2.0.9-beta` có tag nhưng không có mục trong CHANGELOG vì đã bị thu hồi | `git tag \| sort -V` so với `grep '^## ' CHANGELOG.md` |
| DMG còn trong thư mục làm việc | 6 | `ls *.dmg` |

### 4.6 Browser và định dạng input

| Hạng mục | Số | Nguồn |
|---|---|---|
| Browser Chromium đọc được (theo code) | **9** — Chrome, Chrome Beta, Chrome Canary, Chromium, Brave, Edge, Arc, Vivaldi, Opera | `Sources/Features/Shared/ChromiumBrowsers.swift:6` (`case chrome, chromeBeta, chromeCanary, chromium, brave, edge, arc, vivaldi, opera`) |
| Browser được marketing trên README | **6** — Chrome, Brave, Arc, Edge, Vivaldi, Opera | `README.md` mục "Convert" |
| Định dạng input xác minh trong code | **4** — `.crx`, `.zip`, thư mục unpacked, link Chrome Web Store | `Sources/Features/KeepSettings/Stager.swift:42`, `Sources/Core/InputValidation.swift`, `Sources/Features/Main/DropRejection.swift` |
| `.xpi` | README có nhắc, **không tìm thấy đường code nào** → coi là **chưa xác minh** | `grep -rn '\.xpi' Sources Tests Extension` → không kết quả |

### 4.7 Quy mô script và bản địa hoá

| Hạng mục | Số | Lệnh |
|---|---|---|
| `scripts/release.sh` | **922 dòng** | `wc -l scripts/release.sh` |
| `dmg/make-dmg.sh` | **136 dòng** | `wc -l dmg/make-dmg.sh` |
| Chuỗi bản địa hoá (en + vi, gồm cả bản Agent mode) | **2.201 dòng** tổng cộng | `wc -l Resources/Localization/en.lproj/*.strings Resources/Localization/vi.lproj/*.strings` |
| Ngôn ngữ | **2** — English, Tiếng Việt | `ls Resources/Localization` |

---

## 5. Timeline phát hành

Ngày lấy từ `CHANGELOG.md` và đối chiếu `git for-each-ref --sort=creatordate --format='%(refname:short) %(creatordate:short)' refs/tags`. Riêng dòng 2.0.9-beta lấy từ tag và từ ghi chú trong mục 2.0.10-beta, vì bản này đã bị thu hồi và không còn mục riêng trong CHANGELOG.

| Phiên bản | Ngày | Headline |
|---|---|---|
| 1.4.0 | 2026-10-27 | Bản đầu tiên, tên **Viaduct OpenGUI**. Convert Chrome extension sang Safari, không paywall, không giới hạn 7 ngày, auto-update. |
| 1.5.0 | 2026-11-06 | Đổi tên thành **Vibeduck**, icon vịt, ký lại extension, advanced options cho developer, migrate từ bản cũ. |
| 1.5.1 | 2026-11-06 | Release notes trong app, "Reinstall Safari Extension". |
| 1.6.0 | 2026-11-06 | **Tiếng Việt**, health check tự động mỗi 6 giờ, nhắc chứng chỉ hết hạn 30 ngày, welcome tour. |
| 1.6.1 | 2026-11-06 | Logo mới (vịt đội mũ), animation, installer dạng bản đồ, release notes theo ngôn ngữ. |
| 1.6.2 | 2026-11-06 | Menu bar menu đầy đủ, update tự cài rồi tự mở lại. |
| 1.6.3 | 2026-11-06 | Chuyển nhà tải/update sang repo public `Vibeduck-releases`. |
| 2.0.0 | 2026-11-08 | Thiết kế lại toàn bộ, hai style Standard/Agent, convert từ link Chrome Web Store, Settings 4 tab, song ngữ, accessibility. |
| 2.0.1 | 2026-11-09 | Engine bundle sẵn trong app (convert lần đầu không cần mạng), sửa lỗi menu bar duck ăn 100% CPU. |
| 2.0.2 | 2026-11-09 | Sửa menu bar trên app full-screen, làm lại cửa sổ cài đặt. |
| 2.0.3 | 2026-11-10 | Search/filter extension, undo khi gỡ, export diagnostics, hỏi chọn bản App Store một lần. |
| 2.0.4 | 2026-11-10 | Menu bar mở trên mọi desktop, reinstall đọc lại extension đã convert, đổi tên hiển thị "Vibe Duck". |
| 2.0.5-beta | 2026-11-10 | **Beta channel**, đổi tên app thành **Agent Duck**, bundle id mới `com.vibeduck.<extension>`. |
| 2.0.6-beta | 2026-11-10 | Thống kê convert (không định danh), form báo lỗi trong app, file app đổi tên Agent Duck. |
| 2.0.7-beta | 2026-11-11 | Báo lỗi ngay từ card thất bại, log 200 dòng cuối kèm report, redact path, tách `invalidInput` / `engineLaunchFailed`. |
| 2.0.8-beta | 2026-11-11 | Report gửi một lần bấm tới form endpoint, log cắt theo dòng lỗi, gửi fail thì giữ report trên đĩa. |
| 2.0.9-beta | 2026-11-11 | **Đã thu hồi** — đổi cách present menu, menu ngừng mở trên app full-screen. |
| 2.0.10-beta | 2026-11-11 | Menu mở trên app full-screen, click không đổi Space, app thành background app khi không dùng. |

**Nhịp độ:** 18 phiên bản trong 16 ngày (27/10 → 11/11/2026), 234 commit trên 7 ngày làm việc.

---

## 6. Kiểm tra tác giả

Lệnh: `git shortlog -sne HEAD`

| Tên tác giả | Số commit |
|---|---|
| Merlin Dumbledore | 228 |
| Hồ Vũ Minh Đức | 6 |
| **Tổng** | **234** |

Hai tên xuất hiện trên cùng một địa chỉ email, tức cùng một người dùng hai cách ghi tên. Không có tác giả bên thứ ba nào trong lịch sử commit.

**Lưu ý khi viết CV:** tác giả viết lớp app (GUI SwiftUI, bundling Node + engine, ký và pipeline phát hành, health check, extension Safari đồng hành, bản địa hoá, test). **Agent Duck Engine** là component bên thứ ba được bundle sẵn — không phải tác giả viết, và không nên ghi là đã viết.

---

## 7. Những điểm cần lưu ý khi đưa vào CV

- **Chưa notarize.** App ký bằng Apple Development cert (hoặc ad-hoc nếu máy không có cert), chưa qua Apple notarization. README ghi rõ đây là kế hoạch khi có Apple Developer Program trả phí, và phần đó "chưa có trong code". Đừng ghi "notarized" trong CV.
- **`.xpi` chưa xác minh.** README quảng cáo hỗ trợ `.xpi` nhưng không có đường code nào xử lý nó. Nếu đưa vào CV, chỉ nên ghi `.crx`, `.zip`, thư mục unpacked, link Chrome Web Store.
- **Số browser:** code hỗ trợ 9 biến thể, README marketing 6. Dùng 9 nếu muốn chính xác theo code, 6 nếu muốn khớp tài liệu người dùng.
- **Repo private.** Bản build và appcast nằm ở repo public riêng; repo source là private. Nếu CV cần link, dùng trang release public.
- **Tên gọi:** chuỗi đổi tên là Viaduct OpenGUI (1.4.0) → Vibeduck (1.5.0) → Agent Duck (2.0.5-beta trở đi). Bundle id vẫn là `com.smithwinter.vibeduck` vì lý do migration.
- **Số liệu LOC** đếm bằng `cat | wc -l`, tức tính cả dòng trắng và comment. Nếu cần số "dòng code thực" thì phải chạy thêm một bộ đếm khác — chưa làm.

---

Status: DONE
Summary: Đã tạo báo cáo dữ kiện CV tại `plans/reports/research-261112-1525-cv-facts.md` với 6 phần, mọi con số kèm lệnh nguồn, không có email/secret/tên upstream; đã đánh dấu rõ hai điểm chưa xác minh là `.xpi` và notarization.
