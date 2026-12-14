# Designer Brief — Animation Agent Duck cho toàn bộ app (Phase A–E)

- **Ngày:** 2026-12-14 (Asia/Saigon)
- **Tài liệu nguồn:** [plan.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261214-2002-agent-duck-animation/plan.md)
- **Vai trò:** Designer (read-only với source code, clean-room theo ADR-0005, bám 100% design token gốc của Agent Duck)
- **Trạng thái:** Chờ user duyệt chi tiết từng phase trước khi Developer thực thi

---

## Tham chiếu hệ sinh thái nghệ thuật & token gốc

Mọi phase dưới đây dùng chung bộ token và thành phần đã có trong repo — không đặt màu cứng mới ngoài `DuckGeometry` / `Theme.Colors`, không dùng shadow bằng `Theme.Colors.ink`, không dùng `ash` hoặc `accentYellow` (bản non-Text) làm foreground chữ/icon độc lập (bị khóa bởi [ContrastTests.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift)):

- **Duck Art:** `DuckGeometry` (`canvas = 768`), `DuckPaths`, các `Shape` trong [DuckShapes.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckShapes.swift); `DuckPose`, `DuckArt`, `DuckMark`, `DuckLook` (`.plain` / `.hat` / `.followMode`) trong [DuckMark.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckMark.swift); timeline mẫu `DuckScene` (`DuckBeat`) trong [DuckScene.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckScene.swift).
- **Motion tokens:** [Tokens.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift) — `Theme.Motion.snappy` (`0.22 / 0.75`), `gentle` (`0.35 / 0.85`), `bouncy` (`0.30 / 0.60`), `micro` (`0.18 / 0.80`), `durationStandard` (`0.25s`), `durationStamp` (`0.22s`), `fade` (`easeInOut 0.15s`), `pick(_:reduceMotion:reduced:)`, `stampTilt`, `entranceDelay`, `rowEntrance`.
- **Shared modifiers & props:** [Motion.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift) (`Pulse`, `Squash`, `Shake`, `StampIn`, `Drift`, `SheetEntrance`), [ConfettiBurst.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/ConfettiBurst.swift), [RouteRun.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/RouteRun.swift), [WindowVisibilityReader.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/WindowVisibilityReader.swift), [Components.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift) (`AgentStamp`, `AgentDecorationModifier`, `StatusPill`, `StepBadge`, `PercentLoader`).
- **Mẫu scene wave 15:** [UpdateUpgradeScene.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Updates/UpdateUpgradeScene.swift) — `StageGeometry` + `TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion))` + `.accessibilityHidden(true)` + cross-fade `0.15s` khi Reduce Motion bật.

---

## Phase A — Nền tảng: Duck Animation Kit dùng chung

### 1. Concept + khung hình (Frame-by-Frame)

Gom 6 trạng thái biểu cảm cốt lõi (`DuckState`: `.idle`, `.working`, `.success`, `.fail`, `.sleeping`, `.sneaking`) cùng bộ đạo cụ (`DuckProp`: `.none`, `.crate`, `.puzzle`, `.gear`, `.radar`, `.zzz`, `.badgeCheck`, `.badgeAlert`) thành một bộ đôi API: **`DuckPose.preset(_:hat:reduceMotion:)`** (tính toàn bộ tham số hình học trên canvas `768×768`) và **`DuckStageView`** (khung sân khấu chuẩn chứa nhân vật + glow nền + đạo cụ + nhịp motion + gating hiệu năng theo `WindowVisibilityReader`).

- **Nguyên tắc hai chế độ (`AppMode`):**
  - **Standard mode (`hat: false`):** `slyEye = 0` (mắt tròn `DuckEyeShape`), mũ ẩn (`hatOpacity = 0`), giữ thân thiện, sáng sủa.
  - **Agent mode (`hat: true`):** `slyEye = 1` (mắt nheo `DuckSlyEyeShape`), đội fedora (`hatOpacity = 1`, `hatTilt = 10°`), dùng giọng thái độ điềm tĩnh, dứt khoát hơn.

Bảng khung hình từng trạng thái chuẩn trên `DuckStageView`:

| Trạng thái (`DuckState`) | Pose duck (trên `DuckPose`) | Đạo cụ (`DuckProp`) | Nhịp motion (duration / easing / loop vs one-shot) | Reduce Motion fallback |
|---|---|---|---|---|
| **`.idle`** | Thân thẳng (`lean = 0`), `bodyScaleX/Y = 1`, mắt mở `eyeScaleY = 1`. Agent: fedora yên vị (`brimRotation = 0`). | `.none` hoặc `.crate`/`.puzzle` đứng cạnh ở trạng thái nghỉ. | **Chớp mắt định kỳ (chỉ khi `windowVisible`):** mỗi `6.0s` ngủ, `0.06s` `.linear` đóng (`blink = 0.1`) → `0.06s` `.linear` mở (`blink = 1.0`). Thân đứng yên hoàn toàn, không bob lặp vô hạn. | Tắt `blinkLoop()`; pose đứng thẳng bất động; chuyển sang trạng thái khác bằng `Theme.Motion.fade` (`0.15s`). |
| **`.working`** | Thân hơi nghiêng về trước (`lean = 4°`), đầu chúi nhẹ (`bodyRotation = 1.5°`), mắt mở tập trung (`eyeScaleY = 1.05`, agent `slyEye = 1` + mũ hạ nhẹ `hatOffsetY = 4`). | `.crate` (agent) / `.puzzle` (standard) hoặc `.gear` xoay nhẹ cạnh bên; tùy chọn vòng radar mảnh. | **Loop có điều kiện (chỉ khi `isActive && windowVisible`):** chu kỳ `1.2s` sin wave: thân nhún nhẹ `offsetY = -2.5 * abs(sin(πt))`, chân `squashY = 0.98..1.02`, đạo cụ đồng bộ nhịp `1.2s`. Khi thoát `.working` về `.idle`, trả về `0` bằng `Theme.Motion.gentle`. | Ngưng `TimelineView` (`paused: true`); giữ pose tĩnh nghiêng `lean = 0` (chỉ hiển thị đạo cụ tĩnh ở alpha `1.0`). |
| **`.success`** | Nảy nhẹ bật lên rồi đáp: `0.00s` chuẩn bị (`squashX: 1.06, squashY: 0.92`) → `0.10s` bật (`offsetY: -0.06 * size, bodyScaleY: 1.04`) → `0.24s` đáp (`Theme.Motion.bouncy`), vành mũ hất nhẹ (`brimRotation: -5°` rồi về `0°`). | `.ring` (`DuckRingShape` nở `0.85 → 1.55`, opacity `0.85 → 0` trong `0.55s` `.easeOut`) + quét `shineOffset: -400 → 650` (`0.40s` `timingCurve(0.25, 0.1, 0.25, 1)`) + tùy chọn `.badgeCheck`. | **One-shot (`0.65s` tổng):** chạy 1 lần mỗi khi `state` đổi sang `.success`, kết thúc tự nghỉ ở `resting`. Không lặp. | Không bật nảy, không quét shine, không bung ring; cross-fade `Theme.Motion.fade` (`0.15s`) sang pose `.success` tĩnh (`brimRotation = 0`) + badge check. |
| **`.fail`** | Cụp thân & cụp mũ: `bodyScaleX = 1.04, bodyScaleY = 0.94`, `lean = -3°`, `bodyRotation = -3°`; mắt cụp (`eyeScaleY = 0.55`, agent `slyEye = 0.65`); mũ sụp xuống che nửa mắt (`hatOffsetY = 14`, `brimRotation = 14°`, `hatRotation = -6°`). | `.badgeAlert` (viền tròn `accentRed` hoặc `accentYellowText` tùy mức độ) đặt góc dưới-phải sân khấu. | **One-shot (`0.45s`):** `0.00s` vào pose cụp bằng `Theme.Motion.snappy` (`0.22s`), kèm 1 nhịp rung ngang ngắn (`Shake` amplitude `3–4 pt`, `0.35s` `.linear`) rồi đứng yên hoàn toàn. | Không rung `Shake`, không nghiêng `lean`/`hatRotation` (`0°`); giữ `eyeScaleY = 0.6` & `hatOffsetY = 10` tĩnh, vào bằng `Theme.Motion.fade` (`0.15s`). |
| **`.sleeping`** | Co tròn thấp nhẹ: `bodyScaleY = 0.96, bodyScaleX = 1.03`, `lean = -2°`, mắt nhắm tịt (`eyeScaleY = 0.12`, agent `slyEye = 0`), mũ trượt nhẹ che trán (`hatOffsetY = 10, brimRotation = 8°`). | `.zzz` — 2 chữ `z` nhỏ (`Theme.Font.captionStrong()`, `Theme.Colors.mute`) nổi chéo lên trên-phải `20°`. | **Loop dịu chậm (chỉ khi `windowVisible`):** chu kỳ `3.2s`: nhịp thở `bodyScaleY = 0.96 + 0.02 * sin(2πt/3.2)`; 2 chữ `z` trôi lên `12 pt` và mờ dần `0.85 → 0` lệch pha `0.5`. | Tắt nhịp thở & trôi `Zzz`; vẽ `DuckPose` nhắm mắt tĩnh + 1 chữ `z` đứng yên ở `opacity: 0.7`. |
| **`.sneaking`** | Rón rén áp sát mặt đất: `bodyScaleY = 0.90, bodyScaleX = 1.06`, `lean = 8°`, mắt nheo căng (`slyEye = 1` ở agent, `eyeScaleY = 0.45` ở standard), mũ kéo sụp (`hatOffsetY = 12, brimRotation = 6°`). | `.crate` nhỏ kẹp trước ngực hoặc nét đứt đường chạy dưới chân (`Theme.Colors.primary.opacity(0.45)`). | **Loop bước rón rén (`1.6s`) hoặc theo `progress`:** mỗi `0.40s` nhấc chân `offsetY = -0.03 * size` (`0.20s` `.easeOut` lên, `0.20s` `.easeIn` đáp kèm `squashY = 0.95`). Khi gắn với `progress` thì chỉ dịch khi `progress` đổi (không tự loop). | Tắt bước nhấc và giảm `lean = 0`; chỉ cross-fade `Theme.Motion.fade` (`0.15s`) vào pose đứng giữ kiện. |

### 2. Spec layout

- **File mới đề xuất:**
  - `Sources/Features/AgentMode/DuckStageView.swift` (hoặc `Sources/Features/Shared/DuckStageView.swift` — nằm trong tầng `Features`, tuyệt đối không đặt ở gốc `Sources/` và không cho `Core/`/`Conversion/` import).
  - Mở rộng **additive** trong [DuckMark.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckMark.swift) và [DuckScene.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckScene.swift): **giữ nguyên toàn bộ public API cũ** (`DuckLook`, `DuckTransition`, `DuckPlay`, `DuckPose`, `DuckArt`, `DuckMark.init(look:size:play:travel:)`, `DuckScene.beats/duration/startPose/endPose`) để `TransformationOverlay`, `AgentModeCoordinator`, `BrandMark`, `IntroView`, `SetupWelcome`, `UpgradeDuck` biên dịch không đổi.
- **Cấu trúc `DuckStageView`:**
  ```swift
  struct DuckStageView: View {
      var state: DuckState
      var look: DuckLook = .followMode
      var size: CGFloat = 64
      var prop: DuckProp = .none
      var progress: Double? = nil       // dùng cho track/sneaking gắn tiến độ
      var showGlow: Bool = false        // wash radial primary.opacity(0.08) như UpdateUpgradeScene
      var isActive: Bool = true         // pause khi card/panel bị che hoặc rời cây
  }
  ```
- **Kích thước chuẩn (size tokens nội bộ của Stage):**
  - `.mini` (`24–28 pt`): hàng đợi / PhaseStepper track (không vẽ đạo cụ phức tạp, giữ rõ silhouette).
  - `.compact` (`44–56 pt`): banner cảnh báo, checklist empty state, queue header.
  - `.card` (`64–88 pt`): DropCard, DeliveredCard, FailedCard, Dialogs, Intro hero.
- **Vòng đời hiệu năng (bắt buộc):**
  - `DuckStageView` đọc `@Environment(\.accessibilityReduceMotion)` và `@State private var windowVisible = true` qua `WindowVisibilityReader`.
  - `TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion || !windowVisible || !isActive || !state.loops))` — đảm bảo bằng 0 CPU/GPU khi ở trạng thái `.idle` (ngoài timer `blinkLoop` 6s tự hủy khi `!windowVisible`), `.success`, `.fail`, hoặc khi cửa sổ thu nhỏ / bị che khuất.
- **Khối giữ nguyên vs khối thêm:**
  - Giữ nguyên: `DuckShapes.swift`, `DuckMark`, `DuckScene`, `UpdateUpgradeScene`.
  - Thêm mới: `DuckState`, `DuckProp`, `DuckPose.preset(...)`, `DuckStageView` + preview/demo view phục vụ kiểm thử thị giác.

### 3. Bảng copy cần thêm/sửa

**Không thay đổi copy.** Phase A là tầng API/art nội bộ; mọi `DuckStageView` dùng trong vai trò minh họa đều `.accessibilityHidden(true)`, còn `DuckMark` độc lập giữ nguyên key `"mark.label"` hiện có trong [copy-onboarding.json](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json).

### 4. Tương tác + accessibility

- Không nhận hit-test mặc định (`.allowsHitTesting(false)` trên lớp sân khấu trang trí) trừ khi view cha bọc trong `Button`.
- Mặc định `DuckStageView` gắn `.accessibilityHidden(true)` vì luôn đi kèm tiêu đề/nhãn mô tả trạng thái bằng chữ ngay bên dưới/bên cạnh. Nếu dùng độc lập (như `DuckMark`), caller truyền explicit accessibility label từ `CopyTables`.
- Tương thích Dynamic Type: khung `DuckStageView` có `frame(width: size, height: size)` cố định nên không bị co méo khi cỡ chữ hệ thống tăng, và không đẩy text xuống dưới quá mức trong container `ViewThatFits` / `ScrollView`.

### 5. AC cho Tester + rủi ro riêng phase

- **Acceptance Criteria (kiểm được bằng `bash scripts/test.sh` + unit test mới `Tests/DuckStageTests.swift`):**
  1. Unit test xác minh `DuckPose.preset(state, hat: true, reduceMotion: false)` cho đủ 6 giá trị `DuckState` trả về cấu hình khác biệt có chủ đích (`hatOpacity == 1`, `slyEye` đúng theo state) và `hat: false` giữ `hatOpacity == 0`.
  2. Unit test xác minh với `reduceMotion: true`: `DuckPose.preset(..., reduceMotion: true)` giữ `lean == 0`, `hatRotation == 0` (trừ trường hợp tĩnh không động lực), và `state.loops` không kích hoạt animation lặp khi `paused`.
  3. Mọi test hiện có (`RevealMotionTests`, `ContrastTests`, `AccessibilitySurfaceTests`, `LocalizationParityTests`) pass 100% không sửa bất kỳ signature công khai nào của `DuckMark`/`DuckScene`.
  4. Kiểm tra thủ công/source guard: `DuckStageView` tích hợp `WindowVisibilityReader` và `.accessibilityHidden(true)` mặc định; không dùng `Theme.Colors.ash` / `accentYellow` non-Text làm foreground; không dùng `Theme.Colors.ink` trong `.shadow(...)`.
- **Rủi ro riêng Phase A:**
  - *Rủi ro:* Sửa nhầm `DuckPose` default values hoặc `DuckArt` layer order làm lệch animation `TransformationOverlay` đã ổn định.
  - *Giảm thiểu:* Giữ nguyên `DuckPose.init()` và `DuckPose.resting(hat:reduceMotion:)`, chỉ thêm `static func preset(...)` mới; chạy lại toàn bộ `RevealMotionTests` và kiểm tra trực quan chuyển đổi Standard ↔ Agent.

### 6. Khối lượng & thứ tự phụ thuộc

- **Khối lượng:** **M (Vừa)** — thuần SwiftUI geometry + state mapping + unit test.
- **Phụ thuộc:** Không phụ thuộc phase nào. **Bắt buộc làm đầu tiên** trước Phase B, C, D, E.

---

## Phase B — Màn hình chính: Convert Flow (`MainCards`, `PhaseStepper`, `DropGlyph`)

### 1. Concept + khung hình (Frame-by-Frame)

Biến 4 chặng của một lượt chuyển đổi đơn lẻ trên cột trái (`UserModeView`) thành một câu chuyện xuyên suốt của vịt: **Nhận hàng (`EmptyDropCard`) → Chở qua 6 chặng (`ConvertingCard` / `PhaseStepper`) → Giao thành công (`DeliveredCard`) hoặc Khựng báo lỗi (`FailedCard`)**.

#### Khoảnh khắc B1 — `EmptyDropCard` ("Nhận kiện")
- **Tĩnh (`.idle`):** `DuckStageView(state: .idle, look: .followMode, size: 64)` đứng bên trái `DropGlyph` (`64×64`, giữ nguyên glass tile + symbol `puzzlepiece.extension` / `shippingbox.fill` để bảo toàn pin test `RevealMotionTests.testDropGlyphIsAPuzzlePieceInStandardAndTheCrateInAgent`), khoảng cách `Theme.Space.md`. Khi card vừa xuất hiện, duck chào nhẹ 1 lần (nghiêng đầu `bodyRotation: 3° → 0°` trong `0.40s` `Theme.Motion.gentle`), sau đó nghỉ ở `.idle` (chỉ chớp mắt 6s nếu cửa sổ đang hiện).
- **Hover (`isTargeted == true`):**
  - `t = 0.00s`: `isTargeted` chuyển `true` → duck chuyển `.idle → .working` (`lean = 6°`, hướng mặt về phía `DropGlyph`, `Theme.Motion.snappy`), đồng thời `DropGlyph` nâng lên `-7 pt` và nghiêng `-10°` như cũ.
  - Trong khi giữ file hover: vòng glow nhẹ `Theme.Colors.primary.opacity(0.10)` phía sau cặp duck+prop (không lặp timer).
- **Drop (`dropSquash` tăng `1`):**
  - `t = 0.00s`: `DropGlyph` nén `Squash(amount: 0.12)` (`0.30s`), duck bật nhanh tư thế "vác kiện" (`.sneaking`, `bodyScaleY = 0.92`, `0.15s` `Theme.Motion.snappy`) rồi nở về `1.0` (`0.15s` `Theme.Motion.bouncy`) trước khi `ReadyCard` hoặc `ConvertingCard` thế chỗ.
- **Reduce Motion:** Tắt nghiêng, nâng `-7 pt`, `Squash`, và động tác chào; chỉ đổi viền card sang `Theme.Colors.primary` và cross-fade `0.15s` giữa label `idle` ↔ `hover`.

#### Khoảnh khắc B2 — `ConvertingCard` / `PhaseStepper` ("6 chặng chuyển hàng")
- **Bố cục track mini:** Giữ nguyên card kính chứa 6 `PhaseRow` (`unpacking`, `inspecting`, `swapping`, `packaging`, `signing`, `installing`), `PercentLoader`, và `ElapsedLine`.
- **Duck đồng hành:** Đặt **một đường ray tiến độ mảnh (`DuckTrackStrip`)** ngay phía trên `PercentLoader` (hoặc thay thế/gắn trực tiếp vào phần đầu `PercentLoader` không làm tăng chiều cao card quá `24 pt` so với `dropCardFloor = 300 pt`).
  - Dọc theo chiều ngang đường ray (0% → 100%, tương ứng `current / 6`):
    - **Tại chặng `i` đang chạy (`0...5`):** `DuckStageView(state: .working, look: .followMode, size: 28, prop: mode == .agent ? .crate : .puzzle)` trượt mượt từ vị trí `(i)/6` sang `(i+1)/6` bằng `Theme.Motion.gentle` (`0.35s`), có nét đứt `Theme.Colors.primary.opacity(0.45)` đã đi qua phía sau (đồng nhất ngôn ngữ thị giác với `RouteRun.swift`).
    - **Mỗi khi một chặng `PhaseRow` hoàn tất (`state == .done`):** icon `checkmark.circle.fill` nảy 1 lần (`bounceSymbol(state)` giữ nguyên), đồng thời trên track xuất hiện **chấm check mini `6 pt` màu `Theme.Colors.accentGreen`** tại mốc vừa qua bằng `Theme.Motion.micro`.
    - **Khi `buildSince >= 20s` (giai đoạn build/sign chậm):** duck đứng tại mốc 4/6 giữ trạng thái `.working` đều (không giật hay tăng tốc gây lo lắng), đồng bộ với `progress.phase.building.subtitle`.
- **Lưu ý Agent Mode:** Trong Agent Mode, `UserModeView` đã có `RouteRow` (`RouteChip` + `RouteRun` `shippingbox.fill`) ở *trên* dropCard. Để không lặp lại 2 thùng hàng chạy song song rối mắt: `RouteRun` vẫn giữ nguyên làm bản đồ tuyến vĩ mô (`Chromium City → Safari Operation Base`), còn trong `ConvertingCard` duck đóng vai người vận chuyển ở track nội bộ (`DuckStageView` không hiện `shippingbox` thứ hai mà hiện chính nhân vật duck).
- **Reduce Motion:** Duck nhảy vị trí thẳng tới mốc mới không nội suy trượt, `Theme.Motion.fade` khi đổi mốc, `runningGear` trên `PhaseRow` đứng yên như hiện tại.

#### Khoảnh khắc B3 — `DeliveredCard` ("Giao xong + tung hoa + đóng dấu")
- **Tức thì (`t = 0.00s` onAppear):**
  - Giữ nguyên khung bo `seal` ở trên đầu `head(seal:)`, thay hoặc đặt **Duck (`DuckStageView(state: .success, look: .followMode, size: 64)`)** đứng ở tâm `head` kết hợp huy hiệu check xanh nhỏ (`22×22`, `Theme.Colors.accentGreen`) gắn góc dưới-phải của duck — vừa giữ biểu tượng "thành công xanh" quen thuộc vừa đưa nhân vật vịt làm tâm điểm!
  - Duck chạy chuỗi one-shot `.success` (`0.65s`): nhún chuẩn bị → bật nhẹ → đáp (`bouncy`) → quét ánh sáng `shine` + vòng ring `accentGreen`/`tealSolid`.
- **`t = 0.10s`:** `ConfettiBurst` (40 mảnh màu `Theme.Colors.confetti`, `1.1s` `.linear`, tự unmount ở `1.3s` như hiện tại) bung từ vùng `head`.
- **`t = 0.25s`:** `AgentStamp(presence: .compact)` (chế độ Agent) + **Tem phiên bản (`versionStamp`)** (nếu `vm.extInfo?.version` có giá trị) đáp bằng `StampIn(shown: landed, from: 1.3, tilt: -8)` trên `Theme.Motion.durationStamp`.
- **Reduce Motion:** Bỏ `ConfettiBurst`, bỏ ring nở và `shine`, bỏ scale/tilt trên `StampIn`; chỉ cross-fade `0.15s` vào `DuckPose` `.success` tĩnh + badge check xanh + tem phiên bản đứng thẳng (`tilt: 0`).

#### Khoảnh khắc B4 — `FailedCard` ("Cụp mũ báo lỗi — giữ nguyên khung Wave 14")
- **Trạng thái lỗi thật (`!vm.needsXcode`):**
  - Thay icon tĩnh `exclamationmark.triangle.fill` (`28 pt`) bằng `DuckStageView(state: .fail, look: .followMode, size: 56)` (kèm badge cảnh báo `accentRed` nhỏ `18×18` ở góc dưới-phải).
  - `t = 0.00s`: Duck vào tư thế cụp mũ, mắt cụp (`.fail`) + 1 nhịp `Shake` nhẹ (`0.35s`) đồng bộ với nhịp `failShake` của cả card trong `UserModeView`.
  - `t = 0.15s`: Con dấu `xmark.seal.fill` ở góc trên-phải (`overlay(alignment: .topTrailing)`) đóng xuống như wave 14 (`Theme.Motion.durationStamp.delay(0.15)`).
- **Trạng thái hướng dẫn Xcode (`vm.needsXcode == true`):**
  - Giữ ý nghĩa "hướng dẫn thiết lập, không phải thất bại": dùng `DuckStageView(state: .idle, look: .followMode, size: 52, prop: .gear)` kèm icon `wrench.and.screwdriver` màu `Theme.Colors.accentYellowText` (không rung `Shake`, không con dấu đỏ `xmark.seal.fill`).
- **Bảo toàn Wave 14:** Giữ nguyên hoàn toàn thứ tự và logic của `headline`, `metaText` (`FailureMeta.text`), `summary`, `technicalDetails(detail)` (`DisclosureGroup(isExpanded: $showsTechnicalDetail)`), `LogExcerpt`, `errorReportText`, và quy tắc `cardPicks` (`false` khi `showingFailureDetails || showsTechnicalDetail`).
- **Reduce Motion:** Duck vào tư thế `.fail` tĩnh ngay bằng `0.15s` fade; không `Shake`, không tilt con dấu (`Theme.Motion.stampTilt` trả về `0`).

### 2. Spec layout

- **`EmptyDropCard`** ([MainCards.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L18-L59)):
  - Thay khối trên cùng (`DropGlyph`) bằng `HStack(spacing: Theme.Space.md)` gồm `DuckStageView(..., size: 64)` + `DropGlyph(active: isTargeted, drop: drop)` (`56×56` hoặc giữ `64×64`), căn giữa ngang; chiều cao tổng không đổi (`<= 230 pt` trong `dropCardFloor`).
- **`ConvertingCard`** ([PhaseStepper.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/PhaseStepper.swift#L56-L95)):
  - Giữ nguyên header (`iconTile` + tên extension + pill `main.converting.title`), hộp glass 6 `PhaseRow`, `PercentLoader`, `ElapsedLine`.
  - Chèn `DuckTrackStrip(stepIndex: current, totalSteps: steps.count)` (`height: 24 pt`) ngay trên `PercentLoader`, tổng chiều cao card vẫn vừa `dropCardFloor = 300 pt` (hoặc `258 pt` ở Agent mode tại cửa sổ min `800×600`).
- **`DeliveredCard`** ([MainCards.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L111-L284)):
  - Giữ nguyên cấu trúc `head(seal:)` cố định + `ViewThatFits` chứa `tail(carryScrolls:)`.
  - Trong `head`: thay vòng `56×56` chứa chữ V lớn bằng `DuckStageView(state: .success, size: 60)` kèm badge `checkmark.circle.fill` (`20×20`, nền `Theme.Colors.surface`, tint `Theme.Colors.accentGreen`) ở góc `.bottomTrailing`.
  - Bổ sung `versionStamp` (capsule nền `Theme.Colors.surface` + overlay `Theme.Colors.primary.opacity(0.15)`, chữ `Theme.Font.captionStrong()`, màu `Theme.Colors.primaryText`) đặt tại `.topLeading` hoặc ngay cạnh `StatusPill` khi `vm.extInfo?.version` không rỗng — bảo đảm đặt **opaque `Theme.Colors.surface`** trước lớp tint `0.15` theo đúng luật [ContrastTests.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L435-L465).
- **`FailedCard`** ([MainCards.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L380-L556)):
  - Chỉ thay dòng `Image(systemName: vm.needsXcode ? ... : ...)` đầu card bằng `DuckStageView` (`52–56 pt`); giữ nguyên toàn bộ các khối bên dưới và `.overlay(alignment: .topTrailing)` cho `xmark.seal.fill`.
- **Chiều cao card ở cửa sổ tối thiểu `800×600`:**
  - `UserModeView.dropCardFloor`: giữ công thức `dropCardHeight - routeRowHeight - Theme.Space.lg` ở Agent mode; chiều cao duck stage tối đa `60–64 pt` để không đẩy CTA block ra khỏi minHeight `600 pt`.

### 3. Bảng copy cần thêm/sửa

Đa số copy dùng lại 100% key có sẵn (`main.drop.*`, `main.phases.*`, `main.delivered.*`, `main.failed.*`). Nếu thêm tem phiên bản riêng trên `DeliveredCard` (hoặc tái dùng `main.version.caption`), thêm 1 key mới vào `Resources/Localization/copy/copy-main.json`:

| Key đề xuất | `standard` (`en`) | `standard` (`vi`) | `agent` (`en`) | `agent` (`vi`) |
|---|---|---|---|---|
| `main.delivered.version_stamp` | `v%@` | `v%@` | `v%@` | `v%@` |

*(Ghi chú: cả 4 biến thể đều giữ placeholder `%@` khớp nhau để `scripts/gen-copy.py --check` pass; hoặc tái dùng trực tiếp `main.version.caption` đã có sẵn `"Version %@"` / `"Phiên bản %@"` nếu muốn zero-copy change.)*

### 4. Tương tác + accessibility

- **Quy tắc `cardPicks` & fold giữ nguyên 100%:**
  - `EmptyDropCard`: toàn bộ content vẫn `.allowsHitTesting(false)` để click trúng `Button { reselect() }` phía sau.
  - `FailedCard`: khi `showingFailureDetails || showsTechnicalDetail`, `cardPicks == false` không đổi; mọi `DuckStageView` đều `.allowsHitTesting(false)` và `.accessibilityHidden(true)`.
  - `DeliveredCard`: `showsCarryDetail` fold và `ScrollView` của `SettingsCarryDetail` giữ nguyên hit-testing.
- **VoiceOver:** Không đọc tên mascot lặp lại trong drop card hay failed card vì `UserModeView.announce(_:)` và các `CopyText` đã đọc chính xác thông điệp nghiệp vụ; các `DuckStageView` dùng `.accessibilityHidden(true)`.
- **Dynamic Type:** `DeliveredCard` đã có `ViewThatFits` + `ScrollView` cho `tail`, `FailedCard` nằm trong `cardBodyScrolls` (`ViewThatFits` + `ScrollView`), nên khi cỡ chữ lớn, phần chữ cuộn được mà không cắt nút CTA dưới đáy.

### 5. AC cho Tester + rủi ro riêng phase

- **Acceptance Criteria:**
  1. `RevealMotionTests` pass (`DropGlyph.symbolName(for:)` vẫn trả `"puzzlepiece.extension"` và `"shippingbox.fill"`).
  2. `FailureMetaTests`, `FailureDetailTests`, `ConvertingCardSigningStepTests` pass nguyên vẹn không cần sửa assertion.
  3. `ContrastTests` pass (nếu thêm `versionStamp` trên `DeliveredCard`, nền có `.fill(Theme.Colors.surface)` trước `.fill(Theme.Colors.primary.opacity(0.15))` và text dùng `Theme.Colors.primaryText`).
  4. Kiểm thử tương tác tay ở `800×600` (Standard + Agent, EN + VI, Light + Dark, Reduce Motion On/Off):
     - Kéo file vào vùng thả → duck nghiêng nhìn, thả file → squash/vác kiện → chuyển sang `ReadyCard`/`ConvertingCard`.
     - Trong lúc convert 6 bước → duck đi qua 6 mốc, mỗi bước xong có check xanh.
     - Kết thúc thành công → `ConfettiBurst` + `StampIn` chạy 1 lần, không replay khi cuộn `showsCarryDetail`.
     - Kết thúc lỗi → duck cụp mũ, rung 1 lần; mở `Show Details` / `Technical details` rồi click khoảng trống trong card **không** mở file picker (`cardPicks == false`).
  5. `bash scripts/test.sh` xanh toàn bộ.
- **Rủi ro riêng Phase B:**
  - *Rủi ro 1:* Ở Agent mode tại `800×600`, `dropCardFloor` giảm đi `26 + 16 = 42 pt` (`230 → 188 pt` cho Idle/Failed, `300 → 258 pt` cho Ad-hoc/Converting). Nếu `DuckStageView` + `DropGlyph` hoặc `DuckTrackStrip` chiếm quá nhiều chiều cao dọc, `ConvertingCard` có thể bị chật ở `258 pt`.
  - *Giảm thiểu:* Đặt `DuckStageView` cạnh `DropGlyph` theo **chiều ngang (`HStack`)** ở `EmptyDropCard` (chiều cao không tăng thêm), và giữ `DuckTrackStrip` ở `22–24 pt` mảnh trong `ConvertingCard` (hoặc rút `VStack spacing` của `steps` từ `sm (8)` xuống `xs (4)` khi cần, vẫn thoáng ở 6 dòng).
  - *Rủi ro 2:* `DeliveredCard` `onAppear` chạy lại nếu parent view re-identity khi đổi `showsCarryDetail` hoặc `appMode`. Giữ `landed`/`playToken` `@State` nội bộ không bị reset bởi fold.

### 6. Khối lượng & thứ tự phụ thuộc

- **Khối lượng:** **L (Lớn)** — chạm 4 card state + tương tác drag/drop + kiểm soát layout min-size `800×600` ở cả 2 mode.
- **Phụ thuộc:** Phụ thuộc **Phase A** (`DuckStageView`, `DuckState`, `DuckProp`).

---

## Phase C — Hàng đợi batch + log (`ConversionQueueView` & `WorkspaceGrid`)

> **Lưu ý kiến trúc hiện có:** Trong `UserModeView` ([UserModeView.swift:228-237](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L228-L237)), khi batch **đang chạy** (`queue.showsWorkspaceGrid == true`), cột trái hiển thị `WorkspaceGrid` ([WorkspaceGrid.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift)); khi batch **kết thúc** (hoặc không ở chế độ grid), cột trái hiển thị `ConversionQueueView` ([ConversionQueueView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift)). Vì vậy thiết kế Phase C đồng bộ cho cả 2 bề mặt này mà không đụng logic `ConversionQueue`.

### 1. Concept + khung hình (Frame-by-Frame)

Vịt đóng vai **"Trưởng kho điều phối"** ở phần header của hàng đợi batch, phản ánh trực tiếp trạng thái tổng thể của lô hàng; còn từng item đang xử lý có **vịt mini kéo kiện** thay thế hoặc đi kèm icon bánh răng tĩnh.

- **Duck Trưởng kho ở Header (`QueueSupervisorBadge`):**
  1. **Đang chạy (`queue.isRunning == true`, có item `.preparing` / `.converting`):**
     - Pose: `DuckState.working`, `size: 40`, `prop: mode == .agent ? .crate : .gear`.
     - Nhịp: nhún làm việc nhẹ chu kỳ `1.2s` (chỉ khi `windowVisible`), mắt dõi theo hàng; khi `queue.finishedCount` tăng (`+1` item xong), trưởng kho gật/nảy nhẹ 1 nhịp (`Pulse` `amount: 0.08`, `Theme.Motion.micro`).
  2. **Rảnh / chờ xác nhận / tạm dừng (`!queue.isRunning`, nhưng không có item chạy hoặc đang đứng chờ `isAwaitingSigningAnswer` / mới hủy `stopReason == .cancelled`):**
     - Pose: `DuckState.idle`, `size: 40`, đứng quan sát kho; sau `8s` không có thay đổi hoặc khi batch đóng lại không còn item chạy mà người dùng chỉ đang xem log/hàng trống chờ, chuyển sang `DuckState.sleeping` (mắt nhắm, thở `3.2s` + `Zzz` nhỏ mờ `0.7` — chỉ khi `windowVisible`).
  3. **Batch vừa kết thúc toàn thắng (`queue.celebrates` / `takeCelebration()` == true):**
     - `t = 0.00s` (onAppear trên `ConversionQueueView`): Trưởng kho bật `DuckState.success` one-shot (`0.65s`), đồng thời `ConfettiBurst` (`1.1s`) bung trên header và tiêu đề đóng dấu `StampIn` như wave hiện tại.
  4. **Batch kết thúc có lỗi (`failedCount > 0`):**
     - Trưởng kho giữ `DuckState.fail` tĩnh nhẹ (`size: 40`), không rung mạnh để không làm xao nhãng nút `Retry Failed` và link `Show Log`.
- **Duck mini trên item đang chạy (`.preparing` / `.converting`):**
  - Trong `ConversionQueueView.row(_:)` (`statusLabel`) và `WorkspaceGrid.QueueCard` (`busyChip`):
    - Thay `BusyMark` (hoặc đặt `DuckMiniRunner(size: 16)` ngay bên trái nhãn `"Converting"` / `"In transit"`): vịt mini ở tư thế `.sneaking` (agent) / `.working` (standard) nghiêng nhẹ `4°`, kèm một chấm kiện `4×4` màu `Theme.Colors.primary` nhấp nhô nhẹ theo chu kỳ `0.9s` khi đang xử lý.
  - Item `.done` giữ `DoneMark` xanh (`checkmark.circle.fill` + `bounceSymbol`), item `.failed` giữ `FailedMark` đỏ (`exclamationmark.triangle.fill` + `Shake` amplitude `3`, `0.45s`) — giữ sự rõ ràng ở kích thước `13–16 pt`.
- **Reduce Motion:**
  - Trưởng kho không nhún, không thở `Zzz`, không bung ring/confetti; đổi state bằng cross-fade `0.15s` (`Theme.Motion.fade`).
  - `DuckMiniRunner` đứng thẳng tĩnh (`16×16`) không nhấp nhô; `FailedMark` không `Shake`, `DoneMark` không `bounceSymbol`.

### 2. Spec layout

- **`WorkspaceGrid.header`** ([WorkspaceGrid.swift:36-61](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift#L36-L61)):
  - Đổi thành `HStack(alignment: .center, spacing: Theme.Space.md)` bắt đầu bằng `DuckStageView(state: supervisorState, look: .followMode, size: 40)` → `VStack` (`runningTitle`, `runningSubtitle`) → `Spacer` → nút `Cancel Batch`.
  - Giữ nguyên `batchProgress`, `LazyVGrid` (`minCardWidth = 220`), `QueueCard` (`minHeight = 96`, `PercentLoader`).
- **`ConversionQueueView`** ([ConversionQueueView.swift:30-88](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift#L30-L88)):
  - Bọc header hiện tại trong `HStack(alignment: .top, spacing: Theme.Space.md)`: `DuckStageView(state: supervisorState, look: .followMode, size: 40)` bên trái cặp `title` (`StampIn`) + `subtitle`, giữ nguyên `.overlay { ConfettiBurst ... }` phủ lên cụm header.
  - Giữ nguyên `ProgressView` (khi `queue.isRunning`), `rowsCard` (`ScrollView` trên nền `Theme.Colors.canvas`), `logPopover` (width `420`, `LogExcerpt`, nút `Copy Log`), và `footer` (`ViewThatFits(in: .horizontal)`).
- **`BusyMark`** ([ConversionQueueView.swift:309-318](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift#L309-L318)):
  - Giữ struct `BusyMark` làm điểm thay duy nhất để cả `ConversionQueueView` và `WorkspaceGrid` tự đồng bộ: dùng `DuckStageView(state: .sneaking, look: .followMode, size: 16, isActive: true)` (hoặc `18×18` nếu đặt trong `QueueCard` chip `height: 20`). Kiểm tra độ nét đường path `DuckArt` ở `16–18 pt`: nếu ở `16 pt` đường vành mũ quá mảnh, dùng `18 pt` cho `QueueCard` / `row` (`frame(width: 18, height: 18)`).

### 3. Bảng copy cần thêm/sửa

**Không bắt buộc thêm copy mới** — toàn bộ nhãn trạng thái vẫn lấy từ `queue.*` trong [copy-sheets.json](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-sheets.json) và [copy.json](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json). Trường hợp PM muốn hiện tooltip/nhãn phụ nhỏ khi trưởng kho chuyển sang trạng thái ngủ nghỉ (`.sleeping`), dùng key đề xuất sau:

| Key đề xuất (tùy chọn) | `standard` (`en`) | `standard` (`vi`) | `agent` (`en`) | `agent` (`vi`) |
|---|---|---|---|---|
| `queue.supervisor.resting` | `Queue idle` | `Hàng đợi đang nghỉ` | `Standing by at the depot` | `Đang trực tại kho` |

### 4. Tương tác + accessibility

- **Logic hàng đợi:** Tuyệt đối không sửa `ConversionQueue.swift` (`panelVisible`, `workspaceGridVisible`, `panelTakesColumn`, `celebrates`, `takeCelebration`).
- **Hit-testing & Popover:** `DuckStageView` ở header và `BusyMark` đều `.allowsHitTesting(false)` và `.accessibilityHidden(true)`. Nút `Show Log` và `logPopover` trên hàng lỗi giữ nguyên vùng bấm.
- **VoiceOver:**
  - `QueueCard` giữ `.accessibilityElement(children: .combine)` (đọc tên + trạng thái + bước hiện tại, không đọc thêm nhãn vịt).
  - `ConversionQueueView` header giữ đọc `title` + `subtitle`; duck trưởng kho ẩn khỏi VoiceOver.
- **Dynamic Type:** `HStack` của header dùng `.fixedSize(horizontal: false, vertical: true)` cho `title`/`subtitle` và `alignment: .top`, nên khi chữ phóng lớn, duck trưởng kho neo ở góc trên-trái không bị cắt hoặc đẩy nút `footer` ra ngoài (vì `rowsCard` tự co trong `ScrollView`).

### 5. AC cho Tester + rủi ro riêng phase

- **Acceptance Criteria:**
  1. `ConversionQueuePanelTests` và `ConversionQueueFlowTests` pass 100%.
  2. Kiểm thử trạng thái trưởng kho:
     - Batch đang chạy → `WorkspaceGrid` hiện `DuckStageView` ở `.working`, item đang chạy hiện `BusyMark` phiên bản duck mini.
     - Batch xong toàn thắng → `ConversionQueueView` hiện `.success` + `ConfettiBurst` 1 lần duy nhất (`takeCelebration()`), mở lại hoặc render lại không bắn confetti lần 2.
     - Batch xong có item lỗi → `.fail`, `logPopover` mở/đóng và `Copy Log` hoạt động bình thường.
     - Batch bị hủy (`stopReason == .cancelled`) → trưởng kho về `.idle` / `.sleeping` êm dịu.
  3. Reduce Motion bật → không có `TimelineView` chạy ở `BusyMark` hay trưởng kho; chỉ cross-fade `0.15s`.
  4. `bash scripts/test.sh` xanh.
- **Rủi ro riêng Phase C:**
  - *Rủi ro:* `DuckArt` có nhiều shape (`DuckBodyShape`, `DuckCrownShape`, `DuckBandShape`, `DuckBrimShape`) nếu render ở `16–18 pt` trong nhiều dòng cùng lúc có thể hơi rối nét hoặc tốn render khi scroll.
  - *Giảm thiểu:* Theo kiến trúc hàng đợi nối tiếp (`ConversionQueue` chạy tuần tự 1 item/lần), tại một thời điểm **chỉ có đúng 1 item duy nhất** có status `.preparing` hoặc `.converting`! Do đó trên toàn lưới/danh sách chỉ có 1 `BusyMark` active tại một thời điểm; vẫn nên test trực quan ở màn hình non-Retina và Retina xem `18 pt` `DuckStageView` có rõ mắt & mũ không (nếu cần, ở `size <= 20` tăng nhẹ độ tương phản viền mũ hoặc bỏ chi tiết ring).

### 6. Khối lượng & thứ tự phụ thuộc

- **Khối lượng:** **S (Nhỏ)** — chủ yếu gắn `DuckStageView` vào header của `WorkspaceGrid`/`ConversionQueueView` và cập nhật `BusyMark`.
- **Phụ thuộc:** Phụ thuộc **Phase A**. Độc lập với Phase B, D, E.

---

## Phase D — Setup / lần chạy đầu (`IntroView`, `SetupView`, `firstRunChecklist`)

> **Phạm vi đầy đủ theo codebase:** Dựa trên [plan.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261214-2002-agent-duck-animation/plan.md) và các file điểm chạm: (1) Cửa sổ Tour mở đầu `IntroWindow` / `IntroView` ([IntroView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift)), (2) Màn hình thiết lập `SetupView` & `SetupWelcome` ([SetupView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift), [SetupFlow.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift)), và (3) `firstRunChecklist` ở cột phải màn hình chính khi chưa có extension ([UserModeView.swift:1436-1573](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1436-L1573)).

### 1. Concept + khung hình (Frame-by-Frame)

#### Khoảnh khắc D1 — `IntroWindow` / `IntroView` ("Vịt đi bộ mở màn + dẫn từng trang tour")
- **Trang 0 (`IntroHeroPage`, xuất hiện lần đầu khi mở cửa sổ `560×620`):**
  - Thay `DuckMark` đứng yên trên trang 0 bằng **chuỗi walk-on ngắn (`0.95s` one-shot)** trên dải `RouteRun`-style (đường nét đứt mảnh `Theme.Colors.primary.opacity(0.40)` vẽ theo sau chân vịt, rộng `~200 pt` giữa sân khấu):
    - `t = 0.00s`: Vịt bắt đầu tại `offsetX = -90 pt` bên trái đường dẫn, `opacity = 0`, tư thế `.sneaking` (agent) hoặc bước đi vui (standard, `lean = 4°`).
    - `t = 0.00s → 0.70s`: 4 bước nhún nhỏ (`0.175s`/bước, mỗi bước nhấc `-4 pt` `.easeOut` rồi đáp `0 pt` `.easeIn` + `squashY = 0.95`) tiến dần về `offsetX = 0`, nét đứt `trim(from: 0, to: progress)` nối đuôi theo giống `RouteRun`.
    - `t = 0.70s → 0.95s`: Vịt dừng ở tâm (`offsetX = 0`, `lean = 0`), mắt chớp nhẹ 1 nhịp (`0.06s` đóng/mở) hoặc hất nhẹ vành mũ (`brimRotation = -4° → 0°`, `Theme.Motion.bouncy`), giữ ở `DuckState.idle` `88×88` và nét đứt bên dưới mờ dần (`opacity → 0`, `0.25s`).
  - Tiêu đề, phụ đề và `AgentStamp` (agent mode) tiếp tục dùng `Staggered` + `StampIn` như hiện có, nhịp vào từ `t = 0.25s`.
- **Trang 1–3 (`IntroStepPage`):**
  - Vịt thu nhỏ còn `scale 0.58` (`~51 pt` hiển thị trong khung `88×88` như hiện tại), đổi pose hướng dẫn theo từng bước:
    - Trang 1 (Pick/Drop): `.working` cầm/đẩy đạo cụ `.crate`/`.puzzle` + nhịp `Pulse(0.10)` & `Drift(5)` khi lật trang.
    - Trang 2 (Convert & Sign): `.working` với đạo cụ `.gear` + nghiêng nhẹ `+3°`.
    - Trang 3 (Enable & Monitor): `.success` (giơ check/chào) rồi nghỉ về `.idle` khi nút `Let's Get Started` hiện lên.
  - **Không phát lại walk-on** nếu người dùng bấm Back về trang 0 (giữ cờ `@State private var hasWalkedOn = false`, set `true` sau lần 1).
- **Reduce Motion:** Bỏ hoàn toàn walk-on, nét đứt, `Pulse`, `Drift`, `markTilt`, và `slide` chuyển trang; chỉ hiện `DuckStageView` tĩnh ở tâm với `Theme.Motion.fade` (`0.15s`).

#### Khoảnh khắc D2 — `firstRunChecklist` ở cột phải màn hình chính ("Chưa có extension nào")
- **Vị trí:** `RecentConversions.firstRunChecklist` ([UserModeView.swift:1436-1479](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1436-L1479)).
- **Thay thế:** Trong `checklistHeader`, thay `Image(systemName: "shippingbox")` (`24×24`, dùng `Drift`) bằng **`DuckStageView(state: checklistDuckState, look: .followMode, size: 40)`**:
  - `t = 0.00s → 0.55s` (lần đầu hiện empty state): Vịt nghiêng nhẹ vẫy chào 1 lần (`bodyRotation: -4° → 4° → 0°` trên `Theme.Motion.gentle`), sau đó đứng ở `.idle` nhìn xuống 3 bước trong `checklistCard`.
  - Khi người dùng hoàn tất bước 1 (`setup.isComplete == true`): vịt phản hồi bằng 1 nhịp `.success` ngắn (`0.5s`) rồi về `.idle` chỉ sang bước 2 (cũng không lặp vòng vô hạn).
  - Trong `checklistCard`: giữ nguyên `StepBadge` (`1 / 2 / 3` → check xanh), chỉ thêm viền focus nhẹ `Theme.Colors.primary.opacity(0.18)` trên hàng đang mở (`open == true`) để đồng bộ mắt nhìn với vịt.
- **Reduce Motion:** Vịt đứng thẳng ở `.idle` ngay khi xuất hiện (`Theme.Motion.fade` `0.15s`), không vẫy chào và không nhảy `.success` khi hoàn thành bước 1.

#### Khoảnh khắc D3 — `SetupView` & `SetupWelcome` (lần đầu cài đặt)
- **`SetupView.checklist` (`header`):**
  - Thêm `DuckStageView(state: setupDuckState, look: .followMode, size: 56)` ngay phía trên `CopyText("setup.header.title")`:
    - Khi `flow.preparing == true` hoặc `checking == true`: `.working` (prop `.radar` hoặc `.gear`).
    - Khi bước đang mở là `.engine` bị lỗi (`readinessRow == .failed`): `.fail` tĩnh (không rung mạnh, không báo động đỏ gắt).
    - Khi `flow.isDone(flow.step)` chuyển `true` (ngay trước nhịp `0.6s` trong `SetupFlow.stepCompleted()`): vịt nhảy `.success` nhẹ 1 nhịp.
    - Bình thường: `.idle`.
- **`SetupWelcome`:** Đã có `DuckMark(look: .followMode, size: 96)` với `scaleEffect(0.85 → 1)` + `opacity`; nâng cấp dùng `DuckStageView(state: .success, look: .followMode, size: 96)` chạy 1 lần lúc vừa tới màn Welcome rồi nghỉ ở `.idle`.
- **Bảo toàn Wave 13 S2 (`SetupFlow`):** Giữ nguyên toàn bộ `SetupFlow.finish(openImport:)` và `SetupFlow.importClosed()` — không thêm delay animation mới chặn `awaitingImport`, đảm bảo `IntroWindow` vẫn đợi sheet `ChromeImport` đóng xong mới mở!
- **Reduce Motion:** Cross-fade `0.15s` giữa các trạng thái trên `SetupView.header` và `SetupWelcome`, bỏ scale `0.85 → 1`.

### 2. Spec layout

- **`IntroView`** ([IntroView.swift:59-102](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L59-L102)):
  - Thay `DuckMark` trong `mark` bằng `ZStack` cao `88 pt` (rộng `220 pt` cho đường ray walk-on ở dưới chân `y = 82 pt` chỉ hiện trong `0.95s` trang 0 khi `!reduceMotion`). Không đổi `stage` geometry (`560×620` window).
- **`RecentConversions.checklistHeader`** ([UserModeView.swift:1457-1479](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1457-L1479)):
  - `HStack(alignment: .top, spacing: Theme.Space.sm)`: ô trái rộng `40×40` chứa `DuckStageView` (thay cho `24×24 shippingbox`), cột phải giữ nguyên `main.onboard.title` (`Theme.Font.bodyStrong()`) + `main.onboard.subtitle` (`Theme.Font.caption()`).
  - Trong cột `360 pt` (`padding Theme.Space.lg = 16` → còn `328 pt`), tiêu đề vẫn còn `328 - 40 - 8 = 280 pt` (đủ rộng để không xuống dòng quá 2 dòng).
- **`SetupView.header`** ([SetupView.swift:129-148](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L129-L148)):
  - Chèn `DuckStageView(..., size: 56)` trên cùng của `VStack(spacing: Theme.Space.sm)`, vẫn nằm trong `ScrollView` có `frame(minHeight: geo.size.height)` của cửa sổ `540×600`, nên không bao giờ cắt nút `primary` khi hộp chẩn đoán hoặc Dynamic Type mở rộng.

### 3. Bảng copy cần thêm/sửa

Toàn bộ copy màn hình Intro (`briefing.*`), Setup (`setup.*`), và Checklist (`main.onboard.*`) đã đủ 4 biến thể. Chỉ đề xuất 1 key phụ tùy chọn nếu muốn hiển thị dòng giải thích ngắn dưới `header` khi `flow.preparing == true`:

| Key đề xuất (tùy chọn) | `standard` (`en`) | `standard` (`vi`) | `agent` (`en`) | `agent` (`vi`) |
|---|---|---|---|---|
| `setup.preparing.caption` | `Checking your Mac before we start…` | `Đang kiểm tra máy trước khi bắt đầu…` | `Scouting your setup before we move…` | `Đang kiểm tra địa bàn trước khi xuất phát…` |

*(Ghi chú: không thêm copy cho `IntroView` hay `firstRunChecklist` vì các chuỗi hiện tại đã trọn vẹn và tự nhiên với diễn hoạt vịt.)*

### 4. Tương tác + accessibility

- **Bảo toàn hành vi First-run & Sheet Order (Wave 13 S2):**
  - `IntroWindow.showIfDue()` vẫn giữ nguyên điều kiện `SetupFlow.shared.isComplete && !SetupFlow.shared.isActive`.
  - `SetupFlow.finish(openImport: true)` mở `ChromeImport` trước, chỉ gọi `presentIntro()` sau `importClosed()`.
  - `IntroRecords` vẫn đánh dấu đã xem trước khi mở cửa sổ để walk-on chỉ diễn ra ở lần chạy đầu (hoặc khi mở thủ công từ `Help → Welcome Tour / Mission Briefing`).
- **VoiceOver:**
  - `DuckStageView` trong `IntroView`, `SetupView`, `firstRunChecklist` đều `.accessibilityHidden(true)`.
  - `IntroView.announce(_:)` khi lật trang vẫn đọc số trang + tiêu đề trang; `checklistRow` vẫn giữ tách biệt nhóm text (`title + desc` + `accessibilityValue` status) khỏi nút `Button` bên trong.
  - `SetupView.engineHeader` giữ nguyên `.accessibilityLabel(label)` và `.accessibilityValue(engineValue)` như cũ.
- **Dynamic Type:** `IntroView.stage`, `SetupView`, và `firstRunChecklist` đều đã bọc trong `ScrollView(.vertical)` nên chữ lớn vẫn cuộn sạch sẽ mà không đụng duck stage.

### 5. AC cho Tester + rủi ro riêng phase

- **Acceptance Criteria:**
  1. `SetupFlowTests`, `IntroDecisionTests`, `IntroWindowChromeTests` pass 100% — `testFinishingWithImportHoldsTheBriefingUntilTheSheetCloses` phải xanh nguyên bản.
  2. Walk-on trên `IntroView` trang 0 chỉ chạy 1 lần lúc mở cửa sổ; bấm `Next` sang trang 1 rồi `Back` về trang 0 không replay walk-on.
  3. Mở lần thứ 2 bình thường (đã có history / `welcomeSeen`) không tự động bật `IntroWindow` hay `SetupView`.
  4. `firstRunChecklist` chỉ hiện khi history rỗng và `nativeExtensions` rỗng (`showsFirstRunChecklist == true`); sau khi convert extension đầu tiên, chuyển sang danh sách recent gọn gàng, không còn `DuckStageView` chạy ngầm.
  5. `bash scripts/test.sh` xanh.
- **Rủi ro riêng Phase D:**
  - *Rủi ro:* Thêm `DuckStageView` `56 pt` ở `SetupView.header` trên cửa sổ min `540×600` làm hộp checklist khi mở step `.signing` (có `codeBlock`) hoặc step `.engine` (có `diagnostic`) bị tràn xuất hiện thanh cuộn ở cỡ chữ mặc định.
  - *Giảm thiểu:* Giới hạn kích thước duck ở `SetupView.header` tại `52–56 pt` và `padding(.bottom, 0)` (không thêm spacing thừa); Tester đo trực tiếp trên cửa sổ `540×600` ở trạng thái mở step `.signing` (`signIn` leg) đảm bảo nút `primary` vẫn nằm trong viewport không cần scroll ở cỡ chữ mặc định.

### 6. Khối lượng & thứ tự phụ thuộc

- **Khối lượng:** **M (Vừa)** — chạm 3 màn hình (`IntroView`, `SetupView`, `firstRunChecklist`) nhưng logic flow hoàn toàn giữ nguyên.
- **Phụ thuộc:** Phụ thuộc **Phase A**. Nên triển khai **sau** Phase B và C (hoặc song song vì chạm file khác nhau).

---

## Phase E — Sức khoẻ & tín hiệu trạng thái (`SigningWarningAlert`, `HealthBanner`, `CertificateExpiryDialog`, `TrashFailureBanner`)

> **Giới hạn từ kế hoạch tổng:** `StatusItemController` (menu bar) **KHÔNG ĐỤNG** — menu bar giữ tĩnh, sạch (`menubar-plain@2x` / `menubar-hat@2x`).

### 1. Concept + khung hình (Frame-by-Frame)

Tôn trọng bản chất nghiêm túc của các cảnh báo hệ thống (chữ ký, hết hạn chứng chỉ, lỗi gỡ app): **không có animation lặp (zero loop)**, chỉ dùng **pose tĩnh biểu cảm rõ ràng** đi kèm **1 nhịp micro-motion xuất hiện (`StampIn` hoặc `fade`)** để tăng tính nhận diện mà không gây mỏi mắt hay làm chậm thao tác xác nhận.

- **Điểm E1 — `HealthBanner`, `CertificateBanner`, `TrashFailureBanner`** ([HealthBanner.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift), [TrashFailureBanner.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/TrashFailureBanner.swift)):
  - Trong `NoticeBanner`: thay icon đơn `15 pt` (`Image(systemName: symbol)`) ở cột trái của banner bằng **`HealthDuckBadge` (`32×32`)**: `DuckStageView(state: bannerState, look: .followMode, size: 30, isActive: false)` kết hợp **1 badge status mini `14×14`** gắn đè góc dưới-phải (`symbol` tương ứng của banner: `exclamationmark.triangle.fill`, `key.fill`, `xmark.octagon.fill`):
    - `HealthBanner` / `TrashFailureBanner` / `CertificateBanner(.expiring)`: `bannerState = .fail` (nhưng nhẹ: mắt cảnh giác, không rung), badge vàng `Theme.Colors.accentYellowText` trên nền `Theme.Colors.surface`.
    - `CertificateBanner(.expired)`: `bannerState = .fail`, badge đỏ `Theme.Colors.accentRed` trên nền `Theme.Colors.surface`.
    - `CertificateBanner(.renewed)`: `bannerState = .idle` (với vòng điểm nhấn `Theme.Colors.primary`), badge `key.fill` màu `Theme.Colors.primary`.
  - **Nhịp motion (one-shot):** Khi banner vừa xuất hiện (hoặc khi `symbolPhase` tăng do bấm `Retry` vẫn còn lỗi ở `TrashFailureBanner` / số item tăng ở `HealthBanner`), chỉ phát **1 nhịp `Pulse(phase: symbolPhase, amount: 0.12)` trong `0.35s`** (`Theme.Motion.micro`) hoặc `StampIn(shown: shown, from: 1.12)` — **giảm từ 3 nhịp `1.5s` xuống 1 nhịp gọn `0.35s`**, rồi dừng hoàn toàn.
- **Điểm E2 — `CertificateExpiryDialog`** ([CertificateExpiryDialog.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift)):
  - Thay khối icon `52×52` trên đầu modal sheet bằng **`DuckStageView(state: status.isExpired ? .fail : .idle, look: .followMode, size: 56, isActive: false)`** ngồi trên nền tròn/squircle `shown.tint.opacity(0.15)` + viền `shown.tint`, kèm badge symbol `18×18` ở góc `.bottomTrailing`.
  - **Nhịp motion:** Kế thừa `.modifier(SheetEntrance())` toàn sheet + badge status đóng 1 lần bằng `StampIn(shown: appeared, from: 1.25, tilt: -6)` (`Theme.Motion.durationStamp`, `0.22s`), không có loop.
- **Điểm E3 — `SigningWarningAlert`** ([App.swift:487-545](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift#L487-L545)):
  - **Lưu ý kỹ thuật quan trọng:** `SigningWarningAlert` hiện dùng SwiftUI `.alert(...)` (render qua `NSAlert` của macOS) nên **không thể nhúng trực tiếp SwiftUI `DuckStageView` vào trong body alert**. Designer đề xuất **hai phương án để user & PM chốt**:
    - **Phương án 1 (Khuyến nghị — nâng chuẩn trải nghiệm):** Chuyển `SigningWarningAlert` sang **modal `.sheet(isPresented: $vm.showAdhocWarning)`** (`SigningWarningSheet`, `width: 440`, nền `Theme.Colors.canvas`, `.modifier(SheetEntrance())`, đồng bộ thiết kế với `CertificateExpiryDialog` và `WebStoreInstallConfirmSheet`). Khi đó đặt `DuckStageView(state: .idle, look: .followMode, size: 56, isActive: false)` kèm badge `shield.lefthalf.filled` (`Theme.Colors.accentYellowText` trên nền `Theme.Colors.surface`) với `StampIn(from: 1.2)` one-shot, giữ nguyên 3 nút (`Convert Anyway`, `Open Xcode`, `Cancel` với `.cancelAction`) và toàn bộ callback `confirmParkedBatch` / `discardParkedBatch` / `SigningAlertChoice`.
    - **Phương án 2 (Tối giản — giữ `NSAlert` nguyên bản):** Giữ `.alert(...)` của SwiftUI và **không** can thiệp AppKit alert, chỉ nâng cấp `HealthBanner` + `CertificateBanner` + `TrashFailureBanner` + `CertificateExpiryDialog`.
- **Reduce Motion (tất cả E1–E3):** Bỏ `Pulse` và bỏ scale/tilt của `StampIn`; giữ nguyên pose tĩnh + fade `0.15s` (`Theme.Motion.fade`).

### 2. Spec layout

- **`NoticeBanner`** ([HealthBanner.swift:5-62](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L5-L62)):
  - Cột icon bên trái trong `content`: đổi `frame(width: 18)` thành `frame(width: 34, height: 34)` chứa `DuckStageView(size: 30)` + badge `14×14` góc dưới-phải (`Circle().fill(Theme.Colors.surface)` rồi mới `.overlay(Circle().fill(tint.opacity(0.15)))` và symbol `tint` bên trên).
  - Giữ `textMinWidth: 280` và `ViewThatFits(in: .horizontal)` nên trên cửa sổ hẹp nút action vẫn tự xuống hàng dưới, không bóp chữ.
  - **Luật Contrast AA:** Trên nền tint `tint.opacity(0.12)` của banner, giữ nguyên text tiêu đề `Theme.Colors.ink` và chi tiết `Theme.Colors.body` (tuyệt đối không dùng `mute`, `ash`, `accentYellow` non-Text — bảo toàn `ContrastTests.testNoticeBannerCopyMeetsAAOnItsWarningTint`).
- **`CertificateExpiryDialog`** ([CertificateExpiryDialog.swift:86-164](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift#L86-L164)):
  - Giữ khung `width: 460`, padding `Theme.Space.xl`, nền `Theme.Colors.canvas`, các khối text + monospace path + `needs_xcode` + 2 nút `Later` / `Renew` giữ nguyên thứ tự và spacing `Theme.Space.lg`. Chỉ thay khối icon `52×52` trên đỉnh thành khung `56×56`.
- **`SigningWarningSheet` (nếu chọn Phương án 1):**
  - `width: 440`, padding `Theme.Space.xl`, `Theme.Colors.canvas`: Header `DuckStageView` (`56×56`) + `title` (`Theme.Font.headingMD()`) → `message` (`Theme.Font.body()`, `Theme.Colors.body`, `.fixedSize(horizontal: false, vertical: true)`) → hàng 3 nút (`Cancel` ghost bên trái, `Open Xcode` tertiary + `Convert Anyway` primary bên phải, hoặc xếp dọc nếu `ViewThatFits` thấy chật ở bản tiếng Việt).

### 3. Bảng copy cần thêm/sửa

**Không thêm và không sửa copy.** Các chuỗi `signing.alert.*`, `cert.expiry.*`, `cert.renewed.*`, `settings.extensions.health.*`, `settings.extensions.trash_failed.*` đã có đủ 4 biến thể và giữ giọng rõ ràng, nghiêm túc ở cả 2 mode (không đùa cợt trên cảnh báo bảo mật/chữ ký).

### 4. Tương tác + accessibility

- **Hành vi modal & state binding:**
  - `CertificateExpiryDialog`: vẫn dùng `SheetEntrance()`, nút `Remind Me Later` vẫn gắn `.keyboardShortcut(.cancelAction)`, `Renew` vẫn gắn `.keyboardShortcut(.defaultAction)`.
  - `SigningWarningAlert` (nếu chuyển `.sheet`): vẫn bind trực tiếp `$vm.showAdhocWarning`, không cho phép swipe/tap ngoài tắt nhầm nếu macOS sheet cần trả lời rõ (gắn `.interactiveDismissDisabled(true)` trên macOS 15+ để giữ đúng hành vi ép chọn 1 trong 3 nút giống `NSAlert`!), và giữ `Esc` kích hoạt nhánh `Cancel` (gọi `discardParkedBatch()` + `SigningAlertChoice.recordCancel()`).
  - Kiểm tra va chạm sheet: trước khi `showAdhocWarning` bật lên, `ChromeImportView` và `WebStoreLinkSheet` đã đóng xong, `showStorePrompt` đã tự tắt (`UserModeView:135`).
- **VoiceOver:** Toàn bộ `DuckStageView` và badge icon trên banner/dialog đều `.accessibilityHidden(true)`. `TrashFailureBanner.retryAnnouncement(...)` giữ nguyên 100%.
- **Contrast:** Kiểm tra chặt với `ContrastTests`:
  - `NoticeBanner` không dùng `Theme.Colors.accentYellow` mà truyền `Theme.Colors.accentYellowText` (đã đúng trong `HealthBanner:197`, `TrashFailureBanner:27`, `CertificateBanner:307`).
  - Badge gắn góc trên `DuckStageView` phải vẽ `Theme.Colors.surface` đặc bên dưới lớp tint để đạt `>= 4.5:1` / `>= 3:1` theo WCAG.

### 5. AC cho Tester + rủi ro riêng phase

- **Acceptance Criteria:**
  1. `ContrastTests`, `CertificateExpiryStatusTests`, `TrashFailureSurfaceTests` pass 100% (chú ý `TrashFailureSurfaceTests` có thể đọc cấu trúc `TrashFailureBanner(...)` nên không đổi tên/chữ ký struct).
  2. `ConversionQueueFlowTests` (đặc biệt test liên quan `vm.showAdhocWarning` & `parkedBatch`) pass 100%.
  3. Mở Settings → General/Extensions với banner health, banner chứng chỉ, `TrashFailureBanner`, `CertificateExpiryDialog`:
     - Không có `TimelineView` hay `repeatForever` chạy trên các banner/dialog.
     - Chữ và icon giữ đúng chuẩn AA ở cả Light & Dark mode.
     - Nếu `SigningWarningAlert` chuyển `.sheet`: không thể thoát mà bỏ lửng `parkedBatch` (Esc hoặc Cancel đều chạy `discardParkedBatch()`, Enter/Click chạy `confirmParkedBatch()` / `convertIgnoringSigning()`).
  4. `StatusItemController` (`menubar-plain@2x`, `menubar-hat@2x`) **không có bất kỳ diff nào**.
  5. `bash scripts/test.sh` xanh.
- **Rủi ro riêng Phase E:**
  - *Rủi ro:* Chuyển `SigningWarningAlert` từ `.alert` sang `.sheet` trên `VibeduckApp` (`App.swift:225`) có thể xung đột nếu tại thời điểm đó cửa sổ chính đang hiện một `.sheet` khác (ví dụ người dùng chưa đóng `AdHocGuideSheet` hoặc `StoreButtonPromptSheet` trước khi bấm hotkey Convert).
  - *Giảm thiểu:* Hoặc gắn `.sheet(isPresented: $vm.showAdhocWarning)` ở đúng vị trí modifier ngoài cùng hoặc giữ **Phương án 2** (giữ native `.alert` cho `SigningWarningAlert` — chỉ tạo `NSImage` tĩnh từ `DuckArt` nếu muốn đổi icon `NSAlert`, không đổi `.alert` thành `.sheet`), tránh hoàn toàn rủi ro sheet stacking.

### 6. Khối lượng & thứ tự phụ thuộc

- **Khối lượng:** **S (Nhỏ)** (hoặc **S–M** nếu chuyển `SigningWarningAlert` sang `.sheet`).
- **Phụ thuộc:** Phụ thuộc **Phase A**. Độc lập hoàn toàn với B, C, D.

---

## Mục tổng — So sánh 5 Phase & Khuyến nghị

### Bảng so sánh 5 phase

| Phase | Phạm vi chính | Khối lượng | Rủi ro kỹ thuật | Giá trị lộ diện với người dùng | Bắt buộc / Phụ thuộc |
|---|---|---|---|---|---|
| **A — Animation Kit** | `DuckState`, `DuckProp`, `DuckPose.preset`, `DuckStageView` | **M** (Vừa) | **Thấp** (chỉ thêm API, giữ nguyên `DuckMark`/`DuckScene`) | Thấp trực tiếp (nền cho B–E) | **Bắt buộc làm trước** |
| **B — Main Convert Flow** | `EmptyDropCard`, `ConvertingCard`/`PhaseStepper`, `DeliveredCard`, `FailedCard` | **L** (Lớn) | **Vừa** (chiều cao `800×600` ở Agent mode, `cardPicks`, Wave 14 blocks) | **Cao nhất** (màn hình người dùng nhìn 90% thời gian) | Phụ thuộc A |
| **C — Batch Queue** | `WorkspaceGrid` (đang chạy) + `ConversionQueueView` (kết thúc) + `BusyMark` | **S** (Nhỏ) | **Thấp** (không đụng logic `ConversionQueue`, chú ý độ nét `18 pt`) | **Cao** (trải nghiệm import hàng loạt rất sinh động) | Phụ thuộc A |
| **D — Setup & Intro** | `IntroView` walk-on, `firstRunChecklist`, `SetupView`/`SetupWelcome` | **M** (Vừa) | **Thấp–Vừa** (chiều cao `540×600` của `SetupView`, thứ tự sheet S2) | **Trung bình–Cao** (ấn tượng lần đầu mở app) | Phụ thuộc A |
| **E — Health & Alerts** | `NoticeBanner` (`Health`, `Cert`, `Trash`), `CertificateExpiryDialog`, `SigningWarningAlert` | **S** (Nhỏ) | **Thấp** (riêng `SigningWarningAlert` có tradeoff `.alert` vs `.sheet`) | **Thấp–Trung bình** (tăng độ đồng bộ, chỉ thấy khi có sự cố) | Phụ thuộc A |

### Khuyến nghị thứ tự & phương án tối giản

1. **Thứ tự triển khai tối ưu (theo giá trị lộ diện giảm dần):**
   **`Phase A` → `Phase B` → `Phase C` → `Phase D` → `Phase E`**
   - Lý do: Người dùng mở app sẽ gặp màn hình chính (`B`) và batch import (`C`) nhiều nhất; làm `B` và `C` ngay sau `A` cho thấy 80% giá trị nâng cấp của 3.0.20, đồng thời kiểm nghiệm thực tế `DuckStageView` ở đủ mọi kích thước (`18 pt`, `28 pt`, `40 pt`, `64 pt`) trước khi đưa vào `SetupView`/`IntroView` (`D`).
2. **Nếu muốn tối giản phạm vi (rút còn 3 wave cốt lõi):**
   - **Giữ lại:** **A + B + C** (đây là 3 wave tạo bản sắc rõ nhất và rủi ro/công sức cân đối nhất).
   - **Có thể gộp hoặc hoãn:**
     - **Gộp D một phần vào B/C hoặc đẩy sau:** `SetupWelcome` và `IntroView` hiện đã có sẵn `DuckMark` (vốn đã chạy `Pulse` + `Drift` + `Staggered` khá mượt); phần giá trị nhất của D là `firstRunChecklist` ở `UserModeView` có thể giữ lại hoặc làm gọn sau.
     - **Bỏ/hoãn E (hoặc bỏ `SigningWarningAlert` khỏi E):** Trong trạng thái cảnh báo nghiêm trọng (chứng chỉ hết hạn, lỗi gỡ app), icon hệ thống rõ ràng (`exclamationmark.triangle.fill`, `xmark.octagon.fill`) vốn đã dễ đọc và đạt chuẩn AA tốt; giữ `E` ở mức tùy chọn cuối cùng (hoặc giữ nguyên `SigningWarningAlert` dùng native `.alert` để không đụng sheet-stacking).

---

Status: DONE
Summary: Đã hoàn tất brief thiết kế chi tiết frame-by-frame, spec layout theo token gốc, bảng copy 4 biến thể, quy tắc accessibility/Reduce Motion và AC kiểm thử cho cả 5 phase A–E tại [designer-261214-2005-duck-animation-phases-brief.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261214-2005-duck-animation-phases-brief.md).
Concerns/Blockers: Có 2 điểm cần user/PM chốt trước khi sang phase tương ứng: (1) Ở Phase C, khi batch đang chạy màn hình hiện `WorkspaceGrid` trước rồi mới chuyển sang `ConversionQueueView` khi kết thúc, nên brief đã bao phủ cả hai view; (2) Ở Phase E, `SigningWarningAlert` đang dùng native SwiftUI `.alert` nên không nhúng được view SwiftUI tùy biến — đã đề xuất 2 phương án (chuyển sang `.sheet` có `.interactiveDismissDisabled(true)` hoặc giữ native `.alert`) để user/PM quyết định.
