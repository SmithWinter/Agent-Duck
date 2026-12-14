# Nhật ký hiện trường

Sổ phi vụ của Đặc vụ D, phi vụ mới nhất ở trên cùng. Đã nộp cho Chỉ huy Heron ở Tổng hành dinh Trạm Ao. Đóng dấu TUYỆT MẬT, nhưng bạn có quyền đọc. 🦆

## 3.0.20 — 2026-12-14

### Thêm
- **Đặc vụ D tuần toàn trạm** (`940f5233`, `ff8ff29e`, `6b024bde`, `f98c9920`, `8e7c27fa`): đặc vụ rốt cuộc đi qua mọi chốt từ một sân khấu dùng chung. Anh chào bãi thả một lần, nghiêng người ánh glow khi một phi vụ lơ lửng trên đầu, và vác kiện ngay lúc nó đáp; một phó đội 28 pt chạy tiếp sức cạnh loader, qua một chấm check xanh cho mỗi chặng xong; hàng giao đáp cùng confetti và tem phiên bản; phi vụ đổ cụp mũ anh; header kho hàng loạt có trạm trưởng pose theo tình hình lô, kèm lính gác 18 pt đứng im trên hàng đang chạy; briefing chào mừng mở màn bằng bước đi 0,95 giây; checklist lần đầu và header thiết lập mỗi nơi một người dẫn đường; và phiếu kiểm tra cập nhật có một hành khách 36 pt điềm tĩnh — mỗi kết quả có việc / chưa có / đổ vỡ một pose đứng. Reduce Motion cho cả đội nghỉ nghiêm tại chỗ với cross-fade 150 ms, còn cửa sổ bị che cho mọi vòng lặp giải tán.

## 3.0.19-beta — 2026-12-14

### Sửa
- **Khoang nâng cấp thay cho bảng dây** (`e20d3ec2`, `f6f31825`): hết dòng chữ chạy khi hàng về — Đặc vụ D nhận hàng ngay trên sân: kiện đồ mở theo đà hàng về, trang bị gắn vào khi kiện mở, mũ và kính hạ xuống lúc lắp, tem READY đóng khi trạm lên sóng trở lại. Reduce Motion giữ sân tĩnh và chỉ cross-fade giữa các chặng.
- **Lá cờ giấy chứng chỉ báo trước đường vòng qua App Store** (`c2eca23c`): trạm thiếu thùng Xcode đầy đủ nghe lời từ cả phiếu gia hạn lẫn banner — "Gia hạn chứng chỉ" mở trang App Store của crate, nên vòng vèo được báo trước khi đi.
- **Phi vụ đổ khai chặng khựng và lời thùng máy** (`8632e2b0`, `e74668d3`): thẻ lỗi mang chặng chạy khựng lại và mã thoát của crate, một nếp gấp kỹ thuật đóng sẵn giữ stderr của engine trong tầm tay, khung log căng một dải lỗi đỏ kèm nút chép riêng, và mỗi dòng stderr được đánh dấu để rắc rối của engine nổi bật giữa tiếng ồn.
- **Crate không thể trỏ tranh dán ra ngoài kho riêng của nó nữa** (`010722f5`): engine dò đường icon qua đúng một cổng flatten `..` trước khi đọc, nên manifest lệch không thể bê một bức tranh từ chỗ khác trên đĩa vào app xuất xưởng.
- **Script giấu dòng gãy sau byte NUL không còn lọt qua kiểm tra** (`5642042c`): kiểm tra sau convert đọc trọn nguồn và từ chối nguồn chở byte NUL, thay vì bảo lãnh cho phần đứng trước nó.
- **Mặt bằng store không còn tự sơn vòng tròn trong lúc chạy job** (`a60c8aff`): thẻ tiến trình chỉ tô lại chữ khi chữ thật sự đổi, nên observer của trang ngưng nổ trên vệt sơn của mình.
- **Phiên gửi hỏng không còn làm mất lời người trực tự viết** (`ca82ec81`, `8d72fa83`, `1122955e`): báo cáo đem lưu giờ mang tiêu đề, đoạn kể và bảng số của người trực — đúng các trường buổi phát lẽ ra phải mang — kể từ form lẫn từ thẻ lỗi; đường dẫn lưu nằm dòng riêng chọn được, VoiceOver nghe đọc to.
- **Cú điều khiển Gia hạn của giấy chứng nhận biết đường trên mọi trạm** (`f6c8485b`, `5f6b1a43`): trạm không có Xcode đầy đủ thì mở trang App Store thay vì im lặng, và tên nút gọi đúng việc nó làm.
- **"Tuồn lại chuyến này" không còn sáng khi một job đang nằm trên sàn** (`fcbfaead`): mục menu mờ đi đúng như cùng một lệnh ở phòng sau và ở dossier vẫn thế.
- **Briefing ca đầu không còn nói đè sheet nhập kho người trực vừa mở** (`a96d2e77`): nó chờ sheet đóng rồi mới lên sân.
- **Lượt tải store bị kẹt không còn giữ trạm trực suốt mấy ngày** (`818b8b91`): lượt tải chạy trên đường có biên, huỷ được, nút dừng với tới — yêu cầu kẹt kết thúc trong vài phút chứ không phải một tuần.
- **Lỗi ghi đĩa tại chỗ không còn đẩy buổi kiểm tra kế tiếp ra một tuần** (`818b8b91`): nó tự báo dưới tên riêng thay vì đeo phù hiệu "không tới store", và bảng phân ca giữ đúng.

### Thay đổi
- **Trạm nhận danh hiệu gọi mới** (`com.smithwinter.agentduck`, `b57f1bfc`): app, crate Safari bên cạnh và widget đều treo id mới, và mọi manifest gọi chúng bằng id cũng treo theo.
- **Hàng mới xuất kho mang dấu mới** (`c12abe0a`): một phi vụ chuyển đổi mới đóng gói app thành `com.agentduck.<extension>`. Thùng đã nằm trên kệ giữ nguyên dấu lúc nhập kho, và sổ vẫn ghi chúng là của trạm.
- **Tủ đồ đi theo trạm** (`d90cddca`): ca đầu tiên, quản kho bê toàn bộ preference đang ký dưới danh hiệu cũ sang danh hiệu mới, một lần — nên bảng điều khiển mở ra với cài đặt của người trực, không phải mặc định trắng. Thay đổi sau đó của người trực giữ nguyên.
- **Safari có thể ghi crate của trạm đang tắt sau bản cập nhật này**: danh hiệu đã đổi nên Safari coi crate của trạm như mới nhập kho. Bạn gạt lại trong phần cài đặt extension của Safari; đồ crate đang giữ có thể phải xếp lại.

## 3.0.16 — 2026-12-14

### Sửa
- **Mượt quét dọn sạch bãi thì gọi về** (`fe3e4554`): khi nút thử lại cất hết thùng hàng còn kẹt trên bãi, VoiceOver nghe tín hiệu tất-cả-đã-sạch thay vì banner chuồn lặng lẽ — giờ thành công gọi về đúng kiểu mà lần trượt vẫn gọi.
- **Huy hiệu nguồn và miếng vá sức khoẻ qua mặt kiểm tra trên nền riêng** (`55d82f50`): huy hiệu App Store và miếng vá sức khoẻ khâu màu nhấn lên mảnh nền đặc, nên chữ đạt AA trên kính Dark thay vì đọc được 4.35:1.
- **Chạy lại phi vụ tự hạ bảng thu hồi của nó** (`ebb3d52a`): dựng lại cùng extension trong cửa sổ thu hồi từng để tấm biển đếm ngược lơ lửng trên bãi chẳng còn cần nó. Phi vụ mới giờ tự đóng hồ sơ và hạ tấm biển — hết còn gì để thu, không phát thanh gì.
- **Bãi tối đèn không còn hồi sinh hồ sơ đã đóng** (`ebb3d52a`): hàng đậu trên volume chưa mount từng bị coi là biến mất khỏi bãi, nên vé thùng bị xé và volume quay lại thì thùng bị nộp như hàng mới — hoàn tác một lệnh thu hồi chỉ huy đã ký. Mượt quét giờ dùng đúng phép kiểm volume mà vòng health vẫn dùng.
- **Cột bãi chết không còn khai hàng là mất tích** (`ebb3d52a`): chiếc băng rỗng sót ở bãi từng được tính là "bãi còn đó", và hồ sơ đậu trên nó bị báo đã biến mất. Băng rỗng giờ đọc là vắng, hồ sơ giữ đúng trạng thái thật.
- **Dossier cửa sổ chính hết trưng hồ sơ cũ** (`7fc8ade3`): dossier từng được rút một lần lúc bấm, nên cái để mở qua một lần dựng lại cứ trưng tên và số cũ. Giờ nó đọc hồ sơ sống theo id, như phòng hậu cứ vẫn làm.
- **Bãi trống hết chớp tấm bảng trong lúc quét** (`7fc8ade3`, `e89a90f5`): bảng kiểm phi vụ đầu không còn nhấp nháy trước khi đếm xong native host, và dòng chữ dưới bãi trống chờ phép đếm rồi mới đổ lỗi cho bộ lọc.
- **Bãi trống trong lúc cửa sổ thu hồi nói thật chuyện đã xảy ra** (`7fc8ade3`, `a151d824`): gỡ thùng cuối cùng từng hạ bảng xuống lời chào phi vụ đầu — hoặc tệ hơn, "Không có thùng nào trong nhóm này." — trong khi tấm biển thu hồi còn đang nổi. Giờ nó nói thùng đã được dỡ và vẫn còn lấy lại được.

## 3.0.15 — 2026-12-14

### Sửa
- **Hàng về hưu đi thùng rác, không đi máy xay** (`c1ff40d5`): "Gỡ" giờ đưa app đã cài tới đúng thùng rác mà một nguồn đã lưu kho vẫn đi, thay vì xoá sổ thư mục tại chỗ — lần di chuyển thất bại hay đường dẫn cài mất tích đều được gọi về, không còn bị bỏ lại trên bãi trong khi hồ sơ đã rời sổ.
- **Cửa sổ thu hồi tự lên tiếng, và chỉ đọc cho hàng thật sự trở về** (`0992c932`): VoiceOver nghe cửa sổ xuất hiện, và kết quả thu hồi báo đúng những gì đã thật sự được lấy lại, không phải bản kê dựng nên cửa sổ.
- **Phi vụ gỡ trượt giữ hàng lại và điểm danh những đứa kẹt** (`4d7b6225`, `349edd15`): app mà lần gỡ hỏng để lại vẫn nằm trên bãi và trên sổ, kèm banner và công văn nêu tên; nút thử lại pulse khi trượt tiếp và gọi tên những hàng còn kẹt.
- **Lần gỡ không đụng hàng mà phi vụ mới vừa thả** (`b57091cb`): dựng lại cùng extension trong cửa sổ thu hồi đặt app mới về đúng chỗ cũ; lần gỡ giờ kiểm tra tên trên thùng trước khi ném đi, nên hàng mới giữ hàng của nó thay vì đọc "đã gỡ" vài giây sau khi phi vụ báo xong.
- **Thu hồi hết liệt một thùng hai lần** (`69bf4e5f`): bấm thu hồi sau khi phi vụ đã dựng lại sẽ đặt hồ sơ cũ cạnh hồ sơ mới — hai hàng cho một thùng. Thu hồi giờ đóng hồ sơ lặng lẽ khi một hồ sơ đang sống đã sở hữu app, và panel không phát thanh điều nó không lấy lại được.
- **Bộ lọc khớp trống gọi tên nhóm của nó** (`22d87088`): làm rỗng bãi bằng chip nguồn hết tuyên bố "Nothing needs attention." — cả hai cửa sổ giờ báo không có hàng nào trong nhóm đó, và query toàn khoảng trắng không còn bị tính là một lần lục tìm.
- **Một hồ sơ cho một hàng, hồ sơ đóng không mạo danh hàng khác** (`4d123714`): recovery giữ đúng một bản ghi mỗi app, và hồ sơ nộp cho một lần gỡ không còn đứng ra nhận app vẫn đang nằm trên bãi.
- **Báo cáo bị hiện trường phản bác thì bị gạch** (`d4b24388`): health bỏ mục báo "đã gỡ" khi đĩa nói ngược — hồ sơ không cãi với chứng cứ.
- **Danh sách lọc trống không phải bãi chưa từng đỗ hàng** (`191e8b46`): Settings hết tuyên bố chưa từng có hàng nào cập bến khi ô tìm kiếm không khớp — chỉ lịch sử thật trống mới đọc là phi vụ đầu, còn bộ lọc làm trống danh sách thì nêu rõ lý do.
- **Năm cặp đồng phục qua mặt kiểm tra AA trên nền đặc** (`22461c32`): huy hiệu trạng thái và huy hiệu thẻ khâu màu nhấn lên một mảnh nền đặc thay vì lên kính, số trên huy hiệu bước mặc đúng token chữ kèm vòng, chấm trang chưa chọn qua vạch 3:1, và scrim của lớp phủ chuyển đổi đậm lên để chữ trắng đạt AA ở cả 100% lẫn 85%.

### Thêm
- **Bản tin chào mừng là tour bốn trang** (`be65fa8c`, `4c62f123`, `73293d87`): phần vì sao và làm sao trong bốn trang, con dấu giữ chính giữa sân khấu theo từng khúc tour, và sổ tay hiện trường tự giải thích cùng một kiểu.
- **Danh sách kiểm tra lần đầu trên bảng trống** (`55f341b1`): panel chính trống mang một danh sách kiểm tra dắt qua phi vụ đầu tiên, thay cho vài dòng chữ trơ.
- **Hàng bị gỡ sau lưng trạm bị phát hiện** (`6acc408d`): health nhận ra extension bị xoá tay ngoài app và báo lên, thay vì đọc theo bản kê mà hiện trường không còn công nhận.
- **Hồ sơ đóng đưa ra cặp hành động ghi chú vẫn hứa** (`d66fdf5e`): khi app không còn trên bãi, dossier nộp đúng cặp nút — dựng lại từ nguồn đã lưu kho hoặc gạch hồ sơ — và menu hàng thay chỗ nút cũ bằng nút dựng lại.

## 3.0.14-beta — 2026-12-09

### Sửa
- **Hàng sau chuyển đổi đeo đúng tên mình trên mọi hiệu** (`fe65d37`, `f850000`): mọi dòng của trang chào — kể cả các dòng script của trang tự ghi đè khi Safari trả lời — cùng menu bar và tiêu đề cửa sổ đều mang tên extension; mật danh của template nằm lại trong ngăn kéo.
- **Template nhét hai appex bị chặn ngay ở cửa** (`9fee255`): setup đòi đúng một, như chính lính gác của engine, thay vì cho phi vụ đi rồi xem nó gục ngay lần chạy đầu.
- **Trang chào đeo đúng chân dung của extension** (`0119126`): Icon.png được điền icon của extension như route cũ vẫn làm — placeholder của packager không còn ra mở cửa.
- **Chân dung đúc không nổi không còn làm chìm phi vụ** (`9d2cbf2`): app vẫn được lắp với chân dung chung của hệ thống, và run kèm cảnh báo nêu tên file cùng dòng lỗi của chính công cụ — thay vì BUILD_FAILED kèm chỉ dẫn về Xcode chẳng dính dáng gì.
- **Ca cài chờ PlugInKit ghi sổ xong mới gọi về** (`166db38`): `pluginkit -a` chỉ đưa hồ sơ — exit 0 chẳng chứng minh gì, và hàng có thể bị đóng dấu "đã giao" trong khi Safari không có bản ghi. Ca cài giờ đọc lại appex từ sổ của daemon cho tới khi bản đã cài được liệt kê, đưa lại hồ sơ một lần giữa cửa sổ, và báo trượt kèm tên nếu cửa sổ đóng mà chưa có bằng chứng.
- **Nút Sửa kiểm tra bản ghi mới rồi mới ký kết** (`49d805f`, `23fe2c1`): một lần Sửa làm mới Launch Services trước, nộp mọi appex, rồi chỉ công nhận bản ghi có UUID nó chưa thấy trước khi nộp — ký lại thay bundle tại chỗ, nên bản ghi cũ trả lời read-back không còn bảo chứng cho chữ ký mới. Trượt thì nêu tên extension.
- **Các phi vụ song song giữ hồ sơ riêng** (`f0afdfa`): các job rời trạm trong cùng một giây từng ghi đè report của nhau — file mà một hàng trỏ vào có thể mô tả hàng của người khác. Thư mục hồ sơ của mỗi phi vụ giờ mang thêm một id ngắn cạnh timestamp.
- **Manifest đọc được thì nói đúng chỗ trục trặc** (`4d9cb57`): "manifest.json has no version" — hết "not valid JSON" cho một file đọc tốt nhưng thiếu một trường.
- **Template hỏng được gọi đúng bản chất: bản cài hỏng** (`5b33119`): template mất Info.plist hoặc appex báo cách cài lại app, không phải "thử lại" của route cũ.
- **Module mang `import.meta` hết nằm trong danh sách nghi phạm** (`bffed46`): parse check trước đây loại cả file; module salesforce-urls của SFDC Police thôi chặn phi vụ.
- **Đường tiến trình báo đúng các pha mà phi vụ thật sự chạy** (`948e83b`): hết trích một tiêu đề pha không còn tồn tại.
- **Một đoạn nhắn tiếng Việt thôi nêu tên tổ chức khác** (`9e2d7a6`): đã xoá khỏi bảng localization.
- **Trinh sát trên menu-bar cuối cùng cũng gọi về được** (`54fe1e5`): khi mọi cửa sổ đã đóng, cảnh "Đang kiểm tra…" nổi lên thành một panel nhỏ không giữ ai làm tù binh — lần check bắt đầu ngay khi cảnh lên hình. Trước đây cảnh đứng gác và giữ lần check sau lưng chính nó, lối ra duy nhất là gọi hủy một ca chưa từng bắt đầu. Hủy (bấm hoặc Esc) vẫn gọi hủy đúng một lần; báo cáo của chính ca check — có hàng mới, sạch, hay mất tín hiệu — tự hạ panel xuống.

### Thay đổi
- **Phi vụ không còn chờ xưởng dụng cụ cũ** (`9f2abaa`, `3d7efce`): bản lắp mặc định đọc thẳng host template dựng sẵn từ kệ — không xcodebuild, không chờ toolchain cũ; keychain không có dấu ký thì hàng vẫn xuất ad-hoc. `--packaging xcode` giữ route cũ trong túi sau, và thẻ Xcode giữ đúng việc cuối cùng của nó: đúc dấu Apple Development, mở từ nút "Open Xcode" của alert ký.
- **Setup soi đúng đồ nghề mà phi vụ cần** (`24fb5c3`, `5c60f3c`): checklist đi readiness của convert trước — binary engine, bố cục và stamp của host template, codesign hợp lệ — rồi truy cập đĩa, nút store, và ký trả phí là chặng tuỳ chọn duy nhất cuối. Bản cài hỏng chỉ rõ bộ phận nào trục trặc, kèm link cài lại và "Để sau" luôn mở, thay vì mai phục phi vụ đầu tiên.

## 3.0.13-beta — 2026-12-09

### Sửa
- **Alert "Đang kiểm tra cập nhật…" không còn trụ lại sau khi ca trực menu-bar kết thúc** (`3f29723`): khi không có cửa sổ nào trong tầm (ứng dụng khác đang ở trước), alert được nhận trước khi trình và chính kết quả ca kiểm tra hạ nó xuống — thay vì đứng sót lại sau thẻ kết quả. Một cú bấm nhầm vào ca đã xong cũng không còn huỷ nổi nó.
- **Bỏ qua hoặc "để sau" một bản giao hàng xoá dấu "có hàng chờ" trên menu** (`08b050c`): bản bị bỏ qua sẽ không bao giờ được đề nghị lại, nên chấm và dòng cập nhật ngừng hứa thứ tổng hành dinh đã buông.
- **Pill trạng thái đạt WCAG AA ở chế độ Sáng trên mọi máy trực** (`d5ea581`, `1591703`, `ea822db`): kệ Settings vẽ đúng nền đặc mà tỉ lệ tương phản của pill được ghim vào, và header dossier nằm trên một thẻ có inset đúng — không còn nền kính vẽ đậm hơn mức test đo.
- **Nút chính bị vô hiệu đọc ra là "ngoài ca", không phải một nút trống** (`6fb6560`): kiểu mờ 40% cả nút (gần đen trên teal, ~1.3:1) được thay bằng nền trung tính và chữ ash.
- **Chữ nằm trên nền teal nhạt đọc bằng cặp màu đậm hơn** (`b5ef114`, `3200594`): chip origin đang chọn, row agent-mode và bước đang mở ở Setup dùng `primaryText` — đúng cặp mà bảng màu giữ riêng cho nền đó.
- **Form báo cáo và dossier cuộn phần giữa, nút luôn với tới** (`381c016`, `3372309`): mỗi sheet một vùng cuộn — khối thống kê và báo cáo đầy đủ là preview bị cắt khung, không còn scroller lồng nhau nuốt con lăn.
- **Dòng cuối của log terminal luôn cuộn vào tầm nhìn** (`3d12001`): con trỏ giữ chỗ sau khi phi vụ ký kết nên đợt tiết lộ cuối có chỗ neo; sheet nhật ký cập nhật nằm trên nền canvas phẳng như mọi sheet (`0705021`), và mép panel đọc rõ ở chế độ Sáng (`7aadcb3`).
- **Card giao hàng ghim con dấu và tiêu đề, chỉ phần đuôi cuộn** (`9562eb7`): hai scroller không bao giờ lồng nhau, và lớp confetti không bao giờ chắn cú bấm vào nút.
- **Reduce Motion giữ các cross-fade** (`bcd1b28`, `bfdfd44`): cross-fade menu-bar và fade 150 ms của màn chào Setup vẫn chạy dưới Reduce Motion, chỉ bỏ scale và dịch chuyển; mọi animation nay đọc một nguồn motion (`a16afd7`).

### Thay đổi
- **Menu-bar còn một danh sách chuyển đổi duy nhất** (`1636aae`): submenu giao hàng trùng lặp biến mất, entry cập nhật được đánh dấu khi có bản chờ, và một lần kiểm tra không còn ép mở cửa sổ chính. Ô tìm kiếm mặc capsule kính chung (`aa811d4`), row Settings có divider và hàng phiên bản có nhãn (`0eb1988`), nút phá huỷ giãn theo row gọi nó (`80c90b9`).

## 3.0.12-beta — 2026-12-07

### Sửa
- **"Mở lại" khi có bản mới nay đóng app đều đặn** (`5d61fc7`, `0c20ba6`, `13ef780`): lần thoát bị từ chối được gửi lại tối đa 3 lần, cách nhau 5 giây, trước khi nhật ký giao hàng báo sẽ cài khi đóng app — thay vì nút bị "chết". Việc chờ rảnh của bản cập nhật và cơ chế hỏi khi thoát nay cùng đọc một sổ bận (gồm cả lô đang đậu/chờ), nên quit của Sparkle không đụng dialog bất ngờ giữa lúc cài.
- **Một đợt ký lại bị kẹt không còn khóa cửa mãi** (`0c20ba6`): cờ bận được trả ở mọi đường thoát (`defer`), không chỉ đường thành công.
- **Hàng App Store và native không còn đeo la-bàn "bản gốc"** (`f061207`, `fa05741`, `aea90b5`): hàng nước ngoài không có mark trừ khi hỏng thật, và dossier gọi ký lại theo origin ngay từ đầu — hàng ngoài nhận ghi chú từ chối ngay, thay vì nút sẽ lỗi vì chữ ký người khác.
- **Kệ ở Settings giữ một hình dạng ở mọi độ rộng** (`85622a6`): pill luôn neo phải, tên dài thì thu gọn, thay vì một số hàng bị gãy thẻ xuống dưới. Cửa sổ mặc định 820 pt, tối thiểu 720 pt.
- **Hàng mới chuyển đổi nay được ghi vào sổ của PlugInKit ngay khi cài** (`876dd56`): engine trước đây chỉ chạy `lsregister`, vốn không ghi appex vào cơ sở dữ liệu mà Safari đọc một cách đáng tin, nên hàng vừa chuyển đổi có thể bị thẻ đỏ "Chưa đăng ký trong Safari" cho tới khi Sửa. Engine nay ghi mọi appex bằng `pluginkit -a` trước `lsregister`, và nếu PlugInKit từ chối ghi thì ca cài bị báo lỗi thay vì báo thành công.

### Thêm
- **Setup tự đúc được con dấu ký** (`a9a2f9c`): trên máy có Apple ID trong Xcode nhưng keychain chưa có dấu "Apple Development" — trạng thái trước đây bị ký ad-hoc và đeo thẻ "Chưa ký bằng tài khoản Apple" — nút ở bước Tài khoản Apple nay build một project mồi với ký tự động, nhờ đó Xcode tự đúc dấu. Project mồi nằm trong thư mục tạm và bị xóa sau khi chạy; keychain quyết định thành công chứ không phải exit code của build, và nếu thất bại thì output của build hiện ngay bên dưới các bước làm tay trong Xcode.

## 3.0.11-beta — 2026-12-07

### Sửa
- **Pill origin thẳng hàng ở mọi list** (`ad26364`, `6613ff0`, `67430ae`): row record và row native nay dùng chung một cụm trailing (pill, pill trạng thái, slot menu) ở cả list chính lẫn Settings, nên pill trong nhóm App Store trộn không còn trôi. Chỉ row có vấn đề mới lùi sang trái — tín hiệu, không phải lỗi.
- **Bấm row native mở đúng pane** (`4f6d172`): deep link nay resolve tới `com.apple.ExtensionsPreferences`, có test kiểm bằng đúng URL.

### Thêm
- **Row native/App Store bấm được** (`ad26364`, `022c903`): mở Cài đặt hệ thống → Tiện ích mở rộng để bật/tắt extension — bấm full hàng (`contentShape`), subtitle vẫn được đọc qua `accessibilityValue`, có help bản địa hóa (`settings.extensions.native.open_help`).
- **Bộ lọc origin thành hàng chip số đếm ở cửa sổ rộng** (`ad26364`): `OriginFilterBar` hiện số từng nhóm theo cả ô tìm kiếm; cửa sổ hẹp vẫn dùng menu.

### Thay đổi
- **Chuyển động list mượt hơn** (`ad26364`, `8cbc0ae`): row vào list cascade với stagger tối đa 10 nhịp (`Theme.Motion.entranceDelay`/`rowEntrance`), mark trạng thái đổi symbol bằng `symbolEffect(.replace)` thật và đáp xuống bằng một cú `StampIn` một lần. Reduce Motion vẫn chỉ fade, không delay.

## 3.0.10-beta — 2026-12-07

### Sửa
- **Extension nhập từ Chrome convert được trên mọi máy** (`857a64f`, `a4ff821`, `fdbb51a`): hàng nhập từ trình duyệt là thư mục đã giải nén, engine cũ từ chối bằng "cannot read the archive". Thư mục nay là input hạng nhất: từ chối symlink, giới hạn 20.000 mục / 500 MB kiểm tra ngay trong lúc duyệt (không ghi gì trước khi qua), và từng mục kiểm tra lại lúc đọc (symlink đánh tráo, FIFO, file phình đều bị từ chối).
- **Thư mục không đọc được báo đúng là không đọc được** (`a15d492`): trước bị nhầm là thư mục rỗng nên báo input không hỗ trợ; nay báo hỏng kèm đường dẫn cụ thể.
- **Thẻ lỗi và log chạy kèm chi tiết của engine** (`857a64f`, test `18be674`): file nào, giới hạn nào — không còn một câu chung chung cho mọi lỗi.
- **Thẻ báo input không đọc được nay trung lập** (`fdbb51a`): không còn chữ "file archive" khi input là thư mục.
- **Lần chạy lại cưỡng bức không đụng tới phiên contract** (`a15d492`, test `bb6a87b`): retry `--force` bị chặn nếu phiên đó chưa từng nói contract JSONL.

## 3.0.9-beta — 2026-12-05

### Thêm
- **Pháo hoa cho batch giao đủ** (`0a9e79c`): khi cả hàng đợi xong xuôi, header panel stamp vào kèm một burst confetti một lần — cùng ngôn ngữ thẻ delivered của chạy đơn. Mỗi batch một phát, tắt khi Reduce Motion, key bằng token nên unmount muộn chỉ xoá burst của chính nó.
- **Intent re-sign báo lỗi từng extension** (`0a9e79c`): dialog nêu tên từng extension lỗi kèm error thay vì chỉ đếm số đã sửa (`ResignShortcut.Outcome` + summary thuần, có test).

### Sửa
- **Pill origin trong list gần đây canh phải lại** (`f6ffee6`) — cột pill không còn trôi sang trái ở tên dài.
- **Nút Hủy của log cập nhật sống lại** (`34e1e5a`): teardown của `presentLogPanel` từng nil closure hủy Sparkle của lượt tải nên nút bấm không ăn; giờ closure sống cùng lượt tải, chỉ mất khi tải hoặc phiên kết thúc. Panel cũng vừa nội dung hơn (`bef16f4`).
- **Batch giao đủ giữ được tiêu đề đóng và thực sự ăn mừng** (`bd51ae8`): panel chỉ được dựng sau khi batch kết thúc nên `onChange` cũ không bao giờ chạy — và `StampIn` còn `opacity(0)` giấu luôn cả title. Queue giờ ghi nhận phát ăn mừng đang chờ và chuyển cho đúng một panel.
- **Clause số đã sửa bản Việt hiện đúng** (`809164e`): `String(localized:)` tra `Int` theo `%lld`, entry key `%d` là chết. Có test parity ghim.
- **Phase kịch bản engine của CI chạy dưới `env -i`** (`7c6f00a`): env thừa kế từ xcodebuild làm SwiftPM báo duplicate-output chỉ thấy trong xcresult. CI còn biên dịch sẵn gói engine thành step riêng và upload xcresult khi fail (`978e0a5`, `24050a3`, `93a19c4`, `2b40ab3`, `d32c019`).

### Thay đổi
- **Bỏ nhánh macOS 13/14 đã chết** (`2137986`) — gập 9 nhánh else của `#available` từ khi sàn lên 15.0; README không còn hard-code số test dễ trôi.

## 3.0.8-beta — 2026-12-05

### Thêm
- **Nhật ký giao hàng kiểu terminal** (`e6514b2`, `9158976`): cảnh cài bản mới giờ chạy như terminal — mỗi pha một dòng `$`, dòng `Đã gom được N%` nhích từng phần, và khi việc mở lại bị hoãn vì đang có đơn thì log nói thẳng `$ Đợi đơn đang giao xong đã…` thay vì im lặng như nút chết. Lần cập nhật extension cũng stream vào cùng một sheet log (nút Nhật ký ở Settings). Các dòng hiện từng cụm 4 dòng với con trỏ block nhấp nháy; Reduce Motion thì trải phẳng cả log ra ngay.

### Sửa
- **Row extension của App Store / bên thứ ba không còn tick xanh** (`078dcfb`): cạnh pill origin, tick xanh đọc như "chính app này đã convert". App ngoài có vấn đề vẫn hiện cảnh báo; VoiceOver vẫn đọc trạng thái qua một nhãn ẩn.
- Batch sửa của executor (`04d89f3`, `9e604e8`) + vòng PM (`3f5a907`): dòng phần trăm bị `{0}` nguyên văn (giờ là `%@%%`), hoãn mở lại quá 30 phút không còn để panel bảo sai, nút cancel chỉ sống trong pha download, đóng panel nổi không còn làm mất UI của cảnh cài, task reveal tự dừng khi đã bắt kịp log.

## 3.0.7-beta — 2026-12-04

### Thay đổi
- **macOS tối thiểu 15.0** (`project.yml` deploymentTarget + `LSMinimumSystemVersion` của app/extension/widget, regen plist bằng xcodegen) — quyết định sản phẩm 2026-12-04; từ 15.0 mọi máy chạy được app (kể cả Intel 15–26) đều thoả sàn Xcode 16 của R-05 (cần 14.5+). CI đổi runner `macos-14` → `macos-15` và thêm step chọn Xcode 26 trên image (`3fc7e1d`) vì default Xcode 16.4 không compile được symbol của SDK 26 (`Glass`/`.glassEffect`).

### Thêm
- Widget Notification Center (F-04: `Widget/`, `Sources/Core/WidgetSnapshot.swift`, target mới trong `project.yml`) — `18ac7b0`.
- Dock progress/badge khi batch chạy, App Intents mới + menu "Recent conversions" (`b61b81d`); export/import settings + diff carry-over trên thẻ delivered (`f4e48fe`, `7836a8d`).

### Sửa lỗi
- F-01: Fix All đi đúng đường register + claim busy đồng bộ (`e88fa01`, `d3fdb2f`, `654a18a`); F-02: từ chối download vượt cap sớm + timeout (`2b31f96`).
- Menu-bar cross-fade khi đổi trạng thái và khôi phục opacity khi fade bị ngắt (`18a2a04`, `11ec994`, `23ae296` + `Tests/MenuBarFadeStateTests.swift`).
- Wave 4: fade content swap ở sheet/banner (`1dfda7e`), accent line sidebar động (`27b1da7`), sweep Reduce Motion 113 site fix 5 chỗ (`269eb01`), shake cho hàng batch fail (`eea8def`).

## 3.0.6-beta — 2026-12-01

### Sửa lỗi
- **Cửa sổ on-top khi mở từ ngoài app** (`Sources/Features/Shared/ActivationPolicy.swift` — `beginPresentation()`/`present(_:)`/`needsHold(for:isActive:)`, `Sources/SettingsWindowController.swift` — `MainWindow.show`, `Sources/App.swift` — `applicationShouldHandleReopen`) — presentation hold giữ `.regular` cho tới khi activation landed (deadline 3s nếu không), để policy không bị hạ về `.accessory` giữa chừng; `activate` dời khỏi pass của status-menu action; reopen trả `true` khi app đang ẩn để hệ thống vẫn unhide. Test: `Tests/ActivationPolicyTests.swift`, `Tests/MainWindowTests.swift`.

## 3.0.5-beta — 2026-12-01

### Thêm
- **Section theo nguồn gốc + header gập được** (`Sources/Features/Shared/ExtensionListFilter.swift` — `OriginSection`/`sections`/`groupedByOrigin`, `OriginLabel.swift` — `ExtensionOrigin.sectionKey`, copy key `settings.extensions.section.*`) — cả hai danh sách extension (`Sources/UserModeView.swift` `RecentConversions`, `Sources/SettingsView.swift`) render mỗi nhóm một section có nhãn (của app → đã convert → App Store → native); mỗi header là một Button gập nhóm lại (`collapsedOrigins: Set<ExtensionOrigin>`, chevron xoay, an toàn với VoiceOver). Test: `Tests/ExtensionListFilterTests.swift`.
- **Liquid Glass mở rộng** (`Sources/Theme.swift` `View.liquidGlass`) — khung step + ô icon (`PhaseStepper.swift`), thẻ queue (`WorkspaceGrid.swift`, `ConversionQueueView.swift` `RaycastCard(glass:)`), danh sách Chrome import (`ChromeImportView.swift`), thẻ setup (`SetupView.swift`); chip nhỏ và hàng hover cố tình giữ phẳng.
- **Lượt motion** (`Sources/Features/Animation/Motion.swift` — `Drift`/`SheetEntrance`, `MainMotion.swift`) — vùng thả pulse + glyph pulse + crossfade title (`UserModeView.swift`, `MainCards.swift`, `DropGlyph.swift`), tick phase `bounceSymbol` + `PercentLoader` đếm số (`PhaseStepper.swift`, `Components.swift`), knob toggle `Pulse` (`Theme.swift` `SwitchFace`), cue `.reveal` khi thả file được nhận, empty state `Drift`, icon menu bar bounce bằng `CAKeyframeAnimation` khi có badge update (`StatusItemController.swift`), sheet vào bằng `SheetEntrance` (`ExtensionDetailSheet`, `UninstallConfirmSheet`, `CertificateExpiryDialog`, `StoreButtonPromptSheet`), cửa sổ mở bằng fade + settle 97% (`SettingsWindowController.swift` `MainWindow.animateOpen`, bỏ qua khi cửa sổ đã hiện / Reduce Motion / test host). Tất cả one-shot, chỉ transform/opacity.

### Sửa lỗi
- Title crossfade ở vùng thả được `accessibilityHidden` theo hướng đang ẩn (VoiceOver không đọc cả hai); `StatusItemController.lastBadge` được seed lúc install nên bản update đã có sẵn từ trước không làm icon nảy lúc mở app.

## 3.0.4-beta — 2026-11-30

### Thêm
- **Phân loại nguồn gốc 4 nhóm** (`Sources/Features/Shared/ExtensionRecovery.swift` — `ExtensionOrigin.classify(bundleID:hasMASReceipt:ownBundleID:)`: own id → prefix đã convert → MAS receipt → native; `Found.origin`, `NativeExtensionEntry.origin`, `ConversionRecord.installedOrigin` cache theo path và được clear khi scan và khi cài đè) — dòng render qua `OriginLabel.swift` (của app = `app.badge` xanh lá, App Store = `bag` xanh dương), danh sách sort theo `origin.sortRank` rồi thời gian, `ExtensionListFilter.OriginFilter` + `OriginFilterPicker` lọc cả hai danh sách theo nhóm. Test ở `Tests/ExtensionRecoveryTests.swift` / `ExtensionListFilterTests.swift`.
- **Animation cho danh sách** — transition khi dòng thêm/bớt, `contentTransition(.numericText)` cho badge đếm, hover spring; tất cả qua `Theme.Motion.pick(_:reduceMotion:)` (`Sources/SettingsView.swift`, `Sources/UserModeView.swift`).
- **User driver cập nhật riêng** (`Sources/UpdaterUserDriver.swift`, nối vào `Sources/Updater.swift` bằng `SPUUpdater(hostBundle:applicationBundle:userDriver:delegate:)`) — UI cập nhật bằng NSAlert với chữ của app (key `updates.*` trong `copy-sheets.json`); alert "không có bản mới" chỉ nêu bản đang chạy. Kênh beta vẫn chỉ bật khi toggle qua `feedURLString(for:)` (`Tests/UpdateChannelTests.swift`).

### Thay đổi
- Deployment target macOS 14.5 (`project.yml`, đã regen plist/pbxproj) đi kèm sàn Xcode 16; appcast có `sparkle:minimumSystemVersion` lấy từ app đã build.

## 3.0.2 — 2026-11-28

### Thêm
- **Nút làm mới + nhãn nguồn gốc trên danh sách extension** (`Sources/SettingsView.swift`, `Sources/UserModeView.swift`, `Sources/Features/Shared/OriginLabel.swift`, `Sources/Features/Shared/ExtensionRecovery.swift` scanNative/readHost, `Sources/ConverterViewModel+Lifecycle.swift` refreshExtensions/refreshNativeExtensions, `NativeExtensionEntry`) — nút làm mới quét lại thư mục cài đặt (prune + recovery + quét native + rescan health, toàn bộ off main actor); mỗi dòng có OriginLabel (đã convert = mũi tên xoay teal, native = safari mờ); các host native hiện thành một nhóm có nhãn riêng, không action, được lọc bởi cùng search/bộ lọc với các dòng đã convert (`ExtensionListFilter.native`). Copy key ở `Resources/Localization/copy/copy-settings.json` (478 key, gen-copy --check xanh).

### Sửa lỗi
- **Treo "Khắc phục tất cả" / ký lại** (`Sources/Core/ProcessSupervisor.swift`, `Sources/Features/Health/BulkActions.swift`) — một run đã dừng nay được force-finish ở timeout + forceFinishDelay kể cả khi child đang kẹt ở chỗ SIGKILL không tới được (bỏ pipe, coi như đã exit, vẫn giao completion; reap WNOHANG để queue supervisor không bao giờ block; child còn sống được reap bằng một thread zombie-reaper riêng; wait của runSync có bound và force-kill khi hết hạn). Mỗi bản ghi trong resignAll/fixAll và mỗi lần ký lại đơn lẻ được bọc trong `withDeadline(recordDeadline = 15*60)` — race qua một one-shot continuation gate (task group thì vẫn đợi child không cancel được); bản ghi quá trần được settle bằng `abandon` (tắt spinner của dòng, dời bar qua lát của nó, báo lỗi) nên `resignBusy` không thể kẹt true mãi. Có test ghim trong `Tests/ProcessSupervisorTests.swift` và `Tests/BulkActionsTests.swift`.
- **Quét off-main khi làm mới** (`Sources/ConversionHistory.swift` pruneDeletedAsync, `Sources/ConverterViewModel+Lifecycle.swift`) — `ExtensionRecovery.scan` chạy trong `Task.detached`, prune nhận sẵn set `found`; không còn walk thư mục trên main actor. Có test ghim trong `Tests/HistoryStoreTests.swift`.
- **Đọc origin rẻ trong row body** (`Sources/Features/Shared/ExtensionRecovery.swift` installedOrigin) — một lần đọc Info.plist qua `isNative(appAt:)`, không walk PlugIns.
- **Không bao giờ signal pid đã reap** (`Engine/Sources/EngineCore/Subprocess.swift`) — PidRegistry lưu (pid, FinishFlag); forwardingTargets tách pid còn sống (signal cả group) với pid đã reap (chỉ group, sau khi qua `kill(-pid, 0)`). Có test ghim trong `Engine/Tests/EngineCLITests/SubprocessTests.swift`.
- **Đọc plist WebExtensions của Safari một lần mỗi health check** (`Sources/Features/Resign/ExtensionResigner.swift` readSafariWebExtensionsPlist + disabledAppex(in:plistData:)) — việc đọc nằm sau TCC App Data. Có test ghim trong `Tests/ExtensionResignerTests.swift`.
- **Swap cài đặt atomic** (`Engine/Sources/EngineCore/Packaging.swift` installSwap + seam InstallFileOps) — copy sang thư mục staging cạnh đích rồi replaceItemAt/moveItem; lỗi thì xóa staging và giữ nguyên bản cài trước. Có test ghim trong `Engine/Tests/EngineCLITests/PackagingTests.swift`.

### Test
- `bash scripts/test.sh` — all green: 851 test app, 0 lỗi, cộng mọi gate (xcodegen, appcast writer, release dry run, re-sign sweep, copy tables 478 key, localization 348 key vi, batch-test picker).
- `cd Engine && swift test` — 298 test, 0 lỗi, 3 skip.

### Tài liệu
- `docs/user-guide/cai-dat-va-che-do.md` cập nhật nút làm mới và nhãn native/converted; báo cáo pre-publish executor + QC pass ở `plans/reports/prepublish-executor-20261128.md` và `plans/reports/prepublish-qc-20261128.md` (verdict SHIP).

## 3.0.1 — 2026-11-26

### Thêm
- **Phân biệt native / đã convert** (`Sources/Features/Shared/ExtensionRecovery.swift`, `Sources/Features/Health/`, `Sources/Features/Resign/ExtensionResigner.swift`) — extension native của Safari được nhận ra và tách riêng khỏi extension đã convert trong quét, health và ký lại; nó có pill trạng thái kèm lý do không ký lại được (key copy ở `Resources/Localization/copy/copy-settings.json`), và `scripts/re-sign.sh` từ chối luôn bundle native. Có test ghim trong `Tests/ExtensionRecoveryTests.swift`, `Tests/ExtensionResignerTests.swift`, `Tests/BulkActionsTests.swift`, `Tests/ExtensionHealthMonitorTests.swift`.

### Gỡ bỏ
- **`Sources/Features/CommandPalette/` và `Sources/Core/CommandRegistry.swift`** — Bảng điều khiển ⌘K đã ngừng hoạt động; mọi lệnh đã có chỗ trực ở thanh menu, cửa sổ chính hoặc Cài đặt.

### Sửa lỗi
- **`BatchConvert.accept`** (`Sources/Features/BatchConvert/BatchConvert.swift`) chỉ reset view model sau khi `ConversionQueue.start` trả về true, nên lô bị từ chối không còn xoá thẻ Delivered thành cửa sổ trống. Có hai test ghim trong `Tests/ConversionQueueFlowTests.swift`.
- **`AdvancedSettingsPage.pageScriptsFolderCaption`** vẫn render thư mục đã resolve qua placeholder `%@` của subtitle, nhưng khi thư mục đó là thư mục trước đổi tên thì chuyển sang copy chung `subtitle_legacy` thay vì in đường dẫn cũ. Có test ghim trong `Tests/PageScriptsDirectoryTests.swift`.
- **`IntroWindowChrome.clampedSize`** (`Sources/Features/Intro/IntroView.swift`) kẹp cửa sổ Welcome và What's New theo `NSScreen.visibleFrame`, các nút luôn trong tầm với trên màn hình thấp. Có `Tests/IntroWindowChromeTests.swift`.
- **Welcome card cuộn được** (`Sources/Features/Intro/IntroView.swift`) — `IntroItemCard` nằm trong `ScrollView` với frame `maxHeight: .infinity` (cùng pattern với `WhatsNewView`), nên CTA luôn với tới được trên cửa sổ rất thấp.
- **Footer của `ConversionQueueView`**: candidate ngang của `ViewThatFits` không còn `Spacer`, nên cửa sổ hẹp thực sự xếp dọc các nút thay vì cắt chữ; nút Mở Safari bỏ `.defaultAction`, nên Return không còn mở Safari rồi đóng kết quả của lô đã xong.
- **`ConversionPipeline.userRunTimeout`** (`Sources/Conversion/ConversionPipeline.swift`) — chuyển đổi của người dùng nay chạy qua `TimedConversionEngine` với deadline 20 phút, bằng với `ExtensionUpdater.rebuildTimeout`, nên engine bị kẹt cũng nhả slot `CLILease` thay vì giữ đến khi tắt app. Có test ghim `testUserConversionRunsUnderADeadline` trong `Tests/ConversionPipelineTests.swift`.
- **`HistoryStore.open`** (`Sources/Core/HistoryStore.swift`) — khi `moveAside` cũng lỗi thì lần chạy đó mở read-only và không ghi gì, thay vì settle một history rỗng đè lên file không đọc được. `moveAside` nay trả `Bool` và nhận mốc `now`. Có test ghim `testUnreadableHistoryThatCannotBeMovedAsideIsLeftUntouched` trong `Tests/HistoryStoreTests.swift`.
- **`RaycastPrimaryButtonStyle`** (`Sources/Theme.swift`) — đọc `\.isEnabled` và mờ xuống 0.4 như style tertiary, nên nút chính bị disabled (ví dụ "Khởi động lại ngay" giữa lượt chuyển đổi) không còn trông như bấm được.
- **Giới hạn capture của `ProcessSupervisor`** (`Sources/Core/ProcessSupervisor.swift`) — output của tiến trình con được giới hạn 256 KiB, giữ đầu và cuối (`appendCapped`). Có test ghim `testCapturedOutputIsCappedKeepingHeadAndTail` trong `Tests/ProcessSupervisorTests.swift`.
- **Quit guard + tải từ store** (`Sources/App.swift`) — `applicationShouldTerminate` nay kiểm cả `WebStoreDownloadState.shared.isDownloading`, và khi thoát thì gọi `WebStoreDownloadState.shared.cancel()` ngay sau `ExtensionUpdater.cancelAllRunningUpdates()`.
- **VoiceOver value của nút gạt glass** (`Sources/Theme.swift`) — `.accessibilityValue` nay đọc key "On"/"Off" đã dịch thay vì chuỗi tiếng Anh cố định.
- **Nhãn accessibility** — toggle extension trong mục nhập Chrome (`Sources/Features/ChromeImport/ChromeImportView.swift`) mang tên extension; ô thư mục page-script (`Sources/Features/Settings/AdvancedSettingsPage.swift`) mang title của nó.
- **`scripts/test.sh`** — tự truyền `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` khi `/Applications/Agent Duck.app` tồn tại, nên gate trong tài liệu chạy xanh trên máy dev có app cài sẵn.
- **`scripts/re-sign.sh`** — bundle bị từ chối hoặc lỗi nay `return 1` thay vì `exit 1`; lượt quét tiếp tục với app sau, và script thoát mã lỗi ở cuối, đếm số app bị bỏ qua. Có test ghim `scripts/test-resign-refusal.sh`.
- **`ExtensionResigner.isRegistered`** (`Sources/Features/Resign/ExtensionResigner.swift:343`) — listing rỗng của `pluginkit -m -i` nay chỉ tính là "chưa đăng ký" khi exit code 0 và sau khi hỏi lại 2 giây vẫn rỗng (`isUnregisteredListing` ở `:332`, có test ghim `testUnregisteredListingRequiresACleanEmptyAnswer` trong `Tests/ExtensionResignerTests.swift`); tool lỗi vẫn fail-open. **`ExtensionHealthMonitor.scan(confirming:)`** (`Sources/Features/Health/ExtensionHealthMonitor.swift:90`) — một kết quả `notRegistered` ở lần quét đầu được giữ lại và phải qua một lần quét xác nhận sau 5 giây mới vào `issues`, nên một cửa sổ rescan của PlugInKit không còn dán pill sai "chưa bật trong Safari" trong tới 6 giờ. Điều tra ở `plans/reports/investigation-not-turned-on-pill-20261126.md`.

### Thay đổi
- **`Sources/Design/Components.swift`** — `PrimaryButtonStyle` / `SecondaryButtonStyle` nay là typealias của `RaycastPrimaryButtonStyle` / `RaycastTertiaryButtonStyle`; hai struct style trùng lặp đã bị xoá.
- Xoá `Theme.Motion.durationFast` / `durationDeliberate` không dùng (`Sources/Design/Tokens.swift`).

### Test
- `testSecondRunWhileOneIsActiveThrowsAlreadyRunning` (`Tests/BundledEngineTests.swift`) ghim đường `alreadyRunning` của bundled engine.
- `testOffPoolCancelDropsTheAnswerButLetsTheWorkFinish` (`Tests/ProcessSupervisorTests.swift`) ghim ngữ nghĩa huỷ off-pool: huỷ sau khi attach làm mất answer qua `CancellationError` nhưng work vẫn chạy đến cùng.

### Tài liệu
- Các fix tăng cứng nằm trong bản 3.0.0 mà chưa có mục riêng (timeout từng tool ở đường ký lại, probe ký có giới hạn, race bấm đúp ở Ký lại tất cả / Sửa tất cả) nay đã được ghi trong changelog cho người dùng từ 2.0.19.

## 3.0.0 — 2026-11-26

Đợt tân trang lớn nhất của bãi thả hàng kể từ 2.0: cửa sổ nhận cả đoàn thùng, và ⌘K mở Bảng điều khiển.

### Thêm
- **`WorkspaceGrid`** (`Sources/Features/Main/WorkspaceGrid.swift`) vẽ mỗi extension một `QueueCard` khi lô đang chạy; `ConversionQueue.workspaceGridVisible(isRunning:itemCount:)` giao cột cho lưới khi lô đang chạy và trả lại panel khi lô xong.
- **`CommandRegistry`** (`Sources/Core/CommandRegistry.swift`) gom chuyển đổi, link cửa hàng, ký lại tất cả, sửa tất cả, chẩn đoán, thống kê, báo lỗi và kiểm tra cập nhật vào một chỗ; `Sources/Features/CommandPalette/` gắn ⌘K, lọc theo tiêu đề đã bản địa hoá và deep-link vào trang Cài đặt qua `SettingsNavigation` + `SettingsWindowController`.
- **`BulkActions`** (`Sources/Features/Health/BulkActions.swift`) giữ ký lại tất cả và sửa tất cả cho cả trang Cài đặt lẫn bảng lệnh, nên bấm đúp không sinh được hai lượt chạy.

### Thay đổi
- **Sheet của lô đã bị gỡ.** Hàng đợi vẽ inline trong cửa sổ chính (`ConversionQueueView`), lô đã xong giữ panel dạng dòng, và `Sources/App.swift` không còn present sheet.
- Kế tiếp bản 2.0.19.

### Test
- `Tests/CommandPaletteTests.swift`, `Tests/ConversionQueuePanelTests.swift`, `Tests/WorkspaceGridTests.swift` là file mới; app 782 pass, engine 279 pass (3 skip sẵn có).

## 2.0.19 — 2026-11-25

### Sửa lỗi
- ExtensionResigner bọc ProcessError.timedOut/launchFailed thành ResignError.commandFailed để cảnh báo nêu tên tool (0ca587e).
- SigningAccount.shellOutput (defaults/security) có timeout; được gọi từ developmentIdentity() trước bước progress đầu tiên (4bc09d0).
- PercentLoader clamp progress về 0...1 (7508c9c); thêm Tests/PercentLoaderTests.swift.
- resignAll/fixAll set bulkStatus đồng bộ trước khi spawn task, khép race bấm đúp (88e21e3); thêm Tests/BulkResignRangeTests.swift.
- Packaging.appexEntitlements merge theo từng key của file packager, chỉ ép app-sandbox — không còn cấp thêm network/files (4f54176); test engine mới fail trên code cũ.
- ExtensionDetailSheet/UserModeView: dossier không phải đang ký không hiện bar 0% (f817569).

### Test
- App 751 pass (+12), engine 279 pass (+2, 3 skip sẵn có).
## 2.0.18 — 2026-11-25

### Sửa lỗi
- Engine ký appex kèm `--entitlements` (gộp file của packager để sandbox luôn true, nếu không có thì tự tạo bộ tối thiểu cho Safari), sửa lỗi appex không có entitlement khiến Safari báo extension mất sandbox sau khi convert.
- `ExtensionResigner.resign`/`resignBlocking` thêm callback `progress` (0.15 chép/xattr, 0.15–0.5 ký appex, 0.7 ký app, 0.8 kiểm tra sandbox, 0.9 thay thế, 1.0 đăng ký); `ExtensionDetailSheet` hiện `PercentLoader` chung khi đang bận; `PhaseStepper` dùng lại component này.

### Thay đổi
- Chỉ bump version; kế tiếp bản 2.0.17 (cài store luôn hiện cửa sổ, watchdog timeout cho tiến trình con trong engine, loader phần trăm cho thẻ đang convert).
## 2.0.17 — 2026-11-25

Phi vụ từ trang store không còn ẩn Vịt đang thức, một process công cụ bị treo không còn làm đóng băng cả phi vụ, và card đang chạy giờ có thanh phần trăm.

### Sửa
- **Cài từ trang store không còn tự ẩn Vịt khi đang chạy.** Cửa sổ app luôn được đưa lên khi nhận `vibeduck://install`, vì một phi vụ vẫn có thể phát sinh câu hỏi (ký bằng identity nào, dùng bản official không) mà chỉ cửa sổ app mới trả lời được — Vịt bị ẩn thì trang store cứ poll một phi vụ không ai thấy.
- **Process công cụ bị treo sẽ làm fail cả phi vụ thay vì treo luôn.** Engine giờ giới hạn thời gian cho các subprocess dễ treo trên keychain bị khóa hoặc timestamp server không tới được (`codesign`, `security find-identity`, `plutil`, `codesign --verify`, `lsregister`/`ditto`) và kill chúng sau timeout (SIGTERM, rồi SIGKILL). Lần ký app cũng bỏ `--deep` (đã deprecated) — `.appex` đã được ký riêng, ký lại toàn bộ lần nữa chỉ chậm thêm.
- **Card đang chạy có thanh phần trăm.** Một thanh progress mảnh kèm số phần trăm nằm dưới danh sách các bước, chạy theo tiến độ phase; nếu fail thì đóng băng ở đúng bước bị lỗi.

## 2.0.16 — 2026-11-25

Phi vụ từ trang store không còn chạy ngầm nữa, và số đếm trong kết quả của engine đã khớp với báo cáo của chính nó.

### Sửa
- **Cài từ trang store sẽ đánh thức Vịt khi Vịt đang "ngủ".** `vibeduck://install` headless trước đây luôn ẩn app; khi cửa sổ đã đóng (chỉ còn trên menu-bar) mà extension bên store vẫn đang bơi, phi vụ chạy ngầm và mọi câu hỏi nó đưa ra không ai trả lời được — trang poll mãi. Giờ app chỉ ẩn khi đang có cửa sổ; đang tắt thì cửa sổ chính được đưa lên để phi vụ chạy công khai.
- **Số đếm trong `result` của engine khớp với các event của phiên.** Issue ở stage packaging (cảnh báo fallback signing) nay được ghi vào ledger của report lẫn phát ra, nên `counts.issues` đúng bằng những gì run đã nói.

## 2.0.15 — 2026-11-25

Một team id mà keychain không còn nhận ra từng làm chết cả phi vụ. Giờ Vịt vẫn bơi tiếp bằng identity nào có trong máy, và ghi cảnh báo vào báo cáo.

### Sửa
- **`--team <id>` là nguyện vọng, không phải mệnh lệnh.** Không identity nào trong keychain khớp id (cache tài khoản Xcode sống lâu hơn certificate) không còn đồng nghĩa với exit 1 và `SIGNING_NO_IDENTITY`: engine rơi về như `auto` — identity Apple Development đầu tiên, không có thì ad-hoc — bắn cảnh báo ký nêu rõ team bị bỏ qua, và vẫn hoàn thành exit 0. `SIGNING_NO_IDENTITY` nay chỉ đến từ một bản `xcodebuild` tự nó hỏng vì ký.

## 2.0.14 — 2026-11-25

Vịt giờ cho bạn tự chọn cách ký khi chuyển đổi: tự động với team tốt nhất, một team cụ thể, hoặc ad-hoc.

### Thêm mới
- **Picker Chữ ký trong Cài đặt.** Tự động (mặc định) ký bằng team tốt nhất trong keychain — trả phí trước, cá nhân sau — và chuyển sang ad-hoc nếu máy không có signing identity. Bạn cũng có thể chọn một team cụ thể, hoặc Ad-hoc có chủ đích; chọn Ad-hoc sẽ không hiện cảnh báo vì đó chính là điều bạn yêu cầu.
- **`--team adhoc` trên engine.** Ép ký ad-hoc kể cả khi máy có identity. `--team auto` và team id cụ thể giữ nguyên hành vi cũ.

## 2.0.13 — 2026-11-25

Bản chính thức của dòng 2.0.12-beta: engine chuyển đổi là Swift đã biên dịch, và việc chọn team ký chỉ đọc từ keychain.

### Thay đổi
- **Engine là Swift đã biên dịch, không phải Node.** Các ca chuyển đổi chạy trong `vibeduck-engine`, một binary nằm trong app, khởi động như một tiến trình riêng. Nếu nó vấp, vịt vẫn bơi tiếp; hủy một ca sẽ nhấn chìm cả process group của nó. Ao Node bundled đã được tát cạn, nên .app nhẹ hơn hẳn và chìa `allow-jit` đã được trả lại chùm chìa.
- **Báo cáo tiến trình theo sự kiện có cấu trúc.** Giai đoạn, vấn đề, thay đổi và artifact được gửi qua một hợp đồng dòng JSON có phiên bản, không phải là văn bản thường phải có người đọc.

### Sửa lỗi
- **Team ký được đọc từ cache của Xcode chứ không phải keychain.** Con vịt có thể đưa cho engine một team id trong cache mà chưa từng cài certificate, và mọi ca chuyển đổi sau đó đều chìm với lỗi "no signing identity for team". Giờ chỉ những team có signing identity trong keychain mới được chọn — trả phí trước, cá nhân sau — và ký ad-hoc chỉ là phương án cuối cùng khi máy không có identity nào.

## 2.0.12-beta — 2026-11-24

**Phi vụ Engine Native.** Con vịt không còn mang nguyên một cái ao Node trong bụng nữa — engine chuyển đổi nay là một binary Swift đã biên dịch, được ấp sẵn trong app.

### Thay đổi
- **Engine là Swift đã biên dịch, không phải Node.** Các ca chuyển đổi chạy trong `vibeduck-engine`, một binary nằm trong app, được khởi động như một tiến trình riêng. Nếu nó vấp, vịt vẫn bơi tiếp; hủy một ca sẽ nhấn chìm cả process group của nó.
- **Vịt nhẹ hơn hẳn.** Runtime Node bundled (hàng trăm MB) đã được gỡ khỏi .app, và chìa `allow-jit` mà Node cần đã được trả lại chùm chìa.
- **Báo cáo tiến trình theo sự kiện có cấu trúc.** Giai đoạn, vấn đề, thay đổi và artifact được gửi qua một hợp đồng dòng JSON có phiên bản, không phải là văn bản thường phải có người đọc.

### Sửa lỗi (hotfix, 2026-11-25)
- **Team ký được đọc từ cache của Xcode chứ không phải keychain.** Con vịt có thể đưa cho engine một team id trong cache mà chưa từng cài certificate, và mọi ca chuyển đổi sau đó đều chìm với lỗi "no signing identity for team". Giờ chỉ những team có signing identity trong keychain mới được chọn — trả phí trước, cá nhân sau — và ký ad-hoc chỉ là phương án cuối cùng khi máy không có identity nào.
## 2.0.11-beta — 2026-11-19

**Phi vụ Nắp Niêm Phong.** Vịt giờ bay có giáp, hai con vịt không còn cùng làm một cái nắp, và một cái thùng khai man dung lượng không còn làm đầy cái ao. Một lỗ rò thật đã bịt: settings đã lưu của thùng có thể theo file export ra ngoài.

### Đã sửa
- **Settings đã lưu có thể theo file export ra ngoài.** Hàm quyết định "thùng này chở settings của phi hành đoàn, bỏ lại" đọc mọi file như UTF-8. Khi background script không phải UTF-8, lần đọc thất bại và hàm trả lời "không", nên file export mang theo `chrome.storage` — token, mật khẩu, session — dạng chữ thường. Giờ nó đọc theo byte.
- **Hai con vịt có thể cùng làm một cái nắp.** Con nào cũng tưởng mình là người trực duy nhất, nên cả hai cùng ghi sổ và cùng cài đè lên một app. Con thứ hai giờ báo Agent Duck đang chạy ở cửa sổ khác.
- **Một cái thùng khai man dung lượng có thể làm đầy ao.** Việc bóc thùng bị chặn bởi một watchdog đo trong lúc chạy, thay vì kiểm sau khi xong.
- **Ký lại có thể để lại cái thùng đóng dấu dở.** Giờ nó làm trên một bản copy và chỉ thay vào khi con dấu đã kiểm xong, và giữ nguyên entitlements của thùng thay vì thay bằng bộ khác.
- **Con dấu hỏng không bị phát hiện.** Bước kiểm tra nhờ hệ thống xác nhận con dấu, và đọc giá trị sandbox từ chính entitlement thay vì lùng một từ trong XML.
- **Một cú gõ vào store có thể nuốt mất câu hỏi đang đặt trên bàn.**
- **Vài chỗ dấu hiệu khó đọc.** Màu pill ở chế độ tối chỉ đạt 4.42:1 so với nền; giờ đã qua 4.5:1.

### Đã đổi
- **Vịt bay có giáp.** Hardened runtime chặn việc tiêm thư viện lạ vào app — điều đáng lo vì app chạy Node bằng quyền của bạn. Con dấu của chỉ huy — notarize — vẫn chưa có trên giấy tờ.
- **Vịt không còn lùng trong `/opt/homebrew/bin`.** Kho đó mở cho bạn và cho bất kỳ app nào, mà vịt dùng đường tìm kiếm đó để tìm công cụ đóng dấu thùng.
- **Form báo cáo hiện đúng thứ nó nộp**, và báo cáo không còn mang tên máy hay đường dẫn file của bạn.

### Ghi chú
- **Lần mở đầu tiên sau khi cập nhật có thể hỏi lại quyền đọc dữ liệu trình duyệt.** Thay đổi cách đóng dấu có thể reset quyền đó một lần.

## 2.0.10-beta — 2026-11-11

**Phi vụ Nắp Mở Khắp Nơi.** Cái nắp giờ mở được đè lên tổ full màn hình của con chim khác, và một cú gõ không còn lôi bạn ra khỏi đó.

### Đã sửa
- **Nắp mở được đè lên app đang full màn hình.** Khi cửa sổ của vịt đang mở và một app khác đang full màn hình, gõ một cái không có gì xảy ra: cú gõ tới, nắp được dựng, nhưng không có nắp nào hiện ra. Giờ nó mở ngay chỗ bạn đang ở. Trước đây phải chuyển Space hoặc bấm vào Dock mới làm nó chạy.
- **Cú gõ không còn chuyển Space.** Cú gõ trước đây kích hoạt vịt, kéo bạn về Space có cửa sổ của nó. Giờ thì không.

### Thay đổi
- **Vịt bay im mỗi khi bạn không ở trên tàu.** Biểu tượng trên Dock và mục trong Cmd-Tab có mặt khi bạn đang dùng Agent Duck, và biến mất ngay khi bạn chuyển sang app khác. Đó là cái cho phép nắp mở đè lên màn hình full của app khác.

### Ghi chú
- **2.0.9-beta đã bị thu hồi.** Bản đó đổi cách mở nắp, và nắp thôi mở được đè lên app full màn hình. Bản này quay lại cách mở của 2.0.8-beta và sửa đúng nguyên nhân.

## 2.0.8-beta — 2026-11-11

**Phi vụ Điểm Hẹn Kín.** Báo cáo giờ tới thẳng form endpoint của chỉ huy bằng một lần bấm, kèm những dòng hộp đen nói rõ lỗi.

### Thay đổi
- **Báo cáo đi bằng một lần bấm.** Bấm nút là báo cáo được đăng tới form endpoint của chỉ huy. Không mở ứng dụng mail, không gì được đăng công khai, và app không có trạm trung chuyển riêng: báo cáo chỉ đi tới endpoint đó, và chỉ khi bạn bấm nút.
- **Hộp đen đến dưới dạng những dòng then chốt.** Trước đây nó bị cắt cho vừa một liên kết, làm mất phần cuối của lượt chạy và có khi mất cả những lượt cũ nhất. Giờ một lượt dài được cắt còn những dòng đầu, mọi dòng mang tín hiệu lỗi, và những dòng cuối, và phần đầu mục ghi rõ đã bỏ bao nhiêu dòng.

### Đã sửa
- **Gửi hỏng thì báo cáo vẫn còn.** Báo cáo được ghi vào `~/Library/Application Support/Vibeduck/Reports` và biểu mẫu nói rõ ở đâu, thay vì đóng lại mà không cho biết gì.

## 2.0.7-beta — 2026-11-11

**Phi vụ Hộp Đen.** Lượt chạy hỏng giờ tự mời nộp báo cáo, và báo cáo mang theo hộp đen.

### Có gì mới
- **Nộp báo cáo từ xác máy bay.** Khi một lượt hỏng, thẻ có thêm nút Nộp báo cáo dưới nút Thử lại. Nút mở đúng biểu mẫu của Help → Nộp báo cáo…, với phần hỏng ở đâu đã điền sẵn.
- **Báo cáo mang theo nhật ký.** 200 dòng cuối của lượt chạy được đưa vào nội dung issue, nên output của engine đến cùng báo cáo thay vì phải hỏi lại một vòng. Mọi đường dẫn tuyệt đối trong đó được đổi thành `<path>` trước — tên tài khoản và tên thư mục của bạn ở lại trên máy bạn. Các cờ và team id vẫn còn, vì đó mới là thứ người ta đọc nhật ký để tìm.

### Thay đổi
- **Thùng hàng hỏng và engine chết được đếm riêng.** Sổ ghi trước đây ghi cả hai là một loại thất bại. Giờ là `invalidInput` và `engineLaunchFailed`, nên một lượt chưa từng rời bệ phóng không còn trông giống một lượt rơi giữa đường.
- **Thất bại không rõ lý do được ghi là `unknown`.** Trước đây nó bị xếp vào thành công, làm tỉ lệ trúng đọc đẹp hơn thực tế.
- **Sổ ghi lên phiên bản 2.** Thống kê do 2.0.6-beta ghi sẽ bắt đầu lại: tệp schema 1 được đọc là rỗng, vì tên các kết quả đã đổi.

## 2.0.6-beta — 2026-11-10

**Phi vụ Sổ Ghi.** Mỗi lượt giờ ghi lại nó đã làm gì, và báo cáo mang theo bản ghi đó.

### Có gì mới
- **Sổ ghi.** Mỗi lượt ghi lại: extension nào (theo id Chrome công khai), giữ được hay không, hỏng ở đâu, và mất bao lâu. Không gì gọi tên máy bạn hay bạn — không đường dẫn, không tên extension, không tài khoản — và ngày là mốc thời gian chi tiết nhất được giữ.
- **Nộp báo cáo kèm bản ghi.** Help → Nộp báo cáo… mở một biểu mẫu trong app: viết chuyện gì đã xảy ra, xem những lượt đi kèm, rồi gửi. Bấm Gửi là báo cáo được đăng tới form endpoint của chỉ huy — app không tự gửi gì, và chưa bấm thì chưa có gì rời khỏi máy bạn. Help → Xuất sổ ghi… ghi ra toàn bộ tệp nếu bạn muốn tự giữ. Cài đặt → Chung cũng có nút đó.

### Thay đổi
- **Thùng hàng đóng dấu Agent Duck.** Bundle, file tải về và file cài đều mang tên bạn đọc ở mọi chỗ khác, nên Finder và tooltip trên menu bar thôi ghi Vibeduck. Bên dưới không gì xê dịch: cùng bundle identifier, cùng cài đặt, cùng tệp.

## 2.0.5-beta — 2026-11-10

**Nhiệm vụ Hai Đường Tiếp Vận.** Thêm một tuyến hàng, menu mở được trên vùng địch, và tên vỏ mới.

### Có gì mới
- **Tuyến hàng beta.** Cài đặt Chung có công tắc chuyển việc cập nhật sang một feed beta riêng. Bật lên thì hàng về trước đợt phát công khai; tắt đi thì chỉ còn hàng chính thức. Hàng beta đã nằm trong kho không bị thu hồi — đợt chính thức kế tiếp sẽ thay chỗ nó.

### Thay đổi
- **Tên vỏ giờ là Agent Duck.** Ở mọi nơi người ta đọc — tiêu đề cửa sổ, thanh menu, Dock, hộp thoại, extension trong Safari và biên bản hộp đen. Giấy tờ bên dưới không đổi: cùng bundle, cùng cài đặt, cùng đường dẫn.
- **Biên bản chỉ còn một nút.** Thẻ hoàn tất trước đây đưa cả Mở Safari Settings lẫn Mở app. Giờ chỉ còn Mở Safari Settings, nút chốt việc.
- **Hàng mới mang bundle id Vibeduck.** Bản chuyển mới đóng dấu `com.vibeduck.<extension>` thay cho định danh cũ. Hàng đã nằm trên kệ giữ nguyên dấu lúc nhập kho.

### Đã sửa
- **Menu mở được trên vùng địch.** macOS không chịu hiện menu của một app regular trên Space toàn màn hình của app khác: cú click vẫn tới, menu vẫn được dựng, nhưng không có cửa sổ menu nào hiện ra. Giờ app giữ chế độ accessory mỗi khi không có cửa sổ nào, và macOS hiện menu bình thường ở đó. Icon Dock và chỗ trong Cmd-Tab trở lại ngay khi mở cửa sổ.
- **Dựng lại kho không còn quét cả extension của Safari.** Việc đi lại các kệ từng ghi sổ cả những thùng chưa hề qua chuyển đổi — của Apple, hoặc lấy từ App Store. Giờ chỉ đọc những thùng do xưởng này đóng.

## 2.0.4 — 2026-11-10

**Nhiệm vụ Ngòi Dài.** Ba thứ vẫn làm một điệp viên mất thời gian: cuộn cả bản kê để tìm đúng cái thùng đang bị gắn cờ, làm rơi một thùng vì ngón tay run trước khi kịp với tới nút lấy lại, và đi xa một chuyến về thì thấy sổ trắng trơn trong khi thùng hàng vẫn xếp đầy nhà an toàn. Cả ba đã xong. Lớp hoá trang cũng lấy lại đúng tên của mình.

### Có gì mới
- **Lọc theo cờ.** Bản kê những thùng gần đây giờ có nút gạt ẩn đi mọi thứ đang ổn, nên danh sách dài thu lại chỉ còn những thùng đang bị gắn cờ.
- **Lấy lại trong mười lăm giây.** Nút lấy lại sau khi đưa hàng ra giờ chờ mười lăm giây thay vì năm. Lỡ đưa thùng thứ hai ra trong lúc thùng đầu còn cứu được thì thông báo nói rõ bạn sắp mất cái nào.
- **Sổ tự dựng lại.** Dỡ nhà an toàn rồi dọn về lại, sổ từng trắng trơn trong khi thùng hàng vẫn đủ trên kệ. Giờ đầu mỗi ca tôi đi một vòng các kệ và ghi lại những gì thấy.

### Thay đổi
- **Ô tìm kiếm xuống một hàng.** Giờ nó nằm dưới hai con số ổn định và cần chú ý, nên phần đầu chỉ còn một hàng và ô nhập có chỗ để gõ.
- **Lớp hoá trang mang tên Vibe Duck.** Hai chữ, ở mọi nơi người ta đọc — tiêu đề cửa sổ, thanh menu, Dock, hộp thoại, biên bản hộp đen. Giấy tờ bên dưới không đổi: cùng bundle, cùng cài đặt, cùng đường dẫn.
- **Gói hàng có đóng dấu.** File cài giờ mang phiên bản trong tên, nên cả kệ hàng vẫn nói được cái nào là đợt nào.

### Đã sửa
- **Menu thả xuống mở được trên mọi desktop.** Trước đây có desktop bấm chẳng ăn, và đang có app toàn màn hình thì cũng vậy. Giờ hệ thống mở menu thay vì bộ phận tiếp tân của tôi, nên cú bấm không còn phụ thuộc vào desktop tôi đang đứng hay ai đang chiếm màn hình.

## 2.0.3 — 2026-11-10

**Nhiệm vụ Ngòi Ngắn.** Ba thứ từng làm một điệp viên mất thời gian: dò từng thùng hàng bằng mắt, làm rơi một thùng vì ngón tay run, và chẳng có gì để trình Chỉ huy Heron khi đồ nghề kẹt. Cả ba đã xong. Nhà an toàn cũng lấy lại tấm giấy dán tường cũ.

### Có gì mới
- **Ra-đa thùng hàng.** Mỗi bản kê giờ có ô tìm kiếm, kèm bộ lọc chỉ hiện những thùng đang bị gắn cờ.
- **Lấy lại trong năm giây.** Lỡ đưa một thùng ra thì nút Lấy lại chờ năm giây trước khi việc đó thành chuyện đã rồi.
- **Hộp đen.** Trợ giúp → Xuất biên bản… ghi ra một file — phiên bản app, trạng thái bộ chuyển đổi, tình trạng Xcode, mọi thứ đang trục trặc — sẵn sàng nộp kèm báo cáo.
- **Một câu hỏi, một câu trả lời.** Chuyển đổi từ file giờ hỏi một lần cho mỗi thùng: dùng bản chính chủ trên kho hay bản đã chuyển đổi, thay vì lặng lẽ chuyển luôn.

### Thay đổi
- **Giá niêm yết ngay cửa.** Màn thiết lập giờ ghi đúng giá của Xcode — khoảng 4 GB, 30–60 phút — kèm chỉ dẫn tới những bước dọn được trong lúc chờ hàng về.
- **Giấy dán tường nhà an toàn đã về.** Nền than phẳng của 2.0.2 vốn để dành cho đợt sau, nên tấm bản đồ, con dấu TUYỆT MẬT và đường nét đứt dẫn tới Applications trở lại.

### Sửa lỗi
- **Menu thả xuống chịu nghe khi cửa sổ bị thu nhỏ.** Bấm vào chú vịt chẳng có gì xảy ra khi cửa sổ chính nằm trong Dock. Giờ nó quay lại.

## 2.0.2 — 2026-11-09

**Nhiệm vụ Vành Mũ Điệp Viên.** Hoạt động bí mật không dừng lại chỉ vì một cửa sổ khác chiếm trọn toàn màn hình, một điệp viên luôn phải kéo vành mũ che bớt ánh mắt, và nhà an toàn thì vừa bỏ mấy tấm tranh ồn ào.

### Thay đổi
- **Nhà an toàn được sơn lại.** Cửa sổ lần chạy đầu bỏ tấm bản đồ nhiệm vụ cũ, đổi thành nền hồ sơ phẳng phẳng — chỉ một mũi tên nét đứt duy nhất chỉ tới nhà an toàn Applications, mã hồ sơ chạy dọc mép trên, kèm lời thì thầm rằng Chế độ Đặc vụ vẫn nằm trong Cài đặt.

### Sửa lỗi
- **Menu thanh menu luôn sẵn sàng.** Menu thả xuống giờ mở bình thường ngay cả khi app khác đang chạy toàn màn hình. Không rào cản màn hình nào chặn được Đặc vụ D.
- **Vành mũ chuẩn Agent P.** Chỉnh mũ phớt chúc về phía trước để vành mũ hạ thấp qua chân mày trên thanh menu và trong app. Chuẩn phong thái cho phi vụ kế tiếp.

## 2.0.1 — 2026-11-09

**Nhiệm vụ Lông Bình Tĩnh.** Lần này rắc rối không đến từ Nam tước Tollgate, mà từ chính mình. Trong lúc chạy hàng, lớp ngụy trang trên thanh menu của mình cứ giật liên tục không ngừng, đốt trọn một động cơ và chất đống hàng GB rác cho tới khi thùng hàng đứng im. Chỉ huy Heron không vui chút nào.

### Thay đổi
- **Đồ nghề giờ nằm sẵn trong mũ phớt.** Đặc vụ D mang theo bộ chuyển đổi ngay trong app, nên phi vụ đầu tiên khỏi phải ghé kho, kể cả khi không có mạng.

### Sửa lỗi
- **Chú vịt trên thanh menu đã bình tĩnh lại.** Giờ mình chỉ chớp mắt nhẹ nhàng khi làm việc, và chuyến hàng xong đúng giờ. Máy Mac của bạn lấy lại sức xử lý và bộ nhớ.
- **Đội mũ cho đúng.** Hoá ra mình đội ngược mũ phớt suốt. Giờ vành mũ hếch về phía mình đang nhìn, đúng chuẩn đặc vụ.

## 2.0.0 — 2026-11-08

**Chiến dịch Lông Thường.** Nam tước Tollgate dựng hẳn một trạm thu phí chắn ngang đường Web Store. Lệnh của Chỉ huy Heron: trông thật bình thường, hàng vẫn phải chạy. Mình vòng qua luôn. Cần macOS 13.5 trở lên.

### Có gì mới
- **Chế độ Tiêu chuẩn, vỏ bọc của mình.** Mặc định mình chỉ là một chú vịt bình thường, nói năng dễ hiểu. Không ai nghi ngờ gì.
- **Chế độ Đặc vụ, nghề thật của mình.** Bật công tắc Chế độ Đặc vụ trong Cài đặt → Chung: mình chỉnh lại mũ phớt rồi vào việc, và cả app biến thành chuyến tuồn hàng từ Thành phố Chromium về Căn cứ Tác chiến Safari. Icon trên Dock và thanh menu cũng đổi theo.
- **Nhận hàng từ Web Store.** Dán liên kết Chrome Web Store bằng ⌘V, thả vào cửa sổ, hoặc chọn Tệp → Tuồn từ Web Store…. Mình tự đi lấy thùng hàng và chuyển đổi. Trạm thu phí của Nam tước coi như dựng cho vui.
- **Buổi báo cáo một lần cho đặc vụ 1.x.** Lần đầu mở 2.0, màn hình Có gì mới sẽ điểm lại mọi thay đổi. Trợ giúp → Có gì mới trong Vibeduck để xem lại.
- **Tới thẳng Cài đặt Safari.** Màn hình giao hàng xong có nút đưa bạn tới ngay extension, kèm nhãn cho biết giấy tờ đã được đóng dấu bằng tài khoản Apple miễn phí của bạn hay chưa.
- **Cẩm nang cho Mac chưa có tài khoản Apple.** Các bước đánh số để Safari chịu chạy thùng hàng chưa đóng dấu, kèm nút Mở Safari. Có ở màn hình giao hàng xong và trong phần thiết lập.
- **Hiệu ứng âm thanh.** Đoạn nhạc ngắn và tiếng đóng dấu ở Chế độ Đặc vụ, tiếng chuông ở Chế độ Tiêu chuẩn. Chỉ phát khi macOS đang bật "Phát hiệu ứng âm thanh giao diện người dùng".

### Thay đổi
- **Đồ nghề mới từ đầu tới chân.** Cửa sổ chính, Cài đặt, phần thiết lập, menu và các hộp thoại được thiết kế lại cho cả chế độ sáng lẫn tối. Màn hình tiến độ, giao xong và thất bại đều có chuyển động.
- **Cài đặt chia 4 tab:** Chung, Extensions, Đồ nghề, Vỏ bọc. Mỗi extension có hồ sơ riêng, cho biết Safari có ưng nó không.
- **English hoặc Tiếng Việt.** Lần mở đầu, mình chọn theo ngôn ngữ của máy.
- **Lô hàng chỉ dặn một lần.** Mình hỏi câu về chữ ký đúng một lần, trước khi xuất phát. Thùng nào hỏng có nút Thử lại các thùng lỗi, và log của từng thùng chỉ cách một cú bấm.
- **Báo cáo lỗi bằng lời dễ hiểu.** Bấm Xem chi tiết để đọc toàn bộ log.
- **Sẵn sàng cho bàn phím và VoiceOver.** Mọi công tắc trong Cài đặt đều có tên và bật tắt bằng phím Space. Tiến độ và lúc hoàn tất đều được đọc lên, chữ trạng thái ở chế độ sáng cũng dễ đọc hơn.
- **Người lạ gõ cửa thì phải hỏi trước.** Trang web nào nhờ mình cài hay gỡ thứ gì, mình sẽ hỏi bạn đã. Nút Add to Safari trên Web Store vẫn chỉ cần một cú bấm.
- **Một bộ chuyển đổi đáng tin.** Mình mang theo bộ chuyển đổi 1.18.0 đã được kiểm tra kỹ thay vì vớ bản mới nhất, và bộ chuyển đổi chỉ được cập nhật cùng app. Công cụ hỗ trợ đi kèm cũng được nâng cấp, mỗi lần tải về đều được soát xem có bị đánh tráo không.
- **Dọn dẹp căn cứ.** Icon app là chú vịt không mũ, mũ phớt chỉ xuất hiện ở Chế độ Đặc vụ. Cài đặt nặng hơn 5 MB sẽ được để lại khi chuyển hàng sang Safari, và log có ghi chú. Đồ cũ còn sót đã được dọn, bản thử nghiệm của Vibeduck cũng không còn lẫn với mình thật.

### Sửa lỗi
- Chuyến nào xong cũng về tới màn hình giao hàng, kể cả khi cửa sổ đang ẩn.
- **File của bạn vẫn là của bạn.** Mình chỉ hủy những bản sao do chính mình lưu trữ. Xóa một mục lịch sử sẽ đưa bản sao đó vào Thùng rác, ngoài ra không đụng gì khác.
- Chuyển đổi lại không còn phá mất thùng hàng gốc.
- Mọi extension bạn giao bằng bản 1.x đều có mặt trong lịch sử sau khi nâng cấp.
- Hủy và Thoát dừng cả chuyến. ⌘Q thoát hẳn; đóng cửa sổ cuối cùng thì mình vẫn canh gác trên thanh menu.

## 1.6.3 — 2026-11-06

**Nhiệm vụ Kho Mới.** Nam tước Tollgate cho người rình điểm giao hàng cũ của mình. Chỉ huy Heron duyệt lệnh dời kho.

### Thay đổi
- Bản tải về và bản cập nhật giờ lấy từ [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases), kho công khai chứa mọi phiên bản mình từng giao. Bạn không cần làm gì cả. Địa chỉ cũ vẫn chạy cho những đặc vụ chưa kịp cập nhật.

## 1.6.2 — 2026-11-06

**Nhiệm vụ Gỡ Nút Thắt.** Nam tước chặn cửa sau để mình không lẻn ra cập nhật được. Mình cạy khóa.

### Có gì mới
- **Menu thanh menu cho đàng hoàng.** Bấm icon của mình để xem Hàng đã giao, Tuồn vào Safari, Đột kích Thành phố Chromium, Cài đặt, Hồ sơ nhiệm vụ, Kiểm tra cập nhật và Thoát Vibeduck (⌘Q).

### Sửa lỗi
- **Cập nhật tự cài.** Bấm Cài đặt cập nhật là mình bản cũ rút lui, mình bản mới bước vào, thay vì trốn trên thanh menu cho tới khi bạn tự tắt. Chuyến nào còn chạy cũng được dừng trước.
- Hồ sơ nhiệm vụ mở ra đúng kích thước. Trước đây bé tới mức không thấy đâu.
- Danh sách thiết lập đã nói tiếng Việt khi app chạy tiếng Việt.

## 1.6.1 — 2026-11-06

**Nhiệm vụ Mũ Phớt.** Nam tước đi rêu rao mình là vịt cao su thả bồn tắm. Mình sắm mũ.

### Có gì mới
- **Ngụy trang cho ra dáng.** Logo giờ là mình đội mũ điệp viên: Dock, thanh menu, extension Safari và bộ cài.
- **Mọi thứ biết chuyển động.** Xem thùng hàng chạy từ Thành phố Chromium về Căn cứ Tác chiến Safari. Tới nơi thì được đóng dấu, chuyến nào hỏng thì màn hình khẽ lắc. Bật Giảm chuyển động thì mình đứng yên.
- **Bộ cài là bản đồ nhiệm vụ.** Có dấu TOP SECRET, lộ trình nét đứt, và bạn kéo mình theo đó vào Applications.
- **Ghi chú theo ngôn ngữ của bạn.** Khi app chạy tiếng Việt, cửa sổ cập nhật hiện nhật ký này bằng tiếng Việt.

### Thay đổi
- **Một file cho tất cả.** Bản cập nhật chính là file bạn tải tay, nên không phải nhập mật khẩu admin nữa. Vẫn dùng Viaduct OpenGUI 1.4.0? Bạn sẽ nhận được link để tự tải.
- **Mình nói chuyện như người rồi.** Chữ trong app, hồ sơ nhiệm vụ, thông báo và cả nhật ký này đều viết lại bằng giọng của mình. Gọi tắt là Agent D.

## 1.6.0 — 2026-11-06

**Nhiệm vụ Tháp Canh.** Nam tước định để giấy tờ của bạn lặng lẽ hết hạn. Mình dựng chòi canh.

### Có gì mới
- **Tiếng Việt.** Mọi màn hình, menu và thông báo. Chọn Theo hệ thống, English hoặc Tiếng Việt trong Cài đặt → Chung. Nút Add to Safari theo ngôn ngữ của Safari.
- **Mình đi kiểm tra hàng đã giao.** Khi app mở, sau mỗi phi vụ, và cứ 6 tiếng một lần. Thùng nào bị lắp sai hoặc Safari quên mất, bạn sẽ nhận thông báo và thấy chấm đỏ trên icon thanh menu. Bấm **Sửa tất cả** trong Cài đặt → Extensions là xong hết.
- **Báo trước khi giấy tờ hết hạn.** Tài khoản Apple miễn phí chỉ đóng dấu được trong một thời gian. Mình nhắc trước 30 ngày và nhắc lần nữa khi hết hạn, kèm các bước gia hạn trong Xcode, rồi đề nghị đóng dấu lại toàn bộ.
- **Hồ sơ nhiệm vụ.** Một vòng giới thiệu ngắn tài nghệ của mình. Tự mở một lần sau khi cập nhật, và mở lại lúc nào cũng được từ Trợ giúp hoặc Cài đặt → Vỏ bọc.

### Thay đổi
- Màn hình chính là một chuyến tuồn hàng: thả hàng vào, bấm Tuồn vào Safari, xem lại ở Chuyến hàng gần đây. Nhập từ trình duyệt giờ gọi là **Đột kích Thành phố Chromium**.
- Ô thả file có thùng hàng thay cho mảnh ghép.
- Mục Vỏ bọc có diện mạo mới, mấy màn hình còn sót của gói trả phí cũ đã bị dọn.
- Mỗi bản phát hành đều được kiểm tra tải về suôn sẻ rồi mới xuất kho.

## 1.5.1 — 2026-11-06

**Nhiệm vụ Dặm Phấn.** Có kẻ bôi nhòe chân dung của mình trên Dock. Mình có nghi phạm rồi.

### Có gì mới
- Đọc nhật ký này ngay trong Cài đặt → Vỏ bọc.
- **Cài lại extension Safari của mình** trong Cài đặt → Extensions. Nút Add to Safari biến mất thì bấm cái này: nó gắn lại nút và mở cài đặt Safari để bạn bật lên.

### Sửa lỗi
- Icon trên Dock đã đúng màu logo.
- Cài đặt → Vỏ bọc hiện đúng phiên bản thay vì "1.0.0".
- Kiểm tra cập nhật luôn báo cáo về đúng địa chỉ chính thức.

## 1.5.0 — 2026-11-06 (phi vụ đầu tiên dưới tên Vibeduck)

**Nhiệm vụ Danh Tính Mới.** Viaduct OpenGUI nằm vùng dưới cái tên Vibeduck, mang theo bộ chuyển đổi mới nhất (1.18). Nam tước không kịp nhận ra gương mặt mới.

### Có gì mới
- **Tên mới, mặt mới.** Vibeduck và icon chú vịt có mặt khắp nơi: app, extension Safari, menu, cửa sổ và bộ cài.
- **Mình mang đồ đạc sang giúp.** Lần đầu mở, mình chuyển cài đặt, lịch sử và bộ chuyển đổi từ Viaduct OpenGUI sang, rồi cho app cũ vào Thùng rác.
- **Đóng dấu lại.** Trong Cài đặt → Extensions, ký lại một hoặc tất cả thùng hàng bằng tài khoản Apple miễn phí của bạn để Safari tiếp tục nhận. Máy chưa có tài khoản Apple? Mình dùng con dấu cơ bản thay thế.
- Cảnh báo khi Safari trả hàng về vì con dấu có vấn đề.
- **Đồ chơi cho đặc vụ rành kỹ thuật:** bản thử nghiệm kèm trình xem log, tùy chọn cho thanh bên (side panel), và script tùy chỉnh chạy trên trang web.
- Extension Safari có icon sắc nét ở mọi kích thước.

### Thay đổi
- Gỡ extension giờ dọn sạch mọi thứ nó để lại, kể cả mục chạy nền mà bản cũ gắn vào lúc khởi động máy.

### Sửa lỗi
- Đóng dấu lại không còn làm hỏng hàng trong Safari.

### Nếu bạn lên từ 1.4.0
- Vì mình đổi tên, bản cập nhật này cài bằng bộ cài thông thường. Máy Mac hỏi mật khẩu một lần.
- Safari coi extension của mình là extension mới. Bật nó một lần trong Safari → Cài đặt → Phần mở rộng.

## 1.4.0 — 2026-10-27 (hồi mình còn tên Viaduct OpenGUI)

**Ngày đầu nhận việc.** Nam tước Tollgate nắm con đường duy nhất: nộp tiền, không thì thùng hàng tự hủy sau 7 ngày. Mình mở một con đường miễn phí.

### Có gì mới
- App Mac miễn phí biến Chrome extension thành Safari extension.
- Không paywall, không giới hạn 7 ngày.
- Nhập extension từ Chrome và các trình duyệt tương tự.
- Cài đặt của extension đi theo sang Safari.
- Tự động cập nhật.
- Bộ cài sắc nét trên màn hình Retina.
