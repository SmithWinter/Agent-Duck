---
type: developer-report
date: 2026-12-12 19:39 (cập nhật 19:52)
plan: ../261212-1905-onboard-rework/plan.md
phase: 2 + 3 (SetupFlow/SetupView + copy + tests + docs)
commits: 0e446d2 (phase 2), 3de31cc (phase 3)
gate: PASSED — typecheck toàn app 0 error, ConvertReadinessTests + SetupFlowTests xanh bằng xcodebuild thật
---

# Báo cáo Developer — phase 2 + 3

Phase 2 và 3 xong, commit local `0e446d2` (code + copy + test) và `3de31cc`
(docs), không push, không bump version. Gate của wave đã chạy hết bằng Xcode thật:
typecheck toàn app 0 error, `ConvertReadinessTests` (11 test) và `SetupFlowTests`
(12 test) cùng xanh. Hai khoản nợ test 1 và 2 trong plan đã được trả trong turn
này; nợ 3–5 còn lại và nguyên văn ở mục **NỢ TEST** bên dưới.

## FINDINGS

**Thứ tự bước và trạng thái.** `Step` giờ là `engine → diskAccess (điều kiện) →
storeButton → signing` (`SetupFlow.swift:13`). `steps` lọc diskAccess theo
`ChromeImport.hasBrowsers` qua seam injectable (`:84`, `:153`); `isDone` map theo
bước: engine = `readiness?.isReady == true`, diskAccess = `blockedBrowsers?.isEmpty
== true`, storeButton = heartbeat, signing = `account == .signedIn` (`:273`). Toàn
bộ hành vi cũ giữ nguyên: `startIfFreshInstall`, `finish(openImport:)` + hẹn Intro
0.6s, `storeButtonPromptSeen`, `preparing`, `stepCompleted` tự nhảy, welcome.

**Seam injectable thay vì singleton cứng.** `SetupFlow` nhận 8 phụ thuộc với live
implementation làm default (`init` ở `:73`): `UserDefaults`, readiness, toolchain,
`blockedBrowsers`, `hasBrowsers`, store button, `refreshSigningTeams`,
`refreshStoreButton`. `static let shared = SetupFlow()` giữ nguyên. Nhờ vậy test
chạy cả flow mà không launch tool, không đọc thư mục trình duyệt, không ghi vào
defaults domain thật.

**Chia đôi async để test chờ được kết quả.** `refresh()` vẫn là entry của UI (spawn
`Task`), phần đo nằm ở `refreshNow()` (`:205`); tương tự `checkDiskAccess()` và
`readDiskAccess()` (`:258`, `:265`). Test `await` trực tiếp thay vì poll published
value. Đây là thay đổi API nội bộ nhỏ, không đổi behavior.

**Dòng readiness ba trạng thái.** Spinner (khi `readiness == nil`), `StatusPill`
"Sẵn sàng" không nút (khi `isReady`), hoặc badge `xmark` + khối chẩn đoán
`surfaceElevated` viền `accentRed.opacity(0.35)` + CTA "Cài lại Agent Duck" mở
`VibeduckLinks.troubleshooting` (`SetupView.swift:305`, `:247`, `:545`). Chẩn đoán
chọn theo thứ tự engine → template missing → template broken → codesign
(`diagnosticKey`, `:602`); khối chẩn đoán chỉ hiện khi dòng đang mở, còn pill thu
gọn thì bấm vào để mở dòng. "Để sau" luôn hiện vì `isDone(.engine)` false, đúng
yêu cầu "cài hỏng không khoá onboarding".

**Dòng signing gộp, progressive disclosure.** Một dòng duy nhất, chỉ hiện hướng
dẫn của chặng đang đứng (`signingInstructions`, `:277`): thiếu Xcode → dòng chi
phí + CTA theo 5 case `CLIRunner.XcodeStatus`; có Xcode chưa đăng nhập →
`setup.signing.signin_hint` + một `codeBlock` "Xcode → Settings → Accounts"; đã có
Apple ID → `setup.account.auto_hint` + "Tạo chứng chỉ"; có team → xong. Tag "Tuỳ
chọn" dùng chung cho `storeButton` và `signing`. Đã bỏ `setup.account.blocked` và
`setup.account.later_note` khỏi vùng actions (desc của dòng đã nói rõ giá của
ad-hoc), giữ khối `certificateError` + `codeBlock` tail như cũ.

**Lưới an toàn chiều cao.** Nội dung bọc trong `ScrollView(.vertical)` với
`.scrollBounceBehavior(.basedOnSize)` (`:56`), nên ở `minHeight: 600` không có
scrollbar, chỉ cuộn khi `certificateError` dài hoặc font hệ thống phóng to. Header
bỏ `setup.header.cost` đúng brief.

**Copy hai pipeline.** Thêm 14 key vào `copy-onboarding.json`, xoá 10 key chết
(5 ở `copy-onboarding.json`, 5 ở `copy.json`), viết lại `setup.header.subtitle`
theo bảng B, và cập nhật giá trị `settings.general.setup.subtitle` (không đổi key)
để không còn nhắc Xcode/Apple ID như bước chính. `gen-copy.py --check` xanh với
562 key. Kiểm chéo hai chiều: không còn tham chiếu nào tới 10 key đã xoá trong
`Sources/`, `Tests/`, `docs/`; 36 key `setup.*` mà code dùng đều có trong bảng.

**Một lỗi biên dịch đã gặp và sửa.** Lần chạy đầu đỏ ở
`ToolchainProbe.measureOffMain`: seam `blockedBrowsers` tôi khai `async` trong khi
`measureOffMain` nhận closure đồng bộ. Đổi seam thành `@Sendable () ->
[ChromiumBrowser]` rồi để `readDiskAccess` gọi qua `measureOffMain`. Không đổi
hành vi (phép đọc vẫn chạy ngoài main actor).

**Docs.** `docs/features/setup.md` viết lại theo flow mới: 4 bước, `ConvertReadiness`
(engine, layout template, vì sao chỉ kiểm stamp tồn tại và không so version),
bảng file chính với số dòng thật, và checklist 9 mục. `docs/features/intro.md`
không cần sửa: nó chỉ nói Intro chạy sau setup, không mô tả các bước của setup.

## NỢ TEST

Nguyên văn từ `plans/261212-1905-onboard-rework/plan.md`, kèm trạng thái sau turn
này:

1. `xcodebuild test -only-testing:VibeduckTests/ConvertReadinessTests` xanh. —
   **ĐÃ TRẢ** trong turn này (11 test, 0 failure).
2. `xcodebuild test -only-testing:VibeduckTests/SetupFlowTests` xanh (phase 2). —
   **ĐÃ TRẢ** trong turn này (12 test, 0 failure).
3. `bash scripts/test.sh` full gate xanh (gồm ContrastTests, LocalizationParityTests,
   các bước xcodegen/appcast/re-sign sweep). — **CÒN NỢ** (PM chạy; tôi chỉ chạy
   các phần hẹp được giao).
4. Tester smoke AC9: một lần convert thật qua app sau khi setup mới chạy xong. —
   **CÒN NỢ**.
5. Mọi verdict Designer/Tester/QC của wave này chỉ hợp lệ trên cây có Xcode; khi
   trả nợ, chạy lại reviewer pipeline trước publish. — **CÒN NỢ** (cây giờ đã có
   Xcode, nên điều kiện này đã thoả về môi trường).

## TESTS

Tất cả đều chạy thật trong turn này, trên cây hiện tại.

**1. Typecheck toàn app (một lệnh, 147 file `Sources/**/*.swift`).**

```bash
SDK=$(xcrun --show-sdk-path)
find Sources -name '*.swift' -print0 | xargs -0 swiftc -typecheck \
  -swift-version 5 -strict-concurrency=targeted -sdk "$SDK" \
  -target arm64-apple-macos15.0 \
  -I .build/test-dd/Build/Products/Debug -F .build/test-dd/Build/Products/Debug
```

Kết quả thật: exit 0, **0 error**, 62 warning — toàn bộ là warning cũ của repo
(`onChange(of:perform:)` deprecated, `BatchConvert` actor isolation). **0 warning
trong `SetupFlow.swift`, `SetupView.swift`, `ConvertReadiness.swift`** (kiểm bằng
`grep -E "Setup(Flow|View)\.swift|ConvertReadiness\.swift" .build/typecheck.log |
grep -c "warning:"` → `0`).

**2. Hai suite hẹp bằng xcodebuild thật.**

```bash
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/ConvertReadinessTests \
  -only-testing:VibeduckTests/SetupFlowTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
```

Kết quả thật (`.build/setup-tests.log`):

```
Test Suite 'ConvertReadinessTests' passed … Executed 11 tests, with 0 failures (0 unexpected) in 0.070 seconds
Test Suite 'SetupFlowTests' passed …        Executed 12 tests, with 0 failures (0 unexpected) in 0.054 seconds
** TEST SUCCEEDED **
```

23 test, 0 failure. Lần chạy này cũng là lần đầu `ConvertReadinessTests` thật sự
được biên dịch và chạy — nợ phase 1 khép lại ở đây, không phải bằng harness nữa.

**3. Hai test chạm vùng vừa sửa (copy + token).**

```bash
xcodebuild test … -only-testing:VibeduckTests/ContrastTests \
  -only-testing:VibeduckTests/LocalizationParityTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost
```

Kết quả thật (`.build/contrast-copy-tests.log`): `ContrastTests` **14 test, 0
failure**; `LocalizationParityTests` **4 test, 0 failure**; tổng 18 test, 0
failure.

**4. Bảng copy.**

```bash
python3 -I scripts/gen-copy.py && python3 -I scripts/gen-copy.py --check
```

Kết quả thật: `ok copy tables match the JSON (562 keys)` cho cả bốn bảng
`Copy.strings`/`CopyAgent.strings` (en, vi).

**5. Literal localization.**

```bash
bash scripts/test-localization-literals.sh
```

Kết quả thật: `scanned 108 String(localized:) literals in 147 files; 374 vi keys`
→ `ok: every String(localized:) literal has a vi entry`.

**6. Checklist của docs.** Đã chạy từng lệnh trong
`docs/features/setup.md` mục "Cách kiểm chứng"; mọi con số ghi trong doc là output
thật: `ls Sources/Features/Setup` → 3 file; các mốc `SetupFlow` → `:13, :113,
:123, :135, :153, :205, :265, :273`; `App.swift` → `:638, :684, :696`;
`storeButtonPromptSeen` → `SetupFlow.swift:126`, `UserModeView.swift:37`; key copy
→ `copy-onboarding.json:352/:452/:462` và `copy.json:712`; `hasBrowsers` →
`SetupFlow.swift:84/:99`, `ChromeImportView.swift:15`; hằng số template →
`ConvertReadiness.swift:69/:73/:76/:90`; số test → 12 và 11.

**7. Không chạy (nằm ngoài phần được giao).** `bash scripts/test.sh` full gate
(nợ 3, PM chạy), smoke convert thật sau setup (nợ 4, Tester), và pipeline
Designer/Tester/QC (nợ 5). Không có lần chạy app bằng mắt nào cho UI mới: cửa sổ
setup chưa được nhìn trên bản build mới, nên chiều cao ở `minHeight: 600` và cách
`ViewThatFits` rơi xuống layout dọc với CTA tiếng Việt dài vẫn là rủi ro chưa kiểm.

## OBJECTIONS

1. **Gate mục 3 (harness SetupFlow) tôi không dựng bản shim riêng.** Điều kiện đó
   được đặt ra khi máy chưa có Xcode, để thay cho XCTest. Nay `SetupFlowTests` chạy
   thật trên module thật (12 test, đúng các nhánh harness được giao: thứ tự bước
   có/không Chromium, `isDone` từng bước, `preparing` mở bước đầu chưa xong, hết
   bước → welcome), nên một harness shim chỉ lặp lại chúng bằng code giả. Tôi coi
   đây là thay thế có lý do, không phải bỏ việc — nếu PM vẫn muốn bản shim riêng,
   nói rõ để tôi làm.
2. **`refresh()` vẫn spawn `Task` không ai await.** Test dùng `refreshNow()` thay
   vào. Nếu PM muốn test phủ đúng đường UI gọi, có thể đổi `refresh()` trả `Task`
   để test await, nhưng như vậy đụng call site trong view chỉ để phục vụ test.
3. **Chẩn đoán template không phân biệt lý do hỏng trên UI.** Bốn nhánh
   `.broken(noApp/noInfoPlist/noStamp/noAppex)` đều hiện một câu
   `setup.engine.diag.template_broken`, đúng như brief Designer đặt (một câu cho
   cả nhóm). Nếu QC muốn nói rõ "thiếu appex" thì cần thêm 3 key copy và brief mới.
4. **CTA "Cài lại Agent Duck" ở pill thu gọn của dòng engine mở dòng, không mở
   trang releases.** Đúng brief (pill thu gọn để mở dòng giải thích; chỉ CTA khi
   dòng mở mới đi tới `VibeduckLinks.troubleshooting`). Ai đọc code thấy hai chỗ
   cùng nhãn nhưng khác hành động thì đây là lý do.
5. **Trạng thái `.checking` của dòng signing hiện spinner thay vì CTA.** Brief
   không nói trạng thái này (nó chỉ tồn tại trong khoảnh khắc trước câu trả lời
   đầu tiên), tôi chọn spinner cho khớp dòng engine. Không phải quyết định thiết
   kế đã được duyệt.
6. **`SetupView.swift` tăng lên 841 dòng** (từ 611). Phần tăng là ba khối mới
   (diagnostic, signingInstructions, trailing theo stage) cộng accessibility. Nếu
   QC thấy file quá dài, chỗ tách tự nhiên là `StepBadge`/`TagPill`/`PillButtonStyle`
   sang `Sources/Design/`, nhưng đó là scope ngoài lần giao này nên tôi không làm.
7. **`Sources/Features/Setup/` chứa cả `CertificateCreator.swift`** (không thuộc
   flow này). Doc ghi đúng hiện trạng 3 file; muốn dọn thì là việc riêng.

## Câu hỏi mở

- PM có cần harness shim riêng cho SetupFlow (gate mục 3) hay chấp nhận
  `SetupFlowTests` làm bằng chứng thay thế?
- Ai chạy full gate `bash scripts/test.sh` và smoke convert thật (nợ 3, 4) trước
  publish? Trên máy này Xcode đã sẵn sàng nên cả hai chạy được ngay.

---

# Lần 1 — dừng ở self-gate (giữ làm lịch sử)

## FINDINGS

Không có file nào bị sửa ở lần đó. Turn dừng ở self-gate mà PM đặt ở đầu task,
trước khi đọc Designer brief hay động vào `SetupFlow.swift`.

Gate gồm hai điều kiện:

1. Status của `plans/reports/developer-261212-1910-onboard-phase1.md` phải là
   DONE hoặc DONE_WITH_CONCERNS — **đạt**, status là DONE_WITH_CONCERNS.
2. `ConvertReadinessTests` phải xanh — **không đạt**, và đây là chỗ dừng.

Lý do điều kiện 2 không đạt không phải vì test đỏ hay code sai, mà vì máy lúc đó
không có Xcode nên bộ test chưa từng được biên dịch hay chạy:

```
$ xcode-select -p
/Library/Developer/CommandLineTools
$ ls -d /Applications/Xcode*.app
(no matches)
$ find /Library/Developer/CommandLineTools -maxdepth 6 -name "XCTest.framework"
(empty)
$ xcodebuild -version
xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer
directory '/Library/Developer/CommandLineTools' is a command line tools instance
```

Nghĩa là cả `xcodebuild test -only-testing:VibeduckTests/ConvertReadinessTests` lẫn
`bash scripts/test.sh` đều không chạy được, đồng thời acceptance criteria test của
phase 2 (`SetupFlowTests`) cũng sẽ không kiểm chứng được bằng thực thi.

## TESTS

Không chạy thêm test nào ở lần đó. Lệnh duy nhất đã chạy là kiểm toolchain ở trên.

## OBJECTIONS

1. **Gate đúng, nhưng blocker là môi trường chứ không phải chất lượng code.** Ba
   đường gỡ: cài Xcode; chạy test trên máy/CI có Xcode; hoặc nới gate kèm ghi nợ
   một lần chạy XCTest thật trước publish.
2. **Phase 2 đụng nhiều copy và UI hơn phase 1**, nên tiếp tục mà không chạy được
   `SetupFlowTests` lẫn `ContrastTests` sẽ để hai vùng chưa kiểm chứng cùng lúc.

Status (lần 1): BLOCKED — PM sau đó chọn nới gate, rồi Xcode được cài lại, và lần
chạy này đã trả nợ 1–2.

Status: DONE
Summary: Phase 2 + 3 xong trong commit `0e446d2` và `3de31cc`: checklist thành engine → diskAccess → storeButton → signing theo brief, check ConvertReadiness thật ở bước đầu, copy hai pipeline khớp 562 key, docs viết lại; typecheck 147 file 0 error và hai suite hẹp chạy thật xanh 23/23.
Concerns/Blockers: Nợ 3–5 (full gate, smoke convert thật, reviewer pipeline) vẫn mở; UI mới chưa được xem bằng mắt nên chiều cao ở minHeight 600 là rủi ro chưa kiểm.
