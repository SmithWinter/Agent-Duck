# Có gì mới

Những thay đổi trong từng phiên bản Agent Duck, bản mới nhất ở trên cùng.

## 3.0.20 — 2026-12-14

### Thêm
- **Agent Duck diễn xuyên suốt app** (`940f5233`, `ff8ff29e`, `6b024bde`, `f98c9920`, `8e7c27fa`): mascot giờ chơi trên mọi mặt app từ một sân khấu dùng chung. Vịt ở thẻ thả chào bạn một lần, nghiêng người kèm glow khi file lơ lửng trên thẻ, và vác kiện khi file đáp xuống; một vịt 28 pt đồng hành cùng lượt convert trên dải track phía trên loader, đi qua một chấm check xanh cho mỗi chặng hoàn tất; thẻ giao thành công đáp cùng confetti và tem phiên bản; một lần convert lỗi cụp mũ vịt; header hàng đợi batch có vịt trưởng kho theo dõi trạng thái lô, kèm vịt 18 pt đứng yên trên hàng đang chạy; tour chào mừng mở màn bằng bước đi 0,95 giây, checklist lần đầu và header trang thiết lập mỗi nơi một vịt hướng dẫn; và cảnh báo kiểm tra cập nhật có một hành khách 36 pt điềm tĩnh, mỗi kết quả có việc / chưa có / lỗi một pose tĩnh. Reduce Motion giữ mọi vịt đứng yên với cross-fade 150 ms, và cửa sổ bị che tắt hẳn các vòng lặp.

## 3.0.19-beta — 2026-12-14

### Sửa
- **Cửa sổ cập nhật giờ cho thấy Agent Duck đang lên đồ mới** (`e20d3ec2`, `f6f31825`): bảng terminal cũ đã đi — trong lúc tải, mở gói và cài bản cập nhật, Agent Duck nhận trang bị mới ngay trên sân khấu: thùng đồ mở dần theo tiến độ tải, trang bị gắn vào khi gói được mở, mũ và kính ngắm hạ xuống khi cài, và tem READY đóng khi hoàn tất. Reduce Motion giữ cảnh tĩnh và chỉ cross-fade giữa các pha.
- **Cảnh báo chứng chỉ giải thích đường vòng qua App Store** (`c2eca23c`): trên máy không có bản Xcode đầy đủ, hộp thoại gia hạn và banner của nó nói rõ nút Gia hạn sẽ mở trang Xcode trên App Store, nên bạn biết đường đi trước khi bấm.
- **Một lần convert thất bại nói rõ dừng ở đâu và vì sao** (`8632e2b0`, `e74668d3`): thẻ lỗi hiện bước tiến trình dừng lại và mã thoát của tiến trình, một mục "Chi tiết kỹ thuật" đóng sẵn giữ stderr của engine trong tầm tay, khung log mang thanh lỗi riêng kèm nút chép riêng, và mỗi dòng stderr được đánh dấu để phân biệt lỗi engine với output thường.
- **Extension không thể trỏ icon ra ngoài thư mục của nó nữa** (`010722f5`): engine giải đường dẫn icon qua đúng một cổng flatten `..` trước khi đọc, nên manifest lỗi không thể kéo một bức ảnh từ chỗ khác trên đĩa vào app đã cài.
- **Script giấu lỗi cú pháp sau byte NUL không còn lọt qua kiểm tra** (`5642042c`): parse-check sau convert giờ đọc trọn nguồn và từ chối nguồn chứa byte NUL, thay vì bảo chứng cho phần đứng trước nó.
- **Trang store không còn tự repaint vòng lặp trong lúc convert** (`a60c8aff`): thẻ tiến trình chỉ ghi lại chữ khi chữ thật sự đổi, nên các observer của trang không còn nổ trên vệt vẽ của mình.
- **Lần gửi thất bại không còn vứt mất phần bạn tự gõ** (`ca82ec81`, `8d72fa83`, `1122955e`): báo cáo lưu ra đĩa giờ mang tiêu đề, phần mô tả và khối thống kê của bạn — đúng các trường bản upload lẽ ra phải mang — kể cả khi gửi từ form lẫn từ thẻ lỗi; đường dẫn lưu nằm trên dòng riêng chọn được và VoiceOver đọc to.
- **Nút Gia hạn của chứng chỉ giờ biết đường trên mọi máy** (`f6c8485b`, `5f6b1a43`): máy không có Xcode đầy đủ thì mở trang App Store thay vì im lặng, và nhãn nút gọi đúng mục đích của nó.
- **"Chuyển đổi lại" không còn sáng khi một lượt convert đang chạy** (`fcbfaead`): mục menu mờ đi đúng như cùng hành động ở Settings và ở dossier vẫn làm.
- **Briefing lần chạy đầu không còn che sheet import bạn vừa mở** (`a96d2e77`): nó chờ sheet đóng rồi mới lên sân.
- **Lượt tải store bị treo không còn giữ app bận nhiều ngày** (`818b8b91`): lượt tải chạy trên session có biên và huỷ được, nút dừng với tới được nó — yêu cầu bị treo kết thúc trong vài phút thay vì cả tuần.
- **Lỗi ghi đĩa cục bộ không còn đẩy lần kiểm tra kế tiếp ra một tuần** (`818b8b91`): nó tự báo là một lỗi riêng thay vì đội lốt "không tới được store", và lịch kiểm tra giữ đúng.

### Thay đổi
- **App mang định danh `com.smithwinter.agentduck`** (`b57f1bfc`): app, extension Safari đi kèm và widget đều mang định danh mới, cùng mọi thứ gọi chúng bằng id.
- **Bản chuyển mới đóng dấu `com.agentduck.<extension>`** (`c12abe0a`): app mà một lần chuyển cài đặt mang tiền tố mới. Extensions bạn chuyển trước đó giữ nguyên định danh đã cài, và danh sách vẫn nhận ra chúng là của bạn.
- **Cài đặt đi theo ở lần chạy đầu** (`d90cddca`): preference đang nằm dưới định danh cũ được chép sang định danh mới một lần, nên app mở ra với cài đặt của bạn chứ không phải mặc định. Giá trị bạn đổi sau đó vẫn là của bạn.
- **Safari có thể hiển thị extension đang tắt sau bản cập nhật này**: định danh đã đổi nên Safari coi extension của app như mới cài. Bạn bật lại trong phần cài đặt extension của Safari; nội dung extension từng lưu có thể phải thiết lập lại.

## 3.0.16 — 2026-12-14

### Sửa
- **Lần thử lại dọn sạch cảnh báo Trash giờ lên tiếng** (`fe3e4554`): khi nút thử lại đưa hết app còn kẹt vào Thùng rác, VoiceOver xác nhận thành công thay vì để banner lặng lẽ biến mất — đối xứng với nhánh hỏng vốn đã có câu.
- **Chip nguồn và pill sức khoẻ đạt AA trên nền riêng** (`55d82f50`): chip App Store và pill sức khoẻ giờ phủ một lớp nền đặc dưới màu nhấn, nên chữ đạt AA trên nền kính dark mode thay vì 4.35:1.
- **Cài lại extension tự đóng cửa sổ hoàn tác của nó** (`ebb3d52a`): convert lại cùng extension trong cửa sổ hoàn tác từng để toast đếm ngược lơ lửng trên danh sách chẳng còn cần nó. Lần cài mới giờ tự kết thúc removal và hạ panel — không còn gì để hoàn tác, không announce gì.
- **Volume biến mất không còn "hồi sinh" một removal** (`ebb3d52a`): app trên volume chưa mount từng bị coi là rời đĩa, nên marker Trash bị bỏ và volume quay lại thì app bị adopt về như record mới — hoàn tác ngược một removal người dùng đã yêu cầu. Phần prune giờ dùng đúng guard volume mà health check vẫn dùng.
- **Mount point chết không còn bị đọc là app đã mất** (`ebb3d52a`): thư mục `/Volumes` sót nhưng trống từng được tính là "volume còn đó", và record trên đó bị báo đã gỡ. Mount point rỗng giờ được coi là vắng, record giữ đúng trạng thái thật.
- **Dossier cửa sổ chính hết trưng record cũ** (`7fc8ade3`): sheet từng tra record một lần lúc bấm, nên sheet để mở qua một lần rebuild giữ tên và version cũ. Giờ nó đọc record sống theo id, như Settings vẫn làm.
- **Danh sách trống hết nháy câu trong lúc nạp** (`7fc8ade3`, `e89a90f5`): checklist lần đầu không còn nhấp nháy trước khi quét xong native host, và câu dưới danh sách trống chờ scan xong rồi mới đổ lỗi cho bộ lọc.
- **Danh sách trống trong lúc cửa sổ hoàn tác nói đúng chuyện đã xảy ra** (`7fc8ade3`, `a151d824`): gỡ extension cuối cùng từng đưa panel về câu chào lần đầu — hoặc tệ hơn, "Không có extension nào trong nhóm này." — trong khi toast hoàn tác còn đang nổi. Giờ nó nói extension đã được gỡ và vẫn còn hoàn tác được.

## 3.0.15 — 2026-12-14

### Sửa
- **Gỡ app đã chuyển đổi là đưa vào Trash** (`c1ff40d5`): "Gỡ" giờ đưa app đã cài đi đúng đường Trash mà một nguồn đã lưu trữ vẫn đi, thay vì xoá thẳng thư mục — và lần di chuyển thất bại hay đường dẫn cài thiếu đều được báo lên, không còn để app nằm lại trên đĩa trong khi bản ghi đã rời danh sách.
- **Cửa sổ hoàn tác tự đọc lên, và hoàn tác chỉ nói đúng thứ thật sự trở về** (`0992c932`): VoiceOver đọc cửa sổ gỡ khi nó xuất hiện, và kết quả hoàn tác gọi đúng những gì đã thật sự được khôi phục, không phải bản chụp dựng nên cửa sổ.
- **Lần gỡ thất bại giữ app trên đĩa và đề nghị thử lại kèm báo tên còn kẹt** (`4d7b6225`, `349edd15`): app mà lần gỡ hỏng để lại vẫn nằm trên đĩa và trong danh sách, kèm banner và thông báo nêu tên; nút thử lại pulse khi trượt tiếp và đọc tên những app còn kẹt.
- **Lần gỡ không còn đưa app vừa cài lại vào Thùng rác** (`b57091cb`): convert lại cùng extension trong cửa sổ hoàn tác đặt app mới về đúng đường dẫn cũ; lúc kết thúc, lần gỡ bỏ qua đường dẫn mà một record đang sống sở hữu, nên hàng mới giữ app của nó thay vì đọc "đã gỡ" vài giây sau khi conversion báo thành công.
- **Hoàn tác không còn đẻ hai hàng cho một app** (`69bf4e5f`): bấm hoàn tác sau khi đã convert lại sẽ đưa record cũ trở lại cạnh record mới — hai hàng cho một app. Hoàn tác giờ kết thúc removal lặng lẽ khi một record đang sống đã sở hữu app, và panel không announce điều nó không khôi phục.
- **Bộ lọc khớp trống gọi tên nhóm** (`22d87088`): làm rỗng danh sách bằng chip nguồn không còn tuyên bố "Nothing needs attention." — cả hai cửa sổ giờ nói không có extension nào trong nhóm đó, và query toàn khoảng trắng không còn được tính là một lần tìm kiếm.
- **Khôi phục giữ đúng một bản ghi mỗi app** (`4d123714`): bản ghi của một lần gỡ không còn nhận app vẫn đang được cài, và hai bản ghi của cùng một app không còn ghi đè nhau.
- **Báo cáo đã gỡ mà đĩa phản bác thì bị bỏ** (`d4b24388`): health hết báo một extension là "đã gỡ" khi đĩa nói ngược lại — mục bị gạch thay vì cãi với máy.
- **Danh sách lọc trống không phải là chưa từng chuyển gì** (`191e8b46`): Settings hết tuyên bố "chưa từng chuyển gì" khi ô tìm kiếm hay bộ lọc không khớp — chỉ lịch sử thật sự trống mới đọc là lời chào lần đầu, còn bộ lọc làm trống danh sách thì nêu rõ lý do.
- **Năm cặp component đạt AA trên nền đặc** (`22461c32`): pill trạng thái và pill thẻ phủ một lớp nền đặc dưới màu nhấn thay vì tô lên kính bên dưới, số trên huy hiệu bước dùng đúng token chữ kèm vòng của nó, chấm trang chưa chọn qua ngưỡng 3:1, và scrim của lớp phủ chuyển đổi đậm lên để chữ trắng đạt AA ở cả 100% lẫn 85%.

### Thêm
- **Cửa sổ chào mừng là tour bốn trang** (`be65fa8c`, `4c62f123`, `73293d87`): phần giới thiệu dẫn qua vì sao và làm sao trong bốn trang, con dấu giữ chính giữa trang ở khúc tour, và cửa sổ hướng dẫn giải thích cùng một kiểu.
- **Danh sách kiểm tra lần đầu trên panel trống** (`55f341b1`): panel chính trống mang một danh sách kiểm tra dắt qua lần chuyển đổi đầu tiên, thay cho vài dòng chữ trơ.
- **Extension bị xoá tay được phát hiện và báo lên** (`6acc408d`): health nhận ra extension bị gỡ ngoài app và báo lên, thay vì đọc theo một danh sách mà đĩa không còn công nhận.
- **Bản ghi đã gỡ đề nghị chuyển đổi lại và gỡ hẳn** (`d66fdf5e`): khi app không còn trên đĩa, sheet chi tiết đưa ra cặp hành động mà ghi chú của nó vẫn hứa — dựng lại từ nguồn đã lưu hoặc bỏ bản ghi — và menu hàng thay nút ký lại/hiện bằng nút dựng lại.

## 3.0.14-beta — 2026-12-09

### Sửa
- **App sau chuyển đổi mang đúng tên của nó ở mọi chỗ** (`fe65d37`, `f850000`): trang chào giờ nói đúng tên extension ở mọi dòng — kể cả các dòng mà script của trang tự ghi đè khi Safari trả lời — và menu bar lẫn tiêu đề cửa sổ cũng theo, nên app vừa convert không còn tự giới thiệu là "HostTemplate".
- **Setup báo template hai appex là hỏng ngay từ đầu** (`9fee255`): readiness giờ đòi đúng một appex — cùng guard với engine — thay vì báo sẵn sàng rồi để lần chạy đầu chết với ENGINE_MISSING.
- **Trang chào đeo đúng icon của extension** (`0119126`): trang hiển thị Icon.png, và route template giờ điền icon của extension vào đó như route xcodebuild vẫn làm — app đóng gói không còn mặc placeholder của packager.
- **Icon hỏng không còn làm chết ca chuyển đổi** (`9d2cbf2`): khi icon không build được, app vẫn được lắp với icon hệ thống mặc định và run kèm warning nêu tên file cùng dòng lỗi của chính công cụ — thay vì fail BUILD_FAILED kèm lời khuyên về cài đặt Xcode, thứ chẳng liên quan gì đến icon.
- **Ca cài chứng minh được đăng ký rồi mới báo thành công** (`166db38`): `pluginkit -a` chỉ đưa vào hàng đợi, nên exit 0 chẳng chứng minh gì — một ca convert có thể báo thành công trong khi Safari chưa có bản ghi của appex. Ca cài giờ đọc lại appex từ daemon cho tới khi bản đã cài được liệt kê, đưa lại lệnh add một lần giữa cửa sổ, và fail INSTALL_FAILED nêu tên appex nếu hết cửa sổ mà không có bằng chứng.
- **Nút Sửa chứng minh bản ghi mới rồi mới báo thành công** (`49d805f`, `23fe2c1`): một lần Sửa làm mới Launch Services trước, add mọi appex, rồi chỉ công nhận bản ghi có UUID mà nó chưa thấy trước khi add — ký lại thay bundle tại chỗ, nên bản ghi cũ vẫn trả lời read-back không còn đủ bảo chứng cho chữ ký mới; fail thì nêu tên extension.
- **Các run song song giữ bằng chứng riêng** (`f0afdfa`): một lô chạy nhiều job cùng một giây từng ghi đè CONVERSION_REPORT.json của nhau — file mà một hàng trỏ vào có thể mô tả extension khác. Thư mục report của mỗi run giờ mang thêm một id ngắn cạnh timestamp.
- **Manifest đọc được thì nói đúng chỗ sai** (`4d9cb57`): "manifest.json has no version" thay vì "manifest.json is not valid JSON" cho file đọc tốt nhưng thiếu hoặc gõ sai một trường.
- **Template hỏng được gọi đúng bản chất: bản cài hỏng** (`5b33119`): template mất Info.plist hoặc appex giờ báo cách khắc phục là cài lại app, không phải "thử lại" của route xcodebuild — detail của nó vốn đã nói "cài lại app", giờ code cũng đồng ý.
- **Module dùng `import.meta` không còn bị gọi là hỏng** (`bffed46`): parse check trước đây loại cả file; module salesforce-urls của SFDC Police 1.1.20 là ca từng chặn convert.
- **Copy tiến trình nói đúng các pha mà route template thật sự chạy** (`948e83b`): hết trích một tiêu đề pha không còn tồn tại.
- **Một chuỗi tiếng Việt không còn nêu tên converter khác** (`9e2d7a6`): đã xoá khỏi bảng localization.
- **"Kiểm tra cập nhật" trên menu-bar khi mọi cửa sổ đã đóng giờ chạy trọn vẹn** (`54fe1e5`): cảnh "Đang kiểm tra…" nổi lên như một panel nhỏ thay vì chạy modal, nên lần check bắt đầu ngay khi cảnh xuất hiện — trước đây nó phải chờ bạn trả lời cảnh trước, mà trả lời tức là hủy một check chưa từng bắt đầu, để con spinner quay mà sau lưng không có gì. Hủy (bấm hoặc Esc) vẫn dừng được check, đúng một lần, và kết quả của chính check — có bản mới, đã cập nhật, hay lỗi — tự hạ panel xuống.

### Thay đổi
- **Ca chuyển đổi không còn chờ Xcode** (`9f2abaa`, `3d7efce`): đóng gói mặc định là host template dựng sẵn — một run lắp app không cần xcodebuild, ký ad-hoc khi máy không có certificate, và `--packaging xcode` giữ route cũ làm fallback. Thẻ Xcode giữ đúng việc còn lại của nó: đúc certificate Apple Development, mở từ nút "Open Xcode" của alert ký; đúc xong thẻ tự gỡ, thay vì "tiếp tục" một ca convert vốn không hề chờ nó.
- **Setup kiểm tra đúng những thứ mà ca chuyển đổi cần** (`24fb5c3`, `5c60f3c`): checklist là readiness của convert đứng trước — binary engine, bố cục và stamp version của host template, codesign hợp lệ — rồi mới tới truy cập đĩa khi có trình duyệt Chromium, nút store, và ký trả phí là bước tuỳ chọn duy nhất nằm cuối. Bản cài hỏng chỉ rõ thành phần nào sai, kèm link cài lại và "Để sau" luôn sẵn sàng, thay vì chỉ lộ mặt ở lần convert đầu tiên.

## 3.0.13-beta — 2026-12-09

### Sửa
- **Alert "Đang kiểm tra cập nhật…" không còn sống lâu hơn ca kiểm tra trên đường menu-bar** (`3f29723`): khi không có cửa sổ nào mở (ứng dụng khác đang ở trước), alert được giữ trước khi trình và được chính kết quả ca kiểm tra đóng lại, thay vì kẹt trên màn hình sau alert kết quả — và một cú bấm nhầm vào ca kiểm tra đã xong không còn huỷ được nó.
- **Bỏ qua hoặc "để sau" một bản cập nhật xoá dấu "có bản mới" trên menu** (`08b050c`): bản bị bỏ qua sẽ không bao giờ được đề nghị lại, nên chấm teal và dòng cập nhật ngừng hứa suông cho tới khi một lần kiểm tra sau không tìm thấy gì.
- **Pill trạng thái đạt WCAG AA ở chế độ Sáng trên mọi macOS** (`d5ea581`, `1591703`, `ea822db`): thẻ Settings vẽ đúng nền đặc mà tỉ lệ tương phản của pill được ghim vào, và header dossier nằm trên một thẻ có inset đúng — không còn nền kính vẽ đậm hơn mức test đo.
- **Nút chính bị vô hiệu đọc ra là "bị vô hiệu", không phải một nút trống** (`6fb6560`): kiểu mờ 40% cả nút (gần đen trên nền teal, ~1.3:1) được thay bằng nền trung tính và chữ ash.
- **Chữ nằm trên nền teal nhạt đọc bằng cặp màu đậm hơn** (`b5ef114`, `3200594`): chip origin đang chọn, row agent-mode và bước đang mở ở Setup dùng `primaryText` — đúng cặp mà bảng màu giữ riêng cho nền đó.
- **Form báo cáo và dossier cuộn phần giữa, nút luôn với tới** (`381c016`, `3372309`): mỗi sheet một vùng cuộn — khối thống kê và báo cáo đầy đủ là preview bị cắt khung, không còn scroller lồng nhau nuốt con lăn.
- **Dòng cuối của log terminal luôn cuộn vào tầm nhìn** (`3d12001`): con trỏ giữ chỗ sau khi run kết thúc nên đợt tiết lộ cuối có chỗ neo; sheet nhật ký cập nhật nằm trên nền canvas phẳng như mọi sheet (`0705021`), và mép panel đọc rõ ở chế độ Sáng (`7aadcb3`).
- **Card giao hàng ghim con dấu và tiêu đề, chỉ phần đuôi cuộn** (`9562eb7`): hai scroller không bao giờ lồng nhau, và lớp confetti không bao giờ chắn cú bấm.
- **Reduce Motion giữ các cross-fade** (`bcd1b28`, `bfdfd44`): cross-fade menu-bar và fade 150 ms của màn chào Setup vẫn chạy dưới Reduce Motion, chỉ bỏ scale và dịch chuyển; mọi animation nay đọc một nguồn motion (`a16afd7`).

### Thay đổi
- **Menu-bar còn một danh sách chuyển đổi duy nhất** (`1636aae`): submenu giao hàng trùng lặp biến mất, entry cập nhật được đánh dấu khi có bản chờ, và một lần kiểm tra không còn ép mở cửa sổ chính. Ô tìm kiếm mặc capsule kính chung (`aa811d4`), các row Settings có divider và hàng phiên bản có nhãn (`0eb1988`), nút phá huỷ giãn theo row gọi nó (`80c90b9`).

## 3.0.12-beta — 2026-12-07

### Sửa
- **"Cài và mở lại" nay thoát app đều đặn để cài bản mới** (`5d61fc7`, `0c20ba6`, `13ef780`): lần thoát bị từ chối được gửi lại có giới hạn (3 lần, cách nhau 5 giây) và nhật ký cập nhật báo rõ bản sẽ cài khi bạn thoát app, thay vì nút khởi động lại im lặng không làm gì. Việc "chờ rảnh" của bản cập nhật và cơ chế hỏi khi thoát nay cùng đọc một cờ bận (gồm cả lô đang đậu/chờ ký), nên quit của Sparkle không còn đụng một dialog xác nhận bất ngờ giữa lúc cài.
- **Một đợt ký lại / sửa tất cả bị kẹt không còn chặn thoát app hay cập nhật cho tới khi khởi động lại** (`0c20ba6`): cờ bận nay được giải phóng ở mọi đường thoát (`defer`), không chỉ đường thành công.
- **Row App Store và native không còn dấu la-bàn "Bản gốc"** (`f061207`, `fa05741`, `aea90b5`): hàng của người khác không hiện mark trừ khi có vấn đề thật, chip origin của hàng native nay chỉ còn chữ, và nút Ký lại trong dossier được quyết theo origin ngay khi mở — app nước ngoài nhận ghi chú từ chối ngay, thay vì một nút sẽ lỗi vì chữ ký của nhà phát triển.
- **Row extension ở Settings giữ một layout ở mọi độ rộng cửa sổ** (`85622a6`): pill luôn neo bên phải, tên dài thì thu gọn lại, thay vì một số row bị gãy pill xuống dưới tên. Cửa sổ Settings nay mặc định 820 pt, tối thiểu 720 pt.
- **Bản chuyển đổi mới nay được đăng ký với PlugInKit ngay khi cài** (`876dd56`): engine trước đây chỉ chạy `lsregister`, vốn không thêm được appex một cách đáng tin vào cơ sở dữ liệu mà Safari đọc, nên extension vừa convert có thể bị pill đỏ "Chưa đăng ký trong Safari" cho tới khi bấm Sửa. Engine nay chạy `pluginkit -a` cho mọi appex trước `lsregister`, và nếu PlugInKit từ chối đăng ký thì ca cài bị báo lỗi thay vì báo thành công.

### Thêm
- **Setup tự tạo được chứng chỉ ký** (`a9a2f9c`): trên máy có Apple ID trong Xcode nhưng chưa có chứng chỉ "Apple Development" trong keychain — trạng thái trước đây bị ký ad-hoc và hiện "Chưa ký bằng tài khoản Apple" — nút ở bước Tài khoản Apple nay build một project mồi với ký tự động, nhờ đó Xcode tự tạo chứng chỉ. Project mồi được ghi ra thư mục tạm và xóa sau khi chạy; thành công được quyết bởi keychain chứ không phải exit code của build, và nếu thất bại thì output của build hiện ngay bên dưới các bước làm tay trong Xcode.

## 3.0.11-beta — 2026-12-07

### Sửa
- **Pill origin nay thẳng hàng ở mọi list.** Ở Settings, row record và row native dùng layout khác nhau nên trong một nhóm trộn (vd App Store) pill bị lệch x. Hai loại row nay dùng chung một cụm trailing — pill origin, pill trạng thái, menu — nên các pill thẳng hàng; chỉ row có vấn đề (hiện pill trạng thái) mới lùi sang trái, đọc như một tín hiệu.
- Cú bấm vào row native nay mở đúng pane Tiện ích mở rộng (deep link đã resolve đúng trên macOS hiện tại).

### Thêm
- **Bấm vào row native hoặc App Store để mở Cài đặt hệ thống → Tiện ích mở rộng**, để bật/tắt extension đó — không còn row "chết" trong list.
- **Bộ lọc origin ở cửa sổ rộng nay là hàng chip có số đếm** (số theo cả ô tìm kiếm; "Tất cả" là tổng), cửa sổ hẹp vẫn dùng menu.

### Thay đổi
- **Chuyển động của list mượt hơn.** Row vào list có stagger nhỏ (tối đa 10 nhịp), mark trạng thái đổi symbol bằng replace transition và đáp xuống bằng một cú stamp một lần, và row native bấm được toàn bộ với subtitle vẫn được đọc. Reduce Motion vẫn chỉ fade đơn giản.

## 3.0.10-beta — 2026-12-07

### Sửa
- **Extension nhập từ Chrome giờ convert được trên mọi máy.** Extension nhập từ Chrome là thư mục đã giải nén, còn engine cũ chỉ đọc file archive, nên trên máy dùng đường nhập Chrome mọi lần convert đều lỗi "cannot read the archive". Engine nay nhận cả thư mục và copy an toàn: từ chối symlink, giới hạn 20.000 mục / 500 MB được kiểm tra ngay trong lúc duyệt cây (không ghi gì trước khi qua giới hạn), và từng mục được kiểm tra lại lúc đọc để symlink bị đánh tráo, FIFO, hay file bị chỉnh đổi không thể lọt qua.
- **Thư mục con không đọc được giờ báo đúng nguyên nhân.** Trước bị nhầm là thư mục rỗng và báo "input không hỗ trợ"; nay báo không đọc được/hỏng kèm đường dẫn cụ thể.
- **Thẻ lỗi và log chạy hiển thị đúng lý do của engine.** Chi tiết cụ thể của engine (file nào, giới hạn nào) nay tới được cả thẻ lỗi lẫn log có thể copy, thay vì mọi lỗi đều đọc như một câu chung chung.
- **Thẻ báo input không đọc được không còn nói "file archive"** — câu chữ trung lập với mọi loại input, nay cả thư mục là input hạng nhất.
- Đường retry không còn thêm cờ contract-only cho một phiên engine chưa từng nói contract.

## 3.0.9-beta — 2026-12-05

### Thêm
- **Pháo mừng cho batch giao đủ.** Khi mọi extension trong hàng đợi đều xong, header của panel batch stamp vào và một burst confetti một lần chạy qua — cùng ngôn ngữ với thẻ delivered của lần chạy đơn. Mỗi batch một lần, bỏ qua khi Reduce Motion.
- **Kết quả fix-all đọc lên nêu cả phần lỗi.** Intent re-sign giờ trả về một dialog nêu tên từng extension lỗi kèm lỗi, thay vì chỉ báo số đã sửa.

### Sửa
- **Pill origin trong danh sách gần đây được canh phải lại** — pill không còn trôi sang trái ở các row có tên extension dài.
- **Nút Hủy của panel log cập nhật hoạt động lại.** Mở panel từng làm rơi closure hủy của lượt tải, để lại một nút trông sống nhưng bấm không ăn; giờ closure hủy sống cùng lượt tải và mất cùng nó (khi giải nén, cài, đóng panel, hoặc hết phiên).
- **Panel log kiểu terminal vừa khít nội dung** thay vì để lề chết xung quanh.
- **Batch giao đủ không còn bị mất tiêu đề đóng.** Tín hiệu ăn mừng giờ nằm trên queue và được chuyển cho đúng một panel, nên burst thực sự chạy và stamp của header không bao giờ bị ẩn.
- **Số extension đã sửa bản tiếng Việt hiện đúng tiếng Việt.** Entry trong bảng được key đúng cách Swift tra (`%lld`, không phải `%d`), có test parity ghim lại.
- CI: phase kịch bản engine chạy trong môi trường đã scrub, sửa lỗi duplicate-output trước chỉ hiện trong xcresult; CI cũng biên dịch sẵn gói engine thành một step riêng và upload xcresult của test khi fail.

### Thay đổi
- Bỏ các nhánh `#available` macOS 13/14 đã chết từ khi sàn được nâng lên 15.0.

## 3.0.8-beta — 2026-12-05

### Thêm
- **Nhật ký cập nhật kiểu terminal.** Cảnh cài bản cập nhật của app giờ hiển thị như một terminal — mỗi giai đoạn một dòng, dòng "Đã tải N%" cập nhật trực tiếp, và dòng "đang đợi công việc nền…" khi việc mở lại bị hoãn, nên cú "mở lại" bị hoãn không còn trông như nút chết. Lần cập nhật extension cũng stream như vậy: marker từng pha plus output của engine trong một sheet log (nút Nhật ký trong Settings khi đang kiểm tra). Các dòng hiện từng cụm với con trỏ nhấp nháy; Reduce Motion thì hiện tất cả ngay.

### Sửa
- **Row extension từ App Store / bên thứ ba không còn hiện tick xanh "healthy"** — ngay cạnh pill origin, tick đó đọc như "app này đã convert". App nước ngoài đang có vấn đề vẫn hiện cảnh báo, và VoiceOver vẫn đọc trạng thái của row.
- Sửa nhật ký cập nhật: dòng phần trăm bị in nguyên `{0}`; một lần mở lại bị hoãn rồi bỏ cuộc không còn để panel bảo "sẽ mở lại"; nút hủy kết thúc cùng lúc với lượt tải; đóng panel log dạng nổi không còn làm cảnh cài mất UI; animation hiện dòng của log tự dừng khi đã bắt kịp.

## 3.0.7-beta — 2026-12-04

### Thay đổi
- **Yêu cầu macOS 15 trở lên.** Deployment target nâng từ 14.5 lên 15.0 cho cả app, extension Safari và widget; appcast item có `minimumSystemVersion` nên máy Mac cũ không bị offer bản không chạy được. Bản macOS 14 bị loại; Mac Intel vẫn được hỗ trợ (chạy native ở 15–26, không cần Rosetta), và mọi máy chạy được app đều cài được Xcode 16 — sàn tối thiểu của pipeline convert (cần macOS 14.5+).

### Thêm
- **Widget Notification Center** hiển thị lần convert gần nhất: tên extension, trạng thái, thời gian tương đối và tổng số đã convert.
- **Tiến độ và badge trên Dock** khi đang có batch chạy.
- **App Intents mới**: mở Settings, ký lại extension cần chú ý, convert từ link Chrome Web Store, xem lịch sử convert; thêm menu "Recent conversions" ở menu bar.
- **Export/import settings của app** và danh sách key giữ/bỏ gọn được trên thẻ delivered sau lần convert có mang settings sang.

### Sửa lỗi
- **Fix All sửa đúng đường** (đăng ký vào Safari thay vì codesign ad-hoc) và claim busy đồng bộ, nên batch do shortcut gọi không còn báo "busy" ảo.
- **Tải xuống bị chặn trước khi đầy đĩa**: Content-Length khai báo vượt ngưỡng bị từ chối trước byte đầu tiên, byte stream được đếm, có timeout 60 s/300 s.
- **Icon menu bar cross-fade khi đổi trạng thái**, và fade bị ngắt giữa chừng không còn để icon mờ ở 25 % opacity.
- Polish chuyển động: transition hàng list, đếm số bằng numeric roll, hover lift, cross-fade pill nguồn gốc, accent sidebar trong Settings động, shake hàng batch fail, và sweep Reduce Motion toàn bộ để mọi animation đều về fade.

## 3.0.6-beta — 2026-12-01

### Sửa lỗi
- **Mở app từ menu bar hoặc Dock nay đưa cửa sổ lên trước.** Chọn "Mở Agent Duck" (hay bấm đúp icon Dock) khi đang ở app khác có thể để cửa sổ nằm sau app đó: activation policy không còn bị hạ về chế độ menu-bar giữa chừng khi đưa cửa sổ lên, và relaunch khi app đang ẩn vẫn khôi phục được cửa sổ.

## 3.0.5-beta — 2026-12-01

### Thêm
- **Header nhóm nguồn gốc trên cả hai danh sách extension.** Extension nay được xếp thành các mục có nhãn — của Agent Duck, đã convert, từ App Store, native — và chạm vào header thì gập nhóm lại (chevron xoay; cả bàn phím và VoiceOver đều tới được chỗ gập).
- **Liquid Glass cho các bề mặt còn lại.** Khung các bước chuyển đổi, thẻ hàng loạt, danh sách Chrome import và thẻ thiết lập nay nổi trên cùng một Liquid Glass với thẻ thả file và thẻ cài đặt (`.glassEffect` thật trên macOS 26, material đã tinh chỉnh ở các bản dưới).
- **Một lượt motion cho cửa sổ chính.** Vùng thả "thở" khi kéo file vào và glyph nhấp nháy, title đổi bằng crossfade; tick của bước hoàn thành nảy lên và phần trăm đếm số; knob của toggle kính pulse mỗi lần gạt; tiếng "reveal" nhẹ khi thả file được chấp nhận; danh sách gần đây trống trôi 2 nhịp rồi nghỉ; icon trên menu bar nảy một lần khi có bản cập nhật; sheet vào bằng một cú stamp; cửa sổ mở bằng fade + settle. Tất cả one-shot và chỉ transform, không animation lúc rảnh, Reduce Motion chỉ còn fade.

### Sửa lỗi
- VoiceOver không còn đọc cả hai title của vùng thả trong lúc crossfade, và nút menu bar không còn bị nảy lúc mở app khi bản cập nhật đã sẵn có từ trước.

## 3.0.4-beta — 2026-11-30

### Thêm
- **Nhãn nguồn gốc 4 nhóm trên mỗi dòng extension.** Phân biệt được extension của chính Agent Duck, extension do app này convert, extension từ Mac App Store (có MAS receipt), và extension native của người khác. Một picker cạnh ô tìm kiếm lọc danh sách theo nhóm, các nhóm được xếp: của app → đã convert → App Store → native.
- **Danh sách extension có animation.** Dòng trượt vào khi tìm kiếm/bộ lọc thay đổi, badge đếm số cuộn số, hover mượt hơn — tất cả đi qua motion token nên bật Reduce Motion thì chỉ còn fade.
- **Alert cập nhật của riêng app.** Cửa sổ cập nhật mặc định của Sparkle được thay bằng alert chữ của Agent Duck; alert "đã mới nhất" giờ chỉ nêu bản đang chạy thay vì in cả bản mới nhất trên feed bên cạnh. Kênh beta vẫn chỉ dùng khi bật toggle Kênh Beta.

### Thay đổi
- **Yêu cầu macOS 14.5 và Xcode 16 trở lên.** Deployment target lên 14.5 cho khớp sàn Xcode 16; appcast item có `minimumSystemVersion` nên máy Mac cũ không bị offer bản không chạy được.
- Panel extension gần đây rộng hơn (300 → 360 pt, cửa sổ tối thiểu 800).

## 3.0.2 — 2026-11-28

### Thêm
- **Nút làm mới trên danh sách extension.** Cả panel extension gần đây ở cửa sổ chính lẫn danh sách trong Cài đặt đều có nút làm mới, quét lại các thư mục cài đặt: bỏ đi extension đã xóa trong Finder, nhận lại app đã convert mà lần cài lại làm mất khỏi lịch sử, và phân loại lại các host native.
- **Nhãn native / đã convert.** Mỗi dòng extension nay có một nhãn nhỏ phân biệt extension native của Safari với extension do app này convert, và các host native tìm thấy trên đĩa cũng hiện thành một nhóm có nhãn riêng bên dưới danh sách.

### Sửa lỗi
- **"Khắc phục tất cả" không còn bị đứng giữa chừng.** Một tiến trình đã dừng nay được kết thúc cưỡng bức sau thời gian ân xá kể cả khi nó đang kẹt ở chỗ SIGKILL không tới được, và mỗi bản ghi trong một lượt hàng loạt — kể cả một lần ký lại đơn lẻ — đều có trần 15 phút: bản ghi nào vượt trần sẽ bị báo lỗi và lượt chạy đi tiếp thay vì làm treo cả đợt.
- **Bấm làm mới không còn làm khựng giao diện.** Việc quét thư mục cài đặt đằng sau nút làm mới và lúc mở app nay chạy off main thread.
- Engine không còn signal một process id đã được reap khi forward tín hiệu dừng, nên một pid bị recycle không còn bị signal nhầm.
- Danh sách bật/tắt extension của Safari nay được đọc một lần mỗi lần health check thay vì mỗi extension một lần, giảm các lần đọc bị TCC gate trên app nhiều extension.
- Lỗi khi cài đặt (ví dụ đầy đĩa giữa lúc copy) không còn đè lên extension đã cài trước đó: engine copy sang thư mục staging rồi swap atomic.

## 3.0.1 — 2026-11-27

### Thêm
- **Phân biệt extension native của Safari với extension đã convert.** Quét, màn hình health và ký lại nay nhận ra extension đã là native Safari app extension: nó có pill trạng thái kèm lý do không thể ký lại, và đợt ký lại sẽ bỏ qua thay vì lỗi giữa chừng.

### Gỡ bỏ
- **Bảng lệnh (⌘K).** Mọi lệnh trong đó đã có sẵn ở thanh menu, cửa sổ chính hoặc Cài đặt, nên bảng lệnh thừa hơn là giúp ích.

### Sửa lỗi
- Thả một lô mà hàng đợi từ chối không còn xoá thẻ kết quả trên màn hình: kết quả trước được giữ cho tới khi một lô thực sự được nhận.
- Caption thư mục page-script ở Cài đặt → Nâng cao vẫn hiện đúng thư mục app đang đọc, nhưng trên bản nâng cấp từ bản cũ, caption mô tả thư mục page-scripts cũ một cách chung chung thay vì in nguyên đường dẫn cũ.
- Cửa sổ Welcome và What's New được kẹp theo vùng nhìn thấy của màn hình, nên các nút luôn với tới được trên màn hình thấp; bản thân thẻ Welcome nay cũng cuộn được, nên nút Tiếp tục luôn với tới được cả trên cửa sổ rất thấp.
- Trên panel của lô đã xong, Return không còn kích "Mở Safari" (đồng thời đóng kết quả), và các nút của panel xếp dọc khi cửa sổ quá hẹp cho một hàng.
- Một lượt chuyển đổi bị kẹt không còn giữ slot engine suốt vòng đời của app: chuyển đổi của người dùng nay chạy trong giới hạn 20 phút, như bản rebuild của auto-updater.
- File history không đọc được mà cũng không di chuyển được thì nay được giữ nguyên và mở read-only trong lần chạy đó, thay vì bị ghi đè bằng một history rỗng.
- Style nút chính nay mờ đi khi bị disabled, nên "Khởi động lại ngay" không còn trông như bấm được khi đang chạy chuyển đổi.
- Output của tiến trình con do engine supervisor thu nay được giới hạn dung lượng (giữ đầu và cuối), nên helper nói nhiều cũng không thể ngốn bộ nhớ vô hạn.
- Nút gạt dạng glass trong Cài đặt nay đọc "Bật"/"Tắt" cho VoiceOver theo ngôn ngữ hiện tại thay vì từ tiếng Anh cố định.
- Checkbox extension trong mục nhập Chrome và ô thư mục page-script ở Cài đặt → Nâng cao nay có nhãn accessibility.
- Thoát app nay hỏi xác nhận khi đang tải từ store, và huỷ lượt tải khi thoát.
- `scripts/test.sh` tự truyền bundle id test-host khi Agent Duck đang được cài, nên lệnh test đúng tài liệu chạy xanh trên máy dev bình thường.
- `scripts/re-sign.sh` không còn bỏ dở cả loạt khi từ chối một extension native: nó bỏ qua app đó và thoát mã lỗi ở cuối nếu có app bị bỏ qua.
- Cho người nâng cấp thẳng từ 2.0.19: các fix tăng cứng nằm trong bản 3.0.0 nhưng chưa có mục changelog riêng (timeout cho từng tool ở đường ký lại, probe ký có giới hạn thời gian, race bấm đúp ở Ký lại tất cả / Sửa tất cả) được liệt kê ở đây cho rõ.
- Một extension đang bật trong Safari đôi khi vẫn bị gắn cờ "Chưa bật trong Safari" trong nhiều giờ: listing của PlugInKit chỉ được đọc một lần, và một kết quả rỗng thoáng qua thì dính cho tới lần quét tiếp theo. Listing rỗng nay được hỏi lại trước khi tính, và một kết quả notRegistered phải được một lần quét thứ hai xác nhận trước khi hiển thị.
- Registration nay được đối chiếu theo đúng đường dẫn cài đặt của extension, không còn chỉ theo bundle id, nên app bị dời chỗ hoặc được ký lại ở vị trí mới không còn bị báo nhầm là chưa bật; và pill nay phân biệt "Chưa đăng ký trong Safari" với "Đã tắt trong Safari" khi đọc được cài đặt extension của chính Safari — trạng thái không rõ không bao giờ bị coi là lỗi.
- Một kết quả "chưa đăng ký" dai dẳng không còn làm health monitor quét lại vài giây một lần suốt phiên: kết quả đã hiện trên màn hình chỉ được xác nhận một lần rồi để nguyên.
- Tool của engine nay chạy trong process group riêng và engine chuyển tiếp SIGTERM/SIGINT cho chúng, nên Hủy, giới hạn 20 phút và thoát app thực sự dừng được `xcodebuild`/`codesign` thay vì để chạy tiếp vào một workspace không bao giờ được dọn.
- Tool bị kill vì hết timeout nay giữ lại toàn bộ output đã ghi trước deadline trong log, thay vì trả về stream rỗng.
- Tiến trình con không còn thừa kế bảng fd của engine (close-on-exec mặc định), và `waitpid` bị signal làm gián đoạn không còn báo tool là đã chạy thành công.
- Warning của engine (ví dụ web-accessible resources sẽ 404) nay có trong run log, giới hạn 20 dòng cộng một dòng tổng kết để manifest tự viết không thể làm đầy log.
- `scripts/test.sh` nay còn kiểm mọi literal `String(localized:)` đều có mục tiếng Việt, nên message mới không thể ship thiếu bản dịch.
- Dọn dead code còn sót từ đợt đổi engine: parser đọc verdict từ report không còn được gọi và một hàm cắt log chỉ dùng trong test.

### Thay đổi
- Style nút chính và nút phụ nay là alias của một họ nút Raycast duy nhất, xoá phần code style trùng lặp.
- Xoá hai token animation không dùng (`durationFast`, `durationDeliberate`).

## 3.0.0 — 2026-11-26

Cửa sổ chính nhận cả một lô extension cùng lúc, và bảng lệnh mở bằng ⌘K.

### Thêm
- **Thả nhiều extension trong một lần.** Cửa sổ chính nhận cả lô `.crx`, `.zip` hoặc thư mục đã giải nén, hiện mỗi extension một thẻ, rồi chuyển đổi lần lượt từng cái.
- **Bảng lệnh trên ⌘K.** Chuyển đổi, chuyển đổi từ link cửa hàng, ký lại tất cả, sửa tất cả, xuất chẩn đoán, xuất thống kê, báo lỗi, kiểm tra cập nhật và nhảy tới bất kỳ trang Cài đặt nào đều nằm trong một ô. Gõ để lọc danh sách, nhấn Return để chạy lệnh đang chọn.
- **Panel kết quả cho lô đã xong.** Khi lô kết thúc, panel liệt kê kết quả từng extension, kèm các nút Thử lại mục lỗi, Mở Safari và Đóng.

### Thay đổi
- **Cả lô chạy ngay trong cửa sổ thay vì sheet modal.** Hàng đợi là một panel trong cửa sổ chính; khi đang chạy, mỗi thẻ hiện vị trí trong hàng đợi, bước đang chạy và loader phần trăm cho extension đang được chuyển.
- Kế tiếp bản 2.0.19.

## 2.0.19 — 2026-11-25

### Sửa lỗi
- Mọi lệnh công cụ trên đường ký lại (ditto, xattr, codesign, security, pluginkit, lsregister, và cả các bước đọc signing-account) đều có timeout, nên tool bị treo chỉ làm lỗi đúng bước đó thay vì làm cả đợt ký đứng yên.
- Khi một bước bị dừng, cảnh báo lỗi nay nêu tên công cụ bị treo thay vì chỉ "không hoàn thành trong N giây".
- "Ký lại tất cả" / "Sửa tất cả" chiếm quyền chạy ngay trước khi spawn task, nên bấm hai lần không còn sinh hai lượt codesign chạy đua trên cùng một bundle; đồng thời có loader phần trăm theo cả đợt thay vì chỉ dòng chữ "1/8…".
- Loader phần trăm chung giờ clamp giá trị về 0…1, không thể tràn thanh hoặc crash vì giá trị NaN.
- Sheet chi tiết của một extension không phải đang được ký lại không còn hiện loader đứng ở 0%.
- Engine chỉ cấp cho appex đúng các entitlement mà extension tự khai báo, chỉ ép riêng khóa sandbox — extension chỉ khai báo sandbox không còn bị ký kèm quyền network và đọc file.

### Thay đổi
- Kế tiếp bản 2.0.18 (appex được ký kèm entitlement sandbox, loader phần trăm trên sheet ký lại).
## 2.0.18 — 2026-11-25

### Sửa lỗi
- Engine ký từng appex của extension kèm entitlement sandbox (`--entitlements`), nên extension sau khi convert vẫn giữ quyền `com.apple.security.app-sandbox` — nguyên nhân gốc khiến Safari báo extension bị mất quyền sandbox cho tới khi tắt hẳn app rồi mở lại.
- Ký lại extension trong sheet chi tiết nay có loader phần trăm trong lúc app được chép, ký, kiểm tra, thay thế và đăng ký.

### Thay đổi
- Kế tiếp bản 2.0.17: cài từ store luôn hiện cửa sổ app, các lệnh công cụ ngoài trong engine có timeout kèm watchdog, và thẻ đang convert có loader phần trăm.
## 2.0.17 — 2026-11-25

Convert từ trang store không còn tự ẩn app đang chạy, một process ký bị treo không còn làm đơ cả lần convert, và card đang convert giờ có thanh phần trăm.

### Sửa
- **Cài từ trang store không còn tự ẩn app khi app đang chạy.** Cửa sổ app giờ luôn được đưa lên khi nhận `vibeduck://install`, vì một lần convert vẫn có thể phát sinh câu hỏi (ký bằng identity nào, dùng bản official không) mà chỉ cửa sổ app mới trả lời được — app bị ẩn thì trang store cứ poll một lần chạy mà user không thấy gì.
- **Process công cụ bị treo sẽ làm fail cả lần chạy thay vì treo luôn.** Engine giờ giới hạn thời gian cho các subprocess dễ treo trên keychain bị khóa hoặc timestamp server khôngreachable (`codesign`, `security find-identity`, `plutil`, `codesign --verify`, `lsregister`/`ditto`) và kill chúng sau timeout (SIGTERM, rồi SIGKILL). Lần ký app cũng bỏ `--deep` (đã deprecated) — `.appex` đã được ký riêng, ký lại toàn bộ lần nữa chỉ chậm thêm.
- **Card đang convert có thanh phần trăm.** Một thanh progress mảnh kèm số phần trăm nằm dưới danh sách các bước, chạy theo tiến độ phase; nếu fail thì đóng băng ở đúng bước bị lỗi.

## 2.0.16 — 2026-11-25

Cài từ trang store không còn convert "vô hình" nữa, và số đếm trong kết quả của engine đã khớp với các event nó phát ra.

### Sửa
- **Cài từ trang store sẽ tự bật app lên khi app đang tắt.** `vibeduck://install` headless trước đây luôn ẩn app; khi cửa sổ đã đóng (chỉ còn trên menu-bar) mà extension bên store vẫn chạy, lần convert chạy ngầm và mọi câu hỏi nó đưa ra (ký, bản chính thức) không thể trả lời được — trang store poll mãi. Giờ chỉ ẩn app khi đang có cửa sổ hiện; app đang tắt thì cửa sổ chính được đưa lên để convert chạy thấy được.
- **Số đếm trong `result` của engine khớp với các event của phiên.** Các issue ở stage packaging (ví dụ cảnh báo fallback signing) nay được ghi vào ledger của report lẫn phát ra, nên `counts.issues` trong result đúng bằng những gì run đã báo.

## 2.0.15 — 2026-11-25

Team id "cũ" không còn làm hỏng cả lần chuyển đổi nữa: engine tự fallback và báo cho bạn biết.

### Sửa
- **Engine coi `--team <id>` là nguyện vọng, không phải điều kiện.** Nếu không signing identity nào trong keychain khớp với id — cache tài khoản của Xcode có thể sống lâu hơn certificate mà nó nhớ — thì chạy không còn exit 1 với `SIGNING_NO_IDENTITY` nữa. Engine rơi về đúng như `auto` (identity Apple Development đầu tiên, không có thì ad-hoc), bắn một issue cảnh báo nêu rõ team không dùng được, và vẫn hoàn thành với exit 0. `SIGNING_NO_IDENTITY` nay chỉ còn xuất hiện khi bản build mismo trong `xcodebuild` hỏng vì ký.

## 2.0.14 — 2026-11-25

Bạn có thể tự chọn cách ký khi chuyển đổi: tự động với team tốt nhất, một team cụ thể, hoặc ad-hoc.

### Thêm mới
- **Picker Chữ ký trong Cài đặt.** Tự động (mặc định) ký bằng team tốt nhất trong keychain — trả phí trước, cá nhân sau — và chuyển sang ad-hoc nếu máy không có signing identity. Bạn cũng có thể chọn một team cụ thể, hoặc Ad-hoc một cách có chủ đích; chọn Ad-hoc sẽ không hiện cảnh báo ad-hoc nữa vì đó chính là điều bạn chọn.
- **`--team adhoc` trên engine.** Ép ký ad-hoc kể cả khi máy có signing identity. `--team auto` và team id cụ thể giữ nguyên hành vi cũ.

## 2.0.13 — 2026-11-25

Bản chính thức của dòng 2.0.12-beta: engine chuyển đổi chạy bằng Swift native, và việc chọn team ký chỉ dựa vào keychain.

### Thay đổi
- **Engine chạy bằng Swift native.** Việc chuyển đổi chạy trong `vibeduck-engine` — một binary đã biên dịch nằm ở `Contents/Resources/engine/`, khởi động như một tiến trình con chứ không phải trong Node. Engine crash không làm sập app, và hủy một ca chạy sẽ kill cả process group của nó. Runtime Node bundled đã được gỡ nên app nhẹ hơn hẳn, và entitlement `allow-jit` cũng đã được xóa.
- **Tiến trình báo cáo theo sự kiện có cấu trúc.** Engine báo các giai đoạn, vấn đề, thay đổi và artifact dưới dạng dòng JSON theo một hợp đồng có phiên bản, thay vì văn bản thường mà app phải tự phân tích.

### Sửa lỗi
- **Team ký lấy từ cache của Xcode chứ không phải keychain.** App có thể truyền cho engine một team id trong cache mà máy chưa từng cài certificate, và mọi ca chuyển đổi sau đó đều chết với lỗi "no signing identity for team". Giờ chỉ những team có signing identity trong keychain mới được chọn — trả phí trước, cá nhân sau — và ký ad-hoc chỉ là phương án cuối cùng khi máy không có identity nào.

## 2.0.12-beta — 2026-11-24

Engine chuyển đổi nay là binary Swift native được build sẵn trong app. Agent Duck không còn đính kèm runtime Node bên trong nữa.

### Thay đổi
- **Engine chạy bằng Swift native.** Việc chuyển đổi chạy trong `vibeduck-engine` — một binary đã biên dịch nằm ở `Contents/Resources/engine/`, được khởi động như một tiến trình con chứ không phải trong Node. Nếu engine crash thì app không bị sập theo, và hủy một ca chạy sẽ kill cả process group của nó.
- **App nhẹ hơn rất nhiều.** Runtime Node 26 bản bundled (hàng trăm MB) đã được gỡ; .app chỉ còn chứa engine đã biên dịch, và entitlement `allow-jit` mà Node cần cũng đã được xóa.
- **Tiến trình báo cáo theo sự kiện có cấu trúc.** Engine báo các giai đoạn, vấn đề, thay đổi và artifact dưới dạng dòng JSON theo một hợp đồng có phiên bản, thay vì văn bản thường mà app phải tự phân tích.

### Sửa lỗi (hotfix, 2026-11-25)
- **Team ký lấy từ cache của Xcode chứ không phải keychain.** App có thể truyền cho engine một team id trong cache mà máy chưa từng cài certificate, và mọi ca chuyển đổi sau đó đều chết với lỗi "no signing identity for team". Giờ chỉ những team có signing identity trong keychain mới được chọn — trả phí trước, cá nhân sau — và ký ad-hoc chỉ là phương án cuối cùng khi máy không có identity nào.
## 2.0.11-beta — 2026-11-19

Bản gia cố. Hai bản app không còn chạy engine cùng lúc được, app chạy với hardened runtime, và engine không còn tìm công cụ trong thư mục ai cũng ghi được. Một lỗ rò thật đã được bịt: settings đã lưu của extension có thể lọt vào file export.

### Đã sửa
- **Settings đã lưu có thể lọt vào file export.** Hàm quyết định "bản copy này giữ settings của người dùng, đừng đưa vào export" đọc từng file như UTF-8. Khi background script của extension không phải UTF-8, lần đọc thất bại và hàm trả lời "không", nên file export mang theo `chrome.storage` — token, mật khẩu, session — dạng chữ thường. Giờ nó đọc theo byte.
- **Hai bản app có thể chạy engine cùng lúc.** Mỗi bản tưởng mình là chủ duy nhất, nên cả hai cùng ghi file lịch sử và cùng cài đè lên một app. Bản thứ hai giờ báo Agent Duck đang chạy ở cửa sổ khác.
- **Zip bomb có thể làm đầy ổ.** Việc giải nén bị chặn bởi một watchdog đo dung lượng trong lúc chạy, thay vì kiểm sau khi xong.
- **Ký lại có thể để lại app ký dở.** Giờ nó làm trên một bản copy và chỉ thay vào khi chữ ký đã kiểm xong, và giữ nguyên entitlements của extension thay vì thay bằng bộ khác.
- **Chữ ký hỏng không bị phát hiện.** Bước khám sức khoẻ nhờ hệ thống kiểm con dấu, và đọc giá trị sandbox từ chính entitlement thay vì tìm một từ trong XML.
- **Bấm vào store có thể nuốt mất câu hỏi đang chờ.**
- **Vài chỗ chữ khó đọc.** Màu pill ở chế độ tối chỉ đạt 4.42:1 so với nền; giờ đã trên 4.5:1.

### Đã đổi
- **App chạy với hardened runtime.** Nó chặn việc tiêm thư viện lạ vào app — điều đáng lo vì app chạy Node bằng quyền của bạn. Notarize vẫn chưa làm.
- **Engine không còn tìm trong `/opt/homebrew/bin`.** Thư mục đó bạn và bất kỳ app nào cũng ghi được, mà engine dùng đường tìm kiếm đó để tìm công cụ ký extension.
- **Form góp ý hiện đúng thứ nó gửi**, và báo cáo không còn mang tên máy hay đường dẫn file của bạn.

### Ghi chú
- **Lần mở đầu tiên sau khi cập nhật có thể hỏi lại quyền đọc dữ liệu trình duyệt.** Thay đổi cách ký có thể reset quyền đó một lần.

## 2.0.10-beta — 2026-11-11

Menu giờ mở được đè lên cửa sổ full màn hình của app khác, và bấm biểu tượng không còn kéo bạn ra khỏi đó.

### Đã sửa
- **Menu mở được đè lên app đang full màn hình.** Khi cửa sổ Agent Duck đang mở và một app khác đang full màn hình, bấm biểu tượng không có gì xảy ra: cú bấm tới, menu được dựng, nhưng không có menu nào hiện ra. Giờ nó mở ngay chỗ bạn đang ở. Trước đây phải chuyển Space hoặc bấm vào Dock mới làm nó chạy.
- **Bấm biểu tượng không còn chuyển Space.** Cú bấm trước đây kích hoạt app, kéo bạn về Space có cửa sổ của nó. Giờ thì không.

### Thay đổi
- **App chạy nền mỗi khi bạn không ở trong nó.** Biểu tượng trên Dock và mục trong Cmd-Tab có mặt khi bạn đang dùng Agent Duck, và biến mất ngay khi bạn chuyển sang app khác. Đó là cái cho phép menu mở đè lên màn hình full của app khác.

### Ghi chú
- **2.0.9-beta đã được gỡ.** Bản đó đổi cách mở menu, và menu thôi mở được đè lên app full màn hình. Bản này quay lại cách mở của 2.0.8-beta và sửa đúng nguyên nhân.

## 2.0.8-beta — 2026-11-11

Báo cáo giờ đi thẳng tới form endpoint của nhà phát triển bằng một lần bấm, kèm những dòng nhật ký nói rõ lỗi.

### Thay đổi
- **Báo cáo đi bằng một lần bấm.** Bấm Gửi là báo cáo được đăng tới form endpoint của nhà phát triển. Không mở ứng dụng mail, không gì được đăng công khai, và app không có server riêng: báo cáo chỉ đi tới endpoint đó, và chỉ khi bạn bấm nút.
- **Nhật ký đến dưới dạng những dòng then chốt.** Trước đây nó bị cắt cho vừa một liên kết, làm mất phần cuối của lượt chạy và có khi mất cả những lần chuyển đổi cũ nhất. Giờ một lượt chạy dài được cắt còn những dòng đầu, mọi dòng mang tín hiệu lỗi, và những dòng cuối, và phần đầu mục ghi rõ đã bỏ bao nhiêu dòng.

### Đã sửa
- **Gửi hỏng thì báo cáo vẫn còn.** Báo cáo được ghi vào `~/Library/Application Support/Vibeduck/Reports` và biểu mẫu nói rõ ở đâu, thay vì đóng lại mà không cho biết gì.

## 2.0.7-beta — 2026-11-11

Một lần chuyển đổi hỏng giờ tự mời bạn báo lỗi, và báo cáo mang theo nhật ký giải thích nó.

### Mới
- **Báo lỗi ngay trên thẻ thất bại.** Khi chuyển đổi hỏng, thẻ có thêm nút Báo lỗi dưới nút Thử lại. Nút mở đúng biểu mẫu của Help → Báo lỗi…, với phần lỗi gì đã điền sẵn.
- **Báo cáo mang theo nhật ký.** 200 dòng cuối của lượt chạy được đưa vào nội dung issue, nên output của engine đến cùng báo cáo thay vì phải hỏi lại một vòng. Mọi đường dẫn tuyệt đối trong đó được đổi thành `<path>` trước — tên tài khoản và tên thư mục của bạn ở lại trên máy bạn. Các cờ và team id vẫn còn, vì đó mới là thứ người ta đọc nhật ký để tìm.

### Thay đổi
- **Tệp hỏng và engine hỏng được đếm riêng.** Thống kê trước đây ghi cả hai là một loại thất bại. Giờ là `invalidInput` và `engineLaunchFailed`, nên một lượt chưa từng chạy không còn trông giống một lượt đã chạy rồi hỏng.
- **Thất bại không rõ lý do được ghi là `unknown`.** Trước đây nó bị xếp vào thành công, làm tỉ lệ chuyển đổi đọc đẹp hơn thực tế.
- **Tệp thống kê lên phiên bản 2.** Thống kê do 2.0.6-beta ghi sẽ bắt đầu lại: tệp schema 1 được đọc là rỗng, vì tên các kết quả đã đổi.

## 2.0.6-beta — 2026-11-10

Mỗi lần chuyển đổi giờ ghi lại nó đã làm gì, và báo cáo lỗi mang theo bản ghi đó.

### Mới
- **Thống kê chuyển đổi.** Mỗi lần chuyển đổi ghi lại: extension nào (theo id Chrome công khai), thành công hay không, lỗi gì, và mất bao lâu. Không có gì nhận ra máy bạn hay bạn — không đường dẫn, không tên extension, không tài khoản — và ngày là mốc thời gian chi tiết nhất được giữ.
- **Báo lỗi kèm bản ghi.** Help → Báo lỗi… mở một biểu mẫu trong app: viết chuyện gì đã xảy ra, xem những lần chuyển đổi đi kèm, rồi gửi. Bấm Gửi là báo cáo được đăng tới form endpoint của nhà phát triển — app không tự gửi gì, và chưa bấm thì chưa có gì rời khỏi máy bạn. Help → Xuất thống kê chuyển đổi… ghi ra toàn bộ tệp nếu bạn muốn tự giữ. Cài đặt → Chung cũng có nút đó.

### Thay đổi
- **Tệp ứng dụng giờ tên là Agent Duck.** Bundle, file tải về và file cài đều mang tên bạn đọc ở mọi chỗ khác, nên Finder và tooltip trên menu bar thôi ghi Vibeduck. Bên dưới không gì xê dịch: cùng bundle identifier, cùng cài đặt, cùng tệp.

## 2.0.5-beta — 2026-11-10

Có kênh thử nghiệm để bật, menu thanh menu mở được trên app đang toàn màn hình, và app mang tên Agent Duck.

### Mới
- **Kênh thử nghiệm.** Settings → General có công tắc trỏ việc cập nhật sang một feed beta riêng. Bật lên để nhận bản dựng trước khi phát hành; tắt đi thì chỉ còn bản chính thức. Bản beta đã cài không bị hạ cấp — bản chính thức kế tiếp sẽ thay thế nó.

### Thay đổi
- **App mang tên Agent Duck.** Ở mọi nơi bạn đọc — tiêu đề cửa sổ, thanh menu, Dock, hộp thoại, extension trong Safari và biên bản chẩn đoán. Bên dưới không đổi: cùng bundle, cùng cài đặt, cùng đường dẫn.
- **Chuyển xong chỉ còn một nút.** Thẻ hoàn tất trước đây đưa cả Mở Safari Settings lẫn Mở app. Giờ chỉ còn Mở Safari Settings, nút chốt việc.
- **Bản chuyển mới mang bundle id Vibeduck.** Chúng được đặt tên `com.vibeduck.<extension>` thay cho định danh cũ. Các extension bạn chuyển trước đó giữ nguyên định danh đã cài.

### Đã sửa
- **Menu thanh menu mở được trên app đang toàn màn hình.** macOS không chịu hiện menu của một app regular trên Space toàn màn hình của app khác: cú click vẫn tới, menu vẫn được dựng, nhưng không có cửa sổ menu nào hiện ra. Giờ app giữ chế độ accessory mỗi khi không có cửa sổ nào trên màn hình, và macOS hiện menu bình thường ở đó. Icon trên Dock và mục trong Cmd-Tab trở lại ngay khi có cửa sổ mở.
- **Cài lại không còn nhặt extension của Safari.** Việc dựng lại danh sách từ đĩa từng nhận luôn cả extension chưa hề được chuyển — của Apple, hoặc cài từ App Store. Giờ chỉ đọc những cái do app này tạo ra.

## 2.0.4 — 2026-11-10

Icon thanh menu mở được trên mọi desktop, kể cả khi đang có app chạy toàn màn hình; cài lại app tìm lại được các extension đã chuyển đổi; và app mang tên Vibe Duck.

### Mới
- **Chỉ hiện những gì cần chú ý.** Danh sách gần đây có bộ lọc ẩn đi mọi thứ đang ổn, nên một danh sách dài thu lại chỉ còn những cái đang có vấn đề.
- **Mười lăm giây để hoàn tác.** Thời gian hoàn tác sau khi gỡ tăng từ năm giây lên mười lăm giây. Nếu bạn gỡ thêm một extension nữa trong lúc cái đầu còn hoàn tác được, thông báo nói rõ bạn sắp mất cái nào.
- **Cài lại vẫn thấy extension cũ.** Xoá app rồi cài lại từng để danh sách trống trơn trong khi Safari vẫn còn đủ extension. Giờ mỗi lần mở, app đọc lại các extension đã chuyển đổi trong `~/Applications` và dựng lại danh sách.

### Thay đổi
- **Ô tìm kiếm nằm dưới hai con số.** Ô tìm kiếm rời khỏi phần đầu và xuống hàng riêng bên dưới hai chip ổn định và cần chú ý, nên phần đầu trở lại một hàng và ô nhập có chỗ để gõ.
- **App mang tên Vibe Duck.** Tên giờ là hai chữ ở mọi nơi bạn đọc — tiêu đề cửa sổ, thanh menu, Dock, hộp thoại và biên bản chẩn đoán. Bên dưới không gì xê dịch: cùng bundle, cùng cài đặt, cùng đường dẫn file.
- **File tải về ghi rõ phiên bản.** File cài giờ tên là `Vibeduck-2.0.4.dmg` thay vì `Vibeduck.dmg`, nên một thư mục đầy file tải vẫn nói được cái nào là bản nào.

### Đã sửa
- **Icon thanh menu mở được trên mọi desktop.** Bấm vào có lúc chẳng có gì xảy ra, và bấm khi đang có app toàn màn hình thì cũng vậy. Giờ chính macOS mở menu thay vì phần giao diện của app, nên cú bấm không còn phụ thuộc vào desktop bạn đang ở hay app nào đang chạy.

## 2.0.3 — 2026-11-10

Tìm extension, hoàn tác khi gỡ nhầm, và gửi báo lỗi đều dễ hơn; màn hình thiết lập giờ nói trước cái giá của Xcode.

### Mới
- **Tìm và lọc extension.** Ô tìm kiếm ngay trên mỗi danh sách giúp tìm extension theo tên, và bộ lọc thu hẹp danh sách về những cái đang cần chú ý.
- **Hoàn tác khi gỡ nhầm.** Gỡ một extension giờ để lại năm giây kèm nút Hoàn tác, nên bấm nhầm không còn phải cài lại bằng tay.
- **Xuất báo cáo chẩn đoán.** Trợ giúp → Xuất chẩn đoán… ghi ra một file gồm phiên bản app, trạng thái bộ chuyển đổi, tình trạng Xcode và các vấn đề sức khoẻ, sẵn sàng gửi kèm khi bạn báo lỗi.
- **Chọn bản chính chủ một lần.** Khi chuyển đổi từ file, app giờ hỏi một lần cho mỗi extension: dùng bản chính chủ trên App Store hay bản đã chuyển đổi, thay vì cứ thế chuyển luôn.

### Thay đổi
- **Màn hình thiết lập nói giá trước.** Màn đầu tiên giờ ghi Xcode khoảng 4 GB và 30–60 phút, kèm chỉ dẫn tới những bước bạn làm được trong lúc chờ tải.
- **Cửa sổ cài đặt quay lại bản đồ nhiệm vụ.** Nền than phẳng của 2.0.2 vốn dành cho bản sau, nên tấm bản đồ, con dấu TUYỆT MẬT và đường nét đứt dẫn tới Applications trở lại.

### Đã sửa
- **Icon thanh menu hoạt động khi cửa sổ bị thu nhỏ.** Bấm vào chú vịt trước đây không có tác dụng nếu cửa sổ chính đang nằm trong Dock. Giờ cửa sổ được đưa trở lại.

## 2.0.2 — 2026-11-09

Sửa lỗi khi dùng app toàn màn hình, tinh chỉnh icon mũ, và làm mới cửa sổ cài đặt.

### Thay đổi
- **Cửa sổ cài đặt gọn hơn.** Cửa sổ kéo Vibeduck vào thư mục Applications giờ mang diện mạo Tiêu chuẩn của app — nền than xám trầm với một mũi tên rõ ràng duy nhất — thay cho tấm bản đồ nhiệm vụ kiểu 1.x.

### Đã sửa
- **Menu trên thanh menu hoạt động khi app khác toàn màn hình.** Bấm vào icon Vibeduck trên thanh menu giờ mở bình thường ngay cả khi bạn đang mở app khác ở chế độ toàn màn hình (full screen).
- **Mũ phớt chúc về phía trước.** Chiếc mũ phớt của Đặc vụ D giờ chúc nhẹ vành đen về phía trước đúng chuẩn điệp viên (kiểu Agent P), trên cả thanh menu và trong app.

## 2.0.1 — 2026-11-09

Bản sửa nhanh cho một lỗi làm máy Mac của bạn chạy chậm.

### Thay đổi
- **Engine chuyển đổi giờ nằm sẵn trong app.** Lần chuyển đổi đầu tiên bắt đầu ngay, không cần tải gì, và chạy được cả khi không có mạng.

### Đã sửa
- **Vibeduck không còn chiếm hết sức xử lý của máy.** Trong lúc chuyển đổi extension, chú vịt trên thanh menu có thể vẽ lại liên tục không ngừng. Việc này chiếm trọn một nhân xử lý, khiến bộ nhớ tăng lên tới hàng GB, và làm quá trình chuyển đổi bị kẹt. Giờ chú vịt chỉ nhấp nháy nhẹ khi Vibeduck đang làm việc, và mọi thứ khác chạy bình thường.
- **Mũ của chú vịt ở Chế độ Đặc vụ giờ đội đúng chiều.** Chiếc mũ phớt hếch lên về phía chú vịt đang nhìn, trong app, trên Dock và trên thanh menu.

## 2.0.0 — 2026-11-08

Giao diện mới toanh, kiểu hiển thị mặc định đơn giản hơn, và chuyển đổi thẳng từ liên kết Chrome Web Store. Cần macOS 13.5 trở lên.

### Mới
- **Hai chế độ: Tiêu chuẩn và Đặc vụ.** Chế độ Tiêu chuẩn là mặc định mới: chữ rõ ràng, chú vịt đơn giản. Thích vui hơn? Bật Chế độ Đặc vụ trong Cài đặt → Chung, app sẽ biến thành một câu chuyện điệp viên dí dỏm với chú vịt đội mũ phớt. Icon trên Dock và thanh menu cũng đổi theo.
- **Chuyển đổi từ liên kết Chrome Web Store.** Dán liên kết bằng ⌘V, thả liên kết vào cửa sổ, hoặc chọn Tệp → Chuyển đổi từ liên kết Web Store…. Vibeduck sẽ tự tải extension về và chuyển đổi giúp bạn.
- **Màn hình Có gì mới cho người lên từ 1.x.** Màn hình này hiện một lần, khi bạn mở 2.0 lần đầu. Muốn xem lại thì vào Trợ giúp → Có gì mới trong Vibeduck.
- **Mở Cài đặt Safari ngay từ màn hình hoàn tất.** Một nút bấm đưa bạn thẳng tới extension vừa chuyển đổi để bật lên. Bên cạnh còn có nhãn nhỏ cho biết extension đã được ký bằng tài khoản Apple miễn phí của bạn hay chưa.
- **Hướng dẫn cho máy chưa có tài khoản Apple.** Các bước cụ thể giúp bạn cho phép Safari chạy extension chưa được ký, kèm nút mở Safari. Bạn tìm thấy hướng dẫn này ở màn hình hoàn tất và trong phần thiết lập.
- **Âm thanh.** Một đoạn nhạc ngắn và tiếng đóng dấu ở Chế độ Đặc vụ, tiếng chuông nhẹ ở Chế độ Tiêu chuẩn. Chỉ phát khi máy Mac đang bật "Phát hiệu ứng âm thanh giao diện người dùng".

### Cải thiện
- **Thiết kế gọn gàng hơn ở mọi nơi.** Cửa sổ chính, Cài đặt, phần thiết lập, menu và các cửa sổ bật lên đều được thiết kế lại, đẹp ở cả chế độ sáng lẫn tối. Màn hình tiến độ, hoàn tất và báo lỗi giờ có hiệu ứng chuyển động nhẹ nhàng.
- **Cài đặt chia thành 4 tab.** Chung, Extensions, Nâng cao và Giới thiệu thay cho một trang dài. Bấm vào extension bất kỳ để xem chi tiết và biết Safari có chạy ổn với nó không.
- **Chọn English hoặc Tiếng Việt.** Lần mở đầu tiên, Vibeduck dùng ngôn ngữ của máy Mac.
- **Chuyển đổi nhiều extension cùng lúc mượt hơn.** Vibeduck chỉ hỏi về việc ký một lần, trước khi bắt đầu. Mục nào lỗi sẽ có nút Thử lại mục lỗi, và chi tiết của từng mục chỉ cách một cú bấm.
- **Thông báo lỗi dễ hiểu hơn.** Lỗi được giải thích bằng lời thường. Muốn xem đầy đủ thì bấm Xem chi tiết.
- **Dễ dùng hơn với bàn phím và VoiceOver.** Mọi công tắc trong Cài đặt đều có tên và bật tắt được bằng phím Space. VoiceOver đọc tiến độ và báo khi chuyển đổi xong, chữ trạng thái ở chế độ sáng cũng dễ đọc hơn.
- **An toàn hơn với liên kết từ trang web.** Khi một trang web nhờ Vibeduck cài hoặc gỡ thứ gì đó, Vibeduck sẽ hỏi bạn trước. Nút Add to Safari trên Chrome Web Store vẫn chỉ cần một cú bấm như cũ.
- **Chuyển đổi ổn định hơn.** Vibeduck giờ dùng đúng một phiên bản bộ chuyển đổi đã được kiểm tra kỹ (1.18.0), thay vì tự lấy bản mới nhất. Bộ chuyển đổi chỉ được cập nhật cùng với app. Công cụ hỗ trợ đi kèm cũng được nâng cấp, và mỗi lần tải về đều được kiểm tra để chắc chắn không bị giả mạo.
- **Dọn dẹp bên trong.** Icon app giờ là chú vịt đơn giản (mũ phớt chỉ xuất hiện ở Chế độ Đặc vụ). Cài đặt của extension quá lớn (trên 5 MB) sẽ được bỏ qua khi chuyển sang Safari, và nhật ký sẽ ghi lại điều đó. File và code cũ còn sót được dọn sạch, bản thử nghiệm của Vibeduck cũng không còn lẫn với app thật.

### Đã sửa
- Chuyển đổi xong là luôn hiện màn hình hoàn tất, kể cả khi cửa sổ đang bị ẩn.
- **File của bạn được an toàn.** Vibeduck chỉ xóa những bản sao do chính nó lưu. Xóa một mục trong lịch sử sẽ chuyển bản sao đó vào Thùng rác, ngoài ra không đụng tới gì khác.
- Chuyển đổi lại một extension không còn xóa mất file gốc của nó.
- Mọi extension bạn từng chuyển đổi bằng bản 1.x giờ đều hiện đủ trong lịch sử sau khi nâng cấp.
- Hủy và Thoát giờ dừng hẳn chuyến chuyển đổi đang chạy. ⌘Q thoát hẳn Vibeduck, còn đóng cửa sổ cuối cùng thì app vẫn nằm trên thanh menu.

## 1.6.3 — 2026-11-06

Bản tải về và bản cập nhật có địa chỉ mới.

### Cải thiện
- Vibeduck giờ tải về và cập nhật từ [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases), trang công khai chứa mọi phiên bản. Bạn không cần làm gì cả. Địa chỉ cũ vẫn chạy cho những ai chưa kịp cập nhật.

## 1.6.2 — 2026-11-06

Vài bản sửa nhỏ và menu tiện lợi trên thanh menu.

### Mới
- **Menu đầy đủ trên thanh menu.** Bấm icon Vibeduck trên thanh menu để xem các extension gần đây, bắt đầu chuyển đổi, nhập từ trình duyệt, mở Cài đặt hoặc phần giới thiệu, kiểm tra cập nhật hay thoát (⌘Q).

### Đã sửa
- **Cập nhật tự cài xong xuôi.** Bấm Cài đặt cập nhật là Vibeduck tự đóng rồi tự mở lại, thay vì nằm im trên thanh menu cho tới khi bạn tự tắt. Chuyến chuyển đổi nào còn chạy cũng được dừng trước.
- Phần giới thiệu giờ mở ra với kích thước bình thường. Trước đây cửa sổ bé tới mức không nhìn thấy.
- Danh sách thiết lập lần đầu giờ đã có tiếng Việt khi app chạy tiếng Việt.

## 1.6.1 — 2026-11-06

Logo mới, hiệu ứng chuyển động và cập nhật đơn giản hơn.

### Mới
- **Logo mới.** Chú vịt giờ đội mũ điệp viên, trên Dock, thanh menu, extension Safari và bộ cài.
- **Hiệu ứng chuyển động.** Trong lúc chuyển đổi, bạn sẽ thấy extension "di chuyển" vào Safari. Tới nơi thì được đóng dấu, còn nếu có lỗi thì màn hình khẽ lắc một cái. Nếu máy Mac đang bật Giảm chuyển động, mọi thứ sẽ đứng yên.
- **Bộ cài đẹp hơn.** Mở file tải về là thấy một tấm bản đồ nhỏ. Kéo Vibeduck theo đường kẻ vào Applications.
- **Ghi chú cập nhật theo ngôn ngữ của bạn.** Khi app chạy tiếng Việt, cửa sổ cập nhật hiện ghi chú này bằng tiếng Việt.

### Cải thiện
- **Cập nhật đơn giản hơn.** Bản cập nhật giờ chính là file bạn tự tải về, nên không phải nhập mật khẩu máy Mac nữa. Nếu bạn vẫn đang dùng Viaduct OpenGUI 1.4.0, bạn sẽ thấy liên kết để tự tải bản cập nhật.
- **Lời lẽ thân thiện hơn.** Chữ trong app, phần giới thiệu, thông báo và cả ghi chú này đều được viết lại, nghe như người thật nói chuyện chứ không giống sách hướng dẫn.

## 1.6.0 — 2026-11-06

Có tiếng Việt, tự kiểm tra extension, và nhắc trước khi quyền ký từ tài khoản Apple của bạn hết hạn.

### Mới
- **Tiếng Việt.** Mọi màn hình, menu và thông báo đều có tiếng Việt. Chọn Theo hệ thống, English hoặc Tiếng Việt trong Cài đặt → Chung. Nút Add to Safari theo ngôn ngữ của Safari.
- **Tự kiểm tra extension.** Vibeduck kiểm tra các extension đã chuyển đổi khi app mở, sau mỗi lần chuyển đổi, và cứ 6 tiếng một lần. Nếu extension nào bị cài sai hoặc Safari không còn nhận ra nó, bạn sẽ nhận được thông báo và thấy chấm đỏ trên icon thanh menu. Bấm **Sửa tất cả** trong Cài đặt → Extensions để sửa hết một lượt.
- **Nhắc trước khi quyền ký hết hạn.** Tài khoản Apple miễn phí chỉ cho phép ký extension trong một thời gian nhất định. Vibeduck nhắc bạn trước 30 ngày, nhắc lần nữa khi hết hạn thật, kèm các bước gia hạn trong Xcode. Gia hạn xong, app đề nghị ký lại toàn bộ.
- **Phần giới thiệu.** Một vòng giới thiệu ngắn những gì Vibeduck làm được. Tự mở một lần sau khi cập nhật, và mở lại lúc nào cũng được từ menu Trợ giúp hoặc Cài đặt → Giới thiệu.

### Cải thiện
- Màn hình chính đơn giản hơn: thả extension vào, bấm nút lớn, rồi xem lại ở mục chuyển đổi gần đây. Nhập extension từ trình duyệt khác có nút riêng.
- Ô thả file giờ là hình chiếc hộp thay cho mảnh ghép.
- Cài đặt → Giới thiệu có giao diện mới, và mấy màn hình còn sót của gói trả phí cũ đã được dọn đi.
- Mỗi phiên bản mới đều được kiểm tra để chắc chắn tải về suôn sẻ rồi mới phát hành.

## 1.5.1 — 2026-11-06

Vài bản sửa nhỏ, và đọc ghi chú cập nhật ngay trong app.

### Mới
- Đọc ghi chú cập nhật này trong Cài đặt → Giới thiệu.
- **Cài lại Extension Safari** trong Cài đặt → Extensions. Dùng khi nút Add to Safari biến mất: app cài lại nút này và mở cài đặt Safari để bạn bật lên.

### Đã sửa
- Icon trên Dock giờ đúng màu logo.
- Cài đặt → Giới thiệu hiện đúng phiên bản thay vì cứ đứng ở "1.0.0".
- Kiểm tra cập nhật luôn đi đúng địa chỉ chính thức.

## 1.5.0 — 2026-11-06

Viaduct OpenGUI đổi tên thành Vibeduck, kèm giao diện mới, công cụ mới và bộ chuyển đổi mới nhất (1.18).

### Mới
- **Tên mới, icon mới.** Vibeduck có tên mới và icon chú vịt ở khắp nơi: app, extension Safari, menu, cửa sổ và bộ cài.
- **Dữ liệu cũ được mang sang.** Lần đầu mở Vibeduck, app chuyển cài đặt, lịch sử và bộ chuyển đổi từ Viaduct OpenGUI sang, rồi cho app cũ vào Thùng rác.
- **Ký lại.** Trong Cài đặt → Extensions, ký lại một hoặc tất cả extension bằng tài khoản Apple miễn phí của bạn để Safari tiếp tục chạy chúng. Nếu máy chưa có tài khoản Apple, Vibeduck dùng chữ ký cơ bản thay thế.
- Cảnh báo khi Safari không chịu chạy một extension vì lỗi chữ ký.
- **Tùy chọn nâng cao cho lập trình viên:** bản thử nghiệm kèm trình xem nhật ký, tùy chọn cho thanh bên (side panel), và script tùy chỉnh chạy trên trang web.
- Extension Safari giờ có icon sắc nét ở mọi kích thước.

### Cải thiện
- Gỡ extension giờ dọn sạch mọi thứ nó để lại, kể cả mục chạy nền mà bản cũ thêm vào lúc khởi động máy.

### Đã sửa
- Ký lại extension không còn làm Safari ngừng chạy chúng.

### Nếu bạn lên từ 1.4.0
- Vì app đã đổi tên, bản cập nhật này cài bằng bộ cài thông thường. Máy Mac sẽ hỏi mật khẩu một lần.
- Safari coi extension của Vibeduck là extension mới. Bật nó một lần trong Safari → Cài đặt → Phần mở rộng.

## 1.4.0 — 2026-10-27

Bản phát hành đầu tiên, dưới tên Viaduct OpenGUI.

### Mới
- App Mac miễn phí để biến Chrome extension thành Safari extension.
- Không paywall, không giới hạn 7 ngày.
- Nhập extension từ Chrome và các trình duyệt tương tự.
- Mang cài đặt của extension sang Safari.
- Tự động cập nhật.
- Bộ cài sắc nét trên màn hình Retina.
