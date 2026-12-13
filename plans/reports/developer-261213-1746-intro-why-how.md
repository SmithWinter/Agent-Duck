# Developer report: cửa sổ Welcome nói WHY và HOW

- **Ngày:** 2026-12-13
- **Vai trò:** Developer
- **Scope:** copy của cửa sổ Welcome (`IntroView`), 3 SF Symbol đánh số bước, docs feature
- **Commit local:** `73293d87` — `fix(intro): explain why and how in the usage guide window` (chưa push)

## Diff

| File | Thay đổi |
|---|---|
| `Resources/Localization/copy/copy.json` | 7 key `briefing.*` đổi giá trị đúng bảng copy đã duyệt (28 dòng giá trị = 7 key × 4 biến thể std/agent × vi/en). Không thêm, không xoá key: vẫn 138 key, thứ tự key và format 2-space giữ nguyên. `briefing.window.title`, `briefing.header.title`, `briefing.action.cta` không bị đụng. |
| `Resources/Localization/{en,vi}.lproj/Copy.strings`, `Resources/Localization/{en,vi}.lproj/CopyAgent.strings` | Sinh lại bằng `python3 -I scripts/gen-copy.py`, 14 dòng mỗi file. |
| `Sources/Features/Intro/IntroView.swift` | Chỉ 3 chuỗi `symbol` trong `items`: `shippingbox.fill` → `1.circle.fill`, `building.2.fill` → `2.circle.fill`, `shield.lefthalf.filled` → `3.circle.fill`. Không sửa gì khác (không thêm `.fixedSize` cho subtitle, cấu trúc `IntroHeader`/`IntroItemCard`/`IntroCloseButton`, cửa sổ 560×620 giữ nguyên). |
| `docs/features/intro.md` | Viết lại mục mô tả Welcome (phụ đề nói lý do dùng, ba mục là ba bước gắn badge 1/2/3, nút giữ "Bắt đầu ngay"); sửa toàn bộ tham chiếu dòng đã lệch so với code hiện tại và cập nhật kỳ vọng của khối lệnh kiểm chứng; thêm một lệnh grep cho badge số. |

Nội dung WHY/HOW đúng từng ký tự theo bảng đã duyệt, gồm cả tên thẻ thả khớp
`main.drop.idle.title` ("Chọn hoặc kéo thả extension" / "Thả hàng vào đây" /
"Choose or drop an extension" / "Drop the goods here"). Không emoji, không tên
đối thủ trong artifact; mũi tên `→` chỉ là dấu phân cách đường dẫn UI như toàn
bộ copy khác của app.

## Verification

1. `python3 -I scripts/gen-copy.py`

```
ok Resources/Localization/en.lproj/Copy.strings (562 keys)
ok Resources/Localization/vi.lproj/Copy.strings (562 keys)
ok Resources/Localization/en.lproj/CopyAgent.strings (562 keys)
ok Resources/Localization/vi.lproj/CopyAgent.strings (562 keys)
```

2. `python3 -I scripts/gen-copy.py --check`

```
ok copy tables match the JSON (562 keys)
```

3. `bash scripts/test.sh` — xanh cả 4 bước (xcodegen, xcodebuild test, appcast
   writer, copy + localization gate). `xcodegen generate` không làm đổi
   `Vibeduck.xcodeproj`.

```
Test Suite 'All tests' passed at 2026-12-13 17:51:35.115.
	 Executed 1066 tests, with 0 failures (0 unexpected) in 38.925 (39.317) seconds
** TEST SUCCEEDED **

ok: appcast writer
ok: a dry run publishes nothing
ok: re-sign sweep continues past refusals and exits non-zero
ok copy tables match the JSON (562 keys)
ok: every String(localized:) literal has a vi entry
ok: every copy() literal has an entry in the copy JSON
ok: batch test picker + stats + reports + store id parser
all green
```

4. Toàn bộ lệnh trong mục "Cách kiểm chứng tài liệu này còn đúng" của
   `docs/features/intro.md` chạy lại sau khi sửa docs, kết quả khớp từng kỳ vọng
   ghi trong file: `:33, :36, :46, :56, :70` (IntroDecision), `:243, :251`
   (IntroView), `:5, :8, :20` (IntroRecords), `:695, :696, :699` và `:588, :589`
   (App.swift), 22/11 test, `:892`/`:1012` (copy.json), `:12`/`:82`
   (copy-whatsnew.json), `:19, :21, :23` (badge số), 562 key.

Không bước nào đỏ trong lần chạy này.

## Ghi chú

- Report này nằm ở commit riêng ngay sau commit code, vì nó phải ghi SHA của
  commit đó; thay đổi sản phẩm (copy + view + docs) gói trong đúng một commit
  `73293d87`.
- C11 (batch-test lấy mẫu từ store) không áp dụng: thay đổi không đụng đầu ra
  convert, ký, hay install.
- Không sửa `project.yml`, không thêm file mới vào `Sources/`, không đổi flow
  `IntroDecision`/`IntroRecords`/menu/Setup/WhatsNew.
