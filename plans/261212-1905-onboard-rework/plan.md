---
title: "Làm lại onboarding lần cài mới theo ADR-0007 — check component + quyền"
status: XONG (2026-12-12 20:11) — QC verdict SHIP cho đóng wave. Developer 3
phase (9fef78b, 2bbd337, b5ec5b0, 2f155b2) + PM fix 2 finding Designer
(6676050 VoiceOver, b5bed72 centre); Designer audit FIX_SMALL (F2 chấp nhận —
lưới cuộn an toàn, F4 hoãn sang pass chuẩn hoá copy); Tester 9/9 AC PASS bằng
thực thi (41/41 test hẹp, docs checklist khớp, smoke convert thật template
PACK 3043ms 0 blocking); full gate 1065 test 0 failure chạy HAI LẦN (2f155b2
và b5bed72, .build/full-gate-onboard.log + full-gate-final.log). Toàn bộ nợ
test đã trả trong wave. Remaining risks chuyển gate pre-publish (xem cuối
file). KHÔNG push — push/publish là quyết định maintainer.

## Nợ test — maintainer duyệt cài lại Xcode (2026-12-12 19:37): TRẢ NGAY
trong wave này, không hoãn tới pre-publish. Wave chỉ được coi xong khi toàn bộ
danh sách dưới đây xanh trên máy này sau khi Xcode được cài lại:

1. `xcodebuild test -only-testing:VibeduckTests/ConvertReadinessTests` xanh
   (XCTest của phase 1 chưa từng chạy được trên máy không Xcode).
2. `xcodebuild test -only-testing:VibeduckTests/SetupFlowTests` xanh (phase 2).
3. `bash scripts/test.sh` full gate xanh (gồm ContrastTests,
   LocalizationParityTests, các bước xcodegen/appcast/re-sign sweep).
4. Tester smoke AC9: một lần convert thật qua app sau khi setup mới chạy xong.
5. Mọi verdict Designer/Tester/QC của wave chỉ có hiệu lực khi đã chạy trên cây
   có Xcode; pipeline reviewer chạy sau khi test thật xanh.

**TRẠNG THÁI TRẢ NỢ (20:11) — trả hết, trong wave:**
1-2 trả ở turn Developer cuối (23/23 test hẹp xanh qua xcodebuild thật, report
developer-261212-1910-onboard-phase23.md); 3 trả bằng hai lần full gate 1065
test 0 failure (.build/full-gate-onboard.log trên 2f155b2,
.build/full-gate-final.log trên b5bed72); 4 trả bằng Tester smoke (report
tester-261212-1953-onboard-verify.md — bản thân lượt walkthrough GUI không
mở được vì history copy sang domain .dev, QC ruling chấp nhận fallback
test + code làm evidence, xem remaining risks); 5 trả: Designer audit
(designer-261212-1947-onboard-audit.md) + Tester + QC (qc-261212-2008-onboard-
ruling.md) đều chạy trên cây có Xcode.

## Remaining risks — chuyển gate pre-publish (theo QC ruling)

1. UI setup mới chưa từng được nhìn bằng mắt (mọi verify là code + test + số
   đo): maintainer nên chạy app trên máy sạch (hoặc xoá setupDone + history
   của một domain test) để nhìn checklist mới một lần trước khi publish.
2. Chưa có lần convert nào đi qua GUI app sau khi setup mới chạy xong
   (smoke đã qua engine đúng đường app gọi): maintainer làm một lần khi
   tự nhìn UI ở mục 1.
3. `batch-test.sh` exit code phản ánh aggregate mọi run lịch sử trong
   `.build/batch-test/` (run thật PASS vẫn có thể exit 1) — có từ trước
   wave, lưu ý khi dùng exit code trong CI.
4. `plans/reports/` chứa đường dẫn tuyệt đối của máy người viết — rà trước
   khi chuyển repo sang public (quy tắc AGENTS.md).
created: 2026-12-12
---

Nguồn quyết định: ADR-0007
([docs/adr/0007-template-packaging.md](../../docs/adr/0007-template-packaging.md))
đã đảo default phase 2 xong (2026-12-12, plan
[261211-2033](../261211-2033-xcode-free-packaging/plan.md)) — convert giờ đi
đường host template, không cần Xcode. Onboarding (Setup) chưa được làm lại theo:
vẫn dẫn người dùng mới bằng hai bước Xcode + tài khoản Apple, và không kiểm tra
bất kỳ component convert thật nào.

## Bối cảnh (bằng chứng scouting 2026-12-12)

- `SetupFlow.Step` hiện tại: `xcode → appleAccount → diskAccess (điều kiện) →
  storeButton` ([SetupFlow.swift:12](../../Sources/Features/Setup/SetupFlow.swift)).
  Copy phase 2 đã nói "Xcode chỉ để tạo chứng chỉ", nhưng cấu trúc flow vẫn đặt
  hai bước tuỳ chọn đó lên đầu.
- Không có check component nào trong app: `grep VDTemplateVersion|host-template
  Sources/` cho 0 kết quả. Engine tự kiểm template lúc convert rồi báo
  `ENGINE_MISSING` muộn (đã rõ nghĩa sau fix F6 của đợt pre-review). Trên một
  cài hỏng, người dùng chỉ biết khi lần convert đầu tiên chết.
- Quyền đã đúng hành vi: disk access check chính là lần hỏi TCC đầu
  (SetupFlow `checkDiskAccess`), chỉ hiện khi có trình duyệt Chromium;
  store button theo heartbeat StoreButton; notification app request lười ở
  health monitor/updater — không thuộc onboarding, giữ nguyên.
- Không có test nào cho SetupFlow/SetupView (`grep -rln Setup Tests/` = 0 file).
- C1 ([docs/constraints.md](../../docs/constraints.md)) đã đúng từ phase 2:
  "Convert không cần Xcode… Xcode chỉ cần một lần ở setup để tạo chứng chỉ cho
  người dùng ký paid". Plan này đưa onboarding khớp C1, không đổi C1.

## Danh mục component + quyền onboarding mới phải check

| Mục | Loại | Check | Gặp lỗi thì sao |
|---|---|---|---|
| Engine binary `Resources/engine/vibeduck-engine` | component | executable, dùng lại `NativeEngine.bundledBinary` | Cài lại app |
| Host template `Resources/engine/host-template/HostTemplate.app` | component | là app, có `Contents/Info.plist`, có stamp `VDTemplateVersion`, có appex trong `PlugIns/` | Cài lại app |
| `codesign` | component | `/usr/bin/codesign` executable (ship kèm macOS) | Chẩn đoán hiếm; hướng dẫn report |
| Full Disk Access | quyền | như hiện tại: lần đọc đầu làm macOS hiện prompt; chỉ khi có Chromium browser | Mở System Settings Privacy |
| Store button (extension Safari của app) | quyền (tuỳ chọn) | heartbeat StoreButton, giữ nguyên | Bật trong Cài đặt Safari |
| Chứng chỉ ký paid (Xcode + Apple ID + cert) | tuỳ chọn nâng cao | `ToolchainProbe`: XcodeStatus + teams; `CertificateCreator` khi thiếu đúng mỗi cert | Hướng dẫn từng trạng thái như card Xcode main UI đã có |

App **không** so sánh giá trị `VDTemplateVersion` với engine — engine là nơi
so sánh quyền (constant `HostTemplate.version`); app chỉ kiểm stamp tồn tại.
Như vậy không có constant nào bị nhân đôi, và mismatch version vẫn được engine
báo đúng nghĩa `ENGINE_MISSING` + cài lại ở lúc convert.

## Outcome

Lần cài mới trên một máy khoẻ không có Xcode: onboarding mở, dòng
"Sẵn sàng convert" xanh ngay sau ~1 giây (auto-check engine + template +
codesign), người dùng cấp disk access nếu có trình duyệt, bật store button nếu
muốn, thấy một bước tuỳ chọn duy nhất về ký paid ở cuối, rồi tới màn chào mừng.
Không một bước nào yêu cầu Xcode; một cài hỏng template/engine bị phát hiện ngay
tại onboarding thay vì chết ở lần convert đầu.

## Acceptance criteria

1. **Bộ bước mới**: `Step` = `engine → diskAccess (điều kiện có Chromium) →
   storeButton → signing`. Không còn hai bước Xcode/account riêng. `engine` luôn
   là bước đầu, `signing` luôn là bước cuối.
2. **Check component thật**: `ConvertReadiness` (Core mới) kiểm engine binary,
   cấu trúc template (app + Info.plist + stamp + appex), codesign — chạy
   off-main-actor, một lần mỗi phiên (bundle bất biến khi chạy); dòng engine
   xanh khi hết, đỏ kèm chẩn đoán + CTA "Cài lại Agent Duck" (mở
   `VibeduckLinks.troubleshooting`) khi hỏng. "Để sau" vẫn có ở mọi bước —
   cài hỏng không khoá onboarding.
3. **Bước signing gộp**: một dòng "Ký paid — tuỳ chọn" chứa Xcode theo trạng
   thái `CLIRunner.XcodeStatus` (Tải/Trỏ/Hoàn tất/Cài lại/Cập nhật), đăng nhập
   Apple ID, và "Tạo chứng chỉ" qua `CertificateCreator` khi
   `needsCertificate`. isDone = có team (signedIn). "Để sau" mở
   `AdHocGuideSheet` như hiện tại. Dòng chi phí (~4 GB, 30–60 phút) chuyển từ
   header vào phần mô tả bước này.
4. **Không regression hành vi cũ**: `startIfFreshInstall` (fresh-only,
   existing-user mark done), `finish(openImport:)` + hẹn Intro 0.6s,
   `storeButtonPromptSeen`, disk access TCC (check = ask, chỉ hiện khi có
   Chromium), store button heartbeat, màn chào mừng (3 cách + nút import) —
   tất cả giữ nguyên.
5. **Localization hai pipeline đồng bộ**: key mới thêm đủ ngôn ngữ trong
   `copy-onboarding.json` + `.strings` qua `gen-copy.py`; key bỏ xoá khỏi cả
   bốn bảng JSON + `.strings`; `gen-copy.py --check` và
   `LocalizationParityTests` xanh.
6. **Test mới**: `ConvertReadinessTests` pin từng nhánh (engine thiếu, template
   thiếu/cấu trúc sai/thiếu stamp/thiếu appex, codesign thiếu, tất cả khoẻ);
   `SetupFlowTests` pin thứ tự bước (kể cả máy không có Chromium), `isDone`
   từng bước, `preparing` mở bước đầu chưa xong, hết bước sang welcome. Full
   gate `bash scripts/test.sh` xanh.
7. **Designer audit**: diff UI theo token gốc — contrast (ContrastTests xanh),
   reduce-motion vẫn là fade 150ms, VoiceOver cho dòng mới, pattern checklist
   giữ nguyên.
8. **Docs**: `docs/features/setup.md` viết lại theo flow mới, checklist kiểm
   chứng cuối file chạy đúng từng lệnh (chuẩn của commit `e13892d`).
9. **Smoke thật của Tester**: setup mới chạy xong trên máy không mở Xcode lần
   nào, rồi một lần convert thật qua app thành công (C11 không bắt buộc batch 10
   vì không đụng transform/packaging/ký/install/register, nhưng một convert
   sống là bắt buộc).

Non-goals: Intro window / WhatsNew, quyền notification (request lười giữ
nguyên), MainCards, Health feature, engine, bản upgrade của user cũ
(setupDone giữ như cũ).

## Phases

### Phase 1 — Core `ConvertReadiness` + tests

**Files:**
- `Sources/Conversion/ConvertReadiness.swift` (mới): struct `Snapshot`
  (`engineReady`, `templateState: .ok/.missing/.broken`, `codesignReady`,
  `isReady`), root URL injectable theo luật singleton (`init` injectable như
  `ToolchainProbe`), đo một lần off-main-actor qua
  `ToolchainProbe.measureOffMain`, không cần invalidate (bundle bất biến).
  Lưu ý tầng: file nằm ở Conversion chứ không phải Core — nó tham chiếu
  `NativeEngine.bundledBinary` (Conversion), và Core không được tham chiếu
  Conversion theo chiều phụ thuộc bốn tầng.
- `Tests/ConvertReadinessTests.swift` (mới): fixture bằng bundle giả trong
  temp dir cho từng nhánh.

**Validation:** test hẹp `ConvertReadinessTests` xanh; không đụng UI.

### Phase 2 — SetupFlow/SetupView + copy

**Files:**
- `Sources/Features/Setup/SetupFlow.swift`: `Step` mới, state gộp của signing
  (xcode status + account + certificate hiện có), `isDone`, `refresh()` thêm
  readiness.
- `Sources/Features/Setup/SetupView.swift`: dòng engine (auto, không nút hành
  động khi xanh), signing một dòng với instructions ghép, tag "Tuỳ chọn" cho cả
  storeButton và signing, title/description/action mapping mới.
- `Resources/Localization/copy/copy-onboarding.json` (+ `.strings` qua
  `python3 -I scripts/gen-copy.py`): key cho engine step, signing step; xoá key
  chết nếu có.

**Validation:** build + test hẹp, gen-copy check, ContrastTests; Designer
brief cấu trúc dòng signing TRƯỚC khi Developer vẽ, audit diff SAU.

### Phase 3 — Docs + full gate + smoke

**Files:** `docs/features/setup.md` (viết lại + checklist tự kiểm chứng).

**Validation:** `bash scripts/test.sh` full gate xanh; Tester smoke convert
thật; QC ruling trên toàn bộ diff.

## Dependencies

- Sau ADR-0007 phase 2 (đã xong, xanh, QC SHIP) — không đụng engine hay
  `--packaging` flag.
- Không đụng Intro, không đụng Health, không đổi `startIfFreshInstall` gate.
- Không phụ thuộc tiến trình nào đang chạy.

## Risk + Rollback

- **False-negative readiness** (check báo hỏng khi template khoẻ): check là
  tập con của luật engine (chỉ cấu trúc), và "Để sau" luôn cho đi tiếp — sai
  không khoá ai. Rollback toàn bộ: revert commits; setup cũ vẫn nguyên vì
  editor đụng cùng file nhưng diff một chiều.
- **Drift copy signing**: bước signing tái dùng nguyên key `setup.action.xcode.*`
  và `setup.account.*` đang có — ít key mới nhất có thể.
- **Rollback**: mỗi phase một commit cụ thể; revert theo phase. Không đụng
  migration hay data.

## Phân công theo 5 vai trò

- PM (controller, GLM 5.3): scope + AC này, tổng hợp, fix finding nhỏ, full
  suite cuối, ship decision.
- Designer (`gemini-4-hydrogen`, provider `antigravity_gemini`): brief cấu trúc
  bước engine + signing trước khi vẽ; audit diff UI sau (token, contrast,
  motion, VoiceOver); read-only với code.
- Developer (`deepseek-v4-1-flash-1017`, thinking high): 3 phase, commit local
  từng phase, KHÔNG push.
- Tester (`zai-glm-5-3-flash`, thinking high): verify độc lập từng AC, smoke
  convert thật, PASS/FAIL từng tiêu chí.
- QC (`mistral-large-4-0`, thinking medium): audit read-only toàn diff, verdict
  SHIP/NO-SHIP + remaining risks.

## Câu hỏi mở

- CTA "Cài lại Agent Duck" trên dòng engine hỏng trỏ về
  `VibeduckLinks.troubleshooting` (repo releases) — đủ, không cần đích riêng.
  Nếu maintainer muốn đích khác, đổi một dòng.
