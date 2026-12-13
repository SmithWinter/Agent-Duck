# Designer re-audit wave 3 — PM stand-in (261209-1409)

Ngày: 2026-12-09 ~14:10 (Asia/Saigon). Vai trò: Designer — do **PM (controller zai-glm-5-3) đứng ra làm thay theo chỉ đạo trực tiếp của user**, sau khi delegate Designer (`gemini-4-hydrogen`) fail lần thứ 3 vì quota Antigravity lúc 14:07 (reset ~đêm 14/12). QC (mistral-large-4-0, khác họ model với PM) đã độc lập confirm cả 3 ruling trong [qc-261209-1019-ruling.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/qc-261209-1019-ruling.md); re-audit này bổ góc nhìn ngôn ngữ thiết kế còn thiếu.

Phạm vi: diff `d03750b..108dec4` (19 commit). Sau gate xanh của wave 3 chỉ có docs thay đổi (verified: `git diff 108dec4..HEAD` chỉ report + PNG), nên full gate xanh tại `108dec4` vẫn hợp lệ cho code hiện tại.

## 1. Ruling verdicts

**Ruling 1 — AA card ground cho header dossier (`1591703`): AGREE.**
- Card ground là giải pháp đúng: pill đỏ/vàng chỉ fail AA trên canvas (4.18:1 / 4.31:1 Light), trên card đạt (4.53:1 / 4.64:1) — và assertion thật `testStatusTextMeetsAAOnTheCardGroundItSits` pin đúng bề mặt app vẽ (15% tint trên `surface`, cả 2 scheme). Chạy lại hôm nay: 14/14 ContrastTests xanh.
- Nhất quán ngôn ngữ: header giờ cùng pattern SettingsCard như các section kỹ thuật bên dưới trong cùng sheet.
- Docstring cũ trong `testOriginChipTextMeetsAAOnEveryGroundItSits` (vẫn nhắc header trên `canvas`): giữ nguyên theo ruling QC — test walk cả canvas là strict hơn cần, an toàn.

**Ruling 2 — AgentStamp hero dùng `headingSM()` (16 medium): AGREE.**
- 3 preset (`compact`/`regular`/`hero`) tạo ramp nhất quán: captionStrong + primary cho chrome/intro, headingSM + tealBright cho overlay; mọi giá trị (font, tint, radius, border, tilt, padding) đều từ token — không còn `.system` lẻ nào cho stamp.
- Hero giữ presence bằng border 2.5 + tilt −12° + teal trên nền scene; thêm token 16 semibold cho đúng 1 call site là dư. Nếu Designer thật sau này muốn seal "đầm" hơn, đường đúng là thêm token (theo objection cũ của Developer), không phải font lẻ.

**Ruling 3 — Giữ 2 hằng motion (0.55 hover pulse, 4.8 empty drift; DropGlyph Bob cũng 4.8): AGREE.**
- Cả 3 là phase-counter một-shot điều khiển custom Animatable modifier (`hoverPulse`, `emptyFloat`, `bob`), không phải view spring — ngoài family `Theme.Motion.pick` về thiết kế. Đều có `guard !reduceMotion` (UserModeView:375, :1344, DropGlyph:50).
- Một nguồn motion được giữ ở mọi view spring đã đọc: buttons, cards, sheets, loader, toggle đều qua `Theme.Motion.pick` với fallback `fade` 150ms.

## 2. Sweep regression UI trong range

- **Aurora**: `AmbientBackground` chỉ còn ở main window (UserModeView) + SetupView — đúng quy tắc "chỉ main + setup giữ aurora" của `6ea0ff5`. PASS.
- **Font token**: diff không thêm `.system(size:)` lẻ nào — 2 hits là chính 2 token mới (headingLG, captionStrong) trong Theme.swift. Các `.system` lẻ còn lại (UserModeView 205/1337/1449/1508, SettingsView 850/1051, Intro, StoreButton, CertDialog, HealthBanner) là nợ cũ ngoài diff — ghi backlog, không phải regression của wave.
- **Raw animation**: 1 phase-counter mới (`confetti = 1`, linear 1.1s ở MainCards:174) — RM-guard cả lúc fire (`if !reduceMotion`) lẫn lúc render (`if !reduceMotion, confetti > 0`), khớp pattern sibling ConversionQueueView. PASS.
- **Màu lẻ**: không có — mọi bridge AppKit (MenuBarMark, DockProgress) đều từ token (`primary`, `tealBright`). PASS.
- **Không có** tracking lẻ hay padding literal nào được thêm trong diff.

## 3. Finding mới + fix

**F1 (P3, đã fix bởi PM trong commit `ea822db`)**: `SettingsCard` chạy `RaycastCard(padding: 0)` — card không tự inset; các section dùng `SettingsRow` (tự padding lg/md) nên không sao, nhưng `header` của dossier sheet là HStack tự dựng không padding → icon 44pt + title + pill áp sát viền hairline của card, trong khi card section kỹ thuật bên dưới inset `Theme.Space.lg`. Fix: `header.padding(Theme.Space.lg)` — cùng inset với sibling, comment ghi rõ card không tự ground.

Verify: build + 14/14 ContrastTests xanh sau fix (narrow gate; full gate wave 3 xanh tại `108dec4` vẫn hợp lệ vì sau đó chỉ docs thay đổi; full suite sẽ chạy lại trong pipeline pre-publish trước bản publish kế tiếp).

## 4. Verdict

**SHIP** cho UI wave 3 (với F1 đã fix kèm): 3/3 ruling AGREE, sweep không còn regression nào mở, mọi giá trị từ token gốc của app, AA pin bằng assertion thật, motion một nguồn + Reduce Motion nhất quán.

## 5. Ghi chú method + rủi ro còn lại

- Audit ở mức code (đọc file hiện trạng + diff + grep kỷ luật token/motion/màu); không có infra screenshot cho sheet nên F1 verify bằng build xanh + test hẹp + đối chiếu pattern inset sibling — không phải bằng ảnh chụp.
- Nợ cũ (ngoài phạm vi wave): các font `.system` lẻ liệt kê ở mục 2 nên đưa vào backlog wave sau nếu muốn đóng nợ token toàn app.
- Khi Designer thật (Gemini) hồi phục quota (~đêm 14/12), nếu user muốn vẫn có thể chạy một lượt confirmation độc lập — nhưng theo chỉ đạo hôm nay, việc Designer cho wave 3 đã đóng bởi re-audit này + QC confirm sẵn.
