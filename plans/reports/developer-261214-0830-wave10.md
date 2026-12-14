# Developer report — wave 10 (backlog C)

- Ngày: 2026-12-14, giờ Asia/Saigon 08:30
- Work context: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, base `816d2112`
- Brief gốc: `plans/reports/designer-261214-0751-wave10-brief.md`
- Vai trò: Developer (team 5 vai). Không push.

## Kết quả

Bảy nhóm của brief đã triển khai xong, cộng copy pipeline, contrast, docs re-anchor và test.
Full gate `bash scripts/test.sh` xanh: **1123 test, 0 failure**, 592 key copy, mọi bước script
khác (appcast, dry run, re-sign sweep, literal scanner, batch picker) đều `ok`.

Commit local: 7 commit, không trailer, không push.

```
6d79aa54 feat(copy): add the undo confirmation and the trash failure strings
4d7b6225 fix(history): keep the apps a failed removal leaves on disk and offer a retry
0992c932 feat(undo): announce the removal panel and the undo that really restores it
f786fd45 fix(surface): speak the origin, animate the marks, and give the search block two rows
62a9b8b1 test(contrast): pin the trash failure banner on its warning tint
272737c4 docs: raise the copy key count and re-anchor the lines the wave moved
a5519c93 chore(project): regenerate the Xcode project for the new sources
```

34 file thay đổi, 1127 dòng thêm, 111 dòng bớt.

## Nhóm 1 — VoiceOver cho `UndoRemovalWindow`

`Sources/Features/ExtensionDetail/UndoRemovalWindow.swift:58` thêm `announcement(for:mode:)` và
`:72` `undoneAnnouncement(for:mode:)`, cả hai pure. `present(_:)` (`:76`) gọi `Announcer.say`
sau `orderFrontRegardless()`: panel là `.nonactivatingPanel`, không lấy focus, nên đây là chỗ
duy nhất bao được lần gỡ thứ hai dùng lại panel (một lần `onAppear` không chạy lại). `undo()`
(`:107`) chỉ announce khi `history?.undoRemoval()` trả về tên record thật, nên cửa sổ hết hạn
giữa lúc bấm và lúc chạy thì không có câu xác nhận giả.

`ConversionHistory.undoRemoval()` (`Sources/ConversionHistory.swift:493`) đổi thành
`@discardableResult func undoRemoval() -> String?`; trả tên record, hoặc `nil` khi không còn
gì để khôi phục. Key mới `undo.removal.undone` nằm trong `copy-undo.json`.

Test: 5 test mới trong `Tests/RemovalUndoTests.swift` (announcement đủ tên và cửa sổ 15 giây,
nhánh supersede, `undoRemoval()` trả tên, trả `nil` khi hết hạn, key undone ở cả hai mode).

## Nhóm 2 — `HistoryIcon` im lặng với VoiceOver

`Sources/Design/Components.swift:155` đặt `.accessibilityHidden(true)` trên container của
`body`, nên phủ cả nhánh `Image` lẫn nhánh monogram; chú thích ngay trên nói vì sao (tên
extension luôn nằm cạnh tile).

## Nhóm 3 — slot trạng thái không đọc nhãn giả

`Sources/UserModeView.swift:1579` — nhánh `Color.clear` đổi `.accessibilityLabel(status)` thành
`.accessibilityHidden(true)`; slot giữ chỗ 16pt nhưng không nói "Healthy" cho app ngoài không có
lỗi. Mapping nhãn theo trạng thái vẫn đi qua `ExtensionHealthCopy.pillKey(state)`
(`Components.swift`, `HealthBanner.swift:74`), giữ nguyên.

Thêm `OriginLabel.textKey(for:)` (`Sources/Features/Shared/OriginLabel.swift:44`) để hai loại
hàng đưa origin vào đầu `accessibilityValue` thay vì mất nhãn chip khi hàng có `accessibilityLabel`
riêng: `UserModeView.swift:1316` và `SettingsView.swift:889`.

## Nhóm 4 — pill và mark chuyển cùng hàng

`SettingsView.extensionTrailing` (`Sources/SettingsView.swift:1016`): `.animation` rời khỏi từng
nhánh, dồn lên `HStack` cha với bốn value (`isRemoved`, `state`, `installed`,
`bulk.resigningGenerations[rec.id] != nil`); hai pill dùng chung `pillTransition`
(`.opacity` khi Reduce Motion, `.opacity + .scale(0.92)` khi không).

`RecentConversions.row` (`UserModeView.swift:1526`): hai nhánh `StatusMarkView` gộp thành một
`Group` theo `showsMark`, `.transition(.opacity)` và hai `.animation` (`isRemoved`, `state`) đặt
trên slot, nên symbol đổi tại chỗ thay vì tile mới rơi vào.

`ExtensionDetailSheet.header` (`Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:288`)
thêm `.animation(..., value: inspection?.health)` để pill đổi sau khi ký lại.

## Nhóm 5 — hover cho hàng native

`UserModeView.swift:1007` thêm `enum HoveredRow { case record(UUID); case native(String) }` thay
`@State hovered: UUID?`. `nativeRow` (`:1265`) dùng đúng quy tắc của `row`: nền
`Theme.Colors.surfaceElevated` trong `RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)`,
`contentShape(shape)`, `.onHover`, `.animation(Theme.Motion.pick(..., reduced: nil), value:
hovered == .native(entry.id))`.

## Nhóm 6 — search block của Settings thành hai hàng

`SettingsView.extensionsCard` (`Sources/SettingsView.swift:631`): `TextField` một hàng, hàng dưới
là `OriginFilterBar` + `Spacer(minLength: 0)` + `Toggle` `.fixedSize()`, trong `VStack(spacing:
Theme.Space.sm)` với padding `Theme.Space.lg` / `Theme.Space.sm`.

## Nhóm 7 (P1) — bề mặt khi `.app` không vào được Thùng rác

- `Sources/ConversionHistory.swift:80` `struct UntrashedApp: Codable, Identifiable, Equatable`
  (`id` = path, `name`, `path`, `dismissed`). `untrashedApps` là `@Published private(set)`, đọc
  lại trong `init` đã prune sẵn theo đĩa. Dữ liệu wave 9 (mảng path trần) được đọc qua
  `loadUntrashedApps()` với tên suy từ tên file.
- Chỉ ghi khi trash lỗi **và** file còn trên đĩa (`:681`): file đã bị xoá trong Finder là kết
  thúc bình thường của lần gỡ, không báo giả, và `forgetUntrashedApp` gỡ chặn cũ.
- `isUntrashedApp` (`:585`) chặn adopt kể cả khi đã dismiss; `visibleUntrashedApps` (`:552`) là
  danh sách cho UI; `retryTrash()` (`:604`) thử lại từng app và **để đĩa quyết định** (move báo
  thành công mà file vẫn còn thì giữ entry), trả số app còn kẹt; `dismissUntrashedAlerts()`
  (`:625`); `pruneUntrashedApps()` (`:593`).
- `Sources/Features/Health/TrashFailureBanner.swift:12` dựng trên `NoticeBanner`, ba hành động
  (thử lại, hiện trong Finder, bỏ qua), chữ chi tiết dùng `Theme.Colors.body`, pulse + announce
  khi lần thử lại vẫn hỏng. Đặt ở `SettingsView.extensionsPage` (`:520`, **ngoài**
  `extensionsCard`) và ở `RecentConversions` (`UserModeView.swift:1019`, **trên** nhánh
  `firstRunChecklist`).
- `ExtensionHealthMonitor`: `HealthNotifications.trashFailedID` (`:529`), `notifyTrashFailed(name:)`
  bỏ qua khi `TestHost.isRunning`, `page(for:)` (`:567`) trả `.extensions`; `watchFolders` nhận
  thêm `untrashed:` nên thư mục cha của app bị kẹt vẫn được theo dõi **kể cả khi `records` rỗng**,
  qua subscription `$untrashedApps` (`:165`); `scan()` (`:255`) gọi `pruneUntrashedApps()` trước.

Test: `Tests/TrashFailureSurfaceTests.swift`, 12 test — báo giả khi file đã mất, ghi nhận khi
file còn, retry xoá được thì gỡ entry, retry vẫn hỏng thì giữ, dismiss vẫn chặn adopt, prune khi
file rời đĩa, launch sau bỏ entry mồ côi, đọc lại mảng path cũ có tên, watcher phủ thư mục của
app bị kẹt, notification mở trang Extensions, banner nằm ngoài card ở Settings và trên checklist
ở cửa sổ chính.

## Copy, contrast, docs

- `copy-undo.json` +1 key (`undo.removal.undone`), `copy-settings.json` +5 key
  `settings.extensions.trash_failed.*`. `python3 -I scripts/gen-copy.py` regenerate 4 file
  `.strings`; `--check` trả `ok copy tables match the JSON (592 keys)`; `LocalizationParityTests`
  xanh; không emoji.
- `Tests/ContrastTests.swift` thêm `testNoticeBannerCopyMeetsAAOnItsWarningTint`: `ink`, `body`,
  icon `accentYellowText` trên nền `accentYellowText@0.12` phủ `canvas` và `surfaceCard`.
- Docs: 586 → 592 ở 6 file (`language.md`, `keep-settings.md`, `setup.md`, `intro.md`,
  `migration.md`, `store-button.md`). Neo dòng được re-check bằng script đối chiếu từng
  `File.swift:N` trong `docs/` với dòng nguồn thật, gồm cả comment kỳ vọng trong block grep:
  đã sửa `main.md` (`:1349`, `:1386` — neo vào dòng `@ViewBuilder` đúng quy ước sẵn có, `:1604`),
  `animation.md` (`:1671`, `:561`, comment kỳ vọng `:1671`/`:561`), `health.md` (`:255`, `:524`,
  `:529`, `:567`, `:137-176`), `extension-detail.md` (bảng neo `ExtensionDetailSheet` dịch +4,
  `ConversionHistory.swift:102/471/493/653-662`, `:509`, `:663`, `UndoRemovalWindow` `present`
  `:76` / `undo` `:107` / `close` `:117`, `SettingsView.swift:984/1182`, `UserModeView.swift:1086/1090`),
  `advanced.md` (`:1099`, `:1604`), `resign.md` (`:345`), `store-button.md` (`:572`),
  `cai-dat-va-che-do.md` (`:537-582`, `:599`), `suc-khoe-ky-lai-go-cai.md` (`:137-176`, `:572`,
  `:616`, `ConversionHistory.swift:471`), `setup.md` (`:347`). `extension-detail.md` thêm mục 6 mô
  tả đường trash-failure với neo `ConversionHistory.swift:80/585/593/604/625/663` và
  `TrashFailureBanner.swift:12`; `health.md` thêm câu về notification `trash-failed`.

## Test gate và chứng minh test đỏ

Hẹp (như wave 9): `ContrastTests`, `RemovalUndoTests`, `ExtensionRecoveryTests`,
`TrashFailureSurfaceTests`, `AccessibilitySurfaceTests` — 0 failure.

Full: `bash scripts/test.sh` → `Executed 1123 tests, with 0 failures`, sau đó `all green`.

Chứng minh mỗi test mới đỏ được khi nguồn tương ứng mất hành vi (revert/mutate riêng `Sources/`,
giữ `Tests/`, chạy lại, rồi `git restore`):

| Lần | Nguồn bị làm hỏng | Kết quả |
|---|---|---|
| A | `UndoRemovalWindow.announcement` bỏ nhánh supersede | `RemovalUndoTests` 28 test, **2 failure**: `testTheAnnouncementNamesTheRemovalThisOneFinished` (`Tests/RemovalUndoTests.swift:188`) |
| B | 5 file UI về trạng thái trước wave | `AccessibilitySurfaceTests` 8 test, **22 failure** (HistoryIcon, slot trạng thái, pill Settings, mark của row, header sheet, hover native, search hai hàng) |
| C | `ConversionHistory` bỏ hai kiểm tra đĩa | `TrashFailureSurfaceTests` 12 test, **5 failure**: `testAFailedTrashOnAnAppAlreadyGoneIsNotReported` (`:79-80`), `testRetryClearsTheEntryWhenTheMoveWorks` (`:94-98`) |
| D | `undoRemoval()` luôn trả `nil` | `RemovalUndoTests` **1 failure**: `testUndoReportsTheRecordItBroughtBack` (`:196`, `nil` vs `Optional("Dark Reader")`) |

Sau mỗi lần, `git status` sạch; full gate chạy lại trên cây đã phục hồi vẫn xanh.

## Objection / điểm cần PM biết

1. **`undo()` không test trực tiếp được.** `UndoRemovalWindow.show` bỏ qua dưới `TestHost`, nên
   không có panel thật trong test. Đã chứng minh hai mảnh mà `undo()` ghép lại: câu announcement
   (pure function, đỏ ở lần A) và việc `undoRemoval()` trả tên record thật (đỏ ở lần D).
2. **Icon của `NoticeBanner` không thêm `.accessibilityHidden`.** `NoticeBanner` dùng chung với
   `HealthBanner` và `CertificateBanner`; banner tự announce nội dung nên icon không bị đọc thêm,
   và sửa riêng cho một banner sẽ lệch ba banner còn lại. Nếu Designer muốn icon câm ở cả bốn chỗ,
   đó là một thay đổi của `NoticeBanner` — em để nguyên theo phạm vi brief.
3. **Dữ liệu wave 9 chỉ có path.** Khi nâng cấp, tên app suy từ tên file (`Dark Reader.app` →
   `Dark Reader`), nên banner của một phiên bản cũ có thể hiện tên hơi khác tên record gốc; path
   và hành vi chặn adopt thì đúng.
4. **`retryTrash()` trả `Int`** (số app còn kẹt) để banner phát lại cảnh báo sau lần thử hỏng.
   Brief không chốt kiểu trả về; em chọn kiểu này thay vì `Void` để chỗ gọi không phải đọc lại
   state.
5. **Thứ tự chạy gate.** `scripts/test.sh` tự `git checkout -- Vibeduck.xcodeproj` khi project
   chưa commit, nên lần chạy đầu của em bị revert project vừa generate. Đã regenerate và commit
   (`a5519c93`) rồi chạy lại. Ghi lại để các wave sau biết: phải commit `Vibeduck.xcodeproj`
   **trước** khi chạy `scripts/test.sh`.
6. **File của Designer còn untracked**: `plans/reports/designer-261214-0751-wave10-brief.md` chưa
   vào git (không phải file của em) — PM quyết định commit cùng cụm report.

## Câu hỏi còn mở

- Không có câu hỏi chặn. Hai điểm cần Designer/QC ruling: icon của `NoticeBanner` (mục 2) và
  kiểu trả về của `retryTrash()` (mục 4).

Status: DONE_WITH_CONCERNS
Summary: Bảy nhóm của wave 10 đã triển khai đúng brief, copy lên 592 key, docs re-anchor xong, full gate xanh 1123 test 0 failure với bốn lần chứng minh test đỏ; chỉ còn hai điểm nhỏ cần Designer/QC ruling là icon `NoticeBanner` dùng chung và kiểu trả về của `retryTrash()`.
Concerns/Blockers: Không chặn. Xem mục Objection 2 và 4.
