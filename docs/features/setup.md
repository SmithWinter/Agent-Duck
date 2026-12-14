# Setup — luồng thiết lập lần đầu

`SetupFlow` (`Sources/Features/Setup/SetupFlow.swift`) là checklist ở lần chạy đầu
của một bản cài mới, `SetupView` (`Sources/Features/Setup/SetupView.swift`) là giao
diện của nó. Checklist đưa máy từ "chưa có gì" tới chỗ một lần convert có thể thành
công — bản cài đủ engine và host template, quyền đọc trình duyệt, extension Safari
cho nút "Add to Safari" — rồi kết thúc bằng màn hình chào mừng. Ký paid (Xcode,
Apple ID, chứng chỉ) là bước tuỳ chọn duy nhất và nằm cuối; thiếu Xcode không chặn
convert vì app đóng gói sẵn host template và ký ad-hoc được (C1 trong
[../constraints.md](../constraints.md), quyết định đóng gói ở
[../adr/0007-template-packaging.md](../adr/0007-template-packaging.md)).

## Người dùng thấy gì

1. App phát hiện là cài mới (chưa có `setupDone` trong UserDefaults và lịch sử
   convert rỗng) thì `startIfFreshInstall` mở setup
   (`SetupFlow.swift:133-144`, gọi ở `Sources/App.swift:696`). Bản cài đã có lịch
   sử thì bị đánh dấu xong ngay, không bao giờ bị lôi vào setup. Khi setup active,
   cửa sổ chính hiện `SetupView` thay cho màn hình chính (`Sources/App.swift:684`,
   và khoá chọn input ở `:638`).
2. Header gồm con vịt, tiêu đề, badge agent mode khi bật, và một câu mô tả trung
   thực "Agent Duck chuyển extension Chrome thành bản Safari"
   (`setup.header.subtitle`, `copy.json:702`; vẽ ở `SetupView.swift:142`). Con vịt
   là `DuckStageView` 52 pt đứng ngay trên tiêu đề; nó là chỗ duy nhất trong
   checklist mang trạng thái bằng hình: đang chuẩn bị hoặc đang đo thì `.working`
   (radar ở agent mode, bánh răng quay ở standard mode), engine là bước hỏng thì
   `.fail` đứng yên, một bước vừa xong thì `.success` nhảy đúng một nhịp rồi trở
   lại `.idle` (`SetupDuck.state` `:908`, `prop` `:918`; nhịp chúc mừng ở
   `celebrate` `:172`). Không còn dòng chi phí Xcode ở header — chi phí đó chỉ
   hiện trong bước `signing` khi máy chưa có Xcode.
3. Checklist bốn bước, mỗi bước có tiêu đề, mô tả, pill trạng thái và nút hành
   động (`Step` enum ở `SetupFlow.swift:13`; `steps` ở `:153`):
   - **Sẵn sàng convert** (`engine`, luôn là bước đầu) — `ConvertReadiness` đo
     engine binary, cấu trúc host template và `codesign` (xem mục dưới). Ba trạng
     thái: đang đo (spinner), xanh (`StatusPill` "Sẵn sàng", không có nút hành
     động), đỏ (badge `xmark`, khối chẩn đoán nói thiếu thành phần nào + câu trấn
     an, CTA "Cài lại Agent Duck" mở `VibeduckLinks.troubleshooting`). Nút "Để
     sau" luôn có, nên một bản cài hỏng không khoá onboarding. Chẩn đoán chọn theo
     thứ tự engine → template thiếu → template hỏng → codesign
     (`SetupView.swift:660`).
   - **Quyền truy cập toàn bộ ổ đĩa** (`diskAccess`) — chỉ hiện khi máy có trình
     duyệt Chromium (`ChromeImport.hasBrowsers`,
     `Sources/Features/ChromeImport/ChromeImportView.swift:15`, đọc qua seam ở
     `SetupFlow.swift:84`). Nút "Cấp quyền truy cập" chính là phép đọc đầu tiên
     làm macOS hiện prompt, sau đó đổi thành "Mở Quyền truy cập toàn bộ ổ đĩa".
   - **Extension cho Safari** (`storeButton`) — nút "Bật trong Safari" mở thẳng Cài
     đặt Safari (`StoreButton.openSafariSettings()`), đánh dấu xong khi heartbeat
     của StoreButton còn tươi (xem [store-button.md](store-button.md)).
   - **Ký paid** (`signing`, luôn là bước cuối, tuỳ chọn) — gộp Xcode + Apple ID +
     chứng chỉ vào một dòng, và chỉ hiện phần hướng dẫn của chặng đang đứng
     (`signingInstructions`, `SetupView.swift:314`): thiếu Xcode thì hiện chi phí
     tải và nút theo `CLIRunner.XcodeStatus`; có Xcode nhưng chưa đăng nhập thì
     hiện `setup.signing.signin_hint` + khối `Xcode → Settings → Accounts`; đã có
     Apple ID thì hiện `setup.account.auto_hint` và nút "Tạo chứng chỉ"; có team
     thì dòng xong. "Để sau" của bước này mở `AdHocGuideSheet` như cũ
     (`Sources/Features/Main/AdHocGuideSheet.swift:6`).
4. Mỗi khi app quay lại foreground (`SetupView.swift:68`) hoặc vừa sửa xong một
   bước, `refresh()` (`SetupFlow.swift:224`) đo lại: readiness qua
   `ConvertReadiness.shared.snapshot()`, Xcode/team qua
   `ToolchainProbe.shared.snapshot()`, và store button. Readiness đo một lần mỗi
   phiên (bundle bất biến khi app chạy), toolchain thì đo lại vì người dùng có thể
   vừa cài Xcode hoặc vừa đăng nhập. Lúc mở màn hình, `preparing` giữ checklist
   chưa mở cho tới khi các câu trả lời đầu tiên về, rồi mở bước đầu tiên còn thiếu
   — máy đã sẵn sàng thì đi thẳng tới màn chào mừng (`refreshNow`,
   `SetupFlow.swift:233`). Một bước vừa xong thì tự nhảy sang bước sau
   (`stepCompleted`, `:209`).
5. Hết các bước thì màn hình chào mừng với ba cách thêm extension ("Thả extension
   vào cửa sổ", "Add to Safari trên Chrome Web Store", "Nhập các extension đã có
   trong Chrome") và nút "Nhập từ trình duyệt" (mở luôn sheet import) hoặc "Bắt
   đầu" (`SetupView.swift:741`). Màn hình này cũng có con vịt riêng: 96 pt, hiện
   với `.success` — một cú nhảy khi vào — rồi lắng xuống `.idle`
   (`SetupDuck.welcomeArrival` `:900`, `welcomeRest` `:901`, `settleDuck` `:832`).
   Bấm xong thì `finish` ghi `setupDone`, đóng setup và hẹn
   `IntroWindow.showIfDue()` sau 0.6 giây (`SetupFlow.swift:155`) — xem
   [intro.md](intro.md).
6. **Checklist lần đầu ở cửa sổ chính.** Sau setup, panel phải của cửa sổ chính
   dựng checklist ba bước "Lần đầu với Agent Duck"; đầu danh sách là con vịt
   40 pt thay cho icon `shippingbox.fill` cũ. Nó vẫy một lần khi checklist hiện
   (nghiêng −4°, +4°, thẳng lại trong 0,55 giây), rồi đứng `.idle`; khi bước 1
   (setup) vừa xong nó nhảy một nhịp `.success` rồi về `.idle`
   (`FirstRunDuck`, `Sources/UserModeView.swift:1458`; vẽ ở `:1486`).

## ConvertReadiness — check component trước khi convert

`ConvertReadiness` (`Sources/Conversion/ConvertReadiness.swift`) là check read-only,
không chạy gì, không ghi gì. Nó trả một `Snapshot` (`Equatable`, `Sendable`) gồm
`engineReady`, `templateState`, `codesignReady`, và `isReady` suy ra từ ba field
kia:

- **engine** — dùng lại `NativeEngine.bundledBinary`, nên luật "binary nào là
  engine" chỉ nằm một chỗ;
- **host template** — `Contents/Resources/engine/host-template/HostTemplate.app`
  (`templateAppName` ở `ConvertReadiness.swift:69`) phải có `Contents/Info.plist`,
  có key `VDTemplateVersion` (`:73`), và có **đúng một** `.appex` trong
  `Contents/PlugIns` — engine chỉ điền một appex và từ chối template có hai, nên
  template hai appex là bản cài hỏng chứ không phải bản sẵn sàng. Tên thư mục, tên
  app và tên key là bản sao có chủ ý của
  `Engine/Sources/EngineCore/HostTemplate.swift` — engine là binary riêng, app
  không link vào nó. App **chỉ kiểm stamp tồn tại**, không so giá trị: engine so
  version lúc convert, nên không có constant version thứ hai để lệch;
- **codesign** — `/usr/bin/codesign` (`:76`) phải executable.

`templateState` phân biệt `.ok`, `.missing` (không có thư mục template) và
`.broken` (có thư mục nhưng thiếu app / thiếu `Info.plist` / thiếu stamp / không có
đúng một appex), để dòng đỏ nói đúng chỗ hỏng thay vì chỉ nói "hỏng". Đo
off-main-actor một lần rồi cache; không có invalidate vì bundle không đổi trong một
phiên.

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Setup/SetupFlow.swift:13` | `Step` enum (`engine`, `diskAccess`, `storeButton`, `signing`) ở `:13`; `AccountState` ở `:25`; `init` injectable ở `:82`; `startIfFreshInstall` ở `:133`; `start()` ở `:143` (ghi `storeButtonPromptSeen` ở `:146` để popup một lần không hỏi lại); `finish(openImport:)` ở `:155`; `steps`/`canImport` ở `:181`/`:186`; `select`/`next`/`stepCompleted` ở `:190`/`:197`/`:209`; `refresh()` ở `:224`; `refreshNow()` ở `:233`; `createCertificate()` ở `:264`; `checkDiskAccess()` ở `:286`; `readDiskAccess()` ở `:293`; `isDone(_:)` ở `:301` |
| `Sources/Features/Setup/SetupView.swift:9` | View: `body` ở `:68` (ScrollView làm lưới an toàn chiều cao, refresh khi app active, announce lỗi readiness); `header` ở `:142`; `card`/`row` ở `:183`/`:198`; `stepHeader` ở `:226`; `extra` ở `:264`; khối chẩn đoán ở `:284`; `signingInstructions` ở `:314`; `trailing` ở `:342`; `actions` ở `:404`; `primary` ở `:453`; `perform` ở `:532`; `fixXcode` ở `:560`; `reinstall` ở `:582`; `diagnosticKey`/`titleKey`/`descriptionKey` ở `:660`/`:670`/`:679`; `SetupWelcome` ở `:741`; `SetupDuck` ở `:891` |
| `Sources/Design/Components.swift:347` | `StepBadge` — vòng số của một bước setup, chuyển sang Design để checklist lần đầu ở cửa sổ chính dùng lại đúng một định nghĩa (`:347`) |
| `Sources/Conversion/ConvertReadiness.swift:1` | Check component: `Snapshot`/`TemplateState` ở đầu file, hằng số layout ở `:69`-`:76`, `check(resources:engine:codesign:)` ở `:90` để test trỏ vào fixture, `templateState(in:)` ở `:96` |

Phụ thuộc chính: `ConvertReadiness` (check component), `ToolchainProbe`
(`Sources/Core/ToolchainProbe.swift`, trạng thái Xcode/team), `CLIRunner.XcodeStatus`
(`Sources/CLIRunner.swift:195`), `ChromeImport.hasBrowsers`
(`Sources/Features/ChromeImport/ChromeImportView.swift:15`) để quyết định có hiện
bước disk access, `BrowserProfiles.blocked()`/`privacySettingsURL`
(`Sources/Features/Shared/ChromiumBrowsers.swift:88`/`:103`), `AdHocGuideSheet`
(`Sources/Features/Main/AdHocGuideSheet.swift:6`).

## Trạng thái hiện tại

- Xong: bốn bước và màn chào mừng đều đang chạy. Bước disk access chỉ xuất hiện khi
  có trình duyệt Chromium (`SetupFlow.swift:153`) — hành vi có chủ ý, không phải
  thiếu.
- Xong: check component thật ở bước đầu, có chẩn đoán theo từng thành phần
  (`ConvertReadiness`), chạy off-main-actor một lần mỗi phiên.
- Test: `Tests/SetupFlowTests.swift` (12 test: thứ tự bước có/không có Chromium,
  `isDone` từng bước, `preparing` mở bước đầu chưa xong, hết bước thì sang màn chào
  mừng) và `Tests/ConvertReadinessTests.swift` (12 test: từng nhánh hỏng của
  engine/template/codesign, template chứa hai appex, cộng nhánh khỏe).
- Chưa kiểm bằng mắt trên app chạy thật sau thay đổi này: bố cục các trạng thái
  mới do Designer brief quy định, cần một lần chạy tay để xác nhận chiều cao ở
  `minHeight: 600`.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên. Mọi số dòng dưới đây là kết
quả thật của lệnh, không phải ước lượng.

```bash
# 1. Bước setup gồm những file nào (CertificateCreator dùng chung thư mục).
ls Sources/Features/Setup    # CertificateCreator.swift, SetupFlow.swift, SetupView.swift

# 2. Các mốc của SetupFlow.
grep -n "enum Step\|func startIfFreshInstall\|func start()\|func finish\|var steps\|func isDone\|func refreshNow\|func readDiskAccess" Sources/Features/Setup/SetupFlow.swift
# kỳ vọng: :13, :133, :143, :155, :181, :301, :233, :293
# (thứ tự in ra theo số dòng: 13, 133, 143, 155, 181, 233, 293, 301)

# 3. Caller ở App.swift: setup thay màn hình chính, chạy khi app appear.
grep -n "setup.isActive\|startIfFreshInstall" Sources/App.swift   # :638, :684, :696

# 4. start() đánh dấu storeButtonPromptSeen; UserModeView đọc cùng cờ.
grep -n "storeButtonPromptSeen" Sources/Features/Setup/SetupFlow.swift Sources/UserModeView.swift
# kỳ vọng: SetupFlow.swift:146 và UserModeView.swift:40

# 5. Chuỗi của bước mới có mặt trong bảng copy, và bảng sinh ra khớp JSON.
grep -n '"setup.step.engine.title"\|"setup.step.signing.title"\|"setup.step.signing.desc"' Resources/Localization/copy/copy-onboarding.json
# kỳ vọng: :352, :452, :462
grep -n '"setup.header.subtitle"' Resources/Localization/copy/copy.json   # :702
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (639 keys)"

# 6. Bước disk access chỉ hiện khi có trình duyệt Chromium.
grep -n "hasBrowsers" Sources/Features/Setup/SetupFlow.swift Sources/Features/ChromeImport/ChromeImportView.swift
# kỳ vọng: SetupFlow.swift:93, :116 và ChromeImportView.swift:15

# 7. Hằng số layout của template khớp HostTemplate.swift của engine.
grep -n "templateAppName\|templateVersionKey\|codesignPath\|static func check(" Sources/Conversion/ConvertReadiness.swift
# kỳ vọng: :69, :73, :76, :84, :90, :104, :138
grep -n "appFileName\|versionKey" Engine/Sources/EngineCore/HostTemplate.swift
# kỳ vọng: giá trị "HostTemplate.app" và "VDTemplateVersion" ở đó

# 8. Hai bộ test của màn hình này tồn tại và đủ số case.
grep -c "func test" Tests/SetupFlowTests.swift        # 14
grep -c "func test" Tests/ConvertReadinessTests.swift # 12

# 9. Chạy đúng hai bộ test đó (cần Xcode; app đang cài thì phải truyền bundle id testhost).
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' \
  -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/ConvertReadinessTests -only-testing:VibeduckTests/SetupFlowTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost
# kỳ vọng: "Executed 26 tests, with 0 failures" và "** TEST SUCCEEDED **"
```

Nếu bất kỳ lệnh nào ở mục 1–9 cho kết quả khác mô tả, tài liệu này đã lệch và phải
sửa trước khi dùng nó làm căn cứ.
