# Developer — deep-review trước publish (bước 1 pipeline pre-publish)

- Ngày: 2026-12-14, giờ Asia/Saigon 10:09
- Work context: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`
- Base khi bắt đầu: HEAD `9d3f0230` (khớp `origin/main`), cây sạch
- Phạm vi diff được đọc: `v3.0.13-beta..HEAD` — 43 commit đụng `Sources/` + `Engine/` (brief ghi 28; `git log --oneline v3.0.13-beta..HEAD -- Sources/ Engine/` ra 43, tính cả các commit engine của 3.0.14-beta), và 146 commit toàn bộ
- Vai trò: Developer. Commit local, **không push**. Report bằng tiếng Việt.

## Kết quả ngắn

Ba bug thật tìm được, cả ba đều chưa có test nào đếm:

| # | Severity | Bug | Commit |
|---|---|---|---|
| F1 | **P1** — mất app vừa cài | Commit của một removal đưa `.app` của **lần cài mới** vào Thùng rác | `b57091cb` |
| F2 | **P2** — danh sách sai | Undo sau khi cài lại đẻ ra **hai record cho một app** | `69bf4e5f` |
| F3 | **P2** — câu chữa sai | Danh sách bị **chip origin** lọc rỗng lại nói "Nothing needs attention." | `22d87088` |

Gate: **1135 test, 0 failure**, 9 bước `ok`, `all green`. Engine: **371 test, 3 skip, 0
failure**. Cả ba fix đều có red-proof (làm đỏ trước, sửa sau, chạy lại xanh).

## Vùng đã review

Đọc trọn file, không chỉ diff, ở các vùng user-visible vừa đổi:

1. `Sources/ConversionHistory.swift` (733 dòng) — toàn bộ đường removal/undo/trash/adopt/recover, `reservedAppPaths`, `untrashedApps`, `pendingRemoval` bền qua launch.
2. `Sources/Features/Health/ExtensionHealthMonitor.swift` (574) — `scan`/`apply`/`splitForConfirmation`/`splitRemovedForConfirmation`/`announce`/`clearRemoved`, watcher, activation scan, cửa sổ xác nhận 5 s.
3. `Features/Health/InstallFolderWatcher.swift`, `TrashFailureBanner.swift`, `HealthBanner.NoticeBanner`, `BulkActions` (`resignTargets`, `fixPlan`, `canResignAll`).
4. `Features/ExtensionDetail/ExtensionDetailSheet.swift`, `RemovedExtensionActions.swift`, `UndoRemovalWindow.swift` (panel + announce + close/commit).
5. `Sources/SettingsView.swift` (menu hàng, `extensionTrailing`, empty-state, sheet chain dossier → confirm), `Sources/UserModeView.swift` (row/nativeRow/`isRemoved`/chip đếm/checklist/context menu), `Features/Shared/ExtensionRecovery.swift`, `ExtensionListFilter.swift`, `OriginLabel.swift`.
6. `Features/Intro/IntroView.swift` + `IntroTourPages.swift` + `IntroWindow.claimDuePresentation`, `Features/Setup/SetupFlow.swift` + `SetupView` (Later/welcome/finish), `Design/Components.swift` (`StepBadge`, `StatusPill`).
7. `ConverterViewModel` (`recordFinishedRun`, `reconvert`, `retryAction`), `ConverterViewModel+Lifecycle` (`onLaunch`, `refreshExtensions`, `refreshNativeExtensions`), `ExtensionUpdater` (`dueForUpdateCheck`, `archiveSource`/`archivedSlot`/`discardArchivedSource`, `migrateFlatSlots`).
8. Engine: `HostTemplate.renameExtensionPage` + `markupName` + `scriptLiteral` (`fe65d371`, `e656ced6`), `ConvertReadiness` two-appex guard (`9fee255a`); đối chiếu placeholder trong `Script.js` thật của template để xác nhận escaping đúng ngữ cảnh (literal JS, không phải HTML).
9. Copy: quét toàn bộ 592→593 key sinh ra (`Copy*/CopyAgent*.strings`) đối chiếu mọi literal `copy(` / `CopyText(` / `T(`, cộng các bộ key dựng động (`main.onboard.*`, `briefing.*`, `settings.extensions.trash_failed.*`, `undo.removal.*`, `settings.extensions.status.*`) — **không có key nào thiếu**; gate `localization literals` cũng đã phủ lớp literal.

## FINDINGS

### F1 — P1: commit của removal đưa `.app` của lần cài mới vào Thùng rác

**Chứng cứ.** `Sources/ConversionHistory.swift:692` (sau fix) — trước fix,
`removeImmediately(_:)` gọi `ExtensionUpdater.trash(URL(fileURLWithPath: appPath))`
vô điều kiện trên `record.installedPath`. Removal chờ `undoWindow` = 15 s
(`ConversionHistory.undoWindow`) trước khi chạm đĩa, và `add(_:)` **không** huỷ
`pendingRemoval` — nó chỉ `forgetUntrashedApp(newPath)`.

**Kịch bản tái hiện.** (1) Người dùng bấm Remove cho extension có record `R`
(`~/Applications/Dark Reader.app`). (2) Trong 15 s, họ kéo lại đúng file `.crx` đó
(kéo vào cửa sổ, hoặc store page Add) → `add()` không thấy record nào để thay (R đã
rời danh sách) nên tạo record mới `N` với UUID mới, trỏ **cùng đường dẫn**, và
`forgetUntrashedApp` không đụng gì tới `pendingRemoval`. (3) Hết 15 s,
`commitPendingRemoval()` → `removeImmediately(R)` → `trash(path)`. Kết quả: app của
`N` nằm trong Thùng rác, `N` vẫn trỏ vào đường dẫn đó → hàng vừa tạo đọc là
"removed", vài giây sau khi conversion báo thành công. Không có gì tự sửa: `N` không
được adopt lại (đường dẫn là của N), và người dùng chỉ thấy một hàng "removed".

**Fix.** Commit của removal bỏ qua đường dẫn mà một record **đang sống** sở hữu
(`ConversionHistory.swift:686-694`): app ở đó không còn là app của removal nữa. Guard
đặt trong `removeImmediately` nên phủ cả đường store (`removeByStoreId`) và đường
commit lúc launch (`init`), không chỉ undo window.

**Test.** `Tests/RemovalUndoTests.swift:331` `testCommitLeavesTheAppAFreshInstallPutBack`
— đỏ trước fix (2 failure: app biến mất, `isInTrash("Dark Reader.app")` = true), xanh
sau.

### F2 — P2: undo sau khi cài lại đẻ ra hai record cho một app

**Chứng cứ.** `Sources/ConversionHistory.swift:497-508` (guard mới). Trước fix,
`undoRemoval()` `records.insert(pending.record, ...)` vô điều kiện.

**Kịch bản.** Cùng F1 nhưng người dùng bấm **Undo** trong 15 s sau khi đã cài lại:
`undoRemoval()` đưa `R` trở lại, trong khi `N` đã ở đó → danh sách hiện cùng một
extension **hai lần**, hai hàng trỏ cùng một `.app`. Không có đường tự gộp (chỉ
`add()` mới dedupe, và nó đã chạy xong). Hệ quả kéo theo trước F1: xoá một trong hai
sẽ đưa `.app` dùng chung vào Thùng rác và làm hàng còn lại trỏ vào app đã mất.

**Fix.** Khi một record đang sống đã sở hữu app đó, không còn gì để khôi phục: app
đã cài và đã có trong danh sách, nên undo kết thúc removal (`pendingRemoval = nil`,
persist, scan) và trả `nil` — panel không announce câu xác nhận giả, đúng hợp đồng
"chỉ announce cái thật sự quay lại" của wave 10.

**Test.** `Tests/RemovalUndoTests.swift:357` `testUndoDoesNotRestoreARecordAFreshInstallReplaced`
— đỏ trước fix (`nil` vs `Optional("Dark Reader")`, 2 record vs 1), xanh sau.

### F3 — P2: danh sách bị chip origin lọc rỗng lại nói "Nothing needs attention."

**Chứng cứ.** Trước fix, cả hai cửa sổ chọn câu bằng `query.isEmpty ? …none_flagged :
…empty(query)` — `Sources/SettingsView.swift:679` và `Sources/UserModeView.swift:1032`
(sau fix gọi `emptyListCopy`). Nhánh chỉ chạy khi `filtered*.isEmpty`, mà với query
rỗng và `onlyProblems` tắt, thứ duy nhất có thể làm rỗng danh sách là `originFilter`
(`ExtensionListFilter.apply`/`native` đều lọc theo origin).

**Kịch bản.** Máy có record đã chuyển đổi nhưng không có App Store host; người dùng
bấm chip "App Store" → danh sách rỗng → cả hai cửa sổ nói **"Nothing needs attention."**
Một khẳng định về sức khoẻ mà người dùng không hỏi, và sai (khi đó không có gì bị gắn
cờ *và* cũng chẳng có gì để gắn cờ). `191e8b46` vá đúng lớp lỗi này cho nhánh
"nothing converted" nhưng để nguyên nhánh kế tiếp.

**Fix.** `ExtensionListFilter.EmptyListReason` + `ExtensionListFilter.emptyReason(query:onlyProblems:)`
(`Sources/Features/Shared/ExtensionListFilter.swift:62,91`) quyết định câu theo thứ
tự: search (query sau khi trim) → công tắc "needs attention" → nhóm origin. Key mới
`search.extensions.filtered_empty` (`Resources/Localization/copy/copy-search.json:42`)
cả hai mode, hai ngôn ngữ: "No extension in this group." / "Không có extension nào
trong nhóm này." (agent: "Nothing in this group." / "Không có thùng nào trong nhóm
này."). Bảng copy 592 → **593 key**, `gen-copy.py --check` xanh.

**Test.** `Tests/ExtensionListFilterTests.swift:205,212`
`testAnOriginFilterThatMatchedNothingNamesTheGroup`,
`testAWhitespaceQueryIsNotASearch` — cả hai đỏ trước fix, xanh sau; thêm hai test
giữ nguyên hành vi cũ cho search và công tắc (tổng `ExtensionListFilterTests` 13 → 17).

### P3 — ghi lại, không sửa (PM quyết)

1. **Retry thành công thì im lặng.** `TrashFailureBanner.retryAndPulse()` announce
   khi còn app kẹt, nhưng khi lần thử lại **thành công** thì banner biến mất không
   câu nào — người dùng VoiceOver không biết retry đã ăn. Đối xứng với nhánh hỏng.
2. **Prune `untrashedApps` không dùng guard volume.** `pruneUntrashedApps()` và prune
   trong `init` dùng `fileExists` trần rồi **ghi lại** danh sách đã cắt. Một app nằm
   trên volume chưa mount bị coi là "đã rời đĩa", marker mất, và khi volume trở lại
   thì `ExtensionRecovery` adopt app đó về như record mới — tức hoàn tác một removal
   người dùng đã yêu cầu. `ExtensionHealthMonitor.reportsAsRemoved` có đúng guard này
   cho record, danh sách untrashed thì không.
3. **`reportsAsRemoved` nhận mount point chết.** `/Volumes/X` tồn tại nhưng rỗng (mount
   point còn lại) được coi là "volume có mặt" → record bị báo removed thay vì "folder
   không đọc được".
4. **Dossier ở cửa sổ chính giữ snapshot.** `RecentConversions` trình bày sheet bằng
   `$selected` (một `ConversionRecord` chụp lúc bấm), trong khi Settings tra lại theo
   id (`detailRecord`). Một sheet để mở qua một rebuild/re-sign sẽ hiện tên/version cũ
   ở cửa sổ chính.
5. **Checklist nháy một frame khi chỉ có native host.** `nativeExtensions` nạp async
   (`refreshNativeExtensions`), nên lần render đầu có `records` rỗng + `nativeExtensions`
   rỗng → nhánh first-run hiện ra rồi bị thay bằng danh sách.
6. **Checklist hiện trong lúc undo window của removal cuối.** Danh sách rỗng thật, nên
   panel empty đọc là "chưa chuyển đổi gì" trong khi panel undo đang nổi trên màn hình.
7. **`ConverterViewModel.recordFinishedRun` xoá cờ removed qua `history.records.first?.id`.**
   Đúng **hôm nay** chỉ vì `add()` chèn ở index 0; nếu `add` đổi thứ tự thì nó xoá cờ
   của hàng khác và hàng vừa rebuild vẫn đọc là removed. Không sửa (hành vi đúng, không
   test nào phân biệt được), nhưng nên để `add()` trả id record.

## TESTS

| Lần chạy | Lệnh | Kết quả |
|---|---|---|
| Baseline trước khi sửa | `bash scripts/test.sh` | **1129 test, 0 failure**, `all green` (`.build/deepreview-baseline.log`) |
| Red-proof F1 | `-only-testing:VibeduckTests/RemovalUndoTests` | **29 test, 2 failure** — chỉ `testCommitLeavesTheAppAFreshInstallPutBack` (`.build/deepreview-red-1.log`) |
| Green F1 | `RemovalUndoTests` + `TrashFailureSurfaceTests` + `ExtensionRecoveryTests` | **77 test, 0 failure**, `TEST SUCCEEDED` (`.build/deepreview-green-1.log`) |
| Red-proof F3 | `-only-testing:VibeduckTests/ExtensionListFilterTests` | **17 test, 2 failure** — `testAnOriginFilterThatMatchedNothingNamesTheGroup`, `testAWhitespaceQueryIsNotASearch` (`.build/deepreview-red-2.log`) |
| Green F3 | `ExtensionListFilterTests` + `LocalizationParityTests` | **21 test, 0 failure**, `TEST SUCCEEDED` (`.build/deepreview-green-2.log`) |
| Red-proof F2 | `-only-testing:…/RemovalUndoTests/testUndoDoesNotRestoreARecordAFreshInstallReplaced` | **1 test, 2 failure** (`.build/deepreview-red-3.log`) |
| Green F2 | `RemovalUndoTests` + `TrashFailureSurfaceTests` + `ExtensionRecoveryTests` | `TEST SUCCEEDED` (`.build/deepreview-green-3.log`) |
| **Full gate cuối** | `bash scripts/test.sh` | **1135 test, 0 failure**, 9 bước `ok`, copy tables `593 keys`, docs anchors `638 anchors/49 docs`, `all green` (`.build/deepreview-fullgate.log`) |
| **Full gate lặp lại tại HEAD sau amend** | `bash scripts/test.sh` trên `f9e962a4` | **1135 test, 0 failure**, `** TEST SUCCEEDED **`, `ok copy tables match the JSON (593 keys)`, `ok docs anchors hold (638 anchors in 49 docs, 2 warning(s))`, `all green` (`.build/deepreview-fullgate-head.log`) |
| **Engine suite** | `cd Engine && swift test` | **371 test, 3 skip (CorpusTests), 0 failure** (`.build/deepreview-engine.log`) |

1129 + 6 test mới (2 trong `RemovalUndoTests`, 4 trong `ExtensionListFilterTests`) = **1135**.
Lần chạy engine ở 10:07 đứng nguyên sau lần amend 10:09 vì amend chỉ đụng CHANGELOG,
`project.yml` và `pbxproj`; `Engine/` không có file nào thay đổi (`git diff --stat
e336270e f9e962a4 -- Engine` rỗng).

Kiểm phụ đã chạy: `python3 -I scripts/gen-copy.py --check` (593 key), `python3 -I
scripts/check-docs-anchors` (2 warning `EnginePin.swift` đã xoá, đúng trường hợp
`docs/adr` + `docs/specs` được phép), quét chéo mọi literal `copy()`/`CopyText()`/`T()`
với 4 bảng `.strings` (0 key thiếu), và đối chiếu placeholder `HostTemplate` trong
`Script.js` của template thật (3 chỗ, đều nằm trong literal JS → `scriptLiteral`
đúng ngữ cảnh).

Commit local, chưa push, cây sạch sau mỗi commit. Ba commit của tôi trên `main`:

```
b57091cb fix(history): finish a removal without taking a newer install's app
70f44a7c fix(settings): name the filter that emptied the extension list
e336270e fix(history): take back a removal without listing one app twice   ← bị amend, xem dưới
```

**Lưu ý về `e336270e` (F2).** Lúc 10:09, một session song song chạy
`git commit --amend` trên `main` trong khi tôi đang viết report, biến F2 commit của
tôi thành `f9e962a4 chore(release): the 3.0.15 notes and version` — commit đó chứa
**cả** fix F2 (`Sources/ConversionHistory.swift` +12, `Tests/RemovalUndoTests.swift`
+22) **và** phần release của họ (CHANGELOG ×4, `project.yml`, `pbxproj`). Nội dung
không mất: `git diff e336270e f9e962a4 -- Sources Tests` rỗng, guard và hai test vẫn
nguyên trong cây. Chỉ đường lịch sử là sai — một fix P2 đang nằm trong commit
`chore(release)` thay vì commit `fix(history)` riêng. Tôi **không** viết lại `main`
(commit đã unpushed nhưng session kia vẫn đang làm trên đúng branch đó; reset ở đây
có thể nuốt work-in-progress của họ). PM tách nếu muốn:

```bash
git reset --soft 70f44a7c
git commit -m "fix(history): take back a removal without listing one app twice" -- \
  Sources/ConversionHistory.swift Tests/RemovalUndoTests.swift
git commit -m "chore(release): the 3.0.15 notes and version" -- \
  CHANGELOG.md CHANGELOG.vi.md CHANGELOG.agent.md CHANGELOG.agent.vi.md project.yml \
  Vibeduck.xcodeproj/project.pbxproj
```

Lần chạy full gate cuối vì vậy được lặp lại trên `f9e962a4` sau khi amend, xem bảng
dưới.

Docs đã đụng (chỉ những dòng do chính thay đổi này làm sai): số key copy 592 → 593 ở
`language.md` (3 chỗ), `keep-settings.md`, `setup.md`, `intro.md`, `migration.md`,
`store-button.md` — đúng quy ước wave 10 khi thêm key; và
`docs/features/shared.md` `ExtensionListFilterTests` 7 → **17** (con số 7 vốn đã lệch
từ trước — file có 13 test trước wave này; tôi sửa luôn vì vừa thêm 4 test vào đó).

## OBJECTIONS

1. **Brief nói không cần batch-test — tôi đồng ý cho 11 wave, nhưng không cho toàn
   diff.** "Wave này không đụng transform/packaging/ký/install" đúng với 11 wave fix,
   nhưng phần nội dung 3.0.14-beta **nằm trong cùng diff** thì đụng rất rõ: template
   assembly mặc định (`9f2abaa8`, `654b81bf`), icon vào appex (`0119126b`), nhánh icon
   lỗi không fail build (`9d2cbf21`), register chờ PlugInKit (`166db389`, `850f46e3`),
   Fix chứng minh record mới (`49d805f5`, `23fe2c13`), report folder riêng mỗi run
   (`f0afdfa6`). C11 đòi đúng những thứ này phải được kiểm chứng end-to-end bằng
   `scripts/batch-test.sh` lấy mẫu ngẫu nhiên từ Chrome Web Store trước khi coi là
   xong; hiện chúng chỉ có unit test + report theo phase. Tôi **không** chạy batch-test
   trong lượt này (ngoài phạm vi được giao, và nó ghi vào `.build/batch-test/`), nhưng
   đề nghị PM chạy một lượt trước khi publish, hoặc ghi rõ lý do miễn.
2. **F2 đổi một hành vi người dùng thấy.** Undo giờ có thể **từ chối** khôi phục (trả
   `nil`, không announce) khi app đã được cài lại và đang có trong danh sách. Tôi chọn
   vậy vì "một app hai hàng" tệ hơn một lần no-op, và nó khớp hợp đồng announce của wave
   10. Nếu PM muốn hình dạng khác (gộp: giữ record mới, bỏ record cũ, hoặc announce
   "extension đã được cài lại") thì đó là quyết định UX cần Designer, không phải bug fix.
3. **Một session khác đã commit và amend `main` trong lúc tôi review.** Hai commit
   không phải của tôi xuất hiện giữa phiên: `6109a3b3 chore(release): the 3.0.15-beta
   notes and version` (CHANGELOG ×4 + `project.yml` 3.0.14→3.0.15 + pbxproj), rồi
   `f9e962a4` — chính là commit của tôi bị amend, xem mục "Lưu ý về `e336270e`" ở trên.
   Tôi không revert, không viết lại lịch sử, không sửa file của họ. Ba điểm cần PM biết:
   - **Release notes thiếu F1 và F2.** CHANGELOG `## 3.0.15` liệt kê wave 9/10/11 nhưng
     không có mục nào cho "removal không lấy app của lần cài mới" (P1 — người dùng mất
     app) hay "undo không đẻ hai record". Đây là thay đổi user-visible, nên theo quy ước
     release notes phải có. Tôi không tự thêm: `CHANGELOG.md` nằm ngoài phạm vi được
     giao và đang do session kia commit.
   - **Câu ở dòng 13 của CHANGELOG chỉ đúng sau F3.** Mục `191e8b46` viết "a filter that
     emptied the list names the reason" — trước F3, nhánh origin-filter vẫn đọc
     "Nothing needs attention.", tức release note đang mô tả một hành vi chưa có. F3 làm
     câu đó thành đúng, nên không cần sửa câu, nhưng PM nên biết nó phụ thuộc fix này.
   - Cây đang ahead `origin/main` 4 commit, version đã là `3.0.15` (không còn `-beta`,
     `MARKETING_VERSION` = `CURRENT_PROJECT_VERSION` = `3.0.15`).
4. **`ConversionHistory.removeImmediately` vẫn chạy `trash` đồng bộ trên main actor.**
   Với một `.app` lớn trên volume khác, `FileManager.trashItem` có thể chặn UI hàng trăm
   ms. Tôi không đổi (ngoài phạm vi finding, và mọi call site hiện là hành động người
   dùng vừa bấm), nhưng nếu PM muốn "không block main thread" thành luật thì đây là chỗ
   vi phạm tiếp theo sau `recoverMovedAsync`.

Status: DONE_WITH_CONCERNS
Summary: Ba bug thật chưa test nào đếm được đã được fix kèm red-proof — commit của removal đưa app của lần cài mới vào Thùng rác (P1), undo sau khi cài lại đẻ ra hai record cho một app (P2), và danh sách bị chip origin lọc rỗng lại nói "Nothing needs attention." (P2); full gate xanh 1135 test, engine 371 test (3 skip), 3 commit local chưa push.
Concerns/Blockers: Không có blocker. Hai điểm cần PM quyết: (a) C11 đòi batch-test cho phần packaging/install nằm trong cùng diff — tôi không chạy trong lượt này; (b) một session song song đã commit `6109a3b3` (notes + bump 3.0.15-beta) vào `main` giữa phiên, nên notes hiện chưa nhắc ba fix của tôi.
