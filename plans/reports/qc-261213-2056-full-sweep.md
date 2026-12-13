# QC ruling — Wave 6 full sweep (review hợp nhất của PM)

- **Ngày:** 2026-12-13 · QC: mistral-large-4-0 (read-only tuyệt đối)
- **Đối tượng chấm:** [pm-261213-2056-full-sweep.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/pm-261213-2056-full-sweep.md), hợp nhất từ [designer-261213-2045-full-sweep-audit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261213-2045-full-sweep-audit.md) và [tester-261213-2045-feature-sweep-verify.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/tester-261213-2045-feature-sweep-verify.md)
- **HEAD kiểm chứng:** `34e0ffd1f79c055241d05f4f8ba22abca7278da9` (xác nhận bằng `git rev-parse HEAD`; working tree sạch, 3 report là untracked)
- **Phương pháp:** chỉ đọc (grep/sed/python3 tính toán thuần túy, không ghi file repo, không chạy test suite, không GUI). Mọi số liệu dưới đây do QC tự tính/tự đọc, không tin số của Designer.

---

## Mục 1 — Xác minh 5 tỉ lệ contrast bằng toán WCAG từ token thật

Nguồn token: [Theme.swift:80-125](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L80-L125) (`LightHex`/`DarkHex`). Công thức: relative luminance WCAG 2.x, ratio = (L1+0.05)/(L2+0.05), alpha blend chuẩn `fg*a + bg*(1-a)` trên kênh sRGB. Ngưỡng: AA text 4.5:1, AA non-text (WCAG 1.4.11) 3.0:1.

| Cặp | Vị trí | FG / BG đã blend | QC tính | Designer nêu | Kết luận |
|---|---|---|---|---|---|
| 3a StatusPill(.expired) trên liquidGlass | [WorkspaceGrid.swift:161,197](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/WorkspaceGrid.swift#L197) | `accentRedText` trên `accentRed@0.15` phủ `surfaceCard` (glass fallback = surfaceCard@0.45, [Theme.swift:224-243](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift#L224-L243)) | **3.83:1 Light / 3.98:1 Dark** | 3.83 / 3.98 | Khớp. Dưới AA 4.5 — ĐÚNG là vi phạm |
| 3b TagPill | [SetupView.swift:684-696](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift#L684-L696) | `accentYellowText` trên `accentYellow@0.12` phủ `surfaceCard` | **4.40:1 Light** (Dark 6.09, pass) | 4.40 Light | Khớp. Light dưới AA — ĐÚNG |
| 3c StepBadge mở | [Components.swift:357-363](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L357-L363) | `primary` trên `primary@0.12` phủ `surfaceCard` | **3.99:1 Light / 3.92:1 Dark** | 3.99 / 3.92 | Khớp. Dưới AA cả 2 mode — ĐÚNG |
| 3d Page dot chưa chọn | [IntroView.swift:195](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Intro/IntroView.swift#L195) | `ash@0.55` blend trên `canvas`, nền `canvas` | **1.61:1 Light / 1.82:1 Dark** | 1.61 / 1.82 | Khớp. Dưới 3.0:1 của 1.4.11 — ĐÚNG |
| 3e Text trắng trên scrim 42% | [TransformationOverlay.swift:37,48,55](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/AgentMode/TransformationOverlay.swift#L37-L55) | `white` trên `black@0.42` phủ `canvas` | **3.27:1 Light** (Dark 19.16, pass) | 3.27 Light | Khớp. Light dưới AA — ĐÚNG |

Ghi chú quan trọng về claim "chưa được ContrastTests ghim": [ContrastTests.swift:130-167](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L130-L167) có pin pill trên tint 15% nhưng ground là `surface` — ở đó `accentRedText` đạt 4.53:1 Light nên test pass; còn trên `surfaceCard`/glass (nơi WorkspaceGrid thực sự vẽ) rớt 3.83:1 và không có test nào. TagPill, StepBadge, page dot, scrim hoàn toàn không bị ghim. Claim của PM/Designer nhất quán với source.

**Cảnh báo về đề xuất fix của Designer cho 3b:** đổi fill TagPill sang `accentYellowText.opacity(0.15)` (kiểu StatusPill) sẽ làm Light TỆ HƠN: QC tính còn **3.92:1** (so với hiện tại 4.40:1). Đề xuất này đi sai hướng — cần text đậm hơn hoặc fill đậm hơn, không phải fill theo text token. Cần sửa lại trước khi thành task.

**Kết luận mục 1:** cả 5 cặp đều dưới AA đúng như Designer khẳng định, số liệu khớp tuyệt đối với tính toán độc lập của QC.

## Mục 2 — Spot-check finding docs của Tester (tự chạy lệnh)

1. **about.md heading stale — ĐÚNG.** `grep -m1 '^## ' CHANGELOG*.md` trả về `## 3.0.14-beta — 2026-12-09` ở cả 4 file, trong khi [about.md:73-75](/Users/merlindumbledore/Projects/Vibeduck/docs/features/about.md#L73-L75) kỳ vọng `## 3.0.0 — 2026-11-26`. LỆCH thật.
2. **health.md claim `.invalidSignature` "chưa có bản Việt" — ĐÚNG là sai.** `grep -c "no longer matches the app" Resources/Localization/vi.lproj/Localizable.strings` = **1**, bản dịch có thật tại [Localizable.strings:350](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/vi.lproj/Localizable.strings#L350) ("chữ ký không còn khớp với app"), trong khi [health.md:225-226](/Users/merlindumbledore/Projects/Vibeduck/docs/features/health.md#L225-L226) kỳ vọng 0.
3. **Key ma `menubar.menu.deliveries` — ĐÚNG.** key không tồn tại trong `copy/`, `Sources/`, lẫn `.strings`; submenu dùng nhóm `menubar.deliveries.empty/more/update_failed` ([copy-sheets.json:272-292](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-sheets.json#L272-L292)). Docs trích key ma ở [shared.md:19,161](/Users/merlindumbledore/Projects/Vibeduck/docs/features/shared.md#L19-L161) và [cai-dat-va-che-do.md:200](/Users/merlindumbledore/Projects/Vibeduck/docs/user-guide/cai-dat-va-che-do.md#L200).
4. **store-button.md — ĐÚNG cả hai ý.** Dòng [store-button.md:88](/Users/merlindumbledore/Projects/Vibeduck/docs/features/store-button.md#L88) `grep -n '"Couldn't reinstall…"'` khi `bash -n` báo `syntax error: unexpected end of file` (quote không escape). Caller `SafariExtensionReinstaller.reinstall` nay ở [BulkActions.swift:512](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/BulkActions.swift#L512), không còn ở SettingsView:1037 (đoạn 1035-1040 xác nhận comment "Convert again is the action the removed row offers" nhưng không có lời gọi reinstall).
5. **Anchor drift — ĐÚNG, tự kiểm 3 cái:** `AgentModeCoordinator.shared.start()` ở [App.swift:270](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift#L270) (doc pin 240); `struct StepBadge` ở [Components.swift:334](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift#L334) (doc pin 324); `sandboxEnabled` ở [ExtensionResigner.swift:217](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Resign/ExtensionResigner.swift#L217) (doc pin 184).

**Lỗi phát hiện thêm trong report PM:** Wave B mục 3 của PM ghi "đúng: `menubar.menu.deliveries`" — sai, key đó cũng không tồn tại; đúng phải là nhóm `menubar.deliveries.*` như Tester ghi. PM cần sửa lại câu này trước khi thành task.

## Mục 3 — P1-1 empty-state sai điều kiện (kiểm tra bằng mắt)

[ SettingsView.swift:645-668 ](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L645-L668): branch đầu là `if history.records.isEmpty && filteredNative.isEmpty` và nó hiển thị `settings.extensions.list.empty` = "Chưa có extension nào được chuyển đổi…" ([copy-settings.json:202-205](/Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-settings.json#L202-L205)). `filteredNative` ([SettingsView.swift:812](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L812)) là danh sách SAU filter/search. Do đó: user CÓ native extension nhưng gõ search không khớp (hoặc bật "Cần chú ý" không có gì) → `filteredNative.isEmpty == true`, `history.records.isEmpty == true` → hiện nhầm thông điệp "chưa convert gì" thay vì thông điệp search-empty ở branch `else if` (653). Logic đúng ở main window dùng đúng ground truth: [UserModeView.swift:1006](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L1006) `if history.records.isEmpty && vm.nativeExtensions.isEmpty`. **P1-1 là bug thật; điều kiện đúng phải là `history.records.isEmpty && vm.nativeExtensions.isEmpty`.** Designer ĐÚNG 100%.

## Mục 4 — Re-status backlog cũ (chọn ngẫu nhiên F1, P6, pulse dim tick)

- **F1 (pill lệch hàng ở Settings): FIXED đúng.** [SettingsView.swift:97](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L97) định nghĩa `rowMenuSlotWidth = 28`; native row chèn placeholder ellipsis trong suốt đúng 28pt ([SettingsView.swift:849-856](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L849-L856)) — OriginLabel đứng đầu trailing ở cả hai loại hàng.
- **P6 (native row bấm được): FIXED đúng.** [SettingsView.swift:829-831](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L829-L831) bọc nativeRow trong `Button` mở `ExtensionOrigin.systemExtensionsURL`.
- **Pulse dim tick (wave 4 residual): FIXED đúng.** [StatusItemController.swift:95-104](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L95-L104) nhánh swap gọi `fade.claimForSwap()` rồi `restoreOpacity(of:)`; `claimForSwap` ở [StatusItemController.swift:414](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift#L414).

## Mục 5 — Ruling menu wave A-D của PM

- **Thứ tự A → B → D → C hợp lý.** A là bug hiển thị sai + vi phạm AA thật (đã xác minh mục 1, 3); B thuần docs cơ khí, rẻ và gỡ nợ tài liệu; D là tech-debt nhỏ không crash; C là polish. Đề xuất gộp quyết định "Convert Again" vào A là hợp lý về mặt gói.
- **Thiếu sót cần nêu:** (a) Wave C mục "surface UI khi trash thất bại mà file vẫn còn trên đĩa" ([ConversionHistory.swift:499-503](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConversionHistory.swift#L499-L503)) thực chất là một feedback-correctness gap — user tưởng đã gỡ sạch trong khi Safari vẫn nạp app — nên arguably cao hơn một số P3, QC đề nghị PM cân nhắc kéo lên cuối wave A hoặc đầu wave C với priority rõ hơn; (b) PM nên sửa câu "đúng: menubar.menu.deliveries" (mục 2 ở trên) trước khi người dùng chọn wave; (c) đề xuất fix TagPill của Designer đi sai hướng (mục 1) — phải sửa trong wave A, nếu không wave A sẽ "fix" thành tệ hơn.
- **Bề mặt chưa được ai quét:** giữa Designer (8 bề mặt UI) và Tester (29 file docs) thì hầu hết bề mặt đã đụng; còn sót mang tính residual đúng như cả hai report tự nhận: toàn bộ đánh giá là tĩnh, chưa có visual QA bằng mắt trên bản build (liquidGlass thực, Dynamic Type max, VoiceOver runtime). Ngoài ra các bề mặt phụ ít được quét sâu: ChromeImportView, TerminalLogView, StoreButton sheets, widget — Designer có chạm qua ở mức verified-OK nhưng không có finding sâu. Không phải lỗ hổng của wave này, nhưng nên ghi vào residual visual QA.
- **Quyết định "Convert Again" để user: ĐÚNG.** Copy `removed_note` và comment ở [SettingsView.swift:1038](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L1038) hứa hành động mà UI không có (Designer P1-2 dẫn chứng đúng), nhưng wave 4 PM đã cố ý để ngoài scope — đây là quyết định sản phẩm, không phải bug crash; để user chọn là đúng quy trình.

## Mục 6 — Chấm 2 report vai trước

- **Designer report: chất lượng cao, số liệu tự kiểm được 100%.** Objection duy nhất: đề xuất fix cho TagPill (3b) sai hướng (3.92 < 4.40 ở Light) — cần sửa trước khi thành task. Các claim FIXED ở mục 4 đều đúng. Re-status backlog cũ đáng tin.
- **Tester report: DONE_WITH_CONCERNS là đúng điệu.** 5 finding docs đều được QC tái lập thành công bằng lệnh của chính mình; drift ~13 file là thật; ghi chú về 5 block xcodebuild không chạy lại mà đọc xcresult là minh bạch. 3 câu hỏi chưa giải quyết của Tester hợp lý — trong đó câu trả lời đúng cho `menubar.menu.deliveries` là "sửa docs trỏ về nhóm `menubar.deliveries.*`" (không phải thêm key mới, không phải `menubar.menu.deliveries` như PM viết).
- **PM report:** hợp nhất trung thực, nhưng có 1 lỗi thực tế (key đúng ở Wave B-3) và thừa hưởng 1 đề xuất fix sai hướng từ Designer (TagPill). Ngoài ra PM tự spot-check P1-1 và claim ContrastTests — QC xác nhận cả hai đúng.

---

## Verdict

**ĐẠT (đủ tin làm căn cứ lên kế hoạch fix)** — với 2 điều kiện nhỏ phải sửa trước khi ban hành backlog: (1) sửa câu key đúng ở Wave B-3 thành `menubar.deliveries.*`; (2) sửa đề xuất fix TagPill (đổi hướng: tăng độ đậm fill hoặc dùng text token đậm hơn, không dùng `accentYellowText@0.15`). Cả 5 contrast, P1-1, các finding docs và re-status backlog đều được QC tái lập độc lập và khớp.

**Remaining risks:**
1. Toàn bộ đánh giá UI là đọc tĩnh — liquidGlass thực, Dynamic Type max, VoiceOver runtime, nhịp animation thật chưa được quan sát bằng mắt (residual đã được cả 3 report ghi nhận đúng).
2. Tỉ lệ 3a tính trên giả định glass fallback ≈ surfaceCard; trên macOS 26 glass thật có thể sáng hơn một chút nhưng hướng rủi ro không đổi (nền tối hơn surface → tỉ lệ còn thấp hơn 4.53 của test hiện tại).
3. Wave B chỉ là vá docs; nếu muốn triệt để stale thì nên neo heading changelog theo version trong `project.yml` như Tester đề xuất ở câu hỏi 2.
4. `git status` cho thấy 3 report của wave đang untracked — PM nên commit các report cùng wave fix để lưu vết.

Status: DONE_WITH_CONCERNS
Summary: Review hợp nhất của PM ĐẠT — QC tái lập độc lập 100% số liệu contrast (5/5 khớp), xác nhận P1-1 là bug thật, 5 finding docs của Tester đều đúng, backlog cũ FIXED đúng; có 2 concerns nhỏ (PM ghi sai key đúng ở Wave B-3, đề xuất fix TagPill của Designer đi sai hướng) cần sửa trước khi thành task.
Concerns/Blockers: 2 concerns nêu trên; không có blocker.
