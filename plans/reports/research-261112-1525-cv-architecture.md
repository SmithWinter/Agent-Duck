# Agent Duck (Vibeduck) — Kiến trúc & các bài toán kỹ thuật đã giải

**Mục đích:** tư liệu cho CV / portfolio PDF. Tập trung vào kiến trúc và các vấn đề kỹ thuật
đã giải, không lặp lại phần tính năng / stack / số liệu (một agent khác phụ trách).

**Phạm vi đã đọc:** `Sources/` (toàn bộ 22.785 dòng Swift), `Extension/`, `Resources/`
(gồm `Resources/bin/fetch-engine.sh`, `fetch-node.sh`), `project.yml`, `build.sh`,
`scripts/`, `Tests/`, `CHANGELOG.md`, `git log --stat` (234 commit).

**Quy ước:**
- Mọi khẳng định đều kèm đường dẫn file (tương đối từ gốc repo) hoặc hash commit.
- Mục nào không kiểm chứng được từ repo thì ghi rõ **chưa xác minh**.
- Engine chuyển đổi là thành phần đóng gói có nguồn gốc bên thứ ba, trong báo cáo này gọi là
  **Agent Duck Engine** / **Vibeduck Engine**. Báo cáo chỉ mô tả phần tích hợp của chủ dự án
  quanh engine, không mô tả và không nhận là đã viết logic chuyển đổi của engine.

---

## 1. Bản đồ module

### 1.1 Tầng lõi — `Sources/Core/`

Hạ tầng dùng chung, không phụ thuộc SwiftUI. Đây là nơi tập trung các bất biến an toàn.

| File | Trách nhiệm | Điểm đáng chú ý |
|---|---|---|
| `Core/ProcessSupervisor.swift` (549 dòng) | Chủ sở hữu duy nhất mọi tiến trình con: `posix_spawn`, mỗi con một process group riêng, gom stdout+stderr về một serial queue, timeout, cancel, registry các run đang sống, `terminateAll(wait:)` khi thoát app | `killGrace = 5s` (SIGTERM→SIGKILL), `eofGrace = 2s` cho grandchild giữ pipe, `waitid(WNOWAIT)` giữ zombie để pid/process-group không bị tái sử dụng trước tín hiệu cuối |
| `Core/CLILease.swift` | `actor` giữ "engine slot": engine chỉ chạy một job tại một thời điểm | Token chỉ lease tạo được; waiter FIFO; `attach(token, cancel:)` để cancel đúng job đang giữ slot; `holdChanges: AsyncStream<Bool>` cho UI |
| `Core/EnginePin.swift` | Nguồn duy nhất của version + `sha512` SRI của engine | 8 dòng, được `scripts/pin-engine.sh` ghi tự động |
| `Core/InputValidation.swift` | Biên giới dữ liệu không tin cậy: `ChromeExtensionID` (đúng 32 byte, chỉ `a`–`p`), `VibeduckURLRequest` parse `vibeduck://install` và `vibeduck://remove`, `InstallAuthorization` (token 128-bit mỗi lần chạy) | Validate một lần tại biên để id dùng được trong query string và tên file mà không cần escape lại |
| `Core/SafeUnzip.swift` (216 dòng) | Giải nén zip/`.crx` từ bên ngoài | Giới hạn 20.000 entry / 500 MB, kiểm tra listing trước khi ghi, xoá symlink trỏ ra ngoài thư mục đích, đo lại dung lượng sau khi giải nén, xoá đích khi lỗi |
| `Core/HistoryStore.swift` (461 dòng) | `history.json` có `schemaVersion`, `icons/<uuid>.png`, `backup/` | Root được inject nên test không chạm dữ liệu thật; test host có thư mục và `UserDefaults` suite riêng |
| `Core/ToolchainProbe.swift` | Đo trạng thái Xcode + danh sách team ký, cache lại | Đo off main actor, gộp nhiều caller vào một lần đo, invalidate khi app active trở lại |
| `Core/AppPaths.swift` | `~/Library/Application Support/<folder>` và `~/Library/Caches/<folder>` | Build `Dev` (bundle id kết thúc `.dev`) có thư mục riêng nên không đọc/migrate/xoá dữ liệu của bản cài thật |
| `Core/SafeName.swift`, `Core/Semver.swift`, `Core/SafariSettings.swift`, `Core/ConversionRequest.swift`, `Core/ConversionStats.swift` | Làm sạch tên file, so sánh semver, mở Safari Settings, mô hình request, `stats.json` (schema 2) | `ConversionStats` cố ý không lưu path, tên extension, hostname hay account; độ phân giải thời gian chỉ tới ngày |

### 1.2 Tầng thực thi engine — `Sources/CLIRunner.swift`, `Sources/Conversion/`

| File | Trách nhiệm |
|---|---|
| `CLIRunner.swift` (498 dòng) | Định vị `node` (ưu tiên bản bundle trong `.app`, fallback hệ thống), định vị `engine/dist/cli.js`, **feature-gate theo version engine** (`Feature.backgroundLaunch = 1.11.8`, `debugBuild = 1.12.0`, `panelQuery = 1.15.0`, `uninstall = 1.16.0`, `pageScript`/`bundleID = 1.18.0`), chẩn đoán Xcode thành 5 trạng thái, `run` (stream) và `runOnce` (async, timeout 300 s) |
| `Conversion/ConversionPipeline.swift` | Một lượt chạy: nhận slot qua `CLILease`, đọc output engine, phát `Event` (`line`/`phase`/`installed`/`exited`/`launchFailed`), `generation` để event của lượt cũ không lọt sang lượt mới, bảng `knownFailures` map lỗi engine sang copy key |
| `Conversion/SigningService.swift` | Câu trả lời về ký (team khả dụng, có Apple ID trong Xcode hay chưa) đọc qua `ToolchainProbe` |
| `Conversion/ConversionLog.swift`, `Conversion/LogRingBuffer.swift`, `Conversion/RunRecording.swift` | Log theo từng attempt, ring buffer giữ dòng mới nhất, ghi lại lượt chạy |
| `ConverterViewModel.swift` (946 dòng) + `+Lifecycle` / `+Logging` / `+Xcode` | Điều phối UI state; được tách thành các extension theo mối quan tâm (commit `c749ff0`) |

### 1.3 Tầng tính năng — `Sources/Features/`

| Nhóm | Thư mục | Trách nhiệm |
|---|---|---|
| Chuyển đổi & hàng đợi | `BatchConvert/`, `Shared/ConversionQueue.swift` | Hàng đợi tuần tự: mỗi item có `prepare()` chạy off main (tải từ store hoặc copy từ profile), `storeId`, `chromeId`, `settingsProfile`, log riêng, `retryable` |
| Nhập từ Chrome | `ChromeImport/` | Quét profile Chromium, liệt kê extension đã cài để chọn |
| Giữ cài đặt | `KeepSettings/` | Đọc LevelDB của Chrome (`LevelDBReader`, `Snappy`), dựng seed script, vá background hook, chép settings sang bản Safari |
| Ký lại | `Resign/ExtensionResigner.swift` (331 dòng) | Ký lại inside-out, giữ/khôi phục entitlements, đọc health của bundle |
| Sức khoẻ & báo lỗi | `Health/` | `ExtensionHealthMonitor`, `CertificateExpiryMonitor`, `DiagnosticsExport`, `LogRedactor`, `ReportExcerpt`, `ReportUploader`, `ReportStore`, `StatsReport`, `HealthBanner` |
| Cửa hàng Chrome | `StoreButton/`, `SafariAlternatives/`, `Main/WebStoreLink*.swift` | Nút "Add to Safari" trên trang store, cài lại appex qua `pluginkit`, bảng so sánh bản chính thức |
| Di trú | `Migration/` | `LegacyMigration` (đọc dữ liệu bản 1.x), `MigrationArchive` (manifest `formatVersion` 2, vẫn đọc `format` của bản cũ) |
| Giao diện | `Main/`, `Setup/`, `Intro/`, `About/`, `Advanced/`, `ExtensionDetail/`, `AgentMode/`, `Animation/`, `Sound/`, `Language/`, `Shortcuts/` | Màn hình chính, setup Xcode, What's New, Settings, chi tiết extension, chế độ Agent (hoạt cảnh + âm thanh), Shortcuts/Intents |
| Dùng chung | `Shared/` | `StatusItemController` (menu-bar), `MenuBarIconState`, `MenuBarMark`, `ActivationPolicy`, `ConversionQueueView`, `ExtensionRecovery`, `MenuBarDiagnostics` |

### 1.4 Tiến trình phụ & tiện ích hệ thống

| File | Vai trò |
|---|---|
| `Sources/App.swift` (647 dòng) | `@main`, `AppDelegate`, chính sách quit (hỏi khi đang chạy, luôn quit khi logout/restart), nhận `vibeduck://` qua `application(_:open:)` **chứ không** qua `.onOpenURL` (vì cửa sổ có thể đã đóng), buffer URL đến trước khi handler sẵn sàng, `TestHost` guard |
| `Sources/InstallProgressBridge.swift` | Cầu tiến trình app ↔ appex qua `DistributedNotificationCenter`, kèm ghi chú bảo mật: bus là system-wide không xác thực nên snapshot chỉ chứa state không nhạy cảm |
| `Sources/ExtensionUpdater.swift` (489 dòng) | `ChromeStore.downloadCRX` (fallback `prodversion` 138.0 → 9999.0 vì endpoint trả 204 rỗng khi bị gate, kiểm tra magic `Cr24`), poll hàng tuần, rebuild qua đúng đường CLI của một lần chuyển đổi |
| `Sources/Updater.swift`, `Sources/UpdatePolicy.swift` | Sparkle 2, hai feed, beta channel, hoãn relaunch khi đang chuyển đổi; `UpdatePolicy` là hàm thuần để test |
| `Sources/SigningAccount.swift` (444 dòng) | Đọc team/identity từ Keychain, đọc signature của bundle đã cài |
| `Sources/Feedback.swift`, `Sources/StoreButton.swift`, `Sources/SettingsView.swift`, `Sources/UserModeView.swift`, `Sources/Theme.swift` | Form phản hồi, nút store, Settings, màn hình theo mode, design tokens |

### 1.5 Safari Web Extension — `Extension/`

| File | Vai trò |
|---|---|
| `Extension/SafariWebExtensionHandler.swift` | `NSExtensionRequestHandling`: nhận native message, post request lên `DistributedNotificationCenter`, chờ reply JSON, lọc chỉ 6 key (`state`, `fraction`, `title`, `subtitle`, `failureCode`, `token`), timeout 2 s trả `{"state":"unreachable"}` |
| `Extension/Resources/manifest.json` | MV3, content script chỉ chạy trên `*://chromewebstore.google.com/*`, `permissions: activeTab, nativeMessaging` |
| `Extension/Resources/background.js` | Heartbeat `hello` mỗi lần Safari khởi động worker; relay progress/installed (content script không gọi được `sendNativeMessage` trong Safari) |
| `Extension/Resources/content.js` | Vẽ thanh tiến trình trên trang store, poll trạng thái |
| `Extension/Resources/_locales/{en,vi}/messages.json` | Bản địa hoá tên/mô tả extension |

### 1.6 Tài nguyên & build

| Đường dẫn | Vai trò |
|---|---|
| `Resources/bin/fetch-engine.sh` (5.584 B) | Tải engine đã pin từ release riêng, verify `sha512` SRI **trước khi** giải nén, kiểm tra `package.json` đúng version, cache `.build/engine-cache` (verify lại mỗi lần dùng), ghi stamp `.pinned`, idempotent, resolve `gh` bằng đường dẫn tuyệt đối vì Xcode build script không có PATH của shell |
| `Resources/bin/fetch-node.sh` | Tải node chính thức arm64 + x64, verify SHA-256 đã pin **và** SHA-256 trong `SHASUMS256.txt` (file này được kiểm chữ ký gpg khi có gpg), `lipo` thành một binary universal |
| `Resources/engine/` | Engine đã bundle (gitignore, sinh lúc build), giữ nguyên layout `dist/cli.js` |
| `Resources/Localization/` | `en.lproj`, `vi.lproj` + `copy/*.json` (14 file nguồn) |
| `Resources/Marks/`, `Resources/MenuBar/`, `Resources/Sounds/` | Icon theo mode, template menu-bar 1x/@2x, âm thanh UI |
| `project.yml` (11.447 B) | XcodeGen spec: 3 target (`Vibeduck`, `VibeduckExtension`, `VibeduckTests`), preBuild "Fetch Node"/"Fetch Engine", postBuild stamp version vào `manifest.json` và stamp native host id vào `background.js` |
| `build.sh` | Build + ký + cài bản dev vào `/Applications`, ký inside-out, chỉ `pkill` đúng app đã cài (không giết bản Dev chạy cùng tên) |
| `scripts/release.sh` (39 KB) | Pipeline phát hành 10 bước (xem §4.3) |
| `scripts/re-sign.sh`, `scripts/pin-engine.sh`, `scripts/gen-copy.py`, `scripts/gen-sounds.py` | Ký lại hàng loạt, bump pin engine, sinh bảng copy, sinh âm thanh |
| `scripts/test-release-dry-run.sh`, `scripts/test-appcast-insert.sh` | Test cho chính script phát hành |
| `dmg/` | Layout DMG (`make-dmg.sh`, background 1x/@2x/TIFF) + `update-policy-selfcheck.swift` |

### 1.7 Kiểm thử — `Tests/`

66 file, 664 hàm `test`. Đáng chú ý: `ProcessSupervisorTests` (18 case, có fixture shell
thật trong `Tests/Fixtures/fake-cli/`), `ConversionQueueFlowTests` (26 KB), `HistoryStoreTests`
(31 KB), `ArchiveSlotMigrationTests` (22 KB), `LocalizationParityTests`, `BundledEngineTests`,
`ReportUploaderTests`, `LogRedactorTests`, `MenuBarIconStateTests`.

### 1.8 Các thành phần nói chuyện với nhau thế nào

**(a) App → engine (tiến trình con).**
`ConverterViewModel` → `ConversionPipeline.start(args:)` → `CLILease.acquire(owner: .conversion)`
→ `CLIRunner.run` → `ProcessSupervisor.start(node, [cli.js, …args])`.
`CLIRunner.invocation` đặt `cwd` = thư mục gốc engine (để template tương đối phân giải được) và
mở rộng `PATH` cho tool Xcode. Callback `onLine`/`onExit` được đẩy về main queue, và supervisor
đảm bảo dòng cuối luôn đến trước `onExit`. Mọi tiến trình khác (`codesign`, `security`,
`xcrun`, `xcodebuild`, `pluginkit`, `lsregister`, `xattr`) cũng đi qua cùng supervisor
(commit `4862fb5`).

**(b) App → toolchain Xcode/codesign.**
`CLIRunner.xcodeStatus()` phân biệt 5 trạng thái (`ready`, `notInstalled`, `notSelected`,
`setupIncomplete`, `installIncomplete`) vì `xcrun --find` gộp "chưa accept license" và
"không có packager" vào cùng một mã lỗi im lặng; `xcodebuild -checkFirstLaunchStatus` phủ
nửa còn lại. `ExtensionResigner` gọi `codesign`/`security`/`xattr`/`lsregister` qua supervisor
và đọc lại signature bằng Security framework.

**(c) App ↔ Safari extension.**
Appex bị sandbox và chỉ sống trong một `beginRequest`, nên không đọc được file của app và
không giữ được kết nối. Kênh là `DistributedNotificationCenter` với tên scoped theo bundle id
(`<app-id>.progress.request` / `.progress.state` / `.storebutton.alive`), nên bản Dev và bản
release không trả lời nhầm nhau. Appex post request → app trả JSON snapshot → appex lọc key →
`completeRequest`. Không có reply trong 2 s thì trả `unreachable`, **không** trả
`installed: false` (commit `f4a0b82`).

**(d) App ↔ trang Chrome Web Store.**
`content.js` (chỉ trên `chromewebstore.google.com`) → `background.js` → native message →
appex → app. Chiều ngược lại: app mở `vibeduck://install?id=…&token=…`; trang web đọc token
từ snapshot nhưng không đọc được bus, nên request không có token đúng buộc phải hỏi người dùng
(`InstallAuthorization.decide`). `vibeduck://remove` luôn hỏi trước.

**(e) Lưu trữ.**
`history.json` (`schemaVersion`, `records`, `legacyImported`) + `icons/<uuid>.png` + `backup/`
+ archive source theo từng record; `stats.json` (schema 2) cạnh đó; `Reports/` cho báo cáo
không gửi được; `UserDefaults` cho `updates.betaChannel`, danh sách cảnh báo đã thông báo, và
key lịch sử 1.x (giữ lại để rollback về 1.x vẫn thấy dữ liệu). `Caches/` cho bản staged và
`.crx` đã tải.

---

## 2. Sơ đồ kiến trúc (mô tả để vẽ SVG)

### 2.1 Danh sách box

| ID | Nhãn | Nhóm |
|---|---|---|
| A | `App.swift` / `AppDelegate` — vòng đời, quit policy, URL scheme | App shell |
| B | `StatusItemController` + `MenuBarIconState` + `MenuBarMark` | App shell |
| C | `ConverterViewModel` (+ Lifecycle/Logging/Xcode) | Điều phối |
| D | `ConversionQueue` (batch tuần tự) | Điều phối |
| E | `ConversionPipeline` | Engine |
| F | `CLILease` (actor, 1 slot) | Engine |
| G | `CLIRunner` (node + `dist/cli.js`, feature-gate) | Engine |
| H | `ProcessSupervisor` (posix_spawn, process group, pipe drain) | Hạ tầng |
| I | `ToolchainProbe` / `SigningService` / `SigningAccount` | Toolchain |
| J | `ExtensionResigner` (codesign inside-out) | Toolchain |
| K | `ExtensionHealthMonitor` + `CertificateExpiryMonitor` | Sức khoẻ |
| L | `ConversionHistory` + `HistoryStore` + `ConversionStatsStore` | Dữ liệu |
| M | `InstallProgressBridge` | Cầu nối |
| N | `ReportExcerpt` → `LogRedactor` → `ReportUploader` / `ReportStore` | Báo lỗi |
| O | `Updater` (Sparkle 2, 2 feed) | Cập nhật |
| P | `ExtensionUpdater` + `ChromeStore` (poll tuần, rebuild) | Cập nhật |
| Q | `KeepSettings`: `LevelDBReader` + `Snappy` + `SeedScriptBuilder` | Dữ liệu |
| R | `VibeduckExtension.appex` + `background.js` + `content.js` | Extension |
| S | `node` + `engine/dist/cli.js` (bundle, pin sha512) | Tiến trình ngoài |
| T | Toolchain macOS: `xcodebuild`, `safari-web-extension-packager`, `codesign`, `security`, `pluginkit`, `lsregister` | Tiến trình ngoài |
| U | `~/Applications/<Tên>.app` + `Contents/PlugIns/*.appex` (kết quả chuyển đổi) | Đầu ra |
| V | Safari (nạp extension đã ký) | Đầu ra |
| W | Form endpoint (HTTPS, chỉ khi người dùng bấm gửi) | Mạng |
| X | Feed appcast + DMG trên repo phát hành công khai | Mạng |

### 2.2 Danh sách mũi tên

| Từ → Đến | Nhãn |
|---|---|
| A → B | khởi tạo status item |
| A → C | bootstrap, nhận `vibeduck://` |
| C → D | một lượt hoặc batch |
| C → E | `start(args:)` |
| D → E | từng item tuần tự |
| E → F | `acquire` / `release` / `attach(cancel)` |
| F → G | cấp slot |
| G → H | `start(node, args)` |
| H → S | `posix_spawn` + pipe |
| S → U | engine build + cài app host |
| C → J | ký lại sau khi engine cài |
| J → T | `codesign`, `security`, `xattr`, `lsregister` |
| J → I | đọc team/identity |
| I → T | `xcrun`, `xcodebuild -checkFirstLaunchStatus` |
| K → J | `health(appPath:)` (đọc signature in-process) |
| K → T | `pluginkit -m` (registration) |
| C → L | thêm/sửa record, archive source |
| L → Q | đọc settings Chrome để seed |
| C → M | publish snapshot tiến trình |
| R → M | native message → distributed notification (2 chiều) |
| U → V | Safari nạp appex đã ký |
| C → N | khi thất bại: excerpt → redact → upload |
| N → W | 1 POST, chỉ khi bấm gửi |
| N → L | ghi `Reports/` khi gửi lỗi |
| O → X | kiểm tra feed, tải DMG |
| P → G | rebuild qua cùng đường CLI |
| P → L | cập nhật record sau rebuild |

### 2.3 Gợi ý bố cục

Ba dải ngang: **trong app** (A–Q) ở giữa, **tiến trình ngoài** (S, T) ở dưới, **đầu ra/mạng**
(U, V, W, X) ở trên. `ProcessSupervisor` (H) nên là một box cao chạy dọc, vì mọi tiến trình
(S và T) đều đi qua nó. `CLILease` (F) đặt giữa C/D và G để thấy rõ "một slot duy nhất".
Đường R↔M vẽ nét đứt để phân biệt với lời gọi hàm trong tiến trình.

**Không vẽ** mũi tên R → T: appex bị sandbox và chỉ sống trong một request, nên nó không gọi
toolchain trực tiếp — mọi thứ đi qua M.

---

## 3. Engineering highlights

### H1. Tự viết lớp giám sát tiến trình con thay vì dùng `Process`

- **Vấn đề.** Engine chạy dưới `node`, và `node` lại gọi `xcodebuild` — một cây tiến trình.
  `Foundation.Process` không quản lý process group, không đảm bảo thứ tự giữa hai pipe, và
  cancel một cây con là chuyện phải tự làm. Hệ quả thực tế: pipe đầy làm treo, cancel để lại
  `xcodebuild` mồ côi, và một `killpg` muộn có thể bắn vào process-group id đã bị tái sử dụng.
- **Cách làm.** `ProcessSupervisor` (`Sources/Core/ProcessSupervisor.swift`) spawn bằng
  `posix_spawn` với `POSIX_SPAWN_SETPGROUP`, drain stdout và stderr trên **một** serial queue
  nên không có race giữa hai stream; một run chỉ kết thúc khi con đã thoát **và** pipe đã đóng,
  với `eofGrace = 2 s` cho grandchild giữ pipe. Cancel/timeout gửi SIGTERM cho cả group, sau
  `killGrace = 5 s` là SIGKILL. Registry `live: [pid_t: ProcessRun]` cho phép
  `terminateAll(wait:)` dừng mọi group khi app thoát. Commit `6c1debd` sửa đúng lớp lỗi tinh
  vi nhất: dùng `waitid(..., WNOWAIT)` để con **không** bị reap trước tín hiệu cuối, nhờ đó pid
  và process-group id vẫn bị giữ chỗ.
- **Kết quả.** 18 test trong `Tests/ProcessSupervisorTests.swift` phủ burst giữ mọi dòng, cancel
  dừng cả group, SIGTERM bị bỏ qua thì escalate, stderr đầy trước stdout không deadlock,
  grandchild giữ pipe, timeout, cancel task gọi, và binary không tồn tại. Fixture là shell thật
  (`Tests/Fixtures/fake-cli/`), không phải mock.
- **Bằng chứng.** `Sources/Core/ProcessSupervisor.swift`, `Tests/ProcessSupervisorTests.swift`,
  commit `7576f86`, `6c1debd`, `4862fb5`.

### H2. Tuần tự hoá "engine slot" bằng actor, với cancel đúng chủ

- **Vấn đề.** Ba luồng cùng muốn engine: chuyển đổi của người dùng, rebuild tự động từ Chrome
  Web Store, và truy vấn một lần. Engine chỉ chạy được một job. Cách sai phổ biến là một cờ
  `isRunning` — nó không xếp hàng, và một cancel đến muộn sẽ giết job của người kế tiếp.
- **Cách làm.** `CLILease` (`Sources/Core/CLILease.swift`) là `actor` giữ một `Holder` gồm
  `Token` (chỉ lease tạo được) và closure `cancel`. `acquire(owner:)` xếp waiter theo thứ tự
  đến; `release(token)` từ chối token không phải chủ hiện tại (`assertionFailure`); `cancel(token)`
  chỉ tác động nếu token **vẫn** là chủ, nên cancel muộn không bao giờ chạm job sau.
  `holdChanges: AsyncStream<Bool>` cho UI biết khi nào disable điều khiển engine.
  `ConversionPipeline` thêm `generation` để event của attempt cũ bị bỏ, và chờ `releasing` của
  lượt trước trước khi bắt đầu lượt mới (commit `f3460b2`).
- **Kết quả.** Không còn cảnh hai job chồng nhau; cancel một lượt không ảnh hưởng lượt khác;
  UI phản ánh đúng trạng thái slot. Test: `ProcessSupervisorTests` (lease section),
  `ConversionQueueFlowTests`.
- **Bằng chứng.** `Sources/Core/CLILease.swift`, `Sources/Conversion/ConversionPipeline.swift`,
  commit `7576f86`, `f3460b2`.

### H3. Sửa lỗi menu-bar ngốn CPU và RAM (bản 2.0.1)

- **Vấn đề.** Label của status item dùng `TimelineView` và `@ObservedObject` trên **toàn bộ**
  `ConverterViewModel`. Mỗi dòng log của engine → re-render → rasterize lại icon → set
  `statusItem.button.image` lần nữa. Mỗi lần set làm **sinh thêm layout constraint** cho status
  bar mà không giải phóng. Kết quả: ăn trọn một core, RAM tăng theo gigabyte, và chính vòng
  lặp đó làm conversion bị treo.
- **Cách làm.** Tách ra `MenuBarIconState` (`Sources/Features/Shared/MenuBarIconState.swift`):
  một `@Published look` chỉ republish khi **hình vẽ** đổi (`removeDuplicates` trên
  `CombineLatest4(mode, needsAttention, updateAvailable, pulsing)` + phase). Nhịp "đang làm việc"
  là hai biến thể **đã render sẵn**, đảo nhau bằng timer trên main run loop, chỉ chạy khi đang
  chuyển đổi **và** Reduce Motion tắt. Chấm "có bản cập nhật" trở thành một biến thể ảnh cache
  thay vì overlay SwiftUI. `MenuBarMark.image(for:)` cache theo `Look`.
- **Kết quả.** Status item chỉ được set lại khi hình đổi; hết rò rỉ constraint; conversion
  không còn bị treo. Ghi nhận trong `CHANGELOG.md` mục 2.0.1 ("no longer gets stuck using your
  whole processor"). Test: `Tests/MenuBarIconStateTests.swift` (181 dòng) kiểm tra bảng
  `look(mode:needsAttention:updateAvailable:pulsing:dimmed:)` và việc pulse chỉ chạy khi cần.
- **Bằng chứng.** commit `0ec9348`, `Sources/Features/Shared/MenuBarIconState.swift`,
  `Sources/Features/Shared/MenuBarMark.swift`, `Tests/MenuBarIconStateTests.swift`,
  `CHANGELOG.md` (mục 2.0.1).

### H4. Chuỗi cung ứng build: pin engine bằng sha512, bundle node universal, gate minos

- **Vấn đề.** Trước 2.0.1 app tải engine lúc chạy và tự kiểm tra/sửa (`Sources/CLIUpdater.swift`,
  đã bị xoá trong `7dbb252`). Nghĩa là: cần mạng cho lần chuyển đổi đầu, engine có thể bị thay
  giữa các lần chạy, và một lần cài hỏng làm cả app không dùng được. Bản thân engine cũng cần
  một runtime `node` mà người dùng không phải cài.
- **Cách làm.**
  1. `Sources/Core/EnginePin.swift` là **nơi duy nhất** đặt version + `sha512` SRI.
  2. `Resources/bin/fetch-engine.sh` chạy ở preBuild: verify SRI **trước khi** giải nén, kiểm
     tra `package.json` đúng version, cache `.build/engine-cache` nhưng **verify lại** mỗi lần
     đọc cache, ghi stamp `.pinned`, idempotent, và resolve `gh` bằng đường dẫn tuyệt đối vì
     Xcode build script không có PATH của shell người dùng.
  3. `scripts/pin-engine.sh` tải asset, tự tính SRI, kiểm version, rồi rewrite `EnginePin.swift`
     và in diff — bump pin là một hành động có chủ ý, không phải sửa tay.
  4. `Resources/bin/fetch-node.sh` tải node arm64 + x64, verify SHA-256 đã pin **và** SHA-256
     trong `SHASUMS256.txt` (kiểm chữ ký gpg khi có), rồi `lipo` thành binary universal.
  5. `scripts/release.sh` có `check_node_minos()`: đọc `LC_BUILD_VERSION`/`LC_VERSION_MIN_MACOSX`
     của node bằng `otool`, so với `LSMinimumSystemVersion` của app, và **dừng release** nếu
     node đòi macOS mới hơn. Đây là lý do `project.yml` đặt deployment target 13.5.
- **Kết quả.** Lần chuyển đổi đầu không cần mạng; engine không thể bị thay ngoài ý muốn; app
  chạy trên cả Intel và Apple Silicon với runtime đi kèm; một thay đổi âm thầm của Xcode về
  `ARCHS` không làm rơi Intel (ARCHS được khai báo tường minh ở cấp project).
- **Bằng chứng.** `Resources/bin/fetch-engine.sh`, `Resources/bin/fetch-node.sh`,
  `Sources/Core/EnginePin.swift`, `scripts/pin-engine.sh`, `scripts/release.sh`
  (`check_node_minos`), `project.yml` (`preBuildScripts`, `ARCHS`), commit `7dbb252`,
  `692d3a9`, `6614e8b`, `5d9f26d`, `82b4ce6`.

### H5. Ký lại extension giữ nguyên entitlements (trong app và bằng script)

- **Vấn đề.** Extension chuyển đổi ra bị ad-hoc sign → Safari tắt nó mỗi lần thoát app. Nếu
  ký lại mà làm mất `com.apple.security.app-sandbox` thì Safari **không nạp** appex nữa, và
  triệu chứng giống hệt "chưa cài". Ký sai thứ tự (app trước appex) cũng làm hỏng bundle.
- **Cách làm.** `ExtensionResigner` (`Sources/Features/Resign/ExtensionResigner.swift`) làm
  đúng từng bước của `scripts/re-sign.sh`: `xattr -cr` trước (quarantine làm `codesign` từ
  chối), rồi ký **inside-out** (từng `.appex` trước, app sau). Với mỗi bundle, đọc
  entitlements hiện tại bằng `codesign -d --entitlements :-`; nếu đã có sandbox thì **giữ
  nguyên**, nếu thiếu thì khôi phục bộ Safari tối thiểu (sandbox + user-selected read-only +
  network client). Sau khi ký, đọc lại entitlements và **ném lỗi** nếu sandbox biến mất, rồi
  `lsregister -f`. Chọn identity: ưu tiên chứng chỉ cùng team với app, map SHA-1 identity →
  team OU qua Security framework (`SecIdentityCopyCertificate` + `Insecure.SHA1` trên DER, vì
  `security find-identity` đặt tên identity bằng SHA-1 đó).
- **Kết quả.** Extension giữ được chữ ký qua các lần rebuild; trường hợp xấu nhất (không có
  chứng chỉ) được xử lý tường minh bằng ad-hoc + cảnh báo, không im lặng. Cùng logic có sẵn
  dạng CLI trong `scripts/re-sign.sh` cho người dùng terminal.
- **Bằng chứng.** `Sources/Features/Resign/ExtensionResigner.swift`, `scripts/re-sign.sh`,
  commit `551f7bc`, `fdfb2f3`, `3a45d1c`.

### H6. Giám sát sức khoẻ extension theo đúng cách Safari từ chối

- **Vấn đề.** "Extension không chạy" có ít nhất bốn nguyên nhân khác nhau, và Safari không nói
  nguyên nhân nào. Người dùng chỉ thấy im lặng.
- **Cách làm.** `ExtensionResigner.Health` là enum 5 trạng thái: `ok`, `adHoc`,
  `missingSandbox`, `unsigned`, `notRegistered`. `health(appPath:)` đọc signature **in-process**
  bằng Security framework (`SecCodeCopySigningInformation`, kiểm `kSecCodeInfoFlags` cho ad-hoc
  và `kSecCodeInfoEntitlementsDict` cho sandbox) thay vì spawn `codesign` cho mỗi dòng UI; chỉ
  riêng kiểm tra registration mới spawn `pluginkit`. Thứ tự kiểm tra có chủ ý: **sandbox trước**
  ad-hoc, vì thiếu sandbox là lỗi Safari ẩn đi. `ExtensionHealthMonitor` chạy scan off main,
  không cho hai scan chồng nhau (request đến giữa scan sẽ chạy lại sau), timer 6 giờ, hoãn 20 s
  lúc launch và 10 s sau một lần chuyển đổi (vì CLI còn đang đăng ký với Safari), và chỉ thông
  báo cặp `record:problem` **mới** — cặp đã hết thì bị xoá khỏi tập đã thông báo để lần tái phát
  vẫn được báo.
- **Kết quả.** Mỗi extension có một câu giải thích cụ thể thay vì "không hoạt động"; badge
  menu-bar và banner Settings dùng chung một nguồn; không có thông báo lặp.
- **Bằng chứng.** `Sources/Features/Health/ExtensionHealthMonitor.swift`,
  `Sources/Features/Resign/ExtensionResigner.swift` (`health`, `isRegistered`),
  `Sources/Features/Health/HealthBanner.swift`, commit `33ae106`, `d93310f`, `7257d50`.

### H7. Báo lỗi một nút: cắt log, khử định danh, gửi một lần

- **Vấn đề.** Một lần chuyển đổi thất bại sinh hàng nghìn dòng `xcodebuild`; form endpoint có
  giới hạn payload; và log bắt đầu bằng đường dẫn `/Users/<tên>/…` — tức là tên tài khoản và
  tên thư mục riêng của người dùng. Gửi nguyên là vừa bị từ chối vì kích thước, vừa rò rỉ định
  danh. Đồng thời không được gửi gì khi người dùng chưa bấm.
- **Cách làm.** Ba tầng tách biệt, mỗi tầng là hàm thuần nên test được:
  1. `ReportExcerpt.keyLines` — giữ 5 dòng đầu, 40 dòng cuối, và **mọi** dòng mang tín hiệu lỗi
     (`error`, `failed`, `fatal`, `denied`, `✗`, …), cap 300 dòng, giữ thứ tự gốc, không trùng;
     nếu vượt cap thì **phần đuôi sống sót** vì đó là chỗ nói cách kết thúc.
  2. `LogRedactor.redact` — thay path có nháy trước, rồi path trần (dừng ở flag chứ không dừng
     ở space, vì engine nối tham số bằng space nên path có space đến không nháy), rồi tên trong
     signing identity (`Apple Development: <name> (TEAMID)` — giữ team id vì đó là thứ cần đọc),
     cuối cùng là tên tài khoản theo whole-word với ngưỡng 3 ký tự (để `duc` không ăn `Duck`).
  3. `ReportUploader` — payload 7 field **toàn text** (object lồng sẽ đến inbox thành một dòng
     JSON), một POST, `2xx` là thành công duy nhất, timeout 15 s, không retry. Gửi lỗi thì
     `ReportStore` ghi file vào `Application Support/…/Reports/` và form nói rõ đường dẫn.
- **Kết quả.** Báo cáo vừa giới hạn kích thước vừa không mang định danh; người dùng luôn có một
  đường dự phòng; không có request nào ngoài ý muốn.
- **Bằng chứng.** `Sources/Features/Health/ReportExcerpt.swift`,
  `Sources/Features/Health/LogRedactor.swift`, `Sources/Features/Health/ReportUploader.swift`,
  `Sources/Features/Health/ReportStore.swift`, `Sources/Features/Health/DiagnosticsExport.swift`,
  `Tests/ReportExcerptTests.swift`, `Tests/LogRedactorTests.swift`, `Tests/ReportUploaderTests.swift`,
  commit `17b8be1`, `b9eb783`, `1550f08`, `88d83ae`.

### H8. Đọc LevelDB + giải nén Snappy để mang cài đặt extension từ Chrome sang

- **Vấn đề.** Chrome lưu storage của extension trong LevelDB (`Local Extension Settings/<id>`),
  và LevelDB nén block bằng Snappy. Không có API công khai; thư mục thật đang bị Chrome giữ mở.
  Muốn "mang cài đặt sang" thì phải đọc được định dạng đó, an toàn với dữ liệu hỏng.
- **Cách làm.** `LevelDBReader` (`Sources/Features/KeepSettings/LevelDBReader.swift`, 468 dòng)
  đọc `*.log` (write-ahead), `*.ldb`/`*.sst` (sorted table) và `MANIFEST` để biết file nào còn
  sống; merge theo sequence number để lấy giá trị mới nhất và bỏ key đã xoá. Khi `MANIFEST` liệt
  kê một table không tồn tại (copy bắt được lúc compaction đang chạy), nó **quay về đọc mọi file
  có mặt** — lựa chọn an toàn hơn. `Snappy.decompress` (`Snappy.swift`) là decoder chỉ-đọc, kiểm
  tra mọi độ dài và offset trước khi dùng, và từ chối preamble khai báo lớn hơn ~32× input để
  một header hỏng không thành allocation khổng lồ. `SettingsCarryOver` cap snapshot 5 MB (vì seed
  script inline toàn bộ vào background script), và **không bao giờ** làm hỏng một lần chuyển
  đổi: xấu nhất là chuyển không kèm cài đặt, kèm một dòng log giải thích.
- **Kết quả.** Cài đặt extension sống sót qua lần chuyển sang Safari; dữ liệu hỏng thì báo lỗi
  có kiểu thay vì crash; không ghi gì vào store của Chrome.
- **Bằng chứng.** `Sources/Features/KeepSettings/LevelDBReader.swift`,
  `Sources/Features/KeepSettings/Snappy.swift`, `Sources/Features/KeepSettings/SettingsCarryOver.swift`,
  `Sources/Features/KeepSettings/SeedScriptBuilder.swift`,
  `Sources/Features/KeepSettings/BackgroundHookPatcher.swift`,
  `Tests/LevelDBReaderTests.swift`, `Tests/SnappyTests.swift`, `Tests/SeedScriptBuilderTests.swift`,
  `Tests/BackgroundHookPatcherTests.swift`, commit `3725716`, `2d86146`.

---

## 4. Thực hành chất lượng

### 4.1 Kiểm thử

- **Test bundle host trong app**, không phải test rời: `project.yml` đặt `TEST_HOST` +
  `BUNDLE_LOADER`, nên test dùng `@testable import Vibeduck` và chạm được type nội bộ.
- **Test host tự cô lập.** `TestHost.isRunning` (`Sources/App.swift`) chặn mọi việc khởi động
  chạm đĩa/mạng/login item. `HistoryStore.testHostState` cấp thư mục tạm **và** `UserDefaults`
  suite riêng, xoá sạch mỗi lần chạy; `TestHostWindowGuard` tắt autosave/restore cửa sổ để test
  không ghi vào preferences thật. Commit `22007fa`, `f95851b`.
- **Fixture là chương trình thật.** `Tests/Fixtures/fake-cli/` chứa `burst.sh`,
  `stderr-first.sh`, `ignore-term-sleep.sh`, `trap-term-sleep.sh`, `leave-grandchild.sh` — test
  supervisor chạy shell thật để kiểm tra hành vi tín hiệu, không mock.
- **Seam hàm thuần.** Các quyết định khó test được tách thành hàm thuần: `UpdatePolicy`
  (`versionChanged`, `dueForUpdateCheck`), `ReportExcerpt.keyLines`, `LogRedactor.redact`,
  `InstallAuthorization.decide`, `FailureCode.classify`, `MenuBarIconState.look`,
  `Updater.feedURL`/`keepsWaiting`, `Semver.isLess`.
- **Test cho chính script phát hành.** `scripts/test-release-dry-run.sh` chạy một lượt
  `--dry-run --resume` end-to-end trên repo tạm với `PATH` toàn stub, rồi khẳng định **không**
  có lời gọi `git push|tag|commit|clone|fetch`, `gh release`, `gh api -X`, `curl`, `hdiutil`.
  `scripts/test-appcast-insert.sh` kiểm `insert_appcast_item` trên feed giả, gồm trường hợp một
  bản official ghi vào **hai** feed.
- **Test bản địa hoá.** `Tests/LocalizationParityTests.swift` khẳng định `vi` phủ đúng tập key
  của `en` (thiếu key thì chuỗi im lặng rơi về tiếng Anh), và không key/value nào còn tên sản
  phẩm cũ.
- **Quy mô:** 66 file, 664 hàm test (`grep -c "func test" Tests/*.swift`).

### 4.2 Script và CI

- **Không có cấu hình CI trong repo** (không có `.github/`). Việc kiểm chứng là cục bộ:
  `xcodebuild test` trên scheme `Vibeduck` + hai script test ở trên. Có CI ở nơi khác hay không:
  **chưa xác minh**.
- **`build.sh`** là vòng lặp dev: đọc `MARKETING_VERSION` từ `project.yml` (để thông báo không
  lệch build), `fetch-engine.sh` → `xcodegen generate` → `xcodebuild` với
  `CODE_SIGNING_ALLOWED=NO` → `ditto` sang thư mục tạm → ký inside-out → `codesign --verify
  --deep` → thay `/Applications`. Chi tiết đáng chú ý: `pkill` chỉ khớp **đường dẫn tuyệt đối**
  của app đã cài (`^/Applications/Agent Duck[.]app/Contents/MacOS/Agent Duck( |$)`), nên bản Dev
  chạy cùng tên executable từ chỗ khác không bị giết (commit `7016871`).
- **`scripts/gen-copy.py`** sinh 4 bảng `.strings` từ 14 file JSON nguồn, sắp key để diff ổn
  định, và **fail** nếu một entry thiếu ngôn ngữ hoặc placeholder `%@`/`%d` khác nhau giữa các
  biến thể — vì call site truyền một bộ tham số cho mọi biến thể. `--check` được gọi trong
  preflight của release.

### 4.3 Pipeline phát hành (`scripts/release.sh`, 10 bước)

1. **Preflight** — chặn trước khi build: phải có chứng chỉ Apple Development (bản thật **không
   bao giờ** ad-hoc, vì designated requirement ad-hoc là cdhash và sẽ reset quyền privacy của
   người dùng mỗi lần update); đủ 13 tool; `gh auth`; quyền push repo phát hành; file khoá
   Sparkle phải mode `600`/`400`; `MARKETING_VERSION` khớp tham số; `gen-copy.py --check`;
   branch `main` và `HEAD == origin/main`; working tree sạch; version chưa có trong feed; build
   number **mới hơn** mọi item đã có; cả **4** file changelog đều có mục của version; tag chưa
   tồn tại ở commit khác.
2. **Build và ký** — inside-out: XPC services + `Updater.app` + `Autoupdate` của Sparkle, rồi
   `Sparkle.framework`, rồi appex với entitlements của nó, rồi app; `codesign --verify --deep
   --strict`.
3. **DMG** — `hdiutil`, layout riêng trong `dmg/`.
4. **Ký DMG cho Sparkle** — `sign_update` (EdDSA) lấy từ `SourcePackages/artifacts`, khoá đọc
   từ file, không nằm trong repo.
5. **Sinh item appcast** và chèn vào feed (official ghi cả `appcast.xml` và `appcast-beta.xml`;
   beta chỉ ghi feed beta).
6. **Publish DMG** lên repo phát hành công khai.
7. **Commit appcast, tag, push** repo nguồn.
8. **Publish feed** (kèm mirror sang feed Gist cũ mà các bản ≤ 1.6.2 còn đọc).
9. **Verify feed không cần credential** — tải lại và kiểm.
10. **Tạo release** cho repo nguồn.

Cơ chế đáng chú ý:
- **`--dry-run` không thể publish**: mọi hàm có side effect ngoài working tree đều hỏi
  `dry_run_skip()` trước, và `test-release-dry-run.sh` chứng minh điều đó bằng stub.
- **`--resume`**: chỉ chấp nhận khi `HEAD` đúng là commit `chore(release): publish <version>
  appcast` và tag chưa có hoặc trỏ đúng đó; không build lại, không upload lại DMG.
- **Quy tắc đặt version cho beta**: Sparkle so sánh bằng `sparkle:version` và bộ so sánh dừng ở
  dấu gạch đầu tiên, nên `2.0.5-beta` sẽ **bằng** `2.0.5`. Vì vậy hậu tố `-beta` chỉ để người
  đọc; feed và build number mang số trần; và một bản official phải mang số **kế tiếp**
  (`2.0.5-beta` → `2.0.6`). Preflight ép đúng điều này (commit `c2f8f77`).
- **Thứ tự có chủ ý**: DMG được publish và verify **trước** khi appcast được commit/tag/push, nên
  một lần chạy hỏng trước điểm đó không làm feed nào trỏ vào thứ không tồn tại.
- **Không có bước notarization** trong `scripts/release.sh` (không có `notarytool`/`stapler`
  trong file). Đây là quan sát từ mã, không phải suy đoán về quy trình bên ngoài.

### 4.4 Bản địa hoá (vi/en)

- Tiếng Anh là ngôn ngữ nguồn và là lookup key; tiếng Việt nằm trong `Resources/Localization/vi.lproj`
  (`project.yml` khai báo `developmentLanguage: en`, XcodeGen suy ra `knownRegions` từ `.lproj`).
- Nguồn là `Resources/Localization/copy/*.json` (14 file, mỗi file một khu vực màn hình để nhiều
  người sửa song song không đụng nhau), sinh ra 4 bảng: `Copy`/`CopyAgent` × `en`/`vi`. Chỉ bảng
  `.strings` đã sinh được đóng gói (`project.yml` loại `copy/**` khỏi target).
- **Hai "mode" ngôn ngữ**: Standard và Agent có bảng copy riêng, nên cùng một màn hình có hai
  giọng văn, chọn theo `AppMode`.
- `InfoPlist.strings` cho tên app hiển thị; `Extension/Resources/_locales/{en,vi}/messages.json`
  cho tên/mô tả của extension Safari.
- **Bốn changelog** (`CHANGELOG.md`, `.vi.md`, `.agent.md`, `.agent.vi.md`) — release preflight
  từ chối nếu một file thiếu mục của version, nên không bản nào bị bỏ lại phía sau.
- Kiểm tra tự động: `gen-copy.py --check` (preflight) + `LocalizationParityTests` (parity key,
  placeholder, tên sản phẩm cũ).

### 4.5 Điểm chưa xác minh

- Có CI/CD ngoài repo hay không: **chưa xác minh** (repo không có `.github/`).
- Notarization/stapling: **không thấy** trong `scripts/release.sh`; quy trình thực tế ngoài repo
  là **chưa xác minh**.
- Số người dùng, số extension đã chuyển đổi, tỉ lệ thành công: **chưa xác minh** (không có
  trong repo; `stats.json` chỉ tồn tại trên máy người dùng).
- Việc engine có vượt qua kiểm tra của Apple hay không: **chưa xác minh**.
