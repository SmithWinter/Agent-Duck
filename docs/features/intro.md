# Intro — màn hình giới thiệu lần đầu và What's New

Feature này quyết định cửa sổ nào hiện ở lần chạy đầu của một bản build:
cài mới (`fresh`) thấy màn **Welcome**, bản nâng cấp từ bản cũ (`upgraded`) thấy
**What's New**. Cả hai đều mở lại được từ menu: "Hướng dẫn sử dụng…" ở menu của
app (`menubar.menu.briefing`, `copy.json:882`, handler ở `Sources/App.swift:588`)
và "Có gì mới trong Agent Duck" ở menu Help (`help.menu.whats_new`,
`copy-whatsnew.json`, handler ở `Sources/App.swift:589`). Code ở
`Sources/Features/Intro/`.

## Người dùng thấy gì

1. Ở lần chạy đầu của một bản build, trước cả setup, app ghi "lineage" (fresh
   hay upgraded) một lần duy nhất vào UserDefaults key `intro.lineage`
   (`IntroWindow.recordLaunchLineage`, `IntroView.swift:650-653`, được gọi ở
   `Sources/App.swift:695`; logic ở `IntroRecords.recordLineage`,
   `IntroRecords.swift:8-17` — đã có giá trị rồi thì không ghi đè). Cài mới
   nếu chưa có setup done, chưa có lịch sử, và chưa từng xem Welcome
   (`IntroDecision.lineage`, `IntroDecision.swift:46-48`).
2. Sau khi setup xong (hoặc ngay ở lần chạy đầu với bản nâng cấp, vì đã được
   đánh dấu done), `IntroWindow.showIfDue()` (`IntroView.swift:658-671`, gọi ở
   `Sources/App.swift:699`) hỏi `IntroRecords.claimDuePresentation`
   (`IntroRecords.swift:20-45`) và mở đúng một cửa sổ, ghi lại ngay để mỗi cửa
   sổ chỉ hiện một lần:
   - **Welcome**: một tour bốn trang. Trang 1 là lý do (WHY): tiêu đề "Chào mừng
     đến với Agent Duck" cùng phụ đề giải thích vì sao nên dùng (đa số extension
     chỉ có cho Chrome, Safari không cài thẳng được; Agent Duck chuyển ngay trên
     máy, giữ nguyên cài đặt, không cần lập trình). Trang 2–4 là ba bước (HOW)
     theo đúng luồng dùng: "Chọn hoặc nhập extension" (thả `.crx`/`.zip`/`.xpi`/
     thư mục hoặc nhập từ Chrome, Brave, Arc, Edge, Vivaldi & Opera kèm cài đặt),
     "Chuyển đổi, ký và cài tự động" (engine chạy offline, ký bằng chứng chỉ
     Apple, cài luôn), "Bật trong Safari & theo dõi liên tục" (bật ở Safari →
     Settings → Extensions, theo dõi liên tục và báo trước 30 ngày khi chứng chỉ
     sắp hết hạn). Mỗi trang bước có pill "Bước n/3", badge số 1/2/3 trong quầng
     sáng, tiêu đề và mô tả trên một thẻ. Con vịt là một `DuckStageView` 88 pt
     đứng trên thẻ trong cùng một khối được căn giữa giữa hai nút Spacer, và nằm
     ngoài khung lật trang nên không trượt theo mỗi lần lật. Lần đầu cửa sổ mở ở
     trang 1, vịt **đi vào**: bốn bước nhún 0,175 giây từ 90 pt bên trái vào giữa
     trên một vệt nét đứt 200 pt vẽ dưới chân rồi mờ dần, tổng 0,95 giây, kết thúc
     ở `.idle` đúng 88×88 tại chỗ mark tĩnh cũ (`IntroWalkOn` các hằng số, `walkOn`
     `:119`). `hasWalkedOn` giữ entrance đó cho lần mở đầu tiên, nên bấm "Quay lại"
     về trang 1 thì vịt đã đứng sẵn và không đi lại. Các trang bước thu vịt còn 58%
     (`stepScale`) và đổi pose theo bước: bước 1 `.working` vác hàng của mode (thùng
     hàng ở agent mode, mảnh ghép ở standard mode), bước 2 `.working` quay bánh
     răng, bước 3 `.success` nhảy một lần rồi `.idle` (`IntroTourDuck.state` `:367`
     và `prop` `:378`). Reduce Motion bỏ cả walk-on lẫn cú nhảy, chỉ còn cross-fade.
     footer cũng cố định: nút "Quay lại" (ẩn ở trang 1),
     bốn chấm trang bấm được để nhảy thẳng tới trang bất kỳ, "Tiếp theo" ở trang
     1–3 và "Bắt đầu ngay" (đóng cửa sổ) ở trang 4. Bàn phím: Enter sang trang
     hoặc đóng ở trang 4, ←/→ lùi/tiến và bị kẹp trong 0…3 (→ ở trang 4 không
     đóng cửa sổ), Esc đóng ở mọi trang. Chuyển trang trượt ngang kèm mờ dần
     theo hướng đi, các khối trong trang hiện dần theo thứ tự, chấm trang đang
     chọn giãn ra, và Reduce Motion rút tất cả về cross-fade. Mã: `IntroView`
     (`IntroView.swift:12-348`: footer `:224`, chấm trang `:281`, `goTo` `:325`)
     và hai trang ở `IntroTourPages.swift` (`IntroHeroPage` `:12` với con dấu
     CLASSIFIED ở `:41`, `IntroStepPage` `:57` với pill `:101` và badge `:112`).
     Copy ở `copy.json:1002` cùng các key `briefing.itemN.*`, `briefing.action.cta`
     (`:1082`) và bốn key điều hướng `briefing.page.next/back/step/dot`
     (`:1092-1132`). Cửa sổ tiêu đề "Chào mừng đến với Agent Duck"
     (`briefing.window.title`), kích thước 560×620 (`IntroView.swift:640`), và được
     clamp vào `visibleFrame` của màn hình qua `IntroWindowChrome.host`
     (`:615-622`) + `clampedSize` (`:628-632`) nên nút không bao giờ bị đẩy ra
     khỏi vùng nhìn thấy. Cài mới thấy Welcome khi version đã lưu
     `intro.seenVersion` nhỏ hơn `1.6.0` (`IntroDecision.decide`,
     `IntroDecision.swift:56-65`, hằng `welcomeVersion` ở `:33`).
   - **What's New**: tiêu đề "Có gì mới trong 3.0", hai mục về 3.0 (thả nhiều
     extension cùng lúc thành lưới thẻ, hàng đợi chạy inline thay cho sheet),
     nút "Xem mọi thay đổi" (mở trang changelog trong Cài đặt,
     hoặc trang releases nếu bản build không kèm changelog) và nút "Đã hiểu"
     (`copy-whatsnew.json:12` và các key `whatsnew.*`; vẽ ở
     `WhatsNewView.swift:6-47`). Cửa sổ 560×680 (`WhatsNewView.swift:56`).
     What's New hiện một lần mỗi major version:
     bản từ 2.0 trở đi, key `whatsnew.seenMajor` lưu major đã xem
     (`IntroDecision.whatsNewIsDue`, `IntroDecision.swift:70-76`, hằng
     `whatsNewFirstMajor = 2` ở `:36`); cài mới vừa xem Welcome thì được đánh
     dấu đã xem major hiện tại luôn nên không bị cả hai cửa sổ
     (`IntroRecords.swift:35-38`).
3. Cả hai cửa sổ chia sẻ khung (`IntroWindowChrome`, `IntroView.swift:602-633`;
   `host` ở `:615` gắn nội dung và clamp kích thước qua `clampedSize` ở `:628-632`)
   và hiệu ứng hiện dần từng khối (`Staggered`, `IntroView.swift:581-596`, tôn
   trọng Reduce Motion). Welcome dùng thêm `Pulse`/`Drift` cho DuckMark và
   `StampIn` cho con dấu agent mode, cả hai đều tự tắt phần chuyển động khi
   Reduce Motion bật.

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Intro/IntroView.swift:12` | `IntroView` (Welcome, tour 4 trang) với `items` ở `:43-50` và `pageCount` ở `:53`; footer ở `:224`, chấm trang ở `:281`, `goTo` ở `:325`; `IntroTourDuck` ở `:355` (state `:367`, prop `:378`); `IntroWalkOn` ở `:394`; `IntroWindow` ở `:638` quản lý cửa sổ: `recordLaunchLineage` ở `:650`, `showIfDue` ở `:658`, `show()` ở `:673`; `IntroWindowChrome` ở `:602` (clamp ở `host` `:615`, `clampedSize` `:628-632`) |
| `Sources/Features/Intro/IntroTourPages.swift:5` | `PageDirection` ở `:5`; `IntroHeroPage` ở `:12` (trang WHY, con dấu agent mode ở `:41`); `IntroStepPage` ở `:57` (trang bước: pill `:101`, badge `:112`) |
| `Sources/Features/Intro/IntroDecision.swift:30` | Quyết định thuần tuý: `IntroKeys` ở `:19-26` (`intro.lineage`, `intro.seenVersion`, `whatsnew.seenMajor`); `welcomeVersion = "1.6.0"` ở `:33`; `whatsNewFirstMajor = 2` ở `:36`; `lineage(...)` ở `:46`; `decide(...)` ở `:56`; `whatsNewIsDue(...)` ở `:70` |
| `Sources/Features/Intro/IntroRecords.swift:5` | Đọc/ghi UserDefaults: `recordLineage` ở `:8` (chỉ ghi lần đầu), `claimDuePresentation` ở `:20` (quyết định + ghi trước khi mở cửa sổ) |
| `Sources/Features/Intro/WhatsNewView.swift:6` | `WhatsNewView` với 2 mục ở `:15-20`; `WhatsNewWindow` ở `:52`, `show()` ở `:58`, `openChangelog()` ở `:81` (mở Cài đặt → About nếu có changelog của mode hiện tại, ngược lại mở trang releases) |

## Trạng thái hiện tại

- Xong: cả hai cửa sổ và toàn bộ logic quyết định đều đang chạy, có test riêng
  (`Tests/IntroDecisionTests.swift` 22 test, `Tests/IntroRecordsTests.swift` 11
  test).
- `IntroWindow.showIfDue()` đợi setup xong và không còn trên màn hình nên không
  bao giờ đè lên setup (`IntroView.swift:655-657`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 5 file của feature.
ls Sources/Features/Intro    # IntroDecision.swift, IntroRecords.swift, IntroTourPages.swift, IntroView.swift, WhatsNewView.swift

# 2. Các mốc quyết định và cửa sổ.
grep -n "static let welcomeVersion\|static let whatsNewFirstMajor\|static func lineage\|static func decide\|static func whatsNewIsDue" Sources/Features/Intro/IntroDecision.swift
# kỳ vọng lần lượt: :33, :36, :46, :56, :70
grep -n "static func recordLaunchLineage\|static func showIfDue\|static func show()" Sources/Features/Intro/IntroView.swift   # :650, :658, :673
grep -n "enum IntroRecords\|static func recordLineage\|static func claimDuePresentation" Sources/Features/Intro/IntroRecords.swift   # :5, :8, :20

# 3. Tour bốn trang: hai loại trang, điều hướng và bốn key copy điều hướng.
grep -n "struct IntroHeroPage\|struct IntroStepPage" Sources/Features/Intro/IntroTourPages.swift   # :12, :57
grep -n "private var pageDots\|private func goTo\|private var footer" Sources/Features/Intro/IntroView.swift   # :224, :281, :325
grep -n '"briefing.page' Resources/Localization/copy/copy.json   # :1092, :1102, :1112, :1122

# 4. Caller ở App.swift: ghi lineage trước setup, hỏi cửa sổ sau setup.
grep -n "recordLaunchLineage\|startIfFreshInstall\|showIfDue" Sources/App.swift   # :695, :696, :699

# 5. Hai mục menu mở lại hai cửa sổ.
grep -n "IntroWindow.show()\|WhatsNewWindow.show()" Sources/App.swift   # :588, :589

# 6. Số test của hai đơn vị logic.
grep -c "func test" Tests/IntroDecisionTests.swift   # 22
grep -c "func test" Tests/IntroRecordsTests.swift    # 11

# 7. Chuỗi giao diện khớp với bảng copy.
grep -n '"menubar.menu.briefing"' Resources/Localization/copy/copy.json            # :882
grep -n '"briefing.header.title"' Resources/Localization/copy/copy.json           # :1002
grep -n '"briefing.action.cta"' Resources/Localization/copy/copy.json             # :1082
grep -n '"whatsnew.header.title"' Resources/Localization/copy/copy-whatsnew.json  # :12
grep -n '"whatsnew.action.cta"' Resources/Localization/copy/copy-whatsnew.json     # :82
grep -n 'circle.fill"' Sources/Features/Intro/IntroView.swift                    # :44, :46, :48
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (639 keys)"
```

Nếu bất kỳ lệnh nào ở mục 1–7 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
