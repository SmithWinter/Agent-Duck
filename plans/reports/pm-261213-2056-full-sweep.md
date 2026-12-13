# PM record — Wave 6: rà soát toàn bộ tính năng + UI/UX (review-only)

Ngày: 2026-12-13 · PM: controller session (GLM 5.3) · HEAD `34e0ffd1`
Trạng thái: **REVIEW HOÀN TẤT** — không sửa code trong wave này; kết quả là backlog
xếp hạng để người dùng chọn wave fix tiếp.

## 1. Phương pháp

Hai delegate chạy song song trên cùng HEAD, file ownership tách bạch:
- **Designer** (gemini-4-hydrogen, thought high): quét tĩnh 8 bề mặt × 7 trục
  (alignment, token, contrast, motion, a11y, empty/error states, 800×600) + re-status
  backlog cũ `uiux-review-20261207.md`. Report: `designer-261213-2045-full-sweep-audit.md`.
- **Tester** (zai-glm-5-3-flash, thinking high): chạy lại toàn bộ block kiểm chứng của
  29 file docs (23 docs/features + 6 user-guide), `gen-copy --check` (585), full suite
  (1078/0). Report: `tester-261213-2045-feature-sweep-verify.md`.
- **PM spot-check** hai claim nặng nhất trước khi đưa vào backlog: branch
  `history.records.isEmpty && filteredNative.isEmpty` đọc trực tiếp — P1-1 là bug
  thật; grep `ContrastTests.swift` không ghim 5 cặp Designer nêu — claim "chưa ghim"
  nhất quán (tỉ lệ để QC xác minh lại).

## 2. Kết quả tổng

- **Backlog cũ sạch hoàn toàn**: F1-F4 + P1-P7 (`uiux-review-20261207.md`) và residual
  "pulse dim tick" (wave uiux-4) đều đã FIXED trong source hiện tại — các wave trước
  xử lý dần không còn món nợ nào từ 2026-12-07.
- **Hợp đồng tính năng**: không phát hiện lệch hành vi code nào. Full suite 1078/0,
  gen-copy 585 key, working tree sạch. Toàn bộ lệch nằm ở tầng DOCS.
- **UI/UX mới**: 3 finding P1, 5 finding P2, 4 nhóm P3.
- **QC chấm chéo** (report `qc-261213-2056-full-sweep.md`): tự tính lại 5 tỉ lệ contrast
  bằng Python — khớp Designer; tái lập 5 finding docs bằng lệnh riêng (kể cả `bash -n`
  xác nhận block store-button.md hỏng cú pháp); xác nhận P1-1 là bug thật; re-check 2 item
  backlog cũ đều đúng FIXED. Verdict **ĐẠT**. Hai concerns của QC (key đúng là nhóm
  `menubar.deliveries.*`, hướng fix TagPill `accentYellowText@0.15` làm Light tệ hơn)
  đã được PM sửa trực tiếp trong report này.

## 3. Backlog hợp nhất — menu wave cho người dùng chọn

### Wave A — bug (đề nghị làm trước)
1. **Settings empty state sai điều kiện** (`SettingsView.swift:645-648`): branch dùng
   `filteredNative.isEmpty` thay vì `vm.nativeExtensions.isEmpty` — người dùng CÓ native
   extension nhưng đang lọc/tìm ra rỗng sẽ thấy nhầm thông điệp "chưa convert gì".
2. **5 cặp contrast dưới AA chưa được ContrastTests ghim** (Designer đo; QC tự tính lại
   bằng Python từ LightHex/DarkHex — khớp cả 5): `StatusPill(.expired)` trên `liquidGlass`
   (WorkspaceGrid:197), `TagPill` (SetupView:684-696), `StepBadge` mở (Components:357-363),
   page dot chưa chọn (IntroView:195), text trắng trên scrim 42% (TransformationOverlay:37-55).
   Fix: chọn cặp màu đạt AA cho cả hai mode + ghim cả 5 cặp vào ContrastTests (kể cả nền
   surfaceCard/glass — hiện test chỉ ghim nền `surface`). LƯU Ý (QC): hướng đề xuất
   `accentYellowText@0.15` cho TagPill làm Light tệ đi (3.92 < 4.40) — không theo hướng đó,
   tìm cặp màu khác.

### Wave B — docs repair (thuần cơ khí)
1. `about.md`: neo heading changelog `3.0.0` stale, thực tế `3.0.14-beta`.
2. `health.md`: claim `.invalidSignature` "chưa có bản Việt" đã sai (vi.lproj:350 có sẵn).
3. `shared.md` + `cai-dat-va-che-do.md`: trích key ma `menubar.menu.desc_deliveries`
   (nhóm key thật là `menubar.deliveries.*` trong copy-sheets.json — QC corrected sau khi
   tự đếm lại; không có `menubar.menu.*` nào tồn tại trong bảng copy hay Sources).
4. `store-button.md`: block bash hỏng cú pháp (quote `Couldn't` không escape) + caller
   `SafariExtensionReinstaller.reinstall` đã chuyển `SettingsView:1037` → `BulkActions:512`.
5. Anchor/count drift rải ở ~13 file docs còn lại (danh sách từng anchor trong report Tester).

### Wave C — UX polish (theo Designer P2/P3)
- VoiceOver: `UndoRemovalWindow` thiếu `Announcer.say`, monogram `HistoryIcon` và
  `Color.clear` đọc nhầm "Healthy".
- Transition khi pill/mark `removed` đổi trực tiếp (không crossfade như các trạng thái khác).
- Hover thiếu trên `RecentConversions.nativeRow`.
- Hàng Search + `OriginFilterBar` chen chung một HStack trong Settings (P7 cũ đã fixed
  ở main list nhưng Settings còn chỗ chồng).
- Surface UI khi trash thất bại trên file còn tồn tại (hiện chỉ log) — QC đề xuất nâng
  ưu tiên lên cao hơn phần còn lại của wave C: gợi ý gộp đầu wave C hoặc kéo vào wave A
  vì nó liên quan trực tiếp đến trải nghiệm "record đã gỡ nhưng .app vẫn còn".
- Các mục đồng bộ copy/token nhỏ (P3).

### Wave D — kỹ thuật trừ hoãn từ các wave trước
- `ExtensionRecovery.run` re-add `.app` mồ côi thành record mới + race cửa sổ undo 15s
  (QC wave 5 finding, không crash, mức thấp).
- Cleanup 2 orphan key: `main.recent.empty`, `settings.extensions.row.missing_app`.

### Quyết định sản phẩm để người dùng (không tự quyết)
- **Nút "Convert Again" trên row removed** (+ `Remove` trong dossier): Designer đề xuất
  nâng lên P1 vì copy hướng dẫn và comment thiết kế có nhắc; wave 4 PM chủ động để ngoài
  scope. Làm hay không — người dùng chọn.

## 4. Residual

- Toàn bộ đánh giá là đọc code tĩnh; GUI chưa chạy bằng mắt (liquidGlass thực tế,
  breakpoint ViewThatFits ở cỡ chữ hệ thống lớn, VoiceOver/animation runtime) — cần
  bản cài mới trên máy sạch; gộp chung visual QA residual từ các wave 1-5.

## 5. Câu hỏi cho người dùng

1. Chọn wave fix theo thứ tự nào? (Đề nghị PM: A → B → D → C, quyết định Convert Again kèm A.)
2. Push 20 commit local lên origin?
3. Build lại app `/Applications` — bản beta đang cài cũ hơn cả 5 wave, chứa 2 bug đã báo;
   visual QA residual cũng cần bản build mới.
