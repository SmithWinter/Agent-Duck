# Deep-review trước publish — Developer

Vai trò: Developer (deep-review, không phải verify lại acceptance đã xanh).
Base: tag `v3.0.13-beta` → `9d3a8e2` (36 commit của đợt, cộng 7 commit fix của
tôi). Máy: macOS 27.3 arm64, Xcode 27.2, timezone Asia/Saigon. Không push, không
bump version.

Phạm vi đã đọc hết: `HostTemplate.swift` (466 dòng, mới), `Packaging.swift`,
`Install.swift`, `Invocation/Runner`, `Pipeline`, nhánh app `ConverterViewModel*`,
`ExtensionResigner`, `ConversionQueue(+View)`, `MainCards`, `App`, toàn bộ
`Resources/Localization`, và docs bị sweep (`constraints.md`, `adr/0007`,
`features/*`, `runbook/*`, `specs/*`).

## Kết luận ngắn

Tìm được 5 bug thật (mỗi bug có bằng chứng tái hiện trước khi sửa) + 2 lỗi docs,
đã fix, mỗi fix một commit kèm test pin. Bốn bug đầu nằm đúng vùng brief nghi:
route mặc định chặt hơn route fallback, race trong batch song song, và chỗ wave
registration vá engine mà bỏ sót đường Fix của app. Hai bug sau đến từ việc chạy
tay đúng những edge case brief liệt kê (manifest thiếu `version`, template mất
appex) thay vì đọc code — cả hai đều trả về chẩn đoán sai.

| Commit | Nội dung |
|---|---|
| `b0e0c6e` | fix(engine): icon hỏng không còn giết cả lượt convert |
| `57b241c` | fix(engine): mỗi lượt chạy một thư mục report riêng |
| `b972c85` | fix(resign): Fix chỉ báo xong khi PlugInKit có record mới |
| `690bf2a` | docs: link gãy + đường dẫn symbol/dòng sai sau sweep |
| `e13892d` | docs(setup): checklist kiểm chứng setup.md khớp lại với code |
| `0a6dfde` | fix(engine): `MANIFEST_INVALID` nêu đúng lỗi thay vì "không phải JSON" |
| `9d3a8e2` | fix(engine): template hỏng là app cài hỏng, không phải packager rỗng |

---

## FINDINGS

### F1 — Route mặc định fail một lượt convert mà route fallback làm xong (icon hỏng)

**Mức độ:** cao. Đây là regression do đảo default ở phase 2: đường template là
đường mọi người dùng đi, và nó từ chối những extension mà `--packaging xcode`
vẫn convert được.

**Tái hiện** (fixture: manifest khai `icons: {"128":"icon128.png"}`, file
`icon128.png` chỉ là text `not a png at all`):

```bash
./Resources/engine/vibeduck-engine /tmp/vdprobe/corrupticon --contract-version 1
# → exit 1
# {"type":"error","code":"BUILD_FAILED","message":"sips could not resize the app icon",
#  "detail":"16px from …/staged/icon128.png: … Error: Cannot extract image from file.",
#  "fix":"OPEN_XCODE_SETTINGS"}

./Resources/engine/vibeduck-engine /tmp/vdprobe/corrupticon --contract-version 1 --packaging xcode
# → exit 0, {"type":"result","ok":true}
```

Hai lỗi chồng lên nhau: (a) một file ảnh hỏng làm hỏng cả lượt convert, trong khi
route xcodebuild dựng ra app dùng được; (b) `BUILD_FAILED` map sang fix
`OPEN_XCODE_SETTINGS`, mà từ phase 2 Xcode không còn liên quan gì tới build — người
dùng được mời đi mở Xcode vì một file PNG hỏng.

**Fix:** `HostTemplate.buildIcon` không throw nữa. `sips`/`iconutil` fail (hoặc
throw) → app lắp với icon generic của hệ thống, và lượt chạy phát một `issue`
severity `warning`, category `icon`, kèm đúng dòng lỗi của tool (`sips` in hai
đường dẫn trước khi nói lỗi, nên chọn dòng có chữ "error"). `assemble` nhận
closure `report:` để stage emit + `ledger.record` — `counts` của event `result`
vẫn bằng số event của phiên.

**Sau fix** (cùng fixture, engine debug mới):

```json
{"type":"issue","phase":"building","severity":"warning","category":"icon",
 "message":"the extension's icon could not be used, so the app wears the system's generic one: Error: Cannot extract image from file.",
 "file":"icon128.png","autoFixed":true,"blocking":false}
{"type":"result","ok":true,"counts":{"transforms":1,"degraded":0,"issues":2,"blockingIssues":0}}
```

exit 0.

**Test mới:** `HostTemplateTests.testAnUnreadableIconWarnsInsteadOfFailingTheConversion`
— toolchain `sips` fail, assert: không có `CFBundleIconFile`, không có
`AppIcon.icns`, đúng một issue `warning`/`icon`/non-blocking, message chứa dòng
lỗi chứ không phải cả dump, `ledger.counts.issues == 1`, và app vẫn được ký
đúng hai lần (appex rồi app).

### F2 — Batch `-j > 1`: các lượt chạy đè report của nhau

**Mức độ:** trung bình-cao, và đúng là hệ quả của việc phase 1 mở đường cho
`-j > 1` với route template (docs script sửa thành "chỉ route xcode mới spawn
xcodebuild", tức chạy song song template là cấu hình được khuyến khích).

**Tái hiện:** ba lượt convert chạy song song, cùng một giây:

```bash
for i in 1 2 3; do ./Resources/engine/vibeduck-engine /tmp/vdprobe/noicon \
  --contract-version 1 --app-name "Race$i" & done; wait
grep -h -o '"reportPath":"[^"]*"' race*.jsonl | sort | uniq -c
#   3 "reportPath":"…/Vibeduck/reports/20261212-025513/CONVERSION_REPORT.json"
ls "…/Vibeduck/reports"   # → 1 thư mục
```

Ba lượt, một thư mục: lượt sau ghi đè `CONVERSION_REPORT.json` + `.md` của lượt
trước, nên dòng trong History/batch trỏ tới report **của extension khác**. Chú
thích ngay trên hàm vẫn khẳng định "two conversions … must not overwrite each
other's evidence" — điều đó chưa đúng khi hai lượt bắt đầu trong cùng một giây.

**Fix:** `Runner.reportDirectory` thêm id ngắn của lượt chạy vào tên thư mục
(`yyyyMMdd-HHmmss-<6 hex>`), vẫn sort được theo giây bắt đầu, vẫn một thư mục
cho một lượt.

**Sau fix:** ba lượt song song → ba thư mục, ba `reportPath` khác nhau
(`20261212-025911-50ca4e`, `-9d0409`, `-e593a5`).

**Test mới:** `RunnerTests.testEachRunGetsItsOwnReportFolderInTheSameSecond` —
hai lần gọi với cùng `Date` khác nhau; prefix timestamp đúng; mặc định (không
truyền id) cũng khác nhau.

**Docs:** đường dẫn này là thứ người dùng được hướng dẫn đi tìm, nên
`user-guide/convert-extension.md`, `user-guide/hoi-dap-su-co.md`,
`runbook/engine.md` đã cập nhật theo (kèm một câu giải thích `<id>`).

### F3 — Fix của app vẫn nhận record cũ mà lần ký trước để lại

**Mức độ:** cao — đây chính là kiểu "báo thành công trong khi Safari không có
extension" mà wave registration vừa đóng cho engine.

**Bối cảnh trong code:** `resignBlocking` swap bundle tại chỗ rồi `pluginkit -a`
(best-effort, sau swap — [ExtensionResigner.swift:186](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift:186)).
Khi daemon bỏ record đó, health row hiện `.notRegistered` và người dùng bấm Fix.
`registerBlocking` cũ chỉ `pluginkit -a` rồi đọc lại listing và so **đường dẫn**.
Mà `pluginkit -a` trên record đã tồn tại là no-op trả exit 0 — đúng câu
[Install.swift](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Install.swift:236)
đã ghi cho engine. Nên record mà lần ký trước để lại (đúng path, sai nội dung)
thoả read-back, Fix báo xong, Safari vẫn không thấy extension.

**Bằng chứng tái hiện:** dựng lại đúng luật cũ (bỏ qua UUID) trong
`provesRegistration`, chạy test mới:

```
Tests/ExtensionResignerTests.swift:366: error: … XCTAssertFalse failed   ← record cũ vẫn được nhận
Tests/ExtensionResignerTests.swift:375: error: … XCTAssertFalse failed   ← record không UUID cũng vậy
Tests/ExtensionResignerTests.swift:406: error: … XCTAssertFalse failed   ← vòng poll confirm ngay lần đọc đầu
Tests/ExtensionResignerTests.swift:407: error: … ("1") is not equal to ("2")
** TEST FAILED **
```

Khôi phục bản fix → 22/22 test của `ExtensionResignerTests` xanh.

**Fix:** đọc listing trước, ghi lại UUID của mọi record tại path đó, `pluginkit -r`
path (best-effort), `-a`, rồi read-back chỉ chấp nhận record tại path **có UUID
không nằm trong tập cũ**. Engine đã làm đúng vậy từ `9dfd2af`; app giờ cùng luật.
Health check giữ câu hỏi cũ ("copy này có được biết tới không", khớp path), và
tool không hỏi được vẫn fail-open như toàn bộ file này.

**Định dạng listing thật** (kiểm trên máy, đọc-only):

```
+    com.smithwinter.vibeduck.Extension(3.0.13-beta)
	            Path = /Applications/Agent Duck.app/Contents/PlugIns/VibeduckExtension.appex
	            UUID = E8DD967F-E335-40F8-AEE2-CD59D659EC26
```

`Path = ` trước, `UUID = ` sau — đúng giả định của parser.

**Test mới:**
- `testAFixDoesNotAcceptTheRecordTheLastSignLeftBehind` — record cũ không confirm;
  record do lượt này tạo thì confirm; record không UUID mà có lịch sử cũ thì
  không; không có gì cũ thì vẫn confirm (giữ Fix lần đầu chạy được); UUID của
  copy khác không tính; tool fail vẫn fail-open; và vòng poll với `stale` đọc 2
  lần rồi báo chưa xong. Test cũng assert luôn `isRegisteredCopy` (luật cũ) nói
  **có** với chính listing đó — chỗ đỏ được pin lại, không chỉ mô tả bằng lời.
- `testStaleUUIDsAreTheRecordsAtThisPath` — parser: nhiều record cùng path, bỏ
  record ở path khác, bỏ record không UUID, listing lỗi trả rỗng.

### F4 — Docs sau sweep: một link gãy, và một loạt đường dẫn symbol/dòng sai

Không phải code, nhưng là claim sai về source trong tài liệu evergreen:

- `docs/adr/0007-template-packaging.md` trỏ `../reports/options-261210-1731-xcode-speed-dependence.md`
  → `docs/reports/` không tồn tại; file thật ở `plans/reports/`. Script kiểm link
  toàn `docs/` báo đúng 1 link gãy; sau fix: "all doc links resolve".
- `constraints.md` (C1) và `adr/0007` nói `xcodeHeadlineKey` nằm trong
  `MainCards.swift` — nó đã chuyển sang `ConverterViewModel+Xcode.swift` ở
  `b81e53e`. C1 là bằng chứng của một ràng buộc, nên dẫn sai chỗ là hỏng bằng chứng.
- `features/main.md` và `specs/report-format.md` trỏ `MainCards.swift:210` cho
  `FailedCard` (thật ra `:378`) và `:250` cho `CopyText("main.failed.title")`
  (thật ra `:440`).
- `features/setup.md` (file sweep có sửa) trỏ `Sources/App.swift633` cho chỗ gọi
  `startIfFreshInstall` (thật ra `Sources/App.swift:696`) và `Sources/App.swift622-624`
  cho chỗ đổi sang `SetupView` (thật ra `:684-686`; 622-624 là menu Commands);
  thêm một tham chiếu viết thiếu dấu hai chấm (`App.swift622`).

Riêng `features/setup.md` sai nhiều hơn thế: cả **checklist kiểm chứng** của nó —
phần mà chính tài liệu nói "nếu lệnh nào cho kết quả khác mô tả, tài liệu đã lệch"
— đã lệch ở cả 6 bước. Bằng chứng là chạy đúng các lệnh nó ghi:

| Bước | Tài liệu ghi | Chạy thật |
|---|---|---|
| 2. mốc `SetupFlow.swift` | `:12, :51, :62, :74, :92, :177` | `:12, :55, :66, :78, :96, :205` |
| 3. caller ở `App.swift` | `:620, :632` | `:638, :684, :696` |
| 4. `storeButtonPromptSeen` | `:65` và `:33` | `:69` và `:37` |
| 5. key trong `copy.json` | `:692, :782, :802` | `:702, :792, :812` |
| 5. key trong `copy-onboarding.json` | `:182` | `:192` |
| 5. `gen-copy --check` | `(472 keys)` | `(558 keys)` |
| 6. `hasBrowsers` | `SetupFlow.swift:93,:97` | `:97, :101` |

Cùng loại lệch ở bảng "File chính" (`body` ở `:17` → `:32`, `perform(_:)` `:315`
→ `:341`, `titleKey`/`descriptionKey` `:365-379` → `:398`/`:407`, `SetupWelcome`
`:453` → `:488`) và ở mục "Trạng thái hiện tại". Commit `e13892d` đưa từng con số
về giá trị chạy được; không đổi quy ước (vẫn giữ số dòng), vì đổi sang grep không
số dòng là thay đổi quy ước tài liệu, ngoài scope.

### F5 — `MANIFEST_INVALID` nói "không phải JSON" cho một manifest parse được

**Mức độ:** thấp-trung bình. Không làm hỏng lượt convert nào, nhưng câu này là
thứ người dùng đọc trong card Failed và trong report khi gửi log; nó khẳng định
sai sự thật và chỉ sai hướng.

**Tái hiện** (fixture `nover`: manifest hợp lệ, `python3 -c "json.load(...)"` đọc
được, chỉ thiếu `version` — đúng edge case brief liệt kê):

```json
{"v":1,"seq":3,"type":"error","phase":"reading","code":"MANIFEST_INVALID",
 "message":"manifest.json is not valid JSON",
 "detail":"/tmp/vdp3/nover: missingField(\"version\")","fix":"RETRY_OR_REPORT"}
```

Manifest là một mảng (`[1,2,3]`) cũng ra cùng câu, dù nó là JSON hợp lệ. Cả ba
case `missingField` / `wrongType` / `notAnObject` dùng chung một message, nên
message không mang thông tin gì ngoài "manifest hỏng" — mà `detail` mới là chỗ có
sự thật, và nó lại là dòng người dùng ít đọc nhất.

**Fix:** `Pipeline.failure(for: ManifestLoadError)` map `.invalid(reason)` sang
`Self.sentence(for:)` — `manifest.json has no <field>`, `manifest.json's <field>
is not <expected>`, `manifest.json is not a JSON object`. `detail` giữ nguyên tên
case, đúng quy ước đã có cho `ArchiveError` (runbook `INPUT_UNREADABLE` liệt kê
`notAnArchive`, `truncated`, …). `ErrorCode.manifestInvalid.defaultMessage` đổi
thành câu trung tính để fallback không lặp lại lời sai.

**Sau fix** (cùng fixture):

```
MANIFEST_INVALID | manifest.json has no version | fix RETRY_OR_REPORT
MANIFEST_INVALID | manifest.json is not a JSON object | fix RETRY_OR_REPORT
```

**Test mới:** `RunnerTests.testAManifestThatParsesButLacksAFieldNamesTheField` —
đỏ khi trả lại message cũ (`.build` log: failure tại `RunnerTests.swift:256,257`),
xanh với fix.

**Docs:** hàng `MANIFEST_INVALID` trong `docs/specs/engine-contract.md` và
`docs/runbook/engine.md` mô tả đúng phạm vi mới (parse lỗi **hoặc** thiếu field /
sai kiểu) và nói đọc `message` trước, `detail` sau.

### F6 — Template mất appex bị báo là "packager không tạo appex"

**Mức độ:** thấp về tần suất, cao về tính đúng: nó chỉ cho người dùng đường sai.

**Tái hiện** (copy template rồi xoá appex bên trong, chạy route mặc định):

```bash
cp -R Resources/engine/host-template /tmp/tpl-noappex
rm -rf "/tmp/tpl-noappex/HostTemplate.app/Contents/PlugIns/HostTemplate Extension.appex"
vibeduck-engine /tmp/vdp3/oddicon --contract-version 1 \
  --packaging template --host-template /tmp/tpl-noappex
# → PACKAGER_NO_OUTPUT | the host template has no appex to fill | fix RETRY_OR_REPORT
```

`PACKAGER_NO_OUTPUT` được định nghĩa (spec §5 và runbook) là "packager chạy xong
nhưng không có `.appex`", và runbook chỉ cách xử lý là "xem log `xcodebuild` cùng
phiên" — route template **không chạy `xcodebuild`**, nên câu hướng dẫn đó trỏ vào
chỗ trống. Chính `detail` của lỗi này lại nói "reinstall the app", tức fix đúng
là `REINSTALL_APP`, không phải `RETRY_OR_REPORT`. Nhánh ngay trên nó (template
sai `VDTemplateVersion`) và nhánh "template không phải app" đều đã trả
`ENGINE_MISSING`; chỉ hai nhánh `open()` này lệch.

**Fix:** hai nhánh đó trả `.engineMissing` (fix `REINSTALL_APP`), giữ nguyên
message/detail đã đúng. Không đụng ba chỗ `PACKAGER_NO_OUTPUT` còn lại trong
`assemble` (copy template lỗi, icon, ký) — ở đó "thử lại" là lời khuyên hợp lý.

**Test mới:** `HostTemplateTests.testTemplateStageRefusesATemplateWithoutItsAppex`
và `…WithoutItsInfoPlist` — assert code + `code.defaultFix == .reinstallApp`,
message nhắc đúng thứ bị thiếu, và không có invocation `xcodebuild`. Đỏ khi trả
lại code cũ (`HostTemplateTests.swift:489,490,513,514`).

---

## SOÁT THEO DANH SÁCH CỦA BRIEF — những chỗ đã kiểm và không có bug

Chạy thật, không suy từ code. Fixture trong `/tmp/vdp3/`, engine debug
`Engine/.build/out/Products/Debug/vibeduck-engine`, template stage
`Resources/engine/host-template`.

**Exit code + error code giữa hai route** (cùng fixture, `--contract-version 1`):

| Fixture | `--packaging template` | `--packaging xcode` |
|---|---|---|
| không khai `icons` | exit 0 | exit 0 |
| icon 300×300 khai là 128 | exit 0 | exit 0 |
| tên extension có dấu (NFD) | exit 0 | exit 1 `BUILD_FAILED` (xcodebuild 65) |
| manifest thiếu `version` | exit 1 `MANIFEST_INVALID` | exit 1 `MANIFEST_INVALID` |
| manifest là mảng | exit 1 `MANIFEST_INVALID` | exit 1 `MANIFEST_INVALID` |

Hai route khớp nhau ở mọi lỗi manifest (cùng code, cùng fix), và route mặc định
là route rộng lượng hơn ở phần icon — đúng chiều mong muốn. Khác biệt duy nhất là
tên có dấu trên route xcodebuild; xem OBJECTION 5.

**Template artifact:**

| Tình huống | Kết quả |
|---|---|
| `VDTemplateVersion` = 999 | exit 1 `ENGINE_MISSING` — "the host template is version 999, the engine needs 1", fix `REINSTALL_APP` |
| template mất appex | exit 1 `ENGINE_MISSING` sau F6 (trước: `PACKAGER_NO_OUTPUT`) |
| template không có `Info.plist` | exit 1 `ENGINE_MISSING` sau F6 |
| không truyền `--host-template` và template không nằm cạnh binary | exit 1 `ENGINE_MISSING`, `detail` nêu đường dẫn mong đợi |

**Xoá gate Xcode (`36ff0a9`) — còn ai đọc `needsXcode`/`StopReason` cũ?**

- `StopReason` giờ chỉ còn `.cancelled`; `finish(reason:)` chỉ được gọi với
  `.cancelled` hoặc `nil`, và `switch stopReason` xử lý đúng optional + case đó.
  Không còn case chết, không có `switch` thiếu nhánh (Swift sẽ không build nếu có).
- `needsXcode` **không** phải code chết: nó vẫn được set ở đúng một chỗ —
  `ConverterViewModel+Xcode.showXcodeForCertificate(_:)`, tức hành động "mở Xcode
  để tạo chứng chỉ" mà `Sources/App.swift:516` gọi; ba chỗ đọc nó trong
  `UserModeView`/`MainCards` đều còn nghĩa. Không có unwrap nguy hiểm nào.
- `FailureCode.classify(needsXcode:…)` vẫn có caller (`Sources/App.swift:367`) và
  vẫn có thể trả `.xcode`, nên nhánh đó không phải dead code.

**Copy/UI sau `gen-copy`:** `python3 -I scripts/gen-copy.py --check` ok 558 key;
338 key dùng trong `Sources/` đều resolve; `xcodeHeadlineKey` (VoiceOver + card)
trả về 5 key `main.xcode.*` có thật trong `copy-main.json`.

---

## TESTS

| Lệnh | Kết quả |
|---|---|
| `cd Engine && swift test` sau cùng (`.build/engine-full-after-f6.log`) | **363 test, 3 skipped, 0 failures**, `ENGINE_EXIT=0` |
| `bash scripts/test.sh` (log `.build/full-gate.log`, trạng thái trước khi thêm assert cuối của F3) | **1042 test, 0 failures**, `** TEST SUCCEEDED **`, cả 7 bước phụ (xcodegen, appcast, release dry run, re-sign refusal sweep, copy tables 558 keys, localization literals, batch test picker) — `GATE_EXIT=0` |
| `bash scripts/test.sh` (log `.build/full-gate-2.log`) | **1042 test, 0 failures**, `GATE_EXIT=0` |
| `bash scripts/test.sh` (log `.build/full-gate-3.log`, sau 2 commit docs) | **1042 test, 0 failures**, `all green`, `GATE3_EXIT=0` |
| `bash scripts/test.sh` (log `.build/full-gate-4.log`, trạng thái cuối cùng) | **1042 test, 0 failures**, `all green`, `GATE4_EXIT=0` |
| `xcodebuild test … -only-testing:VibeduckTests/ExtensionResignerTests` | 22/22 pass (`.build/narrow-resigner2.log`) |
| `python3 -I scripts/gen-copy.py --check` | ok, 558 keys khớp |
| kiểm link toàn `docs/` (script một lần) | 1 gãy trước fix, 0 sau fix |
| key copy dùng trong `Sources/` (338 key) đối chiếu 4 bảng JSON + `.strings` | 0 key thiếu, 0 key mồ côi sau khi xoá 3 key `queue.*xcode*` |

**Batch-test thật (C11):** tôi chạy
`BIN=Engine/.build/out/Products/Debug/vibeduck-engine bash scripts/batch-test.sh -j 1 --packaging template`
để có mẫu thật cho thay đổi đụng đầu ra convert — 3 extension thật lấy ngẫu nhiên
từ Chrome Web Store, route mặc định:

| Extension | Verdict | Số liệu |
|---|---|---|
| Momentum 2.28.3 (`laookkfknpbbblfpciffpaejjkokdgca`) | **PASS** | 173.5 s, `t=8 i=1 b=0`, `seqGaps=0` |
| Clutter Free (`iipjdmnoigaobkamfhnojmglcdbnfaaf`) | **PASS** | 8.1 s, `t=12 i=2 b=0`, `seqGaps=0` |
| Google Keep (`lpcaedmchfhocbbapmcbpinfpgnhiddi`) | **PASS** | 29.3 s, `t=6 i=2 b=0`, `seqGaps=0` |

Cả ba report chỉ có warning `background`/`manifest` — **không** có issue `icon`,
tức đường icon bình thường vẫn dựng `.icns` và `CFBundleIconFile` như trước; F1
chỉ đổi hành vi khi tool từ chối file ảnh.

Một chi tiết trung thực về exit code: lượt `-n 2` cuối kết thúc `BT_EXIT=1` dù cả
hai extension PASS, vì dòng tổng hợp của script cộng dồn **mọi** run dir trong
`.build/batch-test/` (`29/30 passed, errors: no-result`) và lượt `-n 3` trước bị
app server restart giết giữa chừng, để lại log không có event `result`. Lượt chết
là của tôi, không phải của code: `summary.tsv` của lượt `-n 2` ghi `PASS/PASS`.

Lượt batch này chạy trước F5/F6. Hai fix đó chỉ đổi thông điệp/mã lỗi của nhánh
hỏng (manifest không dùng được, template thiếu appex) và không đụng đường convert
thành công, nhưng một mẫu chạy lại sau commit cuối vẫn nên nằm trong tay Tester.

Mẫu 3 extension vẫn chưa phải bằng chứng C11 đầy đủ (C11 đòi mẫu ngẫu nhiên từ
store cho thay đổi packaging/registration trước khi coi là xong, cỡ 10 như các
wave trước). Việc chạy mẫu đầy đủ và chấm là của Tester/PM.

---

## OBJECTIONS

Những thứ tôi nghi là sai nhưng **không** sửa, kèm lý do:

1. **`progress.phase.checking.title` vẫn là "Checking Xcode…"** trong khi subtitle
   đã đổi thành "Making sure your Mac is ready to convert" (`copy-main.json`,
   `Copy.strings`, `CopyAgent.strings`). Phase đó *vẫn* probe Xcode nên câu không
   sai sự thật, chỉ lệch tông với thông điệp mới. Đây là copy/UI (Designer), và
   sửa thì phải regen 6 bảng — không tự làm trong một wave fix bug.
2. **`--team auto` với chứng chỉ hết hạn im lặng ra ad-hoc.** `security find-identity -v`
   chỉ liệt kê identity còn hạn, nên cert hết hạn ⇒ không có identity ⇒ ad-hoc,
   `fellBackFrom == nil` nên không có warning. Chỉ team id chỉ định mới warn. Hành
   vi này có từ trước diff, và thêm cảnh báo sẽ làm ồn đúng nhóm cố ý chọn
   `--team adhoc`; là quyết định sản phẩm.
3. **`Installer.Destination.userApplications` (`~/Applications`) không có caller
   production.** `--install` (đường thật) ghi vào `/Applications` và
   `PackagingStage.installSwap` copy bằng `FileManager.copyItem`, trong khi chú
   thích của `Install.swift` nói `FileManager.copyItem` rơi xattr và `ditto` mới
   là cách installer dùng. Không đổi: đường swap là đường production đang chạy
   (batch phase 1 10/10, batch hôm nay PASS), và đổi tool copy là thay đổi
   packaging có rủi ro riêng — không có failure nào quan sát được để biện minh.
   Nên ghi thành mục hardening nếu PM muốn.
4. **Path icon trong manifest không bị kiểm traversal.** `icons["128"] = "../outside.png"`
   mà file tồn tại bên ngoài tree thì `largestIcon` lấy được và copy vào app làm
   `Icon.png`. Không sửa: engine đã chặn file khai mà không có trong tree
   (`CONVERSION_INCOMPLETE`, tái hiện ở fixture `ghosticon`), đích là máy của
   chính người dùng và extension do họ chọn convert — không có ranh giới bí mật
   hay quyền nào bị vượt. Ghi nhận như một mục hardening riêng.
5. **Bundle id suy ra từ tên có dấu vẫn giữ dấu** (`com.vibeduck.tiếng-việt-có-dấu`)
   khi caller không truyền `--bundle-id`; app luôn truyền (ASCII slug + digest),
   batch-test thì không. Số liệu mới: route template với tên NFD exit 0, route
   `--packaging xcode` exit 1 `BUILD_FAILED` (xcodebuild 65) trên cùng fixture.
   Không sửa: app luôn truyền `--bundle-id` ASCII và route xcode không phải route
   mặc định (phase 2 đã đảo), nên không có đường nào người dùng đi tới đó; sửa
   phần suy id là thay đổi hành vi ngoài scope fix bug. Hành vi có từ trước diff.
6. **Wiring của `registerBlocking` (thứ tự `-r` → `-a` → read-back) không có seam
   để test.** `run` trong `ExtensionResigner` là static private, không inject
   được như `ToolLauncher` của engine. Tôi pin phần *quyết định* (parser, luật
   confirm, stale set) và đọc code cho phần *thứ tự*; engine có test scripted
   toolchain cho bản tương ứng. Fix thật trên một bản cài sống là việc Tester.
7. **Số dòng trong docs dễ trôi** (`MainCards.swift:210` đã sai từ trước wave này).
   Tôi sửa những chỗ dẫn sai *symbol* hoặc sai *dòng* mà mình đụng tới, không
   chuyển cả docs sang bỏ số dòng — đó là thay đổi quy ước, ngoài scope.
8. **Chỉ những claim docs liên quan tới sweep được xác minh lại từng cái** (C1,
   ADR-0007, FailedCard, report dir, setup.md bước 1). Các số dòng còn lại trong
   `docs/` chưa được rà hết — chúng trôi theo code và không có test nào giữ, nên
   đây là nợ kỹ thuật của docs, không phải lỗi của đợt này.
