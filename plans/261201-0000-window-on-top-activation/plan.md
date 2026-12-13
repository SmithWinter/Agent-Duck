---
title: "Window không on-top khi bấm Mở Agent Duck (Menu bar) hoặc double-click Dock icon"
status: DONE — 2 vòng review: b939500 (fix chính) + cb6287b (PM fix F1/F2 của QC v1) + c73e8d6/eb71c6b (vòng 2 phát hiện hold thừa khi app đã active) + QC v1/v2 đều SHIP; PM full gate all green 885/0; chưa push, cần 5 thao tác tay GUI trước publish
created: 2026-12-01
---

## Outcome

Bấm "Mở Agent Duck" trong menu bar (StatusItemController → `MainWindow.show()`) hoặc
bấm đúp icon trên Dock (`applicationShouldHandleReopen`) phải đưa cửa sổ chính lên
front + key và activate app, bất kể app đang `.accessory` và đang inactive. Rà soát
các đường show window tương tự và sửa cùng một root cause.

## Hypothesis (để executor chứng minh, không tin mù)

`ActivationPolicy.refresh()` set `.accessory` khi `!NSApp.isActive || không có window
visible hợp lệ`. Các đường show window set `.regular` + `NSApp.activate` rồi async
`makeKeyAndOrderFront`. Race: `didBecomeKey`/`didBecomeActive` → async `refresh()` chạy
trong khi activation còn đang ở window server (`isActive` vẫn false, hoặc window chưa
visible) → policy bị flip ngược `.accessory` → activation bị hủy → window không lên top.

## Files chính

- `Sources/Features/Shared/ActivationPolicy.swift` (nghi ngờ root cause)
- `Sources/SettingsWindowController.swift` (`MainWindow.show(using:)`)
- `Sources/Features/Shared/StatusItemController.swift` (menu actions)
- `Sources/App.swift` (`applicationShouldHandleReopen`, NotificationRouter, commands)
- `Sources/Features/Intro/IntroView.swift`, `WhatsNewView.swift` (cùng pattern show window)
- Tests: `Tests/ActivationPolicyTests.swift`, `Tests/MainWindowTests.swift`

## Ràng buộc

- Đọc `AGENTS.md` ở repo root trước khi sửa. Clean-room: không nhắc tên đối thủ.
- File mới vào đúng tầng; singleton mới phải có `init` injectable.
- Test gate: `bash scripts/test.sh` xanh. Commit conventional, không có AI reference,
  commit LOCAL, không push.
- Báo cáo kết thúc theo format: Status / FINDINGS / TESTS / OBJECTIONS.

## Validation

- `bash scripts/test.sh` all green (có test mới cho hành vi mới của ActivationPolicy/MainWindow).
- Executor tự kiểm tra logic các entry point: menu bar, Dock double-click, ⌘O, notification click.
