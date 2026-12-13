---
title: "Wow motion — chuỗi animation thả → chạy → thành công cho Agent Duck"
status: ALL DONE — phase 1 (ef20c80 + f8202f0): #3 confetti, #1 bouncy entrance; phase 2 (this commit): #2 comet at PercentLoader leading edge (duck-swim descoped — DuckScene already has its own motion), #4 red seal stamp on FailedCard, #5 position-delayed cascade on QueueCard status, #6 aurora blobs in AmbientBackground; 870 app tests green
created: 2026-11-30
---

## Outcome

Làm app "sống" hơn ở 6 khoảnh khắc, nhưng vẫn bám design system hiện có
(`Theme.Motion` + `pick(_:reduceMotion:)`, helper `Pulse/Squash/Shake/RouteRun` ở
`Sources/Features/Animation/Motion.swift`):

| # | Khoảnh khắc | Hiệu ứng | Files | Phase |
|---|---|---|---|---|
| 1 | Drop file hợp lệ | Drop zone squash (đã có) + card mới vào bằng spring overshoot `bouncy` thay vì scale phẳng | `UserModeView.swift`, `MainCards.swift` | 1 |
| 2 | Đang convert | Comet (đốm sáng) bám mép trước của thanh progress; duck bơi theo tiến trình đã có sẵn ở DuckScene nên không làm thêm | `Design/Components.swift` (PercentLoader) | 2 |
| 3 | Delivered | Confetti burst một lần (~40 mảnh, GPU-only) + halo/check đang có; agent mode giữ stamp CLASSIFIED | `MainCards.swift` + mới `Features/Animation/ConfettiBurst.swift` | 1 |
| 4 | Rejected/Failed | Shake (đã có `failShake`) + stamp đỏ đập xuống bằng `durationStamp` | `MainCards.swift`, `UserModeView.swift` | 2 |
| 5 | Xong cả lô batch | Sóng domino: thẻ lật sang delivered theo delay = index | `WorkspaceGrid.swift` | 2 |
| 6 | Nền cửa sổ chính | Aurora gradient 2 blob trôi cực chậm trên nền dark (`AmbientBackground` hiện chỉ là màu phẳng) | `Theme.swift` (`AmbientBackground`) | 2 |

## Ràng buộc

- Chỉ animatable transform/opacity (GPU); confetti là ~40 view một lần, không liên tục.
- Reduce Motion: mọi hiệu ứng động tắt qua `pick(..., reduceMotion:)` hoặc skip; entrance giữ fade.
- Không loop vô hạn trừ aurora (rất chậm, và tắt hẳn khi Reduce Motion).
- Không che nội dung/nút; burst/stamp không chặn hit-testing.
- Clean-room: không nhắc tên đối thủ, không identifier `__viaduct*`.
- File mới vào đúng tầng (`Sources/Features/Animation/`), thêm xong chạy `xcodegen generate`.
- Test: `bash scripts/test.sh` xanh, `gen-copy.py --check` (không thêm copy key mới ở phase này), có test mép render với `accessibilityReduceMotion = true` nếu có view mới.

## Validation mỗi phase

- `bash scripts/test.sh` all green; `python3 -I scripts/gen-copy.py --check`.
- Soi tay nhanh bằng mắt: một conversion thật từ drop tới delivered.
