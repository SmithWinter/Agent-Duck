# Designer wave 3 confirmation — Gemini thật, quota đã hồi (261209-1418)

Ngày: 2026-12-09 ~14:18 (Asia/Saigon). Vai trò: Designer (`gemini-4-hydrogen-high`, provider `antigravity_gemini`) — delegate async chạy trọn vẹn sau 3 lần fail quota; đây là confirmation pass độc lập mà QC và PM stand-in ([designer-261209-1409-wave3-reaudit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261209-1409-wave3-reaudit.md)) đã chờ. Status child: **DONE_WITH_CONCERNS**.

## 1. Ruling — 3/3 AGREE, độc lập với PM stand-in

1. **AA card ground (`df07d51`): AGREE.** Header vào đúng container SettingsCard như section kỹ thuật bên dưới và các row trong SettingsView; test `testStatusTextMeetsAAOnTheCardGroundItSits` pin bề mặt thật.
2. **AgentStamp hero `headingSM()` (`b221d7a`): AGREE.** 3 preset cùng token; hero (16 medium, tealBright, border 2.5, tilt −12°) giữ đúng một bậc dưới `headingMD()` (18 semibold) của greeting trong overlay — không cần token 16 semibold dùng một lần.
3. **Motion một nguồn, 3 phase-counter giữ ngoài (`c4c58f8`): AGREE.** Cả 3 là period counter một-shot cho modifier `Animatable` (Pulse/Drift/Bob), có `guard !reduceMotion`; mọi spring/transition trong diff đều qua `Theme.Motion.pick`.

**F1 + fix `75ed546`: CONFIRMED** — header giờ mang inset 16pt (`Theme.Space.lg`) đủ bốn cạnh, khớp sibling section card.

Sweep `eeb607c..48f9cc4` của Designer: không regression — token sạch, aurora đúng luật (chỉ UserModeView + SetupView), sheet grounds phẳng, hairline log panel, DeliveredCard pin head/tail, search row fold 360pt, motion RM sạch ở RunningGear/confetti/halo/DuckMark/StatusItem. Nợ `.system` lẻ còn lại đều ngoài diff (PM stand-in đã ghi backlog).

## 2. Verdict

**SHIP cho UI wave 3** — khớp verdict SHIP của PM stand-in và QC. Việc Designer cho wave 3 đóng hoàn toàn: 2 lượt audit độc lập (PM + Gemini) + QC confirm.

## 3. Concerns của Designer + xử lý của PM

| # | Concern (non-blocking) | Xử lý |
|---|---|---|
| 1 | ContrastTests ghép fill vàng `accentYellow` trong khi `StatusPill` + `ExtensionHealthPill` sơn fill bằng chính `accentYellowText` (0x826108) — test pin tổ hợp dễ hơn thứ app vẽ; thật 4.64:1 trên surface (vẫn đạt AA). Cũng lưu ý: card glass trên macOS 15–25 (`ultraThinMaterial` + `surfaceCard@45%` trên `canvas`) render đậm hơn `surface` đặc. | PM sửa test trong commit này: 2 cặp vàng đổi fill sang `accentYellowText`, comment ghi rõ lý do — giờ test pin đúng tổ hợp app vẽ (xanh). Về glass-ground: **backlog wave 4** — fork thiết kế (đậm hoá accentRedText/accentYellowText để đạt 4.5:1 trên `surfaceCard`, hoặc hậu thuẫn SettingsCard bằng `surface` đặc) cần Designer chỉ đường. |
| 2 | OriginFilterBar (ngoài diff wave 3): chip được chọn sơn `primary` trên `primary@12%` — 4.37:1 trên canvas, dưới AA; token `primaryText` sinh ra cho đúng trường hợp này. | PM fix trong commit này: đổi sang `primaryText`, đã có test pin `testPrimaryTextMeetsAAOnItsBadgeTint` cover 12–18% trên mọi bậc ladder. |
| 3 | 2 screenshot 600pt (`2538fdb`) bị cửa sổ khác che giữa màn hình — geometry DeliveredCard/dossier sheet vẫn chỉ được xác nhận bằng code. | PM chụp lại bộ mới kèm delegate Designer verify hình: **không còn bị che** (window Agent Duck 100% visible cả 2 mode, xem `screenshot-261209-1418-standard.png` / `-agent.png`). Làm rõ sự thật hình học: main window có `minWidth: 800` (`UserModeView.swift:77`) nên window "600pt" không tồn tại — nhãn "600pt" gốc là chiều rộng log panel (`TerminalLogView.swift:192`: 420→600), và resize thử xuống 600 bị app ép ngược về 800 (file mới vì thế không còn claim `-600`). Log panel không xuất hiện trong khung hình vì không có conversion đang chạy. |

## 5. Findings thêm từ verify hình (Designer, DONE_WITH_CONCERNS)

- **Disabled primary CTA gần như không đọc được** (standard: `Convert to Safari`, agent: `Smuggle into Safari` — text `onPrimary` ở `opacity 0.4` trên fill `primary`/charcoal). WCAG 1.4.3 miễn trừ thành phần UI inactive nên **không phải vi phạm AA**, nhưng về UX nút disable đọc như biến mất. Ghi **backlog wave 4**: cân nhắc token riêng cho chữ disable (vd. `onPrimaryDim`) thay vì opacity trắng.
- **Title truncation giữa hàng list** (`Better Ly…`, `OpenArti…`) cạnh badge — đúng thiết kế `lineLimit(1) + truncationMode(.middle)`, chỉ ghi nhận, không phải defect.
- Menu bar trong ảnh agent hiện Safari (app test không giữ focus khi chụp) — ngữ cảnh chụp, không ảnh hưởng bằng chứng layout.
- **P1-6 (log panel co theo window) vẫn chưa có bằng chứng hình**: cần chụp lúc có conversion đang chạy để panel hiện trong khung — việc này thuộc điều kiện trước publish của QC, ghi vào checklist pre-publish.

## 6. Unresolved questions

- Fork glass-ground (concern 1): chọn đậm hoá text token hay card backing đặc — quyết định thuộc về Designer thật ở wave 4 (quota đã hồi, có thể delegate bình thường).
- Disabled CTA (mục 5): có đưa token `onPrimaryDim` vào wave 4 không — thiết kế, để Designer quyết.
- Trước publish: chụp lại có log panel trong khung (conversion đang chạy) theo điều kiện QC risk #2.
