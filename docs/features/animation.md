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
  chối, cả thẻ rung ngang một lần rồi dừng (`Shake`, `Sources/UserModeView.swift:380`,
  phát `failShake += 1` ở `:119` và `:956`).
- **Health banner:** biểu tượng cảnh báo xung 3% một lần mỗi khi số mục cần
  chú ý đổi (`Pulse`, `Sources/Features/Health/HealthBanner.swift:51`,
  `playPulse()` `:235`).
- **Agent mode:** biểu tượng Safari ở đầu route "Thành phố Chromium → Căn cứ
  Tác chiến Safari" pulse khi một "thùng hàng" giao đến (`Pulse` ở
  `Sources/Features/Main/AgentChrome.swift:66`), và tem CLASSIFIED đập xuống bằng
  hiệu ứng `StampIn` khi thẻ delivered hiện (`Sources/Features/Main/MainCards.swift:162-165`,
  tem là `AgentStamp` ở `Sources/Design/Components.swift:173`).
- **Thẻ delivered (standard):** biểu tượng bounce một lần khi thẻ hiện
  (`bounceSymbol`, `Sources/Features/Main/MainCards.swift:213`), và các biểu tượng
  khác pulse khi giá trị đổi (`:357`, `:394`).
- **Phase stepper:** khi đang chạy, icon gear đổi màu theo vòng lặp
  (`runningGear`, `Sources/Features/Main/PhaseStepper.swift:202`) và đổi symbol
  bằng cross-fade thay vì nhảy cứng (`replaceSymbol`, `:196`).
- **Route của agent mode:** một vệt gạch đứt chạy song song dưới chip route, và
  thùng hàng (`shippingbox.fill`) di chuyển theo `progress` 0→1 — vị trí của
  thùng hàng chính là tiến độ conversion, không phải vòng lặp
  (`RouteRun`, `Sources/Features/Animation/RouteRun.swift:11-56`, được đặt trong
  `RouteRow` ở `AgentChrome.swift:36-52`; chỉ agent mode mới vẽ hàng này,
  `UserModeView.swift:221-223`).

Riêng màn trình diễn suit-up/suit-down của agent mode là một timeline riêng, được
mô tả ở `docs/features/agent-mode.md`.

## File chính

| File | Vai trò |
|---|---|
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
# kỳ vọng (12 dòng): Pulse ở UserModeView.swift:370, IntroView.swift:65,
#   HealthBanner.swift:51, AgentChrome.swift:66, Theme.swift:553;
#   Shake ở UserModeView.swift:380 và ConversionQueueView.swift:331;
#   Squash ở DropGlyph.swift:45; StampIn ở UserModeView.swift:1711,
#   IntroTourPages.swift:43, ConversionQueueView.swift:39 và MainCards.swift:165

# 2. RouteRun chỉ được dùng ở agent mode.
grep -rn 'RouteRun(' Sources -r | grep -v 'Features/Animation/RouteRun.swift'
# kỳ vọng: một dòng duy nhất ở AgentChrome.swift:47

# 3. Các helper SF Symbol của MainMotion đều có call site; không còn guard #available.
grep -rn 'bounceSymbol\|pulseSymbol\|replaceSymbol\|runningGear' Sources -r | grep -v MainMotion.swift
# kỳ vọng: SettingsView.swift:561, ConversionQueueView.swift:348, MainCards.swift:213,357,394,
#           PhaseStepper.swift:196,198,202 và DropGlyph.swift:39
grep -c 'available' Sources/Features/Main/MainMotion.swift   # kỳ vọng: 0

# 4. Token animation tồn tại ở đúng một chỗ.
grep -n 'static let snappy\|static let bouncy\|static let durationStamp\|static let fade\|static func pick' Sources/Design/Tokens.swift

# 5. Mọi modifier đều đọc Reduce Motion.
grep -c 'accessibilityReduceMotion' Sources/Features/Animation/Motion.swift Sources/Features/Animation/RouteRun.swift Sources/Features/Main/MainMotion.swift
# kỳ vọng: 5, 1, 3
```

Nếu một call site ở lệnh 1–3 biến mất (modifier thành code chết) hoặc số dòng ở
lệnh 5 đổi, tài liệu này đã lệch — sửa trước khi dùng làm căn cứ.
