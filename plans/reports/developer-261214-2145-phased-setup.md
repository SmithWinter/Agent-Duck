# Developer — Phase D: Setup / lần chạy đầu (wave 19)

- Ngày: 2026-12-14 21:45 (Asia/Saigon)
- Vai trò: Developer (implement, viết test, chạy gate, commit local — không push/tag/PR)
- Commit: `f98c9920 feat(first-run): walk the duck through the tour and setup`
- Nguồn: [designer brief](designer-261214-2005-duck-animation-phases-brief.md) mục Phase D, [plan.md](../261214-2002-agent-duck-animation/plan.md) Phase D, kit Phase A (`DuckStage.swift`, `DuckStageView.swift`)

## FINDINGS

1. **Ba bề mặt, ba luật thuần, một nguồn pose.** Mỗi màn có đúng một hàm thuần quyết định pose, view chỉ đọc nó: `IntroTourDuck.state(page:resting:)` / `.prop(page:agent:)` cho tour ([IntroView.swift:355](../../Sources/Features/Intro/IntroView.swift:355)), `RecentConversions.FirstRunDuck` cho checklist rỗng ([UserModeView.swift:1458](../../Sources/UserModeView.swift:1458)), `SetupDuck.state(preparing:checking:engineFailed:celebrating:)` / `.prop(_:agent:)` cho checklist setup và màn welcome ([SetupView.swift:891](../../Sources/Features/Setup/SetupView.swift:891)). Không pose nào được vẽ tay: mọi hình là `DuckStageView` (DuckArt + `DuckPose.preset`), đường ray là ngoại lệ trang trí có tiền lệ `RouteRun`.

2. **D1 — walk-on một lần, không replay.** `IntroWalkOn` ([IntroView.swift:394](../../Sources/Features/Intro/IntroView.swift:394)) pin các con số của brief: 4 bước × 0.175 s + 0.25 s ray mờ = **0.95 s**, xuất phát `offsetX = -90`, bước cuối về đúng 0 (chỗ `DuckMark` cũ đứng), mỗi bước nhấc 4 pt (`easeOut` lên / `easeIn` xuống) trong khi dịch ngang `easeInOut`. Cờ `hasWalkedOn` đặt `true` ngay khi entrance bắt đầu, nên bấm Back về trang 0 không diễn lại; `.task` gắn ngoài `page` nên lật trang cũng không khởi động lại. Trang 0 giữ khung 88×88 cũ, trang 1–3 `scaleEffect 0.58` (~51 pt) như brief.

3. **D1 — đường ray là overlay, không đổi stage geometry.** `IntroWalkRail` vẽ `Path` nét đứt `dash [2,3]`, màu `primary.opacity(0.40)`, rộng 200 pt, `trim` = `IntroWalkOn.railTrim(offsetX:)` nên vệt luôn kết thúc ở chân vịt (0.05 khi chờ, 0.5 khi tới tâm). Nó nằm trong `.overlay(alignment: .bottom)` của khung 88 pt nên **không** làm cửa sổ 560×620 hay khoảng cách dọc của `stage` thay đổi một pt nào.

4. **D1 — pose theo bước.** Trang 1 `.working` + crate (agent) / puzzle (standard); trang 2 `.working` + gear (gear của kit tự quay quanh trục, không phải nghiêng vỏ — chọn đạo cụ gear như brief); trang 3 `.success` rồi `settlePage()` hạ về `.idle` sau đúng `oneShotDuration` (0.65 s) để nút `Let's Get Started` nằm dưới vịt đứng yên. `markTilt` (−3/+3) và `Pulse/Drift` mỗi lần lật trang giữ nguyên như cũ.

5. **D1 — Reduce Motion.** Không walk-on, không ray (`railShown` không bật), không Pulse/Drift (hai modifier này vốn tự tắt), không slide trang (transition đã là `.opacity`). Vịt tĩnh ở tâm ngay từ frame đầu; tôi truyền `resting: pageRested || reduceMotion` để trang 3 **không nháy** pose `.success` một frame trước khi hạ — chi tiết nhỏ nhưng nếu thiếu thì RM vẫn thấy một nhịp đổi pose.

6. **D2 — vịt 40 pt thay `shippingbox`.** `FirstRunDuck.size = 40`, pose nghỉ `.idle`; thay `Image(systemName: "shippingbox")` + `Drift` bằng `DuckStageView` + `.rotationEffect(waveAngle)`. Vẫy chào 1 lần: `waveAngles [-4, 4, 0]`, mỗi chặng `0.55/3 ≈ 0.183 s` (`Theme.Motion.gentle`), tổng 0.55 s, kết thúc đúng 0° nên vịt không dừng ở tư thế nghiêng. Cột 360 pt vẫn còn ~312 pt cho khối chữ (40 + 8 spacing), tiêu đề không xuống quá 2 dòng.

7. **D2 — nhịp `.success` đúng một lần.** `FirstRunDuck.shouldCelebrate(setupComplete:celebrated:)` chỉ đúng khi `false → true` và chưa ăn mừng; `hasCelebrated` chốt lại nên mọi lần view đọc lại `setup.isComplete` không nhảy lại. Chọn `.onChange` (chứ không phải `.task` khởi tạo) để một máy **đã** setup xong trước khi checklist hiện không bị nhảy ngay lúc mở — nó chỉ vẫy chào.

8. **D2 — viền focus.** Hàng đang mở nhận `.background { RoundedRectangle(radius: md).strokeBorder(primary.opacity(0.18)) }` ([UserModeView.swift:1616](../../Sources/UserModeView.swift:1616)), ẩn khi `open == false`; `StepBadge`, `checklistCard`, nhãn/giá trị accessibility và nút `ChecklistPillButtonStyle` không đổi. Viền nằm trong padding của hàng nên không đẩy chữ.

9. **D2 — dọn code chết.** `@State emptyFloat` và `withAnimation(.easeInOut(4.8)) { emptyFloat += 2 }` trong `onAppear` của `firstRunChecklist` bị xoá vì `Drift` duy nhất dùng nó đã biến mất; để lại sẽ là một animation chạy 4.8 s không vẽ gì. Đây là dòng duy nhất tôi chạm ngoài khoảng 1436–1573 mà brief khoanh (khai báo state hỗ trợ của chính checklist).

10. **D3 — header 52 pt + một nhịp `.success`.** `SetupDuck.size = 52` (nửa dưới của dải 52–56 brief cho phép) đặt trên `CopyText("setup.header.title")`, không thêm padding dọc. Thứ tự luật: `preparing || checking → .working` (radar ở agent mode, gear ở standard) → `engineFailed → .fail` tĩnh → `celebrating → .success` → `.idle`. Cú nhảy móc vào đúng nhánh có sẵn trong `.task(id: current)` (cạnh `flow.stepCompleted()`), không thêm timer mới nào vào flow.

11. **D3 — `engineFailed` hẹp hơn "readiness failed".** Brief yêu cầu `.fail` khi *bước đang mở* là `.engine` bị lỗi, nên điều kiện là `readinessRow == .failed && flow.step == .engine`; một engine hỏng nằm sau bước signing không kéo vịt cụp theo người dùng sang màn khác.

12. **D3 — `SetupWelcome` nâng cấp thật, không giữ `DuckMark`.** Chi phí là một `@State` + một `.task` 0.65 s nên tôi làm theo brief: `DuckStageView(size: 96, .success → .idle)`. Hiệu ứng vào cũ (`scaleEffect 0.85 → 1` + `opacity`) giữ nguyên, RM vẫn chỉ fade như trước. Không có rủi ro chặn flow vì đây là view cuối, sau khi `finish` đã chạy.

13. **Bảo toàn Wave 13 S2.** Không một dòng nào trong `SetupFlow.swift`, `IntroDecision.swift`, `IntroRecords.swift` bị sửa; `finish(openImport:)`, `importClosed()`, `IntroWindow.showIfDue()`, `IntroRecords` đánh dấu trước khi mở đều nguyên bản. `SetupFlowTests` (14 case, gồm `testFinishingWithImportHoldsTheBriefingUntilTheSheetCloses`), `IntroDecisionTests` (22 case), `IntroWindowChromeTests` (5 case) xanh trong gate.

14. **Accessibility.** Cả ba `DuckStageView` đều `.accessibilityHidden(true)` + `.allowsHitTesting(false)` từ kit (không thêm modifier thừa). `announce(_:)`, `accessibilityLabel/Value` của `checklistRow`, `engineHeader`, `accessibilityAddTraits(.isHeader)` giữ nguyên.

15. **Copy:** không thêm key nào. `setup.preparing.caption` là tuỳ chọn và không có UI nào đọc (dòng caption dưới header khi `preparing` không có trong brief thực thi), nên thêm sẽ là key chết kèm ràng buộc parity 4 biến thể — cùng lý do Phase C đã bỏ key unreachable. `gen-copy.py --check` xanh (639 key) trong gate.

16. **Docs anchor drift do chính thay đổi này.** Ba file nguồn dài ra nên một số anchor trong `docs/` trỏ lệch nội dung dù vẫn nằm trong file: `IntroView.swift:65` (Pulse) và `UserModeView.swift:1715` (StampIn) trong [animation.md](../../docs/features/animation.md:64), cùng các mốc `SetupView.swift:56/129/716` trong [setup.md](../../docs/features/setup.md:99). `scripts/check-docs-anchors` xanh (640 anchor, 2 warning lịch sử) vì lint chỉ kiểm biên, nhưng con số đã cũ — cần một lượt `docs(...)` riêng. Tôi **không** sửa docs vì file list của brief không có `docs/`.

## TESTS

- Test mới: `Tests/FirstRunStageTests.swift` — **16 case**, pin cả ba luật: pose từng trang tour (0 `.idle`, 1–2 `.working`, 3 `.success` rồi `.idle` khi `resting`), `hopsOnArrival` đúng trang 3; prop từng trang theo mode; walk-on 4 bước/0.175 s/tổng 0.95 s, `offsetX(0) = -90` → `offsetX(4) = 0` đơn điệu và clamp hai đầu; `railTrim` = 0.05 ở chân trái → 0.5 ở tâm và kẹp 0…1; gait theo mode (`.sneaking` / `.working`); khung 88 pt × 0.58 = 51.04; checklist 40 pt, `rest`/`celebration`, `shouldCelebrate` đủ 4 tổ hợp, bảng sóng `[-4, 4, 0]` + 0.55 s; header setup `working`/`fail`/`success`/`idle` theo đúng thứ tự ưu tiên, prop theo mode, dải 52–56 + welcome 96, `welcomeArrival`/`welcomeRest`, `celebrationLength` 0.65.
- Chạy hẹp trước: `xcodebuild test -only-testing:VibeduckTests/FirstRunStageTests` → **16/16 pass** (0.018 s).
- `xcodegen generate` → `Vibeduck.xcodeproj/project.pbxproj` chỉ thêm 4 dòng của `FirstRunStageTests.swift`, nằm trong **cùng commit** feature (bài học pbxproj dirty trước gate).
- Gate đầy đủ `bash scripts/test.sh` → **all green, exit 0**: `xcodegen` khớp pbxproj đã commit, **1265 test / 0 failure** (45.0 s), appcast writer, release dry run, re-sign sweep, copy tables 639 key, localization literals, docs anchors 640, batch test picker. Cây sạch sau gate (`git status` trống).
- So với Phase C (1249 test): +16 đúng bằng số test mới, không đổi hành vi test cũ.
- **Không chạy batch-test**: diff chỉ chạm `Sources/Features/{Intro,Setup}` + `Sources/UserModeView.swift` (UI) + `Tests/`, không đụng transform/packaging/signing/install/register → C11 miễn.
- Chưa kiểm bằng mắt: chưa chạy app xem hình ở 540×600 (setup) / 560×620 (intro), sáng/tối, standard/agent, RM bật/tắt. Xem OBJECTIONS 1 và 2.

## OBJECTIONS

1. **Rủi ro layout D3 chưa đo được bằng máy.** Duck 52 pt + spacing 8 pt làm header cao thêm ~60 pt trong cửa sổ 540×600. Brief giao việc đo cho Tester ở trạng thái mở step `.signing` (leg `signIn`). Nếu Tester thấy nút primary rơi khỏi viewport ở cỡ chữ mặc định thì hai phương án đã sẵn: hạ xuống 44–48 pt (ngoài dải brief, cần PM duyệt) hoặc bỏ 8 pt spacing của `VStack` header khi có duck. Tôi chọn 52 — biên an toàn nhất còn nằm trong dải — chứ không tự ý vượt dải.
2. **Chưa có bằng chứng thị giác cho walk-on.** Các con số đã pin, nhưng nhịp 4 bước trên đường ray 200 pt (và việc ray không cắt vào chữ của hero) chỉ đánh giá được bằng mắt. Đề nghị PM chạy app một lần trước khi ship 3.0.20.
3. **Trang 2 dùng gear của kit** (gear tự quay 4 s/vòng) chứ không phải "nghiêng ~3°" theo nghĩa pose nghiêng. Brief ghi `.working` + prop gear + nghiêng nhẹ 3°; nghiêng 3° đã có sẵn ở `markTilt` (−3 trang 1, +3 trang 2) nên tôi không thêm một phép nghiêng thứ hai lên cùng con vịt. Ghi nhận là diễn giải, không phải bỏ sót.
4. **Docs anchor đã lệch** (FINDINGS 16) vì file list không cho sửa `docs/`. Cần một commit `docs(features)` cập nhật `animation.md` + `setup.md` + `intro.md` nếu PM muốn docs đúng số dòng tại thời điểm ship.
5. **`emptyFloat` bị xoá ngoài khoảng dòng brief khoanh** (FINDINGS 9): khai báo state ở dòng 1014 chứ không phải trong 1436–1573. Nếu PM muốn tuyệt đối không chạm ngoài khoảng đó thì phải giữ lại một animation chết — tôi cho rằng xoá là lựa chọn đúng.

Status: DONE
Summary: Ba khoảnh khắc D1/D2/D3 đã gắn duck qua kit — tour có walk-on 0.95 s một lần + pose theo từng bước, checklist rỗng có vịt 40 pt vẫy/hop và viền focus, setup có vịt 52 pt theo trạng thái + welcome hop; 16 test pin ba luật pose, gate `bash scripts/test.sh` xanh (1265 test, 0 failure), commit local `f98c9920` không trailer AI.
Concerns/Blockers: chưa đo layout 540×600 bằng mắt (rủi ro nút primary ở step `.signing`) và chưa xem walk-on thật; docs anchor trong `docs/features/*` đã lệch dòng nhưng ngoài file list của brief nên để lại một commit `docs(...)` riêng.
