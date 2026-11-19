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

## C1. macOS-only, và cần Xcode đầy đủ

**Nội dung.** App chỉ chạy trên macOS. Một lần convert chỉ thành công khi máy có
Xcode đầy đủ (không phải Command Line Tools), vì bước build và ký `.appex` gọi
`xcodebuild` và `xcrun`.

**Lý do.** Sản phẩm đầu ra là một Safari Web Extension đã ký, nằm trong một `.app`
mà Safari đăng ký được. Việc đó chỉ làm được bằng toolchain của Apple.

**Bằng chứng.** Cho vế macOS-only: `project.yml:4-6` đặt deployment target macOS
13.5, và comment ngay trên nói vì sao — đó là minos của runtime Node đi kèm. Cho
vế Xcode: `Sources/Core/ToolchainProbe.swift` tồn tại để phát hiện toolchain
thiếu, và `Sources/Features/Main/MainCards.swift:210` (`FailedCard`) có nhánh
`vm.needsXcode` với `xcodeHeadlineKey` phân biệt ba trạng thái
(`notSelected`, `setupIncomplete`, `installIncomplete`) — tức app đã coi Xcode là
điều kiện tiên quyết, không phải tính năng phụ.

**Dấu hiệu vi phạm.** Có đề xuất "chạy được trên Linux/CI không cần Xcode", hoặc
một test giả lập bước build thay vì gọi toolchain thật.

---

## C2. Không bundle runtime ngoài

**Nội dung.** Bundle `.app` không được chứa Node, Python, Deno, Bun, hay bất kỳ
runtime thông dịch nào. Chỉ được dùng framework có sẵn của hệ điều hành.

**Lý do.** Đây là toàn bộ lý do tồn tại của engine mới. Hiện tại
`Resources/bin/node` nặng **284 MB** (`du -sh Resources/bin/node`), và DMG thành
phẩm khoảng **97 MiB** (`Agent-Duck-2.0.10-beta.dmg` = 101 670 827 byte). Mục
tiêu là DMG khoảng 25 MB.

**Bằng chứng.** `project.yml:156` có pre-build script `Fetch Node` tải node vào
`Resources/bin/node`; `project.yml:162` có `Fetch Engine` tải engine TypeScript.
`project.yml:132-133` bật `com.apple.security.cs.allow-jit` và
`com.apple.security.cs.allow-unsigned-executable-memory` — hai entitlement này
chỉ tồn tại để Node chạy được trong hardened runtime. Bỏ Node thì bỏ được cả hai.

**Ranh giới quan trọng.** JavaScriptCore là framework của hệ điều hành, không
phải runtime bundle. Dùng JSC để kiểm tra cú pháp là hợp lệ với C2. Nhúng một bản
JavaScriptCore tự build, hay nhúng acorn/quickjs/esbuild, là vi phạm.

**Dấu hiệu vi phạm.** `Resources/bin/` còn file thực thi nào khác ngoài script
`.sh`; `du -sh` của `.app` sau build vẫn > 40 MB; `project.yml` còn
`allow-jit`/`allow-unsigned-executable-memory`.

---

## C3. Clean-room: không copy một dòng code nào từ Viaduct

**Nội dung.** Engine mới viết lại từ đầu. Không copy mã, không dịch mã, không
"port" từng hàm từ Viaduct. Được phép đọc tài liệu công khai của Safari/WebKit và
đọc hành vi quan sát được của extension đầu ra.

**Lý do.** Viaduct phát hành dưới PolyForm Shield, cấm dùng để cạnh tranh. Agent
Duck là sản phẩm cạnh tranh trực tiếp. Copy code không chỉ là vấn đề license mà
còn là rủi ro pháp lý không thể sửa về sau.

**Bằng chứng.** `Sources/Core/EnginePin.swift:6` pin `version = "1.18.0"` và
`:9` pin SRI của release asset — engine hiện tại là **binary tải về**, không phải
source trong repo. Đó là lý do hợp pháp khiến việc bundle nó chấp nhận được, và
cũng là lý do engine mới phải viết lại chứ không fork.

**Dấu hiệu vi phạm.** Một file trong `Sources/` hoặc target engine mới có comment
kiểu "adapted from viaduct/…", hoặc tên hàm/struct trùng khớp lạ thường với
codebase Viaduct, hoặc có ai đó thêm Viaduct vào `Package.swift` như dependency.

---

## C4. App là Swift; engine là helper binary gọi qua subprocess

**Nội dung.** App giữ nguyên là Swift/SwiftUI. Engine mới là Swift native, đóng
gói thành **một helper binary riêng** trong `Contents/` của app bundle, và app
gọi nó qua subprocess. Engine **không** chạy in-process, không link thành
framework, không gọi qua XPC.

**Lý do.** Cách ly lỗi: engine crash hay hết bộ nhớ thì app vẫn sống và hiển thị
được report. Cách ly vòng đời: `CLILease` đã có sẵn mô hình một tiến trình tại
một thời điểm. Cách ly build: engine build được và test được độc lập.

**Bằng chứng.** `Sources/Conversion/ConversionPipeline.swift:7-12` định nghĩa
protocol `ConversionEngine` với `run(args:onLine:onExit:)` và `cancel()` —
hợp đồng này không giả định engine là gì, nên một binary mới cắm vào được mà
không sửa pipeline. `Sources/CLIRunner.swift` là implementation hiện tại.
`Sources/Core/CLILease.swift` giữ slot engine.

**Hệ quả bắt buộc.** `CLIRunner` và `Tests/ConversionPipelineTests.swift` được
giữ nguyên. Engine mới phải nói cùng ngôn ngữ với chúng, hoặc `CLIRunner` được
thay bằng một implementation khác của cùng protocol — nhưng protocol thì không
đổi.

**Dấu hiệu vi phạm.** Có ai đó đề xuất `import EngineCore` trong target app;
`ConversionPipeline` bị sửa để gọi thẳng hàm của engine; engine chạy trên main
thread.

---

## C5. Phải convert được extension thật, không chỉ extension tự chế

**Nội dung.** Tiêu chuẩn nghiệm thu là những extension người dùng thật sự cài:
Chrome Web Store, các extension phổ biến, extension có content script phức tạp.
Extension tự viết để test chỉ là bổ sung, không bao giờ là bằng chứng đủ.

**Lý do.** Giá trị của app nằm ở chỗ nó xử lý được thứ người khác viết. Một
corpus toàn extension tự chế sẽ xanh trong khi sản phẩm hỏng.

**Bằng chứng.** `Sources/Features/ChromeImport/BrowserExtensionScanner.swift` đọc
extension đã cài trong máy người dùng — tức app đã được thiết kế quanh extension
thật. `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:61` gọi
`--analyze --json` trên input thật trước khi convert.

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
miễn phí, chưa notarize, Gatekeeper sẽ chặn lần mở đầu. `project.yml:137` bật
`ENABLE_HARDENED_RUNTIME: YES`; `project.yml:127` đặt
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

**Bằng chứng.** Đây là ràng buộc mới, chưa có trong code hiện tại — và đó chính
là lý do phải viết ra. Trạng thái hiện tại là phản ví dụ: app suy ra kết quả bằng
cách **parse text tiếng Anh** (`Sources/ConvertPhase.swift:65-71` dò các chuỗi
`"Extracting "`, `"Loaded \""`, `"Staging clean"`, `"Building ("`;
`Sources/Core/ConversionRequest.swift:140-141` dò `"Installed → "`), và
`Sources/Conversion/ConversionPipeline.swift:162-167` nhận lỗi bằng tiền tố `✗`.
Không có cấu trúc nào ở đó đảm bảo một thay đổi được báo cáo.

**Dấu hiệu vi phạm.** Một transform chạy mà `transforms[]` trong report rỗng;
một file bị sửa mà không xuất hiện trong `files[]` của bất kỳ mục nào.

Chi tiết đầy đủ: [specs/report-format.md](specs/report-format.md).

---

## Cách kiểm chứng tài liệu này còn đúng

Chạy từ gốc repo. Mỗi lệnh ứng với một ràng buộc; lệnh nào ra kết quả khác mô tả
thì tài liệu đã lỗi thời.

```bash
# C1 — Xcode là điều kiện tiên quyết, không phải tuỳ chọn
grep -n "needsXcode\|xcodeHeadlineKey" Sources/Features/Main/MainCards.swift

# C2 — không còn runtime ngoài trong bundle
ls Resources/bin/            # chỉ được có *.sh
du -sh Resources/bin/node    # nếu còn file này, C2 đang bị vi phạm
grep -n "allow-jit\|allow-unsigned-executable-memory" project.yml

# C3 — engine là binary tải về, không phải source fork
grep -n "version\|integrity" Sources/Core/EnginePin.swift
git ls-files Resources/engine | wc -l        # phải là 0: engine không nằm trong repo
git check-ignore -v Resources/engine/        # phải khớp .gitignore
grep -rn "viaduct" Package.swift Engine/Package.swift 2>/dev/null   # phải rỗng: không có dependency

# C4 — hợp đồng engine vẫn là protocol, không phải import
grep -n "protocol ConversionEngine" Sources/Conversion/ConversionPipeline.swift
grep -rn "import EngineCore\|import ViaductEngine" Sources/   # phải rỗng

# C6 — chưa notarize
grep -n "ENABLE_HARDENED_RUNTIME" project.yml
grep -rn "notariz" README.md AGENTS.md docs/

# C8 — project sinh ra không bị sửa tay
git status --porcelain Vibeduck.xcodeproj Info.plist   # phải rỗng

# C9 — chiều phụ thuộc
grep -rn "import SwiftUI" Sources/Core Sources/Conversion   # phải rỗng
grep -rn "ConverterViewModel" Sources/Core Sources/Conversion  # phải rỗng

# C10 — report có mặt trong luồng chạy
bash scripts/test.sh   # phải xanh, gồm ConversionPipelineTests
```

**C3 không kiểm được bằng grep.** Bốn lệnh trên chứng minh được engine là binary
tải về chứ không phải source trong repo, và không có dependency Viaduct. Chúng
**không** chứng minh được "không copy một dòng code nào" — code bị copy sẽ không
chứa chữ "viaduct". Một lệnh grep cho chữ đó chỉ bắt được định danh cũ hợp pháp
(bundle id `com.viaduct.`, tên CLI `$ viaduct`, khoá storage `__c2s|viaduct`), tức
là báo động giả, và danh sách loại trừ sẽ dài mãi mà không bao giờ đủ.

Cơ chế thật của C3 là quy trình review ở
[adr/0005-license-path.md](adr/0005-license-path.md) §Quy trình clean-room: người
viết engine không mở source Viaduct, và mỗi bản ghi quirk ghi lại nguồn của nó.
Kiểm chứng là đọc bản ghi đó, không phải chạy grep.

Với C5 và C10, kiểm chứng bằng test chứ không bằng grep: xem mục cuối của
[risk-register.md](risk-register.md) và
[specs/report-format.md](specs/report-format.md).
