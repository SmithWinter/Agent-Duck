# Ký lại extension (Features/Resign)

`ExtensionResigner` ký lại một app host extension đã cài bằng chứng chỉ Apple
Development, hoặc ad-hoc khi máy không có chứng chỉ nào. App dùng nó cho nút
`Sửa tất cả` / `Ký lại tất cả` trong Cài đặt (xem [health.md](health.md)); một
bản shell cùng quy trình nằm ở `scripts/re-sign.sh` để chạy tay.

## Người dùng thấy gì

1. Trong Cài đặt → Extensions, một extension có vấn đề về chữ ký (`Cần ký lại`,
   `Chưa ký bằng tài khoản Apple`) được sửa bằng nút `Sửa tất cả` trên banner;
   từng bản ghi còn có nút ký lại riêng trên sheet chi tiết
   (`SettingsView.swift:152-156`). Khi có chứng chỉ mới, banner ở đầu trang General
   có nút `Ký lại tất cả` (`SettingsView.swift:283`).
2. Trong lúc ký, banner/sheet hiện tiến trình 0…1 (`Đang sửa %d/%d…` hoặc
   `Đang ký lại %d/%d…`, key `settings.extensions.health.progress` /
   `settings.extensions.list.resigning`).
3. Kết thúc: nếu ký bằng Apple Development thì banner tự biến mất sau khi quét
   lại; nếu phải ký ad-hoc (không có chứng chỉ) thì hiện cảnh báo
   `Đã ký ad-hoc: không tìm thấy chứng chỉ Apple Development…` (chuỗi trong
   `vi.lproj/Localizable.strings`, key `Signed ad-hoc: …`, định nghĩa ở
   `ExtensionResigner.swift:690`). Nếu lỗi thì dialog `Không ký lại được %@`
   kèm lý do; chạy hàng loạt thì có dialog tổng kết `Đã ký lại xong` với số
   lượng signed / ad-hoc / failed (`ResignReport`, `ExtensionResigner.swift:682-700`).
4. Ý nghĩa của ad-hoc với người dùng: Safari chỉ tải extension ký ad-hoc khi
   bật Allow Unsigned Extensions trong menu Develop, và tắt nó mỗi lần Safari
   thoát (đúng như pill `Chưa ký bằng tài khoản Apple` trong health).

## Quy trình ký lại (đúng thứ tự trong code)

`resignBlocking` (`ExtensionResigner.swift:123-192`) bám sát `scripts/re-sign.sh`,
với một cửa chặn mà script không có:

0. **Từ chối app không phải do app tạo.** Nếu bundle id của host app đọc được mà
   không thuộc `com.agentduck.`/`com.vibeduck.`/`com.viaduct.` (`ExtensionOrigin.isNative(appAt:)`,
   `ExtensionResigner.swift:133`) thì throw `ResignError.notConverted` **ngay tại
   đây** — trước cả guard `Contents/PlugIns`, trước `ditto`/`xattr`/`codesign`.
   Lý do: extension gốc của Safari (app từ App Store) cũng có `Contents/PlugIns`,
   nên guard cũ để nó lọt vào một lượt ký sẽ fail trên receipt của họ; và vì lần
   kiểm nằm trước bước copy nên một lượt bị từ chối không tạo thư mục staging
   cạnh app, không đổi gì trên đĩa. Bundle id không đọc được thì **không** bị coi
   là native: app vẫn là target ký lại như trước.
1. Tìm identity: `security find-identity -v -p codesigning`, chỉ lấy dòng có
   `Apple Development`; ưu tiên chứng chỉ của team mà app ký (`SigningAccount.signingTeam()`),
   nếu không có thì lấy cái đầu tiên; không có thì ad-hoc `"-"`
   (`developmentIdentity`, `:255`).
2. Copy cả `.app` sang một thư mục staging **cùng volume** (để swap được atomic),
   rồi `xattr -cr` xoá quarantine (`ditto` + `xattr`, `:153-156`).
3. Ký **inside-out**: từng `.appex` trong `Contents/PlugIns` trước, rồi tới app
   (`signBundle`, `:213-226`). Entitlements được **giữ nguyên** nếu bundle đã có
   `com.apple.security.app-sandbox = true`; nếu không thì merge thêm bộ Safari
   (`app-sandbox`, `files.user-selected.read-only`, `network.client` —
   `safariEntitlements` ở `:59-64`) để Safari không ẩn extension.
4. `codesign --verify --deep` bản staging; sau đó đọc lại entitlements của từng
   appex, nếu thiếu sandbox thì báo lỗi và **không** swap (`:168-178`) — Safari
   sẽ không tải extension không sandbox.
5. Swap atomic bằng `FileManager.replaceItemAt` (cùng lúc hoặc app cũ hoặc app
   mới, không bao giờ trộn), rồi `pluginkit -a` từng appex (để Safari đọc lại,
   lỗi không fatal) và `lsregister -f` (`:183-188`).
6. Đọc lại chữ ký thật trên bundle Safari tải (`readBack`, `:198`) với
   deadline 15 giây, trả về `SigningAccount.ArtifactSignature` (adHoc + teamID)
   để biết kết quả là Apple Development hay ad-hoc.

Mỗi tool chạy qua `ProcessSupervisor` với timeout riêng: sign 300s, verify 300s,
copy 120s, metadata 60s, identity 30s, register 30s (`:71-76`) — một tool treo
sẽ làm lỗi thay vì treo cả sheet.

`register(appPath:)` (`:565`) là đường dùng riêng cho lỗi `notRegistered`:
chỉ chạy `pluginkit -a` + `lsregister`, không ký lại.

`health(appPath:)` (`:317`) là hàm mà monitor dùng để phát hiện sự cố: đọc
chữ ký trong process bằng Security API (không spawn `codesign`), kiểm seal bằng
`SecStaticCodeCheckValidity`, kiểm sandbox trong entitlements, kiểm ad-hoc bằng
cờ trong signing information, và hỏi `pluginkit -m -i <bundleID>` xem còn đăng ký
không. Listing rỗng chỉ được tính là "chưa đăng ký" khi exit code là 0 **và** một
lần hỏi lại sau 2 giây cũng rỗng (`isUnregisteredListing`, `:378`); tool lỗi
luôn fail-open thành "đã đăng ký". Thứ tự ưu tiên khi có nhiều lỗi: `unsigned` →
`invalidSignature` → `missingSandbox` → `notRegistered` → `adHoc` → `ok`.

Trước tất cả các bước đó, `health` trả `.native` khi bundle id của host app
không thuộc `com.agentduck.`/`com.vibeduck.`/`com.viaduct.` (`:324`): extension gốc của Safari
được chữ ký của chính nhà phát triển nó ký, nên đọc chữ ký của nó không nói gì
về app này. `.native` là trạng thái thông tin, không phải lỗi — nó không vào
`issues` của monitor (xem [health.md](health.md)) và `resignAllTargets` loại
app native ra khỏi danh sách ký lại (`BulkActions.resignTargets`,
`BulkActions.swift:67`).

## File chính

| File | Vai trò | Neo đã kiểm tra |
|---|---|---|
| `Sources/Features/Resign/ExtensionResigner.swift` | Toàn bộ resign + health check + `ResignReport` | enum `:10`, `Health` `:11`, `native` `:33`, `safariEntitlements` `:59`, `resign` `:116`, `resignBlocking` `:123`, `readBack` `:198`, `signBundle` `:213`, `developmentIdentity` `:255`, `health` `:317`, `register` `:565`, `ResignReport` `:682` |
| `Sources/SigningAccount.swift` | Team nào ký được, loại tài khoản free/paid, cert Apple Development và chữ ký trên app đã cài | `availableTeams` `:40`, `developmentCertificateExpiry` `:283`, `ArtifactSignature` `:384`, `installedSignature` `:417`, `shellOutput` `:491` |
| `scripts/re-sign.sh` | Bản shell cùng quy trình, chạy tay: `scripts/re-sign.sh <App.app>…` hoặc không tham số thì quét `~/Applications/*.app` có `Contents/PlugIns` | `SIGN_ID` từ `security find-identity` `:14`, fallback ad-hoc `"-"` `:21`, `sign_bundle` giữ entitlements `:59-71`, `resign_app` `:73-113` (`xattr` → appex → app → `codesign --verify --deep` `:97` → kiểm tra sandbox → `lsregister` `:110`) |

Cách app gọi resign: `ConversionHistory.resign(_:progress:)`
(`Sources/ConversionHistory.swift:373`) gọi `ExtensionResigner.resign` rồi cập
nhật cờ `adHoc` của bản ghi và lưu lại history.

## Trạng thái hiện tại

- **Xong, chạy thật trong app.** `ExtensionResigner.resign` được gọi từ Cài đặt
  (ký lại từng cái / hàng loạt / Sửa tất cả) qua `ConversionHistory.resign`;
  `register` dùng cho Fix All với lỗi `notRegistered`. `scripts/re-sign.sh` vẫn
  còn trong repo và chạy được bằng tay (file executable, 5929 byte).
- **Test:** `Tests/ExtensionResignerTests.swift` có 22 test dựng app bundle thật
  bằng tay rồi ký ad-hoc để kiểm các health check; `Tests/SigningAccountTests.swift`
  có 30 test cho việc chọn team và đọc chữ ký.
- **Script tay cũng có cửa chặn native:** `scripts/re-sign.sh` đọc
  `CFBundleIdentifier` của host app và từ chối (exit 1, trước khi đụng bundle)
  mọi app có bundle id đọc được mà không thuộc `com.agentduck.*`/`com.vibeduck.*`/`com.viaduct.*`
  — cùng rule với `ExtensionOrigin.isNative` trong app. Id đọc không được thì
  không từ chối (giống app). Đã kiểm bằng các app thật trên máy: 2FAS,
  OneTab, Downsize.pics (native) bị từ chối; các app đã chuyển trong
  `~/Applications` thì được ký.
- **Hạn chế thật:** trên máy không có chứng chỉ Apple Development, resign chỉ
  ký được ad-hoc — kết quả vẫn trả về thành công nhưng Safari chỉ tải khi bật
  Allow Unsigned Extensions, và app đã cảnh báo đúng như vậy qua
  `ResignReport.adHocNotice`.
- **Code chết:** không có.

## Cách kiểm chứng tài liệu này còn đúng

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Nhóm Resign chỉ có một file nguồn; script shell còn và chạy được.
ls Sources/Features/Resign                 # kỳ vọng: ExtensionResigner.swift
ls -l scripts/re-sign.sh                   # kỳ vọng: -rwxr-xr-x … scripts/re-sign.sh
bash -n scripts/re-sign.sh && echo "cú pháp OK"   # kỳ vọng: cú pháp OK

# 2. Các neo dòng chốt trong ExtensionResigner.swift.
grep -n "enum ExtensionResigner\|enum Health\|static let safariEntitlements\|static func resign(\|private static func resignBlocking\|static func health(\|static func register(\|enum ResignReport" Sources/Features/Resign/ExtensionResigner.swift
# kỳ vọng: 10, 11, 59, 116, 123, 317, 565, 682

# 3. Entitlements được giữ nguyên nếu đã có sandbox (merge chứ không thay).
grep -n "sandboxEnabled(in: current)" Sources/Features/Resign/ExtensionResigner.swift   # 217

# 4. Script shell giữ đúng bộ entitlements Safari như code.
grep -n "com.apple.security.app-sandbox\|files.user-selected.read-only\|network.client" scripts/re-sign.sh | head -5
# kỳ vọng: SANDBOX_KEY ở 30 và 3 key trong plist mặc định

# 5. Các neo trong SigningAccount.swift.
grep -n "static func availableTeams\|static func developmentCertificateExpiry\|static func installedSignature" Sources/SigningAccount.swift
# kỳ vọng: 40, 283, 417

# 6. App gọi resign qua history.
grep -n "func resign(" Sources/ConversionHistory.swift   # 321

# 7. Số test.
grep -c "func test" Tests/ExtensionResignerTests.swift Tests/SigningAccountTests.swift
# kỳ vọng: 22 và 30
```

Nếu lệnh nào ở mục 1-7 cho kết quả khác mô tả, tài liệu này đã lệch và phải sửa
trước khi dùng nó làm căn cứ.
