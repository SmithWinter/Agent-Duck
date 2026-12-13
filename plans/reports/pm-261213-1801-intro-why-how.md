# PM — wave "Intro why/how": cửa sổ Hướng dẫn sử dụng nói rõ tại sao và dùng thế nào (18:01)

## Kết quả

Phàn nàn của user (17:43): cửa sổ chào — chính là mục "Hướng dẫn sử dụng…" trong
menu (`menubar.menu.briefing`) — "còn quá sơ sài, chưa nói rõ tại sao người dùng
nên sử dụng và sử dụng như thế nào". Chẩn đoán đúng: nội dung cũ chỉ liệt kê 3
tính năng, không có WHY lẫn HOW.

Nội dung mới (commit local `73293d87`, chưa push):

- **WHY** ở subtitle: "Đa số extension chỉ có cho Chrome, không cài thẳng vào
  Safari. Agent Duck chuyển ngay trên máy, giữ nguyên cài đặt, không cần lập
  trình." — bỏ câu mô tả engine chung chung.
- **HOW** ở 3 hàng card, giờ là 3 bước tuần tự theo luồng thật, icon đổi thành
  badge `1/2/3.circle.fill`:
  1. Chọn hoặc nhập extension — thả .crx/.zip/.xpi/thư mục vào thẻ "Chọn hoặc
     kéo thả extension", hoặc nhập từ Chrome/Brave/Arc/Edge/Vivaldi/Opera kèm
     nguyên cài đặt.
  2. Chuyển đổi, ký và cài tự động — engine có sẵn chạy offline, ký bằng chứng
     chỉ Apple của bạn, cài luôn.
  3. Bật trong Safari & theo dõi liên tục — Safari → Settings → Extensions,
     Agent Duck ở thanh menu báo trước 30 ngày khi chứng chỉ sắp hết hạn.
- Đủ 4 biến thể (standard/agent × vi/en), agent giữ giọng đặc vụ. Ba thông tin
  của nội dung cũ (mọi định dạng, nhập Chromium kèm cài đặt, health check 30
  ngày) vẫn còn trong 3 bước.
- `docs/features/intro.md` viết lại phần Welcome kèm sửa các tham chiếu dòng
  đã lệch từ trước (App.swift 528→588, 472→562 key…) để lệnh kiểm chứng của
  chính file đó pass lại.

## Đợt làm việc theo 5 vai trò

| Vai | Model | Kết quả |
|---|---|---|
| Designer | gemini-4-hydrogen | Brief copy 4 biến thể + layout note đổi 3 SF Symbol; chuỗi trích dẫn được PM kiểm chứng khớp `main.drop.idle.title`. Report `designer-261213-1743`. |
| Developer | deepseek-v4-1-flash-1017 | Commit `73293d87` (7 file, minimal diff), 4 bảng .lproj sinh lại, docs verification chạy lại toàn bộ. Report `developer-261213-1746` (commit `4bbb2980`). |
| Tester | zai-glm-5-3-flash | PASS đủ 8 tiêu chí với bằng chứng tự chạy: `gen-copy --check` 562 key, `scripts/test.sh` 1066 test 0 fail, 6 nhóm lệnh kiểm chứng docs khớp. Report `tester-261213-1752`. |
| QC | mistral-large-4-0 | PASS cả 6 mục A–F, verdict **SHIP**, không finding chặn. Chấp nhận sửa tham chiếu dòng ngoài brief (lý do: lệnh kiểm chứng của docs phải pass). Report `qc-261213-1756`. |
| PM | controller | Soi diff khớp brief từng ký tự; chạy lại full suite lần cuối; ghi report này. |

## Kiểm chứng

- PM soi diff `73293d87`: `copy.json` đúng 28 giá trị (7 key × 4 biến thể)
  khớp bảng Designer duyệt; `IntroView.swift` chỉ 3 dòng symbol; commit message
  conventional, không AI reference.
- Full suite: Developer và Tester chạy độc lập đều xanh 1066/1066; PM chạy lại
  lần cuối lúc 18:02 trước khi chốt — exit 0, **1066 test / 0 failures**,
  "TEST SUCCEEDED", cả 4 bước xanh (appcast writer, dry-run publishes nothing,
  re-sign sweep, copy tables 562 key + localization gate, batch test picker).

## Rủi ro còn lại

1. **Chưa ai mở trực quan cửa sổ Welcome render nội dung mới** (Tester + QC đều
   flag, advisory): `CopyText` là `Text` thường không lineLimit nên subtitle tự
   wrap; CTA nằm ngoài ScrollView và `clampedSize` giữ nút luôn trong màn hình.
   Trước khi publish, mở bằng mắt menu "Hướng dẫn sử dụng…" đủ 2 mode × 2 ngôn ngữ.
2. Bản đang cài ở `/Applications` vẫn là 3.0.14-beta build trước — chưa có bản
   build mới chứa nội dung này.

## Câu hỏi còn ngỏ (không tự làm)

1. Push 2 commit product + các commit records lên origin — chờ user quyết.
2. Build/thay bản app đang cài và bump version để phát hành — chờ user ra lệnh.
