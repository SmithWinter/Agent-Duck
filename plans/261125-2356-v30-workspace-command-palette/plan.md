---
title: "Vibeduck 3.0 — Multi-drop workspace + Command Palette (nâng UI/UX major trên nền design system hiện có)"
status: phases 0-3 done — palette ⌘K, inline panel (2a), card grid (2b), docs lật xong, mockup min-size O7 đã render (3adb3b7), QC 2a+2b đều SHIP (qc-phase2a/2b-glm-20261126.md); bản 3.0.2 đã publish (262576d). Còn lại duy nhất: soi tay 4 tổ hợp giao diện (F3/N6, checkbox ở acceptance criteria vẫn mở) trước khi khoá plan
created: 2026-11-25
reviewed: 2026-11-25 (Mistral delegate, verdict SHIP with changes — đã hợp nhất các objection vào plan này)
---

## Outcome

Lên bản 3.0 bằng các thay đổi UI/UX có tính "major" nhưng **xây trên design system hiện có** (không redesign từ pixel số 0):

1. **Multi-drop workspace**: main window nhận cùng lúc nhiều `.crx`/`.zip`/folder, hiện grid card từng extension, queue chạy inline (không còn modal sheet).
2. **Command Palette (⌘K)**: mọi tác vụ của app trong một ô — convert, resign-all, mở log, deep-link vào trang Settings, health check.
3. **Tạo hình trước**: Gemini delegate render mockup PNG vào `design/`; một Mistral delegate phản biện plan (`review.md`) và viết document (`docs/features/`, `docs/user-guide/`).

## Scout 2026-11-25 (bằng chứng từ code)

- Main window hiện là drop-card **một** extension: `Sources/UserModeView.swift`, `Sources/Features/Main/MainCards.swift` (Empty/Ready/Delivered/Rejected/Failed).
- Batch đã có đủ model + view nhưng render trong **sheet modal**: `Sources/Features/Shared/ConversionQueue.swift`, `Sources/Features/Shared/ConversionQueueView.swift` (`frame(width: 480)`).
- Design system đã hoàn chỉnh, không cần đụng: `Sources/Design/Tokens.swift` (motion tokens + Reduce Motion qua `Theme.Motion.pick`), `Sources/Design/Components.swift` (StatusPill, PrimaryButtonStyle, SecondaryButtonStyle, PercentLoader, Announcer), `Sources/Theme.swift`.
- Deep-link Settings sẵn có: `SettingsNavigation.shared` (`Sources/SettingsView.swift:23`), 4 tab `general/extensions/advanced/about`, `NavigationSplitView` sidebar.
- Localization: copy tables 473 keys, `python3 -I scripts/gen-copy.py --check`; 2 mode standard/agent (`ModeCopy`, `agentDecoration`).
- Test suite: 762 pass qua `bash scripts/test.sh`.
- Mockup các đợt trước theo pattern HTML → PNG: `plans/261106-2105-v170-ui-ux-redesign/design/`.

## Phạm vi

### Làm

- **Phase 0 — design**: Gemini delegate tạo mockup PNG (main workspace + command palette, cả standard/agent, light/dark) vào `design/` + một `review.png` tổng hợp, nhất quán với `plans/261106-2105-v170-ui-ux-redesign/design/design-system.md`.
- **Phase 1 — Command Palette**: thư mục mới `Sources/Features/CommandPalette/` + `CommandRegistry` ở `Sources/Core/` (palette và menu bar cùng chia sẻ lệnh — S1); **tách `resignAll`/`fixAll` ra controller chung** `Sources/Features/Health/BulkActions.swift` để cả `SettingsView` và palette gọi một chỗ (O1); lệnh "Nhật ký" = mở debug log của extension đã chọn (khi `debug` bật) hoặc Export Diagnostics qua Help — KHÔNG làm log viewer app-level trong Phase 1 (O2); deep-link vào trang Settings qua `SettingsNavigation` + `SettingsWindowController.show(vm:)`; palette mở dạng **sheet** (`.interactiveDismissDisabled`, theo pattern `App.swift:639`) để không đụng `handlePasteCommand` (S1); gõ để lọc; VoiceOver + Reduce Motion; phím tắt ⌘K (đang còn trống — `App.swift:521` mới tới ⌘O `:563`). Files Phase 1: `Sources/Features/CommandPalette/`, `Sources/Core/CommandRegistry.swift`, `Sources/Features/Health/BulkActions.swift`, `Sources/SettingsView.swift`, `Sources/App.swift`, `Resources/Localization/copy/*.json`, `Tests/CommandPaletteTests.swift`.
- **Phase 2 — Multi-drop workspace** (tách 2a/2b theo S4): **2a** `ConversionQueueView` thành inline panel trong main window, panel đọc `isRunning`/`items` trực tiếp (không đi qua `isPresented` — O4), giữ thẻ đơn khi chỉ có 1 file; **2b** grid nhiều thẻ đọc từ `queue.items`, khi `ConversionQueue.shared.isRunning` thì `UserModeView` ẩn thẻ đơn/CTA và hiện grid (nhánh queue-running rõ ràng — O3), view layer only, `ConverterViewModel` không đổi. Giới hạn rõ: **một lô tại một điểm** — không thả thêm file khi queue đang chạy (O5); queue vẫn chạy **tuần tự** từng mục (`CLILease` là single owner của engine slot — O6, sửa cả wording acceptance). Files Phase 2: `Sources/UserModeView.swift`, `Sources/App.swift` (điểm present sheet ở `App.swift:637-640`), `Sources/Features/Main/MainCards.swift`, `Sources/Features/Shared/ConversionQueueView.swift`.
- **Phase 3 — phản biện + document**: Mistral delegate viết `review.md` (phản biện plan) trong thư mục plan này, viết/cập nhật `docs/features/command-palette.md`, `docs/features/batch-convert.md`, `docs/user-guide/convert-extension.md` + `docs/features/README.md` theo đúng quy ước bộ doc.

### Không làm

- Không sửa `Theme` tokens / `Components` hiện có (nếu cần thì additive như `Tokens.swift` đã làm).
- Không đổi engine, không đổi luồng ký (Resign/Health) ngoài phần hiển thị.
- Không redesign agent mode — screen mới phải có ở cả 2 mode.
- Không publish trong đợt này; bản **2.0.20 publish riêng** (pipeline đã sẵn sàng, chờ lệnh).
- Không nhắc tên đối thủ (Viaduct) trong artifact ship.

## Phases

| Phase | Nội dung | Files chính | Validation |
|---|---|---|---|
| 0 | Mockup PNG (bổ sung state cửa sổ min-size 760×600 với 2+ thẻ grid — O7) | `plans/261125-2356-v30-workspace-command-palette/design/` | review board xem được bằng tay |
| 1 | Command palette ⌘K — **xong** (769 test xanh) | `Sources/Features/CommandPalette/`, `Sources/Core/CommandRegistry.swift`, `Sources/Features/Health/BulkActions.swift`, `Tests/CommandPaletteTests.swift` | `bash scripts/test.sh`, `gen-copy.py --check` (478 keys) |
| 2a | Multi-drop workspace — hàng đợi thành panel inline trong cửa sổ chính — **xong** (`isPresented` xoá, `isPanelVisible` dẫn xuất, sheet gỡ khỏi `App.swift`) | `Sources/UserModeView.swift`, `Sources/Features/Shared/ConversionQueue.swift`, `Sources/Features/Shared/ConversionQueueView.swift`, `Sources/App.swift`, `Tests/ConversionQueuePanelTests.swift` | `bash scripts/test.sh` xanh (775 test), `gen-copy.py --check` (478 keys) |
| 2b | Multi-drop workspace — grid nhiều thẻ khi lô đang chạy, panel kết quả khi lô xong — **xong** (`WorkspaceGrid`, `showsWorkspaceGrid`) | `Sources/Features/Main/WorkspaceGrid.swift`, `Sources/Features/Shared/ConversionQueue.swift`, `Sources/Features/Shared/ConversionQueueView.swift`, `Sources/UserModeView.swift`, `Tests/WorkspaceGridTests.swift` | `bash scripts/test.sh` xanh (782 test), `gen-copy.py --check` (481 keys) |
| 3 | Review + docs | `review.md`, `docs/features/`, `docs/user-guide/`, `docs/features/README.md` | link hợp lệ, mục kiểm chứng bằng lệnh chạy được |

## Dependencies

- Bản 2.0.20 (off-pool threads, probe timeout, locale test) nên publish **trước** Phase 2 để các fix "chết luồng khi resign đồng loạt" có sẵn dưới nền.
- Không phụ thuộc engine.

## Acceptance criteria

- [x] Kéo nhiều file vào main window → grid card từng extension, hàng đợi hiển thị inline trong cửa sổ chính (không modal sheet), các mục vẫn chạy **tuần tự** từng cái (O6). — Phase 2a (panel inline) + 2b (lưới thẻ khi lô chạy, panel kết quả khi lô xong), xem `reports/phase2a-deepseek-20261126.md` và `reports/phase2b-deepseek-20261126.md`.
- [x] ⌘K mở palette, gõ lọc được lệnh, chạy lệnh được, deep-link đúng trang Settings. — Phase 1 đã ship (`Tests/CommandPaletteTests.swift` 7 test, suite xanh); checkbox tick lại khi dọn plan.
- [ ] Cả 2 mode (standard/agent), light/dark, Reduce Motion, VoiceOver đều hoạt động. — phần workspace mới dùng `ModeCopy`, token `Theme.*`, `Theme.Motion.pick` và `Announcer` theo pattern sẵn có, nhưng **chưa được soi bằng mắt** trên cả 4 tổ hợp; còn là kiểm tay khi user mở app (F3/F5 của QC 2a: Esc khi sheet khác mở, layout min-size 760×600).
- [x] `bash scripts/test.sh` xanh (782 test, 0 lỗi — PM tự chạy lại ở HEAD), `python3 -I scripts/gen-copy.py --check` pass (481 keys).
- [x] Mockup PNG trong `design/` khớp implementation (sai khác nhỏ có ghi chú). — sai khác đã ghi ở hai báo cáo Phase 2 (không có console log, không có nút riêng trên từng thẻ, header lô nằm trong card thay vì thanh Workspace riêng); mockup min-size 760×600 với 2+ thẻ (O7) đang được render bổ sung vào `design/` (06/07-*).
- [x] `docs/features/` + `docs/user-guide/` cập nhật đúng format, có mục kiểm chứng bằng lệnh (`docs/features/batch-convert.md`, `docs/user-guide/convert-extension.md`, `docs/features/README.md`, `docs/features/command-palette.md`).

## Risks

- Đổi luồng main window có thể chạm converter pipeline → giữ `ConverterViewModel` là single source of truth, chỉ đổi view layer; mỗi phase một commit để rollback dễ.
- Regression resign đồng loạt → Phase 2 phải đi sau khi 2.0.20 có các fix off-pool.
- Hai delegate cùng viết vào `plans/` và `docs/` song song → phân chia file rõ ràng (Gemini chỉ đụng `design/`, Mistral chỉ đụng `review.md` + `docs/`).

## Rollback

Mỗi phase một commit riêng (conventional commits); rollback bằng `git revert` commit tương ứng. Nếu workspace nhiều extension rủi ro quá, có thể feature-flag sau palette.
