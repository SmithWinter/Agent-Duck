# Gợi ý bản Safari chính thức (SafariAlternatives)

Khi extension Chrome người dùng định convert đã có bản Safari chính thức do chính hãng
phát hành, app nói cho người dùng biết ở ba chỗ: một banner trên thẻ đã chọn, một câu
hỏi trước khi bấm convert, và một câu hỏi trước khi cài từ link store. Bảng tra
chromeId → bản Safari là dữ liệu tay trong `Sources/Features/SafariAlternatives/SafariAlternatives.swift`.

## Người dùng thấy gì

1. **Trên thẻ đã chọn (ReadyCard).** Nếu extension khớp một hàng trong bảng,
   `OfficialVersionBanner` (`Sources/Features/SafariAlternatives/OfficialVersionNotice.swift:6`,
   gắn ở `Sources/Features/Main/MainCards.swift:156`) hiện một nút "%@ có bản Safari chính
   thức" (`official.banner.title`) với icon Safari; bấm vào mở trang của bản chính thức
   (Mac App Store hoặc trang của hãng). Banner không chặn convert.
2. **Trước khi bấm "Chuyển đổi" ở cửa sổ chính.** Nút convert gọi
   `userConvertWithOfficialCheck` (`Sources/ConverterViewModel.swift:349`), đọc chromeId
   của input rồi hỏi qua `OfficialVersionPrompt.checkBeforeLocalConvert`
   (`OfficialVersionNotice.swift:105`). Nếu có bản chính thức và extension này chưa được
   hỏi trong session, sheet `OfficialVersionSheet` (`:177`) hiện: headline "Đã có bản
   phát hành chính thức trên Mac App Store" (`official.version.headline`) hoặc "Hãng tự
   phát hành bản Safari riêng" (`official.version.headline_web`), mô tả
   (`official.version.description`), tên sản phẩm và nguồn, rồi hai nút: "Vẫn chuyển đổi
   bản Chrome" (`official.version.action.convert_anyway`) chạy convert như thường, và
   "Tải trên App Store" / "Lấy bản Safari" (`official.version.action.app_store` /
   `action.get_web`) mở trang chính thức mà không convert. Hỏi **một lần mỗi session cho
   mỗi extension** (`askedChromeIds`, `:60`).
3. **Trước khi cài từ link Chrome Web Store.** `WebStoreLinkInstall.start`
   (`Sources/Features/Main/WebStoreLinkInstall.swift:72`) gọi
   `checkBeforeStoreInstall` (`:72`) trước khi tải: cùng một sheet hỏi, nhưng luồng store
   hỏi lại mỗi lần (không nhớ theo session) vì cửa sổ chính thường đang đóng. Câu hỏi
   có deadline 5 giây (`presentationDeadline`, `:68`): nếu sheet không kịp hiện thì nó bị
   bỏ và báo "Không hiển thị được câu hỏi nên chưa cài đặt. Hãy thử lại."
   (`webstore.error.presentation`, `dropIfUnshown` `:146`). `canStart`
   (`WebStoreLinkInstall.swift:61`) cũng chặn khi đang có câu hỏi chờ.
4. **Trong sheet nhập từ trình duyệt.** Hàng extension khớp bảng có badge "Bản Safari"
   (`import.row.safari_version`, `trailingBadges` ở
   `Sources/Features/ChromeImport/ChromeImportView.swift:246`, lookup ở `:249`) mở trang
   chính thức; và các extension như vậy **không được tick sẵn** khi quét
   (`ChromeImportView.swift:313`).

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/SafariAlternatives/SafariAlternatives.swift` | Bảng tra tay chromeId → bản Safari chính thức (Mac App Store hoặc trang hãng) | `SafariAlternative` `:4`, `lookup` `:13`, `table` `:32` (43 hàng, mỗi hàng có comment tên sản phẩm) |
| `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift` | Banner trên thẻ, bộ hỏi + sheet câu hỏi | `OfficialVersionBanner` `:6`, `OfficialVersionPrompt` `:37`, `checkBeforeStoreInstall` `:72`, `checkBeforeLocalConvert` `:105`, `presentationDeadline` `:68`, `dropIfUnshown` `:146`, `OfficialVersionSheet` `:177` |
| `Sources/Features/Main/MainCards.swift` | Banner trên ReadyCard | `:156` |
| `Sources/ConverterViewModel.swift` | Cổng hỏi trước khi convert file đã chọn | `userConvertWithOfficialCheck` `:361`, gọi `checkBeforeLocalConvert` `:379` |
| `Sources/Features/Main/WebStoreLinkInstall.swift` | Cổng hỏi trước khi cài từ store | `canStart` `:61` (kiểm tra `OfficialVersionPrompt.shared.question == nil` ở `:66`), `start` `:72` (gọi `checkBeforeStoreInstall` `:76`) |
| `Sources/Features/ChromeImport/ChromeImportView.swift` | Badge và tick mặc định trong sheet import | `trailingBadges` `:246`, lookup `:249`, điều kiện tick `:313` |

## Trạng thái hiện tại

- **Xong.** Cả ba chỗ dùng đều chạy trong bundle đã build; bảng có 43 hàng, mỗi hàng đã
  được đối chiếu cả Chrome Web Store lẫn bản Mac App Store/trang hãng trước khi đưa vào
  (quy tắc ghi trong comment của `table`, `SafariAlternatives.swift:17-31`: chỉ thêm hàng
  khi verify cả hai id, prune mỗi major release, không tự động hoá việc tìm hàng vì ghép
  theo tên là cách đưa app look-alike vào).
- Không phải mọi extension đều có bản Safari chính thức — với extension không có trong
  bảng, cả ba chỗ trên đều im lặng và convert chạy thẳng.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Bảng tra đúng 43 hàng và các điểm vào đúng chỗ.
grep -c '": \.appStore\|": \.web' Sources/Features/SafariAlternatives/SafariAlternatives.swift   # phải là 43
grep -n "static func lookup\|static let table" Sources/Features/SafariAlternatives/SafariAlternatives.swift   # :13 và :32
grep -n "struct OfficialVersionBanner\|final class OfficialVersionPrompt\|func checkBeforeStoreInstall\|func checkBeforeLocalConvert\|static let presentationDeadline\|func dropIfUnshown\|struct OfficialVersionSheet" Sources/Features/SafariAlternatives/OfficialVersionNotice.swift
# phải ra lần lượt: :6, :37, :68, :72, :105, :146, :177

# 2. Ba chỗ dùng bảng tra.
grep -n "OfficialVersionBanner" Sources/Features/Main/MainCards.swift        # :156
grep -n "checkBeforeLocalConvert" Sources/ConverterViewModel.swift           # :379
grep -n "checkBeforeStoreInstall\|OfficialVersionPrompt.shared.question == nil" Sources/Features/Main/WebStoreLinkInstall.swift   # :76 và :66
grep -n "SafariAlternatives.lookup" Sources/Features/ChromeImport/ChromeImportView.swift   # :249 và :313

# 3. Các chuỗi giao diện trích dẫn tồn tại đúng một lần trong bảng copy.
for k in official.banner.title official.version.headline official.version.headline_web \
         official.version.description official.version.action.convert_anyway \
         official.version.action.app_store official.version.action.get_web \
         webstore.error.presentation import.row.safari_version; do
  echo -n "$k: "; grep -h "\"$k\"" Resources/Localization/copy/*.json | wc -l
done                                            # mỗi dòng phải là 1

# 4. Mỗi hàng trong bảng đều có comment tên sản phẩm (quy tắc bảo trì).
grep -c '// ' Sources/Features/SafariAlternatives/SafariAlternatives.swift   # số comment >= 43
```
