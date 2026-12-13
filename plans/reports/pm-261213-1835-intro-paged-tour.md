# PM — wave 2 "Intro paged tour": cửa sổ Hướng dẫn sử dụng thành tour 4 trang + animation (18:35)

## Kết quả

User hỏi (18:03): "Có thể chia thành từng trang và animation sinh động không" —
trên nền wave 1 (nội dung WHY/HOW). Xong: cửa sổ Welcome giờ là tour 4 trang
trượt ngang với animation từ token gốc, đã qua đủ 5 vai trò, QC verdict SHIP.

Hai commit product, local, chưa push:

- `be65fa8c` feat(intro): turn the welcome window into a four-page tour —
  `IntroView` viết lại thành host 4 trang (mark + stage + footer), file mới
  `Sources/Features/Intro/IntroTourPages.swift` (Hero + Step page), 4 key copy
  mới `briefing.page.next/back/step/dot` (copy.json 138 → 142 key, 4 biến thể
  mỗi key), 4 bảng .strings sinh lại, docs/features/intro.md mô tả tour.
- `4c62f123` fix(intro): center the mark with the page in the tour stage — PM
  áp FIX duy nhất từ Designer audit: đưa DuckMark vào khối căn giữa của stage
  (VStack mark+page giữa hai Spacer, cách 16pt), mark vẫn ngoài khung lật trang;
  cập nhật lại toàn bộ tham chiếu dòng trong docs.

Cấu trúc tour: trang 1 Hero (title + WHY subtitle + stamp agent mode) → trang
2-4 là 3 bước HOW (pill "Bước n/3" + badge n.circle.fill + glowRing + title +
desc) → "Bắt đầu ngay" đóng cửa sổ. Chuyển trang asymmetric slide+fade theo
`Theme.Motion.gentle` (direction đặt trước `withAnimation`), stagger reset theo
`.id(currentPage)`, chấm trang active giãn 22pt nảy `bouncy`, DuckMark
Pulse/Drift/nghiêng theo trang, thu nhỏ làm bạn đồng hành. Keyboard: Enter đi
tiếp / đóng, ←/→ clamp 0…3 (→ ở trang 4 KHÔNG đóng), Esc đóng mọi trang.
Reduce Motion: mọi thứ rút về fade 150ms, bỏ move/scale/tilt/delay. WhatsNewView
không đổi 1 pixel (IntroCloseButton chỉ thêm `expands: Bool = true`).

## Đợt làm việc theo 5 vai trò

| Vai | Model | Kết quả |
|---|---|---|
| Designer (brief) | gemini-4-hydrogen | Brief 4 trang + spec animation theo token + 4 key copy mới. PM kiểm chứng mọi token brief dùng đều có thật. Report `designer-1803`. |
| Developer | deepseek-v4-1-flash-1017 | Commit `be65fa8c`; chạy app build qua accessibility kiểm trang/dots/CTA; 3 lệch brief có lý do kỹ thuật. Report `developer-1806`. |
| Designer (audit) | gemini-4-hydrogen | ACCEPT cả 3 lệch + ACCEPT tổng thể; 1 FIX duy nhất (căn giữa cụm mark+page). Report `designer-1821`. |
| PM | controller | Tự áp FIX trong `4c62f123` (quy tắc PM fix finding nhỏ); cập nhật docs line refs; full suite sau fix 1066/0. |
| Tester | zai-glm-5-3-flash | PASS độc lập 9/9 tiêu chí, tự chạy test.sh 1066/0 + gen-copy 566 key + toàn bộ khối lệnh kiểm chứng docs. Report `tester-1826`. |
| QC | mistral-large-4-0 | Đọc đủ 2 diff + 4 report + nguồn, tự chạy lại test.sh (exit 0) — verdict **SHIP** không điều kiện chặn. Report `qc-1829`. |

## Kiểm chứng

- Full suite trên đúng cây cuối (`4c62f123`, tracked tree sạch): PM 18:26 —
  exit 0, 1066 test / 0 failure, 4 bước all green; Tester và QC chạy lại độc
  lập trên cùng cây, đều xanh. Không thay đổi tracked nào sau đó.
- `gen-copy.py --check`: 566 key, pass (PM + Tester + QC).
- Khối lệnh "Cách kiểm chứng" của docs/features/intro.md: khớp từng số dòng.

## Rủi ro còn lại (QC, mức thấp, không chặn ship)

1. **R1** — Trong ~150-300ms cross-fade footer giữa trang 3↔4, hai nút
   `.defaultAction` thoáng cùng tồn tại: Enter bấm đôi rất nhanh có thể đóng
   cửa sổ sớm (coi như skip tour). Chấp nhận như residual; không fix trong wave
   này vì phức tạp hoá transition không tương xứng.
2. **R2** — Chưa ai eyeball 4 trang bằng mắt trong wave này (Developer đã kiểm
   chức năng qua accessibility trên app build). Trước publish: mở menu
   "Hướng dẫn sử dụng…" lướt 4 trang × 2 mode × 2 ngôn ngữ một lần.
3. **R3** — Tour view không có unit test riêng (view thuần, không logic unit
   mới; gate hiện tại: build + ContrastTests + localization gate). Ghi nhận để
   cân nhắc sau nếu repo thêm view-test infrastructure.

## Câu hỏi còn ngỏ (không tự làm)

1. Push 5 commit local (2 product + 3 records của wave 1/2) lên origin — chờ user.
2. Build/thay bản app đang cài (`/Applications` vẫn là 3.0.14-beta cũ) và bump
   version khi publish — chờ user ra lệnh.
