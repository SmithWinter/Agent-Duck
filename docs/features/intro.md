# Intro — màn hình giới thiệu lần đầu và What's New

Feature này quyết định cửa sổ nào hiện ở lần chạy đầu của một bản build:
cài mới (`fresh`) thấy màn **Welcome**, bản nâng cấp từ bản cũ (`upgraded`) thấy
**What's New**. Cả hai đều mở lại được từ menu: "Hướng dẫn sử dụng…" ở menu của
app (`menubar.menu.briefing`, `copy.json:892`, handler ở `Sources/App.swift588`)
và "Có gì mới trong Agent Duck" ở menu Help (`help.menu.whats_new`,
`copy-whatsnew.json`, handler ở `Sources/App.swift589`). Code ở
`Sources/Features/Intro/`.

## Người dùng thấy gì

1. Ở lần chạy đầu của một bản build, trước cả setup, app ghi "lineage" (fresh
   hay upgraded) một lần duy nhất vào UserDefaults key `intro.lineage`
   (`IntroWindow.recordLaunchLineage`, `IntroView.swift243-246`, được gọi ở
   `Sources/App.swift695`; logic ở `IntroRecords.recordLineage`,
   `IntroRecords.swift:8-15` — đã có giá trị rồi thì không ghi đè). Cài mới
   nếu chưa có setup done, chưa có lịch sử, và chưa từng xem Welcome
   (`IntroDecision.lineage`, `IntroDecision.swift:46-48`).
2. Sau khi setup xong (hoặc ngay ở lần chạy đầu với bản nâng cấp, vì đã được
   đánh dấu done), `IntroWindow.showIfDue()` (`IntroView.swift251-264`, gọi ở
   `Sources/App.swift699`) hỏi `IntroRecords.claimDuePresentation`
   (`IntroRecords.swift:20-45`) và mở đúng một cửa sổ, ghi lại ngay để mỗi cửa
   sổ chỉ hiện một lần:
   - **Welcome**: tiêu đề "Chào mừng đến với Agent Duck", phụ đề trả lời vì sao
     nên dùng (đa số extension chỉ có cho Chrome, Safari không cài thẳng được;
     Agent Duck chuyển ngay trên máy, giữ nguyên cài đặt, không cần lập trình),
     rồi ba mục là ba bước theo đúng luồng dùng, mỗi mục gắn badge số 1/2/3:
     "Chọn hoặc nhập extension" (thả `.crx`/`.zip`/`.xpi`/thư mục hoặc nhập từ
     Chrome, Brave, Arc, Edge, Vivaldi & Opera kèm cài đặt), "Chuyển đổi, ký và
     cài tự động" (engine chạy offline, ký bằng chứng chỉ Apple, cài luôn), "Bật
     trong Safari & theo dõi liên tục" (bật ở Safari → Settings → Extensions,
     theo dõi liên tục và báo trước 30 ngày khi chứng chỉ sắp hết hạn), cùng nút
     "Bắt đầu ngay" (`copy.json:1012` và các key `briefing.*` lân cận; badge số ở
     `IntroView.swift19-24`, vẽ ở `IntroView.swift9-44`). Cửa sổ tiêu đề "Chào
     mừng đến với Agent Duck" (`briefing.window.title`), kích thước 560×620
     (`IntroView.swift233`), và được clamp vào `visibleFrame` của màn hình qua
     `IntroWindowChrome.host` (`:208-215`) + `clampedSize` (`:221-225`) nên nút
     không bao giờ bị đẩy ra khỏi vùng nhìn thấy; ở agent mode có thêm con dấu
     CLASSIFIED (`IntroView.swift90-93`). Cài mới thấy Welcome khi version đã lưu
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
3. Cả hai cửa sổ chia sẻ khung (`IntroWindowChrome`, `IntroView.swift195-226`;
   `host` ở `:208` gắn nội dung và clamp kích thước qua `clampedSize` ở `:221-225`)
   và hiệu ứng hiện dần từng khối (`Staggered`, `IntroView.swift174-189`, tôn
   trọng Reduce Motion).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Intro/IntroView.swift9` | `IntroView` (Welcome) với `items` ở `:18-25`; `IntroWindow` ở `:231` quản lý cửa sổ: `recordLaunchLineage` ở `:243`, `showIfDue` ở `:251`, `show()` ở `:266`; `IntroWindowChrome` ở `:195` (clamp ở `host` `:208`, `clampedSize` `:221-225`) |
| `Sources/Features/Intro/IntroDecision.swift:30` | Quyết định thuần tuý: `IntroKeys` ở `:19-26` (`intro.lineage`, `intro.seenVersion`, `whatsnew.seenMajor`); `welcomeVersion = "1.6.0"` ở `:33`; `whatsNewFirstMajor = 2` ở `:36`; `lineage(...)` ở `:46`; `decide(...)` ở `:56`; `whatsNewIsDue(...)` ở `:70` |
| `Sources/Features/Intro/IntroRecords.swift:5` | Đọc/ghi UserDefaults: `recordLineage` ở `:8` (chỉ ghi lần đầu), `claimDuePresentation` ở `:20` (quyết định + ghi trước khi mở cửa sổ) |
| `Sources/Features/Intro/WhatsNewView.swift:6` | `WhatsNewView` với 2 mục ở `:15-20`; `WhatsNewWindow` ở `:52`, `show()` ở `:58`, `openChangelog()` ở `:81` (mở Cài đặt → About nếu có changelog của mode hiện tại, ngược lại mở trang releases) |

## Trạng thái hiện tại

- Xong: cả hai cửa sổ và toàn bộ logic quyết định đều đang chạy, có test riêng
  (`Tests/IntroDecisionTests.swift` 22 test, `Tests/IntroRecordsTests.swift` 11
  test).
- `IntroWindow.showIfDue()` đợi setup xong và không còn trên màn hình nên không
  bao giờ đè lên setup (`IntroView.swift251-255`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 4 file của feature.
ls Sources/Features/Intro    # IntroDecision.swift, IntroRecords.swift, IntroView.swift, WhatsNewView.swift

# 2. Các mốc quyết định và cửa sổ.
grep -n "static let welcomeVersion\|static let whatsNewFirstMajor\|static func lineage\|static func decide\|static func whatsNewIsDue" Sources/Features/Intro/IntroDecision.swift
# kỳ vọng lần lượt: :33, :36, :46, :56, :70
grep -n "static func recordLaunchLineage\|static func showIfDue" Sources/Features/Intro/IntroView.swift   # :243, :251
grep -n "enum IntroRecords\|static func recordLineage\|static func claimDuePresentation" Sources/Features/Intro/IntroRecords.swift   # :5, :8, :20

# 3. Caller ở App.swift: ghi lineage trước setup, hỏi cửa sổ sau setup.
grep -n "recordLaunchLineage\|startIfFreshInstall\|showIfDue" Sources/App.swift   # :695, :696, :699

# 4. Hai mục menu mở lại hai cửa sổ.
grep -n "IntroWindow.show()\|WhatsNewWindow.show()" Sources/App.swift   # :588, :589

# 5. Số test của hai đơn vị logic.
grep -c "func test" Tests/IntroDecisionTests.swift   # 22
grep -c "func test" Tests/IntroRecordsTests.swift    # 11

# 6. Chuỗi giao diện khớp với bảng copy.
grep -n '"menubar.menu.briefing"' Resources/Localization/copy/copy.json            # :892
grep -n '"briefing.header.title"' Resources/Localization/copy/copy.json           # :1012
grep -n '"whatsnew.header.title"' Resources/Localization/copy/copy-whatsnew.json  # :12
grep -n '"whatsnew.action.cta"' Resources/Localization/copy/copy-whatsnew.json     # :82
grep -n 'circle.fill"' Sources/Features/Intro/IntroView.swift                    # :19, :21, :23
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (562 keys)"
```

Nếu bất kỳ lệnh nào ở mục 1–6 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
