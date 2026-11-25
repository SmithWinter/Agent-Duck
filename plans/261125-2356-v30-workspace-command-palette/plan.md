---
title: "Vibeduck 3.0 — Multi-drop workspace + Command Palette (nâng UI/UX major trên nền design system hiện có)"
status: planning
created: 2026-11-25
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
- **Phase 1 — Command Palette**: thư mục mới `Sources/Features/CommandPalette/`; danh sách lệnh từ các action hiện có (convert, resign-all, fix-all, mở log, health check, mở từng trang Settings qua `SettingsNavigation`); gõ để lọc; hỗ trợ VoiceOver + Reduce Motion; phím tắt ⌘K.
- **Phase 2 — Multi-drop workspace**: `UserModeView` nhận nhiều input; `MainCards` thành grid theo từng extension; `ConversionQueueView` thành inline panel trong main window; khi chỉ có 1 file thì giữ nguyên flow single-drop hiện tại.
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
| 0 | Mockup PNG | `plans/261125-2356-v30-workspace-command-palette/design/` | review board xem được bằng tay |
| 1 | Command palette ⌘K | `Sources/Features/CommandPalette/`, `Tests/CommandPaletteTests.swift` | `bash scripts/test.sh`, `gen-copy.py --check` |
| 2 | Multi-drop workspace | `Sources/UserModeView.swift`, `Sources/Features/Main/MainCards.swift`, `Sources/Features/Shared/ConversionQueueView.swift`, `Sources/ConverterViewModel.swift` | `bash scripts/test.sh` giữ xanh, không regression resign đồng loạt |
| 3 | Review + docs | `review.md`, `docs/features/`, `docs/user-guide/`, `docs/features/README.md` | link hợp lệ, mục kiểm chứng bằng lệnh chạy được |

## Dependencies

- Bản 2.0.20 (off-pool threads, probe timeout, locale test) nên publish **trước** Phase 2 để các fix "chết luồng khi resign đồng loạt" có sẵn dưới nền.
- Không phụ thuộc engine.

## Acceptance criteria

- [ ] Kéo nhiều file vào main window → grid card từng extension, convert song song với queue inline (không modal sheet).
- [ ] ⌘K mở palette, gõ lọc được lệnh, chạy lệnh được, deep-link đúng trang Settings.
- [ ] Cả 2 mode (standard/agent), light/dark, Reduce Motion, VoiceOver đều hoạt động.
- [ ] `bash scripts/test.sh` xanh (762+ test), `python3 -I scripts/gen-copy.py --check` pass.
- [ ] Mockup PNG trong `design/` khớp implementation (sai khác nhỏ có ghi chú).
- [ ] `docs/features/` + `docs/user-guide/` cập nhật đúng format, có mục kiểm chứng bằng lệnh.

## Risks

- Đổi luồng main window có thể chạm converter pipeline → giữ `ConverterViewModel` là single source of truth, chỉ đổi view layer; mỗi phase một commit để rollback dễ.
- Regression resign đồng loạt → Phase 2 phải đi sau khi 2.0.20 có các fix off-pool.
- Hai delegate cùng viết vào `plans/` và `docs/` song song → phân chia file rõ ràng (Gemini chỉ đụng `design/`, Mistral chỉ đụng `review.md` + `docs/`).

## Rollback

Mỗi phase một commit riêng (conventional commits); rollback bằng `git revert` commit tương ứng. Nếu workspace nhiều extension rủi ro quá, có thể feature-flag sau palette.
