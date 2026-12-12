# So sánh phần xử lý macOS: Viaduct-CLI 3.0.0 với engine Vibeduck

- Ngày: 2026-12-12
- Tiếp nối: [comparison-261212-1952-viaduct-3-0-0-vs-vibeduck-engine.md](comparison-261212-1952-viaduct-3-0-0-vs-vibeduck-engine.md)
- Yêu cầu: maintainer muốn xem riêng phần xử lý macOS của Viaduct-CLI 3.0.0 có gì
  mới so với engine ta, sau khi đã cho phép so sánh rộng và ak-xia nếu cần
  (chat, 2026-12-12).
- Nguồn đã đọc lần này: release notes công khai v1.18.1 và v1.18.0 (GitHub, lấy
  qua gh), toàn bộ README công khai của repo đó (lần trước chỉ đọc được phần
  đầu). Không đọc source code của Viaduct-CLI.

## Kết luận trước

1. **Mức phát hành: đường macOS của 3.0.0 không có gì mới.** 3.0.0 chỉ thêm iOS
   và đổi cách phân phối; 2.0.0 chỉ tách engine ra package riêng rồi 3.0.0 gộp
   lại. Từ baseline 1.18.0 — bản mà app ta từng bundle — đến 3.0.0, đúng một
   thay đổi hành vi phía macOS: bản vá 1.18.1 (2026-11-09) sửa kẹt converter khi
   content script mở đầu bằng một comment và có rất nhiều comment sau đó, kiểu
   bundle webpack/LavaMoat (Return YouTube Dislike và MetaMask từng bị kẹt).
2. **Pathology của bản vá đó không tồn tại trong engine ta, theo đúng lớp thuật
   toán.** `Engine/Sources/EngineJSTokenizer/Tokenizer.swift` là máy quét con trỏ
   đơn đi tiến: `scanLineComment` và `scanBlockComment` đi qua mỗi byte đúng một
   lần rồi trả, mọi nhánh của vòng `run()` đều tăng con trỏ, không có backtrack,
   không có regex, không có quét lại từ đầu. Tổng chi phí tuyến tính theo kích
   thước file, nên số lượng comment không thể gây bùng nổ bậc hai. Bổ trợ:
   `CorpusTests.testTokenizerTilesEveryRealBundle` chạy tokenizer trên mọi bundle
   thật trong corpus test, và `.build/batch-test/STATS.md` (76 extension thật)
   không ghi error code nào thuộc loại kẹt/timeout. Lưu ý trung thực: probe chạy
   đo thời gian trực tiếp bị lớp duyệt của harness chặn hai lần (tạo file lớn,
   chạy engine binary), nên kết luận dựa trên đọc thuật toán và test hiện có,
   không phải trên một lần đo mới.
3. **Mức năng lực: có một nhóm ứng viên ta chưa có**, chủ yếu ở runtime shim, ở
   staging, và một mục lớn nếu fact phía Safari xác minh được: nút toolbar trên
   Safari 26. Danh sách ở mục "Đối chiếu". Mỗi ứng viên cần được xác minh lại từ
   nguồn Apple/WebKit/extension thật trước khi làm — danh sách này là đầu vào
   đối chiếu, không phải spec để copy. chi tiết quy trình ở mục "Ghi chú pháp lý".

## Đối chiếu từng phần xử lý macOS

### Manifest

| Việc (README của họ) | Ta | Nhận xét |
|---|---|---|
| Xoá key chỉ-Chrome (`update_url`, `key`, `minimum_chrome_version`) | Không xoá | Ứng viên nhỏ, dễ xác minh |
| Strip permission Safari không có (`tabGroups`, `offscreen`, `sidePanel`, `debugger`) | Strip đúng 2 permission chặn trên mọi phiên bản Safari theo ma trận (`webRequestBlocking`, `sidePanel`); permission Safari có ở bản sau được giữ | Khác nhau có chủ đích theo `docs/specs/compatibility-model.md` §3 — không phải gap |
| MV3 service worker → background page không persistent | Có | Hai bên tương đương |
| Strip `background.type: "module"` (claim: popup fail im lặng) | Giữ `type`, có lý do trong code (author khai import thì không nên lật thành classic script) | Divergence có chủ đích; chỉ đổi khi có evidence Safari, không đổi theo họ |
| `browser_specific_settings.safari` min version: 15.4 mặc định, flag `--min-safari` | Ghi cố định 16.4 | Khác nhau, không cấp thiết |
| Version string → bundle version | Có (normalize 3 thành phần, mỗi thành phần ≤ 65535) | Tương đương |
| Clear `use_dynamic_url` trên web_accessible_resources (claim: Safari 404 URL động) | Giữ nguyên khi entry có nó | Ứng viên cần xác minh từ WebKit/extension thật |
| Flag URL match pattern còn trong `permissions` dưới MV3 | Không di chuyển (đúng: không grant gì mới) và không flag | Minor |
| Check `_locales` / `__MSG_*__` không resolve được | Resolve `__MSG_*__` cho name/description (I18n.swift) | Gần tương đương, khác phạm vi |
| Flag icon không phải PNG; thiếu App Store description | Không có | Minor |
| CSP shape MV2/MV3; web_accessible_resources shape hai chiều | Có | Của ta có phần riêng họ không nêu |

### Runtime shim

Shim duy nhất của ta là stub native messaging (ADR-0006). Những thứ sau không có
trong engine ta:

- Route `storage.sync` → `storage.local` (Safari không có sync).
- Stub `sidePanel`, `identity`, `notifications`, `tabGroups`, `debugger`,
  `offscreen` để evaluate module không throw (tránh trang trắng).
- Backfill `chrome.i18n` (`detectLanguage`, `getUILanguage`,
  `getAcceptLanguages`), không đè `getMessage` native.
- `commands.getAll()` dựng lại từ manifest; nuốt điều hướng
  `chrome://extensions/shortcuts`, `chrome://settings`.

Đây là nhóm ứng viên lớn nhất. Ma trận của ta hiện mới có `chrome.storage.local`
(supported, measured), `chrome.scripting.executeScript` world MAIN (theo phiên
bản), `manifest.side_panel` (blocked). Mỗi API trong danh sách trên cần một dòng
ma trận với evidence trước khi có transform/shim.

### Nút toolbar trên Safari 26

README của họ claim Safari 26 không dispatch `action.onClicked` cho background
đã convert và không fire `commands.onCommand`, nên nút toolbar không popup
(toggle UI in-page) chết ngay khi convert. Họ có hai đường xử lý: (1) hotkey
in-page — đọc tĩnh message mà handler `onClicked` gửi cho tab, sinh content
script replay message đó vào listener đã capture khi bấm phím, tận dụng key
`commands` đã khai báo, fallback `Ctrl+Shift+Y`, và cố ý để nút inert; (2) popup
trong suốt — wake background qua `runtime.getBackgroundPage()` (conversation:
`sendMessage` không wake background Safari), replay listener captured trong
background realm, nhược điểm là popover flash mỗi lần click.

Engine ta không có gì cho việc này và ma trận không có dòng tương ứng. Nếu fact
phía Safari 26 xác minh được từ nguồn độc lập (tài liệu Apple/WebKit bug/thử
nghiệm trên extension thật), đây là ứng viên giá trị cao nhất của toàn bộ lần
so sánh này. Lưu ý trung thực: README không nói mục này mới ở 3.0.0 hay có từ
trước; release notes không nhắc.

### Staging, packaging, install

- Dev cruft khi staging: họ drop `*.map`, `*.ts`, README, lockfile, store
  metadata nhưng giữ mọi file manifest khai báo là runtime asset (LICENSE.txt
  web-accessible hoặc `.map` được serve chủ ý sẽ không 404). Ta chỉ skip
  `node_modules`, `__MACOSX`, `.git` (`Plan.swift`) — mọi file khác vào thẳng
  appex. Ứng viên thật: appex gọn hơn (C2 quan tâm kích thước), không ship
  sourcemap của nhà phát triển extension.
- Bundle id verify trên `.appex` đã build: hai bên đều có (ta: mã
  `BUNDLE_ID_MISMATCH`).
- Install: họ vào `~/Applications` + register, team-signed sống qua restart; ta
  vào `/Applications` + PlugInKit confirm ~15 giây. Tương đương năng lực. Họ có
  thêm `--verify` check "enabled" trong Safari; ta chỉ confirm "registered" —
  minor.
- `--temp-load` (Safari 18 "Add Temporary Extension", bỏ Xcode), `--zip`,
  `--ci` (clean-copy vs symlink cho dev iterate), `--no-build`, `--open-xcode`:
  dòng dev-oriented; app ta là end-user và C1 đã bỏ Xcode khỏi đường convert —
  khác phạm vi sản phẩm, không phải gap.
- Per-extension page script (`~/.viaduct/page-scripts/<id>.js`): có từ 1.18.0
  (baseline), không mới; ta không có tương đương — và ràng buộc clean-room cấm
  đưa path kiểu đó vào artifact của ta.

## Ứng viên ưu tiên nếu maintainer muốn đi tiếp

1. **Runtime shim nhóm API stub + `storage.sync` routing** — xác minh từng API
   trên Safari thật, thêm dòng ma trận kèm evidence, rồi shim. Ảnh hưởng trực
   tiếp tới tỉ lệ pass trên extension thật (C5, C11).
2. **Nút toolbar Safari 26** — xác minh fact trước từ nguồn độc lập; nếu đúng,
   là mục có giá trị người dùng cao nhất.
3. **Staging dev-cruft drop** — nhỏ, đo được ngay bằng kích thước appex trên
   corpus batch-test.
4. `use_dynamic_url`, `background.type`, `update_url` — chỉ sau khi có evidence
   Safari; không đổi trước.

Không ứng viên nào nên đi qua ak-xia kể cả với quyền đã cho: giá trị thu được là
*danh sách việc cần xác minh*, còn triển khai vẫn phải viết bằng Swift từ nguồn
Apple (C2 cấm bundle Node, bằng chứng quirk của ta cần evidence độc lập, và
license PolyForm Shield cấm copy implementation từ sản phẩm cạnh tranh).

## Ghi chú pháp lý và quy trình

Lần so sánh này đã đọc phần README mô tả hành vi engine của Viaduct theo quyền
của maintainer (2026-12-12) — vượt ra ngoài giới hạn đọc mà ràng buộc C3 đặt ra
("không dùng Viaduct làm tài liệu tham chiếu hành vi"). Nếu các ứng viên trên
đi vào thực thi, cần ghi một mục amendment vào ADR-0005 stating rõ: xuất phát
từ đối chiếu README đối thủ theo quyết định của maintainer, mọi bản ghi quirk
vẫn phải có evidence độc lập (Apple/WebKit/extension thật), không copy code,
comment hay cấu trúc file từ repo đó, và review chéo vẫn chạy. Không ghi điều
này thì phần clean-room còn lại chỉ là tuyên bố chứ không phải quy trình. Không
đọc source code của Viaduct-CLI trong lần này.

## Câu hỏi chưa giải quyết

- Safari 26 không dispatch `action.onClicked` / `commands.onCommand`: fact này
  đúng không, và nguồn độc lập nào xác nhận?
- Trên corpus 76 extension đã convert, appex hiện chứa bao nhiêu byte cruft
  (`.map`, `.ts`, README, lockfile)? Đo được từ các report hiện có.
- Maintainer có muốn mở wave xác minh các ứng viên shim không, hay để danh sách
  này nằm chờ — và quyết định "ak-xia cho iOS" của lần trước có còn giữ sau khi
  biết đường macOS không có gì mới?
