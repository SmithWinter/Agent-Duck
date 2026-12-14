# Developer — Phase B (Main convert flow) hoàn tất

- **Ngày:** 2026-12-14 21:05 (Asia/Saigon)
- **Wave:** 17 — Animation Agent Duck, Phase B "Màn hình chính: convert flow"
- **Brief:** [designer-261214-2005-duck-animation-phases-brief.md](./designer-261214-2005-duck-animation-phases-brief.md) §Phase B
- **Commit:** `662f75a9 feat(main): put the duck through the convert flow` (local, không push)
- **Phạm vi:** rà soát + hoàn thiện commit do run Developer trước để lại (đứt vì provider 503 trước khi chạy gate và viết report)

## Bối cảnh

Run trước đã commit xong `662f75a9` nhưng không kịp chạy `scripts/test.sh` và không viết report. Run này kiểm soát lại toàn bộ commit so với brief, không làm lại từ đầu và **không cần sửa source**: bốn khoảnh khắc B1–B4 đã đúng brief, đúng quy tắc ASSET (mọi pose đi qua `DuckStageView` của kit Phase A, không có path tự chế).

## FINDINGS

### Bốn khoảnh khắc — đối chiếu brief

| Khoảnh khắc | Brief | Trong commit | Kết luận |
|---|---|---|---|
| B1 `EmptyDropCard` | Duck `.idle` cạnh `DropGlyph` (HStack, `Space.md`), chào 1 lần, hover → `.working` + glow, drop → vác kiện | `HStack(spacing: .md)` với `DuckStageView(size: 64)` + `DropGlyph`; `greet()` 0.4s một lần; `stageState` idle→working khi hover/greet; `stageProp` crate/puzzle theo mode, `.none` khi rảnh; `shoulderCargo()` 0.15s sau drop; `showGlow: isTargeted` | Đạt |
| B2 `DuckTrackStrip` | Rail 24 pt trên `PercentLoader`, duck 28 pt đi 6 chặng, nét đứt teal đã qua, chấm check 6 pt `accentGreen`, RM nhảy mốc | `height: 24`, `duckSize: 28`, `duckFraction = stepIndex/total`, dash `primary.opacity(0.45)`, `checkFractions` một chấm mỗi chặng xong; RM `pick(gentle, reduced: nil)`; `accessibilityHidden(true)` | Đạt |
| B3 `DeliveredCard` | Duck `.success` 64 pt + badge check xanh, confetti ở t=0.10s, tem phiên bản `StampIn` sau đó, RM chỉ fade | `head` dùng `DuckStageView(.success, size: 64)` + `checkBadge` 20×20 (nền `surface` rồi mới tint), confetti `.linear(1.1).delay(0.1)`, `signingRow` xếp `versionStamp` cạnh `StatusPill` qua `ViewThatFits`, `StampIn(from: 1.3, tilt: -8, delay: 0.25)` | Đạt |
| B4 `FailedCard` | Lỗi thật: `.fail` 56 pt + badge đỏ 18×18; Xcode: `.idle` + `.gear` 52 pt + wrench vàng, không con dấu; giữ nguyên wave 14 và `cardPicks` | `stageState/stageProp/stageSize` đúng ba nhánh; `statusBadge` 18×18 dùng `surface` rồi stroke; `xmark.seal.fill` chỉ vẽ khi `!vm.needsXcode`; toàn bộ `headline`/`metaText`/`summary`/`technicalDetails`/`LogExcerpt`/`errorReportText` giữ nguyên | Đạt |

### Những điểm đã kiểm tra thêm

- **Quy tắc ASSET:** cả bốn card chỉ gọi `DuckStageView`/`DuckProp`/`DuckState` của kit Phase A. Không file nào tự vẽ path hay tự dựng pose mới.
- **Reduce Motion:** mọi chuyển động mới đều qua `Theme.Motion.pick(...)` hoặc qua kit (kit tự trả pose tĩnh); `greet()` và `shoulderCargo()` thoát sớm khi bật RM; `StampIn` đã tự bỏ scale/tilt khi RM.
- **`cardPicks` và fold wave 14:** `Sources/UserModeView.swift:397` không bị đụng — `false` khi `showingFailureDetails || showsTechnicalDetail`. `Squash` và `Shake` trong `Motion.swift` tự trả về 0 khi RM nên nhịp `failShake` của card vẫn đúng.
- **Chiều cao card (rủi ro 1 của brief):** `DuckTrackStrip` tốn 24 pt nhưng mở thêm một gap `Space.md` (12 pt) và tiết kiệm 5 × 4 pt nhờ hạ spacing của 6 `PhaseRow` từ `sm` xuống `xs`. Tổng tăng thực là **+16 pt**, nằm trong ngưỡng 24 pt brief cho phép, nên quyết định hạ spacing là đúng hướng.
- **Copy:** key `main.delivered.version_stamp` có đủ 4 biến thể, `%@` khớp nhau; `python3 -I scripts/gen-copy.py --check` báo `ok copy tables match the JSON (639 keys)`.
- **Project:** `xcodegen generate` không tạo diff nào — `project.pbxproj` trong commit đã đúng (có `MainConvertStageTests.swift` ở cả ba chỗ build file, file reference và sources phase). Không có file mới nào phát sinh sau commit nên không cần commit bổ sung.

### Khác biệt nhỏ so với brief (giữ nguyên, có lý do)

1. Chấm check trên rail dùng chung nhịp `gentle` (0.35s) của cả strip thay vì `Theme.Motion.micro` (0.18s) riêng — một nhịp cho duck và mốc giữ chúng đi cùng nhau; đổi sang micro sẽ tách hai chuyển động trên cùng rail.
2. Tem phiên bản đáp bằng spring `bouncy` bên trong `StampIn` thay vì `durationStamp` như brief ghi — `StampIn` là modifier dùng chung đã có sẵn, đổi nó sẽ ảnh hưởng mọi nơi đang dùng.
3. Glow khi hover nằm sau duck (tham số `showGlow` của kit) chứ không trải sau cả cặp duck + glyph.
4. Động tác chào và vác kiện dùng pose `.working`/`.sneaking` của kit thay vì xoay `3°`/`squashY 0.92` viết tay — đúng quy tắc ASSET, pose chỉ đến từ kit.

Cả bốn điểm là hệ quả của việc để kit sở hữu motion, không phải thiếu sót chức năng.

## TESTS

`bash scripts/test.sh` — xanh toàn bộ, exit 0.

| Bước | Kết quả |
|---|---|
| xcodegen project | pass, không diff |
| xcodebuild test | **1240 tests, 0 failures**, 71.4s (`** TEST SUCCEEDED **`) |
| appcast writer | pass |
| release dry run | pass |
| re-sign refusal sweep | pass |
| copy tables | pass (639 keys) |
| localization literals | pass |
| docs anchors | pass |
| batch test picker | pass |

Test mới trong commit: `Tests/MainConvertStageTests.swift`, **6 test, tất cả pass** — `testTheDuckSitsOnTheLegInProgress`, `testEachFinishedLegLeavesOneMarkAtItsEnd`, `testTheDropCardLeansInOnAHoverAndShouldersTheCargoOnADrop`, `testTheDropCardCarriesTheModePropOnlyWhileHovering`, `testTheDeliveredCardShowsTheSuccessPose`, `testTheFailedCardFoldsTheDuckAndShowsTheGearForGuidance`.

Acceptance criteria của brief đối chiếu trực tiếp trên xcresult:

1. `RevealMotionTests` pass — symbol pin `puzzlepiece.extension` / `shippingbox.fill` còn nguyên.
2. `FailureMetaTests`, `FailureDetailTests`, `FailureTechnicalDetailTests`, `ConvertingCardSigningStepTests` pass, không sửa assertion nào.
3. `ContrastTests` pass — badge và tem phiên bản đều lót `Theme.Colors.surface` đục trước lớp tint.
4. `bash scripts/test.sh` xanh — done (bảng trên).
5. Kiểm thử tương tác tay ở `800×600` (4 tổ hợp mode/ngôn ngữ/appearance, RM on/off): **chưa chạy được từ môi trường này**, chuyển cho Tester.

C11 không áp dụng: wave này chỉ đụng view, không chạm transform/packaging/signing/install/register.

## OBJECTIONS

1. **AC #4 (tương tác tay) chưa được verify.** Cần Tester chạy: hover → lean, drop → squash + vác kiện → chuyển card; convert 6 bước → duck đi qua 6 mốc + chấm xanh; thành công → confetti + `StampIn` chạy đúng một lần và không replay khi mở `showsCarryDetail`; lỗi → duck cụp mũ, mở `Show Details` rồi click khoảng trống không mở file picker.
2. **Rủi ro chiều cao ở `800×600` vẫn cần mắt người.** Card `ConvertingCard` vốn đã cao hơn `dropCardFloor` 258 pt (agent mode) trước commit này; commit thêm +16 pt. Công thức floor không đổi nên đây là nợ cũ, nhưng nếu ở 800×600 CTA bị đẩy xuống thì cần PM quyết định hạ tiếp spacing hoặc bỏ `ElapsedLine` khỏi pha build.
3. **Commit message `662f75a9` có trailer AI** (`Generated by Mistral Vibe` / `Co-Authored-By: Mistral Vibe`), trái quy ước repo. Tôi không sửa vì amend sẽ đổi SHA mà brief và các report khác đang tham chiếu; đề nghị PM quyết định rewrite trước khi push.

## Status Protocol

Status: DONE_WITH_CONCERNS
Summary: Commit `662f75a9` đã khớp đủ bốn khoảnh khắc B1–B4 của brief Phase B và không cần sửa source; `bash scripts/test.sh` xanh toàn bộ với 1240 test (0 failure), gồm 6 test mới của `MainConvertStageTests`.
Concerns: AC #4 (kiểm thử tương tác tay ở `800×600`) chưa chạy; chiều cao `ConvertingCard` vẫn vượt floor agent-mode như trước commit; commit mang trailer AI mà tôi không tự amend để giữ SHA.
