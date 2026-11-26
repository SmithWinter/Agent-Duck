---
title: "Gỡ bỏ Command Palette (⌘K) khỏi app — người dùng thấy thừa thãi"
status: planned 2026-11-26 — vá trên main local (HEAD fee28db, chưa publish gì thêm sau v3.0.0); KHÔNG publish trong đợt này (user chỉ đạo: sửa trước, không release)
created: 2026-11-26
---

## Outcome (user requirement, nguyên văn)

> "Với bỏ phần command palette đi, tôi thấy thừa thãi quá" + "Không cần publish, sửa được trước đã" + "Nhớ lấy dữ liệu thật trong app production để kiểm chứng"

Gỡ toàn bộ tính năng Command Palette (⌘K) khỏi app: UI palette, registry, phím tắt, menu item, copy keys, What's New item, docs và tests liên quan. Mọi tác vụ của palette đều đã có sẵn ở chỗ khác (menu bar, nút trong Settings, main window) nên không mất khả năng nào.

## Kiểm chứng bằng dữ liệu thật production (đã làm 2026-11-26, trước khi gỡ)

- Production app chạy bản 3.0.0 tại `/Applications/Agent Duck.app`; data thật ở `~/Library/Application Support/Vibeduck/` (`history.json` 8 records).
- `defaults read com.smithwinter.vibeduck` → **không có key nào của palette** (palette chỉ in-memory), nên gỡ palette không đụng dữ liệu đã lưu của người dùng.
- history thật gồm 6 app converted (`com.vibeduck.*`/`com.viaduct.*` trong `~/Applications` và `/Applications`: VozNext, Better Lyrics, Mua Thông Minh, OpenArticle, Hackertab, J2TEAM) và 2 record trỏ vào app native App Store (`/Applications/2FAS - Two Factor Authentication.app` = `com.twofas.org.browser`, `/Applications/Downsize.pics.app` = `com.a2ra-ms.downsizepicsmac`) — đây là dữ liệu thật xác nhận bản vá native-vs-converted (rule `ExtensionOrigin.of` phân loại đúng cả 8).

## Scout 2026-11-26 (toàn bộ chỗ dính palette)

- `Sources/Features/CommandPalette/CommandPalette.swift` — toàn bộ UI palette (xOOK).
- `Sources/Core/CommandRegistry.swift` — registry chỉ dùng cho palette (grep: chỉ CommandPalette.swift + CommandPaletteTests.swift tham chiếu; menu bar KHÔNG dùng).
- `Sources/App.swift:523-530` — menu item mở palette với `.keyboardShortcut("k")` (⌘K); `App.swift:624-651` — `@ObservedObject palette` + `.sheet` present `CommandPaletteView`.
- `Tests/CommandPaletteTests.swift` — cả file test của palette.
- Copy: `Resources/Localization/copy/copy-sheets.json` có 5 key `palette.*` (hint, menu.open, no_results, placeholder, title — mỗi key 2 mode × en/vi); `copy-whatsnew.json` có `whatsnew.item3.*` (title/desc, 2 mode × en/vi) là item ⌘K trong What's New. `Sources/Features/Intro/WhatsNewView.swift` có IntroItem thứ 3 (icon `command.square.fill`) — xoá còn 2 item.
- Comment nhắc palette: `Sources/SettingsView.swift:47`, `Sources/Features/Health/BulkActions.swift:4`, `Sources/Design/Contrast.swift:4`, `Tests/ContrastTests.swift:4,139` (ContrastTests có thể có token riêng cho palette — xem và dọn).
- Docs: `docs/features/command-palette.md` (xoá file), `docs/features/README.md:50` (bỏ dòng index) + `:90` (bỏ khỏi verification ls), `docs/features/intro.md:36`, `docs/features/batch-convert.md:86-88`, `docs/user-guide/convert-extension.md:25-28,147,218`, `docs/features/shortcuts.md` (nếu có hàng ⌘K). Giữ nguyên thư mục plan `plans/261125-2356-...` (là record lịch sử).
- Changelogs (4 file `CHANGELOG*.md`): mục 3.0.0 đang nhắc palette — **KHÔNG sửa** (3.0.0 đã publish, đó là lịch sử thật); khi PM bump version lần sau sẽ thêm mục mới ghi rõ "đã gỡ command palette". `ChangelogBundleTests` không đổi.
- `project.yml` không liệt kê riêng CommandPalette (glob) — nhưng sau khi xoá file phải chạy `/opt/homebrew/bin/xcodegen generate`.

## Phạm vi

### Làm
1. Xoá `Sources/Features/CommandPalette/`, `Sources/Core/CommandRegistry.swift`, `Tests/CommandPaletteTests.swift`; gỡ menu item ⌘K + `.sheet` palette + `@ObservedObject` trong `App.swift`; dọn các comment nhắc palette ở 4 file trên. Chạy `/opt/homebrew/bin/xcodegen generate`.
2. Xoá key `palette.*` (copy-sheets.json) và `whatsnew.item3.*` (copy-whatsnew.json) cả en/vi/2 mode; xoá IntroItem thứ 3 trong `WhatsNewView.swift`; chạy `python3 -I scripts/gen-copy.py` rồi `--check` phải xanh; cập nhật số key trong các verification block của docs (hiện 479).
3. Dọn docs như trên; xoá `docs/features/command-palette.md`.
4. Tests: xoá CommandPaletteTests; sửa mọi test còn tham chiếu palette/CommandRegistry (grep Tests/). Thêm/sửa test nếu có test đếm whatsnew item (grep `whatsnew` Tests/ — LocalizationParityTests tự chạy theo gen-copy).
5. Verify: `bash scripts/test.sh` — app production đang chạy (`/Applications/Agent Duck.app`) nên phải truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` như một **argument** của xcodebuild (xem AGENTS.md), hoặc chạy `xcodebuild test ... PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` trực tiếp; cộng `bash scripts/test-appcast-insert.sh`, `bash scripts/test-release-dry-run.sh`, `python3 -I scripts/gen-copy.py --check`.
6. Kiểm chứng dữ liệu thật: đọc lại `~/Library/Application Support/Vibeduck/history.json` và `defaults read com.smithwinter.vibeduck` — xác nhận không có gì phụ thuộc palette; chạy lại phân loại thật (bundle id + appex) cho 8 installedPath trong history để khẳng định bản native-vs-converted vẫn đúng (6 converted, 2 native).

### Không làm
- KHÔNG publish, KHÔNG bump version, KHÔNG push, KHÔNG sửa changelog 3.0.0, KHÔNG xoá thư mục plan lịch sử.
- Không đụng menu bar, Settings, BulkActions behavior — chỉ gỡ palette và comment.
- Không xoá key copy nào ngoài `palette.*` và `whatsnew.item3.*`.

## Rủi ro / lưu ý
- Sau khi xoá key, mọi chỗ `copy("palette...")`/`T("palette...")` phải hết — grep lại để chắc; gen-copy --check + LocalizationParityTests sẽ bắt sót.
- WhatsNewView stagger index derive từ items.count (đã làm ở 3.0) nên còn 2 item không lệch animation — kiểm tra test có assert số item không.
- App đang chạy bản 3.0.0 production — test phải dùng testhost override, nếu không sẽ fail vì bundle id trùng.
