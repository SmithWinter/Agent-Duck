# Widget Notification Center (Widget)

Widget hiển thị lần convert gần nhất: tên extension, trạng thái Done/Failed, thời
gian tương đối và tổng số đã convert. WidgetKit có sẵn ở deployment target 15.0 nên
không cần `@available`.

## Người dùng thấy gì

| Cỡ | Nội dung |
|---|---|
| `systemSmall` | biểu tượng trạng thái + chữ Done/Failed, tên extension (tối đa 2 dòng), thời gian tương đối, `%lld đã chuyển đổi` |
| `systemMedium` | cùng các dòng đó, tên hiển thị lớn hơn |
| Chưa convert lần nào | hộp rỗng: "Chưa chuyển đổi lần nào" + gợi ý chuyển đổi trong Agent Duck |

Chuỗi tiếng Việt nằm trong bảng riêng của bundle widget
(`Widget/vi.lproj/Localizable.strings`) vì `.appex` không đọc được
`Localizable.strings` của app.

## Dữ liệu đi từ app sang widget thế nào

- `Sources/Core/WidgetSnapshot.swift` được biên dịch vào **cả hai** bundle (app và
  widget) — app extension không import được module app — nên file này chỉ dùng
  Foundation và không tham chiếu type nào của app.
- `WidgetSnapshot` là Codable nhỏ: `lastRun` (name, status `done`/`failed`,
  `finishedAt`) và `totalCount`. `WidgetSnapshotStore` đọc/ghi
  `widget-snapshot.json`; file thiếu hoặc hỏng đọc ra `nil`, widget vẽ trạng thái
  rỗng chứ không crash.
- **File nằm trong container sandbox của chính widget**:
  `~/Library/Containers/<widget-bundle-id>/Data/Library/Application Support/widget-snapshot.json`,
  với widget id = app id + `.widget` (`com.smithwinter.agentduck.dev.widget` cho Dev
  build, nên hai bản cài không thấy dữ liệu của nhau).
- **Không dùng App Group**: entitlement `com.apple.security.application-groups` cần
  provisioning profile, mà app build unsigned (`release.sh` truyền
  `CODE_SIGNING_ALLOWED=NO`) rồi ký ad-hoc hoặc bằng Apple Development ở bước
  release — thêm group làm `xcodebuild` dừng với "requires a provisioning profile".
  App không sandbox nên ghi được vào container của widget; widget đọc Application
  Support của chính nó, thư mục mà sandbox luôn cho phép.
- App ghi snapshot khi một lượt convert kết thúc (delivered hoặc failed) và một lần
  lúc launch (`refreshWidgetSnapshot`: giữ nguyên `lastRun` cũ, chỉ cập nhật
  `totalCount`), sau đó gọi `WidgetCenter.shared.reloadAllTimelines()` để widget vẽ
  lại ngay thay vì chờ lịch của WidgetKit. Test host không ghi gì.
- Container chỉ tồn tại sau khi widget chạy lần đầu, nên app **không tự tạo** nó:
  chưa có container thì bỏ qua lần ghi đó (xem "Trạng thái hiện tại").

## File chính

| File | Vai trò |
|---|---|
| `Sources/Core/WidgetSnapshot.swift:8` và `:56` | `WidgetSnapshot` + `WidgetSnapshotStore` (đường dẫn container, đọc/ghi, `refreshed` cho lần launch) |
| `Sources/ConverterViewModel.swift:521-526` | `runDisplayName` — một quy tắc tên cho cả record lịch sử và widget |
| `Sources/ConverterViewModel.swift:594-620` | `widgetSnapshotStore`, `noteFinishedRun` (ghi + reload) và `refreshWidgetSnapshot` |
| `Sources/App.swift:259-262` | gọi `refreshWidgetSnapshot()` trong `bootstrap` |
| `Widget/VibeduckWidgetBundle.swift` | `@main WidgetBundle` |
| `Widget/ConversionWidget.swift` | `TimelineProvider` (đọc snapshot, policy `.atEnd`) và `StaticConfiguration` |
| `Widget/ConversionWidgetView.swift` | view small/medium + trạng thái rỗng |
| `Widget/Info.plist`, `Widget/VibeduckWidget.entitlements` | sinh từ `project.yml` (`info:`/`entitlements:`), đừng sửa tay |
| `Widget/vi.lproj/Localizable.strings` | bảng tiếng Việt của bundle widget |
| `project.yml` | target `VibeduckWidget` (app-extension, sandbox, hardened runtime, embed vào app) |
| `scripts/release.sh` | `sign_app` ký `VibeduckWidget.appex` trước app, và đọc lại entitlement để chắc sandbox còn |
| `Tests/WidgetSnapshotTests.swift` | 17 test: round-trip, file thiếu/hỏng, container inject, id widget, `refreshed` |

## Trạng thái hiện tại

- **Xong:** target widget build và nhúng vào `Contents/PlugIns/VibeduckWidget.appex`;
  app ghi snapshot ở cả hai nhánh done/failed và lúc launch; widget đọc file và vẽ
  small/medium; chuỗi en (literal) + vi (bảng riêng); `bash scripts/test.sh` xanh.
- **Chưa kiểm chứng được bằng máy:** hành vi runtime (thêm widget vào Notification
  Center, convert một lần, widget cập nhật) — CI headless không kiểm được, đây là
  manual gate.
- **Hệ quả của việc không có App Group:** nếu người dùng thêm widget *trước* lần
  convert kế tiếp và app chưa được mở lại, widget hiện trạng thái rỗng cho tới lần
  convert hoặc lần mở app kế tiếp — container của widget chỉ có sau khi widget chạy
  lần đầu, và app cố ý không tự tạo container.

## Cách kiểm chứng tài liệu này còn đúng

```bash
# 1. Target widget được sinh từ project.yml và nhúng vào app.
xcodegen generate
xcodebuild build -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd
ls .build/test-dd/Build/Products/Debug/Agent\ Duck.app/Contents/PlugIns/
# kỳ vọng: VibeduckExtension.appex  VibeduckWidget.appex

# 2. appex vẫn sandbox, và điểm mở rộng đúng của WidgetKit.
codesign -d --entitlements - \
  .build/test-dd/Build/Products/Debug/Agent\ Duck.app/Contents/PlugIns/VibeduckWidget.appex
/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' \
  .build/test-dd/Build/Products/Debug/Agent\ Duck.app/Contents/PlugIns/VibeduckWidget.appex/Contents/Info.plist
# kỳ vọng: app-sandbox true / com.apple.widgetkit-extension

# 3. App group KHÔNG có trong entitlement (nếu có, build sẽ đòi provisioning profile).
grep -c application-groups Vibeduck.entitlements Widget/VibeduckWidget.entitlements
# kỳ vọng: 0 và 0

# 4. Snapshot có test riêng và chạy trong gate.
grep -c 'func test' Tests/WidgetSnapshotTests.swift   # kỳ vọng: 17
bash scripts/test.sh                                  # kỳ vọng: all green

# 5. Chuỗi widget có bản tiếng Việt, và bảng khớp literal trong view.
grep -n 'Text(' Widget/ConversionWidgetView.swift
grep -c '=' Widget/vi.lproj/Localizable.strings        # kỳ vọng: 6
```

Nếu lệnh 3 ra khác 0, ai đó đã thêm App Group trở lại: build sẽ fail trên máy không
có provisioning profile, nên đọc lại mục "Không dùng App Group" trước khi sửa.
