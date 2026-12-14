# Ngôn ngữ giao diện (Language)

App hỗ trợ hai ngôn ngữ giao diện: English và Tiếng Việt. App đọc ngôn ngữ một
lần duy nhất ở lúc launch (macOS chỉ áp override `AppleLanguages` ở lần mở tiếp),
cho nên đổi ngôn ngữ cần khởi động lại app. Riêng toàn bộ chuỗi có biến thể theo
agent mode đi qua một pipeline localization riêng, độc lập với ngôn ngữ.

## Hai pipeline localization

**Pipeline 1 — chuỗi có biến thể agent mode (bảng copy).**
Nguồn là các file `Resources/Localization/copy/*.json`, mỗi key có hai biến thể
`standard` và `agent`, mỗi biến thể có `en` và `vi`:

```json
"key": {"standard": {"en": "...", "vi": "..."}, "agent": {"en": "...", "vi": "..."}}
```

`python3 -I scripts/gen-copy.py` gộp các file JSON (theo tên, `copy.json` là
bảng gốc) và sinh bốn bảng `.strings` (xem header của `scripts/gen-copy.py`):

- `Resources/Localization/en.lproj/Copy.strings` — standard, tiếng Anh
- `Resources/Localization/vi.lproj/Copy.strings` — standard, tiếng Việt
- `Resources/Localization/en.lproj/CopyAgent.strings` — agent, tiếng Anh
- `Resources/Localization/vi.lproj/CopyAgent.strings` — agent, tiếng Việt

Đọc bằng `copy(_:mode:args:)` / `T(_:)` / `CopyText` trong
`Sources/Design/Copy.swift:39-71`: tra bảng `Copy` trước, nếu mode là agent thì
tra thêm bảng `CopyAgent`, key nào thiếu ở bảng agent thì dùng bản standard. Key
thiếu cả hai bảng thì trả nguyên key (để chỗ thiếu hiện ra ngay trên màn hình).
Bảng được đọc qua một `Bundle` bị pin vào thư mục ngôn ngữ của lần launch
(`CopyTables.bundle`, `Copy.swift:16-24`) để lookup không bị lệch khi ngôn ngữ hệ
thống khác ngôn ngữ app. Script từ chối một key thiếu ngôn ngữ hoặc lệch
placeholder giữa các ngôn ngữ/mode, và `--check` báo bảng đã sinh còn khớp
JSON không. Thư mục `copy/` không vào bundle (`project.yml:82-86` loại trừ
`copy/**`), chỉ các bảng `.strings` đã generate mới ship.

**Pipeline 2 — chuỗi chỉ một biến thể (bảng Localizable).**
Dùng `String(localized:)` với key là chính câu tiếng Anh, tra trong
`Resources/Localization/vi.lproj/Localizable.strings` (333 cặp key/value; tiếng
Anh không cần bảng vì key đã là tiếng Anh — `en.lproj` không có
`Localizable.strings`). Ví dụ điển hình: chuỗi lỗi của `Core` như "The archive
can't be read." (`Sources/Core/SafeUnzip.swift:36-46`).

**Khi nào dùng bảng nào:** chuỗi mà agent mode và standard mode phải nói khác
nhau (ví dụ `reveal.stamp.text`, `settings.tab.advanced`) bắt buộc vào
`copy/*.json` để có đủ bốn biến thể; chuỗi chỉ một cách nói duy nhất (thông báo
lỗi hệ thống, nhãn Shortcut) vào `Localizable.strings`. Sau khi sửa `copy/*.json`
phải chạy `python3 -I scripts/gen-copy.py`.

Hai pipeline được giữ khớp bằng `LocalizationParityTests`
(`Tests/LocalizationParityTests.swift`, 3 test: bảng `Copy`/`CopyAgent` và
`InfoPlist` đủ key ở cả en và vi; bảng tiếng Việt không còn nhắc tên cũ của sản
phẩm) và bằng bước cuối của `scripts/test.sh` (`python3 -I scripts/gen-copy.py
--check`).

## Chọn ngôn ngữ và khởi động lại

- `AppLanguage` (`Sources/Features/Language/AppLanguage.swift:9-76`): hai case
  `english`/`vietnamese` với nhãn tự ngôn ngữ ("English" / "Tiếng Việt", `:13-20`).
  Lựa chọn lưu vào `AppleLanguages` trong defaults domain của chính app
  (`apply()` `:62-64`), đọc lại qua `saved` (`:32-41`). `current` = đã lưu, nếu
  chưa có thì theo ngôn ngữ đầu của hệ thống, và `vi` thắng (`fromSystem`
  `:43-45`). `launchedWith` (`:57-60`) ghi lại một lần ở launch — dùng cho cả
  `CopyTables.bundle` và để so sánh với lựa chọn đang hiển thị.
- `locale` (`:70-76`) giữ nguyên region của máy (ví dụ UI tiếng Việt trên Mac
  region US vẫn hiển thị "hôm qua" theo ngày Việt Nam).
- UI: hàng "Ngôn ngữ" ở Settings → General là một `Picker` segmented
  (`Sources/SettingsView.swift:306-334`). Khi chọn khác `launchedWith`, hiện
  thêm hàng ghi chú "Ngôn ngữ sẽ đổi khi Agent Duck khởi động lại. Khởi động lại
  ngay để áp dụng." (`settings.general.language.restart_note`) với nút "Khởi động
  lại" (`settings.general.language.restart_now`) gọi `AppRelaunch.relaunch()`
  (`AppLanguage.swift:83-105`): mở bản app mới trước, chỉ `terminate` bản cũ sau
  khi macOS đã chấp nhận launch (nếu launch mới hỏng thì bản cũ vẫn chạy và hiện
  alert), có xác nhận nếu đang có conversion chạy
  (`AppDelegate.confirmQuitIfRunning`), và nút bị disable khi `vm.isRunning`.

## File chính

| File | Vai trò |
|---|---|
| `Sources/Features/Language/AppLanguage.swift:9-76` | `AppLanguage` — đọc/ghi lựa chọn, `launchedWith`, `locale` |
| `Sources/Features/Language/AppLanguage.swift:83-105` | `AppRelaunch.relaunch()` — mở bản mới rồi mới quit bản cũ |
| `Sources/Design/Copy.swift:12-71` | `CopyTables` (bảng + bundle bị pin theo ngôn ngữ launch), `copy()`, `T()`, `CopyText` |
| `Resources/Localization/copy/*.json` | Nguồn của pipeline copy (12 file) |
| `scripts/gen-copy.py` | Gộp JSON → 4 bảng `.strings`; `--check` chỉ kiểm tra |
| `Resources/Localization/vi.lproj/Localizable.strings` | Bảng `String(localized:)` tiếng Việt (en dùng key) |
| `Tests/LocalizationParityTests.swift` | 3 test giữ hai pipeline khớp nhau |
| `Sources/SettingsView.swift:306-334` | Hàng chọn ngôn ngữ và nút khởi động lại |

## Trạng thái hiện tại

- **Xong:** cả hai pipeline đều hoàn chỉnh — 595 key trong bảng copy khớp giữa
  JSON và các bảng `.strings` đã generate (`gen-copy.py --check` báo ok), và
  `LocalizationParityTests` xanh. Đổi ngôn ngữ qua Settings + relaunch hoạt động;
  không cần relaunch khi đổi agent mode.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo root.

```bash
# 1. Bảng copy đã generate khớp với nguồn JSON: 595 key, exit 0.
python3 -I scripts/gen-copy.py --check
# kỳ vọng: "ok copy tables match the JSON (595 keys)", exit=0

# 2. Bốn bảng sinh đủ ở hai thư mục ngôn ngữ; chỉ vi có Localizable.strings.
ls Resources/Localization/en.lproj Resources/Localization/vi.lproj
# kỳ vọng: en.lproj có Copy/CopyAgent/InfoPlist.strings;
#           vi.lproj có thêm Localizable.strings

# 3. Nguồn copy không vào bundle.
grep -n -A 3 'path: Resources/Localization' project.yml   # phải có excludes: copy/**

# 4. Test parity xanh: 3 test, 0 fail.
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd \
  -only-testing:VibeduckTests/LocalizationParityTests \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost 2>&1 \
  | grep -E 'Executed [0-9]+ tests|TEST SUCCEEDED'
# kỳ vọng: "Executed 3 tests, with 0 failures" và "TEST SUCCEEDED"

grep -c 'func test' Tests/LocalizationParityTests.swift    # 3
```

Nếu lệnh 1 đỏ, ai đó sửa `copy/*.json` mà chưa chạy `python3 -I scripts/gen-copy.py`;
lệnh 4 đỏ nghĩa là hai pipeline đã lệch nhau — sửa tài liệu này (và bảng copy)
trước khi dùng nó làm căn cứ.
