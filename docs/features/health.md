# Sức khoẻ extension, chẩn đoán và báo lỗi (Features/Health)

Nhóm này theo dõi các extension đã cài xem Safari còn tải được không, nhắc khi
chứng chỉ Apple Development sắp hết hạn, và gom chẩn đoán để người dùng gửi báo
lỗi. Tất cả đều chạy nền trong app: hai monitor được khởi động từ
`VibeduckApp.bootstrap()` (`Sources/App.swift:264,268`), các mục menu Help gọi
thẳng vào export (`Sources/App.swift:593-603`).

## Người dùng thấy gì

1. **Quét sức khoẻ nền.** `ExtensionHealthMonitor.start(history:)` quét một lần
   sau 20 giây kể từ lúc mở app (để không đua với cửa sổ đang hiện), rồi lặp lại
   mỗi 6 giờ (`ExtensionHealthMonitor.swift:61-63`, `:137-176`). Mỗi extension đã cài được
   đọc chữ ký bằng Security API trong process và hỏi `pluginkit` xem còn đăng ký
   không (`ExtensionResigner.health`, xem thêm [resign.md](resign.md)). Một kết
   quả `notRegistered` từ lần quét đầu chỉ được áp dụng sau một lần quét xác nhận
   thứ hai cách 5 giây (`scan(confirming:)`, `ExtensionHealthMonitor.swift:255`) —
   DB của plugind có thể đang rescan nên một listing rỗng thoáng qua không được
   dán pill sai cho tới lần quét 6 giờ tiếp theo. Kết quả
   là một trong các trạng thái: `ok`, `adHoc`, `missingSandbox`,
   `invalidSignature`, `unsigned`, `notRegistered`, `native`. Trạng thái
   `native` là extension gốc của Safari (host app có bundle id **không** thuộc
   `com.agentduck.`/`com.vibeduck.`/`com.viaduct.`), được phân loại **trước** khi đọc chữ ký bằng
   `ExtensionOrigin.isNative(appAt:)` (`ExtensionResigner.swift:323`) — nó
   **không** vào `issues`, nên không có banner, không có chấm đỏ, không thông
   báo: app không ký lại được app của nhà phát triển khác.
   Một app bị **xoá tay ngoài app** (kéo vào Thùng rác trong Finder) là trạng
   thái riêng, không phải lỗi: `ExtensionHealthMonitor.removed` giữ id của record
   có `installedPath` mà file không còn, record **ở lại** lịch sử cùng bản lưu
   nguồn và icon (`recoverMoved` chỉ trỏ lại đường dẫn khi app được di chuyển,
   không xoá record), và trạng thái này **không** vào `issues` — không banner,
   không chấm đỏ menu bar, không vào "Cần chú ý" hay "Sửa tất cả". Ba đường phát
   hiện: watcher thư mục cha (`InstallFolderWatcher`, quét lại 1,5 giây sau khi
   thư mục đổi), quét khi app được kích hoạt lại (tối đa 10 giây một lần,
   `scanOnActivation`), và chu kỳ 6 giờ. Lần quét đầu **giữ lại chờ xác nhận**,
   lần quét xác nhận mới áp dụng — để một app vừa được kéo sang install folder
   khác không bị gọi là đã xoá trước khi `recoverMoved` kịp trỏ lại đường dẫn.
2. **Banner trong Cài đặt → Extensions.** Nếu có extension lỗi, đầu trang hiện
   banner với tiêu đề `Có extension cần chú ý (%d)` (key
   `settings.extensions.health.banner.count`), mỗi dòng là `Tên: lý do`, và nút
   `Sửa tất cả` (key `settings.extensions.health.fix_all`) — banner được vẽ ở
   `SettingsView.swift:512`. Mỗi dòng extension trên trang còn có pill trạng thái:
   `Đạt chuẩn`, `Chưa ký bằng tài khoản Apple`, `Cần ký lại`, `Chưa bật trong
   Safari`, `Bản gốc` và `Đã gỡ ngoài app` (các key `settings.extensions.status.*`,
   riêng pill native là `settings.extensions.status.native`) — pill `Bản gốc` chỉ để báo:
   extension gốc của Safari không ký lại được, dòng đó hiện lý do thay cho nút
   ký lại (bảng của pill ở `HealthBanner.swift:75-147`).
3. **Chấm đỏ trên icon thanh menu.** Khi có issue, icon thanh menu có chấm đỏ
   (`MenuBarMark.Badge.attention`, màu system red — `MenuBarMark.swift:10-20`),
   dòng đầu của menu thành `Có extension cần chú ý` (key
   `menubar.status.needs_attention`), và menu có một mục `1 extension cần chú ý…`
   mở thẳng tab Extensions của Cài đặt. Logic look nằm ở
   `MenuBarIconState.swift:87-105` (chi tiết ở [shared.md](shared.md)).
4. **Thông báo (notification).** Khi phát hiện vấn đề MỚI (so với danh sách đã
   báo lưu trong UserDefaults), app đăng thông báo với tiêu đề
   `1 extension cần chú ý` / `%d extension cần chú ý` (key `health.notify.headline_one` /
   `health.notify.headline_many`), thân là tối đa 3 dòng `Tên: lý do` rồi
   `…và %d nữa` (key `menubar.deliveries.more`). Bấm vào thông báo mở Cài đặt
   đúng tab (`HealthNotifications.page(for:)`, `ExtensionHealthMonitor.swift:561`).
   App bị gỡ ngoài app có thông báo riêng, không thay banner lỗi đang hiện:
   identifier `HealthNotifications.extensionsRemovedID = "extension-removed"`
   (`ExtensionHealthMonitor.swift:518`), tiêu đề `1 extension đã bị gỡ` /
   `%d extension đã bị gỡ` (`health.notify.removed.headline_one` / `_many`), thân
   nêu tên extension rồi gợi ý mở Cài đặt (`health.notify.removed.body_one`, nhiều
   hơn 3 tên thì nối `menubar.deliveries.more` như thông báo lỗi). Cặp
   `id:removed` nằm chung `extensionHealth.announced` với các cặp lỗi và chỉ rời
   tập khi app xuất hiện lại — cài lại rồi gỡ tiếp thì báo lại đúng một lần.
   Một lần gỡ không đưa được app vào Thùng rác có thông báo riêng
   (`HealthNotifications.trashFailedID = "trash-failed"` `ExtensionHealthMonitor.swift:523`),
   bấm vào cũng mở tab Extensions.
5. **Sửa tất cả (Fix All).** Nút `Sửa tất cả` trên banner sửa lần lượt từng
   extension lỗi (`BulkActions.fixAll`, `BulkActions.swift:390`): lỗi `notRegistered` thì đăng ký
   lại bằng `pluginkit -a`, các lỗi chữ ký thì ký lại bằng `ExtensionResigner`
   (xem [resign.md](resign.md)). Trong lúc chạy, banner hiện `Đang sửa %d/%d…`
   (key `settings.extensions.health.progress`) kèm thanh tiến trình. Xong thì
   monitor quét lại; chỉ những cái còn lỗi mới được báo trong dialog kết quả.
6. **Nhắc chứng chỉ sắp hết hạn.** `CertificateExpiryMonitor` đọc chứng chỉ
   Apple Development từ keychain (mỗi 6 giờ, lần đầu sau 25 giây —
   `CertificateExpiryMonitor.swift:51-63`). Còn **30 ngày** (`warningWindow`,
   `CertificateExpiryMonitor.swift:25`) thì trang General hiện banner với tiêu
   đề `Chứng chỉ Apple Development của bạn hết hạn sau %d ngày` (key
   `cert.expiry.headline_days`, số 1 ngày là `cert.expiry.headline_one`), mô tả
   `cert.expiry.description`, và nút `Mở Xcode` (key `cert.expired.action.renew`).
   Nút đó mở Xcode đã cài; máy chỉ có Command Line Tools thì nó mở trang Xcode
   trên App Store, và cả sheet lẫn banner khi đó nói rõ lý do bằng dòng
   `cert.expiry.needs_xcode` (nằm dưới hộp đường dẫn trong sheet, dưới mô tả
   trong banner). Trạng thái Xcode được tra bất đồng bộ, không vẽ gì khi chưa có
   câu trả lời, và tra lại mỗi lần app active — cài Xcode xong quay lại là dòng
   đó biến mất.
   Khi mở Cài đặt, một sheet hiện lên với nút `Nhắc lại sau`
   (key `cert.expired.action.dismiss`, ẩn 1 ngày) và đường dẫn gia hạn trong
   Xcode (key `cert.expiry.path`) — sheet ở `SettingsView.swift:138`, logic
   snooze ở `CertificateExpiryDialog.swift:8`, `:24`. Đã hết hạn thì headline đổi
   thành `cert.expiry.headline_expired` và mô tả `cert.expiry.description_expired`.
   App còn đăng thông báo nhắc tối đa mỗi ngày một lần khi sắp hết hoặc đã hết
   hạn (key `cert.notify.expired.title`). Nếu keychain có chứng chỉ MỚI hơn chứng
   chỉ đã lưu lần trước, banner đổi thành `Đã tìm thấy chứng chỉ mới` (key
   `cert.renewed.headline`) với nút `Ký lại tất cả` (key
   `settings.extensions.list.resign_all`); chạy `Ký lại tất cả` sạch thì cờ
   `renewalPending` mới tắt (`CertificateExpiryMonitor.swift:93-97`).
7. **Báo lỗi (feedback).** Help → `Báo lỗi…` (key `help.menu.report_problem`) hoặc
   nút `Gửi báo lỗi` (key `report.send.button`) trên thẻ báo lỗi của một lần
   convert mở `FeedbackSheet`: tiêu đề sheet `Báo lỗi` (key
   `feedback.sheet.title`), ô tiêu đề placeholder `Tiêu đề`, ô nội dung
   `Đã xảy ra chuyện gì?`, khối thống kê kèm theo, phần `Xem toàn bộ báo cáo sẽ
   gửi kèm` (key `feedback.sheet.full_report_label`) để xem đúng chuỗi sẽ gửi, và
   nút `Gửi báo cáo` (key `feedback.sheet.submit`, đang gửi thì đổi thành
   `Đang gửi…`, key `report.send.sending`). Thẻ báo lỗi của một lần convert thất
   bại tự điền sẵn tiêu đề từ tóm tắt lỗi (`UserModeView.swift:609`, `:658`).
   Bấm gửi: một POST duy nhất tới form endpoint của nhà phát triển
   (`ReportUploader`, timeout 15 giây). Thành công (2xx) thì sheet đóng; thất bại
   thì toàn bộ báo cáo được ghi thành file
   `Agent Duck Report-<yyyy-MM-dd HH.mm.ss>.txt` trong
   `~/Library/Application Support/Vibeduck/Reports/` (giữ tối đa 5 file mới nhất)
   và sheet hiện `Không gửi được. Báo cáo đã lưu tại %@.` (key
   `report.send.failed_saved`). Không mở ứng dụng mail nào cả.
8. **Xuất chẩn đoán và thống kê bằng tay.** Help → `Xuất chẩn đoán…` (key
   `help.menu.export_diagnostics`) ghi file
   `Agent Duck-Diagnostics-<yyyy-MM-dd>.txt`; Help → `Xuất thống kê chuyển đổi…`
   (key `help.menu.export_stats`) ghi file `Agent Duck-Stats-<yyyy-MM-dd>.json`.
   Báo cáo chẩn đoán gồm các mục App / Engine / Xcode / Extensions / Menu bar /
   Log. Phần Log được **cắt trước** (giữ 5 dòng đầu, 40 dòng cuối, mọi dòng có
   từ tín hiệu lỗi, tối đa 300 dòng — `ReportExcerpt.swift:16-19-22`, hàm
   `keyLines` ở `:37-56`) rồi **mới che** bằng `LogRedactor`: mọi đường dẫn
   thành `<path>`, tên tài khoản thành `<user>`, tên trong signing identity
   thành `<name>` (giữ lại team id), tên máy thành `<host>`
   (`LogRedactor.swift:98-124`). Tiêu đề báo cáo cũng qua cùng bộ che trước khi
   gửi (`StatsReport.subject`, `StatsReport.swift:23-26`).

## File chính

| File | Vai trò | Neo đã kiểm tra |
|---|---|---|
| `Sources/Features/Health/ExtensionHealthMonitor.swift` | Monitor quét sức khoẻ các extension đã cài, giữ `issues` và `removed`, watcher thư mục + quét khi kích hoạt, đăng thông báo, định tuyến click notification | class ở `:34`, `start` ở `:136`, `scanOnActivation` ở `:163`, `clearRemoved` ở `:210`, `scan` ở `:233`, `reportsAsRemoved` ở `:312`, `apply` ở `:379`, `announce` ở `:441`, `headline` ở `:484`, `HealthNotifications` ở `:495` |
| `Sources/Features/Health/InstallFolderWatcher.swift` | `DispatchSource` trên thư mục cha của các `installedPath`, gọi lại khi thư mục đổi (xoá trong Finder là một lần rename) | class `:12`, `update` `:19`, `stop` `:34` |
| `Sources/Features/Health/HealthBanner.swift` | `NoticeBanner` khung chung, `ExtensionHealthCopy` (pill key/symbol/tint), `ExtensionHealthPill`, `HealthBanner` (banner + nút Sửa tất cả), `CertificateBanner` | `NoticeBanner` `:5`, `ExtensionHealthCopy` `:75`, `HealthBanner` `:180`, `CertificateBanner` `:253` |
| `Sources/Features/Health/CertificateExpiryMonitor.swift` | Theo dõi chứng chỉ Apple Development, trạng thái `ok`/`expiringSoon`/`expired`, cờ cert mới | class `:8`, `warningWindow` 30 ngày `:25`, `status(expires:now:)` `:83`, `renewalResigned` `:93`, `notifyExpiryIfDue` `:137` |
| `Sources/Features/Health/CertificateExpiryDialog.swift` | Sheet cảnh báo trong 30 ngày / đã hết hạn, nút Nhắc lại sau và Mở Xcode | struct `:6`, `snoozeKey` `:8`, `remindLater` `:24`, `showsInstallGuidance` `:55`, `openXcode` `:69` |
| `Sources/Features/Health/DiagnosticsExport.swift` | Gom trạng thái máy thành một file text để đính kèm báo lỗi; không tự gửi đi đâu | enum `:8`, `report(_:)` `:42`, `liveInput()` `:99`, `save()` `:118` |
| `Sources/Features/Health/StatsExport.swift` | Ghi thống kê thu thập được ra file JSON do người dùng chọn | `save()` `:11` |
| `Sources/Features/Health/StatsReport.swift` | Khối stats cho form gửi: giới hạn 10 mục, tiêu đề tối đa 200 ký tự và qua che | `entryLimit` `:14`, `subject` `:23`, `statsBlock` `:30` |
| `Sources/Features/Health/LogRedactor.swift` | Che dữ liệu nhạy cảm (path, tên người dùng, tên máy, tên trong identity) khỏi log trước khi ra file | enum `:12`, `accountNames` `:56`, `hostNames` `:71`, `redact` `:98` |
| `Sources/Features/Health/ReportExcerpt.swift` | Cắt log còn các dòng chính (head 5, tail 40, dòng có tín hiệu lỗi, tối đa 300) | `limit` `:16`, `keyLines` `:37` |
| `Sources/Features/Health/ReportEndpoint.swift` | Đích form endpoint nhận báo cáo (chỉ https); rỗng thì mọi báo cáo ở lại trên đĩa | `urlString` `:17`, `url(from:)` `:27`, `isConfigured` `:38` |
| `Sources/Features/Health/ReportUploader.swift` | Một POST duy nhất, không retry; chỉ 2xx mới tính là đã gửi | `timeout` 15s `:25`, `upload` `:35`, `payload` `:59`, `send` `:82` |
| `Sources/Features/Health/ReportStore.swift` | Lưu báo cáo ra đĩa khi gửi thất bại, giữ 5 file mới nhất | `write` `:43`, `fileURL` `:53`, `keptReports` `:60` |
| `Sources/Features/Health/FeedbackSheet.swift` | State và sheet của form báo lỗi | `FeedbackSheetState` `:7`, `FeedbackSheet` `:28`, `submit` `:164`, `saveInstead` `:185` |

Các thành phần sanitaires liên quan: `ExtensionResigner.Health` và câu mô tả lỗi
được định nghĩa trong [resign.md](resign.md) (`ExtensionResigner.swift:11-30` và
phần mở rộng `problem`/`isIssue` ở đầu `ExtensionHealthMonitor.swift:6-28`).

## Trạng thái hiện tại

- **Xong, chạy thật trong app đã build.** Cả hai monitor đều được start từ
  `VibeduckApp.bootstrap()` (`Sources/App.swift:264,268`) — `bootstrap` chỉ bị
  chặn bởi test host, không bị chặn trong bundle phát hành. Banner, dialog, các
  mục menu Help (`Sources/App.swift:593-603`) và nút trên thẻ lỗi
  (`UserModeView.swift:609`, `:658`) đều nối vào các thành phần trên. Không có
  phần nào của nhóm Health bị tắt trong bundle đã build; các đường không chạy
  được trong một bundle đã build được liệt kê ở `docs/architecture/migration.md`
  §8 (`CompatibilityCheck`, `--logs`, uninstall) đều nằm ngoài nhóm này. Chỗ duy
  nhất chạm vào type legacy là `DiagnosticsExport` đọc trạng thái Xcode qua
  `CLIRunner.XcodeStatus` (`DiagnosticsExport.swift:151`), và nửa Xcode của
  `CLIRunner` vẫn đang sống và dùng chung (xem `docs/architecture/overview.md` §1).
- **Đã có test:** monitor có seam inject (history, defaults, sweep, post), và
  `ExtensionHealthMonitorFlowTests` (`Tests/ExtensionHealthMonitorTests.swift`)
  ghim hợp đồng quét/áp dụng/thông báo: giữ lại rồi xác nhận `notRegistered`,
  announce một lần cho lỗi và cho trạng thái gỡ, cài lại thì cặp `id:removed` rời
  `extensionHealth.announced` và gỡ lần nữa báo lại, quét lỗi không xoá cặp
  `removed`, record `installedPath == nil` không bao giờ bị gỡ, `clearRemoved`
  xoá trạng thái gỡ ngay khi một lần chuyển đổi lại xong (không chờ lần quét
  trễ 10 giây), và watcher nhận thay đổi trong thư mục được theo dõi.
- **Đã có bản Việt cho mọi trạng thái.** Các câu mô tả trong
  `ExtensionHealthMonitor.swift:6-28` đều là `String(localized:)` và đều có key
  trong `Resources/Localization/vi.lproj/Localizable.strings`, kể cả
  `invalidSignature` (`:350`), nên app chạy tiếng Việt không còn hiện chuỗi Anh
  (kiểm bằng lệnh ở mục kiểm chứng).
- **Code chết:** không có file nào trong `Features/Health/` là code chết.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Đủ 16 file của nhóm Health.
ls Sources/Features/Health
# kỳ vọng: BulkActions.swift CertificateExpiryDialog.swift CertificateExpiryMonitor.swift
# DiagnosticsExport.swift ExtensionHealthMonitor.swift FeedbackSheet.swift
# HealthBanner.swift InstallFolderWatcher.swift LogRedactor.swift ReportEndpoint.swift
# ReportExcerpt.swift ReportStore.swift ReportUploader.swift StatsExport.swift StatsReport.swift
# TrashFailureBanner.swift

# 2. Các neo dòng chốt still đúng.
grep -n "final class ExtensionHealthMonitor\|func start(history\|func scan(confirming\|func apply(\|private func announce" Sources/Features/Health/ExtensionHealthMonitor.swift
# 34, 137, 255, 398, 460
grep -n "final class InstallFolderWatcher" Sources/Features/Health/InstallFolderWatcher.swift   # 12
grep -n "static let warningWindow" Sources/Features/Health/CertificateExpiryMonitor.swift           # 25: 30 * 86_400
grep -n "static let keptReports" Sources/Features/Health/ReportStore.swift                         # 60: 5
grep -n "static let limit\|static let headLines\|static let tailLines" Sources/Features/Health/ReportExcerpt.swift
# 16 (300), 19 (5), 22 (40)
grep -n "static let urlString" Sources/Features/Health/ReportEndpoint.swift    # 17: https://formspree.io/f/...

# 3. Monitor được start trong app thật (không phải chỉ ở test).
grep -n "ExtensionHealthMonitor.shared.start\|CertificateExpiryMonitor.shared.start" Sources/App.swift
# kỳ vọng: 264 và 268

# 4. Các copy key trích dẫn ở trên đều có trong bảng copy.
for k in settings.extensions.health.banner.count settings.extensions.health.fix_all \
         settings.extensions.status.healthy settings.extensions.status.adhoc \
         settings.extensions.status.needs_resign settings.extensions.status.unregistered \
         settings.extensions.status.native settings.extensions.row.resign_native \
         cert.expiry.headline_days cert.expiry.headline_expired cert.renewed.headline \
         cert.expired.action.renew cert.expired.action.dismiss \
         health.notify.headline_one health.notify.headline_many \
         settings.extensions.status.removed settings.extensions.row.removed \
         settings.extensions.row.reconvert extension.detail.action.reconvert \
         extension.detail.action.remove \
         extension.detail.removed_note main.recent.removed_short \
         health.notify.removed.headline_one health.notify.removed.headline_many \
         health.notify.removed.body_one \
         feedback.sheet.title feedback.sheet.submit report.send.sending report.send.failed_saved \
         diagnostics.saved.title stats.export.saved.title \
         help.menu.export_diagnostics help.menu.export_stats help.menu.report_problem \
         menubar.status.needs_attention menubar.deliveries.more; do
  grep -rq "\"$k\":" Resources/Localization/copy/ || echo "THIEU $k"
done
# kỳ vọng: không in gì

# 5. Số test hiện có của các thành phần Health.
grep -c "func test" Tests/ExtensionHealthMonitorTests.swift Tests/ExtensionResignerTests.swift \
  Tests/CertificateExpiryStatusTests.swift Tests/LogRedactorTests.swift \
  Tests/ReportUploaderTests.swift Tests/ReportExcerptTests.swift Tests/DiagnosticsExportTests.swift
# kỳ vọng: 18, 22, 7, 30, 9, 10, 11

# 6. Câu mô tả .invalidSignature đã có bản Việt.
grep -c "no longer matches the app" Resources/Localization/vi.lproj/Localizable.strings   # kỳ vọng: 1 (dòng :350)

# 7. Không có khẳng định sai về notarize trong tài liệu này (dấu [z] để lệnh
#    không tự khớp với chính nó).
grep -rn "đã được notari[z]e\|đã notari[z]e\|Apple xác nhậ[n]" docs/features/   # phải rỗng
```

Nếu lệnh nào ở mục 1-6 cho kết quả khác mô tả, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ.
