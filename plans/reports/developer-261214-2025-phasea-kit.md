# Developer report — Phase A, Duck Animation Kit (wave 16)

- Ngày: 2026-12-14 20:25 (Asia/Saigon)
- Vai trò: Developer
- Scope: Phase A của [plan.md](/Users/merlindumbledore/Projects/Vibeduck/plans/261214-2002-agent-duck-animation/plan.md), theo [designer brief](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-2005-duck-animation-phases-brief.md)
- Trạng thái: xong phần kit, commit local, chưa push/tag/PR

## FINDINGS

**API đã thêm, không đổi API cũ.** `DuckMark`, `DuckScene`, `DuckShapes`, `DuckArt`, `DuckPose.resting` giữ nguyên chữ ký. Phase A chỉ thêm ba file mới trong `Sources/Features/AgentMode/` và một test file:

- [DuckStage.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStage.swift): `DuckState` (6 state), `DuckProp` (8 đạo cụ), `DuckPose.preset(_:hat:reduceMotion:)`, `DuckStageTiming`.
- [DuckStageView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStageView.swift): scene chuẩn một nhân vật + vùng đạo cụ, one-shot success/fail, arming mũ, gating hiệu năng.
- [DuckStageDemo.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckStageDemo.swift): scene mẫu render đủ 6 pose + 7 prop; không được gắn vào UI nào.

**Pose render từ DuckArt thật.** `DuckStageView` chỉ dựng `DuckArt(pose: DuckPose.preset(...))`; preset bắt đầu từ `DuckPose.resting(hat:)` nên canvas 768, gradient teal 3 stop, `DuckBodyShape` với `eoFill` doorway, `slyEye` và fedora (`DuckCrownShape`/`DuckBandShape`/`DuckBrimShape`, `DuckGeometry.hatTilt = 10`) đều là asset ship sẵn. Không có `Shape` mới, không `SVGPath`, không `Path {` trong ba file mới — test source-guard giữ điều này. Không thêm phụ kiện ngoài app (không kính).

**Sáu pose khác nhau bằng transform và yếu tố có sẵn.** `working` nghiêng 4°/1.5° + nhún 1.2s; `success` offsetY -2, brim -5° + hop/ring/shine một lần; `fail` gập thân (1.04/0.94), brim 14°, hat -6°, mắt cụp; `sleeping` co thấp, mắt 0.12, brim 8°, thở 3.2s; `sneaking` bò 8°, squash 1.06/0.90, mũ sụp 12°/6°. Standard look (`hat: false`) luôn `slyEye = 0`, mũ ở rest `-320`/opacity 0.

**Arming mũ.** Mũ rơi từ rest chưa đội (`DuckPose().hatOffsetY == -320`, `hatOpacity 0`) xuống vị trí đội trên `Theme.Motion.durationStamp`; Reduce Motion đội ngay, không chuyển động.

**Gating hiệu năng.** `DuckStageTiming.timelinePaused` là hàm thuần: pause khi Reduce Motion, cửa sổ ẩn (`WindowVisibilityReader`), `isActive == false`, state không loop, hoặc sneak đang bám `progress`. `.idle` không dùng `TimelineView` mà chạy task chớp mắt 6s, huỷ ngay khi cửa sổ ẩn. Success/fail là one-shot, không lặp. Mọi chuyển state dùng `Theme.Motion` (bouncy/snappy/gentle) và rơi về `Theme.Motion.fade` 150ms khi Reduce Motion.

**Accessibility.** Stage `.accessibilityHidden(true)`, `.allowsHitTesting(false)`; không chèn text vào VoiceOver.

## TESTS

- `Tests/DuckStageTests.swift` — 15 test, pass. Pin: preset từng state ở agent look, standard look không mũ/không slyEye, Reduce Motion giữ mọi transform ở 0, arming + `DuckGeometry` pivot/tilt, prop mặc định theo mode, loop/one-shot length, `Theme.Motion` settle + fade fallback, gating ẩn/inactive/reduce/progress, blink, path provenance, source-guard cho gating.
- `bash scripts/test.sh`: `** TEST SUCCEEDED **`, 1234 test, 0 failure; các bước appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals, docs anchors, batch test picker đều qua; kết thúc `all green`.
- `xcodegen generate` đã chạy lại; `Vibeduck.xcodeproj/project.pbxproj` nằm trong commit.

## OBJECTIONS

- **Cover size so với `size` truyền vào.** Stage dành 12% diện tích cho góc đạo cụ (`duckSide = size * 0.88`), nên ở `size` 16–18 pt cho Phase C duck sẽ nhỏ hơn kích thước danh nghĩa khoảng 12%. Nếu Designer thấy nét mũ mảnh ở mini size, cách xử lý là tăng `size` truyền vào chứ không đổi kit.
- **Radar/zzz/badge đè lên stage.** Radar lệch lên đầu (`+0.14, -0.22 * size`), `zzz` ở góc trên-trái, badge ở góc dưới-phải; chưa đối chiếu screenshot regression vì Phase A chưa gắn UI. Designer nên audit ở Phase B/C khi có bề mặt thật.
- **`success` preset có `offsetY = -2`** để pose tĩnh khác idle; nếu Designer muốn pose tĩnh đứng hẳn ở 0 thì đây là một dòng trong `DuckPose.preset`.
- Không thấy rủi ro nào với dữ liệu convert: Phase A không chạm transform/packaging/signing/install/register nên không cần batch-test (C11).

Status: DONE
Summary: Phase A kit is implemented additively on the shipped duck art, with 15 pinned unit tests, a green full gate of 1234 tests, and a local commit only.
Concerns: The 88% character size inside the stage and the prop placements need a Designer pass once a real surface uses them in Phase B/C.
