# Review lõi ứng dụng — Sources/*.swift và Sources/Core/

- **Ngày:** 2026-11-11 16:56 (Asia/Saigon)
- **Phiên bản:** 2.0.10-beta
- **Phạm vi:** `Sources/*.swift` (top level) và `Sources/Core/*.swift`. Đọc thêm `Sources/Conversion/`, `Sources/Features/` và `Extension/` chỉ để xác nhận finding.
- **Ngoài phạm vi:** `Sources/Features/`, `Extension/scripts/` (reviewer khác phụ trách).
- **Không báo lại:** beta channel không nhận bản official; diagnostics log giới hạn 200 dòng; stats schema-1 đọc thành rỗng.
- **Kiểm chứng:** `xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -derivedDataPath /tmp/vd-review-core-dd` → **598 test, 0 failure**. Không finding nào dưới đây bị test hiện có bắt được.

---

## 1. [HIGH · confirmed] Nút Browse / ⌘O tái dùng `appName` của extension trước → extension thứ hai ghi đè app và bản ghi lịch sử của extension thứ nhất

**Vị trí**

- `Sources/ConverterViewModel.swift:909-927` — `pickInput(allowBatch:)`
- `Sources/ConverterViewModel.swift:869-881` — `selectInput(path:)`, đặc biệt dòng 879-881
- `Sources/ConverterViewModel.swift:684` — `resetUserFlow()` là nơi duy nhất xoá `options.appName`

**Cơ chế**

`selectInput` chỉ đặt `options.appName` khi nó đang rỗng:

```swift
options.inputPath = path
if options.appName.isEmpty {
    options.appName = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
}
```

`pickInput` gọi thẳng `selectInput(path:)` mà **không** gọi `resetUserFlow()` trước. Mọi entry point khác đều reset trước (`acceptSingleDrop`, `reselect`, `retry(.chooseFile)`, `downloadAndConvert`, `ConversionQueue.convert`, `reconvert`). Hai đường không reset:

1. Nút **Browse** trong `ctaBlock` case `.idle` (`Sources/UserModeView.swift:390-397`).
2. **⌘O** → `ConvertExtensionCommands` (`Sources/App.swift:556-566`) → `ConverterViewModel.shared.pickInput(allowBatch: true)`. `canPickInput` vẫn `true` ở phase `.done`, nên ⌘O bấm được ngay trên thẻ Delivered.

**Kịch bản hỏng cụ thể**

1. Convert extension A (`/tmp/A.crx`). `options.appName == "A"`. Kết quả: `~/Applications/A.app`, bản ghi lịch sử có `appName = "A"`, `identityKey = "A"`, source lưu ở `sources/<uuid-A>/A.crx`.
2. Thẻ Delivered hiện ra. Bấm **⌘O**, chọn extension B (`/tmp/B.crx`).
3. `selectInput` giữ `options.appName == "A"` (không rỗng).
4. `beginConversion` → `options.request(...)` → `ConversionRequest.arguments()` (`Sources/Core/ConversionRequest.swift:100-110`) sinh `--app-name A --bundle-id com.vibeduck.A`.
5. Engine cài B **đè lên** `~/Applications/A.app`. A mất app.
6. `recordFinishedRun` (`Sources/ConverterViewModel.swift:464-482`) dựng `FinishedRun(appName: "A", sourcePath: "/tmp/B.crx", ...)`.
7. `ConversionHistory.add` (`Sources/ConversionHistory.swift:180-186`) tính `key = identityKey(storeId: nil, chromeId: nil, appName: "A") = "A"` → khớp bản ghi A → **thay thế tại chỗ**, giữ nguyên `id` của A.
8. `ExtensionUpdater.archiveSource(sourcePath: "/tmp/B.crx", recordID: A.id, appName: "A")` → `replaceItemAt` **xoá luôn** source đã lưu của A.

Kết quả: app A, bản ghi lịch sử A và source lưu trữ A đều bị B ghi đè. Không có undo, không có cảnh báo.

Biến thể nhẹ hơn nhưng phổ biến hơn: chọn A rồi bấm Browse chọn B **trước khi** convert A → B được cài thành `A.app` với bundle id `com.vibeduck.A`, tức là sai tên app và sai bundle id ngay từ lần đầu.

**Hướng sửa:** cho `pickInput` gọi `resetUserFlow()` trước `selectInput`, hoặc cho `selectInput` reset `options.appName` khi `path` khác `options.inputPath` hiện tại (các caller cần giữ tên — `reconvert`, `ConversionQueue.convert`, `downloadAndConvert` — đều set `options.appName` ngay sau `selectInput` nên không bị ảnh hưởng).

---

## 2. [MEDIUM · confirmed] `failureSummary` chứa đường dẫn tuyệt đối đi thẳng vào **subject** của email báo lỗi, trong khi file đính kèm đã được redact

**Vị trí**

- `Sources/UserModeView.swift:412` — `FeedbackSheetState.shared.present(title: vm.failureSummary)`
- `Sources/Features/Health/FeedbackSheet.swift:105-108` — `draftTitle` → `title`
- `Sources/Features/Health/FeedbackSheet.swift:121` — `ReportMailer.send(title: trimmedTitle, ...)`
- `Sources/Features/Health/ReportMailer.swift:33` — `service.subject = StatsReport.subject(title)`

**Nguồn `failureSummary` có chứa đường dẫn**

| Dòng | Nội dung |
|---|---|
| `Sources/ConverterViewModel.swift:572` | `"… It was at \(record.sourcePath)."` — đường dẫn tuyệt đối đầy đủ, chứa tên tài khoản macOS |
| `Sources/ConverterViewModel.swift:699` | `options.validationError()` → `"Input path does not exist: \(inputPath)"` (`Sources/ConvertOptions.swift:31`) |
| `Sources/ConverterViewModel+Xcode.swift:99` | `"Xcode said: " + <output của xcodebuild>` — output build thường chứa đường dẫn |
| `Sources/ConverterViewModel.swift:809` | `failureText(for:)` → `reason.raw`, tức nguyên văn dòng `✗` của CLI |

**Kịch bản hỏng**

1. Convert một extension, sau đó xoá file nguồn.
2. Bấm "Reconvert" trên bản ghi đó → `reconvert` set `failureSummary = "The original file has moved or been deleted, so it can't be converted again. It was at /Users/merlindumbledore/Library/Application Support/Vibeduck/sources/…/Dark Reader.crx."`
3. Thẻ Failed hiện ra. Bấm **Report** → `FeedbackSheetState.present(title: vm.failureSummary)`.
4. Sheet mở với `title` đã điền sẵn đường dẫn đó. Người dùng bấm Submit.
5. `StatsReport.subject(title)` cắt còn 200 ký tự nhưng **không redact** → subject email gửi tới `hovuminhduc@gmail.com` chứa `/Users/merlindumbledore/…`.

Đây là lỗ hổng đúng vào chỗ `DiagnosticsExport` cố tình bịt: comment tại `Sources/Features/Health/DiagnosticsExport.swift:26-33` nói rõ file báo cáo "must not identify the Mac or the person using it", và `LogRedactor` thay mọi đường dẫn tuyệt đối bằng `<path>`. Subject thì không đi qua `LogRedactor`.

**Hướng sửa:** cho `StatsReport.subject` chạy qua `LogRedactor` (hoặc một hàm redact đường dẫn dùng chung), hoặc đừng đưa `failureSummary` vào subject — chỉ dùng nó làm placeholder trong body.

---

## 3. [MEDIUM · confirmed] `selectInput` không kiểm tra `path` khi callback inspect trả về → tên và icon của input cũ gán cho input mới

**Vị trí:** `Sources/ConverterViewModel.swift:884-892`

```swift
ExtensionInspector.inspect(path: path) { [weak self] info in
    guard let self else { return }
    self.inspecting = false
    self.extInfo = info          // ← không kiểm tra options.inputPath == path
    if let n = info?.name, !n.hasPrefix("__MSG_"), self.options.appName.isEmpty {
        self.options.appName = n
    }
}
```

Ngay bên dưới, task `compatibilityCheck` **có** kiểm tra (`Sources/ConverterViewModel.swift:899-903`: `self.options.inputPath == path`), nên đây là chỗ thiếu nhất quán chứ không phải chủ ý.

**Kịch bản hỏng**

1. Người dùng kéo thả một file `.zip` lớn (A, ~200 MB). `acceptSingleDrop` → `selectInput(A)` → `ExtensionInspector.inspect` chạy trên `DispatchQueue.global` và phải `SafeUnzip.extract` toàn bộ archive (timeout 300 s, `Sources/Core/SafeUnzip.swift:203`).
2. Trong lúc chờ, người dùng kéo thả một `.crx` nhỏ (B). `canReselect` vẫn `true` (phase còn `.idle`), nên drop được nhận → `selectInput(B)`.
3. Inspect của B xong sau ~0,2 s → `extInfo = B`.
4. Inspect của A xong sau ~3 s → `extInfo = A` (đè lên), `options.inputPath` vẫn là B.
5. Convert B. `recordFinishedRun` (`Sources/ConverterViewModel.swift:464-482`) lấy `name` từ `extInfo!.name` và `iconData` từ `extInfo?.icon` → bản ghi lịch sử của B mang **tên hiển thị và icon của A**.

Hai `inspect` chạy song song trên global queue nên thứ tự hoàn tất không được đảm bảo.

**Hướng sửa:** thêm `guard self.options.inputPath == path else { return }` vào đầu callback, giống task `compatibilityCheck` ngay dưới.

---

## 4. [MEDIUM · confirmed] Rebuild tự động từ Chrome Web Store không có timeout → engine treo là giữ slot vĩnh viễn, mọi conversion sau đó đứng ở "Waiting for a background update to finish…"

**Vị trí**

- `Sources/ExtensionUpdater.swift:387-420` — `rebuild(sourcePath:appName:)`
- `Sources/ExtensionUpdater.swift:283-296` — `updateIfNeeded()`
- `Sources/CLIRunner.swift:400-420` — `run(args:onLine:onExit:)` gọi `ProcessSupervisor.shared.start(... timeout: nil)`
- `Sources/Conversion/ConversionPipeline.swift:88-91` — dòng chờ slot

**Cơ chế**

`rebuild` chờ engine bằng `withCheckedContinuation` chỉ được resume từ closure `onExit`:

```swift
code = await withCheckedContinuation { cont in
    try runner.run(args: ..., onLine: { ... }) { c in cont.resume(returning: c) }
}
```

`CLIRunner.run` không truyền `timeout`, nên `ProcessSupervisor` không có hạn chót nào. Nếu `node` hoặc `xcodebuild` con treo (chờ prompt keychain, `codesign` kẹt, mạng treo khi resolve), continuation không bao giờ resume.

**Kịch bản hỏng**

1. Auto-update bật, một extension store có bản mới. `updateIfNeeded` → `isRunning = true` → `update(rec)` → `rebuildRecord` → `rebuild` → `lease.acquire(owner: .autoUpdate)` thành công.
2. `xcodebuild` treo (ví dụ chờ hộp thoại keychain không hiện ra vì app chạy nền).
3. `rebuild` treo ở `withCheckedContinuation`. `isRunning` giữ `true` vĩnh viễn.
4. Hệ quả dây chuyền:
   - `ConverterViewModel.isBusy` (`Sources/ConverterViewModel.swift:290`) luôn `true` → `Updater.shouldPostponeRelaunchForUpdate` không bao giờ cho Sparkle cài bản mới.
   - `updateIfNeeded` (`:284`) `guard !isRunning` → không bao giờ chạy lại.
   - `CLILease` bị giữ → người dùng bấm Convert, `ConversionPipeline.start` in ra "→ Waiting for a background update to finish…" và **đứng mãi**.
5. Không có UI nào để huỷ rebuild này. `cancelRunningUpdate()` chỉ được gọi từ luồng thoát app (`App.swift:108`).

**Hướng sửa:** truyền một `timeout` hợp lý cho `CLIRunner.run` trong `rebuild` (ví dụ 15-20 phút, dài hơn hẳn một build bình thường), hoặc bọc `withCheckedContinuation` bằng `withTaskCancellationHandler` + một deadline riêng.

---

## 5. [MEDIUM · plausible] `pruneDeleted` xoá bản ghi và tống source lưu trữ vào Trash khi `installedPath` tạm thời không đọc được

**Vị trí**

- `Sources/ConversionHistory.swift:311-325` — `pruneDeleted()`
- Gọi từ `Sources/ConverterViewModel+Lifecycle.swift:9` (mỗi lần launch) và `Sources/ExtensionUpdater.swift:285` (mỗi lượt auto-update)

```swift
let gone = records.filter { rec in
    guard let p = rec.installedPath else { return false }
    return !fm.fileExists(atPath: p)
}
for rec in gone {
    ExtensionUpdater.discardArchivedSource(rec.sourcePath)   // → Trash
    store.removeIcon(id: rec.id)
}
records.removeAll { goneIDs.contains($0.id) }
```

**Kịch bản hỏng**

App đã convert nằm ở `~/Applications` (`Sources/Features/Shared/ExtensionRecovery.swift:31-34`). Nếu `~/Applications` là symlink trỏ tới một volume ngoài chưa mount, hoặc home nằm trên volume mạng chưa sẵn sàng lúc login, thì `fileExists` trả `false` cho **mọi** bản ghi. Lần launch đó:

- Toàn bộ lịch sử bị xoá khỏi `history.json`.
- Toàn bộ source lưu trữ trong `sources/<uuid>/` bị chuyển vào Trash.
- Icon bị xoá.

`ExtensionRecovery.run` chạy ngay sau đó (`ConverterViewModel+Lifecycle.swift:13`) và có thể adopt lại app từ `~/Applications`, nhưng bản ghi mới có `recovered = true`, `sourcePath` trỏ tới một đường dẫn không tồn tại (`ConversionHistory.swift:246-252`), `storeId = nil` — nên không thể rebuild và không còn auto-update. Source gốc đã mất.

Đây là hành vi có chủ đích cho trường hợp người dùng xoá app thật, nhưng không có biện pháp phòng vệ nào cho trường hợp "đọc không được" khác "không tồn tại".

**Hướng sửa:** chỉ prune khi thư mục cha của `installedPath` tồn tại và đọc được (ví dụ `FileManager.isReadableFile(atPath: parentDir)`), hoặc yêu cầu hai lần launch liên tiếp đều thấy mất trước khi xoá source.

---

## 6. [LOW · confirmed] `removeImmediately` truyền `appName` chưa qua `SafeName` vào `--uninstall`

**Vị trí:** `Sources/ConversionHistory.swift:424-428`

```swift
let appName = record.resolvedAppName
Task {
    let result = await CLIRunner.runOnce(args: ["--uninstall", appName])
```

`resolvedAppName` là `appName ?? name` nguyên bản, không qua `SafeName`. Mọi đường khác tới engine đều làm sạch: `ConversionRequest.arguments()` dùng `SafeName.fileName(appName)` (`Sources/Core/ConversionRequest.swift:104`), và `SafeName` cố tình bỏ tiền tố `-` để "no value that a CLI parser reads as a flag" (`Sources/Core/SafeName.swift:14-16`).

**Kịch bản:** một extension có manifest name `--force` (hoặc người dùng gõ tay tên đó vào ô app name) → bản ghi có `appName = "--force"` → lệnh thành `viaduct --uninstall --force`. Engine nhận thêm một flag thay vì tên app; uninstall không chạy đúng, và nhánh fallback `FileManager.removeItem(atPath: appPath)` mới là thứ thực sự xoá app.

Mức độ thấp vì chỉ người dùng cục bộ tự tạo được tên đó, nhưng đây là chỗ duy nhất trong codebase thiếu lớp làm sạch này.

---

## 7. [LOW · confirmed] `HistoryStore.write` ghi đè `history.json` hỏng mà không sao lưu

**Vị trí:** `Sources/Core/HistoryStore.swift:121-131`

```swift
do { settled = try readFile()?.file.legacyImported ?? false }
catch let error as StoreError { throw error }
catch { settled = false }        // ← file hỏng: coi như chưa migrate
try writeFile(...)               // ← ghi đè, không backup
```

`open()` xử lý đúng trường hợp này lúc launch (`moveAside`, `:246-256`), nhưng nếu file hỏng **sau** khi app đã chạy (đĩa lỗi, một process khác ghi dở), thì `persist()` kế tiếp sẽ ghi đè mất nội dung cũ mà không để lại bản sao. `keepRawCopy` chỉ chạy trong `open()`.

**Hướng sửa:** trong nhánh `catch` không phải `StoreError`, gọi `keepRawCopy` (hoặc `moveAside`) trước khi ghi.

---

## 8. [LOW · confirmed] `Updater.shouldPostponeRelaunchForUpdate` poll 2 giây không có hạn chót

**Vị trí:** `Sources/Updater.swift:141-152`

```swift
func waitUntilIdle() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
        guard let self else { return }
        if self.isBusy() { waitUntilIdle() } else { installHandler() }
    }
}
```

Nếu `isBusy()` không bao giờ về `false` (xem finding 4), vòng poll chạy suốt đời process và bản cập nhật không bao giờ được cài. Không có giới hạn số lần thử, không có thông báo cho người dùng.

Ngoài ra `ConverterViewModel.isBusy` (`Sources/ConverterViewModel.swift:290`) **không** bao gồm `ConversionQueue.shared.isRunning`. Giữa hai item của một batch có đúng một lượt main-loop mà `hasActiveAttempt == false` và `engineBusy == false`; nếu lần poll rơi đúng lượt đó, Sparkle sẽ relaunch giữa batch. Xác suất thấp (poll 2 s một lần) nhưng `confirmQuitIfRunning` (`Sources/App.swift:99`) đã phải kiểm tra `queue.isRunning` riêng vì lý do này — `isBusy` nên làm giống.

---

## 9. [LOW · confirmed] `SettingsView` tạo thêm một `ExtensionUpdater` cho mỗi cửa sổ Settings

**Vị trí:** `Sources/SettingsView.swift:71-75`

```swift
init(vm: ConverterViewModel) {
    ...
    storeChecker = ExtensionUpdater(history: vm.history)
}
```

`ExtensionUpdater.init` đăng ký vào `Self.live` (`Sources/ExtensionUpdater.swift:118`). Mỗi lần mở Settings (sau khi `windowWillClose` đặt `Self.shared = nil`) lại tạo một instance mới. Instance này dùng chung `CLILease` nên engine vẫn tuần tự, nhưng `checkNow` → `rebuildRecord` gọi `archiveSource` và `history.updateSource` **trước** khi lấy lease (`Sources/ExtensionUpdater.swift:352-354`), nên hai rebuild cùng một bản ghi có thể chồng nhau ở bước archive.

**Hướng sửa:** dùng lại `vm.extensionUpdater` (đã có sẵn và đã được inject) thay vì tạo mới.

---

## 10. [LOW · confirmed] Dead code

| Vị trí | Ghi chú |
|---|---|
| `Sources/SigningAccount.swift:99` | `xcodeTeamPresent()` — không có caller nào trong `Sources/` hay `Tests/` |
| `Sources/UserModeView.swift:544` | `if vm.isRunning { vm.cancel() }` trong `reselect()` — không bao giờ đúng: `reselect` chỉ tới được qua `cardPicks`, mà `cardPicks` đòi `vm.canPickInput`, đòi `!hasActiveAttempt` |
| `Sources/ConverterViewModel+Xcode.swift:146-149` | `if options.inputPath.isEmpty { phase = .idle } else { phase = .idle; userConvert() }` — hai nhánh cùng set `phase = .idle` |

---

## Ghi chú: những chỗ đã kiểm tra và thấy đúng

Để tránh reviewer khác đào lại:

- **`ProcessSupervisor`** (`Sources/Core/ProcessSupervisor.swift`): mô hình 3 sự kiện (`stdout` EOF, `stderr` EOF, child exit) + `eofGrace` cho grandchild giữ pipe là đúng; `retire` trước `reap` giữ pid/pgid được reserve; `RunHandle` xử lý cancel-trước-khi-có-run; `terminateAll` không deadlock với `queue.sync` vì mọi callback đều `DispatchQueue.main.async` (không blocking).
- **`CLILease`** (`Sources/Core/CLILease.swift`): token so khớp nên cancel muộn không chạm được job của owner kế tiếp. `acquire` không hỗ trợ cancellation, nhưng mọi caller hiện tại đều kiểm tra `generation`/`stopping` sau khi acquire nên không có đường treo.
- **`ConversionPipeline`** (`Sources/Conversion/ConversionPipeline.swift`): không có `await` giữa `token = held` và `engine.run(...)`, nên cancel không thể lọt vào khe đó.
- **`SafeUnzip`**: kiểm tra listing (`..`, đường dẫn tuyệt đối, số entry, kích thước khai báo) trước khi giải nén, đo lại kích thước sau, và xoá symlink trỏ ra ngoài — không thấy đường vượt qua.
- **`ConversionStats`**: không có đường dẫn, tên extension, hostname hay account trong entry; `chromeId` là id công khai của store. `append` là read-modify-write nhưng chỉ được gọi từ main actor nên không mất entry.
- **`InstallProgressBridge`**: snapshot chỉ chứa `state`/`fraction`/`title`/`subtitle`/`failureCode`/`token`/`forId`/`installed` — không có đường dẫn. `FailureCode.classify` chỉ gửi code, không gửi text.
- **`LogRedactor`**: redact đúng cho dòng `$ viaduct <path> --flag`; chỉ hở ở subject email (finding 2).

---

## Câu hỏi chưa giải quyết

1. **`pickInput` có nên reset flow không?** Finding 1 sửa được ở hai chỗ (`pickInput` hoặc `selectInput`). Chọn chỗ nào phụ thuộc vào việc có caller nào cố ý muốn giữ `appName` khi đổi `inputPath` hay không. Tôi không tìm thấy caller nào như vậy, nhưng `reconvert` set `options.appName` ngay sau `selectInput` nên nếu sửa ở `selectInput` thì cần xác nhận thứ tự đó vẫn đúng.
2. **`failureSummary` có phải là nguồn duy nhất vào subject không?** `FeedbackSheetState.present(title:)` còn được gọi từ đâu nữa? Trong phạm vi tôi đọc chỉ có `UserModeView.swift:412` truyền title; các chỗ khác (`SettingsView.swift:281`, `App.swift:537`) gọi không tham số. Nếu có đường khác truyền text người dùng gõ thì rủi ro thấp hơn.
3. **`ExtensionUpdater.rebuild` nên có timeout bao lâu?** Một build Xcode hợp lệ trên máy chậm có thể mất 10-15 phút. Cần người nắm số liệu thực tế của engine để chọn ngưỡng không cắt nhầm build hợp lệ.
4. **`pruneDeleted` có nên giữ source khi prune không?** Hiện tại prune xoá cả source để auto-update không rebuild app người dùng đã xoá. Nếu đổi sang giữ source thì cần một cách khác để `dueForUpdateCheck` bỏ qua bản ghi đã mất app — hiện `dueForUpdateCheck` (`Sources/ExtensionUpdater.swift:271-278`) chỉ lọc theo `storeId` và `lastUpdateCheck`, không kiểm tra app còn tồn tại.
5. **`isBusy` có nên gồm `ConversionQueue.shared.isRunning`?** Tôi đề xuất có (finding 8), nhưng cần xác nhận không có chỗ nào dựa vào việc `isBusy` là `false` giữa hai item của batch.
