---
type: tester-report
date: 2026-12-12 20:10
plan: ../261212-1905-onboard-rework/plan.md
scope: verify độc lập từng AC sau phase 2/3 + 2 commit fix PM (f5d0d6d, 5e872d8)
tree: HEAD `5e872d8` tại lúc chạy
---

# Báo cáo Tester — verify onboarding rework

Mọi lệnh dưới đây tôi tự chạy trên máy này trong turn này (output thật, không
copy từ report người khác). DerivedData dùng riêng:
`.build/test-verify/`. Môi trường: Xcode 27.2 (Build 27B52), app đang cài ở
`/Applications/Agent Duck.app`, macOS 27.3 arm64.

**Kết luận nhanh: 9/9 AC PASS.** Không có finding chặn; hai quan sát nhỏ ở mục
"Còn lại".

## 1. Suite test (nền tảng cho AC 6)

`xcodebuild test … PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost`
(log đầy đủ `.build/tester-verify-narrow.log`):

| Suite | Kết quả |
|---|---|
| ConvertReadinessTests | 11 tests, 0 failures |
| SetupFlowTests | 12 tests, 0 failures |
| ContrastTests | 14 tests, 0 failures |
| LocalizationParityTests | 4 tests, 0 failures |

`** TEST SUCCEEDED **`. `python3 -I scripts/gen-copy.py --check` →
`ok copy tables match the JSON (562 keys)`.

## 2. Từng AC

### AC 1 — Bộ bước mới: PASS

- `SetupFlow.swift:13` — `Step` gồm `engine`, `diskAccess`, `storeButton`,
  `signing`, đúng thứ tự này; không còn bước Xcode/account riêng.
- `SetupFlow.swift:153` — `steps` lọc chỉ `diskAccess` theo
  `ChromeImport.hasBrowsers`; `engine` luôn đầu (`:127` bước đầu là
  `steps.first`), `signing` luôn cuối vì là phần tử cuối của `Step.allCases`.
- `SetupFlowTests` pin cả hai hướng: máy có và không có Chromium
  (`testABrowserMacGetsReadinessDiskStoreThenSigning`,
  `testAMacWithoutABrowserSkipsDiskAccessAndStillEndsOnSigning`).

### AC 2 — Check component thật: PASS

- `Sources/Conversion/ConvertReadiness.swift:90-105` — `check` đo engine binary,
  cấu trúc template (app + `Info.plist` + stamp + appex) và `codesign`;
  `templateState(in:)` ở `:96-130`.
- Chạy off-main-actor một lần mỗi phiên: `snapshot()` ở `ConvertReadiness.swift`
  cache sau lần đo đầu (`locked`/`cached`), đo qua
  `ToolchainProbe.measureOffMain`; `SetupFlow.refreshNow` gọi đúng seam này.
- CTA hỏng → `VibeduckLinks.troubleshooting` (`SetupView.swift:549-551`,
  gắn ở nhánh `failed` của `trailing`); "Để sau" luôn khả dụng kể cả cài hỏng
  (primary/skip không điều kiện hoá theo readiness — `SetupView.swift:367-371`
  nhóm `actions`).

### AC 3 — Bước signing gộp: PASS

- Một dòng signing với hướng dẫn theo chặng: `signingInstructions` ở
  `SetupView.swift:277-302` (chi phí → `signin_hint` → `auto_hint` theo stage).
- 5 case `CLIRunner.XcodeStatus` có đủ: `xcodeActionTitle`
  (`SetupView.swift:477-484`): notSelected/setupIncomplete/installIncomplete/
  tooOld/default(get).
- `isDone = account == .signedIn` (`SetupFlow.swift:273` qua nhánh `.signing`);
  "Để sau" mở `AdHocGuideSheet` (`later()` gọi `showingAdHocGuide`,
  sheet bọc `AdHocGuideSheet` ở `body`); chi phí 4 GB/30–60 phút nằm trong
  `signingInstructions` (leg xcode), không còn ở header (header chỉ title +
  subtitle + badge — `SetupView.swift:124-143`).

### AC 4 — Không regression hành vi cũ: PASS

- `startIfFreshInstall` (`SetupFlow.swift:113`), `finish(openImport:)` + hẹn
  Intro 0.6s (`:135-141`), `storeButtonPromptSeen` (`:126`, đọc ở
  `UserModeView.swift:37`), disk access TCC (`:258-270`, chỉ hỏi khi có
  Chromium — `steps` ở `:153`), store button heartbeat (`storeButtonReady`
  inject từ `ConverterViewModel.storeButtonEnabled`), welcome 3 cách + nút
  import (`SetupView.swift` — `SetupWelcome`, ways + `finish(openImport:)`).
- Bằng chứng sống: lần chạy app thật của tôi (xem mục GUI) xác nhận một cài có
  lịch sử không bị kéo vào setup — `startIfFreshInstall` đánh dấu done ngay.

### AC 5 — Localization đồng bộ: PASS

- `gen-copy.py --check` xanh (562 key); 0 key chết còn tham chiếu (grep
  `setup.header.cost`, `setup.step.xcode.*`, `setup.step.account.*`,
  `setup.account.blocked/later_note`, `setup.account.signin_label/cert_label`,
  `setup.code.certificate` trên toàn `Sources/`, `Tests/`, `docs/` → 0).
- Key mới có mặt: `setup.step.engine.title` (copy-onboarding.json:352),
  `setup.step.signing.title` (:452), `setup.step.signing.desc` (:462),
  `setup.step.signing.cost` (:472); `setup.header.subtitle` viết lại
  (copy.json:712).

### AC 6 — Test mới: PASS

- `ConvertReadinessTests` (11) và `SetupFlowTests` (12) chạy xanh thật — bảng
  ở đầu báo cáo. Đủ các nhánh plan yêu cầu: engine thiếu, template
  thiếu/sai cấu trúc/thiếu stamp/thiếu appex, codesign thiếu; `preparing` mở
  bước đầu chưa xong, hết bước sang welcome
  (`testPreparingOpensTheReadinessRowWhenTheInstallIsBroken`,
  `testEverythingDoneGoesStraightToTheWelcomeScreen`).

### AC 7 — Designer audit: PASS (audit FIX_SMALL đã được fix)

- Motion: `setupAnimation` dùng `Theme.Motion.pick(gentle, reduceMotion:)`
  (`SetupView.swift:26`); `Motion.fade` là 150 ms (`Tokens.swift`).
- VoiceOver: `engineHeader` gắn label có cả chẩn đoán khi dòng lỗi
  (`SetupView.swift:588-594`) — đúng fix F1; `engineValue` (:607),
  `announce` (:617), `StepBadge` accessibilityHidden.
- Pattern checklist giữ nguyên (một card, dòng + pill + nút hành động).

### AC 8 — Docs khớp thực tế: PASS

Tôi chạy lại từng lệnh trong "Cách kiểm chứng" của `docs/features/setup.md`:

- `ls Sources/Features/Setup` → đúng 3 file.
- Các mốc `SetupFlow` → đúng `:13, :113, :123, :135, :153, :205, :265, :273`.
- `App.swift` → `:638, :684, :696` đúng.
- `storeButtonPromptSeen` → `SetupFlow.swift:126`, `UserModeView.swift:37` đúng.
- Copy keys + gen-copy: đúng như mục 5 ở trên.
- Hằng số template → `ConvertReadiness.swift:69/73/76/90` đúng; engine counterpart
  `HostTemplate.app`/`VDTemplateVersion` có trong `Engine/Sources/EngineCore/HostTemplate.swift`.
- Hai bộ test tồn tại và chạy đúng kỳ vọng (`** TEST SUCCEEDED **`, 23 test
  cho cặp ConvertReadiness+SetupFlow trong lần chạy 4-suite của tôi).

### AC 9 — Smoke convert thật: PASS

`bash scripts/batch-test.sh -n 1` (máy này, 20:00–20:03):

- Chọn ngẫu nhiên 1 extension thật từ Chrome Web Store: **Extensity**
  (`jjmflmamggggndanpgfnpelongoepncg`), convert **PASS**.
- Chỉ số: 3043 ms; transforms=1; issues=0; blocking=0; seqGaps=0.
- Engine binary: cùng nguồn với app (`vibeduck-engine`), template packaging
  (assemble từ host template, ad-hoc signed) — đúng đường engine mà app gọi.
- Luận giải C11: wave này không đổi đầu ra convert (thay đổi nằm ở onboarding/
  readiness check chỉ đọc), nên batch n=10 không bắt buộc; n=1 là smoke đủ
  theo plan AC9 — binary và pipeline convert là chung với app.

**Ghi chú minh bạch về exit code:** lần chạy này exit 1. Nguyên nhân: thống kê
cuối lệnh (`write_stats`) quét **toàn bộ** run lịch sử trong `.build/batch-test`
(`batch-test.sh:232-237, :337`), và 5 run cũ có ERROR (no-result,
STORE_DOWNLOAD_FAILED, PARSE_CHECK_FAILED). Run của tôi tự nó 1/1 PASS
(summary.tsv xác nhận). Hành vi này có từ trước wave, không phải hệ quả của
thay đổi onboarding.

## 3. GUI tuỳ chọn — không hoàn thành được, đã có fallback

- Đã build app Debug với bundle id riêng và mở: cửa sổ app chạy thật được
  (`tester-smoke-main-window.png` trong `.build/`), nhưng setup không mở vì
  `startIfFreshInstall` thấy history không rỗng.
- Bản `.dev` (AppPaths chỉ riêng thư mục cho đuôi `.dev`) cũng vậy: lần chạy
  đầu nó **copy** history từ thư mục production sang, nên vẫn không rỗng.
- Tôi **không** xoá/sửa dữ liệu thật để ép setup mở — vượt phạm vi Tester.
  Fallback đúng theo brief: cấu trúc flow đã chứng minh mốc "không mở Xcode
  lần nào" — bước signing là bước duy nhất đụng Xcode, là tuỳ chọn và nằm cuối
  (`SetupFlow.swift:153`, `perform`/`fixXcode` chỉ chạy khi người dùng bấm);
  readiness check không chạy tiến trình nào (`ConvertReadiness` đọc path);
  disk access/store button không gọi Xcode. Lần setup thật cuối cùng cũng được
  SetupFlowTests pin hành vi tương đương.

## 4. Còn lại / rủi ro

- **Full gate** (`scripts/test.sh`) là việc của PM, không nằm trong lần verify
  này; các suite hẹp tôi chạy đều xanh.
- **F2 layout** (chiều cao khi engine lỗi) chỉ được verify qua code, chưa qua
  một lần chạy app thật với cài hỏng — chấp nhận được vì trạng thái này hiếm và
  có ScrollView bảo vệ.
- Batch-test exit code (như trên): đáng chú ý nếu sau này dùng exit code trong
  CI, nhưng không thuộc scope wave.

Status: DONE
Summary: 9/9 AC PASS — suite hẹp 41/41 xanh, docs checklist khớp, smoke convert thật PASS (Extensity, 3043 ms, 0 blocking); duy nhất phần xem setup bằng GUI không làm được trên máy này nhưng đã có fallback code + test tương đương.
Concerns/Blockers: (1) batch-test exit 1 do aggregate lịch sử — run thật PASS, cần biết khi đọc CI; (2) chiều cao setup chưa xem bằng mắt trên cài hỏng.
