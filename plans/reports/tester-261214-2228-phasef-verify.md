# Tester — Phase F verify (check update: duck trong check alert + 3 alert kết quả)

- Ngày: 2026-12-14 22:28–22:35 (Asia/Saigon)
- Vai trò: Tester — verify độc lập theo acceptance criteria. Không sửa code, không commit, không push.
- Phạm vi diff audit: `git diff 3b5ed152..HEAD` (2 commit local ahead `origin/main`: `8e7c27fa` feat, `12b72878` docs).
- Nguồn đối chiếu: [plan.md](../261214-2002-agent-duck-animation/plan.md) Phase F; [developer report](developer-261214-2226-phasef-update.md); [designer brief wave 15](designer-261214-1605-wave15-brief.md) đoạn phương án an toàn `accessoryView` (~dòng 93).
- Log lệnh thật: `.build/tester-phasef-narrow.log` (narrow), `.build/tester-phasef-gate.log` (full gate).

## Kết quả tổng hợp

| AC | Nội dung | Verdict |
|---|---|---|
| AC1 | checkAlert (keyWindow) gắn accessory 44×44, pins không đổi | PASS |
| AC2 | 3 alert kết quả đúng pose tĩnh, copy/nút giữ nguyên | PASS |
| AC3 | isActive:false pause cả loop lẫn one-shot | PASS |
| AC4 | Bảo toàn kit: đúng 1 dòng guard, không hồi suýt B/C/D | PASS |
| AC5 | Narrow suites + 6 test mới; gate 1265 → 1271 | PASS |
| AC6 | Full gate `scripts/test.sh` exit 0, 1271/0, cây sạch | PASS |
| AC7 | Không key copy mới; gen-copy --check ok 639 | PASS |
| AC8 | Commit hygiene: 2 SHA conventional, không trailer AI, pbxproj đúng chỗ | PASS |
| AC9 | C11: diff không đụng Core/Conversion → batch-test miễn | PASS |
| AC10 | Đối chiếu quyết định Developer | PASS (có remaining risk) |

## AC1 — checkAlert gắn duck, pins không đổi: PASS

- Nhánh có keyWindow trong `showUserInitiatedUpdateCheck` gắn accessory đúng chỗ sau khi tạo alert, trước khi claim/present — [Sources/UpdaterUserDriver.swift:96-108](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L96-L108): `guard let window = NSApp.keyWindow else { presentCheckProgress... }` rồi `alert.accessoryView = UpdateCheckDuck.checking.accessory()` (dòng ~101), `checkAlert = alert`, `alert.beginSheetModal(for: window)`.
- Accessory là `NSHostingView` frame cố định 44×44, duck 36 pt, pose `.working` + prop `.radar` — [Sources/Features/Updates/UpdateCheckDuck.swift:44-66](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Updates/UpdateCheckDuck.swift#L44-L66): `accessorySide = 44`, `duckSide = 36`, `case .checking: return .working` / `prop .radar`, `accessory()` set `hosting.frame = NSRect(...44×44)` và `.withAppMode()` (tương thích nhánh không window `CheckProgressContent` vẽ badge 36×36 ở [UpdaterUserDriver.swift:633](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L633)).
- Pins không đổi một chữ: `git diff 3b5ed152..HEAD -- Tests/UpdaterCheckAlertTests.swift` trả 0 dòng. Đối chiếu trực tiếp trong test: `"checkAlert = alert"` (dòng 76), `"beginSheetModal("` (78), `"self.checkAlert === alert"` (88), `"parent.endSheet(alert.window)"` (126), `styleMask: [.borderless]` / `canBecomeKey: Bool { true }` / `level = .floating` (53-57), `XCTAssertFalse(body.contains("runModal"))` (38). Hằng số `minimumCheckProgressWidth = 280` / `maximumCheckProgressWidth = 360` ở [UpdaterUserDriver.swift:118,121](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L118-L121) không bị diff đụng (diff của file này chỉ +6 dòng: 4 accessory + 2 comment).
- Test mới pin đúng: `testTheAccessoryIsAFixedSquare` (frame và fittingSize đều 44×44 cho cả 4 scene), `testTheDuckIsTheCheckingBadgeSize` (36 < 44), `testTheDriverHangsTheDuckInEveryCheckScene` — pass trong narrow run.

## AC2 — 3 alert kết quả: PASS

Diff [Sources/UpdaterUserDriver.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift) chỉ thêm đúng 1 dòng accessory mỗi hàm; messageText/informativeText/nút/switch reply giữ nguyên:

- found (~dòng 171): `alert.accessoryView = UpdateCheckDuck.found.accessory()` → `.working` + `.crate` (UpdateCheckDuck.swift: `case .checking, .found: return .working`, `case .found: return .crate`).
- not found (~dòng 206): `.notFound` → `.idle` + `.none`.
- error (~dòng 217): `.failed` → `.fail` + `.badgeAlert`.
- Cả 4 scene đều dựng `DuckStageView(..., isActive: false)` — [UpdateCheckDuck.swift:70-74](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Updates/UpdateCheckDuck.swift#L70-L74).
- `testEveryScenePicksItsPose` pin đúng 4 cặp state/prop — pass.

## AC3 — Không loop trong alert: PASS

- Loop: `paused` của `TimelineView` = `DuckStageTiming.timelinePaused(state:visible:active:reduceMotion:progress:)` với `active: isActive` — [Sources/Features/AgentMode/DuckStageView.swift:60-76](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStageView.swift#L60-L76). `timelinePaused` trả `true` khi `!active` — [Sources/Features/AgentMode/DuckStage.swift:181-185](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStage.swift#L181-L185). Khi paused, `now = nil` và `applyLoop` `guard let now else { return }` → pose resting tĩnh.
- One-shot: `enterState()` có `guard isActive, !reduceMotion else { return }` — [DuckStageView.swift:330](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStageView.swift#L330), nên `.fail` không chạy `playFail` (lắc 0.35 s) khi stage inactive; `.success` cũng không chạy hop/ring/shine.
- Blink (`.idle`) cũng bị chặn vì `blinkRuns` yêu cầu `active` — [DuckStage.swift:196-198](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStage.swift#L196-L198).
- Pin bằng test: `testNoSceneRunsFramesInsideAnAlert` (timelinePaused(active: false) = true cho cả 4 pose) và `testTheAlertStageIsBuiltInactiveAndPlaysNoMoment` (pin nguồn `isActive: false` + `guard isActive`) — cả hai pass.

## AC4 — Bảo toàn kit (quan trọng nhất): PASS

- Diff [Sources/Features/AgentMode/DuckStageView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStageView.swift): đúng **1 dòng code** thay đổi trong `enterState`: `guard !reduceMotion else { return }` → `guard isActive, !reduceMotion else { return }` (cộng 3 dòng comment giải thích + 1 dòng doc). Không đổi chữ nào khác trong file.
- Không hồi suýt, kiểm tra toàn bộ call site `isActive: false` trong Sources: chỉ có đúng 2 — [UpdateCheckDuck.swift:74](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Updates/UpdateCheckDuck.swift#L74) (mới, Phase F) và [ConversionQueueView.swift:378](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift#L378) `BusyMark` Phase C với pose `.sneaking` (loop, không one-shot; loop đã bị `timelinePaused` pause từ trước qua `!active`, nên guard mới không đổi hành vi của nó — pose vẫn đứng yên như trước).
- (b) DeliveredCard Phase B `.success` — [Sources/Features/Main/MainCards.swift:263](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L263) không truyền `isActive` → mặc định `true` (DuckStageView.swift:33) → `enterState` chạy đủ `playSuccess()` (hop + ring + shine 0.65 s). (c) FailedCard `.fail` — [MainCards.swift:511](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L511) cũng active mặc định → `playFail()` vẫn rung 1 nhịp. Các call site Phase D (UserModeView:1486, IntroView:74, SetupView:147/788) đều không truyền `isActive: false`.
- (d) `DuckStageTests` 15/15 pass trong narrow run (log: `Executed 15 tests, with 0 failures`), bao gồm `testHiddenInactiveOrReducedStageNeverRunsFrames` pin rằng active stage vẫn chạy loop (`.working` active → paused = false).
- Giải thích cơ chế: guard chỉ chặn khi `isActive == false`; mọi call site B/C/D hoặc để `isActive` true (one-shot chạy đủ) hoặc là pose loop đã bị pause sẵn (BusyMark). Không có call site nào ở trạng thái "bắt đầu inactive rồi chuyển active cùng state" (`.task(id: state)` chỉ chạy lại khi state đổi) — nhận định của Developer hợp lý.

## AC5 — Narrow suites + tổng gate: PASS

Lệnh thật (testhost arg vì `/Applications/Agent Duck.app` đang cài):

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' \
  -derivedDataPath .build/test-dd PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost \
  -only-testing:VibeduckTests/{UpdateCheckDuckTests, UpdaterCheckAlertTests, UpdateDeclineTests,
  UpdateUpgradePhaseTests, UpdaterRelaunchWaitTests, DuckStageTests, QueueSupervisorStageTests,
  MainConvertStageTests, FirstRunStageTests}
```

Output (`.build/tester-phasef-narrow.log`): **TEST SUCCEEDED**, `Executed 84 tests, with 0 failures` — trong đó UpdateCheckDuckTests 6/6 (6 test mới), UpdaterCheckAlertTests 6/6, UpdateDeclineTests 2, UpdateUpgradePhaseTests 20, UpdaterRelaunchWaitTests 4, DuckStageTests 15, QueueSupervisorStageTests 9, MainConvertStageTests 6, FirstRunStageTests 16.

Tổng gate: gate Phase D trước ghi `Executed 1265 tests, with 0 failures` (`.build/test-gate-261214-2153.log`); gate lần này `Executed 1271 tests, with 0 failures` → tăng đúng 6 (1265 → 1271).

## AC6 — Full gate: PASS

`bash scripts/test.sh` → process exit_code 0, log `.build/tester-phasef-gate.log` kết thúc `all green`:

- `xcodegen generate` pass và không báo stale pbxproj; `xcodebuild test`: `Executed 1271 tests, with 0 failures`, `** TEST SUCCEEDED **`.
- appcast writer ok; release dry run ok ("a dry run publishes nothing"); re-sign refusal sweep ok; copy tables ok (639 keys); localization literals ok cả hai pipeline; docs anchors ok (640 anchors in 51 docs, 2 warning có sẵn từ trước: `docs/adr/0001-native-engine.md:42`, `docs/specs/compatibility-model.md:17` — cả hai trích `Sources/Core/EnginePin.swift` đã xoá, không liên quan Phase F); batch test picker ok.
- Sau gate: `git status --short` sạch, `git diff -- Vibeduck.xcodeproj/project.pbxproj` = 0 dòng → pbxproj đã commit đúng, gate không revert.

## AC7 — Copy + localization: PASS

- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (639 keys)`, exit 0.
- `git diff 3b5ed152..HEAD --name-only -- Resources/` = 0 file → không key copy mới nào.

## AC8 — Commit hygiene: PASS

- `git rev-list --count origin/main..HEAD` = 2; `git log --oneline origin/main..HEAD`: `12b72878 docs(reports): record the phase F implementation trail`, `8e7c27fa feat(updates): put the duck in the check alert` — chưa push.
- `git log --format=%B` cả 2 SHA: conventional, thể mệnh lệnh, không trailer AI (`grep -ci 'co-authored\|generated by\|mistral vibe'` = 0).
- `git show --stat 8e7c27fa`: pbxproj (+8 dòng) nằm trong commit feature cùng 4 file code/test khác.
- File mới đúng tầng: `Sources/Features/Updates/UpdateCheckDuck.swift` (Features/Updates, không phải gốc Sources/ hay Core/Conversion), `Tests/UpdateCheckDuckTests.swift` (Tests/).

## AC9 — C11: PASS (batch-test miễn)

`git diff 3b5ed152..HEAD --name-only | grep -E '^Sources/(Core|Conversion)/'` = 0 dòng. Diff chỉ gồm: `Sources/Features/AgentMode/DuckStageView.swift`, `Sources/Features/Updates/UpdateCheckDuck.swift`, `Sources/UpdaterUserDriver.swift`, `Tests/UpdateCheckDuckTests.swift`, `Vibeduck.xcodeproj/project.pbxproj`, `plans/reports/developer-261214-2226-phasef-update.md`. Không đụng transform/packaging/ký/install/register của engine → batch-test miễn theo C11.

## AC10 — Đối chiếu quyết định Developer: PASS (có remaining risk)

- (a) found dùng `.working` + `.crate` thay vì `.success`: xác nhận đúng trong nguồn ([UpdateCheckDuck.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Updates/UpdateCheckDuck.swift)); lý do trong report hợp lý — `.success` là one-shot (hop + ring + shine 0.65 s) không có gì để xem trong modal và vi phạm "không animation trong alert"; `.working` khi inactive là pose tĩnh绝对. `.crate` đúng là `suggestedProp` của `.working` ở agent mode ([DuckStage.swift:42](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStage.swift#L42)) nên không phát minh prop mới.
- (b) guard `isActive` ngoài phạm vi Phase F: Developer đã tự khai trong report (Objections mục 1) và đã được verify kỹ ở AC4 — không hồi suýt.
- (c) alignment accessory: chỉ có bằng chứng số từ report (accessory x=108/260, w=44 h=44, cách trên/dưới 16 pt, không chồng chữ/nút, không làm alert rộng ra). Không thể tái lập bằng screenshot trên test host windowless → ghi remaining risk.

## Remaining risk (không FAIL)

1. **Không chụp được ảnh accessory trong alert** trên test host windowless (giới hạn đã ghi ở wave 15): placement của `NSAlert.accessoryView` chỉ có bằng chứng số (frame đọc từ cây view), không có screenshot. Đề nghị PM xác nhận bằng mắt một lần trên máy thật trước khi publish 3.0.20 official.
2. **docs/features/updates.md anchor lệch +6 dòng** vào `Sources/UpdaterUserDriver.swift` do diff thêm 6 dòng (ví dụ docs trỏ `:688` nay nội dung ở `694`, `:505`→`511`, `:541`→`547`, `:736`→`742`, `:745`→`751`). `check-docs-anchors` vẫn pass (640 anchors, 2 warning có sẵn) vì chỉ kiểm tra file tồn tại và dòng nằm trong file — đây là drift ngữ nghĩa, giao cho docs wave đã lên lịch trước release, không FAIL.

## Câu hỏi còn mở

Không có.

Status: DONE_WITH_CONCERNS
Summary: Phase F verify toàn bộ 10 AC đều PASS bằng lệnh thật — narrow 84/0 (6 test mới của UpdateCheckDuckTests xanh, 15/15 DuckStageTests giữ nguyên hợp đồng kit), full gate exit 0 với 1271/0 (đúng +6 so với 1265 của Phase D), pins UpdaterCheckAlertTests không đổi một chữ, guard isActive chỉ 1 dòng và không làm hồi suýt các pose one-shot Phase B/C/D, diff không đụng Core/Conversion nên C11 miễn batch-test, 2 commit ahead origin/main đúng hygiene.
Concerns/Blockers: (1) placement accessory trong alert chỉ có bằng chứng số, không screenshot được trên test host windowless — nên PM xem mắt thật một lần trước publish; (2) docs/features/updates.md bị lệch anchor +6 dòng vào UpdaterUserDriver.swift, đã giao cho docs wave trước release.
