# Tester verify — wave 12 (lần 2)

- Thời điểm bắt đầu: 2026-12-14 11:37 (Asia/Saigon)
- Phạm vi: diff `2932f676..HEAD` — 8 commit (6 Developer + 2 fix PM theo ruling Designer)
- Vai trò: Tester, verify độc lập theo AC. Không sửa code, không commit, không push.
- Lần 1 (11:36) chết ngay sau khi bắt đầu, không kịp viết report. Đây là lần chạy lại.

## AC và kết quả

### AC1 — A1: retry dọn sạch announce xác nhận (TrashFailureBanner)
- Trạng thái: PASS (diff + copy đã kiểm; chạy hẹp xem dưới đây)
- Bằng chứng diff `fe3e4554`:
  - `TrashFailureBanner.swift`: `retryAndPulse()` tách câu nói thành `static func retryAnnouncement(cleared:remaining:mode:)` thuần; nhánh còn app → replay `title_one`/`title_many`; nhánh sạch → `retried_one`/`retried_many`; cả hai rỗng → `""`. Số app dọn tính theo hiệu path giữa `apps` trên banner và `remaining` (đúng như Developer ghi trong report).
  - `copy-settings.json`: 2 key mới `settings.extensions.trash_failed.retried_one` / `.retried_many`, đủ 4 biến thể (standard en "Moved %@ to the Trash" / vi "Đã chuyển %@ vào Thùng rác"; agent en "Swept %@ off the base" / vi "Đã dọn %@ khỏi căn cứ"; many đối xứng), không emoji. `.strings` 4 file được sinh tương ứng.
  - Key mới được đọc qua `copy()` trong code — đúng pipeline JSON → gen-copy.

### AC2 — A2/A3: ContrastTests ghim chip .appStore và ExtensionHealthPill ≥4.5:1
- Trạng thái: PASS (test đã đọc; kết quả chạy hẹp xem dưới đây)
- Bằng chứng: `Tests/ContrastTests.swift` tại HEAD:
  - `testOriginChipTextMeetsAAOnItsOpaqueGround` — ghim 4 cặp chip (`own`, `converted`, `appStore`, `native`) trên nền opaque `scheme.surface`, cả light lẫn dark, yêu cầu `ratio >= minimumTextRatio` (≥4.5:1). Chip `.appStore` = `accentBlueText` trên tint 12% `accentBlue` phủ `surface`.
  - `testPillsPaintAnOpaqueGroundUnderTheirTint` — source-guard đọc `OriginLabel.swift` (phần `chip(text:)`) và `HealthBanner.swift` (`ExtensionHealthPill`): bắt buộc `.fill(Theme.Colors.surface)` xuất hiện TRƯỚC `tint.opacity(` trong cả hai view — nền thật sự được vẽ, không chỉ test toán học.

### AC3 — B1: add() kết thúc removal khi cài lại đúng path
- Trạng thái: PASS (diff đã kiểm; chạy hẹp xem dưới đây)
- Bằng chứng diff `ebb3d52a`:
  - `ConversionHistory.add()` gọi `finishPendingRemoval(at: newPath)` khi path cài lại trùng path removal đang chờ (chuẩn hoá path trước khi so). `finishPendingRemoval(at:)` huỷ `commitTask`, xoá `pendingRemoval`, `persistPendingRemoval()`, gọi `scan()` — không gọi `Announcer` nào trong hàm này và trong `add()`, tức không announce giả.
  - `UndoRemovalWindow`: subscription `history?.$pendingRemoval.dropFirst().sink` — khi pending về `nil` thì `dismiss()`; `dismiss()` đặt `history = nil` TRƯỚC rồi mới `close()`, nên `close()`'s `commitPendingRemoval()` không thể chạm một removal mới; `close()` cũng `pendingWatch = nil`. Panel tự đóng đúng khi removal bị xoá.

### AC4 — B2/B3: guard volume trong pruneUntrashedApps + reportsAsRemoved
- Trạng thái: PASS (diff đã kiểm; chạy hẹp xem dưới đây)
- Bằng chứng diff `ebb3d52a`:
  - Predicate mới trong `ConversionHistory`: `appIsGoneFromDisk(_:volumesRoot:)` (app đang có → không "gone"; app vắng chỉ tính gone khi volume có mặt VÀ folder đọc được) và `volumeIsAbsent(_:volumesRoot:)` (`/Volumes/<name>` không tồn tại / không phải folder / rỗng ⇒ vắng).
  - `pruneUntrashedApps()` và prune trong `init` đều đổi từ `fileExists` trần sang `!appIsGoneFromDisk` — marker giữ lại khi volume vắng hoặc mount point chết.
  - `ExtensionHealthMonitor.reportsAsRemoved(_:volumesRoot:)` giờ chỉ ủy quyền cho `ConversionHistory.appIsGoneFromDisk` — một predicate chung, không còn bản volume guard riêng lệch nhau. Mount point chết (folder rỗng) không còn bị tính là volume có mặt.
  - `volumesRoot` là tham số có default `/Volumes` và `ConversionHistory.init` nhận nó như dependency — test chơi được volume vắng không cần ổ ngoài thật.

### AC5 — C1/D1: sheet cửa sổ chính tra theo id; add() trả record
- Trạng thái: PASS (diff đã kiểm)
- Bằng chứng diff:
  - `7fc8ade3` — `RecentConversions` đổi `selected`/`pendingRemoval` (snapshot `ConversionRecord`) thành `selectedID`/`pendingRemovalID` (`ConversionRecord.ID?`), tra lại mỗi lần qua `selectedRecord` / `pendingRemovalRecord` = `history.record(id:)`; cả `adoptDetailRequest` và menu Gỡ đều chỉ giữ id. Cả dossier lẫn sheet xác nhận gỡ đều tra theo id (rộng hơn brief, đúng như Developer báo cáo).
  - `ebb3d52a` — `record(id:)` mới trong `ConversionHistory`; `add()` đổi thành `@discardableResult -> ConversionRecord`; call site trong `ConverterViewModel` nhận `let added = self.history.add(...)` rồi `ExtensionHealthMonitor.shared.clearRemoved(added.id)` — không còn `records.first?.id`.

### AC6 — C2 + C3 (fix PM): copy removal_pending 4 biến thể + emptyReason thứ tự
- Trạng thái: PASS (diff đã kiểm; chạy hẹp xem dưới đây)
- Bằng chứng:
  - `a151d824` — key `search.extensions.removal_pending` trong `copy-search.json` đủ 4 biến thể, **đúng nguyên văn spec Designer**: standard en "Extension removed. You can still undo." / vi "Đã gỡ extension. Bạn vẫn có thể hoàn tác." / agent en "Crate cleared. You can still take it back." / agent vi "Đã dọn thùng hàng. Bạn vẫn có thể lấy lại.". `.strings` 4 file sinh đúng giá trị.
  - `ExtensionListFilter.emptyReason(query:onlyProblems:removalPending:)` thứ tự: query (sau trim, khác rỗng) → `onlyProblems` → `removalPending` → `filteredOut` — đúng thứ tự AC yêu cầu. Cả `SettingsView` lẫn `UserModeView` (RecentConversions) đều truyền `removalPending: history.pendingRemoval != nil`.
  - `e89a90f5` — nhánh empty của `RecentConversions` thêm điều kiện `&& vm.nativeExtensionsLoaded`, câu empty chờ native scan nạp xong.
  - 4 test mới pin thứ tự trong `ExtensionListFilterTests` (`testARemovalWaitingOutItsUndoWindowSaysSoInsteadOfNamingAGroup`, `…YieldsToASearchThatMatchedNothing`, `…YieldsToTheNeedsAttentionSwitch`, `testNoRemovalPendingKeepsNamingTheGroup`). Ghi chú: diff cho thấy 4 test mới trong commit này, không phải 5 như AC mô tả — kiểm lại số test khi chạy hẹp.

### AC7 — gen-copy --check
- Trạng thái: PASS
- Bằng chứng: `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (596 keys)`, exit 0. Đúng kỳ vọng 596 (595 của Developer + 1 key `search.extensions.removal_pending` của fix PM).

### AC9 — Hygiene git
- Trạng thái: PASS
- Bằng chứng:
  - `git log --oneline 2932f676..HEAD` → đủ 8 commit: `55d82f50`, `fe3e4554`, `ebb3d52a`, `7fc8ade3`, `8da5bf09`, `a73b285d`, `a151d824`, `e89a90f5`.
  - Tất cả subject theo conventional commit, thể mệnh lệnh, scope rõ (fix/feat/docs + scope main/health/history/design/features/runbook).
  - Grep toàn bộ body 8 commit không thấy trailer AI (Co-Authored-By / Generated / tên model — grep exit 1).
  - `git log origin/main..HEAD` = 8 commit → chưa push.
  - `git status --porcelain` → chỉ 3 file untracked: report developer-1108, report designer-1127, report tester của tôi. Tree sạch theo đúng giới hạn.

### AC8 — Gate: scripts/test.sh + Engine swift test
- Trạng thái: PASS
- Bằng chứng:
  - `bash scripts/test.sh` (log `.build/tester-wave12-fullgate.log`): **1158 test, 0 failure**, `Test Suite 'All tests' passed`, 0 dòng `Test Case … failed`, bước cuối `== batch test picker ok`, kết thúc `all green`. Ghi chú: AC kỳ vọng ~1159, Developer gate trước fix PM là 1154; 4 test mới của fix PM (`a151d824` thêm 4 test vào ExtensionListFilterTests) cho đúng 1158 — khớp phép cộng, không thiếu test.
  - Không cần retry LaunchServices lần này: lệnh đầu của lượt hẹp và lượt cổng đều chạy thẳng, không gặp `Could not launch VibeduckTests`.
  - `cd Engine && swift test` (log `.build/tester-wave12-engine.log`): **371 test, 3 skip** (CorpusTests: `testEveryRewriteIsConfinedToItsReportedSpans`, `testRealBundlesSurviveEveryTransform`, `testTokenizerTilesEveryRealBundle`), **0 failure** — đúng kỳ vọng AC.
  - (Phần swift-testing song song báo `0 tests in 0 suites passed` — thường tình, engine đo bằng XCTest.)

### Kết quả chạy hẹp (một lượt xcodebuild, log `.build/tester-wave12-narrow.log`, không gặp flake LaunchServices — lần đầu đã xanh)

| Suite | Số test | Kết quả | AC |
|---|---|---|---|
| ContrastTests | 22 | 0 failure | AC2 |
| ExtensionHealthMonitorFlowTests | 18 | 0 failure | AC4 |
| ExtensionHealthMonitorTests | 4 | 0 failure | AC4 |
| ExtensionListFilterTests | 21 | 0 failure | AC1, AC6 |
| LocalizationParityTests | 4 | 0 failure | AC6 |
| RecentListTests | 6 | 0 failure | AC5 |
| RemovalUndoTests | 33 | 0 failure | AC3 |
| TrashFailureSurfaceTests | 18 | 0 failure | AC1, AC4 |
| **Tổng** | **126** | **0 failure, `** TEST SUCCEEDED **` | |

- Ghi chú AC2: suite chạy hẹp 22 test, không phải "36+" như AC ghi — khớp với chính report Developer ("22/22 xanh"), nên coi kỳ vọng 36 trong AC là lệch, không phải thiếu test.
- Ghi chú AC6: ExtensionListFilterTests đúng 21 test như AC; nhưng test mới pin thứ tự trong `a151d824` là **4** hàm (`RemovalWaitingOut…`, `YieldsToASearch…`, `YieldsToTheNeedsAttention…`, `NoRemovalPending…`) — con số "5" trong AC khớp grep đếm cả dòng key `search.extensions.removal_pending`, không phải 5 hàm test.
- Test pin hợp đồng MỚI của F2 có mặt và xanh: `testUndoDoesNotRestoreARecordAFreshInstallReplaced` (RemovalUndoTests:405) cùng `testAReinstallAtTheRemovedPathEndsTheRemoval`, `testThePanelClosesWhenTheRemovalItShowsIsCleared`, `testALaunchCommitLeavesTheAppALiveRecordOwns`, F1 chỉnh `testCommitLeavesTheAppAFreshInstallPutBack`.
- 4 test A1 và 2 test B2 có mặt và xanh trong TrashFailureSurfaceTests (`testARetryThatClearsTheRestAnnouncesTheApps`, `…ClearsSeveralAppsCountsThem`, `…LeavesAnAppBehindReplaysTheWarning`, `…WithNothingOnEitherSideSaysNothing`; `testPruneKeepsTheMarkerWhileItsVolumeIsAway`, `testADeadMountPointKeepsTheMarker`).
- 4 test B3 có mặt và xanh trong ExtensionHealthMonitorTests/FlowTests.

## Tổng hợp

9/9 AC PASS. Wave 12 đủ điều kiện theo góc nhìn Tester: mọi thay đổi đụng hành
vi đều có test pin ở hợp đồng mới, chạy hẹp 126 test và cổng đầy đủ 1158 test
đều 0 failure, engine 371 test 0 failure, copy 596 key khớp, hygiene git sạch.

Lệch số nhỏ đã đối chiếu và không phải thiếu test:
- ContrastTests chạy 22 test, không phải "36+" như AC ghi — khớp report Developer (22/22).
- AC8 kỳ vọng ~1159, thực tế 1158 = 1154 (Developer) + 4 test mới của `a151d824`; phép cộng khớp.
- "5 test mới pin thứ tự" trong AC6 thực chất là 4 hàm test (số 5 đến từ grep đếm cả dòng key trong assert đầu tiên).

Điểm PM nên biết khi ship (không chặn verify): Developer objection 3 — C3 đã được
fix PM xử lý đúng ruling Designer bằng key `removal_pending`, objection này coi
như đã khép; objection 2 (mount point chết nhận diện bằng "folder rỗng" là
heuristic an toàn) vẫn đúng như thiết kế, test B2/B3 pin đúng hành vi đó.

Lệnh chạy: chi tiết trong `.build/tester-wave12-narrow.log`, `.build/tester-wave12-fullgate.log`, `.build/tester-wave12-engine.log`.

Status: DONE
Summary: Verify độc lập 9/9 AC của wave 12 — PASS toàn bộ: 126 test hẹp, 1158 test cổng đầy đủ, 371 test engine, tất cả 0 failure; copy 596 key khớp; 8 commit hygiene sạch, chưa push.
Concerns/Blockers: Không có. Ba lệch số nhỏ trong AC (22 test Contrast thay vì 36+, tổng 1158 thay vì ~1159, 4 test mới thay vì 5) đã đối chiếu phép cộng và report Developer, không phải thiếu test.
