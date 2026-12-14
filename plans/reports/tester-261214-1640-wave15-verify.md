# Wave 15 (v3.0.19) — Tester independent verification

Role: Tester (read-only). Checkout: `/Users/merlindumbledore/Projects/Vibeduck`, HEAD `7c969492`, diff range `f3939306..7c969492` (6 commits). No code touched, nothing committed or pushed by this verification.

Inputs verified against: `plans/reports/designer-261214-1605-wave15-brief.md` and `plans/reports/developer-261214-1638-wave15-impl.md`. PM rulings 1–3 applied as instructed.

## Kết quả tổng

**11/11 AC PASS.** C11 exempt (diff chạm đúng vùng UI update flow, không đụng transform/packaging/signing/install/register của extension). Gate `scripts/test.sh` chạy lại bởi Tester: **all green, 1219 tests, 0 failures**.

## Bảng PASS/FAIL theo AC

| AC | Kết quả | Bằng chứng chính |
|---|---|---|
| AC1 Scene 7 pha + 2 layout | **PASS** | Xem chi tiết dưới |
| AC2 Progress | **PASS** | Xem chi tiết dưới |
| AC3 Buttons | **PASS** | Xem chi tiết dưới |
| AC4 Version stamp | **PASS** | Xem chi tiết dưới |
| AC5 Chi tiết kỹ thuật | **PASS** | Xem chi tiết dưới |
| AC6 Reduce Motion | **PASS** | Xem chi tiết dưới |
| AC7 VoiceOver | **PASS** | Xem chi tiết dưới |
| AC8 Copy | **PASS** (1 sai số đếm trong AC, xem ghi chú) | Xem chi tiết dưới |
| AC9 Tests | **PASS** | Xem chi tiết dưới |
| AC10 Gate + docs | **PASS** | Xem chi tiết dưới |
| AC11 Git | **PASS** | Xem chi tiết dưới |
| C11 batch-test | **EXEMPT** | Xem ghi chú cuối |

## Chi tiết từng AC

### AC1 — PASS: pha, layout, choreography, pixel fixes

`Sources/Features/Updates/UpdateUpgradePhase.swift`: enum CaseIterable đủ **8 case** (`checking`, `downloading`, `extracting`, `installing`, `retryingQuit`, `waitingForWork`, `installsOnQuit`, `done`) — AC ghi "7 pha" nhưng liệt kê 8 tên; brief mục 1 cũng là 8 dòng choreography; docs mới ghi "8 pha". 7 pha hiện trong sheet (`checking` chỉ dùng cho panel check, đúng như brief ghi chú). Hai layout `compact` (36×36, `UpdateUpgradeScene.swift:60`) và `stage` (height 168, `StageGeometry.height = 168`, `UpdateUpgradeScene.swift:314`); compact được dùng trong `CheckProgressContent` tại `Sources/UpdaterUserDriver.swift:626` với tile `surfaceElevated` + viền `hairline`.

Từng mốc motion, đối chiếu trực tiếp trong `UpdateUpgradeScene.swift` / `UpdateUpgradeSheet.swift`:

| Mốc | Nguồn |
|---|---|
| Radar 2 vòng, 1.4s easeOut, fade 0.65→0 | `RadarPing` `:657` (`cycle = 1.4`, `1 - pow(1-t, 3)`, `0.65 * (1 - eased)`, offset 0.5 giữa 2 vòng) |
| Vịt nghiêng 2° | `UpgradeDuck.play`, `pose.lean = 2` |
| Nắp thùng −28° theo progress / −42° extracting | `lidAngle(phase:progress:)` `:161` (`0.2 + 0.8 * clamped`, `−28 * open`; `−42` cứng) |
| 3 chip capsule parabol, chu kỳ 1.1s | `supplyChips` `:197`, `chipCycle = 1.1`, bezier bậc 2 với control point nâng lên (`flight` `:207`) |
| Thùng lắc 1.5° | `cargo`: `1.5 * sin(2π·now/1.1)` |
| 3 gear mốc 0.05 / 0.35 / 0.70 | `gearPieces` `:238` (`fraction >= 0.05 / 0.35 / 0.70`) |
| Ring nét đứt xoay 8s linear | `assemblyRing` `:258` (`360 * now/8`, `dash: [7, 5]`, `DuckRingShape`) |
| Mũ + visor `timingCurve(0.175, 0.885, 0.32, 1.275, duration: 0.22)` | `UpgradeDuck.play`, case `.installing` |
| Squash 1.05 / 0.94 | cùng case (`bodyScaleX = 1.05; bodyScaleY = 0.94`, bật về 1.0) |
| Shine 0.45s một lượt | `timingCurve(0.25, 0.1, 0.25, 1, duration: 0.45)` rồi fade out |
| Shockwave bung 1 lần | `pose.ringScale 0.9 → 1.6`, `easeOut(0.6)` |
| Breathing 0.35↔0.75 chu kỳ 1.6s khi chờ relaunch | `breathingHalo` `:251` (`0.35 + 0.4 * (0.5 + 0.5·sin(2π·now/1.6))`) |
| Badge đồng hồ pulse 1 nhịp khi isFirstReport | `CargoBay` badge `clock.arrow.2.circlepath` + `Pulse(phase: retryPulse)`; `enterPhase()` chỉ bump khi vào `.retryingQuit`; `setPhase` bỏ qua repeat (`UpdaterUserDriver.swift:736`) nên báo lặp không bump lại; driver chỉ append/kích hoạt báo đầu qua `terminationRetry.isFirstReport` |
| Wait badge amber 0.6↔1.0 chu kỳ 1.8s | `StandbyBreath` `:617` (`easeInOut(1.8)`, `0.6…1`) trên badge `clock.fill` nền surface + tint 15% + viền hairline |
| Khóa checkmark `accentGreen` + stamp + halo 0.6s | `CargoBay` locked branch (`checkmark.circle.fill`, `accentGreen`); `statusStamp` qua `StampIn`; halo `easeOut(0.6)` |
| Indeterminate shuttle 32% | `IndeterminateBar` (`UpdateUpgradeSheet.swift:214`): `width * 0.32`, chu kỳ 1.1s; Reduce Motion đứng ở fill 45% tĩnh |

4 pixel fixes của Developer đối chiếu bằng nguồn: (1) bản lề nắp là `anchor: .bottomLeading` góc trên-trái thùng, góc âm hất mép phải lên xa vịt (`UpdateUpgradeScene.swift:568`); (2) thùng có wash 10% + strap 22% + đáy 28% + 1 gân + rim 1.3pt (`crate`, `:536`) — không còn 7%; (3) chevron đặt tại `duckBadge` = `duckCenter.x − 18` (`StageGeometry.duckBadge`, `:333`), tránh cửa vòm trắng; món thứ ba là vòng đất dưới chân; (4) visor vẽ bằng `DuckGeometry.ink.opacity(0.9)` + scan line trắng (`VisorLens` `:394`), nổi trên đầu teal; (5) ring lắp ráp neo tâm vào `duckHead` qua offset canvas `:265`; (6) radar vẽ vòng đầy 0.45→khung, không tràn (`RadarPing`, scale tối đa 1.0 trong frame riêng).

Lưu ý xác thực: đây là đối chiếu nguồn + test cấu trúc; phần hình ảnh (4 tổ hợp Light/Dark × Reduce Motion) không thể chụp trong test host windowless — để lại risk cho QC (xem Risks).

### AC2 — PASS

- Có %: `setProgress` nhận bytes (`showDownloadDidReceiveData`, tổng từ `showDownloadDidReceiveExpectedContentLength`) và extraction (`showExtractionReceivedProgress`) → `progressFraction` không nil; sheet render `PercentLoader(progress:)` (`UpdateUpgradeSheet.swift:93`).
- Nil: `IndeterminateBar` + nhãn "Đang chuẩn bị…" chỉ ở `.downloading`; không có đường in `0%` giả (bar indeterminate không in số).
- Không nhảy chiều cao: cả hai nhánh đều `.frame(height: 16)` (`:93`, `:105`).
- Clamp: `PercentLoader.clamped` (`Components.swift:299`) — NaN/inf → 0, ngoài khoảng → 0…1; được pin bởi `UpdateUpgradePhaseTests.testTheFractionIsClampedToTheBar` (NaN, −0.3, 1.7).
- Reset: `setPhase` xoá `progressFraction` (`UpdaterUserDriver.swift:740`), `clearProgress` và `reset()` cũng xoá; pin bởi `testAStepStartClearsTheMeasuredFraction`, `testResetStartsADownloadWithNothingMeasured`.

### AC3 — PASS

- Cancel chỉ render `if log.canOfferCancel` (`UpdateUpgradeSheet.swift:154`); `canOfferCancel = isRunning && canCancel` (`UpdaterUserDriver.swift:699`); extraction tắt qua `setCanCancel(false)` + `logCancellation = nil` (`:368`). Pin: `testTheSheetButtonsFollowTheRunState`.
- Esc: `.keyboardShortcut(.cancelAction)` trên nút Cancel (`:159`).
- Done: `.disabled(log.isRunning)` (`:169`) — disable khi `installing`/`waitingForWork` (đang running), bật khi `installsOnQuit`/`done` (`finish()` đặt `isRunning = false`). Đây là PM ruling 1, đã verify đúng; panel titlebar vẫn `.closable` nên ẩn panel vẫn được.
- Không nút enabled nào ở `.installing`/`.waitingForWork`: đúng như trên (Cancel đã biến mất, Done disabled).

### AC4 — PASS

- `versionStamp` (`UpdateUpgradeScene.swift:293`): `if let targetVersion, !targetVersion.isEmpty` → capsule `surface` + tint `primary.opacity(0.15)`, chữ `primaryText` `monospacedDigit`, nội dung `CopyText("updates.upgrade.version", targetVersion)`; **không có nhánh render `v?` / `v`** — nil hoặc rỗng thì ẩn hẳn.
- Key `updates.upgrade.version` có trong cả hai bảng, chứa `%@` (pin: `testTheSheetChromeHasCopyInBothTables`).
- Vòng đời: set khi user chọn Install, nil khi skip/later và trong `dismissUpdateInstallation` (`UpdaterUserDriver.swift:165-181, 447`); pin bởi `testTheTargetVersionFollowsTheChoiceAndTheTeardown`.

### AC5 — PASS

`UpdateUpgradeSheet.details` (`:124`): `DisclosureGroup(isExpanded: $showsDetails)` với `@State showsDetails = false` (mặc định đóng), label `CopyText("updates.details.toggle")` caption/mute; mở ra `ScrollView` cao đúng 96pt chứa `log.displayLines` trong `Theme.Font.mono()`, nền `surface`, viền `hairline`, `Radius.sm`. Panel đo lại chiều cao qua `onHeightChange` → `fitLogPanel` nên nút không bị đẩy ra ngoài (`UpdaterUserDriver.swift:541`). Pin: `testTheTechnicalDetailsStartClosed`.

### AC6 — PASS

- `TimelineView(.animation(minimumInterval: 1/60, paused: reduceMotion))` ở scene root và `RadarPing` — paused khi Reduce Motion; chip chỉ vẽ khi `!reduceMotion`; spin ring = 0; breathing = 0.55 tĩnh; `StandbyBreath` không chạy animation; `Pulse` và `StampIn` gốc đã tự no-op/fade-only khi Reduce Motion (`Motion.swift:32`, `:82`); squash/gear-drop nhánh `guard !reduceMotion` dùng `Theme.Motion.fade`.
- Chuyển pha: cross-fade 150ms (`Theme.Motion.fade`) trong nhánh Reduce Motion của `play(_:)`.
- `PercentLoader` vẫn cập nhật số (chỉ comet bị ẩn sẵn bởi `!reduceMotion`).
- Pin: `testReduceMotionStopsTheLoops` (4 assert nguồn).

### AC7 — PASS

- `Announcer.say` chỉ ở `onAppear` + `onChange(of: log.phase)` qua `announce(_:)` (`UpdateUpgradeSheet.swift:173`), đọc `phase.titleKey` — không có lời gọi nào trong đường `%`.
- Toàn bộ scene `.accessibilityHidden(true)` (`:41`); trong `CheckProgressContent` badge cũng `.accessibilityHidden(true)` (`UpdaterUserDriver.swift:640`).
- `PercentLoader` có `.accessibilityLabel(copy("updates.progress.accessibility_label"))` trong sheet, cộng sẵn `.accessibilityElement(children: .combine)` + `.accessibilityValue("\(Int(value*100))%")` trong component (`Components.swift:334`); nhánh indeterminate cũng có label + value riêng.
- Done `.keyboardShortcut(.defaultAction)` khi `!log.isRunning` (nil khi đang chạy) (`:170`).
- Dynamic Type: tiêu đề/description dùng `.fixedSize(horizontal: false, vertical: true)`, không `lineLimit(1)` trên nội dung pha; layout test xác nhận chiều cao ≥ 300pt mọi pha. Việc wrap thật ở cỡ chữ lớn vẫn thuộc kiểm tra thủ công (risk ghi ở dưới).

### AC8 — PASS (số key là 28, không phải 29)

- Đếm bằng JSON: **28 key mới** (`updates.phase.*` 7×3 = 21, `updates.upgrade.title`, `updates.upgrade.version`, `updates.upgrade.stamp.ready`, `updates.upgrade.stamp.on_quit`, `updates.progress.preparing`, `updates.progress.accessibility_label`, `updates.details.toggle` = 7) — AC ghi "29 key" là sai lệch đếm; **đủ mọi key theo bảng brief mục 5 + 3 key PM duyệt, không thiếu key nào** (kiểm tra từng tên trong bảng brief tồn tại trong JSON). Commit `acc7790f` thêm đúng 28 dòng vào mỗi file `.strings` (×4 bảng).
- Biến thể agent **giống hệt standard cho toàn bộ key mới** — kiểm tra EN và VI: 0 mismatch trong 28 key mới. (Các mismatch còn lại trong JSON đều là key cũ ngoài wave này: `updates.dev_off.*`, `updates.permission.*`, v.v. — tồn tại từ trước, đúng giới hạn phạm vi.)
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (638 keys)`.
- `bash scripts/test-localization-literals.sh` → 108 `String(localized:)` + 462 `copy()` literals, mọi literal resolve.
- `LocalizationParityTests` chạy trong gate: 4/4 pass. Pin copy theo pha: `testEveryPhaseResolvesItsCopyInBothTables`, `testTheSheetChromeHasCopyInBothTables`.

### AC9 — PASS

Chạy lại trong gate của riêng tôi (xcresult `Test-Vibeduck-2026.12.14_16-42-11-+0700`):

| Suite | Kết quả |
|---|---|
| UpdaterCheckAlertTests | 6/6 pass |
| UpdaterTerminationRetryTests | 10/10 pass |
| UpdateTerminalLogTests | 11/11 pass |
| UpdateUpgradePhaseTests | 20/20 pass |
| ContrastTests | 24/24 pass |
| LocalizationParityTests | 4/4 pass |

- `git diff f3939306..7c969492 -- Tests/UpdateTerminalLogTests.swift` rỗng: test cũ không đổi.
- Diff nguồn không đổi chữ ký phương thức cũ nào của `UpdateTerminalLog` (chỉ thêm property/`setPhase`/`setTargetVersion`).
- Pin contrast mới: `testTheUpgradePillAndStampPaintAnOpaqueGroundUnderTheirTint` (`Tests/ContrastTests.swift:441`) — `UpdatePhasePill` sơn `Theme.Colors.surface` trước tint; `testTheUpdatePillUsesTheTextTokenForItsWarnings` cấm `accentYellow` non-Text trong pill.

### AC10 — PASS

`bash scripts/test.sh` (Tester tự chạy, DD tái dùng `.build/test-dd`): **all green**.
- `xcodebuild test`: **1219 tests, 0 failures** (script tự truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost` vì phát hiện `/Applications/Agent Duck.app`).
- appcast writer, release dry run, re-sign refusal sweep: ok.
- Copy tables 638 keys; localization literals ok; batch test picker ok.
- Docs anchors: `ok docs anchors hold (640 anchors in 51 docs, 2 warning(s))` — đúng 2 warning cũ (`docs/adr/0001-native-engine.md:42`, `docs/specs/compatibility-model.md:17` trỏ `Sources/Core/EnginePin.swift` không còn).
- Docs mới `docs/features/updates.md` (107 dòng) tồn tại; 10 lệnh tự-kiểm chứng trong doc đều cho đúng kết quả kỳ vọng (anchor `:507`, `:521`, `:557`, `:562`, `paused: reduceMotion` ×2, `ProgressView()` ×0, 28 key copy). `docs/features/README.md` thêm hàng Updates; `docs/features/shared.md` ghi chú `TerminalLogPanel` nay chỉ còn dùng cho Extension Updater.

### AC11 — PASS

- 6 commit `f3939306..7c969492` đều conventional (`feat(updates)` ×3, `test(updates)`, `docs(updates)` ×2), subject mệnh lệnh, scope rõ.
- Body/commit message: grep trailer AI (Co-Authored-By, Generated, vibe, mistral, claude, copilot) → không có.
- Không plan ID / mã wave trong message.
- `project.pbxproj` nằm trong diff (commit `e20d3ec2`).
- `origin/main` còn ở `f3939306` → **chưa push**.
- `git status --porcelain` sau gate: chỉ `?? plans/reports/designer-261214-1605-wave15-brief.md` (untracked, đúng như giao, không đụng). Gate không để lại thay đổi track nào.

## C11 — EXEMPT

Diff `f3939306..7c969492` chỉ chạm: `Sources/Features/Updates/*` (UI mới), `Sources/UpdaterUserDriver.swift` (driver UI Sparkle + state log), copy tables, docs, tests, pbxproj. Không file nào của `Sources/Core/`, `Sources/Conversion/`, không transform/packaging/ký/install/register extension. Batch-test không cần chạy — xác nhận exemption của Developer.

## Remaining risks (cho QC)

1. **Stamp entrance không chụp được trong test host windowless** — đúng như Developer objection 4. Bù lại: test `testTheSheetLaysOutInEveryPhase` xác nhận sheet có chiều cao thật ở mọi pha, và `StampIn(shown:)` là pattern đang dùng trong shipping code (`MainCards`, `ConversionQueueView`). Tồn tại như một risk chấp nhận, cần ghi vào verdict.
2. **Không có kiểm tra hình tự động**: 4 tổ hợp Light/Dark × Reduce Motion và hiệu ứng entrance (halo, shine, squash) chỉ được xác nhận bằng đọc nguồn + test cấu trúc; kiểm tra thị giác vẫn là thủ công.
3. **Số key AC ghi 29, thực tế 28** — mọi key yêu cầu đều có, chỉ con số trong AC là lệch (không phải thiếu key).
4. Dynamic Type cỡ lớn và VoiceOver runtime (thứ tự đọc, focus) chỉ xác nhận qua pin nguồn + cấu trúc; không chạy được VoiceOver thật trong harness.

## Trạng thái cuối

Status: DONE_WITH_CONCERNS
Summary: Đã xác minh độc lập 11/11 AC của wave 15 — gate `scripts/test.sh` chạy lại xanh (1219 tests, 0 failures, 81 test mới/nhân chứng trong 5 suite liên quan), copy 28 key đầy đủ với agent trùng standard, docs anchors 640 giữ vững, git đúng ràng buộc (không push). Batch-test không cần theo C11 vì diff không chạm output engine.
Concerns/Blockers: Stamp entrance chỉ xác nhận được qua test cấu trúc chứ không chụp hình được trong test host windowless (risk cho QC); con số "29 key" trong AC thực tế là 28 (đủ mọi key, chỉ sai số đếm); kiểm tra hình ảnh 4 tổ hợp Light/Dark × Reduce Motion vẫn là việc thủ công.
