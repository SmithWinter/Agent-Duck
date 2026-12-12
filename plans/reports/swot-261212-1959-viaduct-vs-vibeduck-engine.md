# SWOT: engine Viaduct (bên đó) so với engine Vibeduck (bên ta)

- Ngày: 2026-12-12
- Tiếp nối: [comparison-261212-1952](comparison-261212-1952-viaduct-3-0-0-vs-vibeduck-engine.md)
  và [comparison-261212-1954](comparison-261212-1954-viaduct-macos-handling-vs-engine.md)
- Phương pháp: phía ta đánh giá từ bằng chứng trong repo (code, specs, STATS.md,
  ràng buộc C1–C11); phía bên đó chỉ từ tài liệu công khai (README, release
  notes v1.18.0 → v3.0.0) theo quyền của maintainer ngày 2026-12-12. Không có
  phép chạy head-to-head hai engine trong lần này, nên mọi so sánh số đều ghi rõ
  nguồn đo của bên nào.

## Engine Vibeduck (ta)

### Strengths

- Native Swift, một binary ~1,6 MB, không runtime ngoài (C2). So với thời còn
  bundle engine Node: 284 MB runtime và DMG ~97 MiB — đây là lý do tồn tại của
  engine mới.
- Convert không cần Xcode: template dựng sẵn, đo 1,25 giây so với 21,6 giây của
  route build trên cùng một máy (C1). Route mặc định tách khỏi xcodebuild nên
  không dính churn định dạng project của Xcode.
- Hợp đồng dữ liệu có kiểu giữa engine và app: JSONL, 6 loại event, 21 error
  code, `seq` nghiêm ngặt, version negotiation (docs/specs/engine-contract.md).
  App không parse prose; engine cũ không có gì tương đương.
- Report trung thực là bất biến: mọi transform phát event kèm diffBytes và
  budgetBytes đo thật, idempotency + parse check là post-condition, degradation
  nào cũng phải hiện (C10).
- Quirk registry 7 bản ghi, mỗi bản ghi có evidence, discoveredBy, confidence và
  fixture test bắt buộc (C3). Hành vi của engine kiểm chứng được từng mục.
- Instrument đo sản phẩm thật: batch-test lấy mẫu ngẫu nhiên từ Chrome Web Store
  — 76 extension, 71 PASS / 0 FAIL / 5 ERROR (93%), 316 transforms, 0 blocking,
  0 seqGaps (C11). Bên kia không công bố số tương đương.
- Tokenizer quét con trỏ tuyến tính — loại trừ cả lớp pathology parser mà
  1.18.1 của bên kia phải vá.
- Clean-room: engine mới không mang nghĩa vụ license của engine cũ vào sản
  phẩm (ADR-0005).

### Weaknesses

- Độ phủ runtime shim hẹp: chỉ có stub native messaging (ADR-0006). Chưa có
  routing `storage.sync`, stub nhóm API, backfill i18n, `commands.getAll` —
  nhóm mà lần đối chiếu 261212-1954 xác nhận là gap thật.
- Chưa xử lý nút toolbar trên Safari 26 (fact phía Safari chưa được verify độc
  lập — nếu đúng là điểm chết thấy được của extension đã convert).
- Staging không drop dev cruft: `.map`, `.ts`, README, lockfile vào thẳng appex
  của người dùng (chỉ skip `node_modules`, `__MACOSX`, `.git`).
- Analyzer trước convert chưa có — Giai đoạn F, `CompatibilityCheck.run` trả
  nil có chủ ý; bên kia có `--analyze --json` đã ổn định.
- `strict_min_version` cố định 16.4, không cấu hình theo extension.
- Chưa có đường iOS — ứng viên năng lực duy nhất của 3.0.0 mà ta chưa có.
- Dư âm Giai đoạn F: nhánh parse prose, fixture fake-cli cũ — việc dọn đã biết,
  chưa xong.
- App chưa notarize (C6); ngân sách DMG ~25 MB đặt từ trước khi đổi engine,
  chưa đo lại.
- Corpus 76 extension còn nhỏ; 5 ERROR chưa gỡ nốt (chủ yếu lỗi tải store, một
  PARSE_CHECK_FAILED, một no-result).
- Pháp lý tồn đọng: các DMG cũ chứa engine đối thủ vẫn đang phân phối qua
  appcast; các câu hỏi cho luật sư trong ADR-0005 chưa đóng.

### Opportunities

- Mở rộng shim theo ma trận + evidence: thắng trực tiếp trên tỉ lệ pass của
  corpus thật — đây là cùng một công việc với việc đóng Weakness số 1.
- Đường iOS clean-room từ tài liệu Apple — quyết định sản phẩm của maintainer,
  bên kia đang có lợi thế đi trước.
- Xử lý nút toolbar Safari 26 sau khi verify fact: khác biệt sản phẩm nếu làm
  đúng.
- Analyzer Giai đoạn F: đưa năng lực phân tích trước convert về parity.
- Drop dev cruft khi staging: appex gọn hơn, đo được ngay bằng corpus batch-test.
- Tốc độ (1,25 giây) + report trung thực + hợp đồng dữ liệu: định vị "công cụ
  đáng tin cho người dùng cuối" thay vì dev-tool.
- Notarization + kênh Sparkle: nâng độ tin cậy phân phối mà không đụng engine.

### Threats

- Safari đổi hành vi liên tục (Safari 26 là ví dụ đang nóng): mọi engine quirk
  đều phải đuổi; chậm một phiên là thua trên extension thật.
- Bên kia đi trước về độ phủ hiện tại và iOS — gap breadth là thật cho tới khi
  ta đóng.
- Template đóng băng có thể lệch yêu cầu Safari mới: `VDTemplateVersion` phải
  bump kịp thời, nếu không route "không cần Xcode" thành điểm đứt gãy.
- Rủi ro clean-room là rủi ro một chiều: một vi phạm nhỏ (comment "adapted
  from", copy cấu trúc) là mất giá trị pháp lý của cả engine. Kể từ khi
  maintainer cho phép dùng README đối thủ làm tham chiếu hành vi
  (261212-1954), ranh giới này càng phải được ghi bằng amendment vào ADR-0005
  và evidence độc lập cho mọi bản ghi mới.
- Câu hỏi luật sư về các bản phát hành cũ chưa trả lời — rủi ro tồn tại, không
  phải tương lai (chính ADR-0005 nói vậy).

## Engine Viaduct (bên đó) — theo tài liệu công khai

### Strengths

- Thâm niên và bảo trì tích cực: chuỗi release dày từ 8/2026; 1.18.0 vá theo
  định dạng project mới của Xcode 27, 1.18.1 vá kẹt converter trên bundle
  comment-heavy — phản ứng nhanh trên sản phẩm thật.
- Độ phủ hành vi rộng (mức công khai): manifest rewrite nhiều mục, runtime shim
  nhiều API, hai đường xử lý nút toolbar Safari 26, staging drop cruft nhưng giữ
  runtime asset được khai báo, analyzer với autoFixed/shimmed tách bạch.
- iOS đi trước: cài iPhone/iPad pair, .ipa, liệt kê thiết bị, guard Developer
  Mode (3.0.0).
- Thân dev: `--temp-load` (Safari 18 unsigned), `--ci`, `--no-build`,
  `--open-xcode`, `--analyze --json`, nhận URL store trực tiếp, magic-byte sniff
  archive, page-scripts per-extension như escape hatch, `--doctor`.
- Sản phẩm kép: CLI + Mac app; lavaduct láng giềng cho Firefox; 100 sao GitHub
  là tín hiệu cộng đồng.

### Weaknesses

- Phụ thuộc Node.js 18+ của người dùng (TypeScript, npm). Churn phân phối là
  bằng chứng chính họ: 2.0 tách engine ra aqueduct/lavaduct, 3.0 gộp lại và đổi
  cả tên package — ba lần phá tương thích trong một tháng.
- Pipeline cần Xcode full và chạy xcodebuild mỗi lần convert (theo README) —
  cùng bài toán mà route template của ta đã đo 21,6 giây trên máy ta; không có
  số đo công khai của họ để so trực tiếp, nhưng cấu trúc bắt buộc build là điểm
  chậm theo thiết kế.
- Lỗi parser từng xảy ra ở quy mô sản phẩm (MetaMask, Return YouTube Dislike
  kẹt — 1.18.1): chỉ ra mặt bằng của đuổi quirk bằng regex/parser trên Node.
- 3.0 cắt Firefox khỏi sản phẩm chính — scope thu hẹp lại Safari-only.
- Không công bố tỉ lệ pass trên corpus lấy mẫu ngẫu nhiên; bằng chứng chất
  lượng là danh sách extension nêu tên, không phải số đo tái lập được.
- Đầu ra của họ là CONVERSION_REPORT.md + JSON analyzer; không có gì tương
  đương hợp đồng event có kiểu với bất biến kiểm được (seq, counts khớp event)
  — đánh giá từ phía ta, README không mô tả gì kiểu này.

### Opportunities

- Nhu cầu "extension Chrome của tôi trên iPhone" là mảng vừa mở — họ đang giữ
  vị trí đầu.
- Cross-sell lavaduct cho người dùng cần Firefox.
- Mảng dev/CI (TestFlight, iterate nhanh với temp-load) — mảng ta không chơi.
- Mac app song song CLI mở rộng kênh.

### Threats

- PolyForm Shield cấm dùng sản phẩm để cạnh tranh: mọi khách hàng muốn nhúng
  converter vào sản phẩm khác đều phải thương lượng license — thu hẹp thị
  trường B2B/white-label của chính họ, đồng thời là lý do tồn tại của engine
  clean-room của ta.
- Đối thủ native không vướng license (ta): nhanh hơn trật tự về convert, không
  đòi Node, không đòi Xcode — áp lực trực tiếp lên cùng tệp người dùng cuối.
- Gắn chặt vào xcodebuild: mỗi lần Apple đổi định dạng project là một đợt vá
  (Xcode 27 đã chứng minh).
- Safari 26-type hành vi mới: cùng cuộc đuổi với mọi engine, không ai được
  nghỉ.

## Đọc chéo

- Ta mạnh hơn ở nền (nền tảng, tốc độ, hợp đồng dữ liệu, report trung thực,
  kỷ luật evidence, license sạch); họ mạnh hơn ở độ phủ hành vi hiện tại, mảng
  dev và iOS.
- Điểm yếu lớn nhất của ta (shim breadth, analyzer, Safari 26 toolbar, cruft)
  đều là việc làm được bằng chính quy trình evidence của ta — không cần và
  không nên mượn implementation của họ.
- Điểm yếu lớn nhất của họ (Node, xcodebuild mỗi lần convert, license chặn
  nhúng) là yếu cấu trúc — không sửa được bằng một bản patch.
- Cả hai cùng chịu một mối đe dọa: Safari đổi hành vi. Quyết định thắng thua ở
  đó là instrument: ai đo trên extension thật lấy mẫu ngẫu nhiên, người đó thấy
  trước. C11 của ta là lợi thế cấu trúc tại đúng điểm đó.

## Câu hỏi chưa giải quyết

- Fact Safari 26 về `action.onClicked` / `commands.onCommand` — verify từ nguồn
  độc lập trước khi xếp vào backlog (câu hỏi này đang mở từ report
  261212-1954).
- Quyết định iOS của maintainer (sau SWOT này: làm clean-room, ak-xia, hay
  bỏ) vẫn đang chờ sau lựa chọn "Vẫn ak-xia" ban đầu.
- Có muốn đo lại ngân sách DMG ~25 MB và rút 5 ERROR còn lại của corpus để
  cột Weakness phía ta bớt dài không — hai việc nhỏ, không cần wave lớn.
