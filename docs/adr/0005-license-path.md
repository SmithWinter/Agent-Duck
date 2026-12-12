# ADR 0005 — Đường license: clean-room

- Trạng thái: đã chốt (cần luật sư xác nhận — xem mục cuối)
- Ngày: 2026-11-19
- Liên quan: [0001](0001-native-engine.md), [0002](0002-swift-over-rust.md)

> **Đây không phải kết luận pháp lý.** ADR này ghi lại hiểu biết của người viết
> code về một văn bản license, và một quyết định kỹ thuật rút ra từ đó. Việc
> app có vi phạm hay không, và clean-room có đủ để tránh vi phạm hay không, là
> câu hỏi cho luật sư. Xem mục "Cần luật sư xác nhận".

## Bối cảnh

Engine đang bundle là Viaduct CLI 1.18.0. License của nó nằm ngay trong bundle:
`Resources/engine/LICENSE`, và nó đi theo vào app đã build
(`Contents/Resources/engine/LICENSE`). `Resources/engine/package.json` khai
`"license": "PolyForm-Shield-1.0.0"`.

Văn bản đó nói, nguyên văn:

> **Noncompete**
>
> Any purpose is a permitted purpose, except for providing any product that
> competes with the software or any product the licensor or any of its
> affiliates provides using the software.

Và định nghĩa "compete" rộng hơn người ta thường nghĩ:

> **Competition**
>
> Goods and services compete even when they provide functionality through
> different kinds of interfaces or for different technical platforms.
> Applications can compete with services, libraries with plugins, frameworks
> with development tools, and so on, **even if they're written in different
> programming languages or for different computer architectures.** Goods and
> services compete **even when provided free of charge.** If you market a
> product as a practical substitute for the software or another product, it
> definitely competes.

Phần đầu file nói thẳng ra bằng lời lẽ thường:

> you may NOT use it to build or provide a product that competes with this
> software or any other product from the licensor (**for example, using the
> Viaduct CLI to make a competing Chrome-to-Safari extension converter**).

Đây chính xác là thứ Agent Duck làm. App nhận một Chrome extension và sinh ra
một Safari Web Extension — cùng input, cùng output, cùng người dùng, cùng mục
đích. Việc app miễn phí không cứu được: câu "even when provided free of charge"
đóng đúng cửa đó.

**Hiện trạng.** App đang bundle Viaduct trong các DMG đã phát hành:
`Agent-Duck-2.0.10-beta.dmg` và các bản trước, cộng `appcast.xml` /
`appcast-beta.xml` đang phục vụ chúng. Nghĩa là việc phân phối đã và đang diễn
ra, không phải một kế hoạch.

**Điều quan trọng nhất trong ADR này:** viết lại engine bằng Swift **không**
làm vấn đề license biến mất. Câu "even if they're written in different
programming languages" trong mục Competition đóng đúng cửa đó. Một bản port
sang Swift vẫn là một sản phẩm cạnh tranh. Cái duy nhất thay đổi kết luận là
**nguồn gốc của code**, không phải ngôn ngữ của nó.

## Quyết định

Đi theo đường **clean-room**: engine mới được viết lại từ đầu, không copy một
dòng code nào từ Viaduct, và không suy ra hành vi của nó từ code của nó.

Song song, giữ đường **commercial license** như phương án dự phòng: nếu tác giả
Viaduct sẵn sàng cấp phép thương mại với điều kiện chấp nhận được, đó là con
đường ít rủi ro hơn và rẻ hơn 4-6 tháng công.

Ba đường đã cân nhắc:

| Đường | Nội dung | Kết luận |
|---|---|---|
| **1. Xin commercial license** | Liên hệ tác giả, thoả thuận quyền dùng cho sản phẩm cạnh tranh. | Giữ làm dự phòng. Rẻ hơn về công, nhưng không sửa được 284 MB Node, không sửa được việc parse text, và đặt toàn bộ roadmap vào tay một bên thứ ba. |
| **2. Clean-room** | Viết lại từ đầu, nguồn sự thật là tài liệu Safari/WebKit và extension thật, không phải Viaduct. | **Chọn.** Đây là đường duy nhất vừa giải quyết license vừa giải quyết kích thước và kiến trúc. |
| **3. Ngừng dùng** | Bỏ engine, ngừng phát hành bản convert, hoặc rút các bản đã phát hành. | Không chọn, nhưng phải biết đây là lựa chọn có thật nếu 1 và 2 đều thất bại. |

## Hệ quả

**Được:**

- Engine mới không phụ thuộc license của bên thứ ba. Không còn nghĩa vụ
  noncompete, không còn `Required Notice` của người khác trong bundle.
- Giải quyết luôn kích thước và kiến trúc — xem [0001](0001-native-engine.md).
- Không còn rủi ro "tác giả đổi license ở bản sau". Mục **New Products** của
  PolyForm Shield nói rằng nếu licensor đưa sản phẩm của bạn vào thế cạnh tranh
  bằng một bản mới, bạn chỉ được tiếp tục dùng **các bản có trước** — tức là
  một dependency bên ngoài có thể bị đóng băng bất cứ lúc nào.

**Mất / rủi ro:**

- **4-6 tháng công không sinh doanh thu.** Đây là chi phí thật của clean-room.
- **Rủi ro trùng lặp ngẫu nhiên.** Hai người giải cùng một bài toán (dịch
  `chrome.*` sang Safari) có thể viết ra code giống nhau. Clean-room không miễn
  trừ điều đó; nó chỉ làm nó khó xảy ra hơn. Cần lưu bằng chứng thiết kế.
- **Không được dùng Viaduct làm tài liệu tham chiếu hành vi.** Đây là điểm dễ
  vi phạm nhất và phải nói rõ: chạy Viaduct như hộp đen để xem nó làm gì, rồi
  bắt chước, là vẫn đang dùng nó để xây sản phẩm cạnh tranh. Nguồn sự thật phải
  là: tài liệu Safari/WebKit của Apple, `safari-web-extension-packager`, và các
  extension Chrome thật.
- **Các bản đã phát hành vẫn đang phân phối.** Đây là rủi ro tồn tại, không phải
  rủi ro tương lai. Mục **Violations** cho 32 ngày để khắc phục sau khi nhận
  thông báo bằng văn bản — nhưng đó là một lưới an toàn, không phải một kế
  hoạch.

## Quy trình clean-room (ràng buộc kỹ thuật, không phải lời khuyên)

Để "clean-room" có nghĩa, nó phải kiểm chứng được:

1. Người viết engine **không đọc** `Resources/engine/dist/`. Thư mục đó là code
   của Viaduct.
2. Nguồn sự thật được ghi lại: mỗi quirk Safari trong registry phải trỏ tới
   một nguồn — tài liệu Apple, một WebKit bug, hoặc một thí nghiệm trên
   extension thật. Không được trỏ tới "Viaduct làm thế".
3. Không copy comment, không copy tên hàm, không copy cấu trúc file. Đây là
   những thứ dễ copy nhất mà lại khó phát hiện nhất.
4. Có review chéo: một người chưa từng đọc Viaduct đọc code engine mới và xác
   nhận nó không giống bản gốc.
5. Engine mới có LICENSE riêng của mình, và bundle không còn
   `Resources/engine/LICENSE` của Viaduct.

## Cần luật sư xác nhận

Những câu sau **không** được trả lời trong ADR này, và cần người có chuyên môn:

- Việc phân phối các DMG hiện có (đã phát hành, đang phục vụ qua appcast) có
  cấu thành vi phạm mục Noncompete hay không.
- Clean-room như mô tả ở trên có đủ để tránh vi phạm hay không, và bằng chứng
  nào cần lưu.
- Có nghĩa vụ nào với người dùng đã tải các bản đó không (thu hồi, thông báo).
- Việc app không có file LICENSE riêng ở gốc repo có phải là một thiếu sót cần
  sửa hay không.

Cho tới khi có câu trả lời, quyết định kỹ thuật ở trên vẫn đúng: clean-room là
đường đi, và nó phải bắt đầu ngay vì nó là đường dài nhất.

## Cách kiểm chứng quyết định này còn đúng

**1. Viaduct không còn trong bundle:**

```bash
# Kỳ vọng: rỗng
find ".release/<bản mới>/stage/Agent Duck.app" -iname "*viaduct*"
grep -rn "viaduct\|Viaduct" project.yml Resources/bin/
```

`Sources/` không nằm trong lệnh grep vì nó phải giữ `com.viaduct.` — đường
migrate người dùng bản cũ và nhận diện extension đã convert, không phải engine.

**2. Không còn license của bên thứ ba:**

```bash
# Kỳ vọng: rỗng — không còn PolyForm Shield trong app
grep -rl "PolyForm" ".release/<bản mới>/stage/Agent Duck.app"
```

**3. Không có code copy — kiểm tra thô nhưng hữu ích:**

```bash
# Kỳ vọng: không có file nào trong engine mới trùng nội dung với dist/ của Viaduct
for f in $(find Sources/Engine -name "*.swift" 2>/dev/null); do
  grep -Ff "$f" Resources/engine/dist/*.js 2>/dev/null && echo "TRÙNG: $f"
done
# Kỳ vọng: rỗng
```

Đây chỉ là kiểm tra thô. Nó bắt được copy nguyên văn, không bắt được copy có
sửa. Bước 4 mới là bước thật.

**4. Review chéo đã xảy ra:**

```bash
# Kỳ vọng: có ít nhất một bản ghi review của người chưa đọc Resources/engine/dist
ls docs/reviews/ 2>/dev/null | grep -i clean-room
```

Nếu không có bản ghi này, clean-room chưa được chứng minh — nó chỉ được tuyên
bố.

**5. Mỗi quirk có nguồn, và nguồn không phải Viaduct:**

```bash
# Kỳ vọng: mọi bản ghi có trường source trỏ tới developer.apple.com, bugs.webkit.org,
# hoặc một thí nghiệm; không có bản ghi nào trỏ tới Viaduct.
grep -rn "source" Sources/Engine/Quirks/ 2>/dev/null | grep -i viaduct
# Kỳ vọng: rỗng
```

**6. Các bản đã phát hành đã được xử lý:**

```bash
# Kỳ vọng: có quyết định ghi lại (rút bản, hay chấp nhận rủi ro có văn bản)
grep -rn "PolyForm\|license" CHANGELOG.md README.md
```

Nếu chưa có gì trong CHANGELOG hay README về việc này, người dùng vẫn đang tải
các bản có Viaduct mà không biết, và quyết định này chưa được thi hành ở phần
khó nhất của nó.

## Amendment 2026-12-12 — đối chiếu năng lực với tài liệu công khai của đối thủ

Maintainer quyết định trong phiên làm việc 2026-12-12, sau ba report so sánh
(`plans/reports/comparison-261212-1952`, `-1954`, `swot-261212-1959`):

1. **Được phép đọc** release notes và README công khai của Viaduct-CLI như đầu
   vào đối chiếu năng lực sản phẩm. "Học thế mạnh" hiểu là học **năng lực**,
   rồi tự thiết kế: mọi bản ghi mới trong
   `docs/specs/compatibility-model.md` và `EngineQuirks/Registry.swift` vẫn
   phải có evidence độc lập (developer.apple.com, bugs.webkit.org, hoặc thí
   nghiệm trên extension thật tái lập được). "Bên kia làm thế" không phải
   evidence.
2. **Vẫn cấm, không đổi**: đọc source code của repo đó; copy code, comment,
   tên hàm, cấu trúc file; chạy nó như hộp đen để suy ra hành vi engine.
3. **Delegater trong các wave engine** không được mở repo đó — điều này ghi
   vào brief của từng wave (plan `plans/261212-2000-engine-gap-closure`).
4. Việc đọc README hành vi đã xảy ra ngày 2026-12-12 (report 261212-1954),
   **sau khi** 7 bản ghi quirk hiện có đã được viết với evidence riêng. Phần
   clean-room đã ship không bị ảnh hưởng; mọi tính năng mới đi vào engine từ
   danh sách đối chiếu phải qua review chéo như quy trình ở trên đã định.
5. iOS (năng lực mới của Viaduct 3.0.0): **defer** — không vào scope; mở lại
   khi có bằng chứng nhu cầu người dùng thật.

Các câu hỏi cho luật sư ở mục "Cần luật sư xác nhận" vẫn nguyên trạng.
