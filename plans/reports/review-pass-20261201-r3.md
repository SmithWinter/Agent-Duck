# Review pass r3 — 2026-12-01 (local UI/motion work since origin/main)

Scope: 4 local commits on `main` ahead of `origin/main` (`1b264f8`):

- `4ebeb78` feat(extensions): origin sections in both extension lists
- `744616d` feat(ui): Liquid Glass on remaining main surfaces
- `7f0457d` feat(motion): drop-zone glow, tick bounce, toggle pulse, sheet entrances, window open
- `db7930a` feat(extensions): collapsible origin group headers

Method: read the full `git diff origin/main..HEAD` (27 files, +481/-99), checked
clean-room (zero `viaduct`/`__viaduct*` hits), ran `gen-copy.py --check` and
`scripts/test.sh`.

## Findings fixed in this pass

1. **VoiceOver đọc trùng title ở drop zone** (`MainCards.swift`): khi crossfade
   bằng ZStack, text ở opacity 0 vẫn nằm trong accessibility tree → cả hai title
   đều bị đọc. Đã thêm `.accessibilityHidden(...)` theo hướng cho từng title.
2. **Status item bounce lúc launch** (`StatusItemController.swift`): sink `$look`
   chạy ngay với giá trị hiện tại khi subscribe, nên nếu update đã sẵn sàng từ
   lúc mở app thì icon bị bounce một lần trong lúc install. Đã seed `lastBadge`
   bằng badge hiện tại trong `install()`.

## Checked and OK

- Clean-room: không có tham chiếu đối thủ, không identifier lạ, không
  `sparkle-private-key`.
- Copy: 3 key mới (`settings.extensions.section.own/converted/appstore`, đủ
  standard + agent, đủ en/vi); `gen-copy.py --check` ok 511 keys. Key native cũ
  (`settings.extensions.native.section`) vẫn được dùng qua `ExtensionOrigin.sectionKey`
  nên không thành key chết.
- Motion: tất cả one-shot phase-driven (Pulse/Drift/Shake/SheetEntrance), không
  idle loop; chỉ transform/opacity; Reduce Motion thu về fade (StampIn tự bỏ
  scale/tilt, Drift về offset 0, symbol effects đã có guard).
- `PercentLoader` count-up bằng `contentTransition(.numericText())` + animation
  theo `value` — cần macOS 14+, deployment target là 14.5 nên an toàn.
- Window open animation (`MainWindow.animateOpen`) chỉ chạy khi window chưa
  visible hoặc vừa deminiaturize, skip khi Reduce Motion và khi TestHost chạy;
  chỉ set `alphaValue` + `transform.scale` của content layer.
- Status-item bounce: keyframe `transform.scale` một lần khi badge `.update`
  xuất hiện, skip Reduce Motion + TestHost; cần `wantsLayer` (đã set).
- Collapsible sections: header là Button thật (keyboard + VoiceOver tới được),
  chevron `accessibilityHidden`, state là `@State Set<ExtensionOrigin>` mỗi list,
  animation theo `collapsed` (Bool) — không loop. `ExtensionOrigin` đã Hashable.
- Sections logic (`ExtensionListFilter.sections/groupedByOrigin`) là pure function,
  có 2 test mới trong `Tests/ExtensionListFilterTests.swift` (thứ tự nhóm
  own→converted→appStore→native, giữ thứ tự trong nhóm, merge records + native
  hosts, bỏ nhóm rỗng).
- Liquid Glass dùng đúng helper chung `liquidGlass` (glassEffect thật trên
  macOS 26, fallback ultraThinMaterial + highlight mép trên ở dưới); các chip
  nhỏ/hover row cố tình giữ phẳng.

## Notes / không phải bug

- `StatusItemController` vẫn bounce một lần nếu update xuất hiện sau launch —
  đó là chủ đích (báo hiệu có update mới).
- Sheet entrance (`SheetEntrance`) chỉ là stamp-in một lần lúc mở sheet; lúc
  dismiss dùng transition của hệ thống.
- `ConversionQueueView` và hàng trong Chrome import giữ nền phẳng (surfaceElevated)
  thay vì glass — cố ý, vì là hàng nhỏ trong list, glass ở card ngoài đã đủ.

## Gates

- `python3 -I scripts/gen-copy.py --check` → ok 511 keys
- `DD=.release/dd bash scripts/test.sh` → 881 tests, 0 failures, all green
- Engine không bị đụng trong các commit này → không chạy lại `swift test`.
