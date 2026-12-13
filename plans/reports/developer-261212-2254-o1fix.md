# O1 — app convert ra mang tên của nó trên menu bar và tiêu đề cửa sổ

Vai trò: Developer. Base `691e71e`, nhánh `main`, macOS 27.3 arm64, timezone
Asia/Saigon. Fix theo phương án 1 mà deep-review trước đề xuất
([developer-261212-2233-fullreview.md](developer-261212-2233-fullreview.md) §O1):
đổi title menu và title cửa sổ lúc launch, không sửa storyboard, không đụng nib.

## Fix

[AppDelegate.swift:17](../../HostTemplate/HostTemplate/AppDelegate.swift:17) — 34
dòng thêm, không có file mới:

- `applicationDidFinishLaunching` lấy tên từ bundle, thay token `HostTemplate`
  trong title của mọi item menu (đệ quy qua submenu, kể cả `menu.title` của
  submenu), rồi thay token đó trong `title` của các cửa sổ đang có.
- Chỉ **title**: cấu trúc menu, key equivalent, action, separator do storyboard
  dựng nên và không bị chạm. Không đọc/ghi gì trong appex của extension.
- **Key đọc lúc runtime:** assembly ghi `CFBundleName` và `CFBundleDisplayName`
  cùng một giá trị là `assembly.appName`
  ([HostTemplate.swift:272-273](../../Engine/Sources/EngineCore/HostTemplate.swift:272)),
  nên template đọc `CFBundleDisplayName` trước, `CFBundleName` là fallback, và
  literal `HostTemplate` là fallback cuối (template chạy từ thư mục build của
  chính nó không có assembly nào ghi đè). Cùng một nguồn `assembly.appName` với
  trang chào + `Script.js` (fix `fe65d37`), nên ba chỗ không thể lệch tên.
- Không có test tự động mới: nib biên dịch không pin được bằng unit test, và
  `HostTemplate.xcodeproj` không phải target test. Ghim là ba lớp: kiểm cơ học
  binary staged (dưới), Designer eyeball trên sample, và batch-test store của
  Tester (C11).

## Quyết định template version: giữ `VDTemplateVersion = 1`

`HostTemplate.open` đọc stamp và từ chối template có version khác
([HostTemplate.swift:168-205](../../Engine/Sources/EngineCore/HostTemplate.swift:168)).
Stamp này canh **hợp đồng bố cục bundle** (một appex, đúng các key mà assembly ghi,
đúng tên file) — thứ mà một template lệch sẽ tạo ra `.app` Safari từ chối cài.
Lần này bố cục không đổi: vẫn một appex, vẫn các key đó, chỉ hành vi của binary
template đổi. Template cũ vẫn lắp ra app Safari nhận, chỉ mang tên sai — tức tái
hiện đúng bug này, không phải một app hỏng im lặng.

Vì thế không bump: bump sẽ bắt engine và template đổi version cùng lúc mà không
đổi contract nào, và biến một template lắp được thành `ENGINE_MISSING` + câu
"reinstall the app" khó hiểu. Không cần sửa code engine, không sửa
`HostTemplate/project.yml`, không phải `xcodegen generate`.

## Đã kiểm cơ học gì

Template build lại bằng đúng script phase của
[project.yml:187](../../project.yml:187) (xcodebuild Release, universal, ditto vào
`Resources/engine/host-template`, ký ad-hoc + runtime) — và full gate chạy lại
cùng script đó, ra **cùng hash**, nên bước stage là tất định.

| Kiểm | Trước fix | Sau fix |
|---|---|---|
| `shasum -a 256 …/HostTemplate.app/Contents/MacOS/HostTemplate` | `38484ccc…` | `fc44a62e59d2065fc10522886c4ce8ef049866bd7fdba87780297933085a60fd` |
| `strings -a <binary> \| grep -c CFBundleDisplayName` | 0 | 2 |
| `nm -arch arm64 <binary> \| grep displayName` | (không có) | `_$s12HostTemplate11AppDelegateC11displayName…SSvg` |
| `lipo -archs <binary>` | x86_64 arm64 | x86_64 arm64 |
| `codesign -dv <app>` | adhoc, `flags=0x10002(adhoc,runtime)` | như cũ |
| `plutil -p …/host-template/…/Info.plist` | — | `VDTemplateVersion => 1` (không đổi) |

Selector `replacingOccurrences` xuất hiện trong `nm -u` của binary, nên phép thay
tên thật sự được biên dịch vào template, không chỉ nằm trong source.

## Sample cho Designer eyeball

Đường dẫn: `.build/o1-eyeball/O1 Eyeball Sample.app` (bundle
`com.smithwinter.o1eyeball`). Dựng bằng chính `EngineCore.Pipeline` với
`PackagingOptions(install: false, packaging: .template, hostTemplate:
Resources/engine/host-template)`, input là fixture zip nhỏ tự dựng ở
`/tmp/o1-eyeball/fixture.zip` (MV3, background service worker, content script,
popup, 3 icon). File gốc: `/tmp/o1-eyeball/harness.swift`. Phiên chạy exit 0,
`durationMs: 432`, 2 transform applied, 1 warning (`background.js` thành
non-persistent page) — cùng loại warning batch-test thường thấy.

Không `--install`, không launch, không đụng PlugInKit, không đụng
`/Applications/Agent Duck.app`. Lý do phải có harness: `Runner` xoá workspace
tạm sau mỗi phiên khi không có `--install`, nên CLI không để lại `.app` nào để
mở; harness gọi đúng pipeline đó nhưng giữ workspace dưới `.build/`.

Kiểm trên sample:

- `Info.plist`: `CFBundleDisplayName` và `CFBundleName` = `O1 Eyeball Sample`.
- Trang chào: `Script.js` và `Main.html` **0** lần `HostTemplate` (đã đổi tên,
  khớp tên trên menu bar).
- Nib menu trong app vẫn chứa `HostTemplate` (12 lần) — đúng thiết kế: tên được
  thay lúc launch, không phải trong nib.
- Binary: hai bản đã ký **khác hash** (`a104af7a…` vs `fc44a62e…`) vì engine ký
  lại app ad-hoc **không** `--options runtime` (CodeDirectory v=20400 vs 20500) —
  hành vi có sẵn của stage ký, không phải của fix này. Bỏ chữ ký cả hai
  (`codesign --remove-signature`) thì **hash giống hệt nhau**:
  `d587d458a36978acf2b63b0508bda735a4e365b68c0134cc13e1b5aedbda40b9`, và slice
  arm64 riêng cũng giống (`272e7e59…`). Tức app convert ra mang đúng byte của
  template staged, chỉ khác envelope chữ ký.
- `codesign -v` trên sample: hợp lệ.

Giả định chưa kiểm trực tiếp (không được launch app): `applicationDidFinishLaunching`
chạy sau khi main storyboard đã dựng cửa sổ, nên `NSApp.windows` có cửa sổ để đặt
title. Đây là lifecycle chuẩn của AppKit và là thứ Designer eyeball xác nhận khi
mở sample; nếu một template tương lai tạo cửa sổ muộn hơn, phần đặt title phải đi
theo.

## TESTS

| Lệnh | Kết quả |
|---|---|
| `cd Engine && swift test` | PASS — 370 test, 3 skip, 0 fail (10.1s) |
| `DD=/Users/merlindumbledore/Projects/Vibeduck/.build/dd-devreview bash scripts/test.sh` | PASS — 1066 test, 0 fail, `** TEST SUCCEEDED **`, rồi appcast / release dry run / re-sign sweep / copy tables / localization literals / batch-test picker đều ok, `all green`, exit 0 |
| `git status --porcelain` sau gate | chỉ 2 file của fix; `xcodegen generate` không sinh diff |

Gate chạy với `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` do
`scripts/test.sh` tự truyền (app đang cài ở `/Applications`); không ghi đè, không
chạm `.build/test-dd`.

## C11

Có — fix nằm trong binary template, tức đầu ra convert. Unit test + kiểm cơ học +
eyeball **không** thay được bằng chứng store: Tester cần chạy
`scripts/batch-test.sh` lấy mẫu ngẫu nhiên từ Chrome Web Store trước khi coi là
xong.

## File đã sửa

- `HostTemplate/HostTemplate/AppDelegate.swift` (+34/−1)
- `docs/runbook/engine.md` (+8, mục 3: app lắp ra mang tên của lần convert, và vì
  sao tên nằm ở nib nên phải thay lúc launch)

Commit `fix(template): name the assembled app in its menu bar and window title`,
local, không push, không trailer.

## Status

Status: DONE_WITH_CONCERNS
Summary: Template tự đổi title menu bar và title cửa sổ theo `CFBundleDisplayName` lúc launch, template staged được build lại (hash đổi, marker và symbol có mặt, gate build lại ra cùng hash), sample tại `.build/o1-eyeball/O1 Eyeball Sample.app` có binary trùng byte với template staged; engine 370 test và full gate 1066 test xanh.
Concerns/Blockers: C11 — cần batch-test store của Tester trước khi ship; việc thay title dựa trên giả định chuẩn của AppKit rằng main storyboard đã dựng cửa sổ trước `applicationDidFinishLaunching`, nên Designer cần xác nhận bằng mắt trên sample (tôi không được launch app). Không bump `VDTemplateVersion` — lý do ở mục trên.
