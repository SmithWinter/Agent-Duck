# Hướng dẫn sử dụng Agent Duck

Bộ hướng dẫn này dành cho **người dùng cuối** — bạn muốn chuyển extension từ Chrome
sang Safari mà không cần biết app viết bằng gì. Mọi thuật ngữ kỹ thuật (extension,
manifest, ad-hoc, engine, report) được giải thích ngắn gọn ngay chỗ dùng.

Agent Duck là app macOS native (chạy trên macOS 15 trở lên, cả chip Apple Silicon
lẫn Intel) biến một Chrome extension thành Safari Web Extension: app đọc extension,
chuyển mã cho Safari hiểu, build và ký bằng chứng chỉ Apple của chính bạn, rồi cài
vào máy. Engine chuyển đổi (`vibeduck-engine`) được đóng gói sẵn trong app, nên
không cần cài thêm Node.js hay gì khác, và chạy được cả khi không có mạng.

## Đọc theo thứ tự nào

| Bạn muốn | Đọc chương |
|---|---|
| Cài app lần đầu, xử lý cảnh báo của macOS, chuẩn bị chứng chỉ ký (Xcode tuỳ chọn) | [Cài đặt và lần chạy đầu](cai-dat-va-lan-chay-dau.md) |
| Chuyển một extension (kéo thả, link Web Store, nhập từ trình duyệt) | [Chuyển extension sang Safari](convert-extension.md) |
| Extension bị Safari "quên", chữ ký hỏng, cần ký lại hoặc gỡ bỏ | [Sức khoẻ, ký lại và gỡ cài](suc-khoe-ky-lai-go-cai.md) |
| Tất cả các mục trong Cài đặt, ngôn ngữ, chế độ Đặc vụ, phím tắt | [Cài đặt và chế độ](cai-dat-va-che-do.md) |
| Gặp lỗi: không ký được, Safari không nhận extension, log ở đâu | [Hỏi đáp và sự cố thường gặp](hoi-dap-su-co.md) |

## Cách đọc bộ hướng dẫn này

- Mỗi chương độc lập; bạn có thể đọc bất kỳ chương nào trước.
- Tên nút, tiêu đề và thông báo được trích dẫn nguyên văn tiếng Việt trong ngoặc
  kép — đó là đúng chữ bạn sẽ thấy trong app ở ngôn ngữ Tiếng Việt.
- Chỗ nào app đang có giới hạn hoặc chưa làm được, tài liệu ghi rõ trạng thái
  thật ("hiện chưa…") thay vì mô tả mong muốn.
- Nếu app của bạn đang ở ngôn ngữ English thì tên nút tương ứng nằm trong
  `Resources/Localization/copy/*.json` (cột `en` của cùng key).

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong thư mục gốc của repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Đủ 6 file của bộ user-guide, trong đó 5 chương được mục lục ở trên liên kết tới.
ls docs/user-guide
# kỳ vọng: README.md, cai-dat-va-lan-chay-dau.md, convert-extension.md,
# suc-khoe-ky-lai-go-cai.md, cai-dat-va-che-do.md, hoi-dap-su-co.md

# 2. Mỗi liên kết .md trong mục lục trên trỏ tới một file đang tồn tại.
grep -oE '\]\(([a-z0-9-]+\.md)\)' docs/user-guide/README.md | tr -d ']()' | sed 's/^/docs\/user-guide\//' | xargs -n1 test -f && echo "mọi liên kết đều đúng"

# 3. App yêu cầu macOS 15+ và engine đi kèm app (không cần Node runtime ngoài).
grep -n 'macOS: "15.0"' project.yml                       # kỳ vọng: macOS: "15.0"
grep -n "engine/vibeduck-engine" Sources/Conversion/NativeEngine.swift   # có trong bundle

# 4. Không có emoji trong bất kỳ file nào của bộ hướng dẫn.
LC_ALL=C grep -rn -e $'\xf0\x9f' -e $'\xe2\x98' -e $'\xe2\x9b' -e $'\xe2\xac' -e $'\xef\xb8\x8f' docs/user-guide/ || echo "sạch, không emoji"

# 5. Không có khẳng định nào nói app đã được Apple notarize.
grep -rniE "đã (được )?nota[r]ize|nota[r]ized" docs/user-guide/ || echo "sạch"
```
