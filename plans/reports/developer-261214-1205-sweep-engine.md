# Wave 13 — rà soát engine: `Engine/`, `Extension/`, `HostTemplate/`

- Ngày: 2026-12-14 12:05 (Asia/Saigon), branch `main` @ `c429c48f`
- Vai trò: Developer REVIEW-ONLY. Không sửa file nào trong repo, không commit, không chạy lệnh git ghi.
- Phạm vi: 66 file Swift của `Engine/` (~19,8k dòng), `Extension/` (`SafariWebExtensionHandler.swift`, `background.js`, `content.js`, `manifest.json`, `_locales`), `HostTemplate/` (host app template + project.yml).
- Kết luận ngắn: **khu vực này sạch ở các đường nguy hiểm nhất** — giải nén zip/crx, gọi tool hệ thống, drain pipe, kiểm exit code, clean-room. Ba finding còn lại đều là lỗi thật nhưng biên: một đường dẫn thoát khỏi cây staging qua `manifest.icons`, một parse-check mù sau byte NUL, và một vòng lặp MutationObserver trong content script của extension.

## FINDINGS

| id | mức | file:line | hành vi sai | test pin nên thêm |
|---|---|---|---|---|
| E1 | P2 | `Engine/Sources/EngineCore/HostTemplate.swift:503-511` (đọc), `:486-492` (copy), `:464-478` (sips); nguồn path: `Engine/Sources/EngineManifest/Manifest.swift:137` → `Engine/Sources/EngineCore/Packaging.swift:649` | `manifest.json` điều khiển được đường dẫn icon, nên engine đọc và copy một file **ngoài** cây extension vào `.app` đã build | `HostTemplateTests`: `icons: {"128": "../ngoài.png"}` phải không dùng icon và không gọi `sips` |
| E2 | P3 | `Engine/Sources/EngineCore/ParseCheck.swift:56-72` (dùng `withCString` ở `:63`), người tiêu thụ `Engine/Sources/EngineCore/TransformRunner.swift:81-99` | Parse-check trả `ok` cho file có lỗi cú pháp **sau byte NUL** → post-condition `parseCheck` báo pass giả | `ParseCheck.check(Array("var a=1;\u{0}))".utf8), .javascript)` không được là `.ok` |
| E3 | P3 | `Extension/Resources/content.js:508-556` (ghi `textContent` ở `:550`, `:552`), vòng lặp ở `:389-394`, `:335-352`, `:421-457` | Thẻ tiến trình tự làm bẩn DOM mỗi lần `apply()`, observer bắt lại, `apply()` chạy tiếp: trang store bị repaint liên tục suốt thời gian convert | Chưa có harness JS trong repo; nếu thêm, pin "apply() hai lần liên tiếp không sinh mutation record nào cho thẻ" |

### E1 — `manifest.icons` thoát khỏi cây staging (P2)

**Luồng gọi.** `Pipeline.run` → `Manifest.load` (`Manifest.swift:137`, `icons: document["icons"]?.stringMap`, giá trị là chuỗi thô từ file của người lạ) → `ExtensionModel` → `Pipeline` gọi `PackagingStage.run` → `runTemplate` truyền `icons: model.manifest.icons` (`Packaging.swift:649`) vào `HostTemplate.Assembly` → `HostTemplate.assemble` → `buildIcon` (`HostTemplate.swift:431`) → `largestIcon` (`:503-511`):

```swift
let url = assembly.root.appendingPathComponent(path)   // path đến từ manifest
guard FileManager.default.fileExists(atPath: url.path) else { return nil }
```

`URL.appendingPathComponent` **không** chuẩn hoá `..`; `FileManager` giải `..` ở syscall, nên `"../x.png"` trỏ ra ngoài `assembly.root`. Tôi đã đo lại bằng Swift (không đụng repo): `root.appendingPathComponent("../outside-secret.txt")` → `.../extension/../outside-secret.txt`, `fileExists == true`.

**Hậu quả.** File ngoài cây extension (bất kỳ ảnh nào người dùng đọc được) được `sips` đọc (`:464-478`) rồi `copyItem` thành `Contents/Resources/Icon.png` của app đã build (`:486-492`), và trang welcome hiển thị nó qua `<img src="../Icon.png">`. Không có leo thang đặc quyền, không có đường exfil tự động (artifact nằm trên máy người dùng), nên đây là P2 chứ không phải P1 — nhưng biên "input ngoài không được đọc ra ngoài cây staging" đang bị hở đúng ở chỗ khác biệt với phần còn lại của engine: `ZipArchive.normalise` từ chối `..` trước khi ghi, còn đường icon thì không.

**Cách sửa đề xuất.** Chuẩn hoá và kiểm tại `largestIcon`: `standardizedFileURL.path` phải có tiền tố `assembly.root.standardizedFileURL.path + "/"`, nếu không thì trả `nil` (đi luôn vào nhánh `skip(...)` đã có, tức chỉ mất icon chứ không hỏng convert). Nên dùng chung một helper với `ReferencedPaths.normalise`/`Emit.checkReferencedPaths` để cổng emit và chỗ đọc icon không định nghĩa "đường dẫn hợp lệ" theo hai kiểu.

**Lưu ý C11.** Đây là thay đổi đụng đầu ra packaging của route template → sau khi fix phải chạy `scripts/batch-test.sh` lấy mẫu store thật, không chỉ unit test.

### E2 — parse-check mù sau byte NUL (P3)

**Luồng gọi.** `Pipeline.runTransforms` → `TransformRunner.run` → `ParseCheck.check(output.bytes, language:)` (`TransformRunner.swift:81`) → `checkScript` (`ParseCheck.swift:56-72`):

```swift
let parsed = source.withCString { cString in
    guard let script = JSStringCreateWithUTF8CString(cString) ...
    return JSCheckScriptSyntax(context, script, nil, 0, &exception)
}
```

`JSStringCreateWithUTF8CString` dừng ở NUL đầu tiên, nên chỉ **tiền tố** trước NUL được parse. Tôi đã đo: `JSCheckScriptSyntax` với `"var a = 1;\u{0}))"` trả **true**, còn `"var a = 1; )))"` trả false.

**Hậu quả.** File JS có một byte NUL (hợp lệ trong string literal, cũng có thể nằm trong comment của bundle minified) làm parse-check báo `ok` sau khi transform đã sửa byte phía sau NUL. `TransformRunner` tin kết quả đó, `Ledger` ghi `postConditions.parseCheck: .pass`, report nói "đã kiểm" — đúng loại "nuốt lỗi che mất thất bại" mà C10 nhắm tới. Không có false success trên đường convert (CRC/parse khác không liên quan) nhưng post-condition thứ hai của hợp đồng transform đang nói dối.

**Cách sửa đề xuất.** Trong `checkScript`, từ chối nguồn chứa `0x00` bằng `.failed(offset: <vị trí NUL>, message: "source contains a NUL byte")` — fail-closed, không cần API khác. Nếu muốn vẫn kiểm được, dùng `JSStringCreateWithCharacters` với buffer `UniChar` đếm theo độ dài thay vì chuỗi C kết thúc NUL.

### E3 — content script tự kích lại observer khi đang hiện thẻ tiến trình (P3)

**Luồng gọi.** `content.js:451-457` giữ `MutationObserver` sống cho `childList`/`characterData`/`subtree`; `onMutation` (`:421`) → `queueApply` (`:399`) → `apply()` (`:389-394`) → `enableInstallButton()` (`:335`) → khi đang convert: `renderProgress(btn)` (`:350`) → `:550`/`:552` gán `textContent` **mỗi lần gọi** → gán `textContent` thay toàn bộ node con ⇒ sinh mutation `childList` ⇒ observer chạy lại ⇒ `apply()`. Vòng này chỉ dừng khi thẻ tiến trình bị đóng (`dismissProgress`), tức suốt thời gian convert, có thể tới 20 phút (`:672` nhánh `stillWorking`).

**Hậu quả.** Trang Chrome Web Store bị repaint ~10–60 lần/giây trong lúc convert; mỗi vòng còn quét toàn bộ `button, [role="button"], a` của trang (`storeInstallButton`, `enableInstallButton`, `removeChromePromos`). Tốn CPU/pin và làm trang giật khi người dùng đang nhìn. Không mất dữ liệu, không ảnh hưởng engine.

**Cách sửa đề xuất.** Ghi có điều kiện, đúng kiểu guard `dataset.vdMode` mà `paintInjected` (`:172-183`) đã dùng cho nút inject: `if (el.textContent !== value) el.textContent = value;` cho `.vd-title`, `.vd-sub`, và `sub.title`. Chú thích tại `paintInjected` đã mô tả chính cái bẫy này; `renderProgress` chưa áp dụng.

## DEFERRED / NON-ISSUES

- **Giải nén `.crx`/`.zip` (path traversal, symlink, zip bomb): sạch.** `ZipArchive.normalise` (`Zip.swift:186-215`) từ chối `..`, đường dẫn tuyệt đối, ổ đĩa Windows; `Archive.validate` cộng `uncompressedSize` và chặn trước khi ghi byte nào; `copyTree` kiểm lại `isSymbolicLink`/`isRegularFile` tại thời điểm đọc và tự đếm byte đã ghi. Đã có pin: `ArchiveTests.swift:171`, `:181`, `:189`, `:200`, `:314`. `Inflate.raw` cấp `expectedSize + 1` nên stream nở quá khai báo bị phát hiện (không có decompression bomb ẩn).
- **Argument injection vào tool hệ thống: sạch.** Không có shell ở đâu; `Subprocess.runProcess` dùng `posix_spawn` với `argv` rời, `PATH` ghim `safePATH`, `CLOEXEC_DEFAULT`, stdin `/dev/null`. Mọi giá trị đến từ manifest/argv đều là một phần tử `argv` riêng, không thể thành flag khác. `Ship` không dựng chuỗi lệnh.
- **Deadlock pipe / process mồ côi: sạch.** Hai pipe được drain trên queue nền trước `waitpid`; watchdog `SIGTERM` rồi `SIGKILL` theo process group (đặt bằng `POSIX_SPAWN_SETPGROUP`), `FinishFlag` chặn kill pid đã recycle; drain sau khi reap bị chặn 2 s.
- **Exit code: kiểm đủ.** `xcodebuild`, `security`, `xcrun`, `codesign`, `plutil`, `sips`, `iconutil`, `pluginkit`, `lsregister`, `ditto` đều `guard exitCode == 0` và map sang mã lỗi hợp đồng; không chỗ nào coi output rỗng là thành công.
- **`as!` tại `HostTemplate/HostTemplate/ViewController.swift:52`.** `message.body as! String` sẽ trap nếu body không phải chuỗi, nhưng người gửi duy nhất là `Script.js` của chính app (`webkit.messageHandlers.controller.postMessage("open-preferences")`) trong `WKWebView` chỉ nạp `Main.html` với `allowingReadAccessTo: Bundle.main.resourceURL`; JS của extension chuyển đổi nằm trong appex nên không gọi được handler này. Không có đường từ input ngoài ⇒ ghi nhận là rủi ro tiềm ẩn của code packager đóng băng, không phải finding. (Hai force-unwrap còn lại cùng file — `Bundle.main.url(forResource:"Main")!`, `resourceURL!` — cũng không có đường mất file.)
- **`GeckoSettingsTransform` (`Transforms.swift:490-520`) trên assignment target.** `a.browser_specific_settings.gecko.update_url = x` bị đổi thành `...gecko?.update_url = x` → SyntaxError → parse-check từ chối → **cả lượt convert fail** (`PARSE_CHECK_FAILED`) dù file gốc hợp lệ. Fail-closed nên không có output sai, và tôi không nêu được extension thật nào viết kiểu này; để PM quyết nếu muốn siết (bỏ qua khi thành viên là đích gán).
- **`ChromeSchemeLiteralTransform` không phủ regex literal.** `Transforms.swift:283-296` chỉ sửa `.string`/template, không sửa `.regex`; một self-check viết `location.protocol.match(/^chrome-extension:\/\//)` vẫn là Chrome-only và không sinh degradation. Cần một bản ghi quirk + ngân sách trước khi thành fix, nên ghi nhận là khoảng trống đã biết.
- **`Subprocess.drain` (`:284-290`) dùng `try?`.** Lỗi đọc pipe bị coi là EOF ⇒ output thu được có thể cụt. Không tạo thành công giả (exit code vẫn quyết định), chỉ làm `detail` của lỗi ngắn hơn.
- **`extensionSuffix`/version hai đường chuẩn hoá khác nhau.** `ManifestTransform.normalizeVersion` chặn mỗi thành phần ở 65535, `XcodeProject.Version` thì không; manifest staged và `CFBundleShortVersionString` có thể lệch ở version >65535. Không có hệ quả chức năng, bỏ qua.
- **`--install` ghi vào `/Applications`.** Đúng spec (`docs/specs/engine-contract.md:306`), không phải bug; `Installer.Destination.userApplications` là đường không dùng tới, không tính là finding.
- **Mount heuristic ConversionHistory, key copy `search.extensions.removal_pending`, gate `nativeExtensionsLoaded`, flake LaunchServices:** thuộc quyết định đã chốt của wave 12, không mở lại.

## OBJECTIONS

1. **Clean-room — khu vực của tôi sạch, nhưng có một chỗ ngoài khu vực cần PM quyết.** `grep -rniI viaduct` trên `Engine/Sources`, `Engine/Tests`, `Extension`, `HostTemplate` = **0 hit**, kể cả `strings` của `HostTemplate.app/Contents/MacOS/HostTemplate` trong template đã stage. Tuy nhiên `CHANGELOG.md:394` (và bản `.vi`) có `com.viaduct.<extension>`, và `project.yml:71-78` đóng gói cả bốn file changelog vào bundle ⇒ tên đối thủ **đi vào artifact ship**, dù chỉ trong copy lịch sử. Đây là quyết định sản phẩm (ghi chú migration cho người đã convert bản cũ), không phải lỗi engine — PM quyết, tôi không đề xuất đổi.
2. **E1 nên sửa một lần cho cả hai chỗ.** Nếu chỉ vá `largestIcon` mà `ReferencedPaths.normalise`/`Emit.checkReferencedPaths` vẫn nhận `../`, cổng emit và chỗ đọc icon sẽ tiếp tục định nghĩa "đường dẫn hợp lệ" khác nhau. Đề nghị một helper chuẩn hoá duy nhất trong `EngineManifest`.
3. **E2 ảnh hưởng cách đọc report.** Sau khi fix, một file có NUL sẽ là `PARSE_CHECK_FAILED`/transform bị từ chối thay vì lặng lẽ "pass"; nếu có extension thật rơi vào nhánh này thì đó là hành vi đúng (fail-closed), nhưng nên xem lại `docs/specs/transform-contract.md` §3.1 để ghi rõ NUL là lý do từ chối.

## TESTS

- `swift test --package-path Engine` (toàn bộ suite engine): **371 test, 3 skip, 0 fail** (12,7 s). Ba skip là `CorpusTests`, đúng như PM mô tả.
- `swift test --package-path Engine --filter TransformTests/testSelfPageTemplateBecomesGetURL`: **pass**. Dùng để **bác bỏ** một giả thuyết của tôi: tôi nghi edit của nhánh "self-page template" (`Transforms.swift:299-320`) chồng lên edit của vòng quét string/template cùng token head và sẽ ném `TransformContractViolation.overlappingEdits`. Không xảy ra, vì `isConcreteHost` (`:404-411`) coi `$` là host cụ thể nên vòng thứ hai không thêm edit. Giả thuyết sai, đã loại.
- Thí nghiệm ngoài repo (`/tmp/vd-review-engine`, không sửa file nào của repo):
  - `traversal2.swift` — `URL.appendingPathComponent("../outside-secret.txt")` từ `root` trả `.../extension/../outside-secret.txt` và `fileExists == true` ⇒ chứng minh E1.
  - `nulcheck.swift` — `JSCheckScriptSyntax` qua `withCString`: `"var a = 1; )))"` → false, `"var a = 1;\u{0}))"` → **true** ⇒ chứng minh E2.
- Không chạy `scripts/test.sh` (full gate app) và không build app, theo đúng giới hạn của lượt review này. E1/E2 chỉ được kiểm bằng đọc mã + thí nghiệm cô lập, **chưa** có test trong repo pin chúng.

## Câu hỏi chưa chốt

- E1 có nên xử lý ở tầng `EngineManifest` (dùng chung với cổng emit) hay chỉ ở `HostTemplate.largestIcon`? Tôi nghiêng về tầng chung, nhưng đó là quyết định phạm vi của PM.
- Changelog nhắc `com.viaduct.` có nằm trong phạm vi rule clean-room "không để tên đối thủ lọt vào artifact ship" hay không?

Status: DONE_WITH_CONCERNS
Summary: Ba finding thật (E1 P2 đường dẫn icon thoát cây staging, E2 P3 parse-check mù sau NUL, E3 P3 vòng lặp observer trong content.js); các đường giải nén, gọi tool, drain pipe và clean-room trong khu vực đều sạch và đã có pin.
Concerns/Blockers: E1 đụng đầu ra packaging nên sau khi fix phải chạy batch-test theo C11; câu hỏi clean-room về `com.viaduct.` trong changelog đóng gói cần PM quyết.
