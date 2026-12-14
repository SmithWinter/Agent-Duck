# UI Design Brief — Wave 15 (v3.0.19): Agent Duck Gear Upgrade Update Flow

**Vai trò:** Designer (read-only)  
**Ngày:** 2026-12-14 16:05 (Asia/Saigon)  
**Phạm vi:** Thay trải nghiệm terminal-style của luồng kiểm tra và cài đặt bản cập nhật app ([`Sources/UpdaterUserDriver.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift)) bằng animation **Agent Duck đang nâng cấp trang bị**, thuần SwiftUI + token gốc của app, clean-room theo ADR-0005.  
**Ngoài phạm vi:** Các `NSAlert` chuẩn (permission, found, not found, error, ready, installed) và [`TerminalLogPanel`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift#L161) đang dùng cho Extension Updater tại [`Sources/SettingsView.swift:168`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L168) giữ nguyên.

---

## 1. Concept Animation: "Agent Duck nâng cấp trang bị"

### Bối cảnh thương hiệu hiện có trong mã nguồn
- **Linh vật gốc ([`AppIcon.icon/Assets/icon.png`](file:///Users/merlindumbledore/Projects/Vibeduck/AppIcon.icon/Assets/icon.png) & [`Sources/Features/AgentMode/DuckShapes.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/DuckShapes.swift)):** Hình khối vịt hướng phải (`DuckBodyShape`), thân teal gradient 3 stop (`#2CD5C4` → `#16A094` → `#0C625B`) với cửa vòm đặc trưng (`eoFill`), mắt tròn (`DuckEyeShape`) hoặc mắt nheo đặc vụ (`DuckSlyEyeShape`), và mũ phớt fedora (`DuckCrownShape`, `DuckBandShape`, `DuckBrimShape`) nghiêng +10° (`DuckGeometry.hatTilt`).
- **Tạo tác có sẵn (`Sources/Features/AgentMode/DuckMark.swift`, `DuckScene.swift`, `Sources/Features/Animation/`):**
  - `DuckArt(pose:blink:)` vẽ toàn bộ layer vịt trên canvas `768×768` với `shine` (vệt sáng chéo quét qua silhouette) và `DuckRingShape` (vòng shockwave nét đứt).
  - Các motif sẵn có trong app: thùng tiếp tế (`shippingbox.fill` trong [`RouteRun.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/RouteRun.swift) và [`DropGlyph.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/DropGlyph.swift)), tem đóng dấu `StampIn` ([`Motion.swift:77`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/Motion.swift#L77)), `ConfettiBurst` ([`ConfettiBurst.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Animation/ConfettiBurst.swift)), và `PercentLoader` ([`Components.swift:288`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L288)).
- **Nguyên tắc kỹ thuật:** Thuần SwiftUI (`Shape` / `Path` / `Canvas` / SF Symbols / transform & opacity GPU), **0 dependency ngoài**, tái sử dụng `DuckPaths` + hình khối tự vẽ mới trong code SwiftUI (không cần thêm raster/Lottie).

---

### Ba phương án concept

| Phương án | Ý tưởng cốt lõi | Ưu điểm | Nhược điểm |
|---|---|---|---|
| **A. Khoang Trang Bị Đặc Vụ ("Agent D Gear Bay") — KHUYẾN NGHỊ** | Vịt đặc vụ đứng bên trái sân khấu đối diện **Thùng đồ tiếp tế** (vẽ bằng `Shape` sạch). Thùng mở nắp khi tải gói, phóng các mảnh dữ liệu/trang bị vào vòng lắp ráp quanh vịt khi giải nén, rồi vịt đội mũ + kính ngắm chiến thuật + quét tia sáng hoàn tất nâng cấp và đóng dấu phiên bản. | Tái dụng trực tiếp `DuckArt`/`DuckPaths` ở kích thước lớn rõ (84pt); kể trọn vẹn câu chuyện "kiểm tra → nhận hàng → mở thùng → mặc đồ → sẵn sàng/chờ thoát"; thu nhỏ tự nhiên thành huy hiệu 36pt cho check panel. | Cần thêm 2–3 `Shape` đơn giản (thùng đồ có nắp bản lề, kính ngắm/visor, tia sáng). |
| **B. Bàn Hiệu Chuẩn Hologram ("Blueprint Calibration")** | Bản vẽ nét đứt `DuckBodyShape.stroke(trim:)` được quét tia từ dưới lên; phần tô gradient `DuckGeometry.teal` dâng từ 0% → 100% theo tiến trình tải, sau đó mũ fedora rơi xuống khi cài. | Rất gọn, ít chi tiết phụ, tiến trình `%` gắn trực tiếp vào độ đầy của hình vịt. | Nghiêng về "in 3D / nạp năng lượng" hơn là "nâng cấp trang bị"; ở giai đoạn extract/install ít biểu cảm đặc vụ. |
| **C. Băng Chuyền Tiếp Tế ("Armory Track")** | Mở rộng trực tiếp `RouteRun`: 3 trạm ngang (Radar → Mở thùng → Trang bị) có vịt nhún nhảy di chuyển từ trái sang phải theo giai đoạn. | Nối tiếp ngôn ngữ `RouteRun` trong `AgentChrome`. | Với panel rộng `420–520pt`, hành trình ngang ép kích thước vịt nhỏ (~44pt), khó thấy chi tiết mặc trang bị. |

**Chốt khuyến nghị: Phương án A — "Agent D Gear Bay".** Đậm chất Agent Duck nhất, khớp trực giác người dùng ("nâng cấp trang bị" = mở thùng + lên đồ mới + đóng dấu), dễ chia 1 view duy nhất `UpdateUpgradeScene` có 2 chế độ trình bày (`stage` cho panel nâng cấp chính, `compact` cho panel check nhỏ).

---

### Diễn biến từng giai đoạn (Choreography & Motion Rhythm)

> Quy ước chung: Mọi animation liên tục chỉ chạy khi view đang hiển thị và tự dừng ở trạng thái nghỉ (`.done`, `.installsOnQuit`, hoặc `reduceMotion == true`). Chuyển tiếp giữa các pha dùng `Theme.Motion.pick(..., reduceMotion: reduceMotion)`.

| Giai đoạn (`UpdateUpgradePhase`) | Hình ảnh trên sân khấu (`UpdateUpgradeScene`) | Nhịp motion (Duration / Easing) | Loop hay Phase-driven |
|---|---|---|---|
| **0. `checking`**<br>*(Checking panel thu nhỏ & khởi đầu check)* | Vịt đội mũ fedora (mắt nheo `slyEye: 1`) nghiêng nhẹ `2°` nhìn về phía trước; **2 vòng sóng radar** (`Circle().trim(from: 0.72, to: 0.96).stroke(...)` tâm tại mắt/mũ) quét ra ngoài bên phải như đang dò tín hiệu kênh phát hành. | • Compact (panel check): Vịt `36×36pt`, mỗi xung radar `1.4s` `.easeOut` (fade `0.65 → 0`), lặp chỉ khi đang `.checking`.<br>• Nghiêng nhẹ `DuckArt` lúc vào: `Theme.Motion.gentle` (`spring 0.35 / 0.85`). | **Loop nhẹ có giới hạn phạm vi** (chỉ radar arc mờ dần, thân vịt đứng yên ngoài nháy mắt 6s nếu kịp thấy). |
| **1. `downloading`**<br>*(Có `progress: 0...1` hoặc `nil`)* | **Thùng trang bị** bên phải xuất hiện với `StampIn` nhẹ; **nắp thùng hé mở theo tiến độ** (hoặc mở sẵn `28°` khi bắt đầu) + **vệt tiếp tế** nối thùng → vịt. Khi `bytes` đổ về, các **viên chip/hạt sáng teal** (`3` capsule nhỏ `6×3pt`) trượt dọc cung parabol từ miệng thùng vào biểu tượng áo giáp/mũ quanh vịt; thùng lắc nhẹ `±1.5°` mỗi bước tải. | • Nắp thùng mở: `Theme.Motion.gentle` (`0.35 / 0.85`).<br>• Hạt tiếp tế dọc cung: `TimelineView(.animation(paused: reduceMotion))` chu kỳ `1.1s` (chỉ chạy khi `progress` đang tăng hoặc đang tải, **không** nhấp nháy gắt).<br>• Thanh tiến trình: `Theme.Motion.snappy` (`0.22 / 0.75`). | **Hybrid:** độ mở nắp + thanh `%` là **phase/progress-driven**; dòng hạt tiếp tế là loop êm `1.1s` thể hiện luồng đang tải. |
| **2. `extracting`**<br>*(Có `progress: 0...1`)* | Nắp thùng mở hết (`-42°`). **3 món trang bị tối giản** (mũ fedora nâng cấp viền sáng, kính visor teal, huy hiệu vạch chữ V / chevron) bay ra lơ lửng phía trên thùng và **khớp từng món vào vị trí sẵn sàng** quanh vịt theo mức `progress` (`0–33%`, `33–66%`, `66–100%`). Vòng lắp ráp (`DuckRingShape` nét đứt) xoay chậm quanh tâm. | • Món trang bị xuất hiện/khớp vào slot: `Theme.Motion.bouncy` (`0.30 / 0.60`) khi vượt ngưỡng `0.05`, `0.35`, `0.70`.<br>• Vòng lắp ráp xoay: tuyến tính `.linear(duration: 8).repeatForever(autoreverses: false)` (hoặc đứng yên khi `reduceMotion`). | **Phase/progress-driven** là chính (món đồ bật ra theo `%` giải nén) + vòng lắp ráp quay chậm. |
| **3. `installing`**<br>*(Cài đặt & chuẩn bị mở lại)* | **Khoảnh khắc lên đồ:** Thùng đóng nhẹ lại ra sau; **Mũ fedora + kính visor** hạ xuống chụp lên đầu vịt, kích hoạt **squash nhẹ ở chân** (`bodyScaleX: 1.05, bodyScaleY: 0.94` rồi bật về `1.0`) giống `DuckScene.landing`, tiếp theo là **1 lượt quét tia sáng chéo (`shine`)** qua toàn thân vịt + **1 vòng shockwave teal** (`DuckRingShape`) bung nhẹ ra ngoài. Trong khi chờ relaunch, viền vòng trạng thái giữ nhịp thở rất êm (`opacity 0.35 ↔ 0.75`). | • Rơi & khớp đồ: `.timingCurve(0.175, 0.885, 0.32, 1.275, duration: 0.22)` (`Theme.Motion.durationStamp`) + squash `Theme.Motion.bouncy`.<br>• Quét sáng `shine`: `.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.45)` chạy 1 lần khi vào phase.<br>• Nhịp thở chờ relaunch (nếu kéo dài >0.8s): `.easeInOut(duration: 1.6).repeatForever(autoreverses: true)`. | **Phase-driven beat** khi vừa chuyển sang `.installing`, sau đó giữ trạng thái nghỉ/nhịp thở rất nhẹ. |
| **3b. `retryingQuit`**<br>*(App chưa thoát khi cài, retry tối đa 3 lần / 5s)* | Vịt đã mặc đủ trang bị (mũ + visor) đứng tư thế sẵn sàng; huy hiệu đồng hồ nhỏ (`clock.arrow.2.circlepath`) màu `primary` nằm góc trên phải thùng đồ xoay nhẹ 1 vòng mỗi khi Driver báo retry, đồng thời dòng trạng thái dưới giải thích đang yêu cầu app đóng lại để hoàn tất. | • Gõ nhẹ nhắc thoát: `Pulse` 1 nhịp (`phase += 1`, `Theme.Motion.snappy`) tại lần báo đầu (`isFirstReport`). Không rung lắc gây lo âu. | **Event-driven** (theo callback, không nhấp nháy). |
| **3c. `waitingForWork`**<br>*(Relaunch bị hoãn vì đang convert extension)* | Vịt đã trang bị xong, đứng **giữ vị trí chờ**; một **tín hiệu chờ màu hổ phách** (`clock.fill` trong badge nền `surface` + 15% `accentYellowText`, viền hairline) bật trên góc thùng đồ đã khóa sẵn, biểu thị "trang bị đã sẵn sàng, đợi tác vụ convert xong sẽ tự nâng cấp". | • Chuyển sang standby badge: `Theme.Motion.gentle` (`spring 0.35 / 0.85`). Nhịp thở mờ rất nhẹ ở badge (`opacity 0.6 ↔ 1.0`, `1.8s`). | **State-driven** (giữ yên cho đến khi `showRelaunchPostponed(false)` hoặc `showRelaunchDeferredToQuit`). |
| **4a. `installsOnQuit`**<br>*(Hết retry budget hoặc deferred to quit — `isRunning = false`)* | Thùng trang bị đóng nắp gọn gàng với **khóa xanh/teal** (`checkmark.circle.fill` màu `accentGreen`), vịt nghỉ trong bộ trang bị đã chuẩn bị; **tem/huy hiệu trạng thái** đóng nhẹ xuống góc sân khấu (`StampIn`), nút **Done (`OK`)** bật sáng để người dùng đóng panel tiếp tục làm việc. | • Đóng nắp & khóa: `Theme.Motion.snappy`.<br>• Huy hiệu trạng thái: `StampIn` (`Theme.Motion.bouncy`). Không loop. | **One-shot settle**, dừng hẳn chuyển động. |
| **4b. `done`**<br>*(Cài xong, trước/cùng lúc alert `updates.installed.title`)* | Vịt nâng cấp hoàn chỉnh (mũ + visor + huy hiệu), vòng halo xanh lá `Theme.Colors.accentGreen` bung nhẹ 1 lần (pattern `DeliveredCard`), hiện tem `READY` / phiên bản mới. | • Halo: `.easeOut(duration: 0.6)`.<br>• Checkmark/tem: `StampIn` (`Theme.Motion.durationStamp`). Không loop. | **One-shot settle**, dừng hẳn chuyển động. |

---

## 2. Spec Layout Từng Panel Mới & Kiến Trúc View (KISS)

### Kiến trúc 1 Scene tái dụng (`UpdateUpgradeScene`)
Tạo một view dùng chung (đặt ở `Sources/Features/Updates/UpdateUpgradeScene.swift` hoặc `Sources/Features/Shared/` theo bảng 4 tầng — **khuyến nghị `Sources/Features/Updates/`** vì là một tính năng có UI riêng, không phụ thuộc ngược vào `Features` khác ngoài `Design` và tái dụng `DuckPaths` / `DuckGeometry` — *lưu ý chiều phụ thuộc: `Features/Updates` có thể tách riêng phần vẽ vịt hoặc chuyển `DuckShapes`/`DuckGeometry` vào `Features/Shared` / `Design` hoặc cho `Features/Updates` dùng cùng layer `Features`* — kiểm tra rule `AGENTS.md`: `Features → Conversion → Core`; các subfolder trong `Features/` nằm cùng tầng nên gọi `DuckPaths`/`DuckArt` bình thường, chỉ `UpdaterUserDriver.swift` ở gốc `Sources/` gọi `UpdateUpgradeSheet` và `CheckProgressContent` giống cách nó từng gọi `TerminalLogPanel`).

```swift
// Gợi ý API của một view duy nhất:
struct UpdateUpgradeScene: View {
    enum Layout {
        case compact   // 36×36pt, dùng trong CheckProgressContent (và tùy chọn NSAlert.accessoryView)
        case stage     // Full gear-bay card (height 168pt), dùng trong UpdateUpgradeSheet
    }
    let phase: UpdateUpgradePhase
    let progress: Double?        // 0...1 khi biết, nil khi indeterminate
    let targetVersion: String?   // Từ SUAppcastItem.displayVersionString nếu có
    var layout: Layout = .stage
}
```

### Tách state khỏi `UpdateTerminalLog` mà không phá logic cũ
- **Giữ nguyên hoàn toàn** `UpdateTerminalLog` (`lines`, `isRunning`, `progressLine`, `canCancel`, `canOfferCancel`, `capacity = 400`, `reset`, `append`, `setProgress`, `clearProgress`, `finish`, `displayLines`) để toàn bộ [`Tests/UpdateTerminalLogTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdateTerminalLogTests.swift) và logic cancel/retry trong [`UpdaterUserDriver.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift) chạy y hệt.
- Mở rộng thêm (ngay trên `UpdateTerminalLog` hoặc một `@Published` property sạch, không đổi chữ ký method cũ):
  - `@Published private(set) var phase: UpdateUpgradePhase = .downloading`
  - `@Published private(set) var progressFraction: Double? = nil` *(cập nhật mượt hơn `Int(fraction * 100)` cho thanh tiến trình, hoặc đồng bộ cùng `setProgress(_:)` — giữ `setProgress` vẫn gán `progressLine` như cũ)*
  - `@Published private(set) var targetVersion: String? = nil` *(lấy ở `showUpdateFound` khi user chọn Install; reset về `nil` khi decline/teardown)*
- Mọi callback Sparkle trong `UpdaterUserDriver` (`showDownloadInitiated`, `showDownloadDidStartExtractingUpdate`, `showInstallingUpdate`, `showRelaunchPostponed`, `showRelaunchDeferredToQuit`, `showUpdateInstalledAndRelaunched`, `scheduleTerminationRetry`) giữ nguyên thứ tự gọi, chỉ cập nhật thêm `updateLog.setPhase(...)`.

---

### Panel 1: Check Update (Không có key window → `CheckProgressPanel` + `CheckProgressContent`)

Giữ nguyên `CheckProgressPanel` (`styleMask: [.borderless]`, `level = .floating`, `canBecomeKey = true`, `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = true`) và hằng số `minimumCheckProgressWidth = 280`, `maximumCheckProgressWidth = 360` để **100% test trong [`UpdaterCheckAlertTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdaterCheckAlertTests.swift) giữ nguyên PASS**.

**Thay đổi bên trong `CheckProgressContent`:**
- Thay `ProgressView().controlSize(.small)` bằng `UpdateUpgradeScene(phase: .checking, progress: nil, targetVersion: nil, layout: .compact)` kích thước **`36 × 36 pt`** (bên trong tile bo góc `Theme.Radius.md`, nền `Theme.Colors.surfaceElevated`, viền `Theme.Colors.hairline` 1pt).
- Cấu trúc `HStack(spacing: Theme.Space.md)`:
  1. `UpdateUpgradeScene(..., layout: .compact)` — `36×36pt`, `.accessibilityHidden(true)`.
  2. `CopyText("updates.checking.title")` — `Theme.Font.bodyStrong()`, `Theme.Colors.ink`, `.lineLimit(2)`, `.fixedSize(horizontal: false, vertical: true)`.
  3. `Spacer(minLength: Theme.Space.sm)`
  4. `Button` Cancel — `.buttonStyle(.raycastTertiary)`, `.keyboardShortcut(.cancelAction)`, label `CopyText("updates.checking.cancel")`.
- Padding ngoài: `Theme.Space.lg` (`16pt`), nền `RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous).fill(Theme.Colors.surface)` + `.strokeBorder(Theme.Colors.hairline, lineWidth: 1)`.
- Entrance fade giữ nguyên: `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion, reduced: nil)`.

*(Ghi chú về nhánh có `keyWindow != nil` trong `showUserInitiatedUpdateCheck`: Vì `UpdaterCheckAlertTests` pin cứng `checkAlert = alert`, `beginSheetModal(for: window)`, `self.checkAlert === alert`, và `parent.endSheet(alert.window)`, nếu PM muốn cảnh check trên cửa sổ chính cũng có animation vịt thay vì `NSAlert` chữ thuần, cách an toàn nhất không phá test là gắn `alert.accessoryView = NSHostingView(rootView: UpdateUpgradeScene(..., layout: .compact).frame(width: 44, height: 44).withAppMode())` vào chính `checkAlert` đó — hoặc giữ `NSAlert` thuần vì check mạng thường kết thúc <1s. PM chọn theo khẩu vị; nếu gắn `accessoryView`, nhớ kiểm tra alignment của `NSAlert` trên macOS 15+.)*

---

### Panel 2: Download / Extract / Install (`UpdateUpgradeSheet` thay `TerminalLogPanel` trong `UpdaterUserDriver`)

**Titlebar của `NSPanel`:**
- `NSPanel` giữ nguyên `styleMask: [.titled, .closable]`, `panel.title = T("updates.upgrade.title")` (hoặc giữ `T("updates.log.title")` nếu muốn giữ wording cũ — đề xuất key mới `"Cập nhật Agent Duck"` / `"Agent Duck Update"`, xem Mục 5).
- **Không vẽ header giả / 3 chấm traffic-light** bên trong SwiftUI (loại bỏ hoàn toàn chrome kiểu terminal).
- Giữ nguyên `minimumLogPanelWidth = 420` và `UpdaterUserDriver.logPanelWidth(content:host:)` trong [`UpdaterUserDriver.swift:513-521`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L513-L521) để [`UpdaterTerminationRetryTests.swift:61-85`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdaterTerminationRetryTests.swift#L61-L85) tiếp tục PASS.
- Chiều rộng SwiftUI `UpdateUpgradeSheet`: `.frame(minWidth: 420, idealWidth: 480, maxWidth: 520)` — vừa gọn đẹp bên trong Setup (`540pt` → `508pt`), Intro/WhatsNew (`560pt` → `528pt`), và cửa sổ chính (`880pt` → `480pt`). Chiều cao tự nhiên theo nội dung (`max(fitting.height, 300)` ở `NSPanel` có thể giữ `300` hoặc bỏ sàn cứng `300` nếu nội dung cao ~`320–340pt`).

**Cấu trúc dọc `UpdateUpgradeSheet` (`VStack(alignment: .leading, spacing: Theme.Space.md)`):**
- Ground ngoài: `.padding(Theme.Space.lg)` (`16pt`) trên `.background(Theme.Colors.canvas)` (khớp quy ước sheet dùng canvas phẳng, không aurora).

1. **Khối 1 — Sân khấu nâng cấp (`UpdateUpgradeScene`, `layout: .stage`)**
   - Bọc trong `RaycastCard` hoặc container:
     - Nền: `Theme.Colors.surfaceElevated` (`#F0F0F2` Light / `#2A2A2E` Dark) bo góc `Theme.Radius.lg` (`10pt`).
     - Viền: `RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous).strokeBorder(Theme.Colors.hairline, lineWidth: 1)`.
     - Kích thước: `.frame(maxWidth: .infinity).frame(height: 168)` (đủ rộng rãi cho vịt `88×88pt` + thùng đồ `56×52pt` + khoảng bay trang bị mà tổng sheet vẫn gọn trên màn hình 13-inch).
   - Bố cục bên trong sân khấu (`ZStack`):
     - Lớp nền (tùy chọn rất nhẹ): khi `appMode == .agent`, có thể phủ lưới chiến thuật `Theme.Colors.gridLine` (`rgba(44,213,196,0.03)`) tương tự `AgentGridTexture`; ở cả hai mode giữ độ thoáng sạch kiểu Apple, chỉ thêm một vầng `RadialGradient` `Theme.Colors.primary.opacity(0.08)` sau vịt (không blur nặng).
     - Lớp nhân vật & đạo cụ (căn giữa ngang, khoảng cách giữa vịt và thùng `Theme.Space.xl` = `24pt`):
       - **Trái:** Vịt `88×88pt` (dùng `DuckPaths.body` + `DuckEyeShape`/`DuckSlyEyeShape` + `DuckCrownShape`/`DuckBandShape`/`DuckBrimShape` + lớp kính visor tùy pha).
       - **Phải:** Thùng đồ tiếp tế `56×52pt` (thân `RoundedRectangle(cornerRadius: Theme.Radius.sm)` + nắp rời có pivot bản lề bên phải để hất lên `-42°` + đường gân giữa + chip khóa/chờ ở góc).
     - Góc trên phải sân khấu (`alignment: .topTrailing`, padding `Theme.Space.sm` = `8pt`):
       - **Tem phiên bản** (nếu `targetVersion != nil`, ví dụ `"v3.0.19"`): capsule nền `Theme.Colors.surface` phủ `Theme.Colors.primary.opacity(0.15)`, chữ `Theme.Font.captionStrong()` màu `Theme.Colors.primaryText`, `.monospacedDigit()`. (Nếu `targetVersion == nil` — trường hợp auto-download nền không qua `showUpdateFound` — ẩn badge này một cách tự nhiên, không hiện `"v?"`).
     - Góc dưới phải sân khấu (khi `.done` hoặc `.installsOnQuit`):
       - Huy hiệu trạng thái hoàn tất/chờ thoát bằng `StampIn`.

2. **Khối 2 — Trạng thái Pha & Tiến trình (`VStack(alignment: .leading, spacing: Theme.Space.sm)`)**
   - **Hàng tiêu đề pha (`HStack(spacing: Theme.Space.sm)`):**
     - **Phase Badge (Pill):** Vẽ theo đúng pattern [`StatusPill`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L71-L75) — lớp đáy `Capsule().fill(Theme.Colors.surface)` rồi mới phủ `tint.opacity(0.15)`:
       - `downloading` / `extracting` / `installing`: icon SF Symbol (`arrow.down.circle.fill` / `shippingbox.fill` / `sparkles`) + nhãn ngắn (`Đang tải` / `Đang giải nén` / `Đang cài đặt`), tint `Theme.Colors.primary`, text `Theme.Colors.primaryText`.
       - `retryingQuit` / `waitingForWork`: icon `clock.fill`, tint `Theme.Colors.accentYellowText`, text `Theme.Colors.accentYellowText`.
       - `installsOnQuit` / `done`: icon `checkmark.circle.fill`, tint `Theme.Colors.accentGreen`, text `Theme.Colors.accentGreenText`.
     - **Tiêu đề pha chính:** `Text` dùng `Theme.Font.headingSM()` (`16pt medium`), màu `Theme.Colors.ink`, `.fixedSize(horizontal: false, vertical: true)`.
   - **Dòng mô tả chi tiết (status caption):**
     - Hiển thị luôn ở dưới khi có thông điệp quan trọng (đặc biệt cho `waitingForWork`, `retryingQuit`, `installsOnQuit`, `done`) bằng `Theme.Font.body()` (`14pt`) hoặc `Theme.Font.caption()` (`12pt`), màu `Theme.Colors.body`, `.fixedSize(horizontal: false, vertical: true)`.
   - **Thanh tiến trình (xem chi tiết Mục 3):**
     - Dùng `PercentLoader(progress: value)` khi có `%` (`downloading` khi `downloadTotal > 0`, `extracting`), hoặc thanh indeterminate mượt khi chưa có tổng byte / đang `installing`.

3. **Khối 3 — Chi tiết kỹ thuật thu gọn (Optional `DisclosureGroup`, mặc định đóng)**
   - Theo đúng pattern [`FeedbackSheet.swift:100-116`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift#L100-L116):
     - Nhãn `DisclosureGroup`: `"Chi tiết kỹ thuật"` / `"Technical details"`, `Theme.Font.caption()`, `Theme.Colors.mute`.
     - Khi mở ra: hộp chữ `log.displayLines` (`Theme.Font.mono()`, `Theme.Colors.body`, nền `Theme.Colors.surface`, viền `Theme.Colors.hairline`, bo góc `Theme.Radius.sm`, `frame(height: 96)` trong `ScrollView`).
   - Giúp người dùng muốn soi log vẫn xem được dữ liệu từ `UpdateTerminalLog`, còn mặc định màn hình sạch 100%, không còn bóng dáng terminal.
   - *Lưu ý kỹ thuật cho Dev:* Khi `DisclosureGroup` mở trên `NSPanel`, bọc bằng animation `Theme.Motion.pick(Theme.Motion.snappy, reduceMotion: reduceMotion)` và đảm bảo chiều cao `NSPanel` hoặc `ScrollView` không đẩy hàng nút bấm ra ngoài khung (nếu `NSPanel` không tự resize theo `SwiftUI`, đặt max height cho panel hoặc dùng `NSScrollView` / resize `panel.setContentSize` mượt). Nếu muốn giữ cực giản (KISS), có thể để phần này ở `Phase 2` hoặc bật với `panel.setContentSize` theo `fittingSize`.

4. **Khối 4 — Hàng nút hành động (`HStack(spacing: Theme.Space.sm)`)**
   - Bên trái: Nút **Hủy / Cancel** chỉ render khi `log.canOfferCancel` (`isRunning && canCancel`), style `.buttonStyle(.raycastTertiary)`, `.keyboardShortcut(.cancelAction)`, transition `reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .leading))`.
   - `Spacer(minLength: 0)`
   - Bên phải: Nút **OK / Xong (`updates.ok`)**, style `.buttonStyle(.raycastPrimary)`, giữ đúng rule disable của `TerminalLogPanel`: `.disabled(log.isRunning && !log.canOfferCancel)` *(tức: khi đang download vẫn có thể đóng/ẩn panel hoặc Cancel; khi đã sang `extracting`/`installing` thì disable nút Done cho đến khi `finish()` đưa `isRunning = false` — lúc đó Done bật sáng ở `installsOnQuit` và `done`)*.

---

## 3. Cách Render `%` Tiến Trình & Phase Label

1. **Khi có giá trị `progress: Double` (`downloading` với `expectedContentLength > 0`, và `extracting`):**
   - Tái sử dụng trực tiếp **`PercentLoader(progress: progress)`** ([`Sources/Design/Components.swift:288-340`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L288-L340)):
     - Thanh cao `4pt`, bo góc `2pt`, track `Theme.Colors.hairlineSoft`, fill `Theme.Colors.primary`.
     - Chấm comet phát sáng ở đầu thanh fill khi `!reduceMotion && value > 0.001`.
     - Nhãn số `%` cố định độ rộng `labelWidth: 40`, `.font(Theme.Font.caption())`, `.foregroundStyle(Theme.Colors.mute)`, `.monospacedDigit()`, `.contentTransition(.numericText())` để số chạy mượt mà không giật chiều ngang thanh progress.
   - **Đồng bộ với sân khấu:** `UpdateUpgradeScene` đọc cùng `progress` (`PercentLoader.clamped(progress)`):
     - Ở `.downloading`: góc mở nắp thùng và số lượng chip bay gắn với `progress`.
     - Ở `.extracting`: 3 món trang bị bật ra theo mốc `progress >= 0.05`, `>= 0.35`, `>= 0.70`.
   - *Mẹo tránh NaN:* Luôn đi qua `PercentLoader.clamped(progress)`.

2. **Khi `progress == nil` (`downloading` trước khi nhận `expectedContentLength`, `installing`, `retryingQuit`, `waitingForWork`):**
   - **Không hiện `0%` giả.** Thay thế vùng thanh `PercentLoader` bằng một thanh trạng thái đồng bộ chiều cao (`4pt` + hàng nhãn `20pt` hoặc gộp vào `PercentLoader` variant indeterminate) để layout **không nhảy chiều cao** khi `expectedContentLength` vừa về!
   - Thanh indeterminate:
     - Track `Theme.Colors.hairlineSoft` cao `4pt`.
     - Khi `!reduceMotion`: một con thoi (`Capsule` chiếm `32%` chiều rộng) lướt qua lại / tịnh tiến trái-phải bằng `TimelineView(.animation)` (hoặc `withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true))`) — màu `Theme.Colors.primary` khi `installing`/`downloading`, `Theme.Colors.accentYellowText` khi `waitingForWork`.
     - Khi `reduceMotion == true`: thanh đứng yên (`Theme.Colors.primary.opacity(0.45)` phủ toàn chiều rộng hoặc ẩn thanh con thoi và chỉ hiện dòng text trạng thái), không lướt qua lại.
   - Bên phải thanh indeterminate giữ chỗ hoặc hiện nhãn ngắn bằng `Theme.Font.caption()` màu `Theme.Colors.mute` (ví dụ `"Đang chuẩn bị…"` / `"Đang cài đặt…"` hoặc ẩn số `%`).

3. **Khi `phase == .done` hoặc `.installsOnQuit`:**
   - Thanh progress có thể chuyển mượt về `100%` (`Theme.Colors.accentGreen` với `.done`, hoặc ẩn thanh progress để nhường sự chú ý cho trạng thái hoàn tất / `installsOnQuit` + nút `OK`). Khuyến nghị: ẩn thanh progress khi `.done` / `.installsOnQuit` với `Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion)` để panel hoàn tất trông sạch, gọn.

---

## 4. Spec Reduce Motion & VoiceOver / Dynamic Type

### Reduce Motion (`@Environment(\.accessibilityReduceMotion)`)
Tuân thủ tuyệt đối pattern `Theme.Motion.pick(_:reduceMotion:reduced:)` ([`Sources/Design/Tokens.swift:26`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift#L26)):
- **Checking (`compact` & `stage`):** Tắt sóng radar phóng ra và tắt mọi góc nghiêng; hiện 1 vòng cung tín hiệu tĩnh (`opacity 0.55`) + vịt đứng thẳng.
- **Downloading:** Không có hạt bay parabol, không lắc thùng; nắp thùng mở cố định ở góc nghỉ (`-28°`), thanh `PercentLoader` tự nhảy giá trị fill và số `%` (hoặc fade 150ms), comet dot ở `PercentLoader` đã tự ẩn sẵn nhờ `if !reduceMotion`.
- **Extracting:** Tắt vòng xoay lắp ráp; 3 món trang bị hiện/ẩn vào vị trí bằng `Theme.Motion.fade` (`0.15s`) khi qua ngưỡng `%`, không bounce scale.
- **Installing / Done / InstallsOnQuit:** Không thả rơi mũ/visor, không squash thân vịt, không quét tia sáng `shine`, không mở vòng shockwave, không `ConfettiBurst`; đổi pose tức thì sang trạng thái đã trang bị với cross-fade `Theme.Motion.fade` (`150ms`), tem `StampIn` chỉ fade opacity (không scale/tilt — `StampIn` đã xử lý sẵn!).
- **WaitingForWork / RetryingQuit:** Badge đứng yên hoàn toàn, không pulse/thở.
- **Tóm lại:** Dưới Reduce Motion, không có bất kỳ `TimelineView`, `repeatForever`, `scaleEffect` hay `offset` chuyển động nào chạy; mọi chuyển pha chỉ là cross-fade 150ms + cập nhật số `%` / text.

### VoiceOver & Accessibility
1. **Trang trí ẩn khỏi cây Accessibility:**
   - Toàn bộ sân khấu minh họa vịt, thùng đồ, hạt bay, tia sáng, vòng radar, tem trang trí: `.accessibilityHidden(true)` trên `UpdateUpgradeScene`. (Trong `CheckProgressContent`, `UpdateUpgradeScene` thay `ProgressView` nên giữ `.accessibilityHidden(true)` giống dòng 607 hiện tại).
2. **Thông báo trạng thái động qua [`Announcer.say(_:)`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L103):**
   - **Check start:** Đã có `Announcer.say(T("updates.checking.title"))` ([`UpdaterUserDriver.swift:138`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift#L138)) — giữ nguyên.
   - **Phase changes trong `UpdateUpgradeSheet`:** Phát `Announcer.say(...)` **chỉ tại các mốc chuyển pha** (`.downloading`, `.extracting`, `.installing`, `.retryingQuit`, `.waitingForWork`, `.installsOnQuit`, `.done`), **tuyệt đối KHÔNG gọi `Announcer.say` ở mỗi tick `%`** để tránh đọc dồn gây nhiễu VoiceOver!
   - Đọc phần trăm theo yêu cầu: `PercentLoader` đã gắn sẵn `.accessibilityElement(children: .combine)` và `.accessibilityValue(Text(verbatim: "\(Int(value * 100))%"))` — thêm `.accessibilityLabel(copy("updates.progress.accessibility_label", ...))` để khi người dùng focus vào thanh progress, VoiceOver đọc *"Tiến trình cập nhật, 42%"*.
3. **Focus & Keyboard:**
   - Nút Cancel gắn `.keyboardShortcut(.cancelAction)` (trả lời phím `Esc` khi đang download hoặc đang check).
   - Nút Done gắn `.keyboardShortcut(.defaultAction)` khi đã enabled (`!isRunning`).
   - Mọi chuỗi text đều đặt `.fixedSize(horizontal: false, vertical: true)` và không đặt `.lineLimit(1)` lên tiêu đề pha / câu giải thích `waitingForWork` / `installsOnQuit`, đảm bảo Dynamic Type cỡ lớn không cắt chữ (`minimumLogPanelWidth = 420` đủ chỗ wrap 2–3 dòng).

---

## 5. Spec Copy (Namespace `updates.*`, EN + VI)

### Đề xuất kỹ thuật gửi PM duyệt về Pipeline Localization
> **Phát hiện khi đọc mã nguồn:** Hiện tại **toàn bộ 28 key `updates.*`** (kể cả `updates.checking.title`, `updates.log.*`, `updates.ok`) đều đang nằm trong [`Resources/Localization/copy/copy-sheets.json`](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-sheets.json#L652-L837), được [`scripts/gen-copy.py`](file:///Users/merlindumbledore/Projects/Vibeduck/scripts/gen-copy.py) sinh ra `Copy.strings` + `CopyAgent.strings`, và được đọc qua `T("updates.*")` / `CopyText("updates.*")` (`Sources/Design/Copy.swift`). Hơn nữa:
> - [`scripts/test-localization-literals.sh`](file:///Users/merlindumbledore/Projects/Vibeduck/scripts/test-localization-literals.sh#L89-L128) sẽ **FAIL** nếu bất kỳ literal `T("...")` / `CopyText("...")` nào không có trong `Resources/Localization/copy/*.json`.
> - [`scripts/gen-copy.py`](file:///Users/merlindumbledore/Projects/Vibeduck/scripts/gen-copy.py#L94-L100) bắt buộc mọi key trong JSON phải có cả `"standard"` và `"agent"`.
> - [`Tests/UpdateTerminalLogTests.swift:132-137`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdateTerminalLogTests.swift#L132-L137) pin rằng `updates.log.installs_on_quit`, `updates.log.progress`, `updates.log.waiting` phải tồn tại trong cả `CopyTables.standard` và `CopyTables.agent`.
>
> **Do đó, đề xuất PM chọn 1 trong 2 phương án:**
> - **Phương án 1 (KHUYẾN NGHỊ — ít rủi ro nhất, dùng được `T("updates.*")` ngay):** Vẫn khai báo các key mới/sửa trong `Resources/Localization/copy/copy-sheets.json`, **nhưng đặt giá trị `"agent"` giống hệt `"standard"`** (giọng thân thiện chuẩn app, **không** dùng giọng điệp viên / tiền tố `$`, giống cách `updates.found.skip` và `updates.found.later` đang làm ở `copy-sheets.json:736-743`). Như vậy vừa đảm bảo "một biến thể thống nhất, không agent voice", vừa giữ `T("updates.*")`, `gen-copy.py`, `test-localization-literals.sh`, và `LocalizationParityTests` xanh 100% mà không phải sửa engine lookup.
> - **Phương án 2 (Nếu PM muốn tách hẳn khỏi bảng 4 biến thể):** Dùng `String(localized: "...")` + [`Resources/Localization/vi.lproj/Localizable.strings`](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/vi.lproj/Localizable.strings) cho các chuỗi UI mới (bỏ gọi `T("updates.*")` ở view mới, chỉ giữ `updates.log.*` cho buffer log + `UpdateTerminalLogTests`), hoặc mở rộng `scripts/gen-copy.py` + `CopyTables` hỗ trợ key `"shared"` 1 biến thể.

---

### Bảng Copy mới cần thêm (giọng thân thiện chuẩn app, EN + VI)

| Key | Tiếng Anh (`en`) | Tiếng Việt (`vi`) | Vị trí dùng |
|---|---|---|---|
| `updates.upgrade.title` | `Agent Duck Update` | `Cập nhật Agent Duck` | Titlebar `NSPanel` của `UpdateUpgradeSheet` |
| `updates.phase.download.badge` | `Downloading` | `Đang tải` | Phase pill khi `.downloading` |
| `updates.phase.download.title` | `Downloading update…` | `Đang tải bản cập nhật…` | Tiêu đề pha `.downloading` *(hoặc tái dùng `updates.download.title`)* |
| `updates.phase.download.body` | `Getting the new package ready for Agent Duck.` | `Đang tải gói trang bị mới cho Agent Duck.` | Dòng mô tả phụ dưới tiêu đề `.downloading` |
| `updates.phase.extract.badge` | `Unpacking` | `Đang mở gói` | Phase pill khi `.extracting` |
| `updates.phase.extract.title` | `Unpacking new gear…` | `Đang mở gói trang bị mới…` | Tiêu đề pha `.extracting` |
| `updates.phase.extract.body` | `Verifying and preparing the update files.` | `Đang kiểm tra và chuẩn bị tệp cập nhật.` | Dòng mô tả phụ `.extracting` |
| `updates.phase.install.badge` | `Equipping` | `Đang nâng cấp` | Phase pill khi `.installing` |
| `updates.phase.install.title` | `Installing update…` | `Đang cài đặt bản cập nhật…` | Tiêu đề pha `.installing` *(hoặc tái dùng `updates.installing.title`)* |
| `updates.phase.install.body` | `Agent Duck will relaunch as soon as installation finishes.` | `Agent Duck sẽ tự mở lại ngay khi cài đặt xong.` | Dòng mô tả phụ `.installing` |
| `updates.phase.quit_retry.badge` | `Closing app` | `Đang đóng app` | Phase pill khi `.retryingQuit` |
| `updates.phase.quit_retry.title` | `Waiting for Agent Duck to close…` | `Đang chờ Agent Duck đóng lại…` | Tiêu đề pha `.retryingQuit` |
| `updates.phase.quit_retry.body` | `The update needs Agent Duck to quit before it can finish.` | `App vẫn đang mở — đang thử đóng lại để hoàn tất cài đặt.` | Dòng mô tả phụ `.retryingQuit` |
| `updates.phase.waiting.badge` | `Waiting` | `Đang chờ` | Phase pill khi `.waitingForWork` |
| `updates.phase.waiting.title` | `Waiting for current task to finish…` | `Đang đợi tác vụ hiện tại hoàn tất…` | Tiêu đề pha `.waitingForWork` |
| `updates.phase.waiting.body` | `Agent Duck will restart and finish the update once your conversion is done.` | `Quá trình nâng cấp đã sẵn sàng và sẽ hoàn tất ngay khi lượt chuyển đổi xong.` | Dòng mô tả phụ `.waitingForWork` |
| `updates.phase.installs_on_quit.badge` | `Ready on quit` | `Cài khi thoát` | Phase pill khi `.installsOnQuit` |
| `updates.phase.installs_on_quit.title` | `Ready to install when you quit` | `Sẵn sàng cài khi bạn thoát app` | Tiêu đề pha `.installsOnQuit` |
| `updates.phase.installs_on_quit.body` | `The update couldn't restart the app automatically. It will install the next time you quit Agent Duck.` | `Đã hết thời gian chờ tự khởi động lại. Bản cập nhật sẽ tự cài ở lần thoát Agent Duck tiếp theo.` | Dòng mô tả phụ `.installsOnQuit` |
| `updates.phase.done.badge` | `Upgraded` | `Hoàn tất` | Phase pill khi `.done` |
| `updates.phase.done.title` | `Update installed` | `Đã nâng cấp xong` | Tiêu đề pha `.done` *(hoặc tái dùng `updates.installed.title`)* |
| `updates.phase.done.body` | `Agent Duck is ready with the new version.` | `Agent Duck đã sẵn sàng với trang bị mới.` | Dòng mô tả phụ `.done` |
| `updates.progress.preparing` | `Preparing…` | `Đang chuẩn bị…` | Nhãn phải thanh progress khi `progress == nil` ở `.downloading` |
| `updates.progress.accessibility_label` | `Update progress` | `Tiến trình cập nhật` | `.accessibilityLabel` cho `PercentLoader` |
| `updates.details.toggle` | `Technical details` | `Chi tiết kỹ thuật` | Nhãn `DisclosureGroup` (nếu giữ log gấp gọn) |

### Các key giữ nguyên (KHÔNG xóa/đổi chữ ký)
- **Check & Button & Alerts ngoài scope:** `updates.checking.title`, `updates.checking.cancel`, `updates.download.cancel`, `updates.download.title`, `updates.installing.title`, `updates.installed.title`, `updates.ok`, `updates.permission.*`, `updates.found.*`, `updates.not_found.*`, `updates.error.*`, `updates.ready.*`, `updates.dev_off.*`.
  - *Ghi chú đồng bộ:* `updates.checking.title` hiện trong `copy-sheets.json` đang có biến thể agent `"Checking the feed…" / "Đang kiểm tra kênh…"`; nếu PM đồng ý Phương án 1 đồng nhất giọng thân thiện cho toàn bộ update UI, có thể đồng bộ `agent` của `updates.checking.title` (và `updates.checking.cancel`, `updates.download.cancel`, `updates.ok` trong update flow) về giống `standard` (`"Checking for updates…" / "Đang kiểm tra cập nhật…"`), **lưu ý `updates.ok` còn được dùng ở `TerminalLogPanel` tại `SettingsView.swift:168`** nên giữ nguyên `updates.ok` cho các chỗ khác hoặc dùng key riêng `updates.upgrade.done` (`"Done"` / `"Xong"`) cho nút Done của `UpdateUpgradeSheet`!
- **Các key buffer `updates.log.*`:** `updates.log.title`, `updates.log.download`, `updates.log.progress`, `updates.log.extracting`, `updates.log.installing`, `updates.log.quit_retry`, `updates.log.waiting`, `updates.log.installs_on_quit`, `updates.log.done` — **giữ nguyên trong `copy-sheets.json`**, vì `UpdateTerminalLog` + [`Tests/UpdateTerminalLogTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdateTerminalLogTests.swift) vẫn đang ghi và kiểm chứng chuỗi này (và là nguồn hiển thị nếu mở `DisclosureGroup`).

---

## 6. Checklist Kiểm Chứng cho Developer & Tester

### 6.1. Unit Tests cần giữ xanh & cần bổ sung
- **Giữ nguyên 100% PASS (không phá contract):**
  - [`Tests/UpdaterTerminationRetryTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdaterTerminationRetryTests.swift): `TerminationRetryBudget`, `shouldRetryTermination`, `logPanelWidth(content:host:)`, `minimumLogPanelWidth = 420`.
  - [`Tests/UpdaterCheckAlertTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdaterCheckAlertTests.swift): `styleMask: [.borderless]`, `canBecomeKey`, `level = .floating`, thứ tự claim trước present, cancel 1 lần, `checkAlert` sheet trên `keyWindow`.
  - [`Tests/UpdateTerminalLogTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/UpdateTerminalLogTests.swift): toàn bộ 11 test của `UpdateTerminalLog` và copy tables.
  - `TerminalLogView` / `TerminalLogPanel` trong [`Sources/Features/Shared/TerminalLogView.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift) vẫn phục vụ bình thường cho `SettingsView.swift:168`.
- **Unit test mới cần thêm:**
  - `UpdateUpgradePhaseTests` (hoặc mở rộng `UpdateTerminalLogTests`):
    - Mapping state từng callback (`showDownloadInitiated` → `.downloading`, `showDownloadDidStartExtractingUpdate` → `.extracting` & `canOfferCancel == false`, `showInstallingUpdate(applicationTerminated: true)` → `.installing`, `showInstallingUpdate(applicationTerminated: false)` → `.retryingQuit`, `showRelaunchPostponed(true)` → `.waitingForWork`, `showRelaunchDeferredToQuit` → `.installsOnQuit` & `isRunning == false`, `showUpdateInstalledAndRelaunched` → `.done` & `isRunning == false`).
    - Progress clamping (`0...1`, `NaN`/âm/trên `1` không trap, `progressFraction` reset về `nil` khi chuyển sang `.extracting` / `.installing` / `reset()`).
    - `targetVersion` lưu từ `showUpdateFound` và bị xóa khi decline hoặc `dismissUpdateInstallation()`.

### 6.2. Contrast WCAG AA ([`Tests/ContrastTests.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift))
- Kiểm tra mọi cặp màu mới/sử dụng trong `UpdateUpgradeScene` và `UpdateUpgradeSheet` ở cả Light & Dark mode:
  1. **Text trên `surfaceElevated` (`0xF0F0F2` / `0x2A2A2E`) và `canvas` (`0xF5F5F7` / `0x1A1A1C`):** `ink`, `body`, `mute` — đã có sẵn trong `testTextTokensMeetAAOnEverySurfaceStep`, **không được dùng `ash` hoặc `accentYellow` (non-Text)** ở `.foregroundStyle(...)` (bị `testLowContrastTokensAreNotUsedAsForeground` cấm).
  2. **Phase Pill & Version Stamp trên sân khấu:**
     - **Bắt buộc sơn đáy `Theme.Colors.surface` đặc trước khi phủ 15% tint** (giống `StatusPill` và `testPillsPaintAnOpaqueGroundUnderTheirTint()`):
       - `primaryText` trên `primary.opacity(0.15)` phủ `surface` (kiểm tra >= 4.5:1 — đã pass tới 18% trong `testPrimaryTextMeetsAAOnItsBadgeTint`).
       - `accentGreenText` trên `accentGreen.opacity(0.15)` phủ `surface` (>= 4.5:1).
       - `accentYellowText` trên `accentYellowText.opacity(0.15)` phủ `surface` (>= 4.5:1 — lưu ý dùng `accentYellowText` làm fill tint giống `StatusPill`, không dùng `accentYellow`).
     - Thêm assert trong `ContrastTests.swift` (nếu tạo `UpdatePhasePill` riêng thay vì tái dùng `StatusPill`) đảm bảo `.fill(Theme.Colors.surface)` đứng trước tint.
  3. **Icon / Graphics (WCAG 1.4.11 >= 3.0:1):**
     - Thân thùng đồ, nét bản lề, tia dữ liệu dùng `Theme.Colors.primary` / `Theme.Colors.hairlineStrong` / `Theme.Colors.accentGreen` / `Theme.Colors.accentYellowText` trên `surfaceElevated`.
     - Kiểm tra độ tương phản của **kính visor** hoặc **mũ vịt** nếu đặt chữ/icon lên trên: nếu có icon nhỏ bên trong thùng/huy hiệu, đặt trên nền `surface` thay vì vẽ đè trực tiếp lên gradient sáng `#2CD5C4`.
  4. **Shadow rule:** Không dùng `.shadow(color: Theme.Colors.ink, ...)` (`testShadowsAreNotPaintedWithTheInkToken` sẽ fail). Ưu tiên viền `Theme.Colors.hairline` thay cho drop shadow.

### 6.3. Gates & Doc Anchors
- **Localization gates:**
  - `python3 -I scripts/gen-copy.py` (sau khi sửa `copy-sheets.json`) và `python3 -I scripts/gen-copy.py --check`.
  - `bash scripts/test-localization-literals.sh`.
  - `LocalizationParityTests`.
- **Clean-room check:** Không dùng bất kỳ asset, chuỗi hay identifier nào liên quan đến đối thủ trong code/SVG paths/Strings.
- **Project file:** Nếu thêm file `.swift` mới trong `Sources/Features/Updates/`, nhớ chạy `xcodegen generate` (và kiểm tra `project.yml` nếu có cấu hình đặc biệt) — không sửa tay `.xcodeproj`.
- **Doc anchors ([`scripts/check-docs-anchors`](file:///Users/merlindumbledore/Projects/Vibeduck/scripts/check-docs-anchors)):**
  - Sửa [`Sources/UpdaterUserDriver.swift`](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift) sẽ làm dịch số dòng của `UpdateLogSheet` (hiện đang được neo tại [`docs/features/shared.md:137`](file:///Users/merlindumbledore/Projects/Vibeduck/docs/features/shared.md#L137): ``UpdateLogSheet` ở `Sources/UpdaterUserDriver.swift:538``) — Developer/PM **phải cập nhật lại neo dòng và mô tả trong `docs/features/shared.md`** (và tạo/cập nhật doc tương ứng cho `Features/Updates/` nếu cần), sau đó chạy `python3 -I scripts/check-docs-anchors`.
- **Kiểm chứng thủ công (Tester):**
  - Test đủ 4 tổ hợp: `{Light, Dark} × {Reduce Motion Off, Reduce Motion On}`.
  - Test check update khi **có cửa sổ chính mở** và khi **chỉ ở menu bar (không có cửa sổ)**.
  - Test bấm **Cancel** khi đang checking và khi đang downloading (`< 100%`), xác nhận nút Cancel biến mất ngay khi sang `extracting` và nút `OK`/`Done` bị disable đến khi `installsOnQuit` / `done`.
  - Test kịch bản **relaunch postponed** (đang chạy convert extension cùng lúc update) → thấy scene chuyển sang `waitingForWork` và **không** tự restart giữa chừng.
  - Test **VoiceOver**: kiểm tra không đọc các shape trang trí, đọc đúng phase change qua `Announcer` và đọc `%` qua `PercentLoader`; kiểm tra Dynamic Type tăng cỡ chữ không cắt nội dung.
  - Chạy `bash scripts/test.sh` đầy đủ trước khi đóng wave.

---

Status: DONE
Summary: Đã khảo sát toàn bộ mã nguồn updater, hệ thống token/motion/duck-art, contrast tests và pipeline localization để xuất UI brief đầy đủ cho wave 15 tại plans/reports/designer-261214-1605-wave15-brief.md.
Concerns/Blockers: Hiện toàn bộ các key updates.* đang nằm trong Resources/Localization/copy/copy-sheets.json (bắt buộc đủ 4 biến thể bởi scripts/gen-copy.py và scripts/test-localization-literals.sh); brief đã nêu rõ hai phương án xử lý để PM duyệt trước khi Developer triển khai.
