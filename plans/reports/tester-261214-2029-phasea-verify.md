# Tester report — Phase A verify, Duck Animation Kit (wave 16)

- Ngày: 2026-12-14 20:29–20:35 (Asia/Saigon)
- Vai trò: Tester (read-only, không sửa code, không commit/push)
- HEAD: `b307112f`; diff kiểm chứng: `f6b4716c..b307112f` (2 commit: `940f5233` kit, `b307112f` docs report)
- Nguồn đọc: [developer-261214-2025-phasea-kit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/developer-261214-2025-phasea-kit.md), [plan.md](/Users/merlindumbledore/Projects/Vibeduck/plans/261214-2002-agent-duck-animation/plan.md), [designer-261214-2005-duck-animation-phases-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-2005-duck-animation-phases-brief.md)

## Tổng hợp

| AC | Kết quả |
|---|---|
| AC1 — API kit đầy đủ, đúng spec | PASS |
| AC2 — Quy luật asset (render từ DuckArt thật) | PASS |
| AC3 — API cũ nguyên vẹn | PASS |
| AC4 — Tests (narrow + full gate) | PASS |
| AC5 — Git hygiene (commit, pbxproj, không push, demo cô lập) | PASS |
| AC6 — C11 exempt (không đụng convert pipeline) | PASS |

**6/6 PASS.**

## Bằng chứng chi tiết

### AC1 — API kit — PASS

`Sources/Features/AgentMode/DuckStage.swift` (file mới, 199 dòng):

- `DuckState` đủ 6 state: `.idle, .working, .success, .fail, .sleeping, .sneaking` (DuckStage.swift:9-16), có `loops`, `oneShotDuration` (success 0.65 / fail 0.45), `suggestedProp(agent:)`, `settleAnimation(reduceMotion:)`.
- `DuckProp` đủ 8 props: `none, crate, puzzle, gear, radar, zzz, badgeCheck, badgeAlert` (DuckStage.swift:62-75).
- `DuckPose.preset(_:hat:reduceMotion:)` bắt đầu từ `DuckPose.resting(hat:reduceMotion:)` và chỉ chỉnh transform (DuckStage.swift:92-97); chuẩn Agent đúng brief: working lean 4°/bodyRotation 1.5°/hatOffsetY 4, fail eyeScaleY 0.55 + brim 14° + hat -6° + slyEye 0.65, sleeping eyeScaleY 0.12 + slyEye 0, sneaking lean 8°/squash 1.06/0.90/brim 6°.
- `DuckStageTiming` thuần (không state, chỉ static func/let): `cycle`, `timelinePaused(state:visible:active:reduceMotion:progress:)`, `runsLoop`, `blinkRuns` (DuckStage.swift:160-199).

`Sources/Features/AgentMode/DuckStageView.swift` (file mới, 429 dòng):

- Stage nhân vật + vùng đạo cụ ngoài nhân vật: `duckSide = size * 0.88` (DuckStageView.swift:74-78), prop ở `alignment: .bottomTrailing` riêng trong ZStack (DuckStageView.swift:86-88).
- Nhân vật render `DuckArt(pose: pose, blink: blink)` (DuckStageView.swift:80).
- Arming fedora từ vị trí nghỉ: `armHat()` set `transient.hatLift = DuckPose().hatOffsetY` (đo được -320, pin test) rồi animate về 0 trên `Theme.Motion.durationStamp`; Reduce Motion đội ngay không animation (DuckStageView.swift:333-349).
- `TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: paused))` với `paused = DuckStageTiming.timelinePaused(...)` nhận visibility/activity/reduceMotion/progress (DuckStageView.swift:80-90).
- Blink task huỷ khi ẩn: `.task(id: blinkKey)` với `blinkKey = "\(state)-\(windowVisible)-\(isActive)-\(reduceMotion)"` (DuckStageView.swift:45, 406-409) — đổi id huỷ task cũ, `blinkLoop` guard `blinkRuns`.
- Accessibility: `.accessibilityHidden(true)` + `.allowsHitTesting(false)` ngay trên body (DuckStageView.swift:40-41).

### AC2 — Quy luật asset — PASS

- Test source-guard tồn tại và pass: `testTheKitAddsNoPathsOfItsOwn` (Tests/DuckStageTests.swift:250-268) chặn `: Shape`, `SVGPath.path(`, `Path {` trong cả 3 file kit, và assert `DuckArt(pose:` + `DuckPose.preset(` có trong DuckStageView.swift.
- Test provenance pass: `testStageShapesAreTheShippedPaths` (Tests/DuckStageTests.swift:238-248) khớp path của `DuckBodyShape`/`DuckEyeShape`/`DuckSlyEyeShape`/`DuckCrownShape`/`DuckBandShape`/`DuckBrimShape` với `DuckPaths.scaled(...)`, canvas 768.
- Grep độc lập của Tester trên 3 file kit: không có `Path {`, `SVGPath`, `Shape {` (kết quả: "none found").
- Gradient teal 3 stop là asset ship sẵn: DuckShapes.swift:16-21 (stops 0x2CD5C4 / 0x16A094 / 0x0C625B); doorway `FillStyle(eoFill: true)` tại DuckMark.swift:97 và 161; `slyEye` layer tại DuckMark.swift:104-107.

### AC3 — API cũ nguyên vẹn — PASS

- `git diff --stat f6b4716c..b307112f` chỉ gồm: DuckStage.swift (+199), DuckStageView.swift (+429), DuckStageDemo.swift (+82), Tests/DuckStageTests.swift (+300), project.pbxproj (+16), developer report (+41). **Không file cũ nào bị sửa** — DuckShapes.swift, DuckMark.swift, DuckScene.swift vắng mặt trong diff, nên signature của `DuckMark`/`M DuckScene`/`DuckShapes` không thể đổi.
- Tất cả test cũ pass trong full gate (AC4), trong đó có RevealMotionTests/ContrastTests pin hành vi cũ.

### AC4 — Tests — PASS

- Narrow: `xcodebuild test -only-testing:VibeduckTests/DuckStageTests PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost` → `Test Suite 'DuckStageTests' passed ... Executed 15 tests, with 0 failures`, `** TEST SUCCEEDED **`.
- Full gate: `bash scripts/test.sh` (background process, exit code 0) → `Test Suite 'All tests' passed ... Executed 1234 tests, with 0 failures (0 unexpected) in 46.053s`, `** TEST SUCCEEDED **`; các bước sau đều `ok`: appcast writer, release dry run, re-sign refusal sweep, copy tables (638 keys), localization literals (373 vi keys, 462 copy literals), docs anchors (640 anchors, 2 warning đã tồn tại từ trước về EnginePin.swift trong doc historical — không phải regression), batch test picker; kết thúc `all green`.
- Pin coverage đủ theo yêu cầu: pose transform từng state (`testAgentPresetPerState`, `testEveryAgentPresetIsDistinct`), standard eye+hat rule (`testStandardPresetWearsNoHatAndKeepsTheRoundEye` — hatOpacity 0, hatOffsetY -320, slyEye 0), Reduce Motion (`testReduceMotionHoldsEveryTransformAtRest` — lean/bodyRotation/brimRotation/hatRotation = 0), arming geometry (`testArmingStartsUnwornAndLandsOnThePreset` — -320/0 opacity/hatTilt 10/pivots 505,215 và 507,215 trên 768), prop mapping (`testStatesPickTheModeProp`), loop/one-shot length (`testLoopsAndOneShotLengths`, `testTheStageCyclesMatchTheBrief`), gating (`testHiddenInactiveOrReducedStageNeverRunsFrames`, `testProgressBoundSneakDoesNotLoop`, `testBlinkRunsOnlyOnAVisibleIdleStage`), path provenance (`testStageShapesAreTheShippedPaths`, `testTheKitAddsNoPathsOfItsOwn`).

### AC5 — Git hygiene — PASS

- 2 commit, conventional format: `940f5233 feat(agent-mode): add the duck animation kit`, `b307112f docs(reports): record the phase A kit implementation`.
- `Vibeduck.xcodeproj/project.pbxproj` nằm trong commit kit (+16 dòng): pbxproj diff chứa cả 4 file reference/build file (DuckStage, DuckStageView, DuckStageDemo, DuckStageTests).
- KHÔNG push: `git status -sb` → `## main...origin/main [ahead 2]`, `git rev-list --count origin/main..HEAD` = 2.
- `DuckStageDemo` không bị tham chiếu ngoài kit: grep toàn Sources/ + Tests/ chỉ trả về chính file demo; comment trong demo khẳng định "Nothing in the app calls this view".

### AC6 — C11 exempt — PASS

Diff `f6b4716c..b307112f` không chạm transform, packaging, signing, install, register: toàn bộ file mới thuộc `Sources/Features/AgentMode/` + `Tests/` + pbxproj + report. Không file nào trong `Sources/Conversion/` hay Core pipeline. **Batch-test không cần cho wave này.**

## Remaining risks ghi nhận cho QC

1. **Stage dành 12% diện tích cho prop corner** (`duckSide = size * 0.88`): ở size mini Phase C (16–18 pt) nhân vật sẽ nhỏ hơn size danh nghĩa ~12%; Developer đề nghị tăng size truyền vào thay đổi kit. Chưa kiểm trên bề mặt thật.
2. **Radar/zzz/badge chưa đối chiếu trên bề mặt thật**: radar lệch lên đầu (`+0.14, -0.22 * size`), zzz góc trên-trái, badge góc dưới-phải — Phase A chưa gắn UI nào nên chưa có screenshot regression; Designer cần pass lại ở Phase B/C.
3. `success` preset có `offsetY = -2` (pose tĩnh lệch nhẹ); một dòng trong `DuckPose.preset` nếu Designer muốn đứng hẳn 0.
4. Docs anchors gate có 2 warning pre-existing về `Sources/Core/EnginePin.swift` được quote trong doc historical (ADR-0001, compatibility-model) — đã tồn tại trước wave này, không phải regression của Phase A.

Status: DONE
Summary: Phase A kit passes all six acceptance criteria: the additive API matches the designer brief, every pose renders through the shipped DuckArt paths (source-guard test in place and green), old APIs are untouched by diff, 15/15 narrow tests and the full 1234-test gate are green, commits are local-only with pbxproj included, and the diff never touches the convert pipeline.
Concerns: The 88% character scale inside the stage and the radar/zzz/badge placements are unverified on a real surface until Phase B/C attach the stage to UI; flagged for a Designer pass.
