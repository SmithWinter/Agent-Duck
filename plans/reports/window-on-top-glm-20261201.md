# QC report — window on-top activation fix (GLM 5.3, 2026-12-01)

Audit commit local `b3bfedc` ("fix(menubar): bring the main window on top when opened from outside the app", cha là `6577880`), read-only. Nguồn đối chiếu: full diff của commit, ActivationPolicy.swift, SettingsWindowController.swift, App.swift, StatusItemController.swift, IntroView.swift, WhatsNewView.swift, DiagnosticsExport.swift, StatsExport.swift, ActivationPolicyTests.swift, MainWindowTests.swift, report của executor `window-on-top-deepseek-20261201.md` và plan `plans/261201-0000-window-on-top-activation/plan.md`.

## Chấm từng thay đổi

### 1. Presentation hold trong ActivationPolicy — ĐÚNG

- Deadline 3s hợp lý (window-server round trip < 1s). Hold có lối thoát hai chiều: nhả khi landed (app active + có window đếm được, ActivationPolicy.swift:60-62) và nhả khi hết deadline (ActivationPolicy.swift:63) — không kẹt `.regular` vĩnh viễn, điều kiện sinh tồn của status menu trên Space full-screen.
- Không leak: `asyncAfter` trong `beginPresentation` (ActivationPolicy.swift:89) là closure one-shot; gọi nhiều lần chỉ stack các refresh one-shot tạm thời, không timer, không retain cycle.
- Không còn race sót: `beginPresentation` set `presentationDeadline` đồng bộ trước khi `openWindow`/`makeKeyAndOrderFront` chạy; mọi `refresh()` do `didBecomeKey`/`didBecomeActive` post ra đều qua `DispatchQueue.main.async` nên chạy sau, lúc đó đã thấy hold. Thứ tự trong `present()` (hold → order front → activate, ActivationPolicy.swift:97-100) đúng. Thứ tự activate-then-order-front trong block async của `MainWindow.show` (SettingsWindowController.swift:99-113) đúng: cùng một pass, không còn activate trong lúc menu đang tracking.
- Bảng chân trị mới được test đầy đủ, kể cả đúng trạng thái race (presenting=true, isActive=false, window chưa visible → `.regular`, ActivationPolicyTests.swift:75-80).

### 2. `applicationShouldHandleReopen` trả false + tự show — ĐÚNG, một edge case sót (F1)

Luồng chính đúng: không window → trả `true` cho hệ thống reopen (có hold che); có window (kể cả window scene còn giữ sau khi user đóng — `mainWindow(among:)` fallback `candidates.first`, SettingsWindowController.swift:143-146) → `MainWindow.show()` order front nó. Test `testPrefersTheVisibleWindowWhenTheSceneKeepsAClosedOne` cover đúng (MainWindowTests.swift:26-35).

### 3. TestHost guard

- `beginPresentation` có guard (ActivationPolicy.swift:86); `refresh` guard sẵn có. `present()` gọi `makeKeyAndOrderFront` + `NSApp.activate` không guard nhưng giống hệt code cũ ở chính các `showWindow` override đó — không mở exposure mới, và không test nào gọi các `showWindow` này (đã grep Tests).
- `applicationShouldHandleReopen` không guard TestHost, nhưng reopen event không bao giờ tới trong XCTest host; nếu có: `beginPresentation` no-op, `mainWindow()` nil trong host → trả `true`. An toàn trên thực tế.

### 4. Clean-room, tầng, contract, localization

- Diff không chứa tham chiếu đối thủ nào. Các chỗ `viaduct` còn trong Sources đều có sẵn từ trước, không được commit này đụng.
- Không đụng `Engine/`, không file nguồn mới (9 file sửa, 0 file thêm), không thêm localization key.
- `ActivationPolicy.policy(for:isActive:)` đổi chữ ký nhưng là enum internal, mọi caller đã cập nhật — không phải public contract. StatusItemController không nằm trong diff → hành vi click icon menu bar (không activate app) không đổi.

### 5. Rà các đường show window "tương tự"

| Đường | Trạng thái |
|---|---|
| Status menu → Mở Agent Duck / Convert / Import | covered |
| Dock/Finder/Spotlight reopen | covered (F1: edge case app đang hidden) |
| Notification click (NotificationRouter, App.swift:603-622) | covered qua `MainWindow.show` / `HealthNotifications.openSettings` |
| `vibeduck://` | show covered; dialog giữ nguyên (xem F2/risks) |
| `HealthNotifications.openSettings` (ExtensionHealthMonitor.swift:292) | covered qua `SettingsWindowController.show` → `present` |
| Export diagnostics/stats | covered bằng `beginPresentation` |
| `UndoRemovalWindow` | đúng khi giữ nguyên: panel non-activating, `.floating`, TestHost guard |
| `AgentModeCoordinator` overlay | đúng khi giữ nguyên: panel attach vào window của chính app |
| `checkForUpdates`, `Updater.showDevBuildNotice`, `ExternalRequestDialog.ask` | giữ nguyên, out-of-scope — cùng class rủi ro còn lại, không phải regression |

## Findings

- **F1 (major, reachability thấp)** — App.swift:149-155: trả `false` khiến AppKit bỏ default handling, mà default handling (trả `true`) là thứ unhide app. Đường mới không gọi `NSApp.unhide` ở đâu, và `NSApp.activate` không unhide app hidden. Kịch bản: user Cmd+H app → policy về `.accessory` (mất Dock icon) → relaunch từ Finder/Spotlight → `mainWindow()` trả về window scene đang giữ (isVisible false khi hidden, fallback `candidates.first`) → `show()` chỉ order front window của app vẫn hidden → không có gì hiện lên. Trước đây path này worked. Fix nhỏ cho PM: thêm `guard !NSApp.isHidden else { return true }` ngay sau `beginPresentation()`. **ĐÃ được PM fix.**
- **F2 (minor)** — ActivationPolicy.swift:97-100 + StatusItemController.swift:241/245: `activate` trong `present()` vẫn chạy đồng bộ trong action của status menu cho Settings/Briefing/What's New — root cause 2 fix chỉ áp cho MainWindow; không regression, follow-up nhỏ. **ĐÃ được PM fix** (order-front + activate dời sang pass async trong `present()`).
- **F3 (info)** — thứ tự `present()` vs block async của MainWindow không nhất quán; cả hai đều hợp lệ cho app inactive. Thuần thẩm mỹ.
- **F4 (info)** — hold hết 3s giữa `runModal` của save panel: an toàn trong mọi đường gọi thực tế (Help menu, app đang active + có window). Code cũ còn tệ hơn (set `.regular` trần, có thể kẹt `.regular` tại login-launch); deadline mới fix luôn potential stale state đó. Net: cải thiện.
- **F5 (info)** — tham số `flag` của `applicationShouldHandleReopen` giờ không dùng. Thuần thẩm mỹ.
- Không finding nào về clean-room, tầng, localization, public contract, hay hành vi menu bar.

## Rulings trên objections của executor

- **Objection 1 (test.sh không chạy nguyên khối): CHẤP NHẬN.** PM chạy lại full gate nguyên khối sau QC — `bash scripts/test.sh` → all green, 884 tests 0 failure.
- **Objection 2 (3s là kinh nghiệm): CHẤP NHẬN.** Biên an toàn hợp lý so với round trip thực tế (<1s). Rủi ro lý thuyết presentation >3s chỉ theo dõi.
- **Objection 3 (chưa có e2e GUI): CHẤP NHẬN, ĐIỀU KIỆN.** Bắt buộc thao tác tay trước publish: (a) ở app khác → status menu → "Mở Agent Duck" → window lên front + key; (b) đóng window → double-click Dock → window trở lại; (c) sau một presentation, status menu vẫn mở được trên full-screen Space của app khác; (d) Cmd+H → relaunch từ Finder → app phải unhide (sau khi fix F1).

## Remaining risks

- F2 (đã fix cùng đợt với F1): Settings/Briefing/What's New mở từ status menu khi ở app khác — cần xác nhận tay.
- Presentation kéo dài hơn 3s có thể tái hiện race (lý thuyết, máy rất yếu).
- `ExternalRequestDialog.ask`, `Updater.showDevBuildNotice`, `StatusItemController.checkForUpdates` vẫn `NSApp.activate` + modal alert từ trạng thái `.accessory` inactive — cùng class triệu chứng, ngoài phạm vi bug này.
- Phần stateful của hold (`refresh`/`beginPresentation`/`present`) không test được trong test host (guard by design); chỉ bảng chân trị pure được test — phần còn lại trông vào thao tác tay.

```text
Status: DONE_WITH_CONCERNS
VERDICT: SHIP
FINDINGS: F1 (major, App.swift:149-155) reopen khi app hidden không unhide — PM tự fix (guard !NSApp.isHidden else return true). F2 (minor) activate đồng bộ trong present() từ status-menu action — PM tự fix (dời sang pass async). F3/F5 info: thứ tự không nhất quán, tham số flag không dùng. F4 info: hold giữa runModal an toàn; deadline còn fix stale .regular code cũ. Không finding về clean-room/tầng/localization/contract/menu-bar.
RULINGS: Objection 1 chấp nhận (PM đã chạy lại full gate: all green, 884/0). Objection 2 chấp nhận (3s là biên an toàn hợp lý). Objection 3 chấp nhận kèm điều kiện 4 thao tác tay trước publish.
REMAINING_RISKS: presentation >3s tái hiện race (lý thuyết); ba đường alert modal cùng class rủi ro, ngoài phạm vi; phần stateful của hold không cover bằng unit test.
```
