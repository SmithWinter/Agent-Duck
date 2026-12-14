# Tester — Phase D verify độc lập (wave 19: duck walk-on + checklist + setup header)

- Ngày: 2026-12-14 22:05 (Asia/Saigon)
- Vai trò: Tester — chỉ đọc nguồn, chạy lệnh verify, ghi báo cáo. Không sửa code, không commit, không push.
- Đối象 verify: commit `f98c9920` (feature) + `fd15ab54` (docs report), diff `git diff e793202a..HEAD`, ahead `origin/main` 2 commit chưa push (đã kiểm: `git rev-list --count origin/main..HEAD` = 2, `git status` sạch trước gate).
- Nguồn đối chiếu: [plan.md](../261214-2002-agent-duck-animation/plan.md) Phase D, [designer brief](designer-261214-2005-duck-animation-phases-brief.md) mục Phase D (D1/D2/D3), [developer report](developer-261214-2145-phased-setup.md).
- Diff scope: `git diff --name-only e793202a..HEAD` = `Sources/Features/Intro/IntroView.swift`, `Sources/Features/Setup/SetupView.swift`, `Sources/UserModeView.swift`, `Tests/FirstRunStageTests.swift`, `Vibeduck.xcodeproj/project.pbxproj`, `plans/reports/developer-261214-2145-phased-setup.md`. Không có file nào khác.

## Kết quả từng AC

### AC1 (D1 walk-on) — PASS

Bằng chứng nguồn (`Sources/Features/Intro/IntroView.swift`):

- `IntroWalkOn` pin đúng con số: `stepCount = 4`, `stepDuration = 0.175`, `stepLift = 4`, `startOffsetX = -90`, `railFade = 0.25`, `railWidth = 200`, `totalDuration = 4*0.175 + 0.25 = 0.95 s`; `offsetX(step:)` = `-90 * (1 - step/4)` nên `offsetX(4) = 0` và clamp hai đầu (được test pin thêm ở `offsetX(step: 9) = 0`, `offsetX(step: -3) = -90`).
- `walkOn()` (dòng ~100): guard `!reduceMotion, !hasWalkedOn, currentPage == 0`; đặt `hasWalkedOn = true` ngay khi bắt đầu nên bấm Back về trang 0 không replay; `.task { await walkOn() }` gắn ngoài `currentPage` (không có `id:`) nên lật trang không khởi động lại. 4 bước: lift 4pt `.easeOut` nửa đầu, dịch ngang `.easeInOut` cả bước, đáp `.easeIn` nửa sau; sau đó `walking = false` (về `.idle`) và ray fade 0.25 s rồi `railShown = false`.
- Ray là overlay: `.overlay(alignment: .bottom) { walkRail }` nằm trong khung `.frame(width: 88, height: 88)` — stage không đổi geometry; `contentSize = NSSize(width: 560, height: 620)` ở dòng 640 không nằm trong diff (chỉ 3 hunk: dòng 27, 54, 256).
- `IntroWalkRail`: `Path` nét đứt `dash [2, 3]`, `Theme.Colors.primary.opacity(0.40)`, rộng 200 pt, `trim` qua `railTrim(offsetX:)` = 0.05 ở chân trái → 0.5 ở tâm, clamp 0…1 — đúng như brief, và là ngoại lệ trang trí có tiền lệ `RouteRun` (`Sources/Features/Animation/RouteRun.swift:11`).
- Pose theo trang: `IntroTourDuck.state(page:resting:)` — trang 1, 2 → `.working`; trang 3 → `resting ? .idle : .success`; hero → `.idle`. `prop(page:agent:)`: trang 1 → `.crate` (agent) / `.puzzle` (standard); trang 2 → `.gear`; còn lại `.none`. Trang 3 hạ về `.idle` qua `settlePage()` sau đúng `DuckState.success.oneShotDuration`. `scaleEffect` trang 0 = 1, trang 1–3 = `stepScale 0.58` trong khung 88 pt không đổi.
- Kết thúc `.idle` 88×88 + chớp mắt: `.idle` của kit tự blink (`blinkEvery = 6.0`, `blinkClosed = 0.06` ở `DuckStage.swift:172-173`).
- Reduce Motion: `walkOn()` guard `reduceMotion` → `walkX = 0`, không bật `railShown`; `Pulse`/`Drift` tự tắt khi RM (`Motion.swift`: `scaleEffect(reduceMotion ? 1 : …)`, `offset(y: reduceMotion ? 0 : …)`); `markTilt` trả 0 khi RM (dòng 164-165); `resting: pageRested || reduceMotion` để trang 3 không nháy pose. Vịt tĩnh ở tâm từ frame đầu.

### AC2 (D2 checklist) — PASS

Bằng chứng nguồn (`Sources/UserModeView.swift`):

- `FirstRunDuck.size = 40`; `checklistHeader` thay `Image(systemName: "shippingbox")` 24×24 + `Drift` bằng `DuckStageView(state: duckPose, look: .followMode, size: 40)` + `.rotationEffect(.degrees(waveAngle))`. Code chết `emptyFloat` và animation 4.8 s trong `.onAppear` bị xoá (đúng như developer report FINDINGS 9).
- Vẫy một lần: `waveAngles = [-4, 4, 0]`, `waveDuration = 0.55`, mỗi chặng `waveStep = 0.55/3 ≈ 0.183 s` với `Theme.Motion.gentle`, qua `.task { await greet() }` — chạy khi checklist lần đầu hiện; kết thúc đúng 0°.
- Nhịp `.success` đúng một lần khi `setup.isComplete` lật false→true: `.onChange(of: setup.isComplete)` + `FirstRunDuck.shouldCelebrate(setupComplete: complete, celebrated: hasCelebrated)` = `setupComplete && !celebrated`; `hasCelebrated = true` chốt trong `celebrate()`. `.onChange` không fire giá trị khởi tạo nên máy đã setup xong khi mở app không bị nhảy lúc mở. `celebrationLength = DuckState.success.oneShotDuration` rồi về `.idle`.
- Viền focus: `.background { RoundedRectangle(...).strokeBorder(Theme.Colors.primary.opacity(0.18), lineWidth: 1).opacity(open ? 1 : 0) }` trên hàng đang mở (dòng ~1609-1616) — nằm trong padding, không đẩy chữ.
- `StepBadge` và cấu trúc `checklistCard` nguyên vẹn: `git diff … UserModeView.swift | grep -c StepBadge` = 0 (không đụng).
- Reduce Motion: `greet()` và `celebrate()` đều guard `!reduceMotion` → vịt đứng `.idle` ngay, không vẫy, không nhảy `.success`.

### AC3 (D3 setup) — PASS (một điểm diễn giải so với câu chữ AC, khớp với brief)

Bằng chứng nguồn (`Sources/Features/Setup/SetupView.swift`):

- Header có `DuckStageView(state: duckState, look: .followMode, size: SetupDuck.size, prop: …)` đặt trên `CopyText("setup.header.title")`; `SetupDuck.size = 52` — nửa dưới dải 52–56 của brief (biên an toàn), không thêm padding dọc. Cửa sổ giữ `.frame(minWidth: 540, minHeight: 600)` (dòng 96, không đổi).
- State map `SetupDuck.state(preparing:checking:engineFailed:celebrating:)` đúng thứ tự: `preparing || checking → .working` (prop `.radar` ở agent / `.gear` ở standard qua `SetupDuck.prop`), `engineFailed → .fail` tĩnh, `celebrating → .success`, còn lại `.idle`. Lưu ý: điều kiện `engineFailed` là `readinessRow == .failed && flow.step == .engine` — hẹp hơn câu chữ AC ("readinessRow == .failed") nhưng khớp chính xác với brief D3 ("bước đang mở là `.engine` bị lỗi"), nên chấm PASS và ghi chú rõ.
- Cú nhảy móc vào nhánh có sẵn `.task(id: current)` cạnh `flow.stepCompleted()` → `celebrate()` một nhịp `celebrationLength` (0.65 s) rồi về `.idle`; không thêm timer mới vào flow.
- `SetupWelcome`: `DuckStageView(size: 96)`, `welcomeArrival = .success` → `settleDuck()` một lần → `welcomeRest = .idle` one-shot. Entrance giữ `scaleEffect(settled || reduceMotion ? 1 : 0.85)` + `opacity` với `withAnimation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion))` — RM → `Theme.Motion.fade` 0.15 s và bỏ scale 0.85→1 (`Tokens.swift:22,26-30`). Đúng AC3 RM.

### AC4 (Wave 13 S2 bảo toàn) — PASS

- `git diff e793202a..HEAD --name-only` không có `SetupFlow.swift`, `App.swift`, `IntroDecision.swift`, `IntroRecords.swift`, `IntroWindow` (0 dòng). `showIfDue` không xuất hiện trong diff IntroView (`grep -c` = 0).
- Test `testFinishingWithImportHoldsTheBriefingUntilTheSheetCloses` còn nguyên bản tại `Tests/SetupFlowTests.swift:72` và xanh trong gate (toàn bộ `VibeduckTests.xctest` 1265/0, xem AC7 — trong đó có SetupFlowTests).

### AC5 (Kit rule + accessibility) — PASS

- `git diff e793202a..HEAD -- Sources/ | grep '^+' | grep -E "Path \{|SVGPath|Shape"` ra đúng 1 hit: `Path {` trong `IntroWalkRail` — ngoại lệ ray nét đứt trang trí có tiền lệ `RouteRun` (`Sources/Features/Animation/RouteRun.swift:11`), đúng như cho phép. Không có `SVGPath`, không `Shape` mới nào vẽ duck.
- `DuckStageView(` xuất hiện ở cả 3 màn: IntroView 1 lần (hero/steps), UserModeView 1 lần (checklistHeader), SetupView 2 lần (header + SetupWelcome). Mọi pose đều qua kit.
- Kit tự ẩn: `DuckStageView.body` có sẵn `.accessibilityHidden(true)` + `.allowsHitTesting(false)` (`DuckStageView.swift:50-51`) nên cả 3 màn đều thoả mãn mà không thêm modifier thừa.
- `announce(...)` và nhãn accessibility không đổi: `UserModeView.swift:131,793`, `SetupView.swift:122,650` không nằm trong diff.

### AC6 (Narrow) — PASS

Lệnh đã chạy:

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' \
  -derivedDataPath .build/test-dd -only-testing:VibeduckTests/FirstRunStageTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost
```

Output thật: `Test Suite 'FirstRunStageTests' passed … Executed 16 tests, with 0 failures (0 unexpected) in 0.013 (0.022) seconds` — `** TEST SUCCEEDED **`, exit 0. `grep -c "func test" Tests/FirstRunStageTests.swift` = 16. Tổng gate 1265 = Phase C 1249 + 16 đúng bằng số test mới (xem AC7).

### AC7 (Full gate) — PASS

Lệnh đã chạy: `bash scripts/test.sh` (log đầy đủ: `.build/test-gate-261214-2153.log`). Output thật:

- `Test Suite 'VibeduckTests.xctest' passed … Executed 1265 tests, with 0 failures (0 unexpected) in 41.864 seconds`; `Test Suite 'All tests' passed … 1265 tests, 0 failures`; `** TEST SUCCEEDED **`; 122 suite con đều `with 0 failures`.
- Các step còn lại đều `ok`: appcast writer, release dry run ("a dry run publishes nothing"), re-sign refusal sweep, copy tables (639 keys), localization literals (cả hai pipeline), docs anchors (640 anchors in 51 docs, 2 warnings lịch sử), batch test picker. Kết log: `all green`, `GATE_EXIT=0`.
- Sau gate: `git status --short` trống (cây sạch) → `xcodegen generate` trong gate không làm pbxproj dirty, nghĩa là pbxproj đã được commit đúng trong `f98c9920`. `git rev-list --count origin/main..HEAD` vẫn = 2 (chưa push).

### AC8 (Copy parity) — PASS

- Không có key copy mới trong diff: `git diff … -- Sources/ | grep '^+' | grep -oE '"(setup|main|intro|tour)\.[a-zA-Z0-9.]+"'` không ra key nào (các key hiện dùng như `setup.header.title`, `main.onboard.title` đã có sẵn, không phải dòng thêm mới).
- Lệnh: `python3 -I scripts/gen-copy.py --check` → output thật: `ok copy tables match the JSON (639 keys)`, exit 0 — khớp Developer báo 639 key.

### AC9 (Commit hygiene) — PASS

- `git log --format="%H %s" e793202a..HEAD`: `fd15ab54 docs(reports): record the phase D implementation trail`, `f98c9920 feat(first-run): walk the duck through the tour and setup` — 2 commit, conventional, thể mệnh lệnh, mỗi commit một ý.
- `git log --format="%B" e793202a..HEAD | grep -iE "co-authored-by|generated by mistral|generated by vibe"` → không có trailer AI nào.
- `git show --stat f98c9920` có cả `Tests/FirstRunStageTests.swift` (173 dòng) và `Vibeduck.xcodeproj/project.pbxproj` (+4) trong cùng commit feature. Diff pbxproj đúng 4 dòng (buildfile, fileref, group child, sources phase) của file test mới.
- ahead 2, chưa push (đã kiểm ở đầu và sau gate).

### AC10 (C11) — PASS

- `git diff e793202a..HEAD --name-only` không chứa `Sources/Core/**` hay `Sources/Conversion/**` nào → không đụng transform/packaging/ký/install/register → batch-test không bắt buộc theo C11. Không vi phạm, không cần dừng.

## Ghi chú đối chiếu (không phải PASS sẵn — đã tự kiểm)

1. **2 phương án dự phòng layout D3 có thật trong developer report**: OBJECTIONS 1 của [developer report](developer-261214-2145-phased-setup.md) nêu đúng 2 phương án "hạ xuống 44–48 pt (ngoài dải brief, cần PM duyệt)" hoặc "bỏ 8 pt spacing của VStack header khi có duck". Developer chọn 52 pt (biên an toàn trong dải 52–56). Xác nhận: có thật.
2. **Docs anchor lệch — xác nhận bằng tay**: `docs/features/animation.md:64` trỏ `IntroView.swift:65` (thực tế dòng 65 là `.background(arrowKeys)`, `Pulse` thật ở `IntroView.swift:80`) và `UserModeView.swift:370` (Pulse thật ở `:374`); `animation.md:67` trỏ `UserModeView.swift:1715` (StampIn thật ở `:1787`); `docs/features/setup.md:99` trỏ `SetupView.swift:56/129/716/700` đều lệch so với nội dung thật (ví dụ `:56` nay là `SigningStage`, `header` nay ở ~`:141`, `SetupWelcome` nay ở ~`:745`). Đây là finding đã được PM tiếp nhận và lên lịch docs wave riêng trước release 3.0.20 — không FAIL. `check-docs-anchors` vẫn xanh (640 anchors, 2 warnings) vì lint chỉ kiểm biên, đúng như giải thích.
3. **Layout 540×600 chưa verify bằng mắt** (remaining risk, không FAIL): test host windowless không kiểm được GUI; duck 52 pt + spacing làm header cao thêm ~60 pt. Cần Designer pass trước publish.
4. **Walk-on thật chưa xem được bằng mắt** (remaining risk, không FAIL): các con số đã pin bằng test, nhưng độ mượt 4 bước và ray mờ dần chỉ đánh giá được khi chạy app thật.

## Câu hỏi chưa giải quyết

Không có câu hỏi chặn. Hai remaining risk ở trên (đo layout 540×600 bằng mắt, xem walk-on thật) đã được ghi nhận cho Designer/PM pass trước publish 3.0.20.

Status: DONE
Summary: Cả 10 AC của Phase D đều PASS bằng bằng chứng thật — nguồn pin đúng thông số D1/D2/D3, kit rule giữ nguyên (chỉ 1 Path ngoại lệ ray nét đứt có tiền lệ RouteRun), FirstRunStageTests 16/16 xanh, full gate `bash scripts/test.sh` exit 0 với 1265 test/0 failure và cây sạch sau gate, copy parity 639 key, 2 commit sạch trailer, diff không đụng Core/Conversion nên C11 miễn batch-test.
Concerns/Blockers: không có blocker. Remaining risk ghi nhận: layout SetupView 540×600 và walk-on thật chưa được kiểm bằng mắt trên test host windowless (đã có 2 phương án dự phòng trong developer report); docs anchor ở `docs/features/{animation,setup,intro}.md` đã lệch dòng — đã được PM tiếp nhận, xử lý ở docs wave riêng trước 3.0.20.
