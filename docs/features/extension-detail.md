# Sheet chi tiết, gỡ cài và hoàn tác gỡ (ExtensionDetail)

Từ một hàng extension đã convert — ở Settings → Extensions hoặc ở cột "gần đây" của cửa
sổ chính — người dùng mở một sheet chi tiết, có thể ký lại extension, hiện nó trong
Finder, hoặc gỡ cài hẳn. Gỡ cài có một cửa sổ hoàn tác 15 giây trước khi xoá thật.
Toàn bộ ở `Sources/Features/ExtensionDetail/`; lịch sử và xoá file ở `Sources/ConversionHistory.swift`.

## Người dùng thấy gì

1. **Mở sheet chi tiết.** Nhấn một hàng extension ở Settings → Extensions
   (`Sources/SettingsView.swift:984`) hoặc ở `RecentConversions` trong cửa sổ chính
   (`Sources/UserModeView.swift:969`). Sheet `ExtensionDetailSheet`
   (`Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:7`) hiện tiêu đề "Chi tiết
   extension" (`extension.detail.window_title`), header với icon, tên và dòng phụ
   "<id> • v<version>", pill trạng thái sức khoẻ nếu app còn trên đĩa (hoặc pill "Đã gỡ
   ngoài app" khi app đã bị xoá), và mục "Thông số
   kỹ thuật" (`extension.detail.section.tech`) gồm: "Đường dẫn gói ứng dụng:"
   (`extension.detail.label.app_path`), cách ký (`label.signing` — giá trị "ad-hoc" /
   "team" / "chưa rõ" tương ứng `extension.detail.value.adhoc` / `value.team` /
   `value.unknown`), ngày hết hạn chứng chỉ (`label.expiry`, `value.valid_until`, hoặc
   "đã hết hạn" `settings.extensions.status.expired`), sandbox (`label.sandbox`,
   `value.present` / `value.missing`) và đăng ký PlugInKit (`label.pluginkit`,
   `value.registered` / `settings.extensions.status.unregistered`). Với extension
   gốc của Safari (pill `settings.extensions.status.native`), sandbox và PlugInKit
   hiện "—": đó là chữ ký của nhà phát triển khác, không phải số đo của app này.
   Khi app đã bị **gỡ ngoài app** (`record.installedPath != nil` mà file không còn),
   header hiện thêm pill trung tính `settings.extensions.status.removed`, dòng
   "Đường dẫn gói ứng dụng" giữ **đường dẫn cũ** (màu `mute`) thay vì "—", các dòng
   ký/hết hạn/sandbox/PlugInKit vẫn "—", và dưới card thông số có ghi chú
   `extension.detail.removed_note` nói rằng app không còn trên ổ đĩa và người dùng
   có thể chuyển đổi lại hoặc gỡ mục khỏi lịch sử. Record chưa từng cài
   (`installedPath == nil`) không có pill và không có ghi chú này.
2. **Ba nút hành động** (`actionButtons`, `ExtensionDetailSheet.swift:164`, dựng qua
   `actionSet(fullWidth:)` ở `:177`): "Hiện trong
   Finder" (`settings.extensions.row.reveal`, mở bằng `NSWorkspace` ở `:355`), "Ký lại
   extension" (`extension.detail.action.resign`, chạy luồng Resign — xem
   [resign.md](resign.md)), "Xong" (`extension.detail.action.done`, phím Esc). Nút "Ký lại extension" bị
   khoá khi app gốc không phải do app này ký (`isForeign` ở `:42`) và
   lý do hiện ngay cạnh nút (`ExtensionOrigin.resignRefusalKey`, biến thể
   `settings.extensions.row.resign_native`). Khi đang ký
   lại, sheet hiện thanh phần trăm của lần ký riêng mục này.
   Khi app đã bị gỡ ngoài app (`isRemovedExternally` ở `:50`), cặp nút đó đổi thành
   "Chuyển đổi lại" (`extension.detail.action.reconvert`, kiểu `.raycastPrimary`,
   `convertAgain()` ở `:240`: đóng sheet, mở cửa sổ chính rồi
   `ConverterViewModel.shared.reconvert(rec)`) và "Gỡ khỏi lịch sử"
   (`extension.detail.action.remove`, `Button(role: .destructive)` kiểu `.raycastTertiary`
   với chữ `accentRedText`, `removeEntry()` ở `:231`: đóng sheet rồi mở
   `UninstallConfirmSheet` ở lượt run-loop sau, nên bước xác nhận và 15 giây hoàn tác vẫn
   giữ nguyên). Nút chuyển đổi lại bị khoá khi bận hoặc bản lưu nguồn không còn
   (`RemovedExtensionActions.canReconvert`,
   `Sources/Features/ExtensionDetail/RemovedExtensionActions.swift:19`); nút gỡ bị khoá
   khi bận. Dữ liệu kỹ thuật được đọc từ
   bundle thật bằng `ExtensionResigner.health(appPath:)` và
   `SigningAccount.installedSignature(appPath:)` trong `inspect()` (`:360`), chạy off main
   thread qua `ProcessSupervisor.offPool`.
3. **Xác nhận gỡ.** Nhấn gỡ ở hàng extension mở `UninstallConfirmSheet`
   (`Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:6`; mở từ
   `SettingsView.swift:162` và `UserModeView.swift:1092`) với headline "Gỡ bỏ '%@'?"
   (`settings.uninstall.headline`), mô tả "Thao tác này xoá app, đăng ký Safari và bản lưu
   nguồn. Bạn có 15 giây để hoàn tác." (`uninstall.confirm.description_undoable"), nút
   "Hủy" (`uninstall.confirm.action.cancel`) và nút đỏ "Gỡ bỏ extension"
   (`uninstall.confirm.action.delete`).
4. **Hoàn tác trong 15 giây.** Xác nhận gỡ gọi `history.remove(rec)`
   (`SettingsView.swift:1187`, `UserModeView.swift:1096` → `Sources/ConversionHistory.swift:527`):
   record biến mất khỏi danh sách ngay, rồi `UndoRemovalWindow.show`
   (`Sources/Features/ExtensionDetail/UndoRemovalWindow.swift:25`) hiện một panel nổi giữa
   màn hình với "Đã gỡ %@" (`undo.removal.title`), "App và đăng ký Safari sẽ bị xoá sau 15
   giây." (`undo.removal.hint`), nút "Hoàn tác" (`undo.removal.action`), và nếu một lần gỡ
   trước đang chờ thì thêm dòng "Lần gỡ %@ trước đó đã hoàn tất, không hoàn tác được
   nữa." (`undo.removal.superseded`). Bấm "Hoàn tác" (`undo()`, `:107`) gọi
   `history.undoRemoval()` (`ConversionHistory.swift:549`) để trả record về đúng vị trí cũ.
5. **Hết 15 giây thì xoá thật.** Panel tự đóng theo đồng hồ
   `ConversionHistory.undoWindow = 15` (`ConversionHistory.swift:102`), và khi panel đóng
   (dù do hết giờ hay người dùng đóng) `commitPendingRemoval()` (`:509`) chạy
   `removeImmediately` (`:663`) đưa `.app` đã cài vào Thùng rác qua `ExtensionUpdater.trash`,
   đồng thời bỏ bản lưu nguồn và icon — **không gọi engine** (xem Trạng thái hiện tại).
6. **Khi `.app` không vào được Thùng rác.** Nếu `ExtensionUpdater.trash` lỗi mà file vẫn
   còn trên đĩa (file bị khoá, thiếu quyền, volume không có Thùng rác), lần gỡ vẫn hoàn tất
   nhưng app còn nguyên và Safari vẫn tải được. Đường dẫn đó được ghi vào
   `ConversionHistory.untrashedApps` (`UntrashedApp`, `Sources/ConversionHistory.swift:80`),
   vẫn chặn `ExtensionRecovery` adopt lại (`isUntrashedApp` `:585`, kể cả sau khi bỏ qua),
   và `TrashFailureBanner` (`Sources/Features/Health/TrashFailureBanner.swift:12`) hiện ở
   Settings → Extensions lẫn cửa sổ chính với ba hành động: "Thử xoá lại"
   (`retryTrash()` `:694`), "Hiện trong Finder", và "Bỏ qua"
   (`dismissUntrashedAlerts()` `:715` — ẩn banner, giữ chặn adopt). Lúc cửa sổ hoàn tác
   đóng, một thông báo `trash-failed` cũng được đăng. Banner tự biến mất khi file rời đĩa:
   mỗi lần quét sức khoẻ gọi `pruneUntrashedApps()` (`:683`), và watcher theo dõi cả thư
   mục của những app này dù danh sách record đã rỗng.

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift` | Sheet chi tiết một extension đã convert | struct `:7`, `isRemovedExternally` `:50`, `actionButtons` `:164`, `actionSet` `:177`, `removeEntry` `:231`, `convertAgain` `:240`, `header` `:246`, `signingText` `:298`, `expiryText` `:306`, `sandboxText` `:318`, `pluginKitText` `:329`, `reveal` `:357`, `inspect` `:364` |
| `Sources/Features/ExtensionDetail/RemovedExtensionActions.swift` | Luật Convert Again / gỡ cho record đã bị gỡ ngoài app, pure để test không cần render sheet | enum `:7`, `isRemoved` `:11`, `canReconvert` `:19` |
| `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift` | Sheet xác nhận gỡ (IA 7.5) | struct `:6` |
| `Sources/Features/ExtensionDetail/UndoRemovalWindow.swift` | Panel nổi hoàn tác gỡ, tự đóng và commit khi đóng | class `:9`, `show` `:25`, `present` `:76`, `undo` `:107`, `close` `:117` |
| `Sources/ConversionHistory.swift` | Sở hữu record, cửa sổ hoàn tác 15s, đưa app vào Thùng rác | `undoWindow` `:102`, `remove` `:471`, `undoRemoval` `:493`, `commitPendingRemoval` `:509`, `scheduleCommit` `:520`, `removeImmediately` `:663` |
| `Sources/SettingsView.swift`, `Sources/UserModeView.swift` | Hai chỗ mở sheet chi tiết và sheet gỡ | SettingsView `:152`, `:162`, `:1131`, `:1182`; UserModeView `:1081`, `:1092`, `:1113`, `:1118` |

## Trạng thái hiện tại

- **Xong.** Sheet chi tiết, xác nhận gỡ và hoàn tác 15 giây đều chạy thật trong bundle đã
  build; `UndoRemovalWindow` là `NSPanel` nổi không chiếm key window, và bỏ qua khi chạy
  test (`TestHost.isRunning`, `:28`).
- **Đường gỡ không còn đi qua engine:** `removeImmediately` đưa `.app` vào Thùng rác như
  bản lưu nguồn (`ExtensionUpdater.trash`, `Sources/ExtensionUpdater.swift:212`) vì engine
  native không nhận cờ `--uninstall` (ghi chú trong comment tại
  `ConversionHistory.swift:743-752`; xem thêm `docs/architecture/migration.md` §8 mục
  uninstall). Đây là trạng thái đã chốt, không phải thiếu sót. App rời thư mục cài ngay,
  người dùng vẫn lấy lại được từ Thùng rác, và một lần chuyển thất bại được ghi log thay
  vì bỏ qua.
- Removal đang chờ được lưu xuống disk (`persistPendingRemoval`), nên tắt app giữa 15
  giây vẫn hoàn tất gỡ ở lần mở sau.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Các điểm vào trong ExtensionDetail đúng chỗ đã trích dẫn.
grep -n "struct ExtensionDetailSheet\|private var actionButtons\|private func reveal\|private func inspect" Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift
# phải ra lần lượt: :7, :164, :357, :364
grep -n "private var isRemovedExternally\|private func removeEntry\|private func convertAgain" Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift
# phải ra lần lượt: :50, :231, :240
grep -n "enum RemovedExtensionActions\|static func isRemoved\|static func canReconvert" Sources/Features/ExtensionDetail/RemovedExtensionActions.swift
# phải ra lần lượt: :7, :11, :19
grep -n "struct UninstallConfirmSheet" Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift   # :6
grep -n "final class UndoRemovalWindow\|static func show\|private func undo\|override func close" Sources/Features/ExtensionDetail/UndoRemovalWindow.swift
# phải ra lần lượt: :9, :25, :107, :117

# 2. Cửa sổ hoàn tác đúng 15 giây, và các hàm history đúng chỗ.
grep -n "static let undoWindow" Sources/ConversionHistory.swift        # :102, giá trị 15
grep -n "func remove(_ record\|func undoRemoval\|func commitPendingRemoval\|private func removeImmediately" Sources/ConversionHistory.swift
# phải ra lần lượt: :471, :493, :509, :663

# 3. Hai chỗ mở sheet ở Settings và cửa sổ chính.
grep -n "ExtensionDetailSheet(record\|UninstallConfirmSheet(name\|history.remove(rec)" Sources/SettingsView.swift Sources/UserModeView.swift
# SettingsView: :152, :162, :1182; UserModeView: :1078, :1086, :1090

# 4. removeImmediately đưa .app vào Thùng rác, không gọi engine (đã chốt).
sed -n '653,688p' Sources/ConversionHistory.swift   # comment + do/catch gọi ExtensionUpdater.trash

# 5. Các chuỗi giao diện trích dẫn tồn tại đúng một lần trong bảng copy.
for k in extension.detail.window_title extension.detail.section.tech extension.detail.label.app_path \
         extension.detail.action.resign extension.detail.action.reconvert extension.detail.action.remove \
         extension.detail.action.done settings.extensions.row.reveal settings.extensions.row.reconvert \
         settings.uninstall.headline uninstall.confirm.description_undoable \
         uninstall.confirm.action.cancel uninstall.confirm.action.delete \
         undo.removal.title undo.removal.hint undo.removal.superseded undo.removal.action \
         settings.extensions.status.removed extension.detail.removed_note; do
  echo -n "$k: "; grep -h "\"$k\"" Resources/Localization/copy/*.json | wc -l
done                                            # mỗi dòng phải là 1
```
