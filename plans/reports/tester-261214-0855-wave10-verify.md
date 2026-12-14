# Tester report — wave 10 verify (backlog C)

- Ngày: 2026-12-14, giờ Asia/Saigon 08:55
- Work context: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, HEAD `211e757f`
- Vai trò: Tester (verify độc lập, read-only với code). Không sửa code, không commit, không push.
- Đối tượng: 8 commit của wave 10 (`6d79aa54` → `211e757f`), claim trong [developer-261214-0830-wave10.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-0830-wave10.md), spec trong [designer-261214-0751-wave10-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-0751-wave10-brief.md).
- Mọi số liệu dưới đây là số tôi tự chạy, không lấy từ report Developer.

## AC1 — UndoRemovalWindow announcement — PASS

- Đọc source: `announcement(for:mode:)` (pure, static) và `undoneAnnouncement(for:mode:)` tồn tại tại
  `Sources/Features/ExtensionDetail/UndoRemovalWindow.swift:58` và `:72`. `present(_:)` gọi
  `Announcer.say(Self.announcement(...))` ngay sau `orderFrontRegardless()` (`:82`), với comment giải
  thích vì sao đặt ở `present` chứ không `onAppear` (panel `.nonactivatingPanel`, tái dùng instance).
  `undo()` (`:107`) chỉ `Announcer.say(undoneAnnouncement...)` bên trong `if let name =
  history?.undoRemoval()` — không khôi phục được thì không đọc xác nhận giả.
- `ConversionHistory.undoRemoval()` tại `Sources/ConversionHistory.swift:493` là
  `@discardableResult func undoRemoval() -> String?`, trả tên record.
- Test đọc xong: `Tests/RemovalUndoTests.swift` pin thật, không tautology —
  `testTheAnnouncementNamesTheRemovalThisOneFinished` so **exact equality** chuỗi expected ghép từ 3 key
  copy ở **cả hai mode**; `testTheAnnouncementNamesTheExtensionAndTheWindow` assert chứa tên
  extension + chứa "15" + chứa hint; `testUndoReportsTheRecordItBroughtBack` assert `"Dark Reader"`;
  `testUndoReportsNothingOnceTheWindowRanOut` assert `nil` sau commit; `testTheUndoneCopyNamesTheRecordInBothModes`
  assert resolves + chứa tên.
- Chạy: `RemovalUndoTests` 28 test passed (log hẹp `.build/tester-wave10-narrow.log`).

## AC2 — HistoryIcon accessibilityHidden — PASS

- `Sources/Design/Components.swift`: `.accessibilityHidden(true)` nằm trên container `Group` của
  `HistoryIcon.body`, sau `.clipShape(shape)`, phủ cả nhánh `Image(nsImage:)` lẫn nhánh `Text(monogram)`.
- Source-guard có thật: `Tests/AccessibilitySurfaceTests.swift:11`
  `testHistoryIconIsHiddenFromVoiceOver` — đọc block `struct HistoryIcon` và assert flag đứng sau
  `.clipShape(shape)` (chỉ vị trí phủ toàn tile). Passed trong lần chạy hẹp.

## AC3 — Color.clear nhánh else im lặng — PASS

- `Sources/UserModeView.swift` nhánh `else` của slot 16pt: `Color.clear.frame(width: 16)
  .accessibilityHidden(true)`; grep toàn file không còn `.accessibilityLabel(status)`.
- Mapping không đổi: `ExtensionHealthCopy.pillKey` trong `Sources/Features/Health/HealthBanner.swift`
  không có dòng nào bị đụng trong diff wave (`git diff 816d2112..HEAD -- HealthBanner.swift` cho
  đoạn đó rỗng); test `testEveryStatusKeepsItsSpokenCopyKey` pin đủ 7 case. Passed.

## AC4 — Transition pill/mark — PASS

- `SettingsView.extensionTrailing`: hai `.transition(pillTransition)` (StatusPill removed +
  ExtensionHealthPill); `pillTransition = reduceMotion ? .opacity : .opacity.combined(with:
  .scale(scale: 0.92))`; `.animation` nằm trên container cuối hàm với 4 value: `isRemoved(rec)`,
  `state`, `installed`, `bulk.resigningGenerations[rec.id] != nil`. Không còn `.animation` trong nhánh
  if/else if.
- `RecentConversions.row`: hai nhánh mark gộp thành một `Group { if showsMark ... else Color.clear }`,
  `.transition(.opacity)`, hai `.animation(..., value: isRemoved)` và `value: state` trên slot.
- `ExtensionDetailSheet.header`: có `.animation(..., value: inspection?.health)`.
- Source-guard: `testTheSettingsPillEntersAndLeavesWithItsRow`, `testTheListMarkKeepsOneIdentityAcrossStates`,
  `testTheDetailHeaderAnimatesAHealthChange` — passed.

## AC5 — Hover nativeRow — PASS

- `UserModeView.swift:1007` `enum HoveredRow: Hashable { case record(UUID); case native(String) }`,
  `@State hovered: HoveredRow?` chung cả hai loại hàng.
- `nativeRow`: nền `hovered == .native(entry.id) ? Theme.Colors.surfaceElevated : .clear` trong
  `RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)`, `.contentShape(shape)`,
  `.onHover`, `.animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion,
  reduced: nil), value: hovered == .native(entry.id))`. Guard: `testANativeRowHoversLikeARecordRow` — passed.

## AC6 — Settings search block hai hàng — PASS

- `SettingsView.extensionsCard`: `TextField` hàng riêng trong `VStack(alignment: .leading, spacing:
  Theme.Space.sm)`; hàng 2 là `HStack { OriginFilterBar + Spacer(minLength: 0) + Toggle
  .toggleStyle(.button).controlSize(.small).fixedSize() }`; padding `.horizontal Theme.Space.lg`,
  `.vertical Theme.Space.sm`. TextField không còn chung HStack với OriginFilterBar (OriginFilterBar
  chỉ xuất hiện 1 lần, tại hàng 2). Guard: `testTheSettingsSearchSitsOnItsOwnRow` — passed.

## AC7 (P1) — UntrashedApp surface — PASS

Source đọc xong (`Sources/ConversionHistory.swift`, `Sources/Features/Health/TrashFailureBanner.swift`,
`ExtensionHealthMonitor.swift`):

- `struct UntrashedApp: Codable, Identifiable, Equatable` (`:80`) có `dismissed`; `@Published
  private(set) var untrashedApps` (`:127`), prune sẵn khi đọc lại trong init (`:150`).
- `removeImmediately` (`:663`): trash lỗi mà `fileExists == false` → `forgetUntrashedApp` + return
  (không báo giả); chỉ `rememberUntrashedApp` + `notifyTrashFailed` khi file còn trên đĩa.
- `visibleUntrashedApps` (`:552`), `isUntrashedApp` (`:585`) chặn kể cả dismissed (test wave 9
  `ExtensionRecoveryTests` 22 test xanh), `retryTrash() -> Int` (`:604`, để đĩa quyết định — move báo
  ok mà file còn thì giữ entry), `dismissUntrashedAlerts()` (`:625`), `pruneUntrashedApps()` (`:593`).
- Banner: `TrashFailureBanner` dựng trên `NoticeBanner`, đặt tại `SettingsView.swift:520` — NGOÀI
  `extensionsCard` (trước `storeCard`/`extensionsCard`), và `UserModeView.swift:1019` — PHÍA TRÊN nhánh
  `firstRunChecklist` (`if history.records.isEmpty && vm.nativeExtensions.isEmpty` đứng sau).
- `HealthNotifications.trashFailedID = "trash-failed"` (`:529`), `page(for:)` trả `.extensions`
  (`:569`), `notifyTrashFailed` guard `!TestHost.isRunning`.
- `watchFolders(of:untrashed:)` (`ExtensionHealthMonitor.swift:191`): folders của `untrashedApps`
  được watch kể cả `records` rỗng, qua subscription `$untrashedApps` (`:165`); `scan()` gọi
  `pruneUntrashedApps()` (`:259`).
- Chạy: `TrashFailureSurfaceTests` 12 test passed — FakeTrash.failure pattern pin đủ: file mất →
  rỗng, file còn → ghi entry, retry xoá được → 0 + gỡ entry, retry hỏng → 1 + giữ, dismiss vẫn chặn
  adopt (recovery `added == 0`), prune khi rời đĩa, launch sau bỏ mồ côi, legacy path list đọc lại có
  tên, watcher phủ thư mục app kẹt, notification mở trang Extensions, vị trí banner Settings + cửa
  sổ chính.
- Hai điểm Developer tự quyết — verify hành vi: (a) `NoticeBanner` icon **không** có
  `.accessibilityHidden` (grep HealthBanner/TrashFailureBanner rỗng) và title banner dùng key
  `trash_failed.title_one` tự nói trạng thái — đúng như mô tả, ruling thiết kế thuộc Designer; (b)
  `retryTrash()` trả `Int` số app còn kẹt, test pin `0`/`1` — hành vi đúng như decompile.

## AC8 — Copy — PASS

- `undo.removal.undone` trong `copy-undo.json:32`; 5 key `settings.extensions.trash_failed.*` trong
  `copy-settings.json:1158-1198`. Script python kiểm: mỗi key đủ `standard`/`agent` × `en`/`vi`
  (4 biến thể), không emoji.
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (592 keys)`.
- `LocalizationParityTests` 4 test passed trong lần chạy hẹp.

## AC9 — Contrast — PASS

- `Tests/ContrastTests.swift:344` `testNoticeBannerCopyMeetsAAOnItsWarningTint`: ghim `ink`, `body`
  >= minimumTextRatio và icon `accentYellowText` >= minimumIconRatio trên tint
  `accentYellowText@0.12` phủ cả `canvas` lẫn `surfaceCard`, cả hai scheme.
- `ContrastTests` 36 test passed.

## AC10 — Docs — FAIL (một phần)

- Copy count: `grep 586` trong `docs/` chỉ còn số 592 (6 file feature đã nâng đúng); "586" chỉ còn
  trong plans/reports lịch sử (cho phép).
- Neo dòng: quét cơ học 162 neo `Sources|Tests/*.swift:N` trong 14 docs liên quan — 0 neo vượt EOF,
  file nào cũng tồn tại. prose + bảng đã re-anchor đúng ( spot-check: extension-detail.md bảng neo
  `present :76`/`undo :107`/`close :117` khớp grep thật; `ConversionHistory.swift:102/471/493/509/663`
  khớp).
- **Block kiểm chứng docs: chạy lại mọi block bash trong 13 docs bị đụng — 4 block FAIL theo chính
  kỳ vọng comment `# :N` của nó (bài học wave 9 đã bị bỏ sót đúng chỗ này):**
  1. `docs/features/main.md` block 2: kỳ vọng `isRemoved :1578` (thật `:1630`), `summaryChips :1313`
     (thật `:1350`), `firstRunChecklist :1350` (thật `:1387`), `StepBadge :343` (thật `:347`) — wave
     đụng `UserModeView.swift` làm dịch các dòng, comment block giữ số pre-wave (đối chiếu
     `git show 816d2112`: đúng số cũ).
  2. `docs/features/extension-detail.md` block 1: kỳ vọng ExtensionDetailSheet `:353, :360` (thật
     `:357, :364`) và UndoRemovalWindow block comment `:82, :87` (thật `:107, :117`) — bảng neo đã
     sửa đúng nhưng comment trong block chưa.
  3. `docs/features/extension-detail.md` block 2: kỳ vọng `undoWindow :87` (thật `:102`),
     `remove/undoRemoval/commitPendingRemoval/removeImmediately :447/:466/:481/:566` (thật
     `:471/:493/:509/:663`), sheet open `SettingsView :1153` / `UserModeView :1058/:1066/:1070`
     (thật `:1182` / `:1078/:1086/:1090`).
  4. `docs/features/health.md` block 2: kỳ vọng `start :136` (thật `:137`), `scan :233` (thật
     `:255`), `apply :379` (thật `:404`), `announce :441` (thật `:466`).
  5. `docs/user-guide/suc-khoe-ky-lai-go-cai.md`: kỳ vọng `recoverMoved :372` (thật `:396`).
- Block PASS: `docs/features/animation.md` cả 5 block khớp toàn bộ kỳ vọng (Pulse/Shake/Squash/
  StampIn/RouteRun/helpers/`available` = 0); health.md block 3 (App.swift `:264`/`:268`) và block 5
  (đếm test `18, 22, 7, 30, 9, 10, 11`) PASS; các block keep-settings.md/store-button.md/intro.md PASS.
- Ngoài phạm vi wave (pre-existing, source không đổi trong wave — `git diff 816d2112..HEAD
  --name-only` không chứa SetupFlow/ChromeImportView/ConvertReadiness): setup.md kỳ vọng
  `hasBrowsers :99` mà grep ra 3 dòng, ConvertReadiness kỳ vọng 5 neo mà grep ra 7 — ghi lại để
  wave docs sau xử lý, không tính là lỗi wave 10.
- **Kết luận AC10: FAIL về comment kỳ vọng trong block grep của 4 file docs** (main.md,
  extension-detail.md, health.md, suc-khoe-ky-lai-go-cai.md). Phần 592 + neo prose/bảng + các block
  còn lại đều PASS. Lỗi docs thuần tuý, không chặn ship, nhưng chính là bài học Q1 wave 9 bị lặp lại.

## AC11 — Test gate — PASS

- Hẹp (`xcodebuild test ... PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
  -only-testing:...`, log `.build/tester-wave10-narrow.log`): ContrastTests 36, RemovalUndoTests 28,
  ExtensionRecoveryTests 22, TrashFailureSurfaceTests 12, AccessibilitySurfaceTests 8,
  LocalizationParityTests 4 — tổng 110 test, 0 failure, TEST SUCCEEDED.
- Full gate `bash scripts/test.sh` (log `.build/tester-wave10-fullgate.log`): 8 bước ok —
  xcodegen project, xcodebuild test `Executed 1123 tests, with 0 failures` (**trùng con số report
  Developer**), appcast writer, release dry run, re-sign refusal sweep, copy tables, localization
  literals, batch test picker → `all green`.
- Assertion pin: đọc từng test mới — mọi test là assert giá trị thật (exact equality chuỗi ghép, đếm
  entry, trạng thái đĩa), không có test đọc chính nó. Không thực hiện mixed-state revert theo ràng
  buộc task; Developer đã chứng minh đỏ ở 4 lần revert trong report của nó, các test pin tôi đọc đều
  đủ mạnh để bắt những lần hỏng đó.

## AC12 — Commit — PASS

- `git log 816d2112..HEAD`: đúng 8 commit (7 code + 1 report), message conventional mệnh lệnh
  (`feat(copy)`, `fix(history)`, `feat(undo)`, `fix(surface)`, `test(contrast)`, `docs`,
  `chore(project)`, `docs(reports)`).
- Không trailer AI: grep `co-authored|generated|claude|vibe@` trên body 8 commit → rỗng.
- Không push: `origin/main` tụt HEAD 48 commit.
- Working tree: chỉ 2 file untracked của Designer (`designer-261214-0751-wave10-brief.md` và
  `designer-261214-0839-wave10-audit.md` — PM sẽ commit sau), không file modified nào.

## Tổng hợp

| AC | Kết quả |
|---|---|
| AC1 UndoRemovalWindow announcement | PASS |
| AC2 HistoryIcon hidden | PASS |
| AC3 Color.clear silent + mapping | PASS |
| AC4 Transition pill/mark | PASS |
| AC5 Hover nativeRow | PASS |
| AC6 Settings search 2 hàng | PASS |
| AC7 UntrashedApp surface (P1) | PASS |
| AC8 Copy 6 key / 592 | PASS |
| AC9 Contrast AA banner | PASS |
| AC10 Docs re-anchor | **FAIL (một phần)** — 4 block kiểm chứng còn kỳ vọng pre-wave |
| AC11 Test gate 1123/0 | PASS |
| AC12 Commit hygiene | PASS |

Recommendation cho PM: gom 1 commit docs nhỏ sửa 5 chỗ comment kỳ vọng (main.md block 2,
extension-detail.md block 1+2, health.md block 2, suc-khoe-ky-lai-go-cai.md) trước khi publish —
không chặn, nhưng để docs block chạy lại pass bằng chính kỳ vọng của nó. Hai điểm Designer ruling
(icon NoticeBanner, kiểu trả về retryTrash) đã verify hành vi đúng như Developer mô tả.

Status: DONE_WITH_CONCERNS
Summary: 11/12 AC PASS với bằng chứng lệnh thật (narrow 110 test + full gate 1123 test 0 failure all green, copy 592 keys, git hygiene sạch); AC10 fail một phần vì 4 block kiểm chứng docs còn giữ comment kỳ vọng `# :N` pre-wave (main.md, extension-detail.md ×2, health.md, suc-khoe) dù neo prose/bảng đã đúng.
Concerns/Blockers: AC10 — 5 chỗ comment kỳ vọng lệch, PM cần 1 commit docs nhỏ; các lệch hasBrowsers/ConvertReadiness trong setup.md là tồn đọng trước wave, không tính vào wave 10.
