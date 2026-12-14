# Migration — mang dữ liệu từ bản cũ 1.4.0 và chuyển sang máy Mac khác

Feature này có hai nửa, cùng nằm ở `Sources/Features/Migration/`:

- `LegacyMigration` — chạy một lần ở đầu launch, mang **settings (defaults) và
  lịch sử convert** từ bản cũ 1.4.0 và từ bản release trước khi bundle id đổi
  sang bản app hiện tại, best-effort, không bao giờ chặn launch.
- `MigrationArchive` — xuất/nhập cả bộ extension đã convert ra file zip để chuyển
  sang máy Mac khác (vì chữ ký và app đã cài gắn với đúng máy đã build, máy mới
  convert lại từ source qua batch queue).

## Người dùng thấy gì

1. Nâng cấp từ bản cũ 1.4.0, hoặc từ bản release trước khi bundle id đổi:
   không cần làm gì. Ở lần chạy đầu, trước khi đọc defaults hay Application
   Support, app mang preference sang domain nó đang chạy — trước hết là toàn bộ
   domain của bản release trước (`com.smithwinter.vibeduck`, bỏ key
   `Apple*`/`NS*`), rồi domain của bản Viaduct (`com.magicelk235.viaduct`) chỉ để
   lấp những key còn trống, bỏ thêm `SULastCheckTime`/`SUFeedURL` để Sparkle tự
   kiểm lại. Domain mới thắng khi cả hai bên có cùng key, và mỗi bước có cờ riêng
   nên chỉ chạy một lần: giá trị người dùng đổi sau đó không bị đè. Tiếp theo app
   move thư mục Application Support cũ sang tên mới, viết lại đường dẫn trong
   lịch sử convert JSON, rồi (chỉ ở bản release) dọn bản app cũ: gỡ đăng ký
   extension của nó qua `pluginkit -r` và chuyển app cũ vào Thùng rác
   (`LegacyMigration.swift:29-51`, `:53-108`, `:110-156`, `:158-197`). Mọi bước
   đều idempotent và lỗi thì chỉ log, không crash (`LegacyMigration.swift:5-7`).
   Xem thêm ghi chú ở README gốc về việc bản 1.4.0 được Sparkle báo cập nhật.
2. Chuyển sang máy Mac khác: trong Cài đặt → Nâng cao, card "Chuyển sang máy Mac
   khác" (`settings.advanced.migration.title`, `copy.json:602`) có hai
   nút "Xuất bản sao lưu…" và "Nhập bản sao lưu…" (`copy.json:612`,
   `MigrationSection` ở `Sources/Features/Migration/MigrationArchive.swift:274`,
   được gắn vào trang Advanced ở
   `Sources/Features/Advanced/AdvancedSettingsPage.swift:36`). Xuất ghi một file
   `Agent Duck extensions.zip` (mặc định) chứa `vibeduck-extensions.json` và thư
   mục `sources/`; trạng thái "Đang xuất…" / "Đã xuất N extension." hiện ngay
   dưới hàng (`copy-settings.json`, các key `settings.advanced.migration.*`).
   Nhập chọn file zip đó, giải nén vào thư mục tạm trong Caches rồi đưa vào batch
   queue để convert lại (`MigrationArchive.swift:145-186`, `:274-398`).
3. Bảo vệ riêng: một bản sao source có chứa seed settings (xem
   [keep-settings.md](keep-settings.md)) **không bao giờ** được xuất — bản ghi đó
   chỉ đi theo `storeId` hoặc bị bỏ qua (`MigrationArchive.swift:93-101`). Ở
   chiều nhập, đường dẫn source phải nằm trong thư mục của archive sau khi
   resolve symlink (`confinedSource`, `MigrationArchive.swift:228-236`), và
   manifest mới hơn `formatVersion` hiện tại (2) thì bị từ chối với thông báo kêu
   cập nhật app (`MigrationArchive.swift:27`, `:60-75`, `:177-178`).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Migration/LegacyMigration.swift:29` | `run()` ở `:29` — điểm vào duy nhất, gọi ở `Sources/App.swift:202` (bỏ qua khi chạy test host); `:33` Dev build bỏ qua toàn bộ; `migrateRenamedDomain` ở `:58`; `migrateDefaults` ở `:68`; `carry` ở `:83`; `migrateApplicationSupport` + `rewriteHistoryPaths` ở `:115`, `:133`; `removeOldAppCopies`/`unregisterExtensions` ở `:162`, `:184` |
| `Sources/Features/Migration/MigrationArchive.swift:10` | Manifest `vibeduck-extensions.json` ở `:10` (đọc cả tên manifest cũ ở `:12`); `formatVersion = 2` ở `:27` (đọc được cả bản `format` = 1); `export(_:to:zip:)` ở `:77`; `unpack(_:into:)` ở `:145`; `confinedSource` ở `:228`; `removeExtracted` ở `:239`; `ditto` với timeout 600 giây ở `:254`; `MigrationSection` (UI trong Cài đặt) ở `:274` |

## Trạng thái hiện tại

- `LegacyMigration`: xong, chạy một lần mỗi máy (cờ trong defaults), idempotent
  nên bản đã copy rồi chạy lại cũng an toàn. Dev build không bao giờ đụng vào
  dữ liệu của bản cài thật (`LegacyMigration.swift:33`).
- `MigrationArchive`: xong cả hai chiều; có test riêng
  (`Tests/MigrationArchiveTests.swift`, `Tests/ArchiveSlotMigrationTests.swift`,
  và các test trong `Tests/InputValidationTests.swift:162-222` dựng export rồi
  unpack để kiểm `confinedSource`).
- Định dạng hiện tại là `formatVersion` 2; khi đọc bản xuất cũ không có trường
  version (hoặc dùng key `format` cũ) thì coi là 1 (`MigrationArchive.swift:52-54`).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 2 file của feature.
ls Sources/Features/Migration    # LegacyMigration.swift, MigrationArchive.swift

# 2. LegacyMigration được gọi đầu launch, và Dev build tự bỏ qua.
grep -n "LegacyMigration.run()" Sources/App.swift                 # :202
grep -n "static func run()\|guard !AppPaths.isDevBuild" Sources/Features/Migration/LegacyMigration.swift   # :24, :28

# 3. Các mốc của MigrationArchive.
grep -n "static let formatVersion\|static func export\|static func unpack\|static func confinedSource\|struct MigrationSection" Sources/Features/Migration/MigrationArchive.swift
# kỳ vọng lần lượt: :27, :77, :145, :228, :274

# 4. MigrationSection được gắn vào trang Advanced của Cài đặt.
grep -n "MigrationSection" Sources/Features/Advanced/AdvancedSettingsPage.swift   # :36

# 5. Số test của đơn vị archive.
grep -c "func test" Tests/MigrationArchiveTests.swift       # 2
grep -c "MigrationArchive" Tests/ArchiveSlotMigrationTests.swift Tests/InputValidationTests.swift
# kỳ vọng: ArchiveSlotMigrationTests.swift:7 và InputValidationTests.swift:8

# 6. Chuỗi giao diện khớp với bảng copy.
grep -n '"settings.advanced.migration.export"' Resources/Localization/copy/copy.json   # :612
grep -n '"settings.advanced.migration.title"' Resources/Localization/copy/copy.json    # :602
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (639 keys)"
```

Nếu bất kỳ lệnh nào ở mục 1–6 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
