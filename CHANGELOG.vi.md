# Sổ tay hiện trường

Agent D dạo này làm gì, phi vụ mới nhất ở trên cùng.

## 2.0.0 — 2026-11-06

**Hai gương mặt, một con vịt.** Vibeduck được lột xác toàn bộ, còn mình học cách ẩn mình.

### Có gì mới
- **Diện mạo mới từ đầu tới chân.** Cửa sổ chính, Cài đặt, phần thiết lập, menu và mọi hộp thoại được thiết kế lại theo một bố cục gọn gàng, đẹp cả ở chế độ sáng lẫn tối. Ô thả file, thanh 6 bước, lúc giao xong hay gặp lỗi đều có chuyển động, và icon biết cử động ở những chỗ macOS cho phép.
- **Chế độ chính quy, mặc định.** Chữ rõ ràng, chú vịt không mũ. Vibeduck như một app tiện ích Mac chỉn chu.
- **Agent mode, khi bạn cần mình.** Bật công tắc trong Cài đặt → Chung: mình chạy vào, ngó quanh xem có ai không, đội mũ phớt, và cả app biến thành chuyến tuồn hàng từ Thành phố Chromium về Vùng Safari. Tắt đi thì mình bỏ mũ rồi chạy mất. Icon trên Dock và thanh menu cũng đổi theo.
- **Âm thanh.** Một đoạn nhạc ngắn khi mình đội mũ, tiếng đóng dấu khi giao hàng, tiếng chuông ở chế độ chính quy. Chỉ phát khi macOS đang bật "Phát hiệu ứng âm thanh giao diện người dùng".
- **Cài đặt gọn trong 4 tab.** Chung, Extensions, Nâng cao và Giới thiệu thay cho chồng card dài. Mỗi extension có hồ sơ chi tiết riêng: chữ ký, sandbox và trạng thái trong Safari.
- **English hoặc Tiếng Việt.** Hai lựa chọn rõ ràng; lần mở đầu tiên tự chọn theo ngôn ngữ của máy.
- **Mở Cài đặt Safari ngay từ màn hình giao xong.** Thẻ Chuyển đổi hoàn tất có nút đưa bạn thẳng tới extension, cùng một nhãn cho biết bản build được ký bằng team của bạn hay ký ad-hoc.
- **Hướng dẫn cho Mac chưa có tài khoản Apple.** Các bước đánh số để bật extension chưa ký trong menu Phát triển của Safari, kèm nút Mở Safari. Bạn mở được từ thẻ chuyển đổi xong hoặc trong phần thiết lập.
- **Lô chỉ hỏi một lần.** Trước khi lô bắt đầu, mình hỏi câu về chữ ký đúng một lần. Các mục lỗi có nút Thử lại mục lỗi, và log của từng mục chỉ cách một cú bấm.
- **Thông báo lỗi rõ hơn.** Lỗi được nói bằng lời dễ hiểu. Cần xem kỹ thì bấm Xem chi tiết để thấy toàn bộ log.
- **Dễ dùng hơn với bàn phím và VoiceOver.** Mỗi công tắc trong Cài đặt đều có tên và bật tắt được bằng phím Space. Khi trạng thái đổi, lúc hoàn tất hay tiến độ lô chạy, VoiceOver sẽ đọc lên, và chữ trạng thái ở chế độ sáng cũng dễ đọc hơn.
- **Chuyển đổi thẳng từ Web Store.** Dán liên kết Chrome Web Store bằng ⌘V, thả liên kết vào cửa sổ, hoặc chọn Tệp → Chuyển đổi từ liên kết Web Store…, rồi mình sẽ tải extension và chuyển đổi cho bạn.
- **Có gì mới, chỉ một lần.** Nâng cấp từ 1.x? Lần đầu mở 2.0, mình sẽ điểm lại những thay đổi. Trợ giúp → Có gì mới trong Vibeduck sẽ mở lại bất cứ lúc nào bạn muốn.

### Thay đổi
- **Cần macOS 13.5 trở lên.** Node 26 đi kèm cần macOS 13.5, nên máy chạy macOS 13.0 đến 13.4 sẽ không được đề nghị bản 2.0.
- Icon gốc của app giờ là chú vịt không mũ. Mũ phớt chỉ xuất hiện khi bật Agent mode.
- Code cũ không còn dùng đã được dọn, và bản Vibeduck Dev giờ tách hẳn khỏi app thật để thử nghiệm.
- **Chuyển đổi xong là hiện Chuyển đổi hoàn tất.** Lần nào chuyển đổi thành công cũng dẫn tới màn hình này, dù cửa sổ đang ẩn hay đang mở.
- **File của bạn vẫn là của bạn.** Vibeduck chỉ xóa những gì chính nó đã lưu trữ. Xóa một mục lịch sử sẽ chuyển bản gốc đã lưu trữ vào Thùng rác, và không có gì ngoài kho lưu trữ của app bị xóa.
- **Chuyển đổi lại không làm mất bản gốc.** Chuyển đổi lại một extension không còn xóa bản gốc mà nó được build từ.
- **Đủ mọi extension từ 1.x.** Sau khi nâng cấp, mọi extension bạn từng chuyển đổi đều có trong lịch sử, không bị sót.
- **Link từ web sẽ hỏi trước.** Link `vibeduck://` từ một trang web sẽ hỏi bạn trước khi cài hoặc gỡ bất cứ thứ gì. Nút Add to Safari trên trang store vẫn cài như trước, không hỏi.
- **Engine được ghim phiên bản.** Vibeduck dùng đúng một engine đã được kiểm thử, 1.18.0, thay vì tự lấy bản mới nhất. Engine chỉ được cập nhật cùng với các bản cập nhật app.
- **Hủy và Thoát dừng hết.** Hủy hay Thoát đều dừng mọi công cụ build mà chuyến chuyển đổi đã khởi chạy. ⌘Q giờ thoát hẳn Vibeduck; đóng cửa sổ cuối cùng thì app vẫn nằm trên thanh menu.
- **Mang cài đặt Chrome sang tối đa 5 MB.** Cài đặt lớn hơn sẽ bị bỏ qua và log sẽ ghi lại. Các bản sao cài đặt mà bản cũ đã lưu trữ cũng được dọn đi.
- **Node lên LTS hiện tại.** Node đi kèm là 26.13.0, và mọi bản tải về đều được đối chiếu với mã SHA-256 mà Node công bố.

## 1.6.3 — 2026-11-06

**Nhà an toàn mới.** Mình dọn chỗ để hàng ra khỏi cái Gist chật chội, chuyển về một kho public rộng rãi.

### Thay đổi
- Bản tải về và bản cập nhật giờ lấy từ [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases), repo public chứa mọi phiên bản mình từng phát hành. Bạn không cần làm gì cả: bản cập nhật này tự chỉ mình sang địa chỉ mới, còn địa chỉ cũ vẫn chạy cho những ai chưa kịp cập nhật.

## 1.6.2 — 2026-11-06

**Gỡ nốt mấy nút thắt.** Vài thứ đáng lẽ mình phải phát hiện trước khi rời nhà an toàn.

### Sửa lỗi
- **Cập nhật không cần bạn ra tay nữa.** Bấm Cài đặt cập nhật là bản cũ của mình thoát hẳn và bản mới tự chạy, thay vì trốn trên thanh menu cho tới khi bạn tự tắt. Chuyến chuyển đổi nào còn chạy ngầm cũng được dừng luôn.
- **Hồ sơ nhiệm vụ mở được rồi.** Cửa sổ của nó trước đây hiện ra bé tới mức không nhìn thấy.
- **Phần thiết lập đã nói tiếng Việt.** Danh sách các bước lần đầu vẫn là tiếng Anh dưới một tiêu đề tiếng Việt. Giờ đã được dịch, và nghe giống giọng mình.

### Có gì mới
- **Menu thanh menu cho đàng hoàng.** Bấm vào icon của mình trên thanh menu để xem hàng đã giao, Tuồn vào Safari, Đột kích Thành phố Chromium, Cài đặt, Hồ sơ nhiệm vụ, Kiểm tra cập nhật và Thoát (⌘Q).

## 1.6.1 — 2026-11-06

**Mũ mới, vẫn con vịt đó.** Nhìn mình giống vịt cao su thả bồn tắm mãi cũng chán, nên mình sắm một cái mũ phớt.

### Có gì mới
- **Ngụy trang cho ra dáng.** Logo giờ là mình đội mũ điệp viên. Bạn sẽ thấy nó trên Dock, thanh menu, extension Safari và bộ cài.
- **Mọi thứ biết chuyển động.** Trong lúc mình làm việc, bạn sẽ thấy thùng hàng chạy từ Thành phố Chromium về Vùng Safari. Tới nơi thì được đóng dấu, còn chuyến nào không qua được thì màn hình khẽ lắc một cái. Nếu bạn bật Giảm chuyển động, mình sẽ đứng yên.
- **Bộ cài là một hồ sơ mật.** Mở DMG ra là thấy tấm bản đồ có dấu TOP SECRET và một lộ trình nét đứt từ điểm nhận hàng tới nhà an toàn. Kéo mình qua vạch để vào Applications.
- **Một file cho tất cả.** Bản cập nhật giờ chính là file DMG bạn tải về cài tay, không còn gói cài đặt và không phải nhập mật khẩu admin. Nếu bạn vẫn đang dùng Viaduct OpenGUI 1.4.0, Sparkle sẽ báo có bản mới kèm link để bạn tự tải về.
- **Ghi chú cập nhật theo ngôn ngữ của bạn.** Khi app chạy tiếng Việt, cửa sổ cập nhật hiện sổ tay này bằng tiếng Việt.
- **Mình nói chuyện như người rồi.** Chữ trong app, hồ sơ nhiệm vụ, thông báo và cả sổ tay này đều được viết lại, đọc giống mình đang kể chuyện hơn là đọc hướng dẫn sử dụng. Gọi tắt mình là Agent D cũng được.

## 1.6.0 — 2026-11-06

**Mình chuyển về Vùng Safari.** Mình học tiếng Việt, để mắt tới hàng đã giao, và nhắc bạn trước khi giấy tờ hết hạn.

### Có gì mới
- **Tiếng Việt.** Mọi màn hình, menu và thông báo đều có tiếng Việt. Đổi giữa Theo hệ thống, English và Tiếng Việt trong Cài đặt → Chung. Nút Add to Safari theo ngôn ngữ của Safari.
- **Mình đi kiểm tra hàng đã giao.** Mình xem lại các extension đã chuyển đổi khi app mở, sau mỗi phi vụ hoặc lần ký lại, và cứ 6 tiếng một lần. Extension nào mất quyền sandbox, bị ký ad-hoc, hỏng chữ ký hay bị Safari quên mất, bạn sẽ nhận được thông báo và thấy chấm đỏ trên icon thanh menu. Bấm **Sửa tất cả** trong Cài đặt → Extensions là xong hết.
- **Báo trước khi giấy tờ hết hạn.** Mình nhắc bạn trước 30 ngày khi chứng chỉ Apple Development sắp hết hạn, và nhắc lần nữa nếu nó hết hạn thật, kèm các bước gia hạn trong Xcode. Khi có chứng chỉ mới, mình đề nghị ký lại toàn bộ.
- **Hồ sơ nhiệm vụ.** Một vòng giới thiệu ngắn những gì mình làm được. Tự mở một lần sau khi cập nhật, và mở lại lúc nào cũng được từ Trợ giúp → Hồ sơ nhiệm vụ hoặc Cài đặt → Giới thiệu.

### Thay đổi
- Màn hình chính giờ như một chuyến tuồn hàng: thả hàng vào, bấm Tuồn vào Safari, rồi xem lại ở Chuyến hàng gần đây. Nhập extension từ trình duyệt giờ gọi là **Đột kích Thành phố Chromium**.
- Ô thả file có thùng hàng thay cho mảnh ghép.
- Mục Giới thiệu cho biết mình là ai, Agent Duck, và không còn liên kết tới repository.
- Mình dọn bỏ mấy màn hình còn sót của gói trả phí cũ. Đằng nào cũng chẳng ai mở được.
- Phát hành chỉ cần một lệnh `scripts/release.sh`. Script kiểm tra bản cập nhật tải được mà không cần đăng nhập rồi mới công bố.

## 1.5.1 — 2026-11-06

**Chỉnh lại lớp ngụy trang.**

### Sửa lỗi
- Icon trên Dock giờ giống logo: màu xanh ngọc của mình trên nền than, không còn lớp kính làm nhạt màu.
- Cài đặt → Giới thiệu hiện đúng phiên bản thay vì cứ đứng ở "1.0.0".
- Kiểm tra cập nhật luôn đi đúng feed chính thức, kể cả khi settings còn sót một địa chỉ cũ.

### Có gì mới
- Mục Có gì mới trong Cài đặt → Giới thiệu, để bạn đọc sổ tay này ngay trong app.
- **Cài lại extension Safari** trong Cài đặt → Extensions. Dùng khi nút Add to Safari biến mất: nó đăng ký lại extension Safari của mình và mở cài đặt Safari để bạn bật lên.

## 1.5.0 — 2026-11-06 (phi vụ đầu tiên dưới tên Vibeduck)

**Tên mới, mặt mới.** Viaduct OpenGUI nằm vùng dưới cái tên **Vibeduck**, và học hết những gì Viaduct-CLI biết tới bản 1.18.

### Thay đổi
- Tên mới ở khắp nơi: app, extension Safari, menu, cửa sổ và bộ cài.
- Mặt mới: chú vịt có ô cửa hình vòm, trên icon app, thanh menu, extension Safari và bộ cài.
- Bundle id mới `com.smithwinter.vibeduck` và URL scheme `vibeduck://`.
- Lần đầu bạn mở, mình chuyển settings, lịch sử chuyển đổi và engine từ Viaduct OpenGUI sang, rồi cho app cũ vào Thùng rác.
- Gỡ extension giờ đi qua `--uninstall` của engine, nên dọn luôn login item mà engine cũ để lại cho các host app dùng native messaging.

### Có gì mới
- **Ký lại (Re-sign)** trong Cài đặt → Extensions, cho từng extension hoặc tất cả. Mình ký bằng chứng chỉ Apple Development của bạn, chỉ ký ad-hoc khi máy không có chứng chỉ. Quyền sandbox được giữ nguyên nên Safari vẫn tải được.
- Cảnh báo với extension mà Safari không chịu tải vì chữ ký mất quyền sandbox.
- Mục **Chuyển đổi nâng cao**:
  - Bản debug (`--debug`), kèm nút Xem log debug.
  - Đổi query của side panel (`--panel-query`).
  - Page script chạy trên mọi trang của extension (`--page-script`).
  - Lối tắt mở thư mục `~/.viaduct/page-scripts`.
- Extension Safari có đủ icon từ 16 đến 128 px.

### Sửa lỗi
- `scripts/re-sign.sh` giữ nguyên entitlements của từng extension, và trả lại bộ quyền Safari khi bị thiếu. Trước đây script làm mất chúng, nên Safari không tải những gì nó đã ký lại.

### Nếu bạn lên từ 1.4.0
- Sparkle cài 1.5.0 dưới dạng gói cài đặt vì bundle id đã đổi. macOS hỏi mật khẩu một lần.
- Safari coi extension của mình là extension mới. Bật nó một lần trong Safari → Cài đặt → Extensions.

## 1.4.0 — 2026-10-27 (hồi mình còn tên Viaduct OpenGUI)

- Giao diện native miễn phí cho Viaduct-CLI.
- Không paywall, không giới hạn 7 ngày.
- Nhập extension từ các trình duyệt Chromium.
- Chuyển settings của extension sang Safari.
- Tự động cập nhật qua Sparkle, feed appcast trên GitHub Gist.
- Bộ cài DMG có hình nền sắc nét trên màn hình Retina.
