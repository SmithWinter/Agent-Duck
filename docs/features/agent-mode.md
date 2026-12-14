# Agent mode (chế độ Đặc vụ)

Agent mode là "skin" thứ hai của toàn bộ giao diện: cùng một layout và cùng các
control với standard mode, chỉ khác copy, màu nhấn và một số trang trí. Mode được
lưu trong `ModeStore` (key `appMode`, xem `Sources/Design/AppMode.swift:14-37`) và
đổi trực tiếp — không cần relaunch: mọi view đọc mode qua environment
`.withAppMode()` nên re-render ngay khi `ModeStore` đổi.

Thư mục `Sources/Features/AgentMode/` cũng chứa **sân khấu vịt dùng chung**
(`DuckStageView`, `DuckStage`) mà mọi màn hình khác vẽ con vịt bằng nó. Sân khấu
không thuộc skin: nó theo mode chứ không phải một phần của mode, nên hợp đồng của
nó được mô tả ở [animation.md](animation.md#sân-khấu-vịt-dùng-chung-duckstageview).

## Người dùng thấy gì

Toggle nằm ở Settings → General, hàng có tiêu đề `Chế độ Đặc vụ`
(`settings.general.agentmode.title`, cả hai mode đều như nhau; xem
`Sources/SettingsView.swift:448-459`). Ở standard mode phần mô tả là "Bật cốt truyện
Agent D, bản đồ tuồn hàng và dấu niêm phong nhiệm vụ."; khi đang bật, agent mode
hiện mô tả riêng "Chế độ Đặc vụ đang bật. Tắt công tắc để trở lại Chế độ Tiêu
chuẩn." (`settings.general.agentmode.subtitle`).

**Bật mode (suit-up).** Ngay khi gạt toggle, một overlay che phủ cửa sổ đang chứa
toggle (`AgentModeCoordinator` tạo một `NSPanel` con của cửa sổ đó,
`Sources/Features/AgentMode/AgentModeCoordinator.swift:141-186`): nền tối 42%, con vịt
chạy vào từ mép trái bằng năm bước nhảy, liếc trái phải, rồi mũ phớt rơi xuống
đất ở giây 2.16 của timeline (`DuckScene.landing`,
`Sources/Features/AgentMode/DuckScene.swift:20`). Lời chào theo giờ địa phương —
"Chào buổi sáng, Đặc vụ D." / "Chào buổi chiều, Đặc vụ D." / "Chào buổi tối, Đặc
vụ D." (`reveal.greeting.morning|afternoon|evening`, chọn theo giờ trong
`RevealGreeting.key(forHour:)`, `TransformationOverlay.swift:123-132`) — hiện lên
ngay trước khi tem đóng xuống. Tem là chuỗi `reveal.stamp.text`: ở standard mode là
"ĐÃ KÍCH HOẠT CHẾ ĐỘ ĐẶC VỤ", ở agent mode là "TUYỆT MẬT / CLASSIFIED", vẽ khung
teal xoay -12 độ (`TransformationOverlay.swift:77-89`). Âm thanh đi kèm: `reveal.caf`
bắt đầu sớm 0.55 giây để tiếng "thunk" trong file rơi đúng lúc mũ chạm đầu
(`AgentModeCoordinator.swift:99-106`), rồi `stamp.caf` đúng lúc tem đóng. Cùng lúc
đó icon trên Dock đổi sang bản có mũ (`dock-hat-1024`,
`AgentModeCoordinator.swift:190-193` và `AgentMarks.dockIcon` ở `:216-218`; ảnh ở
`Resources/Marks/`).

**Tắt mode (suit-down).** Mũ bay lên và ra khỏi khung hình ở giây 0.15, vịt liếc
nhìn rồi chạy ra mép trái (kết thúc ở giây 1.90, `DuckScene.suitDownLift` /
`suitDownEnd`, `DuckScene.swift:29-31`), hiện dòng "Nhiệm vụ hoàn thành, Đặc vụ D.
Về lại làm vịt thường thôi." (`reveal.off.line`), phát `suit-down.caf`, và Dock
trả về `dock-plain-1024` (mặc định của bundle).

**Đóng sớm.** Nhấn chuột vào overlay hoặc bấm Esc (keyCode 53, local event monitor
ở `AgentModeCoordinator.swift:27, 174-179`) để dismiss; overlay tự ẩn sau khoảng
1.6 giây khi màn trình diễn xong (`Timing.hold`, `AgentModeCoordinator.swift:21`).

**Reduce Motion.** Khi bật Reduce Motion, toàn bộ màn trình diễn thay bằng một
cross-fade 150 ms giữa hai trạng thái của mark (`DuckScene.crossfade` =
0.15 giây, `DuckScene.swift:33`), âm thanh phát khi cross-fade kết thúc
(`playReduced`, `AgentModeCoordinator.swift:123-137`).

**Khác gì standard mode ở các màn hình khác.** Chỉ khác copy (bảng
`CopyAgent.strings`), màu nhấn và trang trí — không khác geometry hay control:

- Cửa sổ chính ở agent mode có lưới 3% (`AgentGridTexture`) và một hàng route
  "Thành phố Chromium → Căn cứ Tác chiến Safari" (`main.route.from` /
  `main.route.to`) với một thùng hàng chạy theo tiến độ convert
  (`Sources/Features/Main/AgentChrome.swift:36-68`, `UserModeView.swift:221-223`).
- Thẻ báo đã giao (delivered) ở agent mode đóng tem "TUYỆT MẬT / CLASSIFIED"
  (`AgentStamp`, `Sources/Design/Components.swift:173`) và chỉ phát `stamp.caf`;
  ở standard mode cùng vị trí phát `chime.caf` (`Sources/Features/Main/MainCards.swift:244-245`).
- Glyph ở ô thả file là `shippingbox.fill` (thùng hàng) thay vì
  `puzzlepiece.extension` (`Sources/Features/Main/DropGlyph.swift:23`).
- Nhãn accessibility của mark là `mark.label`: "Agent Duck" ở standard,
  "Agent D" ở agent (`DuckMark.swift:216`).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/AgentMode/AgentModeCoordinator.swift:40` | `start()` áp icon Dock theo mode đã lưu rồi theo dõi `ModeStore`; `modeChanged` (`:77`) chạy màn trình diễn; `dismiss()` (`:54`) huỷ và dọn overlay; `applyDockIcon(for:)` (`:190`) đổi icon Dock |
| `Sources/Features/AgentMode/DuckScene.swift:20-33` | Timeline chung: các hằng số thời gian (`landing` 2.16 s, `stamp`, `suitDownLift`, `suitDownEnd` 1.90 s, `crossfade` 0.15 s) và `beats(...)` (`:70`) liệt kê từng "beat" của suit-up/suit-down |
| `Sources/Features/AgentMode/DuckMark.swift:182` | View vẽ con vịt ở mọi kích thước (canvas 768 rồi scale); `DuckArt` vẽ từng lớp theo `DuckPose`; blink mỗi 6 giây (`blinkLoop` `:316`), tạm dừng khi cửa sổ bị che |
| `Sources/Features/AgentMode/DuckShapes.swift` | Geometry và path của mark (canvas 768, các pivot, màu teal) cùng `SVGPath` parser tối thiểu cho path data |
| `Sources/Features/AgentMode/TransformationOverlay.swift:9` | Overlay toàn cửa sổ: chạy `DuckPlay`, hiện lời chào và tem, thông báo VoiceOver (`announce`), `RevealGreeting` chọn lời chào theo giờ (`:123-137`) |
| `Sources/Design/AppMode.swift:6-14` | `AppMode` (standard/agent) và `ModeStore` giữ mode vào UserDefaults |
| `Sources/App.swift:270` | Nơi duy nhất gọi `AgentModeCoordinator.shared.start()` lúc launch |

## Trạng thái hiện tại

- **Xong:** toàn bộ chuỗi bật/tắt, âm thanh, đổi icon Dock, Esc/chuột để dismiss,
  và nhánh Reduce Motion đều chạy thật; `RevealMotionTests` (4 test) pin lời chào
  theo giờ, các copy key ở cả hai bảng và glyph theo mode.
- **Chưa:** `AboutMark` ở trang About hiện mới chỉ vẽ `DuckMark` tĩnh (size 72),
  chưa chạy màn trình diễn — comment trong code (`AboutSettingsPage.swift:71-77`)
  ghi rõ đây là việc của một phase sau.
- **Copy còn sót:** tiêu đề tab và một số chuỗi khác có biến thể agent riêng; xem
  `docs/features/language.md` để biết bảng nào chứa chuỗi nào.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Các chuỗi giao diện của agent mode có đủ ở cả hai bảng đã generate
#    (bảng agent phải có đủ key như bảng standard).
grep -c '"reveal.stamp.text"' Resources/Localization/vi.lproj/CopyAgent.strings   # 1
grep '"reveal.stamp.text"' Resources/Localization/vi.lproj/Copy.strings           # "ĐÃ KÍCH HOẠT CHẾ ĐỘ ĐẶC VỤ"
grep '"reveal.stamp.text"' Resources/Localization/vi.lproj/CopyAgent.strings      # "TUYỆT MẬT / CLASSIFIED"
grep '"mark.label"' Resources/Localization/vi.lproj/CopyAgent.strings             # "Agent D"

# 2. Coordinator được gọi đúng một lần ở launch.
grep -n 'AgentModeCoordinator.shared.start()' Sources/App.swift                   # 270

# 3. Các hằng số thời gian của timeline đúng như tài liệu.
grep -n 'static let landing\|static let crossfade\|static let suitDownEnd' Sources/Features/AgentMode/DuckScene.swift
# kỳ vọng: landing = 2.16, crossfade = 0.15, suitDownEnd = 1.90

# 4. Ảnh mark mà coordinator đổi trên Dock có trong bundle.
ls Resources/Marks/dock-hat-1024.png Resources/Marks/dock-plain-1024.png Resources/Marks/menubar-hat@2x.png

# 5. Test của feature xanh: 6 test, 0 fail.
#    (PRODUCT_BUNDLE_IDENTIFIER phải truyền như một argument của xcodebuild,
#    không phải env var, khi app Agent Duck đang chạy — xem AGENTS.md.)
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/RevealMotionTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost 2>&1 \
  | grep -E 'Executed [0-9]+ tests|TEST SUCCEEDED'
# kỳ vọng: "Executed 6 tests, with 0 failures" và "TEST SUCCEEDED"
```

Nếu lệnh 1 hoặc 2 đổi kết quả, copy hoặc wiring đã dịch chuyển và tài liệu này
phải sửa trước khi dùng làm căn cứ.
