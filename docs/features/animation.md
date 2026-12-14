# Animation (hiệu ứng chuyển động nhỏ)

Các chuyển động nhỏ của app được điều khiển theo một nguyên tắc chung: hoặc
theo một biến `phase` có thể animate (mỗi đơn vị `phase` là một chu kỳ, số nguyên
nghỉ ở trạng thái identity, nên replay chỉ cần `phase += 1` trong
`withAnimation` — không cần timer hay bước reset), hoặc là hiệu ứng SF Symbol
một lần. Tất cả đều là transform/opacity nên ở lại GPU. Reduce Motion tắt chuyển
động, các entrance chỉ giữ lại fade.

## Người dùng thấy gì

- **Drop zone:** khi đang kéo file qua cửa sổ chính, glyph thả bị squash ở mép
  dưới (`Squash`, áp ở `Sources/Features/Main/DropGlyph.swift:45`); khi thả bị từ
  chối, cả thẻ rung ngang một lần rồi dừng (`Shake`, `Sources/UserModeView.swift:384`,
  phát `failShake += 1` ở `:123` và `:968`).
- **Health banner:** biểu tượng cảnh báo xung 3% một lần mỗi khi số mục cần
  chú ý đổi (`Pulse`, `Sources/Features/Health/HealthBanner.swift:51`,
  `playPulse()` `:243`).
- **Agent mode:** biểu tượng Safari ở đầu route "Thành phố Chromium → Căn cứ
  Tác chiến Safari" pulse khi một "thùng hàng" giao đến (`Pulse` ở
  `Sources/Features/Main/AgentChrome.swift:66`), và tem CLASSIFIED đập xuống bằng
  hiệu ứng `StampIn` khi thẻ delivered hiện (`Sources/Features/Main/MainCards.swift:225`,
  tem là `AgentStamp` ở `Sources/Design/Components.swift:173`).
- **Thẻ delivered (standard):** dấu check xanh bounce một lần khi thẻ hiện
  (`bounceSymbol`, `Sources/Features/Main/MainCards.swift:265`), và tem phiên bản
  đóng xuống bằng `StampIn` (`:391`). Ở thẻ bị từ chối, tam giác cảnh báo pulse
  một lần (`pulseSymbol`, `:469`).
- **Phase stepper:** khi đang chạy, icon gear đổi màu theo vòng lặp
  (`runningGear`, `Sources/Features/Main/PhaseStepper.swift:210`) và đổi symbol
  bằng cross-fade thay vì nhảy cứng (`replaceSymbol`, `:204`).
- **Route của agent mode:** một vệt gạch đứt chạy song song dưới chip route, và
  thùng hàng (`shippingbox.fill`) di chuyển theo `progress` 0→1 — vị trí của
  thùng hàng chính là tiến độ conversion, không phải vòng lặp
  (`RouteRun`, `Sources/Features/Animation/RouteRun.swift:11-56`, được đặt trong
  `RouteRow` ở `AgentChrome.swift:36-52`; chỉ agent mode mới vẽ hàng này,
  `UserModeView.swift:226`).

Riêng màn trình diễn suit-up/suit-down của agent mode là một timeline riêng, được
mô tả ở `docs/features/agent-mode.md`.

## Sân khấu vịt dùng chung (DuckStageView)

Mọi con vịt trong app — thẻ rỗng, ray convert, thẻ giao hàng, thẻ lỗi, header của
lô, header setup, các trang intro, màn chào mừng, alert check update, và dấu nhỏ
trong từng hàng — đều là **một** sân khấu: `DuckStageView`
(`Sources/Features/AgentMode/DuckStageView.swift`). Nó không vẽ con vịt mới; nó
đặt `DuckArt` — artwork đã ship — vào một `DuckPose.preset`
(`Sources/Features/AgentMode/DuckStage.swift`), rồi thu canvas 768 pt xuống kích
thước được yêu cầu. Vì vậy silhouette, gradient teal ba điểm dừng, mũ phớt và mắt
híp là một bản vẽ duy nhất ở mọi kích thước.

**Sáu state, tám prop.** State là `DuckState`: `.idle` (đứng, chớp mắt),
`.working` (cúi tới trước, nhún theo nhịp), `.success` (nhảy một lần, một vòng,
một lượt shine), `.fail` (thân gục, vành mũ sụp), `.sleeping` (thân hạ, mắt nhắm,
thở chậm) và `.sneaking` (cúi thấp, vác kiện). Prop là `DuckProp`: `none`,
`crate`, `puzzle`, `gear`, `radar`, `zzz`, `badgeCheck`, `badgeAlert` — đều là hình
và SF Symbol dựng cạnh vịt, không đụng vào thân. Ngoài `state`, view nhận `size`,
`look` (mũ theo mode hay ép mặc/không mặc), `prop`, `progress`, `showGlow` và
`isActive`.

**Khi nào có frame.** Sân khấu chạy trên `TimelineView(.animation)` 60 fps và tự
dừng theo `DuckStageTiming.timelinePaused`: dừng khi Reduce Motion bật, khi cửa sổ
bị che/khoá (`WindowVisibilityReader`), khi stage không active, hoặc khi state
không phải vòng lặp. Ba state có vòng lặp riêng — `.working` nhún 1,2 giây,
`.sleeping` thở 3,2 giây, `.sneaking` bước 0,4 giây — và `.sneaking` có `progress`
thì **không** loop: vịt chỉ nhích theo tiến độ được truyền vào. `.idle` không loop
mà chớp mắt mỗi 6 giây bằng một `.task(id:)` gắn với trạng thái, cửa sổ, `isActive`
và Reduce Motion, nên task tự huỷ khi một trong bốn điều kiện đổi — không timer nào
sống sót sau khi cửa sổ ẩn. `.success` (0,65 giây) và `.fail` (0,45 giây) là
one-shot: chạy một lần khi vào state, không lặp.

**Hợp đồng `isActive: false`.** Đặt `isActive: false` là nói "đây là ảnh tĩnh":
sân khấu dừng loop, không chạy chớp mắt, và **chặn luôn one-shot** — `enterState`
thoát trước khi `playSuccess`/`playFail` được gọi, nên pose đứng yên đúng như state
đòi. Đây là thứ giữ cho alert update (một tấm ảnh không có gì để xem) và `BusyMark`
trong hàng đợi không tự quay: xem [updates.md](updates.md) và
[batch-convert.md](batch-convert.md). Đổi state trên sân khấu active thì settle
bằng spring của `Theme.Motion`; Reduce Motion thay bằng cross-fade 150 ms.

Sân khấu là trang trí: nó ẩn khỏi VoiceOver và không nhận click. Chữ mô tả trạng
thái luôn nằm ở copy bên cạnh, không nằm trong hình.

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/AgentMode/DuckStageView.swift:22` | Sân khấu vịt dùng chung: một `DuckPose.preset` trên canvas 768, `TimelineView` pause theo cửa sổ/`isActive`/Reduce Motion/state không loop, blink `.task(id:)`, và hợp đồng `isActive: false` (ảnh tĩnh hoàn toàn) |
| `Sources/Features/AgentMode/DuckStage.swift:6` | `DuckState` 6 state (loop/one-shot của từng state), `DuckProp` 8 prop `:67`, `DuckPose.preset` `:95`, `DuckStageTiming` `:158` (chu kỳ, `timelinePaused`, `blinkRuns`) |
| `Sources/Features/Animation/Motion.swift:15-93` | `bump(_:)` (sine một chu kỳ, `:15`) và bốn `ViewModifier` có thể animate: `Pulse` (`:20`), `Squash` (`:38`), `Shake` (`:57`), `StampIn` (`:77`); mỗi cái đọc `\.accessibilityReduceMotion` và về 0 khi Reduce Motion |
| `Sources/Features/Animation/RouteRun.swift:11-56` | `RouteRun` — track gạch đứt + thùng hàng chạy theo `progress`, spring 0.7/0.85 trừ khi Reduce Motion |
| `Sources/Features/Main/MainMotion.swift:8-70` | Bốn helper SF Symbol, mỗi cái một hiệu ứng một lần hoặc gắn trạng thái: `bounceSymbol` (`:8`), `pulseSymbol` (`:13`), `replaceSymbol` (`:18`), `runningGear` (`:25`); ba modifier ở `:30`, `:44`, `:58` |
| `Sources/Design/Tokens.swift:12-31` | Token animation dùng chung: `snappy` (`:13`), `gentle` (`:14`), `bouncy` (`:15`), `micro` (`:16`), `durationStandard` (`:18`), `durationStamp` (`:19`), `fade` (cross-fade 150 ms cho Reduce Motion, `:22`) và `pick(_:reduceMotion:)` (`:26-31`) |

## Trạng thái hiện tại

- **Xong:** tất cả các hiệu ứng trên đều đang được dùng ở ít nhất một chỗ (xem
  bảng trên), đều tôn trọng Reduce Motion; `StampIn` giữ lại fade khi Reduce
  Motion, các modifier phase-based thì tắt hẳn chuyển động.
- **Chưa:** không có test đơn vị cho các modifier này (chúng là side effect thị
  giác); `RevealMotionTests` chỉ pin phần timeline của agent mode.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root.

```bash
# 1. Mỗi modifier trong Motion.swift đều có ít nhất một call site thật.
grep -rn 'modifier(Pulse(\|modifier(Squash(\|modifier(Shake(\|modifier(StampIn(' Sources -r | grep -v 'Features/Animation/Motion.swift'
# kỳ vọng (16 dòng): Pulse ở UserModeView.swift:374, IntroView.swift:80,
#   HealthBanner.swift:51, AgentChrome.swift:66, Theme.swift:553,
#   UpdateUpgradeScene.swift:660;
#   Shake ở UserModeView.swift:384, DuckStageView.swift:97, ConversionQueueView.swift:393;
#   Squash ở DropGlyph.swift:45; StampIn ở UserModeView.swift:1787,
#   IntroTourPages.swift:43, UpdateUpgradeScene.swift:302,
#   ConversionQueueView.swift:59, MainCards.swift:225 và MainCards.swift:391

# 2. RouteRun chỉ được dùng ở agent mode.
grep -rn 'RouteRun(' Sources -r | grep -v 'Features/Animation/RouteRun.swift'
# kỳ vọng: một dòng duy nhất ở AgentChrome.swift:47

# 3. Các helper SF Symbol của MainMotion đều có call site; không còn guard #available.
grep -rn 'bounceSymbol\|pulseSymbol\|replaceSymbol\|runningGear' Sources -r | grep -v MainMotion.swift
# kỳ vọng: SettingsView.swift:561, ConversionQueueView.swift:410,
#           MainCards.swift:265,469, PhaseStepper.swift:204,206,210 và DropGlyph.swift:39
grep -c 'available' Sources/Features/Main/MainMotion.swift   # kỳ vọng: 0

# 4. Token animation tồn tại ở đúng một chỗ.
grep -n 'static let snappy\|static let bouncy\|static let durationStamp\|static let fade\|static func pick' Sources/Design/Tokens.swift

# 5. Mọi modifier đều đọc Reduce Motion.
grep -c 'accessibilityReduceMotion' Sources/Features/Animation/Motion.swift Sources/Features/Animation/RouteRun.swift Sources/Features/Main/MainMotion.swift
# kỳ vọng: 5, 1, 3
```

Nếu một call site ở lệnh 1–3 biến mất (modifier thành code chết) hoặc số dòng ở
lệnh 5 đổi, tài liệu này đã lệch — sửa trước khi dùng làm căn cứ.
