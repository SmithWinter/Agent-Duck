---
title: "F-04 — Notification Center widget (macOS 14+): trạng thái lần convert gần nhất"
status: DONE (executor commit feat(widget), gate 948 tests green) — lệch plan: App Group thay bằng container sandbox của widget
created: 2026-12-04
---

Nguồn: mục F-04 trong [plans/261201-0000-post-waves-followups/plan.md](../261201-0000-post-waves-followups/plan.md).
User đã quyết định: làm.

## Outcome

Widget Notification Center cho Agent Duck: hiển thị lần convert gần nhất (tên
extension, trạng thái done/failed, thời gian tương đối) và tổng số đã convert.
Project đang deployment target macOS 14.5 nên WidgetKit có sẵn, **không cần
`@available` gate**.

## Kiến trúc (theo đúng 4 tầng + pattern hiện có)

- **App Group** `group.com.smithwinter.vibeduck` (Dev build: `.dev` suffix theo
  pattern `isDevBundleID`). App không sandbox nên dùng app group được; widget
  sandbox đọc qua group.
- **Core** — `Sources/Core/WidgetSnapshot.swift` (mới): Codable snapshot nhỏ
  (last record: name, status, finishedAt; total count) đọc/ghi
  `containerURL(forSecurityApplicationGroupIdentifier:)` với container injectable
  cho test. Disk I/O ở Core theo đúng luật.
- **App viết snapshot**: hook ở chỗ history được lưu sau khi thêm record
  (`ConversionHistory.add` / nơi `ConverterViewModel` set phase `.done`/`.failed`)
  + một lần khi app launch. Sau khi ghi, gọi `WidgetCenter.shared.reloadAllTimelines()`
  (bọc trong `#if canImport(WidgetKit)` hoặc gọi từ widget target? — app target
  có thể import WidgetKit từ macOS 14, nên gọi trực tiếp được).
- **Widget target mới** `VibeduckWidget` trong `project.yml`, noi đúng pattern
  của `VibeduckExtension`: `type: app-extension`, sources folder `Widget/` (mới,
  KHÔNG nằm trong `Sources/`), `Widget/Info.plist` checked in với
  `NSExtension.NSExtensionPointIdentifier = com.apple.widgetkit-extension`,
  entitlements `Widget/VibeduckWidget.entitlements` (app-sandbox true + app group),
  hardened runtime YES, bundle id `com.smithwinter.vibeduck.widget` (Dev:
  `.dev.widget`), embed vào app qua `dependencies: - target: VibeduckWidget embed: true`
  ở target `Vibeduck`.
- **Vibeduck.entitlements**: thêm `com.apple.security.application-groups` với group
  ở trên (app không sandbox nên không cần provisioning cho dev ad-hoc).
- **Widget UI**: `@main WidgetBundle`, `TimelineProvider` đọc snapshot từ app
  group (fallback: "chưa convert lần nào" khi file absent/corrupt), entry view
  system-small + system-medium, strings en (source) + vi trong lproj của widget.
  Localization theo pipeline single-variant (`String(localized:)` + vi table);
  widget là bundle riêng nên cần strings riêng của nó.
- **project.yml**: thêm target + dependency embed + entitlements. Chạy
  `xcodegen generate` và commit `Vibeduck.xcodeproj` kèm theo (đúng quy trình:
  test.sh sẽ fail nếu project stale).
- **Tests**: `Tests/WidgetSnapshotTests.swift` — round-trip, missing file → nil,
  corrupt JSON → nil, container injectable; timeline entry mapping từ snapshot.
  Test bundle host là app nên đọc được Core type qua `@testable import`.
- **Docs**: thêm `docs/features/widget.md` + link trong `docs/features/README.md`
  (tính năng user-visible). Cập nhật mục F-04 trong plan follow-ups thành done.

## Ràng buộc (binding, tóm tắt từ AGENTS.md)

- Không sửa tay `Vibeduck.xcodeproj`; mọi thay đổi target qua `project.yml` rồi
  `xcodegen generate`. Không file mới ở `Sources/` root. Widget code ở `Widget/`.
- Clean-room, no secrets, conventional commits, executor commit local KHÔNG push.
- Localization đủ en+vi; `gen-copy.py --check` và gate localization literals xanh.
- Widget không được crash khi app group rỗng/corrupt — phải fallback an toàn.
- Không đụng tính năng khác; diff tối thiểu ngoài các file trên.

## Validation

- `bash scripts/test.sh` all green (lần đầu có target mới sẽ build widget trong
  scheme Vibeduck vì embed; cold cache từ đợt dọn cache, test.sh đã tự mkdir engine).
- `python3 -I scripts/gen-copy.py --check` xanh.
- Build scheme Vibeduck thành công và trong `Agent Duck.app/Contents/PlugIns/`
  có `VibeduckWidget.appex`.
- Manual (PM hoặc user): thêm widget vào Notification Center, chạy 1 conversion,
  widget cập nhật. (Headless CI không check được phần này — ghi nhận là manual gate.)

## Risk & rollback

- App group trên macOS với ad-hoc signing + không sandbox: hoạt động cho dev;
  nếu signing có vấn đề thì mới fallback sang shared UserDefaults suite —
  đừng làm fallback ngay từ đầu.
- Widget target mới làm chậm build một chút — chấp nhận được.
- Rollback: revert commit (xcodegen generate lại để xóa target khỏi pbxproj).
