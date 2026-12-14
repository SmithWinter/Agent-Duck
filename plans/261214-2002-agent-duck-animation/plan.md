# Kế hoạch — Animation Agent Duck cho toàn bộ app

- Ngày: 2026-12-14 (Asia/Saigon)
- Trạng thái: DỰ THẢO — chờ user duyệt scope và thứ tự wave
- Nền: wave 15 (3.0.19-beta) đã hoàn thành animation update flow; app đã có sẵn hệ sinh thái duck art: `DuckArt`/`DuckPaths`/`DuckShapes` (Sources/Features/AgentMode/), `DuckScene`, `RouteRun` (Features/Animation), `ConfettiBurst`, `StampIn` (Motion.swift), `AgentGridTexture`, `UpdateUpgradeScene` (Features/Updates).
- USER CHỐT 2026-12-14: mascot Agent Duck phong cách ĐẶC VỤ là chuẩn mặc định cho mọi animation — mắt nheo (slyEye), mũ fedora, hành động kiểu điệp viên (tiếp nhận hàng, đóng dấu, giấu hàng, chờ đợi lặng lẽ) đúng chất wave 15; pose duck thân thiện chỉ là biến thể khi cần, không phải hướng chính.
- QUY LUẬT (user, 2026-12-14): mọi demo hình/animation PHẢI giống assets app — render từ chính DuckArt/DuckShapes/DuckMark (Path thật, DuckGeometry.hatTilt, gradient teal 3 stop, slyEye) hoặc AppIcon PNG; KHÔNG tự chế hình nhái bằng SVG vẽ tay. Demo không khớp asset = làm lại.

## Nguyên tắc chung (mọi wave)

1. Mỗi wave là MỘT tính năng UI riêng, đi đủ team dev năm vai trò: PM chốt scope → Designer brief (dựa trên token gốc, clean-room ADR-0005) → Developer implement (commit local) → Tester verify độc lập → QC ruling → ship.
2. Reduce Motion fallback bắt buộc: không loop/kinetic khi bật; cross-fade 150ms giữa trạng thái. VoiceOver không bị chen ngang bởi trang trí; trang trí `.accessibilityHidden`.
3. Hiệu năng: không chạy `TimelineView`/`repeatForever` khi panel/scene ẩn hoặc app background; animation tạm dừng khi view không hiển thị.
4. Contrast AA theo ContrastTests; cấm `ash`/`accentYellow` non-Text làm foreground; không shadow bằng ink token.
5. Copy 4 biến thể qua đúng pipeline từng khu vực (copy-sheets.json với agent = giọng đặc vụ ở những nơi đã có agent voice; update flow giữ agent = standard).
6. C11: các wave này không đụng transform/packaging/signing/install/register — không cần batch-test trừ khi wave đụng đầu ra convert.
7. Version: wave kế tiếp nhau lên 3.0.20 official (hoặc 3.0.20-beta nếu user muốn lướt thử trước).

## Phase A — Nền tảng: Duck Animation Kit dùng chung

- Mục tiêu: gom các thành phần duck rải rác thành một API tái dùng, để wave sau chỉ gọi chứ không vẽ lại.
- Việc: đặc tả `DuckPose` (idle / working / success / fail / sleeping / sneaking) + `DuckStageView` (scene chuẩn một nhân vật + đạo cụ) trên nền DuckArt hiện có; chuẩn hoá motion token (duration/easing từ Theme.Motion); quyết chế độ: standard mode dùng duck thân thiện, agent mode dùng pose đặc vụ (mắt nheo, mũ) — DuckArt đã có sẵn cả hai variant mắt.
- File chính: Sources/Features/AgentMode/DuckShapes.swift, DuckMark.swift, DuckScene.swift; Sources/Features/Animation/ (RouteRun, Motion, ConfettiBurst); file mới Features/Shared hoặc Features/AgentMode mở rộng.
- AC: API pose render đúng ở 2 mode; 1 scene mẫu chạy được; mọi test cũ xanh; pin test pose mapping.
- Phụ thuộc: không — làm trước.
- Rủi ro: refactor đụng AgentMode hiện có → giữ nguyên public API cũ, chỉ thêm.

## Phase B — Màn hình chính: convert flow

- DropCard (kéo thả extension vào): duck "nhận kiện" — khi hover file vào vùng thả, duck nghiêng nhìn + chào (idle → working), thả file thì duck "vác kiện" chuyển sang PhaseStepper.
- PhaseStepper (6 pha convert): duck mini di chuyển dọc track theo pha hiện tại (pose working), pha xong bật check nhỏ.
- DeliveredCard (thành công): pose success + ConfettiBurst (đã có, gắn vào đúng khoảnh khắc) + StampIn tem phiên bản.
- FailedCard: pose fail (cụp mũ, mắt cụp) thay icon "!"; giữ nguyên các khối meta/technical details của wave 14.
- File chính: Sources/Features/Main/MainCards.swift, PhaseStepper.swift, DropGlyph.swift; Sources/UserModeView.swift (cardPicks tương tác giữ nguyên quy tắc wave 14: tắt khi fold mở).
- AC: 4 khoảnh khắc trên đều có pose đúng mode; thẻ lỗi không phá pin test wave 14; gate xanh.
- Phụ thuộc: Phase A.

## Phase C — Hàng đợi batch + log

- ConversionQueueView: một duck "trưởng kho" đứng đầu hàng đợi (pose working khi có item đang chạy, idle khi rảnh, sleeping khi hàng trống); item đang convert có duck mini kéo kiện; logPopover giữ nguyên.
- File chính: Sources/Features/BatchConvert/ConversionQueueView.swift.
- AC: 3 trạng thái hàng đợi đúng pose; không đụng logic queue; gate xanh.
- Phụ thuộc: Phase A.

## Phase D — Setup / lần chạy đầu

- IntroWindow: duck walk-on (tái dùng RouteRun) mở màn first-run; checklist empty state có duck chỉ dẫn (idle + vẫy) thay bullet tĩnh.
- File chính: Sources/Features/Setup/SetupFlow.swift, IntroWindow (App.swift), main first-run checklist (MainCards/UserModeView).
- AC: first-run flow giữ đúng hành vi chờ sheet (wave 13 S2); một lần duy nhất, không phát lại mỗi lần mở.
- Phụ thuộc: Phase A.

## Phase E — Sức khoẻ & tín hiệu trạng thái (nhỏ, gọn)

- SigningWarningAlert, HealthBanner, CertificateExpiryDialog: thay icon tĩnh bằng pose tĩnh duck (không loop) + micro motion một lần khi xuất hiện (StampIn/fade).
- StatusItemController (menu bar): KHÔNG đụng — menu bar phải tĩnh, sạch; chỉ đánh giá lại nếu user muốn.
- File chính: Sources/App.swift (SigningWarningAlert), Sources/Features/Health/*.
- AC: alerts/dialogs giữ hành vi modal nguyên bản; AA giữ; gate xanh.
- Phụ thuộc: Phase A.

## Phase F — Kiểm tra cập nhật (check update) — USER THÊM 2026-12-14

- Wave 15 đã có duck compact 36pt trong CheckProgressPanel (nhánh KHÔNG có window). Còn thiếu: nhánh check có key window đang là NSAlert chữ thuần, và các alert kết quả (found / not found / error) là chữ.
- Việc: gắn DuckStageView compact (~44pt) làm `accessoryView` của checkAlert (Designer brief wave 15 đã ghi sẵn phương án an toàn không phá UpdaterCheckAlertTests); alerts kết quả thêm pose tĩnh duck nhỏ (found: duck chỉ hacia phiên bản mới; not found: duck ok; error: duck cụp mũ) — không loop trong alert.
- PM chốt sẵn 2 lựa chọn kỹ thuật: (1) Phase C GỘP WorkspaceGrid + ConversionQueueView trong một wave (một duck trưởng kho nhất quán cả hai màn); (2) Phase E chuyển SigningWarningAlert sang `.sheet` + `.interactiveDismissDisabled(true)` để gắn được DuckStageView.

## Thứ tự đề xuất và khối lượng

| Wave | Phạm vi | Khối lượng | Rủi ro |
|---|---|---|---|
| A | Animation kit | Vừa | Thấp (chỉ thêm, không đổi API cũ) |
| B | Main convert flow | Lớn nhất | Vừa (tương tác thả/kéo + fold) |
| C | Queue batch | Nhỏ | Thấp |
| D | Setup/Intro | Vừa | Thấp |
| E | Health/alerts | Nhỏ | Thấp |

Mỗi wave ship độc lập (beta hoặc official theo lựa chọn user lúc đó); không gộp wave trong một lần publish.

## Câu hỏi chờ user quyết

1. Duyệt đủ 5 phase hay chọn subset?
2. Thứ tự: đề xuất A → B → C → D → E; muốn đổi ưu tiên (ví dụ B trước vì lộ nhất)?
3. Sau mỗi wave: publish beta lướt thử (như 3.0.19-beta) hay gom tới official 3.0.20?
