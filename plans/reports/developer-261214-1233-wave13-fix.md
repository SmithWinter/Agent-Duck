# Wave 13 — sửa finding từ bốn delegate review

Vai trò: Developer (single writer). Base `c429c48f`; 14 commit local trên `main`, chưa push.

## Bảng việc

| id | Thay đổi | Commit | Test pin | Red/green |
|---|---|---|---|---|
| E1 | `ReferencedPaths.normalise` thành `public`, cắt `..` theo kiểu lexical, trả nil khi vượt qua root; `HostTemplate.largestIcon` đi qua helper đó nên icon trỏ ra ngoài `assembly.root` bị bỏ qua, không gọi `sips` | `010722f5` | `HostTemplateTests.testIconsPointingOutsideTheExtensionAreSkipped` | red (icon `../ngoai.png` được chấp nhận) → green |
| M1 | `ReportStore.text(title:whatHappened:entries:report:)` dựng text dự phòng; `FeedbackSheet.saveInstead` truyền `trimmedTitle`, `whatHappened`, `entries` | `ca82ec81` | `ReportStoreTests` (3 case: đủ trường, thiếu whatHappened, header còn nguyên) + case payload/text cùng tập trường user | red (mất title + whatHappened + stats) → green |
| F1 | `ChromeStore.session` dùng `ExtensionDownload.configuration` (60s request / 300s resource); `downloadCRX(id:session:)` kiểm `Task.checkCancellation`; `ExtensionUpdater.downloadTask` bị `cancelRunningUpdate` huỷ | `818b8b91` | `ExtensionUpdaterDownloadTests` (4 case, `URLProtocol` stub: timeout resource ≤ 300, huỷ thì `isRunning` về false trong thời gian hữu hạn) | red (dùng session shared, không huỷ được) → green |
| F2 | `DownloadFailure` tách lỗi store/HTTP khỏi lỗi cục bộ; `downloadFailure(_:stopping:)` chỉ stamp khi lỗi store, lỗi `CocoaError` khi ghi cache log riêng và trả `.failed` | `818b8b91` | `ExtensionUpdaterDownloadTests` (downloader ném `CocoaError(.fileWriteNoPermission)`: không `stampUpdateCheck`, kết quả `.failed`, log không phải nhánh unreachable) | red (gộp thành "unreachable", đẩy kiểm tra 7 ngày) → green |
| E2 | `ParseCheck.checkScript` từ chối nguồn chứa `0x00` kèm offset + message; ghi lý do vào `docs/specs/transform-contract.md` §3.1 | `5642042c` | `ParseCheckTests.testSourceCarryingANulByteIsRefused` | red (`.ok` sau byte NUL) → green |
| E3 | `content.js` `renderProgress` chỉ ghi `textContent` khi giá trị khác, cho `.vd-title`, `.vd-sub`, `sub.title` | `a60c8aff` | **không có pin test** — xem mục riêng bên dưới | không áp dụng |
| M2 | `CertificateExpiryDialog.Destination` + hàm thuần `openXcodeDestination(xcodeApp:)`; máy không có Xcode thì gọi `ConverterViewModel.shared.openXcodeInstall()` | `f6c8485b` | `CertificateExpiryStatusTests` (8 case, cả hai nhánh `.app(URL)` / `.installPage`) | red (im lặng, không destination) → green |
| M3 | Mục "Convert Again" trong menu chuột phải disable thêm theo `!vm.canStartNewFlow` | `fcbfaead` | `AccessibilitySurfaceTests.testConvertAgainIsDisabledWhileANewFlowCannotStart` (đọc block `contextMenu`, khẳng định `main.recent.reconvert` mang `.disabled` với `canStartNewFlow`) | red (chỉ theo `sourcePath`) → green |
| S2 | `SetupFlow` nhận `presentImport`/`presentIntro`/`schedule`, thêm `importClosed()`; `App.swift` truyền `onDismiss: { setup.importClosed() }` cho sheet import nên intro chỉ hiện sau khi sheet đóng | `a96d2e77` | `SetupFlowTests.testTheBriefingWaitsForTheImportSheet` (14 case trong file) | red (intro chen trước khi sheet đóng) → green |
| S3 | `ConfettiBurstTests` pin 12 giá trị literal thay cho hash so chính nó | `d19f1fc9` | chính file đó | red (đổi hằng số công thức → 12 failure) → green |
| S4 | `ExtensionHealthMonitorTests` chờ `monitor.scanTask?.value` thay cho `sleep(300ms)` trước khẳng định dương | `5ca682a9` | `ExtensionHealthMonitorTests` (4) + `ExtensionHealthMonitorFlowTests` (18) | không red-first: bỏ sleep vẫn xanh vì helper `waitUntil` ở `:264` đã lo phần chờ; giá trị của thay đổi là bỏ một cửa sổ thời gian giả |
| 12 | Marker refusal đổi thành `"$ vibeduck-engine"`; fixture `CompatibilityRefusalTests` cập nhật theo log thật | `a50e230b` | `CompatibilityRefusalTests` (9) | red (refusal lọt từ lần chạy trước vì marker cũ không bao giờ khớp) → green |
| 13 | `SigningAccount.signature(of:)` thành `internal` để test gọi được; test đọc chữ ký của `Resources/engine/vibeduck-engine` | `0de01afa` | `SigningAccountTests.testTheShipsAdHocEngineIsReadAsAdHoc` (31 case trong file) | không red-first: hành vi đã đúng, đây là bù gap test; muốn đỏ thì phải sửa code đúng để hỏng |
| 14 | Bốn file CHANGELOG dùng đúng câu trung tính user chốt | `64ade560` | không có test (docs) | không áp dụng |
| 15 (S1) | Re-pin 21 anchor `UserModeView` + 2 lệch nhẹ ở 7 file `docs/features/`; mỗi anchor đối chiếu lại văn bản với dòng hiện tại sau các fix trên, ưu tiên dòng khai báo | `e5353d8c` | `python3 -I scripts/check-docs-anchors` → `ok docs anchors hold (638 anchors in 50 docs, 2 warning(s))`, rc=0 (2 warning là hai anchor lịch sử trỏ `Engine/Core/EnginePin.swift`, đã biết từ trước) | không áp dụng |

## Ghi chú theo việc

**E1.** Không dựng abstraction mới: `ReferencedPaths.normalise` đã là chỗ định nghĩa "đường dẫn hợp lệ" cho `Emit.checkReferencedPaths`, nên cho nó `public` và dùng lại. `HostTemplate` thêm `import EngineManifest` để thấy helper.

**F1/F2.** Gộp một commit vì cùng một file và cùng một đường tải; tách ra sẽ phải sửa hai lần trên cùng đoạn. Thêm một copy key `settings.extensions.log.download_failed` cho nhánh lỗi cục bộ; `scripts/gen-copy.py --check` xanh (597 key), `LocalizationParityTests` xanh.

**M2.** Chọn nhánh dự phòng `openXcodeInstall()` thay vì `showXcodeForCertificate(.notInstalled)` để khớp đường `SigningWarningAlert` (`App.swift:519-524`) — cùng một hành động, cùng một chỗ đến.

**S4.** Report đề nghị chờ `pendingConfirmation.isEmpty`; tôi chờ `scanTask?.value` vì đó là điều kiện thật sự kết thúc lần quét, mạnh hơn một predicate trung gian. Ba sleep canh khẳng định âm (`MenuBarIconStateTests:146`, `ExtensionHealthMonitorTests:429`, `ConversionQueueFlowTests:704`) không đụng — mục không bắt buộc, và sửa chúng là thêm bề mặt rủi ro cho một wave đã dài.

**E3 không có pin test.** Repo không có harness JS nào chạy được `content.js` (không có `package.json`, không test runner cho extension). Dựng harness mới nằm ngoài scope của finding P3 này, nên fix chỉ dựa vào đọc code: ba chỗ ghi `textContent` giờ nằm sau guard so sánh, đúng như report đề xuất. Đề nghị QC ruling: chấp nhận fix không pin, hoặc mở việc riêng dựng harness cho `content.js`.

**item 12.** Chỉ đổi marker và fixture. Các chuỗi `viaduct` khác trong `Sources/` (LegacyMigration, ExtensionRecovery, SafariExtensionReinstaller, AdvancedConversionSettings) là định danh cũ của chính app, không đụng.

## TESTS

Test hẹp (xcodebuild, `-derivedDataPath .build/fix-dd`, bundle id truyền như argument):

| Lệnh | Kết quả |
|---|---|
| `VibeduckTests/ReportStoreTests` | 3 passed |
| `VibeduckTests/ExtensionUpdaterDownloadTests` | 4 passed |
| `VibeduckTests/ExtensionUpdaterCancelTests` + `LocalizationParityTests` | passed |
| `VibeduckTests/CertificateExpiryStatusTests` | 8 passed |
| `VibeduckTests/AccessibilitySurfaceTests` | 9 passed |
| `VibeduckTests/SetupFlowTests` | 14 passed |
| `VibeduckTests/ConfettiBurstTests` | 3 passed |
| `VibeduckTests/ExtensionHealthMonitorFlowTests` + `ExtensionHealthMonitorTests` | 18 + 4 passed |
| `VibeduckTests/CompatibilityRefusalTests` | 9 passed |
| `VibeduckTests/SigningAccountTests` | 31 passed |

Engine: `swift test --package-path Engine` → **375 tests, 3 skipped, 0 failures** (gồm `HostTemplateTests`, `ParseCheckTests`).

Copy: `python3 -I scripts/gen-copy.py --check` ok, 597 key.

Docs: `python3 -I scripts/check-docs-anchors` → rc=0, 638 anchor, 2 warning đã biết.

Full gate: `bash scripts/test.sh` → **all green**, exit 0. Các bước: xcodegen project (pbxproj không stale), xcodebuild test **1170 test, 0 failure** trong 40.2s, appcast writer ok, release dry run ok, re-sign refusal sweep ok, copy tables ok (597 key), localization literals ok (108 literal + 450 `copy()`), docs anchors ok (638 anchor, 2 warning đã biết), batch test picker ok. Không gặp flake LaunchServices nên không phải retry.

Batch-test: không chạy — C11 thuộc phần verify của Tester trong wave này.

## OBJECTIONS

1. **E3 không pin được** (như trên). Nếu QC đòi pin thì cần một việc riêng, không phải một dòng sửa trong wave này.
2. **item 13 không red-first.** Muốn thấy đỏ thì phải làm hỏng `SigningAccount` trước, việc đó không đáng. Test chạy xanh và bắt đúng ca ad-hoc, đó là mục tiêu.
3. **S4 lệch đề xuất một chút** (`scanTask?.value` thay `pendingConfirmation.isEmpty`) — nêu ở trên, không thấy rủi ro.
4. **`docs/features/store-button.md:19` giữ nguyên `:147`.** Đã đối chiếu: `storePromptSeen = true` vẫn ở dòng 147, văn bản docs đang đúng nên không sửa. Report secondary xếp nó vào nhóm lệch nhẹ; tôi coi đây là false positive.
5. **Lệch nhẹ `main.md:87`** (`RecentConversions` `:1386` → `:1026`) chênh 360 dòng, lớn hơn dịch chuyển thật của wave. Nguyên nhân là anchor cũ đã sai từ trước, không phải do fix lần này; dòng mới là `if showsFirstRunChecklist {` bên trong `RecentConversions` — đúng điều văn bản mô tả.
6. **F1/F2 gộp một commit.** Nếu PM muốn lịch sử tách theo finding thì phải revert và chia lại; tôi thấy không đáng vì hai thay đổi nằm cùng một đoạn code.

Status: DONE
Summary: Mười lăm việc của wave 13 đã sửa và commit local trên `main` (14 commit, chưa push), mỗi fix có test pin trừ E3 (không có harness JS trong repo) và hai việc chỉ bù test; engine 375 test xanh, docs anchor rc=0, full gate xanh.
Concerns/Blockers: E3 không có pin test (cần QC ruling hoặc việc riêng dựng harness cho `content.js`); item 13 và S4 không red-first được vì hành vi đích vốn đã đúng.
