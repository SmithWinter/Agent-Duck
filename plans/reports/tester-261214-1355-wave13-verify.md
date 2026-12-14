# Wave 13 — Tester verify độc lập

Vai trò: Tester, không sửa code, không commit. Base `c429c48f..HEAD` = 22 commit
local chưa push (14 wave13-fix + 7 rename + 1 changelog PM) — xác nhận bằng
`git log --oneline c429c48f..HEAD` (22 dòng, khớp đúng danh sách hai report
Developer). Ngày verify: 2026-12-14.

## Tổng kết

| Nhóm | Kết quả |
|---|---|
| A — pin test có mặt và xanh | **A1–A10: PASS hết** |
| B — rename đúng và sạch | **B1–B7: PASS hết** |
| C — gate | **C1–C4: PASS hết** |
| D — C11 batch-test | **D1, D2: PASS** (10/10 extension PASS) |

## Nhóm A — pin test

Cách chạy: engine qua `swift test --package-path Engine`; app qua

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' \
  -derivedDataPath .build/ver-w13 PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost \
  -only-testing:VibeduckTests/{ReportStoreTests,DiagnosticsExportTests,CertificateExpiryStatusTests,AccessibilitySurfaceTests,SetupFlowTests,ExtensionHealthMonitorTests,ExtensionHealthMonitorFlowTests,CompatibilityRefusalTests,SigningAccountTests}
```

→ `Executed 107 tests, with 0 failures`, `** TEST SUCCEEDED **`, exit 0
(log `.build/w13-pin-tests.log`).

| AC | Pin test | Bằng chứng | Kết quả |
|---|---|---|---|
| A1 | `HostTemplateTests.testAnIconPathThatClimbsOutOfTheExtensionIsSkipped` (tên thật, report dev ghi tên hơi khác) | `Test Case ... passed (0.025 seconds)`; kèm `testAssemblyBuildsTheIconFromTheLargestDeclaredIcon` pass | **PASS** |
| A2 | `TransformTests.testParseCheckRejectsASourceWithANULByte` | pass; đọc test tại `Engine/Tests/EngineCLITests/TransformTests.swift:723-732`: assert `case let .failed(offset, message)`, `offset == 10`, message chứa "NUL" — có offset đúng như AC | **PASS** |
| A3 | `ReportStoreTests`: `testSavedReportCarriesTheTitleWhatHappenedAndTheStats`, `testSavedReportOmitsAnEmptyWhatHappened`, `testSavedReportAndPayloadCarryTheSameUserFields` | 3/3 pass trong run 107 test; `DiagnosticsExportTests` 11/11 pass | **PASS** |
| A4 | `CertificateExpiryStatusTests` hai nhánh `.app(URL)` / `.installPage` | 8/8 pass | **PASS** |
| A5 | `AccessibilitySurfaceTests.testConvertAgainIsDisabledWheneverANewFlowCannotStart` (`Tests/AccessibilitySurfaceTests.swift:129`, assert `menu.contains("canStartNewFlow")` tại `:139`) | 9/9 pass cả file | **PASS** |
| A6 | `SetupFlowTests.testFinishingWithImportHoldsTheBriefingUntilTheSheetCloses` (`Tests/SetupFlowTests.swift:72`) | 14/14 pass cả file | **PASS** |
| A7 | `ConfettiBurstTests.testHashIsDeterministic` | đọc `Tests/ConfettiBurstTests.swift:12-19`: mảng `expected` đúng **12** literal `(i, salt, value)`, so bằng `accuracy: 1e-9`; 3/3 pass | **PASS** |
| A8 | `ExtensionHealthMonitorTests` + `ExtensionHealthMonitorFlowTests` | 4 + 18 pass; grep `Tests/ExtensionHealthMonitorTests.swift`: không còn sleep 300ms (chỉ còn `:158` 10ms polling và `:432` 200ms canh khẳng định âm — dev report đã khai báo giữ nguyên), có `await monitor.scanTask?.value` tại `:272` | **PASS** |
| A9 | `CompatibilityRefusalTests` | 9/9 pass; fixtures dùng marker `"$ vibeduck-engine /Downloads/Ext.crx --install"` (file test dòng 12, 42, 53…) khớp marker mới | **PASS** |
| A10 | `SigningAccountTests.testTheShipsAdHocEngineIsReadAsAdHoc` (`Tests/SigningAccountTests.swift:248`) đọc chữ ký của `Resources/engine/vibeduck-engine` | 31/31 pass cả file | **PASS** |

## Nhóm B — rename

| AC | Bằng chứng | Kết quả |
|---|---|---|
| B1 | `project.yml`: `CFBundleURLName: com.smithwinter.agentduck` (`:122`) và 6 id target app/dev/Extension/dev.Extension/widget/dev.widget đều `com.smithwinter.agentduck*` (`:134,151,271,277,339,344`, thêm tests `:359`); build phase sed `/usr/bin/sed -i '' "s/com\.smithwinter\.agentduck\.Extension/$PRODUCT_BUNDLE_IDENTIFIER/g"` (`:298`) + grep xác nhận (`:299-300`) | **PASS** |
| B2 | `Sources/Core/ConversionRequest.swift:34` `bundleIDPrefix = "com.agentduck."`; `Engine/Sources/EngineCore/Packaging.swift:820-826` default `com.agentduck.<slug>`; `HostTemplate/project.yml` `bundleIdPrefix: com.agentduck` + hai id `com.agentduck.hosttemplate(.appex)`, grep không còn `com.vibeduck` trong `HostTemplate/`; stamp đích ghi tại `Engine/Sources/EngineCore/HostTemplate.swift:272,286` (`CFBundleIdentifier: assembly.identifiers.app/.appex`) | **PASS** |
| B3 | `Sources/Features/Shared/ExtensionRecovery.swift:174-176`: `convertedBundleIDPrefixes = [ConversionRequest.bundleIDPrefix, "com.vibeduck.", "com.viaduct."]`; `:184` ba id một tên app; pin `Tests/ExtensionRecoveryTests.swift:165,184` xanh trong full gate (1178 test 0 fail) | **PASS** |
| B4 | Đọc `Sources/Features/Migration/LegacyMigration.swift`: `run()` gọi `migrateRenamedDomain()` **trước** `migrateDefaults()` với comment lý do (domain mới hơn thắng); đọc `persistentDomain(forName:)` của `previousBundleID = "com.smithwinter.vibeduck"`; one-way + idempotent qua cờ riêng `migratedFromPreviousBundleID`; hàm `carry()` guard cờ + defer set cờ; tầng rename chỉ skip `isSystemStateKey` (`Apple*`/`NS*`) nên **copy cả `SU*`** (SUFeedURL…) | **PASS** |
| B5 | `git grep` trên file track (ngoài `plans/`): `smithwinter.vibeduck` còn 5 hit, tất cả hợp lệ — `LegacyMigration.swift:18` (domain nguồn migration), `Tests/LegacyMigrationTests.swift:111` (pin), `docs/features/migration.md:17` (tài liệu migration), `CHANGELOG.agent.md:221` + `CHANGELOG.agent.vi.md:221` (entry lịch sử 3.0.14). `com.vibeduck` còn: `ExtensionRecovery.swift:10,175,184` (bộ ba tiền tố phải nhận), `ConversionRequest.swift:32` (doc comment legacy), `Tests/ExtensionRecoveryTests.swift:165,184` (pin), `scripts/re-sign.sh:80,88` (case chặn native gồm cả ba tiền tố), docs features/{shared,resign,health}.md + user-guide/suc-khoe-ky-lai-go-cai.md (liệt kê ba tiền tố), CHANGELOG 4 file (lịch sử 3.0.x), `appcast-beta.xml:1184,1202` (feed đã phát hành). **Không hit nào trong code sinh artifact mới** (Packaging.swift, HostTemplate project, conversion request đều agentduck) | **PASS** |
| B6 | Cả 4 file CHANGELOG.md/.vi.md/.agent.md/.agent.vi.md có `## Unreleased` trên `## 3.0.16` với đủ **4 bullet**: id app mới (b57f1bfc), stamp mới cho conversion (c12abe0a), settings mang sang một lần (d90cddca), cảnh báo Safari có thể liệt kê extension đang tắt + hướng dẫn bật lại; `grep -ci notarize` trong section Unreleased = 0 cho cả 4 file; giọng từng bản đúng (thường trung tính, agent bản ẩn dụ kho/trạm) | **PASS** |
| B7 | `AGENTS.md:140` nêu đúng `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost` như một **argument**; `scripts/test.sh:52` gán `TESTHOST_ARG="PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost"`, `:56` defaults testhost id mới | **PASS** |

## Nhóm C — gate

| AC | Lệnh | Output | Kết quả |
|---|---|---|---|
| C1a | `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (597 keys)`, rc=0 | PASS |
| C1b | `bash scripts/test-localization-literals.sh` | `108 String(localized:) literals, 373 vi keys` + `450 copy() literals, 597 copy keys`, hai dòng `ok:`, rc=0 | PASS |
| C2 | `python3 -I scripts/check-docs-anchors` | `ok docs anchors hold (638 anchors in 50 docs, 2 warning(s))`, rc=0; 2 warning đúng 2 anchor lịch sử `EnginePin.swift` (docs/adr/0001:42, docs/specs/compatibility-model.md:17 — file đã xoá, warning-only). Spot-check 3 anchor `UserModeView` re-pin: `UserModeView.swift:827` = `private func handleDrop(_ providers: [NSItemProvider]) -> Bool {` ✓; `:380` = `.modifier(Shake(phase: failShake))` ✓; `:225`/`:245` = `queue.showsWorkspaceGrid` ✓ | PASS |
| C3 | `swift test --package-path Engine` | `Executed 375 tests, with 3 tests skipped and 0 failures (0 unexpected) in 10.778` — đúng kỳ vọng 375/3/0 | PASS |
| C4 | `bash scripts/test.sh` (log `.build/w13-full-gate.log`) | `Executed 1178 tests, with 0 failures` → `** TEST SUCCEEDED **`; appcast writer ok; release dry run ok; re-sign refusal sweep ok; copy tables ok (597); localization literals ok; docs anchors ok (638, 2 warning cũ); batch test picker ok; `all green`; exit 0. Không gặp flake LaunchServices nên không cần retry | PASS |

## Nhóm D — batch-test (C11)

**D1.** `bash scripts/batch-test.sh` — lấy ngẫu nhiên **10 của 59** extension thật
từ Chrome Web Store (quét 10 trang listing/category), tải `.crx` update2 endpoint,
convert bằng engine template route, log JSONL stream tại
`.build/batch-test/20261214-125447/`, STATS.md/REPORTS.md tự viết lại. Script exit 0.

| # | id store | Extension (version) | Verdict | Thời gian | Ghi chú |
|---|---|---|---|---|---|
| 1 | bljkbinljmhdbipklfcljongikhmnneh | Rossum SA extension (0.648) | PASS | 159.7s | 4 transforms, 3 issues (background + sidepanel), 0 blocking |
| 2 | mihdfbecejheednfigjpdacgeilhlmnf | Huntr - Job Search Tracker & Autofill (2.0.45) | PASS | 131.2s | 2 transforms, 1 issue (background), 0 blocking |
| 3 | ofdlmmadalaoceafcekkkanigmdehbig | Earth 3D (4.0) | PASS | 1.5s | 3 transforms, 1 issue, 0 blocking |
| 4 | elfaihghhjjoknimpccccmkioofjjfkf | Evernote Web Clipper (2.12.1) | PASS | 416.3s | 3 transforms, 1 issue, 0 blocking |
| 5 | pioclpoplcdbaefihamjohnefbikjilc | Pinterest Love Pinterest Screenshot Saver++ (7.50.0) | PASS | 197.9s | 2 transforms, 1 issue, 0 blocking |
| 6 | nkabooldphfdjcbhcodblkfmigmpchhi | Text Expander By Ofi Khan (1.48) | PASS | 7.8s | 13 transforms, 2 issues, 0 blocking |
| 7 | difoiogjjojoaoomphldepapgpbgkhkb | Sider AI Sidebar with Chat & Browser Agent (5.35.11) | PASS | 2270.1s | 26 transforms, 3 issues, 0 blocking |
| 8 | mnoenlpahmfcppchhebadhknekjonilk | StayFree - Website Blocker, Web Usage Stats, Shorts Blocker (3.1.1) | PASS | 1.0s | 2 transforms, 1 issue, 0 blocking |
| 9 | blaaajhemilngeeffpbfkdjjoefldkok | LeechBlock NG (1.8) | PASS | 11.2s | 4 transforms, 1 issue, 0 blocking |
| 10 | icpgjfneehieebagbmdbhnlpiopdcmna | New Tab Redirect (3.1.6) | PASS | 22.4s | 2 transforms, 1 issue, 0 blocking |

**10/10 PASS, 0 FAIL, 0 ERROR** — không có lỗi nào để truy nguyên nhân. seqGaps = 0
trên mọi log (contract JSONL nguyên vẹn). Tổng transforms 59, issues 16, blocking 0.
Tất cả issues là warning đúng bản chất (background service worker → Safari
non-persistent page, sidePanel bị bỏ, web_accessible_resources trỏ file thiếu) —
không cái nào do wave 13.

**D2.** Kiểm chứng từ kết quả batch:

- **Prefix mới**: result event của cả 10 run mang `bundleID:
  com.agentduck.<slug>` (10 app + 10 appex), ví dụ
  `com.agentduck.huntr-job-search-tracker-autofill`,
  `com.agentduck.leechblock-ng`. Ngoài ra tôi chạy trực tiếp engine trên một
  CRX đã tải (`blaaajhemilngeeffpbfkdjjoefldkok.crx`, tên "IconCheck") và đọc
  `Info.plist` của app output: `CFBundleIdentifier =
  com.agentduck.iconcheck`, appex `com.agentduck.iconcheck.appex` — id stamp
  đúng tiền tố mới ở cả hai bundle.
- **Icon (E1 không sót icon hợp lệ)**: cả 10 extension đều khai báo
  `manifest.icons`/`default_icon`; không log nào có issue/warning về icon
  (engine có warning "unreadable icon" khi bỏ icon — pin
  `testAnUnreadableIconWarnsInsteadOfFailingTheConversion` — và warning đó
  vắng mặt); pin build icon `testAssemblyBuildsTheIconFromTheLargestDeclaredIcon`
  pass. App kiểm tra trực tiếp ở trên chứa
  `Contents/Resources/AppIcon.icns` (Mac OS X icon, 675281 bytes) dựng từ icon
  manifest của extension.
- **E2 fail-closed**: không extension nào fail `PARSE_CHECK_FAILED` — không có
  byte NUL thật trong mẫu; 10/10 đọc qua được. Pin A2 + offset đã chứng minh
  hành vi refuse-with-offset khi có NUL.
- **Đường tải .crx (F1/F2)**: 10/10 CRX tải thành công từ update2 endpoint,
  magic `Cr24` hợp lệ, convert xong — không STORE_DOWNLOAD_FAILED nào;
  timeout/huỷ download được pin ở `ExtensionUpdaterDownloadTests` (4 case,
  pass trong pin run).

## Quan sát thêm (không phải AC)

- Engine's temp assemble dir bị xoá khi run xong nên bằng chứng icon/id plist
  của batch lấy qua một lần chạy engine trực tiếp với poll-capture (đã dọn
  `/tmp/w13-icon-check` sau khi đọc).
- `/Applications/Agent Duck.app` trên máy chỉ được đọc (id
  `com.smithwinter.vibeduck` xác nhận là bản cũ), không cài lại, không đụng.
- Pin test app chạy kèm `defaults write com.smithwinter.agentduck.testhost
  AppleLanguages -array en` — đúng lều `scripts/test.sh` dùng cho testhost
  domain (không phải domain app cài).

Status: DONE
Summary: 22/22 acceptance criteria PASS — pin test engine (375/3/0) và app
(107/0) xanh, rename agentduck sạch theo grep hygiene, full gate 1178 test
0 fail all green, batch-test 10/10 extension thật PASS với bundle id
com.agentduck.* và icon dựng đúng.
Concerns/Blockers: không có blocker; một lưu ý ngoài AC — E3 (progress card
rewrite) vẫn không có pin test vì repo không có harness JS cho content.js,
cần QC ruling như Developer đã nêu.
