# Developer — Phase F (check update) implementation

- Ngày: 2026-12-14 22:26 (Asia/Saigon)
- Vai trò: Developer — implement, viết test, chạy test hẹp, commit **local, không push**.
- Nguồn đối chiếu: [plan.md](../261214-2002-agent-duck-animation/plan.md) mục "Phase F — Kiểm tra cập nhật", [designer brief wave 15](designer-261214-1605-wave15-brief.md) (đoạn phương án an toàn cho `checkAlert`), [developer report wave 15](developer-261214-1638-wave15-impl.md) (tiền lệ `NSHostingView` + `withAppMode()`).
- Commit: `8e7c27fa feat(updates): put the duck in the check alert` — local, tree sạch sau gate, chưa push.

## Phạm vi đã giao

Check update giờ có vịt ở cả hai nhánh và ở cả ba alert kết quả, tất cả đều tĩnh.

| Scene | Trước | Sau |
|---|---|---|
| Check có key window (`checkAlert`) | `NSAlert` chữ thuần | thêm `accessoryView` = vịt `.working` + prop `.radar` (44×44) |
| Check không window (`CheckProgressPanel`) | vịt 36 pt (wave 15) | không đổi |
| Found (có bản mới) | chữ | `.working` + prop `.crate` |
| Not found (đang chạy bản mới nhất) | chữ | `.idle` |
| Error (check lỗi) | chữ | `.fail` (cụp mũ) + prop `.badgeAlert` |

File: `Sources/Features/Updates/UpdateCheckDuck.swift` mới (77 dòng) — enum bốn scene, map ra `DuckState`/`DuckProp`, kích thước, và hàm dựng `NSHostingView` làm accessory. `Sources/UpdaterUserDriver.swift` thêm đúng 4 dòng gắn accessory. `Sources/Features/AgentMode/DuckStageView.swift` thêm một guard. `Tests/UpdateCheckDuckTests.swift` mới (131 dòng, 6 test). `Vibeduck.xcodeproj/project.pbxproj` chỉ thêm 8 dòng cho hai file mới, commit cùng commit feature.

## Quyết định và giải trình

### 1. Found dùng `.working` + `.crate`, không dùng `.success`

`.success` là one-shot: hop + một vòng ring + một shine 0.65 s. Trong một `NSAlert` modal, chuyển động đó không có gì để xem và vi phạm yêu cầu "không animation chạy trong alert". `.working` đọc đúng nghĩa cần nói — vịt đã mang thùng phiên bản mới về, việc còn lại là bấm cài — và khi stage inactive thì pose đứng yên tuyệt đối, vì `.working` không có one-shot nào. Prop `.crate` là prop mà `DuckState.suggestedProp` đã gán cho `.working` ở agent mode, nên không có luật prop mới nào được phát minh.

Đánh đổi: check và found dùng cùng pose, khác prop (`.radar` vs `.crate`). Hai scene này không bao giờ cùng hiện — alert check bị đóng trước khi alert found xuất hiện.

### 2. Kích thước: accessory 44×44, vịt 36 pt

`NSAlert` đọc `frame` của accessory để dựng layout, nên accessory là một hình vuông cố định thay vì một hàng co giãn theo copy. Vịt bên trong giữ đúng 36 pt — cùng badge mà `CheckProgressContent` vẽ ở nhánh không window, nên hai nhánh check đọc như một.

### 3. Stage trong alert là inactive, và kit phải giữ đúng điều đó

`isActive: false` đã pause `TimelineView` (loop đứng), nhưng một-shot thì không: `.task(id: state)` vẫn chạy `playFail` và lắc 0.35 s. Để "không animation trong alert" là sự thật chứ không phải gần đúng, `enterState` thêm `guard isActive` (một dòng, `Sources/Features/AgentMode/DuckStageView.swift`) — hợp với chính hợp đồng của kit ("inactive stage = card bị che, panel đóng"), và không caller nào đang ship bị ảnh hưởng: nơi duy nhất truyền `isActive: false` là `BusyMark` với pose `.sneaking` (loop, không one-shot), mọi chỗ chơi one-shot đều đang active mặc định.

Hệ quả cần biết: `.task(id: state)` chỉ chạy lại khi `state` đổi, nên một stage *bắt đầu* inactive rồi chuyển sang active với cùng state sẽ không phát lại moment. Hiện không có chỗ nào như vậy.

### 4. Look theo app mode

`withAppMode()` như mọi root khác của app (tiền lệ wave 15 ở `CheckProgressPanel`), nên mũ phù thủy xuất hiện đúng khi mode là agent và mất khi về standard, không cần relaunch.

## Bằng chứng layout trên macOS 15

Designer dặn kiểm tra alignment của `NSAlert` có `accessoryView`. Đã đo bằng cách dựng alert thật rồi đọc frame cây view (test tạm, đã xoá):

```
checking  content=260×294   title x=20 w=220   body x=20 w=220 (h=48)   accessory x=108 w=44 h=44   buttons x=16 w=228 h=28
found     content=260×346   (3 nút)                                       accessory x=108 w=44 h=44   buttons x=16 w=228 h=96
notFound  content=260×294                                                 accessory x=108 w=44 h=44   buttons x=16 w=228 h=28
failed    content=260×278                                                 accessory x=108 w=44 h=44   buttons x=16 w=228 h=28
```

Đọc được từ đó: accessory nằm **giữa** bề ngang alert (`(260-44)/2 = 108`), giữa khối copy và hàng nút, cách trên và dưới đúng 16 pt, không chồng lên chữ hay nút, và không làm alert rộng ra. AppKit căn giữa accessory theo luật của nó; badge 44 pt dưới khối chữ trái đọc như một con dấu, nên giữ nguyên thay vì tự ép căn trái.

## Kiểm chứng (output thật)

1. **Test hẹp** — `xcodebuild test -only-testing:` bốn suite liên quan: `UpdateCheckDuckTests`, `UpdaterCheckAlertTests`, `DuckStageTests`, `UpdateUpgradePhaseTests` → **47 tests, 0 failures**. Sáu pin mới:
   - `testEveryScenePicksItsPose` — scene → `state`/`prop`.
   - `testNoSceneRunsFramesInsideAnAlert` — `DuckStageTiming.timelinePaused(active: false)` = true cho cả bốn pose.
   - `testTheAlertStageIsBuiltInactiveAndPlaysNoMoment` — pin nguồn `isActive: false` và `guard isActive`.
   - `testTheAccessoryIsAFixedSquare` — với cả bốn scene: `frame` và `fittingSize` đều 44×44.
   - `testTheDuckIsTheCheckingBadgeSize` — vịt 36, khung 44.
   - `testTheDriverHangsTheDuckInEveryCheckScene` — quét thân bốn hàm của driver, mỗi scene gắn đúng accessory của nó.
2. **`python3 -I scripts/gen-copy.py --check`** → `ok copy tables match the JSON (639 keys)`. Không thêm key nào: bốn alert đã có chuỗi sẵn, vịt là decoration.
3. **`xcodegen generate`** → `project.pbxproj` chỉ thêm 8 dòng (hai file mới), đã commit cùng commit feature nên gate không revert.
4. **`bash scripts/test.sh`** → **all green**, `xcodebuild test`: **1271 tests, 0 failures** (Phase D: 1265 + 6 test mới), cộng các bước sau:
   - `ok: every String(localized:) literal has a vi entry`
   - `scanned 463 copy() literals in 161 files; 639 copy keys` → `ok: every copy() literal has an entry in the copy JSON`
   - `ok docs anchors hold (640 anchors in 51 docs, 2 warning(s))` — hai warning có sẵn từ trước (`docs/adr/0001-native-engine.md:42`, `docs/specs/compatibility-model.md:17` trích `Sources/Core/EnginePin.swift` đã xoá).
   - appcast writer, release dry run, re-sign refusal sweep, batch test picker: ok.
   - `git status` sạch sau gate.
5. **C11** — diff không đụng `Sources/Core/**`, `Sources/Conversion/**`, transform, packaging, ký, install hay register của engine; chỉ đụng chuỗi alert của app tự cập nhật. Batch-test miễn.

## Bảo toàn

- `UpdaterCheckAlertTests` pass nguyên bản 6/6: `checkAlert = alert` claim trước khi present, `beginSheetModal(for:)`, `self.checkAlert === alert` guard trước `cancellation()`, `parent.endSheet(alert.window)`, `CheckProgressPanel` (borderless, `canBecomeKey`, `.floating`, `isOpaque = false`, `hasShadow`), `minimumCheckProgressWidth = 280` / `maximumCheckProgressWidth = 360`, và không có `runModal` trong nhánh check.
- Không đổi logic updater nào: `UpdatePolicy`, `UpdateChannel`, `ExtensionUpdater`, `UpdateDecline`, `UpdateUpgradePhase`, `UpdaterRelaunchWait`, `UpdaterTerminationRetry` giữ nguyên hành vi (10/10 test cũ xanh).
- Không đụng `DuckMark`/`DuckScene`/`DuckShapes`, `ConversionQueue.swift`, hằng số wave 15 của `UpdateUpgradeScene` (`minimumCheckProgressWidth`/`maximumCheckProgressWidth`/`minimumLogPanelWidth`/`styleMask`).
- Accessibility: accessory là `DuckStageView`, vốn `.accessibilityHidden(true)` — VoiceOver vẫn chỉ đọc `messageText`/`informativeText` của alert, không thêm nhãn giả nào.

## Objections

1. **Thêm một dòng vào kit Phase A** (`guard isActive` trong `enterState`). Không nằm trong danh sách "không đụng" nhưng là thay đổi ngoài phạm vi Phase F. Lý do và phạm vi ảnh hưởng đã nêu ở mục 3; nếu PM muốn giữ kit tuyệt đối nguyên bản thì phương án thay thế là bỏ `.fail` cho alert lỗi (mất yêu cầu "cụp mũ") hoặc chấp nhận một cú lắc 0.35 s trong alert.
2. **Không chụp được ảnh accessory trong test host.** Ba đường chụp offscreen đều không photograph được cây layer SwiftUI ở đây: `dataWithPDF` chỉ ra hình do AppKit tự vẽ (PDF của alert chỉ có icon app, không có accessory), `bitmapImageRepForCachingDisplay` trả `nil`, `ImageRenderer` trả placeholder "no entry". Đây đúng giới hạn wave 15 đã ghi. Bù lại: placement đo bằng frame (mục trên) và bản thân `DuckStageView` là view đang ship ở panel check.
3. **AppKit căn giữa accessory**, không căn trái theo khối chữ. Đã cân nhắc ép căn trái bằng padding và bỏ: luật của AppKit ổn định hơn một offset tự chế, và badge giữa dưới chữ đọc được.
4. **Check và found dùng chung pose `.working`**, khác prop — chấp nhận vì hai alert không bao giờ cùng hiện.
5. **Batch-test không chạy** vì C11 không áp dụng (không có đường ra convert nào bị đụng). Nếu Tester đánh giá khác, dừng và chạy batch-test trước khi ship.

## Câu hỏi còn mở

Không có.

Status: DONE_WITH_CONCERNS
Summary: Check update có vịt tĩnh ở cả nhánh sheet và ba alert kết quả (checking `.working`+radar, found `.working`+crate, not found `.idle`, error `.fail`), gắn qua `accessoryView` 44×44 đúng phương án an toàn của Designer, với 6 test mới và gate xanh 1271/0.
Concerns/Blockers: Thêm một guard `isActive` vào `DuckStageView.enterState` (ngoài phạm vi Phase F, cần để alert không lắc); không chụp được ảnh accessory trong test host nên placement chỉ có bằng chứng số.
