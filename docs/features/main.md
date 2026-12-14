# Màn hình chính (Main)

Cửa sổ chính của app, nơi người dùng thả file, dán link Chrome Web Store và xem một lần
convert đi qua các trạng thái. Toàn bộ view ở đây: `Sources/Features/Main/`, còn khung
cửa sổ và bộ điều khiển thả/dán nằm ở `Sources/UserModeView.swift`.

Đường chạy thật của một lần convert là engine native nói JSONL contract v1: app decode
dòng stdout qua `ConversionPipeline.receiveContractLine`
(`Sources/Conversion/ConversionPipeline.swift:208`) và `EngineEvent`
(`Sources/Conversion/EngineEvent.swift:8-18`), không còn parse text của engine cũ ở
luồng chính (xem [compatibility-check.md](compatibility-check.md) về phần code cũ còn sót).

## Người dùng thấy gì

1. **Cửa sổ rỗng.** Thẻ drop ở giữa cửa sổ hiện glyph trong một ô kính: `puzzlepiece.extension`
   ở chế độ standard, `shippingbox.fill` ở agent mode (`DropGlyph.symbolName`,
   `Sources/Features/Main/DropGlyph.swift:22`), tiêu đề "Chọn hoặc kéo thả extension"
   (key `main.drop.idle.title`) và dòng phụ "Hỗ trợ tệp .crx, .zip, .xpi hoặc thư mục đã
   giải nén" (`main.drop.idle.subtitle`). Khi đang kéo file qua thẻ, tiêu đề đổi thành
   "Thả ra để chuyển đổi" (`main.drop.hover.title`) và glyph nhấc lên, nghiêng sang.
2. **Thả một file.** `DropRejection.check` kiểm off main thread
   (`Sources/Features/Main/DropRejection.swift:28`): URL không phải file → từ chối
   `webAddress`; file không đọc được manifest có version → `notExtension`; đọc lỗi →
   `unreadable`. Từ chối thì thẻ đổi sang `RejectedDropCard` với tiêu đề "Không thể
   chuyển đổi mục này" (`drop.rejected.title`) và lý do tương ứng
   (`drop.rejected.not_extension`, `drop.rejected.web_url`, `drop.rejected.unreadable`),
   card rung, phát âm báo lỗi và đọc bằng VoiceOver (`refuseDrop`,
   `Sources/UserModeView.swift:954`).
3. **Thả một link web.** Chỉ link Chrome Web Store hợp lệ mới được nhận và bắt đầu cài
   (`handleDroppedWebURL`, `Sources/UserModeView.swift:897`); link store sai id bị từ chối
   với `webstore.error.invalid` ("Đây không phải liên kết Chrome Web Store hoặc mã ID
   extension."), link trang khác bị từ chối với `drop.rejected.web_url`.
4. **Đã chọn một extension.** `ReadyCard` (`Sources/Features/Main/MainCards.swift:121`) hiện
   "Đang đọc extension…" (`main.inspecting.title`) lúc inspect, rồi icon + tên extension
   (tên file nếu manifest dùng placeholder `__MSG_…`, xem `extensionDisplayName`,
   `MainCards.swift:9`), dòng "Phiên bản %@" (`main.version.caption`), và có thể kèm
   `CompatibilityNotice` (nếu có verdict) hoặc `OfficialVersionBanner` "%@ có bản Safari
   chính thức" (`official.banner.title`, `MainCards.swift:156`, xem
   [safari-alternatives.md](safari-alternatives.md)).
5. **Đang convert.** `ConvertingCard` (`Sources/Features/Main/PhaseStepper.swift:5`) hiện
   nhãn "Đang chuyển đổi extension…" (`main.converting.title`), tên extension và sáu bước
   theo đúng thứ tự của `ConvertPhase.track` (`Sources/ConvertPhase.swift:10`): "Đang giải
   nén tập tin extension…", "Đang kiểm tra manifest và tài nguyên…", "Đang điều chỉnh API
   cho Safari…", "Đang tạo dự án Safari…", bước ký ("Đang build và ký bằng team Apple của
   bạn…" hoặc "Đang build ad-hoc (không có team Apple)…", chọn qua `signingStepKey`,
   `PhaseStepper.swift:32`), "Đang cài đặt extension vào Safari…" (các key
   `main.phases.*`). Dưới danh sách là thanh phần trăm và dòng "Đã chạy %@"
   (`main.converting.elapsed`); sau 20 giây ở bước build hiện thêm "Đây là bước chậm
   nhất. Mất một hai phút là bình thường." (`progress.phase.building.subtitle`,
   `ElapsedLine` ở `PhaseStepper.swift:141`).
6. **Xong.** `DeliveredCard` (`MainCards.swift:171`): "Chuyển đổi hoàn tất"
   (`main.delivered.title`), "Mở Cài đặt Safari để kích hoạt extension này."
   (`main.delivered.subtitle`), pill "Đã ký bằng team Apple của bạn" /
   "Đã ký ad-hoc" (`main.delivered.pill.team` / `main.delivered.pill.adhoc`), và nếu build
   ad-hoc thì thêm cảnh báo Safari chỉ tải khi bật "Cho phép phần mở rộng chưa xác thực"
   (`main.delivered.adhoc`) cùng nút "Cách bật trong Safari" (`main.delivered.guide`) mở
   `AdHocGuideSheet` ba bước: bật tính năng nhà phát triển, bật cho phép extension chưa
   xác thực, bật extension trong Cài đặt Safari (`adhoc.guide.step1..3`,
   `Sources/Features/Main/AdHocGuideSheet.swift:12`).
7. **Lỗi.** `FailedCard` (`MainCards.swift:491`): "Chuyển đổi thất bại"
   (`main.failed.title`), headline theo lý do thất bại — thẻ chứng chỉ ký
   (`main.xcode.not_selected.title`, `main.xcode.setup_incomplete.title`,
   `main.xcode.install_incomplete.title`, `main.xcode.required.title`) hoặc title
   của verdict compatibility, cùng tóm tắt. Một lỗi convert thật (không phải thẻ
   chứng chỉ, không phải verdict) còn có hai tầng nữa, đóng mặc định: dòng ngữ
   cảnh `Dừng ở bước %@ · Mã thoát %d` (`main.failed.meta.phase_exit`, hai biến
   thể còn lại là `main.failed.meta.exit_only` / `main.failed.meta.phase_only`)
   ngay dưới headline, và fold `main.failed.technical_details` chứa lý do gốc của
   engine, `detail` của nó và đuôi stderr (mono, chọn được, nút
   `main.failed.copy_error` đổi thành `main.failed.copied_error` trong 2 giây).
   Nút "Xem chi tiết" mở `LogExcerpt` với dải header đỏ ở trên cùng (cùng dòng
   ngữ cảnh) và nút Copy Error riêng. Khi một trong hai fold đang mở, nền thẻ
   thôi làm nút chọn file, nên bôi đen chữ không mở hộp thoại. Nhánh
   `main.xcode.*` không phải điều kiện convert: nó chỉ hiện khi người dùng đi tạo
   chứng chỉ ký mà Xcode chưa dùng được.
8. **Dán link (⌘V).** `WebStorePasteCatcher` (`Sources/Features/Main/WebStoreLinkPaste.swift:10`)
   bắt ⌘V trong cửa sổ chính khi không có ô nhập nào focus. `WebStorePaste.decide`
   (`:83`): link store hợp lệ → cài ngay; một bare id → sheet xác nhận "Cài đặt extension
   %@ từ Chrome Web Store?" (`webstore.confirm.title`) với nút "Cài đặt"; link store sai id
   → từ chối; text khác → để nguyên cho paste thường. Sheet "Chuyển đổi từ liên kết Web
   Store" (`webstore.sheet.title`, `WebStoreLinkSheet` ở
   `Sources/Features/Main/WebStoreLinkSheet.swift:39`) mở từ menu File hoặc nút trên thẻ,
   tự điền sẵn clipboard nếu clipboard đang giữ link store (`prefillFromClipboard`,
   `WebStoreLinkSheet.swift:122`).
9. **Thanh dưới cửa sổ.** `MainStatusBar` (`Sources/Features/Main/MainDashboard.swift:6`):
   "Engine %@" (đọc `NativeEngine.version`, hoặc "Chưa cài engine" nếu thiếu), "Xcode sẵn
   sàng" / "Xcode cần chú ý", "Đã có team Apple" / "Chưa có tài khoản Apple" (các key
   `main.status.*`); bấm cả thanh mở Settings → General.
10. **Agent mode.** `RouteRow` dưới header (`Sources/Features/Main/AgentChrome.swift:33`)
    hiện chip "Thành phố Chromium" → "Căn cứ Tác chiến Safari" (`main.route.from` /
    `main.route.to`) với crate chạy theo tiến trình, lưới `AgentGridTexture` (`:8`) và tem
    "ĐÃ KÍCH HOẠT CHẾ ĐỘ ĐẶC VỤ" (`reveal.stamp.text`, `AgentStamp` ở `Sources/Design/Components.swift:173`)
    đóng lên `DeliveredCard`. Logo vịt ở header là `BrandMark`
    (`Sources/Features/Main/BrandMark.swift:5`).
11. **Panel phải khi chưa có gì.** Khi cả lịch sử lẫn extension nhân Safari đều rỗng,
    `RecentConversions` (`Sources/UserModeView.swift:981`) thay vùng trống bằng checklist
    ba bước "Lần đầu với Agent Duck" (`main.onboard.title`, `main.onboard.subtitle`):
    bước 1 "Thiết lập công cụ" đọc `SetupFlow.shared.isComplete`, chưa xong thì hiện nút
    "Hoàn tất thiết lập…" (`main.onboard.step1.action`) gọi `SetupFlow.shared.start()`;
    bước 2 "Thêm extension đầu tiên" trích đúng tên thẻ thả ở cột trái
    (`main.onboard.step2.desc`); bước 3 "Bật trong Safari" luôn ở trạng thái chờ trong
    vùng trống. Dưới card là link "Mở hướng dẫn sử dụng…" (`main.onboard.tour_link`) mở
    `IntroWindow.show()`. Trạng thái từng bước đọc được bằng VoiceOver bằng
    `main.onboard.status.done` / `main.onboard.status.todo`, không chỉ dựa vào màu badge
    (`StepBadge` ở `Sources/Design/Components.swift:347`). Có record hoặc extension nhân
    là panel trở lại danh sách như cũ — điều kiện nhánh không đổi.
12. **Hai chip đếm của danh sách gần đây.** `summaryChips` (`Sources/UserModeView.swift:1402`)
    đếm trên các record **còn app trên đĩa**: chip xanh "%@ ổn định" chỉ đếm record có
    `health == .ok`, chip vàng "Cần chú ý" chỉ đếm record lỗi. Extension đã bị gỡ ngoài
    app (`ExtensionHealthMonitor.removed`, xem [health.md](health.md)) không vào chip nào —
    nếu không, nó sẽ bị cộng nhầm vào chip xanh dù chẳng còn gì trên máy. Row của nó
    hiện dấu trung tính `minus.circle` và dòng phụ "Đã gỡ ngoài app · <thời gian>"
    (`main.recent.removed_short`), pill tương ứng ở Settings là
    `settings.extensions.status.removed`; bấm vào vẫn mở dossier với đường dẫn cũ.

## Vịt trên bốn khoảnh khắc của thẻ

Cả bốn thẻ trạng thái đều vẽ con vịt trên `DuckStageView` — sân khấu dùng chung mô
tả ở [animation.md](animation.md#sân-khấu-vịt-dùng-chung-duckstageview). Kích thước,
pose và prop khác nhau theo khoảnh khắc, và mọi chuyển động đều tắt khi Reduce
Motion bật.

1. **Thẻ rỗng — chào, nghiêng người, vác kiện.** `EmptyDropCard`
   (`Sources/Features/Main/MainCards.swift:20`) đặt vịt 64 pt ngay cạnh `DropGlyph`
   trong một `HStack`, nên cặp này không làm thẻ cao hơn glyph đứng một mình. Khi
   thẻ hiện lần đầu, vịt nghiêng vào chào đúng một nhịp 0,4 giây rồi trở lại
   (`greet()`, `:101`; Reduce Motion bỏ hẳn nhịp chào). Khi người dùng kéo file qua
   thẻ, vịt đứng ở `.working` với prop của mode (thùng hàng ở agent mode, mảnh ghép
   ở standard mode) và có vầng teal sau lưng (`showGlow: isTargeted`); khi thả xuống,
   vịt chuyển `.sneaking` vác thùng trong 0,15 giây rồi nhường thẻ kế tiếp
   (`shoulderCargo()`, `:110`). Pose và prop do hai hàm thuần quyết định
   (`stageState` `:34`, `stageProp` `:42`).
2. **Đang convert — vịt chạy sáu chặng.** `DuckTrackStrip`
   (`Sources/Features/Main/PhaseStepper.swift:234`) là đường ray 24 pt nằm ngay trên
   thanh phần trăm: một đường mảnh `hairlineSoft`, phần đã đi tô nét đứt teal, và
   vịt 28 pt đứng trên ray. Mỗi chặng xong để lại một chấm xanh 6 pt trên ray
   (`checkSize`), nên tiến độ đọc được cả bằng vị trí vịt lẫn bằng số chấm. Vịt
   không chạy vòng lặp: nó nhảy sang mốc kế tiếp khi một chặng hoàn tất, trên
   spring `gentle`; Reduce Motion nhảy thẳng, không trượt. Route phía trên thẻ vẫn
   giữ `RouteRun` với thùng hàng, nên ray này là vịt vác việc chứ không phải thùng
   hàng thứ hai.
3. **Xong — cú giao hàng.** `DeliveredCard` (`MainCards.swift:171`) để sân khấu
   `.success` làm luôn phần entrance: một cú nhảy, một vòng lan và một lượt shine,
   chạy đúng một lần (0,65 giây). Dấu check xanh 20×20 nằm trên vai vịt, có đĩa
   `surface` đặc phía sau nên giữ tương phản trên thẻ kính (`checkBadge`, `:291`),
   và confetti bung phía trên thẻ (bắt đầu sau 0,1 giây, chạy 1,1 giây; Reduce
   Motion bỏ confetti). Tem phiên bản đóng xuống sau cú nhảy bằng `StampIn`
   (`versionStamp` `:382`, `:391`); pill ký và tem xếp ngang khi đủ chỗ, tự xuống
   dòng khi hẹp (`ViewThatFits`, `signingRow` `:357`).
4. **Lỗi — vịt gục, hoặc đứng cạnh gear.** `FailedCard` (`MainCards.swift:491`) dùng
   `.fail` ở 56 pt khi lần convert thất bại: thân gục, vành mũ sụp qua mắt, badge
   đỏ 18 pt trên vai (`statusBadge`, `:592`). Nhánh `main.xcode.*` không phải điều
   kiện convert mà là hướng dẫn setup, nên vịt đứng `.idle` cạnh bánh răng và nhỏ
   hơn một bậc, 52 pt, badge là cờ lê vàng (`stageState` `:573`, `stageProp` `:579`,
   `stageSize` `:585`). Pose do hàm thuần chọn, nên hai nhánh không lẫn nhau.

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/UserModeView.swift` | Khung cửa sổ chính: thả (`onDrop` `:90`), thẻ theo trạng thái (`cardContent` `:426`), các sheet (`:141`, `:149`, `:157`, `:162`) | `handleDrop` `:839`, `acceptSingleDrop` `:858`, `startBatch` `:893`, `handleDroppedWebURL` `:905`, `handlePaste` `:919`, `refuseDrop` `:962`; panel phải `RecentConversions` `:981` với checklist lần đầu `firstRunChecklist` `:1439` |
| `Sources/Features/Main/MainCards.swift` | Nội dung thẻ của mọi trạng thái: `EmptyDropCard` `:20`, `ReadyCard` `:121`, `ConvertingCard` (ở PhaseStepper), `DeliveredCard` `:171`, `RejectedDropCard` `:460`, `FailedCard` `:491` (dòng ngữ cảnh `:626`, fold kỹ thuật `:653`) | `extensionDisplayName` `:9` |
| `Sources/Features/Main/DropGlyph.swift` | Glyph của thẻ rỗng, đổi symbol theo mode | `symbolName(for:)` `:22` |
| `Sources/Features/Main/DropRejection.swift` | Phán quyết từ chối một lần thả + hàng queue cho thả nhiều | enum `:5`, `check` `:28`, `queueItems` `:42` |
| `Sources/Features/Main/PhaseStepper.swift` | Thẻ đang convert: sáu bước, thanh phần trăm, đồng hồ | `ConvertingCard` `:5`, `steps` `:19`, `signingStepKey` `:32`, `DuckTrackStrip` `:234`, `PhaseRow` `:174` |
| `Sources/Features/Main/MainDashboard.swift` | Thanh trạng thái dưới cửa sổ (engine, Xcode, team) | `MainStatusBar` `:6` |
| `Sources/Features/Main/WebStoreLink.swift` | Parse link/id Chrome Web Store (`chromewebstore.google.com` `:52`, `chrome.google.com` `:56`) | `parse` `:33`, `looksLikeAddress` `:84` |
| `Sources/Features/Main/WebStoreLinkPaste.swift` | Bắt ⌘V trong cửa sổ chính và quyết định xử lý | `WebStorePasteCatcher` `:10`, `WebStorePaste.decide` `:83` |
| `Sources/Features/Main/WebStoreLinkSheet.swift` | Sheet nhập link + sheet xác nhận bare id + state chia sẻ | `WebStoreLinkSheetState` `:12`, `WebStoreLinkSheet` `:39`, `WebStoreInstallConfirmSheet` `:134` |
| `Sources/Features/Main/WebStoreLinkInstall.swift` | Điều kiện bắt đầu cài từ store và thẻ đang tải | `canStart` `:61`, `start` `:72`, `WebStoreDownloadCard` `:89`; tải thật: `VibeduckApp.downloadAndConvert` (`Sources/App.swift:398`) |
| `Sources/Features/Main/AdHocGuideSheet.swift` | Sheet ba bước để Safari nhận bản ad-hoc | struct `:6`, `steps` `:12` |
| `Sources/Features/Main/AgentChrome.swift` | Trang trí agent mode: lưới, route | `AgentGridTexture` `:8`, `RouteRow` `:33`; tem CLASSIFIED `AgentStamp` ở `Sources/Design/Components.swift:173` |
| `Sources/Features/Main/BrandMark.swift` | Logo vịt ở header | struct `:5` |
| `Sources/Features/Main/WorkspaceGrid.swift` | Lưới thẻ của một batch đang chạy: mỗi extension một thẻ, bỏ cột thay vì đọc xấu ở chiều rộng tối thiểu | `WorkspaceGrid` `:11` |
| `Sources/Features/Main/MainMotion.swift`, `SheetEscape.swift` | Hiệu ứng symbol một lần; phím Esc đóng sheet | `closesOnEscape` (`SheetEscape.swift:6`) |

## Trạng thái hiện tại

- **Xong.** Toàn bộ luồng trên là đường chính của app bản đã build: chọn/thả → kiểm tra →
  convert qua engine native JSONL v1 → thẻ kết quả. `WebStoreLinkInstall.start` (`WebStoreLinkInstall.swift:72`)
  chặn khi đang bận (`canStart` `:61`: phase phải idle/done/failed, không có batch, không
  có download, không có câu hỏi official version đang chờ).
- **Code chết còn sót:** `ConvertPhase.detect(from:)` (`Sources/ConvertPhase.swift:65-73`)
  vẫn parse chuỗi tiếng Anh của engine cũ nhưng không còn engine nào phát các chuỗi đó;
  là việc còn lại của Giai đoạn F theo `docs/architecture/migration.md` §8. Không ảnh hưởng
  luồng chính — xem [compatibility-check.md](compatibility-check.md).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 16 file của feature Main.
ls Sources/Features/Main | wc -l                  # phải là 16

# 2. Các điểm vào đã trích dẫn đúng chỗ.
grep -n "static func check" Sources/Features/Main/DropRejection.swift        # :28
grep -n "static func parse" Sources/Features/Main/WebStoreLink.swift          # :33
grep -n "case \"chromewebstore.google.com\"" Sources/Features/Main/WebStoreLink.swift  # :52
grep -n "private func handleDrop\|private func handleDroppedWebURL\|private func refuseDrop" Sources/UserModeView.swift  # :839, :905 và :962
grep -n "private func isRemoved\|private var summaryChips" Sources/UserModeView.swift  # :1746 và :1402
grep -n "static func signingStepKey" Sources/Features/Main/PhaseStepper.swift # :32
grep -n "func downloadAndConvert" Sources/App.swift                           # :398

# 3. Các chuỗi giao diện trích dẫn tồn tại đúng một lần trong bảng copy.
for k in main.drop.idle.title main.drop.idle.subtitle main.drop.hover.title \
         drop.rejected.title drop.rejected.not_extension drop.rejected.web_url \
         webstore.error.invalid main.delivered.title main.delivered.guide \
         main.converting.title main.failed.title webstore.sheet.title \
         webstore.confirm.title main.status.engine adhoc.guide.step1 official.banner.title \
         main.recent.removed_short settings.extensions.status.removed; do
  echo -n "$k: "; grep -h "\"$k\"" Resources/Localization/copy/*.json | wc -l
done                                            # mỗi dòng phải là 1

# 4. Sáu bước của PhaseStepper khớp sáu phase trong track.
grep -n "static var track" Sources/ConvertPhase.swift     # :10, 6 phase: extracting…installing
grep -c "main.phases\." Sources/Features/Main/PhaseStepper.swift   # phải là 6 dòng (5 key literal + 1 dòng signingStepKey chứa 2 key)

# 5. Đường chạy thật là JSONL: app decode contract line, không còn parse prose ở luồng chính.
grep -n "func receiveContractLine" Sources/Conversion/ConversionPipeline.swift   # :208
grep -c "^    case " Sources/Conversion/EngineEvent.swift   # phải là 6 case event đúng contract §3

# 6. Checklist lần đầu dùng trong panel phải: đủ 12 key, mỗi key một dòng.
grep -c '"main\.onboard\.' Resources/Localization/copy/copy-main.json   # phải là 12
grep -n "private var firstRunChecklist" Sources/UserModeView.swift         # :1439
grep -n "struct StepBadge" Sources/Design/Components.swift                # :347
```

Nếu một số dòng hoặc một chuỗi key đổi, tài liệu này đã lệch — sửa trước khi dùng làm căn cứ.
