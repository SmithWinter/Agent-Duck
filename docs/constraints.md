# Ràng buộc

Tài liệu này ghi lại những ràng buộc **không thể thay đổi** của dự án. Mục đích
không phải thuyết phục ai, mà để lần sau không phải tranh luận lại: nếu một đề
xuất vi phạm một mục ở đây, đề xuất đó sai, không phải ràng buộc sai.

Mỗi ràng buộc có bốn phần: nội dung, lý do, bằng chứng trong repo, và dấu hiệu
cho thấy nó đã bị vi phạm.

Rủi ro đi kèm từng ràng buộc nằm ở [risk-register.md](risk-register.md). Định
dạng report mà ràng buộc C10 nói tới nằm ở
[specs/report-format.md](specs/report-format.md).

---

## C1. macOS-only; convert không cần Xcode

**Nội dung.** App chỉ chạy trên macOS. Convert không cần Xcode — `codesign` có
sẵn trong macOS. Xcode chỉ cần một lần ở setup để tạo chứng chỉ Apple Development
cho người dùng ký paid; người dùng ad-hoc không cần Xcode.

**Lý do.** Wrapper app/appex mà `xcodebuild` từng build mỗi lần convert là một
stub **bất biến**: hai lần convert cách nhau một tháng cho ra cùng một Mach-O
UUID, còn mọi thứ phụ thuộc extension (bundle id, tên, icon, resources) đều là dữ
liệu trong `Info.plist` và file. Build lại nó mỗi lần vừa tốn 11–22 giây, vừa là
nguồn rỉ Launch Services record trỏ vào build tree đã chết — cơ chế bị nghi gây
bug `notRegistered`. Vì vậy app ship một **template dựng sẵn** và một lần convert
chỉ còn: lắp template, ghi hai `Info.plist`, dựng `.icns`, `codesign`, install,
register. Quyết định đầy đủ ở [adr/0007-template-packaging.md](adr/0007-template-packaging.md).
Bằng chứng sống của phase 1: cùng một `.crx` thật, route template **1,25 s** so
với route xcodebuild **21,6 s**; batch 10 extension **thật lấy ngẫu nhiên từ
Chrome Web Store** 10/10 PASS (run `.build/batch-test/20261211-223526/`,
`summary.tsv`); stub trong app lắp ra có Mach-O UUID trùng template
(`FF7BFF83…`/`F57A45F3…` app, `328BD840…`/`C7B99C76…` appex) — tức là copy, không
phải build lại.

**Bằng chứng.** Trong repo: `HostTemplate/` là project XcodeGen đóng băng đúng
stub packager sinh ra hôm nay (universal, hardened runtime, `VDTemplateVersion`);
`project.yml` build nó một lần và stage vào `Resources/engine/host-template/` cạnh
engine binary; `Engine/Sources/EngineCore/HostTemplate.swift` là toàn bộ phần lắp
— file đó không gọi `xcodebuild` hay `xcrun` (tên chỉ xuất hiện trong comment so
sánh với route xcode); route cũ vẫn còn sau cờ
`--packaging xcode` (`Engine/Sources/EngineCore/Packaging.swift`, `runXcode`).
Phía app: `Sources/ConverterViewModel.swift` (`beginConversion`) ghi lại trạng
thái Xcode nhưng không chặn convert; `Sources/ConverterViewModel+Xcode.swift`
(`xcodeHeadlineKey`, đọc bởi `Sources/Features/Main/MainCards.swift`) là thẻ nói
Xcode chỉ cần cho chứng chỉ. Cho vế macOS-only:
`project.yml` (`options.deploymentTarget`) đặt macOS 15.0 — quyết định sản phẩm
ngày 2026-12-04, nâng từ 14.5 (nâng từ 13.5 ngày 2026-11-30 để khớp sàn Xcode 16
của R-05; Mac Intel vẫn chạy native ở 15–26), comment ngay trên
`deploymentTarget` ghi lý do này
([architecture/migration.md](architecture/migration.md) §13).

**Dấu hiệu vi phạm.** Một đề xuất đòi cài Xcode (hay Command Line Tools) để
convert; route template quay lại gọi `xcodebuild`/`xcrun`/packager; hoặc một
thay đổi packaging/registration được coi là xong mà không có batch-test store
(C11).

---

## C2. Không bundle runtime ngoài

**Nội dung.** Bundle `.app` không được chứa Node, Python, Deno, Bun, hay bất kỳ
runtime thông dịch nào. Chỉ được dùng framework có sẵn của hệ điều hành.

**Lý do.** Đây là toàn bộ lý do tồn tại của engine mới. Trước khi đổi engine,
`Resources/bin/node` nặng **284 MB** và DMG thành phẩm khoảng **97 MiB**
(bản mới nhất, `Agent-Duck-2.0.11-beta.dmg`, = 101 814 518 byte). Engine native thay vào đó là
một binary **1 591 200 byte**. Ngân sách DMG khoảng 25 MB vẫn là ngân sách chưa
đo lại — chưa có bản phát hành nào sau khi đổi engine.

**Bằng chứng.** Ràng buộc này **đang được giữ**. `Resources/bin/` không còn trong
repo, cùng hai script `fetch-node.sh` và `fetch-engine.sh`. `project.yml:155-187`
là bước build duy nhất: `swift build` package `Engine/` cả hai arch, `install -m
755` binary vào `Resources/engine/vibeduck-engine`, ký ad-hoc. `.gitignore:9-10`
ignore `Resources/engine/`, nên không có runtime nào vào history. Và
`Vibeduck.entitlements` chỉ còn `app-sandbox: false` cộng `network.client: true`:
hai entitlement `com.apple.security.cs.allow-jit` và
`com.apple.security.cs.allow-unsigned-executable-memory` — thứ chỉ tồn tại để
Node chạy được trong hardened runtime — đã bị xoá khỏi cả file lẫn
`project.yml:130-131`.

**Ranh giới quan trọng.** JavaScriptCore là framework của hệ điều hành, không
phải runtime bundle. Dùng JSC để kiểm tra cú pháp là hợp lệ với C2. Nhúng một bản
JavaScriptCore tự build, hay nhúng acorn/quickjs/esbuild, là vi phạm.

**Dấu hiệu vi phạm.** `Resources/bin/` xuất hiện lại; `.app` sau build vượt 40 MB
vì có runtime quay lại; `project.yml` hoặc `Vibeduck.entitlements` có lại
`allow-jit`/`allow-unsigned-executable-memory`; một target SwiftPM mới kéo theo
dependency binary không viết trong repo.

---

## C3. Clean-room: không copy một dòng code nào từ Viaduct

**Nội dung.** Engine mới viết lại từ đầu. Không copy mã, không dịch mã, không
"port" từng hàm từ Viaduct. Được phép đọc tài liệu công khai của Safari/WebKit và
đọc hành vi quan sát được của extension đầu ra.

**Lý do.** Viaduct phát hành dưới PolyForm Shield, cấm dùng để cạnh tranh. Agent
Duck là sản phẩm cạnh tranh trực tiếp. Copy code không chỉ là vấn đề license mà
còn là rủi ro pháp lý không thể sửa về sau.

**Bằng chứng.** `Engine/` là source viết trong repo này, nên không còn chuyện
"engine là binary tải về" để dẫn ra như trước — `Sources/Core/EnginePin.swift`,
thứ pin version và SRI của release asset, đã bị xoá cùng engine cũ. Cái thay thế
là hai thứ đọc được: `git log -- Engine/` cho thấy từng bước viết mới, và mỗi bản
ghi quirk trong `Engine/Sources/EngineQuirks/Registry.swift` mang `evidence` (nguồn
quan sát được), `discoveredBy` và `confidence`. Bản ghi `inferred` nói thẳng là
suy đoán thay vì bịa một tên extension.

**Dấu hiệu vi phạm.** Một file trong `Sources/` hoặc `Engine/` có comment kiểu
"adapted from viaduct/…"; tên hàm/struct trùng khớp lạ thường với codebase
Viaduct; có ai đó thêm Viaduct vào `Engine/Package.swift` như dependency; hoặc ai
đó chép `dist/cli.js` vào repo để tham chiếu — engine cũ không còn trong bundle,
nên một bản copy trong repo là vi phạm nặng hơn trước, không nhẹ hơn.

---

## C4. App là Swift; engine là helper binary gọi qua subprocess

**Nội dung.** App giữ nguyên là Swift/SwiftUI. Engine mới là Swift native, đóng
gói thành **một helper binary riêng** trong `Contents/` của app bundle, và app
gọi nó qua subprocess. Engine **không** chạy in-process, không link thành
framework, không gọi qua XPC.

**Lý do.** Cách ly lỗi: engine crash hay hết bộ nhớ thì app vẫn sống và hiển thị
được report. Cách ly vòng đời: `CLILease` đã có sẵn mô hình một tiến trình tại
một thời điểm. Cách ly build: engine build được và test được độc lập.

**Bằng chứng.** `Sources/Conversion/ConversionPipeline.swift:9-14` định nghĩa
protocol `ConversionEngine` với `run(args:onLine:onExit:)` và `cancel()` —
hợp đồng này không giả định engine là gì, nên engine native cắm vào mà không phải
sửa pipeline. `Sources/Conversion/NativeEngine.swift:15` là implementation duy
nhất: nó spawn `Contents/Resources/engine/vibeduck-engine`, đặt lại PATH, và thêm
`--contract-version` vào argv. `Sources/Core/CLILease.swift:81` giữ slot engine.

**Hệ quả bắt buộc.** Protocol `ConversionEngine` và
`Tests/ConversionPipelineTests.swift` (mười test) được giữ nguyên. `CLIRunner`
**không còn** conform protocol đó: nó chỉ giữ resolver node (trả `nil` trong
bundle), `RunError.cliNotFound` cho fixture prose, và nửa Xcode đang sống —
`Sources/CLIRunner.swift:4-20` ghi rõ điều này kèm câu "do not add a caller".
Việc dọn nốt phần legacy là phần còn lại của Giai đoạn F. Dọn được nó mà mười test
ranh giới vẫn xanh là phép thử đúng của ràng buộc này.

**Dấu hiệu vi phạm.** Có ai đó đề xuất `import EngineCore` trong target app;
`ConversionPipeline` bị sửa để gọi thẳng hàm của engine; engine chạy trên main
thread; hoặc engine được gọi bằng một đường thứ hai ngoài protocol (XPC, dylib,
`dlopen`).

---

## C5. Phải convert được extension thật, không chỉ extension tự chế

**Nội dung.** Tiêu chuẩn nghiệm thu là những extension người dùng thật sự cài:
Chrome Web Store, các extension phổ biến, extension có content script phức tạp.
Extension tự viết để test chỉ là bổ sung, không bao giờ là bằng chứng đủ.

**Lý do.** Giá trị của app nằm ở chỗ nó xử lý được thứ người khác viết. Một
corpus toàn extension tự chế sẽ xanh trong khi sản phẩm hỏng.

**Bằng chứng.** `Sources/Features/ChromeImport/BrowserExtensionScanner.swift` đọc
extension đã cài trong máy người dùng — tức app đã được thiết kế quanh extension
thật. Đường phân tích trước khi convert hôm nay trả `nil` **có chủ ý**:
`CompatibilityCheck.run` ghi rõ trong comment rằng engine cũ không còn trong
bundle và engine native chưa có analyzer
(`Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:44-55`). Một lời
từ chối vẫn tới được người dùng qua log và report của chính phiên. Việc thay nó
bằng analyzer của engine native là một lỗ hổng đã biết của Giai đoạn F, không
phải lý do hạ chuẩn nghiệm thu: corpus extension thật phải nằm ngoài repo, có
manifest ghim phiên bản.

**Dấu hiệu vi phạm.** Corpus test chỉ gồm thư mục trong `Tests/Fixtures/` do nhóm
tự tạo; không có extension nào tải từ store; tỉ lệ convert thành công trên
extension thật không được đo.

---

## C6. App chưa notarize

**Nội dung.** App bật hardened runtime nhưng **chưa được Apple notarize**. Mọi
tài liệu, thông điệp UI và văn bản marketing phải nói đúng như vậy. Không được
viết hay ngụ ý rằng app đã được Apple xác nhận, đã qua kiểm duyệt, hay "an toàn
vì Apple đã kiểm tra".

**Lý do.** Nói sai điều này là nói sai về bảo mật, và người dùng sẽ gặp Gatekeeper
chặn ở lần mở đầu tiên — đúng như tài liệu đã cảnh báo.

**Bằng chứng.** `AGENTS.md:60` ghi rõ: "App bật hardened runtime nhưng **chưa
notarize**. Đừng viết trong tài liệu rằng app đã được Apple xác nhận."
`README.md:66` nói cùng điều với người dùng: ký bằng chứng chỉ Apple Development
miễn phí, chưa notarize, Gatekeeper sẽ chặn lần mở đầu. `project.yml:131` bật
`ENABLE_HARDENED_RUNTIME: YES`; `project.yml:126` đặt
`com.apple.security.app-sandbox: false`.

**Dấu hiệu vi phạm.** Bất kỳ câu nào chứa "notarized", "Apple đã xác nhận",
"đã qua kiểm duyệt", "verified by Apple" khi nói về bản phát hành hiện tại.

---

## C7. Repo đang private; `plans/` chứa đường dẫn tuyệt đối

**Nội dung.** Repo nguồn là private. `plans/` được track và chứa đường dẫn tuyệt
đối của máy người viết (ví dụ `/Users/<tên>/…`). Trước khi chuyển repo sang
public phải rà `plans/reports/`.

**Lý do.** Đường dẫn tuyệt đối mang tên tài khoản macOS và cấu trúc thư mục cá
nhân. Đó là rò rỉ thông tin nhận dạng, không phải chi tiết vô hại.

**Bằng chứng.** `AGENTS.md:58-59`. `Sources/Features/Health/LogRedactor.swift`
tồn tại chính vì lý do này: nó thay mọi đường dẫn tuyệt đối bằng `<path>` và tên
tài khoản bằng `<user>` trước khi log rời máy
(`Sources/Features/Health/DiagnosticsExport.swift:30`).

**Dấu hiệu vi phạm.** Một tài liệu trong `docs/` chứa `/Users/…`; một file mới
trong `plans/` chứa đường dẫn tuyệt đối mà không có ghi chú; repo được đổi sang
public mà chưa rà.

---

## C8. XcodeGen sở hữu project; không sửa file sinh ra

**Nội dung.** Không sửa `Vibeduck.xcodeproj` và không sửa `Info.plist`. Cả hai bị
`xcodegen generate` ghi đè. Mọi thay đổi cấu hình đi qua `project.yml`.

**Lý do.** Sửa file sinh ra nghĩa là thay đổi biến mất ở lần generate kế tiếp,
thường là ngay trước release.

**Bằng chứng.** `AGENTS.md:4-5`. `project.yml` chứa cả `INFOPLIST_KEY_*` lẫn
`entitlements.properties`, tức mọi thứ thường nằm trong `Info.plist` đều đã được
chuyển vào đây.

**Hệ quả cho engine mới.** Thêm helper binary vào bundle, thêm entitlement, đổi
`PRODUCT_NAME` — tất cả đều là sửa `project.yml`. Không có ngoại lệ.

**Dấu hiệu vi phạm.** `git status` cho thấy `Vibeduck.xcodeproj/` hoặc
`Info.plist` bị sửa mà `project.yml` không đổi.

---

## C9. Bốn tầng, một chiều

**Nội dung.** `Features → Conversion → Core → (không phụ thuộc gì)`. Một chiều,
không vòng. `Core/` và `Conversion/` không được tham chiếu type của `Features/`.

**Lý do.** Đây là thứ giữ cho engine và pipeline test được mà không cần UI.

**Bằng chứng.** `AGENTS.md:7-14`. `Sources/Conversion/ConversionPipeline.swift`
giữ đúng giao kèo: nó phát ra `Event` và không giữ UI state — comment ở dòng 26
nói chính xác điều đó.

**Dấu hiệu vi phạm.** `Sources/Core/` hoặc `Sources/Conversion/` có `import
SwiftUI` hoặc tham chiếu `ConverterViewModel`.

---

## C10. Report không bao giờ được im lặng

**Nội dung.** Mọi thay đổi engine thực hiện lên extension, và mọi degradation nó
gây ra, phải xuất hiện trong report. Không có đường code nào được phép sửa file
mà không ghi lại.

**Lý do.** Người dùng đang tin một công cụ sửa code của người khác. Im lặng về
một thay đổi là dối trá về bản chất, kể cả khi thay đổi đó đúng.

**Bằng chứng.** Engine native báo cáo bằng cấu trúc, không bằng câu chữ: mỗi thay
đổi là một event `transform` có `id`, `status`, `diffBytes`, `budgetBytes`, và
mọi event của phiên đi vào report ở `Engine/Sources/EngineCore/ReportStage.swift`.
`VerifyReportTests.testResultCountsMatchTheEventsOnTheWire` khoá điều kiện "hai
nguồn đếm phải khớp"; `ReportTests.testEveryDegradationStatesWhatTheUserWillSee`
khoá điều kiện "degradation nào cũng nói người dùng mất gì". Phần parse text tiếng
Anh vẫn còn (`Sources/ConvertPhase.swift:65-73`,
`Sources/Conversion/ConversionPipeline.swift:191-199`) nhưng chỉ trên nhánh prose
của `CLIRunner`, thứ engine native không đi qua — nó là code chết phải xoá, không
phải cơ chế báo cáo.

**Dấu hiệu vi phạm.** Một transform chạy mà `transforms[]` trong report rỗng;
một file bị sửa mà không xuất hiện trong `files[]` của bất kỳ mục nào.

Chi tiết đầy đủ: [specs/report-format.md](specs/report-format.md).

---

## C11. Kiểm chứng bằng extension thật lấy ngẫu nhiên từ Chrome Web Store

**Nội dung.** Mọi thay đổi đụng tới đầu ra convert — transform, packaging,
ký, install, register — phải được kiểm chứng end-to-end bằng extension thật
lấy **ngẫu nhiên** từ Chrome Web Store qua `scripts/batch-test.sh` trước khi
coi như xong. Fixture tự chế chỉ đủ cho unit test; kết quả trên fixture không
bao giờ là bằng chứng cho một thay đổi như vậy. Chọn đích hand-picked (`--ids`)
chỉ hợp lệ để tái kiểm một regression đã biết, không phải để chứng minh một
thay đổi mới.

**Lý do.** Fixture do chính pipeline viết ra lặp lại đúng các giả định của
pipeline: bug do giả định sai thì fixture không bao giờ bắt được. Hai lỗi thật
tốn nhất gần đây — registration biến mất sau convert và LS garbage record từ
build tree — đều chỉ tái hiện trên extension thật trên máy thật, và batch-test
lấy mẫu store là instrument đã bắt được chúng.

**Bằng chứng.** `scripts/batch-test.sh` mặc định `FROM_STORE=1`: quét các
trang listing của Chrome Web Store, gom id thật, random đúng N với seed tái
hiện được, tải từng `.crx` về rồi convert. `--local` chỉ là công tắc về hành vi
cũ đọc profile Chrome. Quyết định của maintainer ngày 2026-12-11 khi duyệt
phase 1 của [ADR-0007](adr/0007-template-packaging.md), ghi kèm yêu cầu
"extension thật, không hàng tự chế".

**Dấu hiệu vi phạm.** Một wave chấm xong cho thay đổi packaging/signing/
registration mà report không có batch-test run mới lấy mẫu store; hoặc một
test end-to-end tự chế archive thay vì qua store.

---

## Cách kiểm chứng tài liệu này còn đúng

Chạy từ gốc repo. Mỗi lệnh ứng với một ràng buộc; lệnh nào ra kết quả khác mô tả
thì tài liệu đã lỗi thời.

```bash
# C1 — convert không cần Xcode: route mặc định là template dựng sẵn
grep -n "packaging: invocation.packaging ??" Engine/Sources/EngineCLI/Runner.swift   # ?? .template
grep -n "packaging: PackagingMode = .template" Engine/Sources/EngineCore/Packaging.swift
grep -n "xcodebuild\|xcrun" Engine/Sources/EngineCore/HostTemplate.swift | grep -v "//"   # rỗng: nhánh lắp không build (tên chỉ xuất hiện trong comment so sánh với route cũ)
ls Resources/engine/host-template/HostTemplate.app/Contents/Info.plist      # template đã stage
grep -n "guard snapshot.xcode == .ready" Sources/ConverterViewModel.swift   # rỗng: không chặn convert

# C2 — không còn runtime ngoài trong bundle
ls Resources/bin             # "No such file or directory"
grep -rn "fetch-node\|fetch-engine\|Resources/bin" project.yml .gitignore scripts/   # rỗng
grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml Vibeduck.entitlements  # rỗng
lipo -archs Resources/engine/vibeduck-engine        # x86_64 arm64
# Bản trong Resources/engine là bản build gần nhất: release ~1,6 MB, debug ~4 MB.
# Đo bản release bằng đường dẫn build, đừng đo bản copy:
du -h "$(swift build --package-path Engine -c release --arch arm64 --arch x86_64 --show-bin-path)/vibeduck-engine"   # 1,5M

# C3 — engine là source viết mới trong repo, không phải bản chép
git log --oneline -- Engine/ | head -5
grep -rn "viaduct" Engine/Package.swift             # rỗng: không có dependency
grep -rc "discoveredBy\|evidence" Engine/Sources/EngineQuirks/Registry.swift   # > 0

# C4 — hợp đồng engine vẫn là protocol, không phải import
grep -n "protocol ConversionEngine" Sources/Conversion/ConversionPipeline.swift
grep -rn "engine: ConversionEngine = " Sources/     # kỳ vọng: hai dòng NativeEngine()
grep -rn "import EngineCore\|import ViaductEngine" Sources/   # phải rỗng

# C5 — đường phân tích trước khi convert; hôm nay nó trả nil có chủ ý, kèm lý do
grep -n "static func run(path" -A 4 Sources/Features/CompatibilityCheck/CompatibilityCheck.swift

# C6 — chưa notarize
grep -n "ENABLE_HARDENED_RUNTIME" project.yml
grep -rn "notariz" README.md AGENTS.md docs/

# C8 — project sinh ra không bị sửa tay. Đỏ ở đây chỉ là vi phạm khi project.yml
# KHÔNG đổi; XcodeGen sinh lại pbxproj sau khi thêm file là kết quả, không phải
# nguyên nhân. Hôm nay nó đỏ vì nhánh này đã thêm file qua project.yml.
git status --porcelain Vibeduck.xcodeproj Info.plist
git diff --stat project.yml

# C9 — chiều phụ thuộc
grep -rn "import SwiftUI" Sources/Core Sources/Conversion   # phải rỗng
grep -rn "ConverterViewModel" Sources/Core Sources/Conversion  # phải rỗng

# C10 — report có mặt trong luồng chạy
swift test --package-path Engine --filter VerifyReportTests
grep -n "ReportStage" Engine/Sources/EngineCore/Pipeline.swift

# C11 — instrument lấy mẫu store thật vẫn là mặc định của batch-test
grep -n "FROM_STORE=1" scripts/batch-test.sh
grep -n "chromewebstore.google.com" scripts/batch-test.sh
```

**C3 không kiểm được bằng grep.** Lệnh ở trên chứng minh `Engine/` là source viết
trong repo này và không kéo Viaduct vào như dependency. Chúng **không** chứng minh
được "không copy một dòng code nào" — code bị copy sẽ không chứa chữ "viaduct".
Một lệnh grep cho chữ đó chỉ bắt được định danh cũ hợp pháp (bundle id
`com.viaduct.`, tên CLI `$ viaduct`, khoá storage `__c2s|viaduct`), tức là báo
động giả, và danh sách loại trừ sẽ dài mãi mà không bao giờ đủ.

Cơ chế thật của C3 là quy trình review ở
[adr/0005-license-path.md](adr/0005-license-path.md) §Quy trình clean-room: người
viết engine không mở source Viaduct, và mỗi bản ghi quirk ghi lại nguồn của nó.
Kiểm chứng là đọc bản ghi đó, không phải chạy grep.

Với C5 và C10, kiểm chứng bằng test chứ không bằng grep: xem mục cuối của
[risk-register.md](risk-register.md) và
[specs/report-format.md](specs/report-format.md).
