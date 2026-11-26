# KeepSettings — mang cài đặt đã lưu từ Chrome sang Safari

Safari giữ storage của extension trong container riêng mà không app nào bên
ngoài được ghi vào, nên cài đặt (`chrome.storage.local` và `.sync`) không thể
bơm thẳng sang Safari. Thay vào đó, cài đặt đi **bên trong extension**: app đọc
LevelDB của profile Chromium, đóng gói dữ liệu thành một seed script
(`vibeduck-storage-seed.js`) gắn vào đầu background của một bản sao staged của
extension, và khi extension bản Safari chạy lần đầu thì seed tự ghi dữ liệu vào
storage của Safari rồi tự gỡ. Toàn bộ cơ chế nằm ở `Sources/Features/KeepSettings/`.

## Người dùng thấy gì

1. Convert từ link Chrome Web Store (`Sources/App.swift424`) hoặc một mục trong
   batch import có `chromeId` (`Sources/Features/BatchConvert/ConversionQueue.swift:392`)
   đều đặt `pendingSettingsCarry` (`Sources/ConverterViewModel.swift:103`).
2. Ngay trước khi chạy engine, `carryPendingSettings()`
   (`Sources/ConverterViewModel.swift:369-375`) gọi `SettingsCarryOver.apply`
   ngoài main thread. Nếu tìm được profile Chromium chứa settings của extension đó, app
   stage một bản sao của input có seed gắn sẵn và cho engine convert bản sao đó
   (`Outcome.input`); bản sao được xoá khi run kết thúc
   (`Sources/ConverterViewModel.swift:446`, `:466-467`).
3. Log của lần convert có dòng "Đang chuyển N cài đặt đã lưu từ \<trình duyệt\>"
   (`Resources/Localization/vi.lproj/Localizable.strings:34-35`). Nếu snapshot vượt
   ngưỡng 5 MB (`maxSnapshotBytes`, `SettingsCarryOver.swift:19`) thì không mang
   gì cả, và thẻ kết quả hiện "Cài đặt đã lưu quá lớn nên không thể mang sang"
   (`Resources/Localization/copy/copy-main.json:562`, hiện ở
   `Sources/Features/Main/MainCards.swift:147`). Nếu macOS chặn đọc profile thì
   log ghi "Cài đặt sẽ không được chuyển: …" kèm gợi ý cấp Quyền truy cập toàn bộ
   ổ đĩa (`Localizable.strings:232-233`).
4. Không bao giờ làm hỏng lần convert: mọi lỗi đọc/ghi đều quy về một `note`,
   và lần convert vẫn chạy với source gốc (`SettingsCarryOver.swift:53-74`).
5. Seed chỉ ghi vào storage của Safari khi storage đó **còn trống** (bỏ qua các
   key bookkeeping của runtime, không ghi đè cái extension đã lưu bên Safari), chạy
   trước code của extension bằng cách gắn vào đầu background, và các bản sao
   staged sót lại được dọn ở launch (`removeLeftoverSeeds`,
   `Sources/ConverterViewModel+Lifecycle.swift:17`). Một bản sao có seed không bao
   giờ được đưa vào bản xuất (export) vì nó chứa settings ở dạng plain text
   (`Stager.holdsSeed`, kiểm ở `Sources/Features/Migration/MigrationArchive.swift:93`).

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/KeepSettings/SettingsCarryOver.swift:16` | Điểm vào duy nhất của luồng convert: `apply(to:carry:)` ở `:53` và `seed(...)` ở `:76`; `maxSnapshotBytes` ở `:19`; `Outcome`/`Staged` ở `:23`, `:40` |
| `Sources/Features/KeepSettings/ExtensionSettingsTransfer.swift:9` | Facade mỏng: `seededRoot`, `holdsSeed`, `removeLeftoverSeeds`, `locate`, `snapshot`, `stageWithSeed` — tất cả ủy quyền xuống các enum bên dưới; định nghĩa `TransferError` |
| `Sources/Features/KeepSettings/StoreSnapshotReader.swift:24` | `locate(chromeId:)` ở `:28` chọn profile mới ghi nhất; `snapshot(chromeId:profile:)` ở `:51` đọc cả hai store từ một bản copy tạm; `copyStore` ở `:114` copy theo thứ tự log → CURRENT/MANIFEST → bảng để an toàn khi browser đang ghi |
| `Sources/Features/KeepSettings/LevelDBReader.swift:11` | Đọc LevelDB thuần Swift: `entries(in:)` ở `:31` hợp nhất `*.log`/`*.ldb`/`*.sst` theo sequence number, có đọc MANIFEST (`readManifest` ở `:222`) khi nó khớp với thư mục; `readTable` ở `:284`; log record ở `:121`, write batch ở `:188` |
| `Sources/Features/KeepSettings/Snappy.swift:15` | Decompress block format của Snappy (LevelDB dùng để nén bảng); chỉ decompress, kiểm mọi offset/length, input lỗi thì throw |
| `Sources/Features/KeepSettings/SeedScriptBuilder.swift:8` | Dựng seed script: `fileName` ở `:8`, `seedMarker` ở `:13` (dấu vết để `holdsSeed` tìm theo byte), `seed(for:)` ở `:17`; `jsLiteral` ở `:265` và `jsString` ở `:242` re-emit JSON thành JavaScript an toàn (kể cả `__proto__`, `</script>`, U+2028/2029) |
| `Sources/Features/KeepSettings/Stager.swift:12` | Phía file-system: `seededRoot` (thư mục `seeded` trong Caches) ở `:12`, `holdsSeed` ở `:25` (tìm marker theo byte trong file js/mjs/html/htm), `removeLeftoverSeeds` ở `:39`, `stage(...)` ở `:53` giải nén vào thư mục scratch rồi mới move vào chỗ, xoá `_metadata` của Web Store |
| `Sources/Features/KeepSettings/BackgroundHookPatcher.swift:39` | Pure function: `hookSeed(_:manifest:readFile:)` ở `:39` trả về các file cần ghi để seed chạy đầu background, tuỳ loại MV3 service worker (classic/module/importScripts), MV2 `scripts`, MV2 `page`; `directivePrologueEnd` ở `:119`, `insertingSeedTag` ở `:167` |
| `Sources/Features/KeepSettings/LegacySeedScrub.swift:32` | Dọn một lần ở launch các bản lưu có chứa seed của các bản app trước 2.0: tải lại `.crx` cho record từ store, xoá bản sao seeded với record khác; cờ `legacySeedScrubCompleted` ở `:19`; được gọi ở `Sources/App.swift238` |

Tham chiếu chéo: `BrowserProfile`/`BrowserProfiles` (bao gồm `blocked()`) ở
`Sources/Features/Shared/ChromiumBrowsers.swift:52`, `:71`, `:88`;
`StagedFolder.makeOwnerWritable` ở `Sources/Features/Shared/StagedFolder.swift:7`;
`logStorageError` ở `Sources/Core/HistoryStore.swift:5`.

## Trạng thái hiện tại

- Xong: toàn bộ pipeline đọc → snapshot → stage → seed → hook đều có code và có
  test riêng (`Tests/SeedScriptBuilderTests.swift`, `Tests/LevelDBReaderTests.swift`,
  `Tests/SnappyTests.swift`, `Tests/StagerTests.swift`,
  `Tests/BackgroundHookPatcherTests.swift`, `Tests/LegacySeedScrubTests.swift`).
- `LegacySeedScrub` là tác vụ một lần cho dữ liệu cũ; với người dùng mới không có
  gì để scrub và trả về nil ngay (`LegacySeedScrub.swift:32-34`).
- Không có phần nào "chưa": không có chỗ nào trong feature này bị vô hiệu hoá.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Đủ 9 file của feature.
ls Sources/Features/KeepSettings
# kỳ vọng: BackgroundHookPatcher.swift, ExtensionSettingsTransfer.swift,
# LegacySeedScrub.swift, LevelDBReader.swift, SeedScriptBuilder.swift,
# SettingsCarryOver.swift, Snappy.swift, Stager.swift, StoreSnapshotReader.swift

# 2. Điểm vào của luồng convert vẫn là SettingsCarryOver.apply, được gọi từ
#    ConverterViewModel đúng một chỗ.
grep -n "static func apply" Sources/Features/KeepSettings/SettingsCarryOver.swift   # :53
grep -n "SettingsCarryOver.apply" Sources/ConverterViewModel.swift                    # :373

# 3. Hai caller đặt pendingSettingsCarry: store link và batch queue.
grep -n "pendingSettingsCarry = SettingsCarry" Sources/App.swift Sources/Features/BatchConvert/ConversionQueue.swift
# kỳ vọng: Sources/App.swift424 và Sources/Features/BatchConvert/ConversionQueue.swift:392

# 4. Dọn seed sót lại ở launch, scrub một lần ở bootstrap.
grep -n "removeLeftoverSeeds" Sources/ConverterViewModel+Lifecycle.swift   # :17
grep -n "LegacySeedScrub.runOnce" Sources/App.swift                        # :236

# 5. Ngưỡng 5 MB và marker của seed.
grep -n "static let maxSnapshotBytes" Sources/Features/KeepSettings/SettingsCarryOver.swift   # :19
grep -n "static let seedMarker" Sources/Features/KeepSettings/SeedScriptBuilder.swift         # :13

# 6. Số test của từng đơn vị (đổi là tài liệu đã cũ).
grep -c "func test" Tests/SeedScriptBuilderTests.swift        # 12
grep -c "func test" Tests/LevelDBReaderTests.swift            # 16
grep -c "func test" Tests/SnappyTests.swift                   # 16
grep -c "func test" Tests/StagerTests.swift                   # 4
grep -c "func test" Tests/BackgroundHookPatcherTests.swift    # 23
grep -c "func test" Tests/LegacySeedScrubTests.swift          # 7

# 7. Chuỗi giao diện khớp với bảng copy.
grep -n '"settings.carry.too_large"' Resources/Localization/copy/copy-main.json   # :562
grep -n '"Bringing %lld saved settings over' Resources/Localization/vi.lproj/Localizable.strings   # :34
grep -n '"Settings stay behind: %@"' Resources/Localization/vi.lproj/Localizable.strings           # :232
python3 -I scripts/gen-copy.py --check    # "ok copy tables match the JSON (472 keys)"
```

Nếu bất kỳ lệnh nào ở mục 1–7 cho kết quả khác mô tả, tài liệu này đã lệch và
phải sửa trước khi dùng nó làm căn cứ.
