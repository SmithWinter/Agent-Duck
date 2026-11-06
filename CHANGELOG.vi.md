# Nhật ký nhiệm vụ

Báo cáo hiện trường của Đặc vụ Duck, chiến dịch mới nhất ở trên cùng.

## 1.6.0 — 2026-11-06

**Chiến dịch Vùng Safari.** Đặc vụ Duck học tiếng Việt, đi tuần các extension đã giao, và báo trước khi giấy tờ của bạn hết hạn.

### Trang bị mới
- **Giao diện tiếng Việt.** Mọi màn hình, menu, hộp thoại và thông báo đều đã được dịch. Chọn Theo hệ thống, English hoặc Tiếng Việt trong Cài đặt → Chung. Nút Add to Safari của extension Safari theo ngôn ngữ của Safari.
- **Tuần tra hiện trường.** Vibeduck kiểm tra các extension đã chuyển đổi khi mở app, sau mỗi chuyến giao hàng hoặc lần ký lại, và mỗi 6 giờ. Nó phát hiện extension mất quyền sandbox, bị ký ad-hoc hoặc hỏng chữ ký, và extension mà Safari không còn nhận ra.
  - Có chuyện là có thông báo, kèm chấm đỏ trên icon thanh menu.
  - Nút **Sửa tất cả** trong Cài đặt → Extensions ký lại hoặc đăng ký lại mọi extension bị thương chỉ với một lần bấm.
- **Báo động giấy tờ hết hạn.** Vibeduck báo trước 30 ngày khi chứng chỉ Apple Development sắp hết hạn, và báo lần nữa khi đã hết hạn, kèm các bước gia hạn trong Xcode. Khi có chứng chỉ mới, Vibeduck đề nghị ký lại toàn bộ extension.
- **Bản tin nhiệm vụ.** Đặc vụ Duck, điệp viên nằm vùng trong Safari, giới thiệu những gì Vibeduck làm được. Tự mở một lần sau bản cập nhật này, và mở lại bất cứ lúc nào từ Trợ giúp → Bản tin nhiệm vụ hoặc Cài đặt → Giới thiệu.
- **Có gì mới bằng tiếng Việt** khi app chạy tiếng Việt.

### Thay đổi chiến thuật
- Màn hình chính giờ vận hành như một chuyến tuồn hàng từ Thành phố Chromium về Vùng hoạt động Safari: thả hàng vào, bấm Tuồn vào Safari, theo dõi thùng hàng vượt biên, rồi xem lại ở Chuyến hàng gần đây. Nhập extension từ trình duyệt giờ là **Đột kích Thành phố Chromium**.
- Ô thả file dùng icon thùng hàng thay cho mảnh ghép.
- Mục Giới thiệu hiển thị tác giả Agent Duck và không còn liên kết tới repository.
- Đã dọn tàn dư của gói trả phí cũ, như màn hình Pro và hạn mức miễn phí mà không ai mở được.
- Mỗi lần phát hành chỉ cần một lệnh `scripts/release.sh`. Script kiểm tra bản cập nhật tải được mà không cần đăng nhập rồi mới công bố.

## 1.5.1 — 2026-11-06

**Chiến dịch Vỏ bọc hoàn hảo.** Lớp ngụy trang đã hoàn tất.

### Vá lỗ hổng
- Icon trên Dock khớp với logo Vibeduck: màu xanh ngọc nguyên bản trên nền than, không còn hiệu ứng kính hay ám màu làm nhạt logo.
- Cài đặt → Giới thiệu hiển thị đúng phiên bản của app thay vì "1.0.0" cố định, kèm icon app.
- Kiểm tra cập nhật luôn dùng feed chính thức, kể cả khi settings của app còn sót một địa chỉ feed cũ.

### Trang bị mới
- Mục Có gì mới trong Cài đặt → Giới thiệu, hiển thị nhật ký này.
- Nút **Cài lại extension Safari** trong Cài đặt → Extensions: đăng ký lại extension Safari của Vibeduck và mở phần Extensions của Safari để bạn bật nó lên.

## 1.5.0 — 2026-11-06 (chiến dịch đầu tiên dưới tên Vibeduck)

**Chiến dịch Danh tính mới.** Viaduct OpenGUI nằm vùng dưới cái tên **Vibeduck**, với gương mặt mới và các tính năng của Viaduct-CLI đến bản 1.18.

### Thay đổi chiến thuật
- Tên mới: Vibeduck. App, extension Safari, menu, cửa sổ và bộ cài đều dùng tên mới.
- Logo mới: chú vịt có ô cửa hình vòm. Có mặt trên icon app, thanh menu, extension Safari và bộ cài.
- Bundle id mới `com.smithwinter.vibeduck` và URL scheme `vibeduck://`.
- Lần mở đầu tiên, Vibeduck tự chuyển settings, lịch sử chuyển đổi và engine từ Viaduct OpenGUI sang, rồi đưa app cũ vào Thùng rác.
- Gỡ extension giờ chạy qua `--uninstall` của engine, nên dọn luôn login item mà engine cũ để lại cho các host app dùng native messaging.

### Trang bị mới
- **Ký lại (Re-sign)** trong Cài đặt → Extensions, từng extension hoặc tất cả cùng lúc. Vibeduck ký bằng chứng chỉ Apple Development của bạn, chỉ ký ad-hoc khi máy không có chứng chỉ. Extension giữ nguyên quyền sandbox nên Safari vẫn tải được.
- Cảnh báo với extension mà Safari không tải được vì chữ ký đã mất quyền sandbox.
- Mục **Chuyển đổi nâng cao**:
  - Bản debug (`--debug`), kèm nút Xem log debug cho các extension đó.
  - Đổi query của side panel (`--panel-query`).
  - Page script chạy trên mọi trang của extension (`--page-script`).
  - Lối tắt mở thư mục `~/.viaduct/page-scripts`.
- Extension Safari có đủ icon từ 16 đến 128 px.

### Vá lỗ hổng
- `scripts/re-sign.sh` giữ nguyên entitlements của từng extension, và khôi phục bộ quyền Safari khi bị thiếu. Trước đây script làm mất chúng, nên Safari ngừng tải các extension đã ký lại.

### Chuyển căn cứ từ 1.4.0
- Sparkle cài 1.5.0 dưới dạng gói cài đặt vì bundle id đã đổi. macOS hỏi mật khẩu một lần.
- Safari coi extension Vibeduck là extension mới. Bật nó một lần trong Safari → Cài đặt → Extensions.

## 1.4.0 — 2026-10-27 (hồ sơ lưu trữ: Viaduct OpenGUI)

- Giao diện native miễn phí cho Viaduct-CLI.
- Bỏ paywall và giới hạn 7 ngày.
- Nhập extension từ các trình duyệt Chromium.
- Chuyển settings của extension sang Safari.
- Tự động cập nhật qua Sparkle, feed appcast trên GitHub Gist.
- Bộ cài DMG có hình nền sắc nét trên màn hình Retina.
