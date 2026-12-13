# Phase 1 — prebuilt host template (Developer)

Ngày 2026-12-11, nhánh `main`, làm trực tiếp trên checkout
`/Users/merlindumbledore/Projects/Vibeduck`. Phase 1 theo
[plan.md](../261211-2033-xcode-free-packaging/plan.md) và
[ADR-0007](../../docs/adr/0007-template-packaging.md).

Trạng thái: code xong, sáu commit trên `8371389` cộng commit ghi chép này,
**chưa push**, không bump version, `--packaging` mặc định vẫn là `xcode`.

## FINDINGS

### 1. Template artifact — `9967a58`

`HostTemplate/` là một project XcodeGen riêng, đóng băng đúng wrapper mà
`xcrun safari-web-extension-packager` sinh ra hôm nay (app stub + appex stub,
`Base.lproj/Main.storyboard`, `Resources/{Main.html,Icon.png,Script.js,Style.css}`,
`Assets.xcassets`, `SafariWebExtensionHandler.swift`), không tự chế wrapper mới.
Cấu hình: deployment target 15.0, `ARCHS: arm64 x86_64`, `ONLY_ACTIVE_ARCH: NO`,
appex có `NSExtensionPointIdentifier: com.apple.Safari.web-extension` và
`NSExtensionPrincipalClass: $(PRODUCT_MODULE_NAME).SafariWebExtensionHandler`,
app Info.plist mang `VDTemplateVersion: "1"`.

Một sửa duy nhất vào nguồn stub (deviation (b)): `ViewController` tính
`extensionBundleIdentifier` bằng `Bundle.main.bundleIdentifier + ".appex"` thay
vì id cứng của packager, nếu không app sau khi đổi bundle id sẽ nói chuyện với
một appex không tồn tại.

### 2. Assembly stage — `654b81b`

`Engine/Sources/EngineCore/HostTemplate.swift` mở template, kiểm version key,
dựng lại hai Info.plist đúng các giá trị mà `resolveAppName`, `resolveBundleID`
và `XcodeProject.patch` đang tính cho đường xcodebuild, thay Resources của appex
bằng extension đã stage, đổi tên trang welcome, dựng `AppIcon.icns` bằng
`sips`/`iconutil`, copy `Icon.png` của extension (deviation (c)).

`Packaging.swift` thêm `PackagingMode {template, xcode}` và
`PackagingOptions.packaging` + `hostTemplate`, rồi rẽ nhánh trong `run`:
`runXcode` (như cũ) và `runTemplate`, dùng chung `resolveSigning`, `sign`,
`writeAppexEntitlements`. Nhánh template không chạm `xcodebuild` hay packager —
điều này được pin bằng test, không chỉ bằng đọc code.

Template sai/thiếu bị từ chối sớm và rõ: path không phải bundle/không chứa
`HostTemplate.app` → `engineMissing` nêu path; version key khác → lỗi nêu tên
key và giá trị template; không có template cạnh binary và không có
`--host-template` → lỗi nêu cả hai đường.

### 3. Stage vào app bundle — `c4b42f2`

`project.yml` thêm pre-build phase "Build Host Template" chạy `xcodebuild` lồng
nhau trong `env -i` (script phase thừa hưởng biến của build ngoài và chết vì
duplicate output), `ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO`,
`CODE_SIGNING_ALLOWED=NO`, `ditto` vào `Resources/engine/host-template`, rồi ký
ad-hoc: appex với `HostTemplateExtension.entitlements`, sau đó app với
`--options runtime`. `xcodegen generate` đã chạy và `Vibeduck.xcodeproj` được
commit (C8); diff của project sinh ra chỉ là phase mới, và chạy lại
`xcodegen generate` trên cây hiện tại không tạo diff nào (`git status` sạch
ngoài report này).

### 4. Tests — `0bc215f`

`Engine/Tests/EngineCLITests/HostTemplateTests.swift` (13 test) phủ: giá trị hai
plist, appex Resources = extension staged, stub copy byte-for-byte, icns từ icon
lớn nhất, không icon thì bỏ icns, tên app trong trang welcome, thứ tự ký
appex-trước-app kèm entitlements, fallback ad-hoc, **không gọi
xcodebuild/packager** (AC1), từ chối template sai version và path không phải
template, nhánh xcode vẫn build khi không hỏi template, và một session template
chạy trọn không có `xcodebuild`. `InvocationTests` thêm 3 test cho
`--packaging`/`--host-template`; `ScriptedToolchain` trả lời `codesign`, `sips`,
`iconutil` và có case `icon(String)` để test đường lỗi.

### 5. batch-test — `9e30aa4`

`scripts/batch-test.sh` nhận `--packaging template|xcode` và
`--host-template DIR`, tự dùng `Resources/engine/host-template` khi có và khi
route là template, in ra route đang dùng. Mặc định không đổi: không truyền cờ
thì engine tự quyết (xcode).

Ở đây có một bug thật, phát hiện khi chạy: `EXTRA_ARGS` là bash array nhưng bị
`export`, và bash không export array được — con của `xargs` nhận chuỗi rỗng, nên
`--install` (và `--packaging` mới) bị bỏ im lặng. Nghĩa là các lần batch-test
trước đây chạy với `--install` trên giấy nhưng không hề install. Giờ cờ đi qua
argv của `xargs`.

### 6. Icon trang welcome — `0119126`

Trang welcome của wrapper trỏ `../Icon.png`, đường xcodebuild để file đó là icon
của extension, còn template mang placeholder của packager. `buildIcon` copy icon
lớn nhất của manifest đè lên `Icon.png`, nên app người dùng mở mang mặt của
extension. Đã kiểm trên extension thật (Super Focus Tabs): `Icon.png` 128×128,
byte-for-byte bằng `sfocus128.png` mà manifest khai báo, thay cho placeholder
384×384 của packager; `CFBundleIconFile=AppIcon`, `AppIcon.icns` 400 KB.

## TESTS đã chạy

| lệnh | kết quả |
|---|---|
| `swift test --package-path Engine` | 356 test, 0 fail, 3 skip; 16 test mới |
| `bash scripts/test.sh` | exit 0, dòng cuối `all green` — app suite `** TEST SUCCEEDED **` (1041 test, 0 fail), engine suite, appcast writer, release dry run, re-sign refusal sweep, copy tables (562 key), localization literals (108 literal / 374 key), batch picker. Chạy lại sau khi commit hết, gồm cả commit icon và bản sửa argv của batch-test |
| `bash scripts/batch-test.sh --n 3 --packaging template` (store thật, C11) | 3/3 PASS — 503 ms, 637 ms, 3342 ms; run `20261211-211154` |
| `--stats-only` | `STATS.md` viết lại: 3 extension, 3/3, TB 1494 ms |

Thời gian một convert trên cùng một `.crx` thật
(`ifdepgnnjpnbkcgempionjablajancjc`), engine release: **template 1.83 s** so với
**xcode 22.18 s** — AC2 có cơ sở (Tester chấm chính thức bằng `stats.json`).
Với engine Debug cả hai route đều phình lên (55 s và 86 s), nên số AC2 chỉ có
nghĩa khi chạy binary release.

AC5 kiểm sớm trên app vừa assemble: Mach-O UUID của stub khớp tuyệt đối với
template — app `FF7BFF83…` (x86_64) / `F57A45F3…` (arm64), appex
`328BD840…` / `C7B99C76…`; tức là copy, không build lại.

## DEVIATIONS

(a) **Không sửa app code.** Argv của một lần convert sống được dựng ở
`Sources/Core/ConversionRequest.nativeArguments()`, còn `Sources/CLIRunner.swift`
chỉ là chỗ spawn và giữ argv cũ cho engine node đã bỏ (C4). Thêm cờ vào đó bây
giờ là thêm code chết, vì phase 1 cố ý không đảo default. Phase 2 đảo route bằng
một dòng trong `nativeArguments()`; UI (`MainCards`, thông điệp "Xcode chỉ cần
cho chứng chỉ") cũng thuộc phase 2.

(b) Nguồn stub `ViewController.swift` tính id appex từ bundle id của app.

(c) Assembly ký **plain** (không `--options runtime`) giống hệt đường xcodebuild
đang làm; hardened runtime chỉ nằm trên artifact template lúc build. Lý do: giữ
nguyên hành vi ký hiện tại của `signingIdentity`, và một app người dùng ký bằng
Developer ID mà bị ép runtime ở đây sẽ là thay đổi hành vi không có trong scope.

(d) Template giữ `SFSafariWebExtensionConverterVersion: "27.2"` của packager
hôm nay — đó là dấu vết wrapper được sinh ra, không phải version của tool chạy
lúc convert.

(e) Nhánh template copy stub byte-for-byte (AC5), nên **tên file thực thi bên
trong giữ tên của stub**: `Contents/MacOS/HostTemplate` và thư mục
`Contents/PlugIns/HostTemplate Extension.appex`. Tên hiển thị đúng vì hai plist
đã được ghi lại (`CFBundleName`/`CFBundleDisplayName` = tên app và "<tên> Extension",
`CFBundleExecutable` = tên file có thật). Safari đọc plist, không đọc tên file.
Đổi tên file sẽ phá AC5, nên để nguyên.

(f) `Packaging.swift` là chỗ rẽ nhánh route, không phải `Pipeline.swift` như
plan ghi ("stage 6 rẽ theo cờ"): route là chuyện của stage packaging, còn
`Pipeline` chỉ gọi nó; sửa `Pipeline` sẽ là sửa file không có gì để sửa.

(g) Bug `EXTRA_ARGS` của `batch-test.sh` (mục 5) không nằm trong plan; sửa vì
không sửa thì `--packaging` không tới được engine và mọi số batch sẽ là số của
route khác.

## OBJECTIONS

- **Chưa có bằng chứng Safari nhận appex hand-assembled trên máy thật.** AC3
  (pluginkit health check + 24 h) và AC4 (batch n 10) là phần của Tester; AC6
  (lsregister dump) cũng vậy. Nhánh template hiện đứng sau cờ, nên rủi ro chỉ là
  mất công, không phải regression.
- **AC2 dễ bị chấm sai** nếu Tester chạy engine Debug: cả hai route đều phình
  (55 s và 86 s) và tỷ lệ co lại. Nên chạy với binary release
  (`Engine/.build/release/vibeduck-engine`), như self-check đã làm.
- **batch-test từng có `--install` không tới engine** (mục 5). Kết quả batch cũ
  trong `.build/batch-test/` vì thế không nói gì về install/registration; đừng
  dùng chúng làm baseline cho AC6.
- **Exit code và số tổng của batch-test không giới hạn trong lần chạy hiện tại.**
  `write_stats` được gọi với mode `run`, mà code chỉ giới hạn một thư mục khi
  mode là `single`; vì thế nó quét **mọi** run dir dưới `.build/batch-test/`, và
  exit status của script là exit status của `write_stats`. Hệ quả cho Tester:
  một extension fail ở lần chạy cũ sẽ làm lần chạy hôm nay xanh vẫn exit khác 0,
  và `STATS.md` là số gộp gồm cả run n 3 của tôi — hãy đọc summary của chính lần
  chạy mình (và run dir của mình) chứ đừng đọc dòng tổng.
- Template nằm trong Resources với bundle id `com.vibeduck.hosttemplate`. Trùng
  chỉ xảy ra nếu một extension slug ra đúng id đó; khi đó assembly ghi đè plist
  của bản copy, không chạm template gốc, nhưng nên biết trước.
- Phase 1 không làm gì cho dung lượng app: `HostTemplate.app` universal nằm
  trong Resources cạnh engine. Nếu sau này cần, có thể strip sau khi AC3/AC4
  xanh.

## Câu hỏi mở

- Tester nên chạy AC4 với `--packaging template` trên binary release và engine
  Debug cho AC3 (health check không phụ thuộc tốc độ) — hay giữ cả hai ở release
  để số liệu so sánh được?
- `CFBundleExecutable` giữ tên stub (deviation (e)) có cần đổi thành tên app ở
  phase 2 không, hay để nguyên vì Safari không quan tâm?

Status: DONE_WITH_CONCERNS
Summary: Phase 1 xong bằng 6 commit local — template artifact dựng từ stub packager, assembly không gọi xcodebuild, cờ `--packaging`/`--host-template`, stage trong app bundle, tests và batch-test store 3/3; default vẫn là xcode, chưa push.
Concerns/Blockers: AC3/AC4/AC6/AC8 (máy thật, 24 h, batch n 10) thuộc Tester; AC2 chỉ đúng khi chấm bằng binary release vì engine Debug làm cả hai route chậm đi nhiều.
