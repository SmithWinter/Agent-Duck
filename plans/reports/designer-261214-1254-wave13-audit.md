# Designer UI Audit — Wave 13 (`c429c48f..HEAD`)

Vai trò: Designer (read-only). Phạm vi rà soát: 6 vùng đụng UI/UX/trình bày & copy thuộc 22 commit local của Wave 13 (sweep fix + đổi bundle id sang `agentduck`, chưa push), đối chiếu trực tiếp trên source hiện tại, token gốc (`Sources/Theme.swift`, `Sources/Design/Tokens.swift`, `Sources/Design/Components.swift`, `Sources/Features/Animation/Motion.swift`) và clean-room ADR-0005.

## Tóm tắt verdict từng vùng

| Vùng | Chủ đề | Verdict | Ghi chú chính |
|---|---|---|---|
| 1. M1 | `FeedbackSheet` fallback + `ReportStore` | **MINOR** | Copy `report.send.failed_saved` đúng sự thật ở `FeedbackSheet`; thiếu `.textSelection(.enabled)` trên thông báo đường dẫn, `HStack` footer hơi chật khi path dài; lưu ý `UserModeView.sendReport()` vẫn chưa dùng `ReportStore.text(...)` |
| 2. M2 | `CertificateExpiryDialog` fallback App Store | **MINOR** | Khắc phục dứt điểm nút chết trên máy không có Xcode; giữ Settings context sạch hơn `SigningWarningAlert`, nhưng nhãn nút vẫn nói "Open Xcode" khi rẽ sang App Store (chưa có `accessibilityHint` / copy phân biệt trước khi bấm) |
| 3. M3 | Menu ngữ cảnh "Convert Again" (`UserModeView`) | **PASS** | Dim theo `!vm.canStartNewFlow` khớp điều kiện từ chối của `reconvert` và `StatusItemController`; ghi chú chênh lệch gate với `SettingsView` / `ExtensionDetailSheet` (dùng `!bulk.canResignOne`) |
| 4. S2 | `SetupFlow` chờ sheet import đóng mới mở briefing | **PASS** | Ruling: đúng intent "sau khi mặt chính trở lại" & tránh cướp focus sheet Import; giữ đảm bảo user cài mới luôn nhận briefing 1 lần |
| 5. E3 | `Extension/Resources/content.js` guard `textContent` | **PASS** | Cả 3 chỗ (`.vd-title`, `.vd-sub`, `sub.title`) trong `renderProgress` đã guard `!==`; quét toàn bộ đường `apply()` không còn ghi DOM gây vòng `MutationObserver` |
| 6. Copy | `CHANGELOG*.md` (`## Unreleased`, 4 biến thể) | **PASS** (1 MINOR copy nhỏ ở `agent.vi`) | Đúng tone từng biến thể, cảnh báo re-enable rõ, không overclaim mất dữ liệu hay notarization |

**Verdict tổng thể: `SHIP WITH FIXES`** *(các finding MINOR ở M1 rất nhỏ, dễ chốt trước khi tag; nếu PM quyết định không chặn release thì có thể đẩy sang wave kế tiếp, nhưng `.textSelection(.enabled)` ở `FeedbackSheet` và đồng bộ `UserModeView.sendReport()` đáng sửa ngay).*

---

## Chi tiết từng vùng

### 1. M1 — `FeedbackSheet` fallback (`FeedbackSheet.swift`, `ReportStore.swift`) — **MINOR**

- **Độ trung thực của copy `report.send.failed_saved`:**
  - `ReportStore.text(title:whatHappened:entries:report:)` (`Sources/Features/Health/ReportStore.swift:28-40`) xuất đủ `Title` (đã qua `StatsReport.subject`), `What happened` (bỏ heading nếu rỗng), `Stats` (`StatsReport.statsBlock(entries)`) và `DiagnosticsExport.report(...)` — khớp tập trường `ReportUploader.payload(...)` gửi đi.
  - Chuỗi `report.send.failed_saved` (`"Could not send. The report is saved at %@."` / `"Không gửi được. Báo cáo đã lưu tại %@."`) ở `FeedbackSheet.swift:192` nay phản ánh đúng sự thật.
- **Token, contrast & motion:**
  - `problem` dùng `Theme.Font.caption()`, `Theme.Colors.accentRedText` trên `Theme.Colors.canvas` (đạt WCAG AA ≥ 4.5:1 theo `ContrastTests`).
  - Transition dùng `reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 4))` và animation `Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)` (`FeedbackSheet.swift:129, 141`) — đúng chuẩn motion.
  - Khung giữa đã nằm trong `ScrollView`, giữ hàng nút đáy luôn hiển thị.
- **Điểm cần sửa (MINOR):**
  1. **Thiếu `.textSelection(.enabled)` trên `Text(verbatim: problem)` (`Sources/Features/Health/FeedbackSheet.swift:125-129`)**: bên `UserModeView.swift:596` có `.textSelection(.enabled)` để người dùng copy đường dẫn trong `~/Library/Application Support/.../Reports/...`, nhưng `FeedbackSheet` chưa có → người dùng không bôi đen copy đường dẫn file vừa lưu từ sheet được.
  2. **Bố cục footer khi đường dẫn dài (`FeedbackSheet.swift:121-140`)**: `FeedbackSheet` rộng `480 pt` (trừ padding `xl` còn `432 pt`). Đặt `problem` chung một `HStack` bên trái hai nút khiến text chứa đường dẫn hệ thống bị ép vào ~200 pt, wrap thành 4–6 dòng và đẩy hàng nút bị căn giữa theo chiều dọc.
  3. **VoiceOver announcement**: khi gửi lỗi, `isSending` kết thúc và `problem` xuất hiện bên trái nút mà chưa gọi `Announcer.say(...)` (theo mẫu `Sources/Design/Components.swift:103-119`), nên VoiceOver đang focus ở nút "Send Report" sẽ không tự đọc thông báo lỗi + đường dẫn vừa lưu.
  4. **Đồng bộ bề mặt khác (`Sources/UserModeView.swift:639`)**: nút gửi báo lỗi một chạm trên failure card cũng hiển thị `report.send.failed_saved` (`:591`), nhưng fallback vẫn gọi `ReportStore.write(DiagnosticsExport.report(DiagnosticsExport.liveInput()))` thay vì `ReportStore.text(title: title, whatHappened: "", entries: entries, report: ...)`, làm bản lưu từ failure card mất `Title` (`vm.failureSummary`) và `Stats`.

**Cách sửa đề xuất:**
- Đặt `if let problem` thành một dòng riêng ngay trên hàng nút (hoặc giữ `VStack(alignment: .leading, spacing: Theme.Space.sm)` cho footer), gắn `.textSelection(.enabled)` và gọi `Announcer.say(problem)` khi `saveInstead()` gán `problem`.
- Gọi `ReportStore.text(title: title, whatHappened: "", entries: entries, report: ...)` ở `UserModeView.swift:639` để `report.send.failed_saved` đúng sự thật trên cả hai bề mặt.

---

### 2. M2 — `CertificateExpiryDialog` (`CertificateExpiryDialog.swift`) — **MINOR (kèm Ruling)**

- **Token, contrast & motion:**
  - Toàn bộ surface, chữ và nút dùng đúng token `Theme` (`Theme.Colors.canvas`, `surface`, `hairline`, `ink`, `mute`, `body`, `.raycastGhost`, `.raycastPrimary`, `Theme.Space.*`, `Theme.Radius.*`).
  - Hộp icon `52×52` dùng `shown.tint` trên `.fill(shown.tint.opacity(0.15))`: với `.expiringSoon` dùng `accentYellowText`, với `.expired` dùng `accentRed` (`CertificateExpiryDialog.swift:135, 143`), đều nằm trong bộ icon tokens được `ContrastTests.testStatusIconsMeetTheComponentThreshold` kiểm tra ngưỡng 3:1.
  - Motion dùng `.modifier(SheetEntrance())` (tự giảm về fade 150 ms trong `StampIn` khi Reduce Motion bật) và `.animation(Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion), value: shown.headline)` (`:61, :94`).
- **So sánh với `SigningWarningAlert` (`Sources/App.swift:487-545`) & Ruling cho M2:**
  - `SigningWarningAlert` kiểm tra `ToolchainProbe.shared.snapshot()` (`App.swift:514-523`): nếu `xcode != .ready` (thiếu Xcode, đang trỏ nhầm Command Line Tools, chưa chạy first-launch, quá cũ) thì gọi `vm.showXcodeForCertificate(snapshot.xcode)` để mở thẻ Xcode giải thích chi tiết trên cửa sổ chính.
  - `CertificateExpiryDialog.openXcode()` (`CertificateExpiryDialog.swift:47-57`) được gọi từ cả `SettingsView.swift:145` và `HealthBanner.swift:310`. Hàm này gọi `ToolchainProbe.shared.installedXcodeApp()`, vẫn tìm thấy `Xcode.app` ngay cả khi `xcode-select` trỏ vào CLT; chỉ khi máy thực sự không có `Xcode.app` mới gọi `ConverterViewModel.shared.openXcodeInstall()` để mở trang Xcode trên Mac App Store (`macappstore://apps.apple.com/app/xcode/id497799835`).
  - **Ruling M2:** **Chấp nhận hướng route sang `openXcodeInstall()`** (tốt hơn nhiều so với im lặng như cũ, và đúng ngữ cảnh Settings vì không ép kéo MainWindow lên chỉ để hiện Xcode card như `SigningWarningAlert`).
  - **Điểm MINOR về khả năng tiếp cận / kỳ vọng người dùng:** Cả `CertificateExpiryDialog` lẫn `HealthBanner` đều dùng nhãn nút `"Open Xcode"` / `"Mở Xcode"` (`cert.expired.action.renew`). Khi máy không có Xcode, người dùng (đặc biệt là người dùng VoiceOver) bấm "Open Xcode" sẽ bị đóng sheet và chuyển sang Mac App Store mà không có thông báo hoặc nhãn thay thế (khác với `SetupView.swift:483` dùng `"Get Xcode"`). Nếu mở rộng sau, có thể thêm `.accessibilityHint` hoặc probe `installedXcodeApp()` khi mở dialog để đổi nhãn nút sang `setup.action.xcode.get` khi không có Xcode.

---

### 3. M3 — Menu ngữ cảnh "Convert Again" (`Sources/UserModeView.swift:1649-1653`) — **PASS**

- `UserModeView.swift:1649-1653` đã thêm `|| !vm.canStartNewFlow` bên cạnh `!FileManager.default.fileExists(atPath: rec.sourcePath)`, đúng với điều kiện guard trong `ConverterViewModel.reconvert(_:)` (`ConverterViewModel.swift:684`) và đồng bộ trực tiếp với `StatusItemController.swift:292` (menu bar `row.isEnabled = vm.canStartNewFlow`).
- **Đối chiếu nhất quán trạng thái dim trên 3 bề mặt:**
  - `UserModeView` (`:1652-1653`): `!fileExists || !vm.canStartNewFlow` (hiển thị cho mọi record trong Recent).
  - `SettingsView` (`:1103-1105`): `!bulk.canResignOne || checkingStoreID != nil || !fileExists` (chỉ hiển thị cho record bị xoá ngoài app).
  - `ExtensionDetailSheet` (`:200-202`): `!RemovedExtensionActions.canReconvert(sourceExists: fileExists, isBusy: isBusy)` với `isBusy = !bulk.canResignOne` truyền từ `UserModeView:1081` và `SettingsView:152`.
  - **Ghi chú kỹ thuật (không chặn M3):** `vm.canStartNewFlow` kiểm tra `downloading`, `promptUp`, `showAdhocWarning` nhưng không chặn `extensionUpdater.isRunning`, trong khi `bulk.canResignOne` chặn `isUpdatingExtensions` nhưng không kiểm tra `downloading`, `promptUp`, `showAdhocWarning`. Vì vậy trên `UserModeView` context menu, fix mới là **đúng** cho hành vi của `reconvert`; về sau nếu muốn đồng nhất tuyệt đối 3 bề mặt, `SettingsView` và `ExtensionDetailSheet` nên kiểm tra thêm `!vm.canStartNewFlow` (hoặc truyền `canReconvert`) để không bị nút enabled nhưng bấm vào bị `reconvert` từ chối khi đang tải từ Store hoặc đang mở `SigningWarningAlert`.

---

### 4. S2 — `SetupFlow` (`SetupFlow.swift` + `IntroView.swift`) — **PASS (kèm Ruling)**

- **Luồng hiện tại:**
  - `SetupFlow.finish(openImport: true)` (`SetupFlow.swift:155-168`) đặt `awaitingImport = true`, đóng `SetupView`, đợi `0.3 s` rồi mở `ChromeImportView` sheet qua `RootView` (`App.swift:707-710`).
  - Khi `ChromeImportView` đóng (bấm Cancel hoặc bấm Convert), `onDismiss` gọi `setup.importClosed()` (`SetupFlow.swift:171-175`), hạ `awaitingImport = false` và đợi `0.3 s` mới gọi `IntroWindow.showIfDue()`.
  - Nếu `finish(openImport: false)` (bấm Skip hoặc máy không có browser), giữ nguyên lịch `0.6 s` mở `IntroWindow.showIfDue()`.
- **Ruling S2:** **Đúng intent thiết kế và UX.**
  - Comment trong `SetupFlow.swift:159-164` đã nêu rõ hai lớp ý đồ: (1) đợi mặt chính trở lại sau setup, và (2) không để một `NSWindow` 560×620 không được yêu cầu (`IntroWindow`, gọi `makeKeyAndOrderFront` qua `ActivationPolicy.present`) nhảy lên che mất sheet danh sách extension mà người dùng vừa chủ động bấm mở.
  - Cũng không nên bỏ hẳn briefing khi user chọn Import, vì `IntroView` là tour 4 trang giải thích cơ chế & bước bật extension trong Safari — nếu bỏ qua thì người dùng cài mới qua Import sẽ không bao giờ thấy briefing tự động nữa (`IntroRecords` chỉ hiện 1 lần).
  - *Ghi chú UX nhỏ:* Khi user chọn extension rồi bấm **Convert** trong sheet Import, `ChromeImportView.start()` (`ChromeImportView.swift:340`) lên lịch chạy `ConversionQueue.shared.start` ở `+0.35 s`, gần trùng lúc `IntroWindow` mở ở `+0.30 s`. Điều này vẫn chấp nhận được (briefing đóng vai trò hướng dẫn trong lúc batch chạy ngầm và không cắt ngang thao tác chọn extension), nên không cần đổi kiến trúc ở wave này.

---

### 5. E3 — `Extension/Resources/content.js` — **PASS**

- Trong `renderProgress(btn)` (`Extension/Resources/content.js:553-558`), cả 3 vị trí cập nhật nội dung đều đã có guard `!==` theo mẫu `paintInjected` (`:122`):
  - `if (title.textContent !== installState.title) title.textContent = installState.title;` (`:554`)
  - `if (sub.textContent !== line) sub.textContent = line;` (`:557`)
  - `if (sub.title !== line) sub.title = line;` (`:558`)
- Đã kiểm tra cấu hình `MutationObserver` (`:451-457`) và toàn bộ đường chạy `apply()`:
  - `attributeFilter` chỉ theo dõi `['disabled', 'aria-disabled', 'jsname']`, nên ghi `bar.style.width`, `bar.style.background`, `sub.title`, `dataset` đều không kích hoạt observer.
  - `removeChromePromos()` kiểm `style.display !== 'none'` và `WeakSet` `promoHidden`.
  - `enableInstallButton()` kiểm `btn.hasAttribute('disabled')` và `child.nodeValue.trim() !== label`.
  - `ensureInstallButton()` gọi `paintInjected()` vốn đã guard bằng `btn.dataset.vdMode === label`.
  - `btn.textContent = ''` (`:525`) chỉ chạy một lần khi `.vd-box` chưa tồn tại.
  - Không còn chỗ gán `textContent` / `nodeValue` / `innerHTML` hay attribute được observe vô điều kiện nào sinh vòng lặp observer.
- *Gợi ý phòng thủ nhỏ:* dòng `:554` có thể dùng `const heading = installState.title || '';` tương tự `line = installState.sub || ''` để tránh ép kiểu nếu `installState.title` bị thiếu; với các caller `setState` hiện tại đều truyền string nên an toàn.

---

### 6. Copy `CHANGELOG*.md` (`## Unreleased`, gồm `99605d58`) — **PASS**

Kiểm tra 4 file cho phần `## Unreleased` (3 bullet đổi bundle id + 1 bullet cảnh báo Safari re-enable):

1. **`CHANGELOG.md` (Standard EN) — PASS:**
   - Rõ ràng, chuẩn xác, đồng nhất giọng với `3.0.16`/`3.0.15`.
   - Bullet 4 nêu rõ nguyên nhân (*"with the identifier changed, Safari treats the app's extension as newly installed"*), hành động cụ thể (*"Turn it back on in Safari's extensions settings"*), và tránh overclaim (*"may list"*, *"may need setting up again"*).
2. **`CHANGELOG.vi.md` (Standard VI) — PASS:**
   - Tự nhiên, mạch lạc, đúng thuật ngữ *"app"*, *"extension"*, *"preference"* như các mục bên dưới.
   - Bullet 4 nêu rõ *"extension của app"* và dùng *"có thể phải thiết lập lại"*, không khẳng định chắc chắn mất dữ liệu.
3. **`CHANGELOG.agent.md` (Agent EN) — PASS:**
   - Giữ đúng thế giới quan *"station"*, *"callsign"*, *"Safari crate"*, *"crates"*, *"quartermaster"*, *"locker"*, *"operator"*.
   - Cảnh báo re-enable tự nhiên (*"Flip it back on in Safari's extension settings; anything the crate was holding may need packing in again"*), không overclaim.
4. **`CHANGELOG.agent.vi.md` (Agent VI) — PASS (1 MINOR copy nhỏ):**
   - Đúng giọng *"trạm"*, *"danh hiệu gọi"*, *"crate"*, *"thùng"*, *"tủ đồ"*, *"quản kho"*, *"người trực"*.
   - **MINOR nhẹ:** ở bullet 4, tiêu đề ghi *"Safari có thể ghi crate đang tắt sau bản cập nhật này"* dễ gợi nhầm tới các *"thùng"* (extension đã chuyển đổi ở bullet 2) dù câu giải thích ngay sau đã nói rõ *"extension của trạm"*. Nếu chỉnh tiêu đề thành *"Safari có thể ghi crate của trạm đang tắt sau bản cập nhật này"* (đồng thời cân nhắc phía `agent.md`: *"the station's crate"*) thì tách bạch hoàn toàn với extension đã chuyển đổi.
- **Rà soát ràng buộc an toàn & clean-room:**
  - Không có câu nào nói app *"đã notarize"* hay được Apple xác nhận.
  - Không có câu nào khẳng định chắc chắn mất dữ liệu.
  - Không có định danh đối thủ (ADR-0005) lọt vào phần `Unreleased`.
  - Ba hash commit (`b57f1bfc`, `c12abe0a`, `d90cddca`) đều khớp lịch sử git hiện tại; các chuỗi `settings.extensions.log.download_failed` thêm trong wave cũng đạt chuẩn giọng Standard/Agent.

---

Status: DONE_WITH_CONCERNS
Summary: Đã audit read-only 6 vùng UI/trình bày của Wave 13: S2, E3, M3 và copy CHANGELOG đạt yêu cầu (PASS), M1 và M2 ở mức MINOR; verdict tổng thể là SHIP WITH FIXES.
Concerns/Blockers: M1 thiếu `.textSelection(.enabled)` trên `FeedbackSheet.swift:125`, bố cục HStack hơi chật cho path dài, và `UserModeView.swift:639` vẫn chưa dùng `ReportStore.text(...)` cho cùng thông điệp `report.send.failed_saved`; M2 dùng nhãn "Open Xcode" cho cả nhánh chuyển sang App Store khi máy không có Xcode.
