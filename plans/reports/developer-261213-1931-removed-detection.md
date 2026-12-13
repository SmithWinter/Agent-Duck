# Wave 4 — Nhận biết & thông báo extension bị xoá tay ngoài app

**Vai trò:** Developer (sửa code, không push)
**Ngày:** 2026-12-13 19:31 (Asia/Saigon)
**Commit code local:** `6acc408d feat(health): detect and report extensions deleted by hand`
**Design:** `plans/reports/designer-261213-1927-removed-detection-brief.md` (Designer DONE, PM duyệt) + ruling của PM về `pruneDeleted`.

## Kết quả

Record của một `.app` bị xoá tay **ở lại** lịch sử; monitor phát hiện qua watcher thư mục cài, quét lúc kích hoạt lại và chu kỳ 6 giờ, giữ lại một lần chờ xác nhận rồi mới áp dụng; ba bề mặt hiển thị trạng thái trung tính "Đã gỡ ngoài app"; thông báo `extension-removed` bắn đúng một lần và mở Settings → Extensions. Trạng thái này không vào `issues`, nên không có chấm đỏ menu bar, không vào `HealthBanner`, không vào "Cần chú ý" / "Sửa tất cả".

## Diff theo thiết kế và ruling

### Ruling `pruneDeleted` → `recoverMoved`

`Sources/ConversionHistory.swift`
- Đổi tên `pruneDeleted` → `recoverMoved`, `pruneDeletedAsync` → `recoverMovedAsync`, viết lại doc comment theo hợp đồng mới.
- Giữ nguyên hai nhánh đúng: bỏ qua record có thư mục cha không đọc được; trỏ lại `installedPath` khi app được di chuyển sang install folder khác (giữ id, store id, chrome id, source archive).
- Bỏ hẳn nhánh `gone`: không còn `discardArchivedSource`, `store.removeIcon` hay `records.removeAll` cho record mất app. Từ nay record giữ `installedPath` cũ làm provenance.
- `folderIsUnreadable` từ `private` thành `static` nội bộ để monitor dùng cùng một định nghĩa "thư mục không đọc được".

Call site: `Sources/ConverterViewModel+Lifecycle.swift` (`onLaunch`, `refreshExtensions` — kèm comment mới) và `Sources/ExtensionUpdater.swift` (`updateIfNeeded`).

`Sources/ExtensionUpdater.swift` — thêm chặn bắt buộc đi kèm ruling: `dueForUpdateCheck` chỉ nhận record có app còn trên đĩa. Trước đây prune xoá record gone nên auto-update không bao giờ thấy; giữ record mà không chặn thì tuần tự cập nhật sẽ **build lại app người dùng vừa xoá**. Vì cùng lý do, menu dòng ở Settings ẩn "Kiểm tra store" khi app không còn (rebuild cũng cài lại app).

### `ExtensionHealthMonitor` (`Sources/Features/Health/ExtensionHealthMonitor.swift`)

- `@Published private(set) var removed: Set<ConversionRecord.ID>` — tách khỏi `issues`, không đụng `MenuBarIconState` / `HealthBanner` / `ExtensionListFilter` / `BulkActions`.
- `scan()`: record có `installedPath` mà file không còn vào tập `missing` thay vì bị bỏ qua; record `installedPath == nil` không bao giờ vào. `reportsAsRemoved` loại trừ volume `/Volumes/*` không mount và thư mục không đọc được (tái dùng `folderIsUnreadable`).
- Xác nhận 2 nhịp cho removed, song song với `notRegistered`: `splitRemovedForConfirmation` (hàm thuần, có test), `pendingRemovedConfirmation`, dùng chung `confirmDelay`. App được kéo sang install folder khác: lần quét 1 giữ lại, `recoverMoved` trỏ lại đường dẫn, lần quét 2 thấy app còn nên removed không xuất hiện.
- `apply` nhận thêm `removed:` (nil = giữ nguyên tập hiện tại, để lượt quét chỉ có finding sức khoẻ không xoá trạng thái) và `heldBackRemoved:`. Held-back giữ hiển thị nếu cặp đã announced hoặc record đang removed, nên pill không nhấp nháy.
- `announce` gộp cả hai loại cặp trong **một** lần ghi `extensionHealth.announced`: `pairs ∪ (announced ∩ heldPairs) ∪ removedPairs`. Nhờ vậy lượt quét sức khoẻ không xoá cặp `id:removed` (lỗi Designer chỉ ra), và cặp rời tập khi app xuất hiện lại → gỡ lần sau báo lại.
- `HealthNotifications.extensionsRemovedID = "extension-removed"`, `page(for:)` → `.extensions`. Thân thông báo: 1 extension dùng `health.notify.removed.body_one`, nhiều hơn thì liệt kê tối đa 3 tên + `menubar.deliveries.more`.
- `scanOnActivation()` throttle 10 giây, observer `NSApplication.didBecomeActiveNotification` đăng ký trong `start(history:)` (xem Ghi chú lệch #3).
- Watcher: `InstallFolderWatcher` mới trong `Sources/Features/Health/`; `start` giữ một watcher, `history.$records` cập nhật tập thư mục (cha của `installedPath`, chuẩn hoá, chỉ thư mục tồn tại/đọc được, tối đa 16), event → `scanSoon(after: 1.5s)`; bỏ qua khi `BulkActions.shared.resignBusy` hoặc `ConverterViewModel.shared.isRunning`.

### Watcher (`Sources/Features/Health/InstallFolderWatcher.swift`, file mới)

`DispatchSource.makeFileSystemObjectSource` với `O_EVTONLY`, mask `[.write, .delete, .rename]` (rộng hơn `.write` một chút: "Move to Trash" là rename trong thư mục, và `.delete` bắt cùng sự kiện), serial queue riêng, `cancelHandler` đóng fd. Thư mục không mở được thì không watch (im lặng, không log ồn) — activation + chu kỳ 6 giờ vẫn phủ.

### UI

- `Sources/UserModeView.swift` (RecentConversions): dấu `minus.circle` + `Theme.Colors.mute`, nhãn VoiceOver/tooltip `settings.extensions.status.removed`; dòng phụ `"<main.recent.removed_short> · <thời gian>"` (lineLimit 1, cắt đuôi); `attentionCount` và `healthyCount` chỉ đếm record còn app trên đĩa — removed không vào chip xanh lẫn chip vàng; helper `isRemoved` đọc thêm đĩa để app vừa cài lại không đọc nhầm là removed trước lượt quét kế.
- `Sources/SettingsView.swift`: `StatusPill(kind: .removed)` ở cụm trailing (không phụ thuộc `installed`); phụ đề `"vX • settings.extensions.row.removed"` thay cho key hardcode `~/Applications`; menu giữ Chi tiết/Gỡ bỏ, ẩn Ký lại/Hiện trong Finder và Kiểm tra store khi app mất.
- `Sources/Design/Components.swift`: `StatusPill.Kind.removed` (`minus.circle`, fill `mute.opacity(0.15)`, chữ `body`), thêm `.fixedSize()`.
- `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift`: `isRemovedExternally` khi `installedPath != nil && installedPath == nil` → pill `.removed` cạnh OriginLabel, `app_path` hiện **đường dẫn cũ** màu `mute`, ghi chú `extension.detail.removed_note` dưới card thông số; guard record chưa từng cài.
- Motion: `StatusMarkView` có sẵn `contentTransition` + `Theme.Motion.pick(..., reduceMotion:)`; pill Settings và header sheet dùng `Theme.Motion.micro`/`gentle` với Reduce Motion.

### Copy (7 key mới, đúng bảng của brief)

| File | Key |
|---|---|
| `copy-settings.json` | `settings.extensions.status.removed`, `settings.extensions.row.removed`, `extension.detail.removed_note` |
| `copy-main.json` | `main.recent.removed_short` |
| `copy-sheets.json` | `health.notify.removed.headline_one`, `health.notify.removed.headline_many`, `health.notify.removed.body_one` |

Đủ 4 biến thể `standard/agent × en/vi`, đúng từng ký tự theo brief; sinh lại `.strings` bằng `python3 -I scripts/gen-copy.py`. Tổng **585 key** (578 + 7; key `settings.extensions.row.missing_app` được **giữ** dù không còn call site — xem Ghi chú lệch #2).

### Tests

`Tests/HistoryStoreTests.swift` — 4 case prune cũ viết lại theo hợp đồng mới:
- `testRecoverMovedFollowsAnAppMovedToAnotherInstallFolder` (đổi tên, giữ nguyên hành vi re-point)
- `testRecoverMovedLeavesARecordAloneWhenItsFolderCannotBeRead` (đổi tên)
- `testRecoverMovedKeepsARecordWhoseAppIsGone`: record ở lại, `installedPath`/`storeId`/source/icon còn nguyên, danh sách đã lưu vẫn 1 record
- `testRecoverMovedAsyncKeepsTheGoneRecordLikeTheSyncForm`: form async giữ record và vẫn chạy scan ngoài main actor

`Tests/ExtensionHealthMonitorTests.swift` — thêm 7 test: phát hiện removed qua cả chu kỳ quét (xác nhận rồi mới áp dụng, chỉ post `extension-removed`, không vào `issues`, route mở `.extensions`); hold-back qua `apply`; announce một lần; cài lại → removed hết + cặp rời `extensionHealth.announced` → gỡ lần 2 báo lại; quét sức khoẻ không xoá cặp removed; record `installedPath == nil` không bị removed; watcher nhận thay đổi trong thư mục được theo dõi. Dùng seam có sẵn (history/defaults/sweep/post của `UserDefaults(suiteName:)`), không đụng defaults thật của máy.

### Docs

- `docs/features/health.md`: trạng thái removed, ba đường phát hiện, thông báo riêng, watcher trong bảng file, mục "Đã có test" thay cho "Chưa (test)", cập nhật neo dòng + đếm test (16) + danh sách 15 file + key mới trong block kiểm chứng.
- `docs/features/main.md`: mục 12 mới về hai chip đếm và row removed; thêm grep kiểm chứng.
- `docs/user-guide/suc-khoe-ky-lai-go-cai.md`: hành vi người dùng đổi (record ở lại, pill trung tính, thông báo, không chấm đỏ; tự cập nhật bỏ qua app đã xoá), block kiểm chứng cập nhật.
- `docs/features/extension-detail.md`: pill + đường dẫn cũ + ghi chú trong sheet, cập nhật neo (các neo này đã lệch từ trước, sửa luôn theo số thực tế của file sau thay đổi).
- `docs/features/setup.md`: số key kỳ vọng 585.

## Ghi chú lệch so với brief (kèm lý do)

1. **Tên identifier:** brief đặt `extensionsRemovedID`, task ghi `removedID`; dùng `HealthNotifications.extensionsRemovedID` theo brief. Giá trị chuỗi đúng: `"extension-removed"`.
2. **Giữ key `settings.extensions.row.missing_app`:** call site duy nhất đã thay bằng `settings.extensions.row.removed`, nên key này thành chết (copy còn hardcode `~/Applications`). Brief cho phép dọn, nhưng tiêu chí nghiệm thu của PM ghi "578+7 = 585 key", nên giữ lại để đúng con số và không xoá key ngoài phạm vi. Đề xuất dọn ở wave sau nếu PM đồng ý hạ 585 → 584.
3. **Activation scan đặt trong `ExtensionHealthMonitor.start(history:)`** thay vì `Sources/App.swift:222`: observer trong `body` của `Window` chỉ sống khi cửa sổ chính tồn tại, còn Agent Duck là app menu-bar resident — observer trong `start` phủ mọi lần kích hoạt. `Sources/App.swift` do đó không bị sửa.
4. **Chặn auto-update cho record mất app:** thêm điều kiện trong `dueForUpdateCheck` và ẩn "Kiểm tra store" — không có trong brief nhưng là hệ quả bắt buộc của ruling (trước đây prune là thứ duy nhất ngăn rebuild).
5. **`folderIsUnreadable` và `announcedKey` chuyển từ `private` sang nội bộ** để monitor dùng chung định nghĩa và test ghim được tập announced.
6. **Watcher mask `[.write, .delete, .rename]`** thay vì chỉ `.write` — cùng một loại sự kiện, phủ thêm trường hợp rename/delete tường minh. Không gặp vấn đề quyền hay fd trên máy này; degradation vẫn tồn tại (thư mục không mở được thì bỏ watch) và đã ghi trong doc comment.
7. **`plans/261107-1856-vibeduck-2-0-hardening/phase-01-critical-flow-and-data-loss.md:20`** nhắc `pruneDeleted` như một bước của phase đã hoàn tất. Đây là bản ghi lịch sử, không phải mô tả hành vi hiện tại, nên **không sửa**. `grep -rn pruneDeleted docs/` không còn kết quả.

## Kiểm chứng

| Lệnh | Kết quả |
|---|---|
| `python3 -I scripts/gen-copy.py` | `ok ... (585 keys)` cho cả 4 bảng |
| `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (585 keys)` |
| `bash scripts/test.sh` | **all green**, thoát 0; `Executed 1073 tests, with 0 failures`; các bước xcodegen, appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals, batch test picker đều qua |
| `grep -n "final class ExtensionHealthMonitor\|func start(history\|func scan(confirming\|func apply(\|private func announce"` | 34, 136, 223, 354, 416 — khớp neo trong `health.md` |
| `grep -c "func test" Tests/ExtensionHealthMonitorTests.swift` | 16 — khớp block kiểm chứng `health.md` |
| `ls Sources/Features/Health \| wc -l` | 15 — khớp block kiểm chứng |
| Vòng `for k in ...` 7 key mới + key user-guide | mỗi key đúng 1 lần trong `Resources/Localization/copy/*.json`, không in "THIẾU" |
| `grep -rn "pruneDeleted" docs/` | không kết quả |

Lần chạy đầu của `scripts/test.sh` đỏ vì lỗi biên dịch test (`monitor.apply([], ...)` cần `[:]` vì tham số thứ hai là `Set`), đã sửa; lần chạy sau xanh toàn bộ.

## Câu hỏi còn mở

1. Có nên dọn key chết `settings.extensions.row.missing_app` (và hạ số key kỳ vọng xuống 584) ở wave sau không?
2. Có muốn thêm mục "Chuyển đổi lại" vào menu dòng ở Settings (hiện chỉ có ở RecentConversions và menu bar) khi record đã bị gỡ không? Brief ghi đây là tuỳ chọn; wave này giữ nguyên menu để không mở rộng scope.
