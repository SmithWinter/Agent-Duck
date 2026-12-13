# Báo cáo QC vòng 2 — fix window-on-top (GLM 5.3, 2026-12-01)

Phạm vi: toàn bộ `git diff 7e4341f..HEAD` — b939500, 2165043, cb6287b, c2a3a0f, và vòng 2: c73e8d6, eb71c6b, d307a7a. Read-only (chỉ git diff/show, grep, đọc file).

## 1. Audit riêng fix mới c73e8d6

### 1.1. `needsHold(for:isActive:)` là điều kiện ngược của release rule — CÓ, chứng minh được

- Release rule trong `refresh()` (ActivationPolicy.swift:57): nhả hold khi `presentationInFlight && isActive && hasWindow(in:)`.
- `needsHold` (ActivationPolicy.swift:105-109) = `policy(presenting: false) == .accessory` = `!(isActive && hasWindow)`.

Hai biểu thức là điều kiện ngược nhau chính xác (cùng luật `policy()`, không thể lệch khi `countsAsWindow` đổi sau này). Hệ quả: hold chỉ được nhận khi state hiện tại chưa thỏa điều kiện nhả; khi state đã "landed" thì không nhận hold → không thể có hold treo không đường nhả.

### 1.2. Kịch bản app inactive + window visible (notification click)

`isActive=false`, `hasWindow=true` → `policy(presenting:false)` = `.accessory` → `needsHold` = **true** → hold được nhận. Mọi state đọc ra `.accessory` (kể cả inactive-có-window) đều lấy hold; nhánh không-hold duy nhất là `active && hasWindow` — chính là trạng thái đích. Không có counter-example trong luồng notification click.

### 1.3. Overlapping presentations

Timer của presentation cũ fire giữa presentation mới: `refresh()` chỉ xoá deadline khi `isActive && hasWindow` — đúng trạng thái không cần hold nữa. Case còn sót: T1 landed, T2 bắt đầu, window của T1 close trước khi window của T2 lên → T2 mất lưới trong phần còn lại; race cực hẹp, hệ quả cosmetic, hành vi trùng pre-fix. Xem ruling mục 4.

### 1.4. Test mới (ActivationPolicyTests.swift:70-96)

Cover đủ 5 nhánh `needsHold`, kể cả status-item window (`level == .statusBar` + active) vẫn phải lấy hold (đường status-menu thật không bị tắt hold). Các nhánh `presenting:true/false` đều có assertion. Không thiếu nhánh.

### 1.5. docs/features/shared.md sau eb71c6b — đối chiếu code thật

Khớp ở mọi line-ref và con số: `enum :23`, `start() :34`, `beginPresentation() :85`, `needsHold :105`, `policy :142`, file 160 dòng, `presentationHold = 3` (dòng 27), `ActivationPolicyTests` 8 test. Drift pre-existing không do diff này: App.swift line-refs (thực 244/248/251, kèm thiếu dấu `:` ở "Sources/App.swift231"), ExtensionRecoveryTests ghi 22 (thực 33), ExtensionListFilterTests ghi 7 (thực 13).

## 2. Re-audit vòng 1

- Reopen guard ordering (App.swift:146-161): đúng — `beginPresentation()` trước mọi guard; hidden → `true` (đường unhide), không window → `true`, có window → `MainWindow.show()` + `false`.
- `present()` async (ActivationPolicy.swift:118-124) và `MainWindow.show` defer activate (SettingsWindowController.swift:101-104): đúng.
- TestHost guards: `refresh` (:56), `beginPresentation` (:86) đều guard; `present()` không guard nhưng hành vi giống pre-diff, không test nào gọi (grep xác nhận).
- Menu-bar click path không đổi (StatusItemController không nằm trong diff; không đường nào set `.regular` chỉ từ việc mở menu).
- Clean-room đạt: diff không chứa `viaduct`/`__viaduct`/`~/.viaduct` (các hit ở plans/reports và identifier legacy pre-existing không bị đụng).
- Phạm vi: không đụng `Engine/`, không key localization mới, không file mới ở gốc Sources/, `policy(for:)` đổi chữ ký nhưng internal, mọi caller đã cập nhật; `setActivationPolicy` giờ chỉ còn trong ActivationPolicy.swift — không còn caller trần.

## 3. Tìm defect mới — không có blocker/major mới

Đã kiểm tra thêm: `asyncAfter` closure không capture state stale; timer fire sau khi deadline bị xoá là no-op; `setPolicy` idempotent; `mainWindow(among:)` prefer visible window khớp test; nhánh reopen `mainWindow()==nil` với `openWindow==nil` đi `reopen()` đúng; `MainActor.assumeIsolated` trên main queue hợp lệ.

## 4. Rulings trên open items của executor vòng 2

1. **GUI evidence** — chấp nhận làm điều kiện pre-publish: 5 thao tác tay (4 của QC vòng 1 + 1 cho F1: rời app trong 3s sau bring-to-front từ trong app → status menu vẫn mở trên full-screen Space, không Dock icon khi inactive). Không phải blocker code.
2. **884 → 885 test** — chấp nhận: +1 test mới, không drop test cũ.
3. **F2 deadline dùng chung** — KHÔNG cần generation counter: timer cũ chỉ xoá deadline sớm khi state đã tự đọc `.regular`; rủi ro còn lại là race close cực hẹp, hệ quả cosmetic, trùng pre-fix. Ghi residual risk.
4. **F3 ba đường activate không hold** — tách commit riêng sau đợt này. Lưu ý: `ExternalRequestDialog.ask` (ExternalRequestDialog.swift:24) thực tế đã được hold của `MainWindow.show()` che trong cả hai flow vibeduck:// (App.swift:296, 319); còn lại `StatusItemController.swift:250` (checkForUpdates) và `Updater.swift:152` (showDevBuildNotice) là pre-existing same-class risk, không phải regression — đề xuất issue riêng sau khi ship.
5. **F9 docs drift pre-existing** — để commit docs riêng; gộp cả App.swift line-refs, 2 bộ test count và dấu `:` thiếu.

## 5. Kết luận

Fix chính (hold + deadline) và fix vòng 2 (needsHold guard) là một khối nhất quán: guard lấy đúng luật mà release áp dụng, nên không thể có hold mà không có đường nhả, và không có presentation thật nào mất lưới bảo vệ. Không blocker/major mới trong toàn bộ `7e4341f..HEAD`.

```text
Status: DONE_WITH_CONCERNS
VERDICT: SHIP
FINDINGS: (info) needsHold ↔ release-rule bù trừ chính xác (ActivationPolicy.swift:57-60, 105-109). (info) test mới cover đủ 5 nhánh kể cả status-item window. (info) docs khớp code sau eb71c6b. (minor) docs drift pre-existing ngoài phạm vi (App.swift line-refs, 2 test count, thiếu dấu ':'). Không blocker/major mới.
RULINGS: GUI evidence = điều kiện pre-publish (5 thao tác tay). 884→885 do test mới. F2 không cần generation counter. F3 tách commit riêng sau ship (ExternalRequestDialog đã được hold che; còn 2 đường pre-existing). F9 để commit docs riêng.
REMAINING_RISKS: thiếu bằng chứng GUI cho stateful hold; race overlap cực hẹp (cosmetic, trùng pre-fix); 2 đường NSApp.activate không hold pre-existing (StatusItemController.swift:250, Updater.swift:152); docs drift pre-existing.
```
