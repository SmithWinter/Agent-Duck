# Risk register

Bảng rủi ro của engine chuyển đổi và của tầng app quanh nó. Mỗi dòng có: id, mô
tả, khả năng, tác động, cách giảm, dấu hiệu nhận biết sớm.

Ràng buộc mà các rủi ro này bám vào nằm ở [constraints.md](constraints.md). Định
dạng report — thứ nhiều rủi ro dưới đây dựa vào để phát hiện sớm — nằm ở
[specs/report-format.md](specs/report-format.md).

Thang đo: **khả năng** cao / vừa / thấp. **Tác động** ghi theo hệ quả, không ghi
theo cảm giác.

---

## Bảng

| ID | Rủi ro | Khả năng | Tác động | Cách giảm | Dấu hiệu nhận biết sớm |
|---|---|---|---|---|---|
| R-01 | **Nhiễm code bẩn — phần license đã đóng.** Rủi ro license của engine ngoài chấm dứt khi engine đó ra khỏi bundle ([ADR 0005](adr/0005-license-path.md)); phần còn sống là kỷ luật clean-room: có người chép code từ một engine có sẵn vì "chỉ một hàm thôi" | thấp | Không sửa được về sau. Phải viết lại phần đã nhiễm, hoặc tệ hơn: rủi ro pháp lý trên bản đã phát hành | Clean-room có kỷ luật (C3): không ai mở source của engine ngoài khi đang viết engine; chỉ đọc output quan sát được. Ghi nguồn từng quirk trong registry. Review định kỳ tên hàm/struct xem có trùng khớp lạ | Một PR có comment "adapted from", "port of"; tên type trùng khớp với codebase của một engine có sẵn; ai đó thêm một dependency ngoài vào `Engine/Package.swift` |
| R-02 | **Thiếu tri thức Safari.** Đội chưa biết đủ quirk của Safari/WebKit; phải vừa làm vừa dò, trong lúc đó engine convert ít extension đúng hơn mức người dùng mong | cao | Sản phẩm tệ đi trong mắt người dùng, và không có ngưỡng dừng thì việc dò quirk kéo dài vô hạn | Mỗi quirk học được ghi thành **một bản ghi registry** kèm nguồn, để tri thức tích luỹ thay vì nằm trong đầu một người. Cổng trước mỗi bản phát hành là corpus extension thật (C5) cộng tỉ lệ convert thành công đo được | Số bản ghi registry tăng chậm; cùng một lỗi Safari được sửa hai lần ở hai chỗ; câu hỏi "tại sao chỗ này có dòng if này" không ai trả lời được |
| R-03 | **Tokenizer sai ngữ nghĩa.** Tokenizer tự viết tìm đúng span nhưng hiểu sai nghĩa, nên sửa ra code vẫn parse được mà hành vi đã khác | cao | Tệ nhất trong danh sách: lỗi im lặng. Parse check xanh, idempotency xanh, người dùng chỉ phát hiện khi extension chạy sai | Ba post-condition bắt buộc (parse check, idempotency, diff budget) chặn được phần lớn. Thêm: mọi transform phải khai báo span nó sửa, và report liệt kê span đó để người đọc đối chiếu | Diff budget bị vượt thường xuyên; một transform sửa số dòng nhiều hơn dự kiến; report có mục `unparsed[]` khác rỗng |
| R-04 | **JSC crash hoặc OOM giết app.** JavaScriptCore dùng để kiểm tra parse, nhưng một file JS lớn hoặc bệnh lý làm JSC ăn hết bộ nhớ | vừa | Nếu JSC chạy in-process: app chết, người dùng mất cả phiên. Nếu chạy trong engine: engine chết, app sống nhưng run thất bại | JSC **chỉ** chạy trong tiến trình engine, không bao giờ trong app (ràng buộc C4). Đặt giới hạn kích thước file trước khi đưa vào JSC; file quá lớn thì bỏ parse check và ghi degradation thay vì thử | App crash log có `JavaScriptCore` trong backtrace; run thất bại với exit code do signal (không phải exit code engine tự trả); bộ nhớ engine vượt ngưỡng trên một extension cụ thể |
| R-05 | **Xcode đổi format project.** Apple đổi định dạng project hoặc hành vi `xcodebuild`, làm bước build/ký hỏng | vừa | Mọi lần convert thất bại cùng lúc, trên mọi extension. Không phải lỗi của engine | Vì project sinh bằng XcodeGen (ràng buộc C8), thay đổi định dạng chỉ cần sửa `project.yml` và template, không phải migrate từng project người dùng. **Đã có** kiểm phiên bản Xcode tối thiểu từ 2026-11-28 (`8941411`): `CLIRunner.minimumXcodeVersion = (16, 0)` cùng `xcodeVersion()`/`XcodeStatus.tooOld(version:minimum:)`, mọi màn hình (ConverterViewModel, MainCards, SetupView, UserModeView) chặn và báo rõ khi Xcode < 16.0. **Quyết định 2026-12-11 (ADR-0007):** route mặc định không còn gọi `xcodebuild` (đóng gói từ host template, ký bằng `codesign`), nên Xcode quá cũ không chặn convert nữa — trạng thái `tooOld` chỉ chặn bước tạo chứng chỉ ký; route `--packaging xcode` vẫn gọi `xcodebuild` và vẫn kiểm floor 16.0. **Quyết định 2026-11-30 (full-review-20261130, finding 1):** giữ floor 16.0 và nâng deployment target lên macOS 14.5 (`project.yml`) — Xcode 16 chỉ cài được từ macOS 14.5, nên ở 13.5 floor này sẽ chặn một dải OS với remedy không cài được; panel `.tooOld` nay có thêm nút tải Xcode từ trang Apple Developer. **Quyết định 2026-12-04:** deployment target lên macOS 15.0 — mọi máy chạy được app (kể cả Mac Intel bản 15–26) đều cài được Xcode ≥ 16, nên floor R-05 không còn chặn dải OS nào; macOS 14 bị loại. `ToolchainProbe` vẫn chỉ đo có mặt/đã chọn/đã setup (`Sources/Core/ToolchainProbe.swift:20-47`) | Tỉ lệ thất bại tăng vọt sau một bản Xcode mới; lỗi build giống nhau trên mọi extension; `xcodebuild -version` khác bản đã test |
| R-06 | **Corpus extension không đủ.** Bộ test toàn extension tự chế, nên engine xanh trong khi extension thật hỏng | cao | Mọi số liệu "đã test" đều vô nghĩa. Niềm tin vào engine dựa trên bằng chứng giả | Corpus phải có extension tải từ Chrome Web Store, ghim theo phiên bản, và có extension thật của người dùng (ràng buộc C5). Ghi rõ corpus có bao nhiêu extension và bao nhiêu loại manifest | Corpus chỉ có thư mục trong `Tests/Fixtures/`; không extension nào có content script phức tạp; tỉ lệ thành công trên extension thật không được đo ở đâu |
| R-07 | **Người dùng thấy nhiều lỗi hơn nên đánh giá app kém ổn định hơn.** Report trung thực phơi ra mọi degradation mà engine cũ đã âm thầm bỏ qua | cao | Đây là rủi ro thương mại, không phải kỹ thuật: sản phẩm trung thực hơn bị đánh giá tệ hơn. Có thể dẫn tới quyết định ngược là bỏ report | Không giảm bằng cách bớt report. Giảm bằng cách định khung đúng: "convert được kèm N caveat" thay vì "thất bại" (xem [specs/report-format.md](specs/report-format.md)). Đo riêng "convert thành công" và "convert thành công không caveat" để không trộn hai thứ | Phản hồi người dùng kiểu "bản mới lỗi nhiều hơn" trong khi tỉ lệ convert thành công không đổi; ai đó đề xuất ẩn degradation để "cho gọn" |
| R-08 | **Hai bên lệch contract version.** App và engine bundle trong cùng app nhưng lệch phiên bản giao thức, nên app đọc report sai | thấp | App hiển thị sai hoặc rỗng. Nguy hiểm vì trông như "convert thành công nhưng không có gì để báo" | Cờ `--contract-version` để hai bên thoả thuận trước khi chạy; app từ chối chạy khi lệch và nói rõ. Test một cặp app/engine lệch version | App báo "engine không tương thích"; report decode thất bại; `contractVersion` trong report khác hằng số app mong đợi |
| R-09 | **Report quá dài nên người dùng bỏ qua.** Trung thực tới mức không đọc được thì cũng như im lặng | vừa | Ràng buộc C10 được thoả về chữ nhưng thất bại về mục đích | Phân tầng: kết luận một dòng, caveat theo mức độ, chi tiết sau một lần bấm. Giới hạn số mục hiển thị mặc định, không giới hạn số mục trong file | Người dùng hỏi "thế tóm lại có dùng được không"; report dài hơn log; không ai mở file Markdown |
| R-10 | **Registry quirk phình thành code trá hình.** Quirk là data, nhưng dần dần mỗi bản ghi kéo theo một closure xử lý riêng | vừa | Mất toàn bộ lợi ích của quyết định "quirk là data": thêm quirk lại phải sửa pipeline | Registry chỉ chứa dữ liệu khai báo được (selector, pattern, cờ). Nếu một quirk cần logic, đó là dấu hiệu phải thêm **một loại transform mới**, không phải nhét closure vào bản ghi | Một bản ghi registry chứa closure hoặc tham chiếu tới type trong `Conversion/`; thêm quirk kéo theo sửa file pipeline |
| R-11 | **Native-messaging bridge bị đứt.** `NativeMessagingCallTransform` đổi call site sang `chrome.runtime.__vibeduckConnectNative`/`__vibeduckSendNativeMessage`, nhưng engine Swift không có runtime shim nào publish hai member này (chỉ engine Node cũ có, từ `d1b1f9a`). Extension đã convert mà gọi `connectNative` sẽ `TypeError` lúc chạy. QC xác nhận là bug thật (2026-11-25); đã sửa 2026-11-28 theo hướng A của ADR 0006 (xem mitigation) | cao nếu extension dùng native messaging | Extension native-messaging đã convert lỗi im lặng khi gọi bridge; người dùng ngỡ extension hỏng | Đã chốt theo [ADR 0006](adr/0006-native-messaging-bridge.md) và **đã ship hướng A** ngày 2026-11-28 (`98d79de` + `4529f71`): `NativeMessagingCallTransform` prepend stub shim vào từng file JS (`Engine/Sources/EngineCore/NativeMessagingShim.swift`), mọi call native-messaging trả về no-op kèm cờ `NATIVE_MESSAGING_CALL_UNSUPPORTED` trong report thay vì `TypeError`. Hướng B (relay host thật) vẫn giữ nguyên ngưỡng kích hoạt theo số liệu trong ADR 0006 | Trước 2026-11-28: background page báo `TypeError: ... is not a function` ở `__vibeduckConnectNative`. Từ `98d79de`: không còn TypeError; còn lại là các call bị no-op, đếm được qua mục `NATIVE_MESSAGING_CALL_UNSUPPORTED` trong report |

---

## Ba rủi ro cần theo dõi sát nhất

**R-03 (tokenizer sai ngữ nghĩa)** là rủi ro duy nhất mà ba post-condition có thể
vẫn xanh trong khi sản phẩm sai. Parse check chỉ chứng minh code còn hợp lệ cú
pháp; idempotency chỉ chứng minh chạy hai lần ra cùng kết quả; diff budget chỉ
chứng minh không sửa quá nhiều. Không cái nào chứng minh *nghĩa* được giữ. Vì
vậy report phải liệt kê span đã sửa để con người đối chiếu được — đó là lý do
`transforms[].files[]` và `changes[]` là bắt buộc, không phải tuỳ chọn.

**R-07 (người dùng đánh giá kém ổn định hơn)** là rủi ro dễ bị xử lý sai nhất.
Phản xạ tự nhiên là bớt report cho đỡ ồn. Làm vậy là vi phạm C10 và che mất chính
tín hiệu mà engine mới cần để cải thiện. Cách đúng là đổi cách định khung và đo
hai chỉ số riêng.

**R-02 (thiếu tri thức Safari)** quyết định thời gian. Nếu sau 4-6 tháng số bản
ghi registry vẫn tăng chậm, đó là dấu hiệu đội đang sửa triệu chứng chứ không
tích luỹ tri thức — và nên dừng lại đánh giá thay vì tiếp tục.

---

## Cách kiểm chứng tài liệu này còn đúng

Mỗi rủi ro phải có ít nhất một phép đo. Nếu một dòng trong bảng không đo được,
dòng đó là cảm tính và nên xoá.

```bash
# R-01 — không có dấu vết copy, và bundle không mang engine nào khác. Xanh hôm nay.
grep -rniE "adapted from|\bport(ed)? from" Sources/ Engine/     # phải rỗng
ls Resources/bin                      # "No such file or directory": không có runtime thông dịch

# R-02 — tri thức tích luỹ thành data, không thành if. Đỏ tới vòng quirk.
#   Đếm bản ghi registry; con số này phải tăng theo thời gian.
ls Engine/Sources/EngineQuirks/ && grep -c '"id"' Engine/Sources/EngineQuirks/*.json

# R-03 — ba post-condition tồn tại và có test. Đỏ tới Giai đoạn C.
grep -rn "parseCheck\|idempotency\|diffBudget" Engine/Sources/ Engine/Tests/

# R-04 — JSC chỉ trong engine, không trong app. Xanh hôm nay.
grep -rn "JavaScriptCore" Sources/    # phải rỗng

# R-05 — project vẫn sinh từ project.yml. Xanh hôm nay.
git status --porcelain Vibeduck.xcodeproj   # phải rỗng
grep -n "xcodegen" build.sh scripts/*.sh
# Kiểm Xcode tối thiểu từ 8941411 (16.0); từ ADR-0007 chỉ chặn thẻ tạo chứng chỉ,
# không chặn convert:
grep -n "minimumXcodeVersion" Sources/CLIRunner.swift

# R-06 — corpus có extension thật, không chỉ fixture tự chế. Đo bằng tay.
ls Tests/Fixtures/
#   corpus thật phải nằm ngoài repo (bản quyền) và có manifest ghim version

# R-07 — hai chỉ số được đo riêng. Đỏ tới Giai đoạn E.
grep -n "caveatCount\|convertible" Sources/Core/ConversionStats.swift

# R-08 — contract version được kiểm trước khi chạy. Đỏ tới Giai đoạn F.
grep -rn "contract-version\|contractVersion" Sources/ Tests/

# R-09 — report phân tầng, không đổ hết ra một chỗ. Xanh hôm nay.
grep -n "lineCount" Sources/Features/Shared/LogExcerpt.swift

# R-10 — registry chỉ chứa data. Đỏ tới vòng quirk.
grep -n "\-> Void\|closure\|((" Engine/Sources/EngineQuirks/
```

**Đỏ không phải hỏng.** Năm phép đo trên đỏ hôm nay vì thứ chúng đo chưa tồn tại
— registry quirk là vòng quirk, ba post-condition là C, `contractVersion` là F,
hai chỉ số caveat là E. Đỏ là trạng thái đúng của một phép đo trỏ vào việc chưa
làm, và nó tự xanh khi giai đoạn đó xong.

Điều không được làm là **làm cho nó xanh giả**. Ba phép đo cũ ở đây grep vào
`Sources/Conversion/QuirkRegistry.swift` và `Package.swift` — những file không
tồn tại — với `2>/dev/null`, nên chúng in ra rỗng và trông như đạt. Một phép đo
không thể đỏ thì không phải phép đo; nó là bằng chứng giả, và tệ hơn không có gì.
Đường dẫn đúng của registry là `Engine/Sources/EngineQuirks/`
([architecture/overview.md](architecture/overview.md) §5).

Với R-03 và R-06, kiểm chứng thật là chạy corpus và đọc report, không phải grep.
Xem mục cuối của [specs/report-format.md](specs/report-format.md).
