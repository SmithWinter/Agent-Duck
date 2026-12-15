# ADR 0005 — Đường license: clean-room

- Trạng thái: đã chốt và đã thi hành (cần luật sư xác nhận — xem mục cuối)
- Ngày: 2026-11-19
- Liên quan: [0001](0001-native-engine.md), [0002](0002-swift-over-rust.md)

> **Đây không phải kết luận pháp lý.** ADR này ghi lại hiểu biết của người viết
> code về một văn bản license, và một quyết định kỹ thuật rút ra từ đó. Việc
> app có vi phạm hay không, và clean-room có đủ để tránh vi phạm hay không, là
> câu hỏi cho luật sư. Xem mục "Cần luật sư xác nhận".

## Bối cảnh

App từng bundle một **engine ngoài viết bằng JavaScript**, chạy trên một Node
binary tự chứa — khoảng **284 MB** trong bundle, và engine đó chỉ hơn một
megabyte. Engine ngoài phát hành dưới một license cấm dùng phần mềm để làm sản
phẩm cạnh tranh, kèm định nghĩa "cạnh tranh" rộng: hàng hoá và dịch vụ vẫn cạnh
tranh khi viết bằng ngôn ngữ khác hoặc chạy trên nền khác, và **kể cả khi phát
hành miễn phí**.

Đó chính xác là thứ Agent Duck làm: nhận một Chrome extension và sinh ra một
Safari Web Extension — cùng input, cùng output, cùng người dùng, cùng mục đích.
Việc app miễn phí không cứu được.

**Điều quan trọng nhất trong ADR này:** viết lại engine bằng Swift **không**
làm vấn đề license biến mất. Một bản port sang ngôn ngữ khác vẫn là một sản
phẩm cạnh tranh. Cái duy nhất thay đổi kết luận là **nguồn gốc của code**, không
phải ngôn ngữ của nó.

Bối cảnh này đã đóng: engine ngoài không còn trong bundle, nên không còn nghĩa
vụ license của bên thứ ba nào đi theo bản phát hành. Phần còn sống của ADR này
là **quy trình clean-room** — thứ phải giữ cho engine hiện tại, vì nó là bằng
chứng duy nhất cho câu "code này viết mới".

## Quyết định

Đi theo đường **clean-room**: engine mới được viết lại từ đầu, không copy một
dòng code nào từ một engine có sẵn, và không suy ra hành vi của nó từ
code của nó. Nguồn sự thật là tài liệu Safari/WebKit của Apple,
`safari-web-extension-packager`, và các extension Chrome thật.

Ba đường đã cân nhắc:

| Đường | Nội dung | Kết luận |
|---|---|---|
| **1. Xin license thương mại** | Thoả thuận quyền dùng engine ngoài cho một sản phẩm cạnh tranh. | Loại. Rẻ hơn về công, nhưng không sửa được runtime nặng, không sửa được việc parse text, và đặt toàn bộ roadmap vào tay một bên thứ ba. |
| **2. Clean-room** | Viết lại từ đầu, nguồn sự thật là tài liệu Safari/WebKit và extension thật. | **Chọn.** Đây là đường duy nhất vừa giải quyết license vừa giải quyết kích thước và kiến trúc. |
| **3. Ngừng dùng** | Bỏ engine, ngừng phát hành bản convert, hoặc rút các bản đã phát hành. | Không chọn, nhưng phải biết đây là lựa chọn có thật nếu 1 và 2 đều thất bại. |

## Hệ quả

**Được:**

- Engine hiện tại không phụ thuộc license của bên thứ ba. Không còn nghĩa vụ
  noncompete, không còn `Required Notice` của người khác trong bundle.
- Giải quyết luôn kích thước, tốc độ và kiến trúc — xem
  [0001](0001-native-engine.md): binary release 1 591 200 byte, đóng gói khoảng
  1,25 giây một lần convert.
- Không còn rủi ro "tác giả đổi license ở bản sau". Một dependency bên ngoài có
  thể bị đóng băng bất cứ lúc nào bằng một bản phát hành mới; engine trong repo
  này thì không.

**Mất / rủi ro:**

- **4-6 tháng công không sinh doanh thu.** Đây là chi phí thật của clean-room.
- **Rủi ro trùng lặp ngẫu nhiên.** Hai người giải cùng một bài toán (dịch
  `chrome.*` sang Safari) có thể viết ra code giống nhau. Clean-room không miễn
  trừ điều đó; nó chỉ làm nó khó xảy ra hơn. Cần lưu bằng chứng thiết kế.
- **Không được dùng engine ngoài làm tài liệu tham chiếu hành vi.** Đây là điểm
  dễ vi phạm nhất: chạy nó như hộp đen để xem nó làm gì, rồi bắt chước, là vẫn
  đang dùng nó để xây sản phẩm cạnh tranh. Nguồn sự thật phải là tài liệu
  Safari/WebKit của Apple, `safari-web-extension-packager`, và các extension
  Chrome thật.

## Quy trình clean-room (ràng buộc kỹ thuật, không phải lời khuyên)

Để "clean-room" có nghĩa, nó phải kiểm chứng được:

1. Người viết engine **không đọc** source của engine ngoài. Source đó từng nằm
   trong `Resources/engine/` và đã bị gỡ khỏi repo cùng runtime.
2. Nguồn sự thật được ghi lại: mỗi quirk Safari trong registry phải trỏ tới một
   nguồn — tài liệu Apple, một WebKit bug, hoặc một thí nghiệm trên extension
   thật. Không được trỏ tới "engine kia làm thế".
3. Không copy comment, không copy tên hàm, không copy cấu trúc file. Đây là
   những thứ dễ copy nhất mà lại khó phát hiện nhất.
4. Có review chéo: một người chưa từng đọc source engine ngoài đọc code engine
   hiện tại và xác nhận nó không giống bản gốc.
5. Engine có LICENSE riêng của mình, và bundle không còn license của bên thứ ba.

## Cần luật sư xác nhận

Những câu sau **không** được trả lời trong ADR này, và cần người có chuyên môn:

- Việc phân phối các DMG cũ (đã phát hành trước khi đổi engine, đang phục vụ
  qua feed) có cấu thành vi phạm mục noncompete hay không.
- Clean-room như mô tả ở trên có đủ để tránh vi phạm hay không, và bằng chứng
  nào cần lưu.
- Có nghĩa vụ nào với người dùng đã tải các bản đó không (thu hồi, thông báo).
- Việc app không có file LICENSE riêng ở gốc repo có phải là một thiếu sót cần
  sửa hay không.

Cho tới khi có câu trả lời, quyết định kỹ thuật ở trên vẫn đúng: clean-room là
đường đi, và quy trình ở mục trước là thứ giữ nó đúng.

## Cách kiểm chứng quyết định này còn đúng

**1. Bundle chỉ còn engine của mình:**

```bash
# Kỳ vọng: đúng một file, vibeduck-engine
ls ".release/<bản mới>/stage/Agent Duck.app/Contents/Resources/engine/"
```

**2. Không còn license của bên thứ ba:**

```bash
# Kỳ vọng: rỗng — không có file license nào của bên thứ ba trong app
find ".release/<bản mới>/stage/Agent Duck.app" -iname "LICEN*"
```

**3. Không có code copy — kiểm tra thô nhưng hữu ích:**

```bash
# Kỳ vọng: mọi file .swift của engine đều có trong lịch sử của repo này,
# tức là không file nào xuất hiện như một khối được dán vào.
git log --oneline --diff-filter=A -- Engine/Sources/ | wc -l
```

Đây chỉ là kiểm tra thô. Nó bắt được một khối được dán vào, không bắt được copy
có sửa. Bước 4 mới là bước thật.

**4. Review chéo đã xảy ra:**

```bash
# Kỳ vọng: có ít nhất một bản ghi review của người chưa đọc source engine ngoài
ls docs/reviews/ 2>/dev/null | grep -i clean-room
```

Nếu không có bản ghi này, clean-room chưa được chứng minh — nó chỉ được tuyên
bố.

**5. Mỗi quirk có nguồn, và nguồn không phải engine ngoài:**

```bash
# Kỳ vọng: mọi bản ghi có trường evidence trỏ tới developer.apple.com,
# bugs.webkit.org, hoặc một thí nghiệm trên extension thật.
grep -rn "evidence" Engine/Sources/EngineQuirks/Registry.swift | head
```

## Amendment 2026-12-12 — đối chiếu năng lực với tài liệu công khai

Maintainer quyết định trong phiên làm việc 2026-12-12, sau ba report so sánh
(`plans/reports/comparison-261212-1952`, `-1954`, `swot-261212-1959`):

1. **Được phép đọc** release notes và README công khai của engine ngoài như đầu
   vào đối chiếu năng lực sản phẩm. "Học thế mạnh" hiểu là học **năng lực**, rồi
   tự thiết kế: mọi bản ghi mới trong
   [../specs/compatibility-model.md](../specs/compatibility-model.md) và
   `Engine/Sources/EngineQuirks/Registry.swift` vẫn phải có evidence độc lập
   (developer.apple.com, bugs.webkit.org, hoặc thí nghiệm trên extension thật
   tái lập được). "Bên kia làm thế" không phải evidence.
2. **Vẫn cấm, không đổi**: đọc source code của engine ngoài; copy code, comment,
   tên hàm, cấu trúc file; chạy nó như hộp đen để suy ra hành vi engine.
3. **Delegater trong các wave engine** không được mở source của engine ngoài —
   điều này ghi vào brief của từng wave (plan `plans/261212-2000-engine-gap-closure`).
4. Việc đọc README hành vi đã xảy ra ngày 2026-12-12 (report 261212-1954),
   **sau khi** các bản ghi quirk hiện có đã được viết với evidence riêng. Phần
   clean-room đã ship không bị ảnh hưởng; mọi tính năng mới đi vào engine từ
   danh sách đối chiếu phải qua review chéo như quy trình ở trên đã định.
5. Một nền tảng thứ hai (iOS) nằm trong roadmap của engine ngoài: **defer** —
   không vào scope; mở lại khi có bằng chứng nhu cầu người dùng thật.

Các câu hỏi cho luật sư ở mục "Cần luật sư xác nhận" vẫn nguyên trạng.
