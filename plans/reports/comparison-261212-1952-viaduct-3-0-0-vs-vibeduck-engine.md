# So sánh Viaduct-CLI 3.0.0 với engine Vibeduck

- Ngày: 2026-12-12
- Yêu cầu: maintainer — so sánh bản 3.0.0 của Viaduct-CLI với engine của ta, xem có gì đáng đưa sang bằng ak-xia. Maintainer xác nhận cho phép so sánh và dùng ak-xia nếu cần.
- Repo đối tượng: https://github.com/Wodiom/Viaduct-CLI (công khai; v3.0.0 phát hành 2026-12-11).

## Kết luận trước

1. **Không có mục nào của 3.0.0 đáng dùng ak-xia.** Lý do đủ ba lớp, độc lập với nhau:
   - Kỹ thuật: 3.0.0 là sản phẩm Node.js trên npm; engine ta là binary Swift native và C2
     cấm bundle runtime ngoài. "Port" thực chất là viết lại toàn bộ sang Swift — ak-xia
     không tiết kiệm được công của phần đó.
   - Nguồn sự thật: năng lực mới duy nhất của 3.0.0 (cài lên iPhone/iPad) đi qua
     toolchain của Apple (`devicectl`, provisioning). Cách cài thiết bị iOS không có
     "logic bên phía họ" để port — mọi đường đều phải qua công cụ Apple, và nguồn
     tham chiếu hợp lệ của ta là tài liệu Apple, đúng như C3 đã chốt.
   - Pháp lý: Viaduct phát hành dưới PolyForm Shield, cấm dùng để xây sản phẩm cạnh
     tranh. Port code từ nó vào Agent Duck là đúng kịch bản rủi ro mà ADR-0005 tồn tại
     để né, và rủi ro license không xoá được về sau. Quyền cho phép của maintainer
     trong phiên làm việc không thay đổi điều khoản license của bên thứ ba.
2. **Ứng viên năng lực duy nhất: pipeline iOS/iPadOS** — cài extension đã convert lên
   iPhone/iPad đã pair. Đây là gap thật: engine ta hiện không có bất kỳ nhánh
   platform nào ngoài macOS (không có `platforms`/`devicectl` nào trong `Engine/`).
   Nếu lấy năng lực này, con đường đúng là wave clean-room từ tài liệu Apple,
   không phải ak-xia.
3. Phần còn lại của 3.0.0 là thay đổi phân phối (đổi tên package npm, tách Firefox
   ra lavaduct, gộp engine Safari trở lại viaduct) — không áp dụng được cho ta: ta
   không phân phối qua npm, chưa bao giờ làm Firefox, và engine ta vốn đã là một
   binary duy nhất từ đầu.

## Nguồn và giới hạn của lần so sánh

- Đã đọc: release notes công khai của v3.0.0 và v2.0.0 (GitHub), phần đầu README
  (mô tả năng lực sản phẩm).
- Không đọc source code của Viaduct-CLI.
- Phần mô tả hành vi transform của engine họ trong README **không** được dùng làm
  danh sách việc cho engine ta: C3 cấm dùng Viaduct làm tham chiếu hành vi, bất kể
  quyền đọc là gì. Báo cáo này giữ nguyên giới hạn đó.
- Fetch phần dưới README (mục iOS chi tiết) bị lớp duyệt của harness chặn hai lần.
  Kết luận không phụ thuộc vào nó: mọi chi tiết kỹ thuật của đường iOS, nếu làm,
  sẽ được lấy từ tài liệu Apple ở bước plan theo đúng C3.
- Quirk-coverage so với engine họ cố tình không được liệt kê trong báo cáo này vì
  cùng lý do C3 ở trên.

## Delta 3.0.0 (nguyên văn tóm tắt từ release notes)

Added:

- `--platforms ios --install`: build cho iPhone/iPad đã pair, ký bằng team Apple,
  cài thẳng; `--device <name|UDID>` chọn thiết bị.
- `--ipa <file>`: xuất .ipa ký team thay vì cài; `--unsigned` để tự ký.
- `--devices` (+ `--json`): liệt kê thiết bị pair kèm trạng thái kết nối và khoá.
- `--result <file>`: ghi kết quả lần cài iOS.
- Chặn trước khi build nếu Developer Mode tắt trên thiết bị.

Changed:

- Đổi package npm sang `@wodiom/viaduct`; không cập nhật cho `@magicelk235/viaduct`.
- Firefox chuyển hẳn sang lavaduct; viaduct giờ là converter chỉ dành cho Safari.
- Engine Safari gộp lại vào viaduct, bỏ package aqueduct riêng.

## Engine ta hiện có (bằng chứng trong repo)

- Convert Chrome → Safari trên extension thật: 76 extension lấy từ Chrome Web
  Store, 71 PASS / 5 ERROR (93%), 316 transforms, 0 blocking, 0 seqGaps
  (`.build/batch-test/STATS.md`, cập nhật 2026-12-12 18:04). Các ERROR gồm
  STORE_DOWNLOAD_FAILED (lỗi tải, không phải lỗi convert), no-result, và một
  PARSE_CHECK_FAILED.
- Packaging theo template dựng sẵn: 1,25 giây so với 21,6 giây route xcodebuild;
  convert không cần Xcode (C1).
- Ký ad-hoc hoặc Apple Development team; install vào /Applications và đăng ký
  appex qua PlugInKit.
- Contract JSONL với app: 6 loại event, 21 error code, transform kèm
  diffBytes/budgetBytes đo thật, report trung thực (C10).
- Quirks registry: 7 bản ghi, mỗi bản ghi có evidence, discoveredBy, confidence (C3).
- Batch-test lấy mẫu ngẫu nhiên từ store (C11) — instrument mà bên kia không công
  khai có.
- Lỗ hổng đã biết, không liên quan 3.0.0: analyzer phân tích trước convert của
  Giai đoạn F (`CompatibilityCheck.run` trả nil có chủ ý) — đã được track trong
  C5, không cần bất kỳ input nào từ Viaduct.

## Đối chiếu từng mục

| Mục trong 3.0.0 | Ta có chưa | Đánh giá |
|---|---|---|
| Cài extension lên iPhone/iPad (`--platforms ios --install`) | Chưa | Gap thật; ứng viên duy nhất |
| Chọn thiết bị (`--device`), liệt kê thiết bị (`--devices`) | Chưa | Thành phần của pipeline iOS |
| Xuất .ipa (`--ipa`, `--unsigned`) | Chưa (chỉ cài /Applications) | Chỉ có nghĩa đi cùng iOS |
| Chặn khi Developer Mode tắt | Chưa | Thành phần của pipeline iOS |
| Ghi kết quả cài (`--result`) | Chưa | Ta đã có report JSONL cho macOS; bản iOS sẽ thêm loại artifact |
| Đổi tên package npm | Không áp dụng | Ta không phân phối qua npm |
| Firefox tách sang lavaduct | Không áp dụng | Firefox chưa bao giờ là scope của ta |
| Engine gộp lại một package | Đã có sẵn | Engine ta vốn là một binary native duy nhất (C4) |
| Analyzer trước convert | Chưa (Giai đoạn F) | Đã được track nội bộ; không phải mục của 3.0.0 |

## Nếu lấy năng lực iOS: con đường đúng và chi phí thật

Con đường đúng: wave clean-room, nguồn sự thật là tài liệu Apple (Safari Web
Extensions trên iOS, `devicectl`, provisioning). Việc thật phải làm, ước tính sơ
bộ:

- HostTemplate cho iOS: stub app iOS dựng sẵn riêng — template macOS hiện tại
  không dùng lại được cho thiết bị.
- Giai đoạn thiết bị: phát hiện thiết bị pair, chọn thiết bị, trạng thái khoá,
  kiểm tra Developer Mode trước khi build.
- Giai đoạn ký: team identity + provisioning profile cho iOS; lưu ý tài khoản
  Apple Developer miễn phí có profile hết hạn sau 7 ngày — cần xác nhận chi tiết
  chính xác từ tài liệu Apple ở bước plan.
- Install qua toolchain Apple + báo cáo kết quả theo contract JSONL hiện có.
- Instrument C11 cho iOS: batch-test hiện chỉ đo end-to-end trên macOS; đường iOS
  cần thiết bị thật và một instrument riêng.

Ràng buộc bị đụng:

- C1 ("App chỉ chạy trên macOS; convert không cần Xcode"): route macOS mặc định
  giữ nguyên không cần Xcode, nhưng route iOS chắc chắn cần Xcode (devicectl đi
  kèm Xcode). Cần amend C1 rõ ràng: route iOS là opt-in, yêu cầu Xcode, và không
  làm route mặc định đổi.
- C11: mọi thay đổi đụng đầu ra convert phải có batch-test; đường iOS cần
  instrument mới vì không thể kiểm chứng tự động trên máy ảo theo cách hiện tại.
- Lịch sử: plan của wave v1.6.0 (`plans/261106-1625-v160-health-cert-release-vi`)
  từng chốt "No iOS target" cho wave đó. Đó là de-scope của một wave, không phải
  lệnh cấm sản phẩm vĩnh viễn, nhưng quyết định mở lại nên được ghi đè rõ ràng
  (ADR hoặc mục tiêu plan mới), không im lặng.

## Phương án

- **A. Giữ macOS-only.** Chi phí 0. Báo cáo này lưu lại làm bằng chứng đã cân
  nhắc.
- **B. Lập plan wave iOS clean-room** (không ak-xia): plan riêng, điều phối qua
  team dev năm vai trò, amend C1, instrument C11, nguồn là tài liệu Apple.
- **C. Vẫn ak-xia từ Viaduct-CLI.** Đây là đảo ngược ADR-0005: cần ADR mới ghi rõ
  lý do, đối thoại với luật sư về hệ quả PolyForm Shield, và chấp nhận rằng code
  đã đọc không thể "đọc lại". Không khuyến nghị; và về kỹ thuật cũng không mua
  được gì vì chênh lệch ngôn ngữ và C2.

## Câu hỏi chưa giải quyết

- Nhu cầu iOS có bằng chứng chưa (issue, người dùng hỏi, yêu cầu tính năng), hay
  hiện là giả định?
- Tài khoản Apple Developer của người dùng mục tiêu sẽ là paid hay free (ảnh
  hưởng tính khả dụng của profile ký)?
- Nếu làm wave iOS: scope có bao gồm xuất .ipa không, hay chỉ cài thẳng lên thiết
  bị pair?
