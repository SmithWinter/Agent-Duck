# About (tab Giới thiệu trong Settings)

Trang Cài đặt thứ tư (`SettingsTab.about`, tiêu đề "Giới thiệu" ở standard mode,
"Vỏ bọc" ở agent mode — key `settings.tab.about`), mở từ
`Sources/SettingsView.swift:236`. Trang chỉ hiện đúng các thông tin đi kèm bundle:
tên app, version/build, dòng credit engine, subtitle của màn hình chính, copyright,
ảnh mark, và mục "Có gì mới" đọc từ bốn file changelog ở gốc repo.

## Người dùng thấy gì

- Card đầu (`AboutSettingsPage.swift:9-40`): `AboutMark` (con vịt ở kích thước
  72 pt, theo mode hiện tại), tên "Agent Duck" (`settings.about.app_name`), dòng
  "Phiên bản %@ (Bản dựng %@)" với `CFBundleShortVersionString` /
  `CFBundleVersion` (`versionLine`, `:62-67`; ở agent mode là "Phiên bản %@ (Bản
  Đặc vụ, dựng %@)"), dòng "phát triển bởi Agent Duck • Vận hành bởi Agent Duck
  Engine" (`settings.about.author` + `settings.about.engine_credit`), subtitle của
  màn hình chính (`main.subtitle`), và "Copyright © 2026 Agent Duck."
  (`settings.about.copyright`).
- Card "Có gì mới" (`settings.about.whats_new`; agent mode: "Ghi chép hiện
  trường"), chỉ hiện khi có ít nhất một file changelog đọc được
  (`AboutSettingsPage.swift:41`): danh sách các bản phát hành, bản mới nhất mở
  sẵn, các bản cũ thu gọn bằng `DisclosureGroup` (`ChangelogView.swift:149-164`).

**Chọn file changelog theo mode và ngôn ngữ** (`ChangelogSource.resourceName`,
`ChangelogView.swift:39-47`):

| Mode | Tiếng Việt | Tiếng Anh |
|---|---|---|
| standard | `CHANGELOG.vi` → `CHANGELOG` | `CHANGELOG` |
| agent | `CHANGELOG.agent.vi` → `CHANGELOG.vi` → `CHANGELOG` | `CHANGELOG.agent` → `CHANGELOG` |

File đầu tiên đọc được và có ít nhất một release thắng; mọi danh sách đều kết
thúc bằng `CHANGELOG` (bản tiếng Anh chuẩn) làm fallback. "Tiếng Việt" ở đây
là `Bundle.main.preferredLocalizations.first == "vi"` (`ChangelogSource.isVietnamese`,
`:35`).

**Định dạng parse** (`Changelog.parse`, `ChangelogView.swift:93-146`): một tập con
của Markdown — heading `## <version> — <ngày/ghi chú>`, một đoạn văn ngay dưới
heading làm summary, các section `### <tên>`, và bullet `- ` (bullet thụt đầu
lề là bullet con). Mọi dòng khác bị bỏ qua. Bullet và summary được render inline
Markdown (`inline(_:)` ở `:236-239`).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/About/AboutSettingsPage.swift:9` | Trang About: card identity + card What's New; `AboutMark` ở `:72-79` |
| `Sources/Features/About/ChangelogView.swift:33-47` | `ChangelogSource` — danh sách file ứng viên theo mode/ngôn ngữ |
| `Sources/Features/About/ChangelogView.swift:49-91` | `Changelog` — load, cache theo tên file, đọc từ bundle |
| `Sources/Features/About/ChangelogView.swift:93-146` | `parse(_:)` — parser Markdown tập con |
| `Sources/Features/About/ChangelogView.swift:149-240` | `ChangelogView` / `ReleaseDisclosure` / `ChangelogSectionView` — hiển thị |
| `CHANGELOG.md`, `CHANGELOG.vi.md`, `CHANGELOG.agent.md`, `CHANGELOG.agent.vi.md` | Bốn file changelog ở gốc repo, được ship vào bundle (`project.yml:71-78`) |

## Trạng thái hiện tại

- **Xong:** trang About và mục What's New hoạt động đủ bốn tổ hợp mode × ngôn
  ngữ; `ChangelogSourceTests` (5 test) pin đúng thứ tự fallback và
  `ChangelogBundleTests` (2 test) kiểm cả bốn file đều có trong bundle và đều
  có heading `## <version>` khớp `CFBundleShortVersionString` của app.
- **Chưa:** `AboutMark` mới chỉ là `DuckMark` tĩnh — comment ở
  `AboutSettingsPage.swift:71-77` ghi rõ việc chạy hoạt cảnh suit-up ở đây là
  việc của một phase sau.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root.

```bash
# 1. Bốn file changelog tồn tại ở gốc và được khai báo ship vào bundle.
ls CHANGELOG.md CHANGELOG.vi.md CHANGELOG.agent.md CHANGELOG.agent.vi.md
grep -n 'CHANGELOG' project.yml    # 4 dòng path ở mục resources, dòng 71-78

# 2. Mỗi file có heading version mới nhất là 3.0.14-beta (bản đang khai trong project.yml).
grep -m1 '^## ' CHANGELOG.md CHANGELOG.vi.md CHANGELOG.agent.md CHANGELOG.agent.vi.md
# kỳ vọng: cả 4 file đều có dòng "## 3.0.14-beta — 2026-12-09"

# 3. Bảng chọn file theo mode/ngôn ngữ đúng như bảng trong tài liệu.
grep -n -A 8 'static func resourceName' Sources/Features/About/ChangelogView.swift

# 4. Test của feature xanh: 7 test (5 ChangelogSourceTests + 2 ChangelogBundleTests), 0 fail.
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/ChangelogSourceTests \
  -only-testing:VibeduckTests/ChangelogBundleTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost 2>&1 \
  | grep -E 'Executed [0-9]+ tests|TEST SUCCEEDED'
# kỳ vọng: "Executed 7 tests, with 0 failures" và "TEST SUCCEEDED"

grep -c 'func test' Tests/ChangelogSourceTests.swift Tests/ChangelogBundleTests.swift   # 5 và 2
```

Nếu `ChangelogBundleTests` báo thiếu heading cho version của bundle (lệnh 4 đỏ
vì một file changelog chưa được cập nhật sau khi bump version), tài liệu này vẫn
đúng nhưng app đang thiếu một mục changelog — đó là việc của release, không phải
lỗi tài liệu.
