# Review — Features: Health / Shared / Main / Setup / Migration / KeepSettings / Resign / ExtensionDetail

- **Ngày:** 2026-11-11 16:56 (Asia/Saigon)
- **Bản:** Agent Duck 2.0.10-beta
- **Phạm vi:** `Sources/Features/{Health,Shared,Main,Setup,Migration,KeepSettings,Resign,ExtensionDetail}`
- **Cách làm:** đọc mã read-only, lần theo từng đường thực thi (không chạy app, không sửa file). Các file ngoài phạm vi chỉ được đọc để xác nhận finding.
- **Đã loại trừ (đang được xử lý ở nơi khác):** beta channel không nhận bản official; log chẩn đoán giới hạn 200 dòng; stats schema-1 đọc thành rỗng; mail body còn dùng markdown GitHub.

---

## Findings (nặng nhất trước)

### 1. Import bản migration xoá nguồn đã giải nén trước khi batch chạy — mọi item sau đó fail

- **Mức độ:** high
- **Độ tin cậy:** confirmed
- **Vị trí:** `Sources/Features/Migration/MigrationArchive.swift:363`, `:367`, `:371`; `Sources/Features/Shared/ConversionQueue.swift:146-174`, `:238-250`

`importArchive()` gọi `queue.start(...)` (dòng 363, bỏ qua giá trị trả về) rồi chờ batch kết thúc bằng:

```swift
for await running in queue.$isRunning.values where !running { break }   // :367
...
MigrationArchive.removeExtracted(folder, keeping: stillUsed)             // :371
```

`ConversionQueue.start` **không** đặt `isRunning = true` khi batch bị hoãn ở câu hỏi ký: nó tạo `pendingStart` + `parkedBatch` rồi trả `true` (`ConversionQueue.swift:159-174`); chỉ `launch(...)` mới đặt `isRunning = true` (`:238-250`).

**Kịch bản hỏng (đúng ca sử dụng của tính năng — chuyển máy):** máy mới chưa có Apple Development team, `adhocAcknowledged` mặc định `false` → `asksSigningQuestion` trả true → batch bị parked, `isRunning` vẫn `false`. Vòng `for await` nhận ngay giá trị `false` đầu tiên và thoát; dòng 371 xoá thư mục giải nén. Người dùng bấm "Convert Anyway" → `confirmParkedBatch()` → `launch` → mỗi `QueueItem.prepare` trả về URL nằm trong thư mục vừa bị xoá (`MigrationArchive.swift:201-206` trả `local` mà không kiểm tra tồn tại) → **toàn bộ batch fail**, và bản export vừa import đã mất khỏi đĩa.

Hai biến thể cùng gốc:
- `start` trả `false` (bị từ chối vì `canStartNewFlow` false hoặc đang có `parkedBatch`): thư mục vẫn bị xoá, người dùng không thấy thông báo nào ngoài việc cửa sổ chính hiện lên.
- Lần import trước bị parked, lần import sau chạy `removeExtracted(keeping: kept)` (`:339`) và xoá luôn thư mục của lần trước đang chờ.

**Hướng sửa:** kiểm tra giá trị trả về của `start`; chỉ dọn khi batch đã thực sự chạy (ví dụ chờ `isRunning` chuyển sang `true` rồi `false`, hoặc để `ConversionQueue` dọn khi batch kết thúc), và không xoá thư mục giải nén khi batch còn parked.

---

### 2. `MainWindow.show()` không có đường dự phòng khi `openAction` là nil

- **Mức độ:** medium
- **Độ tin cậy:** plausible (phụ thuộc việc app có thể launch mà không tạo cửa sổ — xem câu hỏi mở #1)
- **Vị trí:** `Sources/SettingsWindowController.swift:83-96`; nguồn gán duy nhất: `Sources/App.swift:624` (`RootView.onAppear`)

```swift
static func show(using openWindow: OpenWindowAction?) {
    MenuBarDiagnostics.shared.record("open main window")
    NSApp.setActivationPolicy(.regular)
    openWindow?(id: "main")          // nil → không làm gì
    NSApp.activate(ignoringOtherApps: true)
    ...
}
```

`openAction` chỉ được gán trong `RootView.onAppear`. Nếu app khởi động mà nội dung cửa sổ chưa từng xuất hiện (login item, hoặc mở lại sau khi đóng cửa sổ cuối — chính `AppDelegate` mô tả trạng thái này ở `App.swift:60-63`, và `applicationShouldHandleReopen` tồn tại vì lý do đó), thì `openAction` là nil suốt vòng đời process.

**Kịch bản hỏng:** người dùng bấm "Open Agent Duck" trên menu bar (hoặc click notification, hoặc một Shortcut gọi `MainWindow.show()`, hoặc `ConversionQueue.start` bị từ chối) → không có cửa sổ nào hiện ra, không có thông báo. App còn bị đặt `.regular` trong lúc không có cửa sổ, rồi `ActivationPolicy.refresh()` kéo về `.accessory` ở lần đổi activation kế tiếp — tức là trạng thái menu bar trên Space full-screen cũng không được cải thiện.

**Hướng sửa:** fallback `NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)` hoặc `NSApp.sendAction(#selector(NSApplication.arrangeInFront:), to: nil, from: nil)` khi `openWindow` nil.

---

### 3. Di chuyển `.app` đã convert làm mất danh tính record và bản lưu nguồn

- **Mức độ:** medium
- **Độ tin cậy:** confirmed (đường mã rõ; tần suất phụ thuộc người dùng)
- **Vị trí:** `Sources/ConversionHistory.swift:311-325` (`pruneDeleted`), `Sources/Features/Shared/ExtensionRecovery.swift:44-52` (`run`), `:197-217` (`adopt`)

`onLaunch` chạy `pruneDeleted()` trước rồi mới `ExtensionRecovery.run(...)` (`ConverterViewModel+Lifecycle.swift:9-14`). `pruneDeleted` xoá record khi `installedPath` không còn tồn tại **và** đưa bản lưu nguồn vào Trash (`discardArchivedSource`). `ExtensionRecovery` sau đó adopt lại app ở đường dẫn mới với `storeId: nil, chromeId: nil` và `sourcePath` là đường dẫn "recovered" không tồn tại.

**Kịch bản hỏng:** người dùng kéo app từ `~/Applications` sang `/Applications` (thao tác bình thường trên macOS). Lần chạy sau: record cũ bị xoá + bản lưu nguồn vào Trash; record mới không có `storeId` (auto-update từ Chrome Web Store dừng), không có `chromeId` (carry-over settings dừng), không có source (không reconvert được). Không có cảnh báo nào.

**Hướng sửa:** `pruneDeleted` đối chiếu `identityKey`/`appName` trước khi xoá, hoặc `adopt` chuyển record cũ sang `installedPath` mới thay vì tạo record mới.

---

### 4. `MainWindow.show()` bỏ miniaturize mọi cửa sổ, không riêng cửa sổ chính

- **Mức độ:** low
- **Độ tin cậy:** confirmed
- **Vị trí:** `Sources/SettingsWindowController.swift:89-93`

```swift
for window in NSApp.windows where window.isMiniaturized { window.deminiaturize(nil) }
```

**Kịch bản:** người dùng thu nhỏ cửa sổ Settings rồi đóng cửa sổ chính; bấm "Open Agent Duck" → cả cửa sổ Settings bật lên theo. Nên lọc theo `identifier == "main"` hoặc `canBecomeMain` + cửa sổ đang mở.

---

### 5. Mỗi lần gửi report đều để lại một bản trên đĩa, không bao giờ dọn

- **Mức độ:** low
- **Độ tin cậy:** confirmed
- **Vị trí:** `Sources/Features/Health/ReportMailer.swift:24-25`, `:57-67`

`send(...)` luôn gọi `write(report())` **trước** khi thử soạn mail, nên cả đường thành công cũng ghi `~/Library/Application Support/Vibeduck/Reports/Agent Duck Report-<ngày giờ>.txt`. Changelog chỉ nói tới việc ghi file khi máy không có mail account. Nội dung gồm tên extension, team id và log (đã redact path). Không có chỗ nào xoá hay giới hạn số file → tích tụ dần, và người dùng không biết mình còn một bản sao trên đĩa.

**Hướng sửa:** chỉ ghi file khi `NSSharingService` không dùng được, hoặc dọn các report cũ (giữ N bản gần nhất) khi ghi bản mới.

---

### 6. Export migration xoá file đích trước khi nén xong

- **Mức độ:** low
- **Độ tin cậy:** confirmed
- **Vị trí:** `Sources/Features/Migration/MigrationArchive.swift:118-121`

```swift
if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
try ditto([...])
```

`NSSavePanel` đã hỏi "Replace", nhưng nếu `ditto` fail (timeout 600 s, đĩa đầy, quyền) thì người dùng mất cả bản export cũ lẫn bản mới. Nên ghi ra file tạm cùng thư mục rồi `replaceItemAt`.

---

### 7. `LogRedactor` dừng ở `" - "` đầu tiên nên tên thư mục có `" - "` bị lộ phần đuôi

- **Mức độ:** low
- **Độ tin cậy:** confirmed
- **Vị trí:** `Sources/Features/Health/LogRedactor.swift:32` (regex `(?<![:/\w])(?:~/|/)[^\n]*?(?=\s-|\n|$)`)

**Kịch bản:** log `$ viaduct /Users/me/My - Folder/x.crx --install` → kết quả `<path> - Folder/x.crx --install`. Tên account không lộ, nhưng tên thư mục thì lộ — đúng thứ mà doc-comment của file nói là phải giữ lại trên máy. Đây là đánh đổi đã ghi trong comment, nhưng trường hợp `" - "` nằm *trong* path là lỗ thật, không phải đánh đổi.

---

### 8. `LogRedactor` chỉ xử lý path; mọi định danh không phải path trong log engine vẫn vào report

- **Mức độ:** low
- **Độ tin cậy:** plausible (lỗ hổng có thật trong mã; chưa chứng minh được engine in ra định danh nào)
- **Vị trí:** `Sources/ConverterViewModel.swift:726` (`appendLog(text)` cho mọi dòng engine in ra), `Sources/Features/Health/LogRedactor.swift:12-53`

`DiagnosticsExport` lấy nguyên `vm.logLines`, và `LogRedactor` chỉ thay path tuyệt đối. Mọi thứ khác engine in ra — ví dụ dòng `Signing Identity: Apple Development: <Tên người> (<TeamID>)` nếu engine chuyển tiếp output của `xcodebuild`, hay tên host trong thông báo lỗi — đi thẳng vào file report và vào mail đính kèm. Không có test nào chặn điều này.

**Hướng sửa:** thêm một luật redact cho `Apple Development: …` / `Developer ID …: …` và cho email/hostname, hoặc whitelist những dòng được phép vào report.

---

### 9. Dead code / trùng lặp đáng dọn

- **Mức độ:** low
- **Độ tin cậy:** confirmed

| Vị trí | Vấn đề |
|---|---|
| `Sources/Features/Shared/ConversionQueue.swift:43`, `Sources/Features/Migration/MigrationArchive.swift:207` | `QueueItem.note` chỉ được ghi, không nơi nào đọc (`ConversionQueueView` không dùng). Thông báo "Downloads from the Chrome Web Store" không bao giờ hiện ra với người dùng. |
| `Sources/Features/Migration/MigrationArchive.swift:15` | `Entry.name` được ghi khi export nhưng khi import chỉ dùng `entry.appName` (`:199`) — trường chết trong manifest. |
| `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift:1-57` | Toàn bộ enum là wrapper pass-through 1-1 quanh `Stager` / `StoreSnapshotReader` (`holdsSeed`, `removeLeftoverSeeds`, `locate`, `snapshot`, `stageWithSeed`). Không có logic riêng; có thể bỏ và gọi thẳng. |
| `Sources/Features/Main/WebStoreLinkInstall.swift:61-67` | `canStart` lặp lại cổng của `ConverterViewModel.canPickInput` (`ConverterViewModel.swift:257-263`) với một biến thể điều kiện `phase`. Hai bản sao của cùng một luật, dễ lệch nhau khi một bên đổi. |
| `Sources/Features/Shared/ExtensionRecovery.swift:85-86` | `Found.name` và `Found.appName` luôn được gán cùng một giá trị; `adopt` đọc cả hai. Một trường là thừa. |

---

## Những chỗ đã kiểm và thấy đúng (để đối chiếu phạm vi)

- `LevelDBReader` / `Snappy`: mọi độ dài, offset, restart count, block handle đều được kiểm trước khi dùng; MANIFEST hỏng thì fallback đọc toàn bộ file; merge theo sequence number đúng.
- `BackgroundHookPatcher` / `SeedScriptBuilder`: escape `jsString`, `__proto__` dùng computed key, `fileInside` chặn `..` và symlink ra ngoài, giới hạn 200 tầng lồng.
- `UndoRemovalWindow`: `close()` → `commitPendingRemoval()` khớp với `scheduleCommit` của history; Undo huỷ đúng một lần, không commit kép.
- `WebStoreDownloadState`: `downloadAndConvert` gọi `finish()` trên mọi nhánh (`App.swift:378-381`) — không có card tải bị kẹt.
- `MenuBarDiagnostics`: chỉ ghi vùng thô (`menu bar` / `elsewhere`) và `inside/outside status item`, không giữ toạ độ — đúng như doc-comment.
- `ExtensionResigner`: thứ tự ký inside-out, kiểm sandbox sau khi ký, `pluginkit` fail được coi là "đã đăng ký" (không báo sai).

---

## Câu hỏi chưa giải quyết

1. **App có thể launch mà không tạo cửa sổ không?** Finding #2 phụ thuộc điều này. Cần thử: đóng cửa sổ chính → thoát app → mở lại → cửa sổ có hiện không? Nếu SwiftUI `Window` luôn tạo cửa sổ khi launch thì #2 chỉ còn là phòng xa (nhưng vẫn nên có fallback vì `openAction` là optional).
2. **`NSSavePanel` có phát `willCloseNotification` khi Cancel không?** Nếu không, `DiagnosticsExport.save()` / `StatsExport.save()` để app ở `.regular` sau khi người dùng Cancel, và menu bar lại không mở được trên Space full-screen cho tới lần đổi app kế tiếp. Cần thử trên máy thật.
3. **`ResignReport.show` dùng `alert.runModal()`** (`ExtensionResigner.swift:291-330`) từ một `Task` sau khi "Re-sign all" xong, khi app có thể đang `.accessory` và không active (người dùng đã sang Safari). Alert modal có thể hiện sau cửa sổ app khác và chặn UI. Cần thử.
4. **`Stager.stage` đặt tên thư mục theo tên extension** (`Stager.swift:50`): hai extension cùng tên trong một batch dùng chung thư mục, và `Staged.finish()` của cái trước xoá thư mục của cái sau. Hiện an toàn vì queue chạy tuần tự, nhưng không có gì trong mã bảo đảm điều đó — nên thêm UUID vào tên thư mục.
5. **`ExtensionHealthMonitor.scan()` chạy `pluginkit` cho từng appex mỗi 6 giờ** (`ExtensionResigner.swift:211-218`): chi phí tiến trình, không phải bug, nhưng đáng đo nếu người dùng có nhiều extension.
