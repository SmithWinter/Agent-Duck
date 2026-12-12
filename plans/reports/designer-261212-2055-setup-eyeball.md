# Eyeball UI Review — SetupView (Onboarding Rework ADR-0007)

**Ngày:** 2026-12-12  
**Vai trò:** Designer (read-only eyeball verification)  
**Ảnh đối chiếu:**
- Ảnh chính: [.build/smoke-setup-2.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-2.png)
- Ảnh đối chiếu: [.build/smoke-setup.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup.png)

**Tài liệu đối chiếu:**
- [designer-261212-1910-onboard-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261212-1910-onboard-brief.md)
- [designer-261212-1947-onboard-audit.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261212-1947-onboard-audit.md)

---

## 1. Verdict

**`NOT_SETUP_SCREEN`**

Không ảnh nào trong hai ảnh chụp hiển thị màn hình Setup checklist (`SetupView`) hay cửa sổ `"Chào mừng đến với Agent Duck"`. Do đó **việc eyeball UI setup mới coi như chưa hoàn tất** và cần maintainer tự mở / chụp lại đúng cửa sổ app Agent Duck đang active ở foreground để kiểm chứng bằng mắt.

---

## 2. Mô tả trung thực những gì thấy trong từng ảnh

### 2.1. Ảnh chính — [.build/smoke-setup-2.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-2.png)
- **Màn hình đang hiện:** Toàn bộ vùng cửa sổ chính trên màn hình là cửa sổ ứng dụng **T3 Code (Beta)** đang ở foreground (chiếm toàn màn hình giữa menu bar và Dock).
- **Trạng thái cửa sổ Agent Duck:** **Không thấy cửa sổ nào của Agent Duck** xuất hiện trên màn hình (ở thanh menu trên cùng vẫn là `T3 Code (Beta)`; dưới Dock góc phải có hai biểu tượng Agent Duck nhưng cửa sổ app không nằm ở foreground/không nhìn thấy được).
- **Kết luận ảnh chính:** Không thấy `SetupView` để soi bố cục 4 bước, pill `"Sẵn sàng"`, tag `"Tuỳ chọn"`, hay header.

### 2.2. Ảnh đối chiếu — [.build/smoke-setup.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup.png)
- **Màn hình đang hiện:** Ở foreground có một cửa sổ của **Agent Duck** (thanh menu trên cùng hiện `Agent Duck`), nhưng đó là cửa sổ **"What's New in Agent Duck"** (`IntroWindow`), nằm đè trên một cửa sổ trình duyệt phía sau.
- **Chi tiết nhìn thấy bên trong cửa sổ Agent Duck:**
  - Icon chú vịt xanh ở trên cùng.
  - Tiêu đề `"What's new in 3.0"` và phụ đề `"Agent Duck 3.0 is a big update. Here's what changed since 2.0."`.
  - Thẻ danh sách gồm 2 mục: `"Drop everything at once"` và `"The queue stays in the window"`.
  - Hai nút phía dưới: `"See All Changes"` (secondary) và `"Got It"` (primary màu xanh teal).
- **Kết luận ảnh đối chiếu:** Đây là màn hình giới thiệu phiên bản (`What's New`), **không phải** màn hình Setup checklist (`SetupView`) và cũng không phải cửa sổ chính chuyển đổi extension.

---

## 3. Findings (`F1..F2`)

### F1 — Blocker (Verification): Ảnh chính `smoke-setup-2.png` không hiển thị cửa sổ Agent Duck
- **Vị trí trên ảnh:** Toàn bộ khung hình [.build/smoke-setup-2.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup-2.png) bị cửa sổ T3 Code (Beta) che phủ/chiếm foreground; không có cửa sổ Agent Duck nào hiển thị.
- **Hệ quả:** Không thể xác minh bằng mắt `SetupView` (thứ tự 4 bước, `Step.engine` badge số 1 + `StatusPill` xanh, vị trí `TagPill("Tuỳ chọn")`, header bỏ dòng chi phí, độ cân đối, hay lỗi cắt/đè/tràn chữ).

### F2 — Info (Verification): Ảnh đối chiếu `smoke-setup.png` là màn hình `"What's New in Agent Duck"`, không phải Setup
- **Vị trí trên ảnh:** Cửa sổ ở giữa màn hình [.build/smoke-setup.png](/Users/merlindumbledore/Projects/Vibeduck/.build/smoke-setup.png) mang tiêu đề `"What's New in Agent Duck"` / `"What's new in 3.0"`.
- **Hệ quả:** Khớp ghi chú migration trước đó khiến app bỏ qua setup và mở `IntroWindow`, không dùng được để nghiệm thu UI `SetupView`.

---

## 4. Khuyến nghị bước tiếp theo cho Maintainer / PM

- Vì `screencapture` toàn màn hình chỉ chụp cửa sổ đang nổi ở foreground (`T3 Code`) ở lần chụp thứ 2, việc eyeball `SetupView` cần:
  1. Maintainer tự mở bản build trên máy (hoặc kích hoạt cửa sổ Agent Duck lên foreground bằng `activate` / chụp riêng window ID của Agent Duck bằng `screencapture -l <windowID>`) khi domain chưa có `setupDone`.
  2. Kiểm tra lại toàn bộ checklist trong [designer-261212-1910-onboard-brief.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/designer-261212-1910-onboard-brief.md) trên ảnh/cửa sổ `SetupView` thật trước khi đóng rủi ro eyeball.

---

Status: DONE_WITH_CONCERNS
Summary: Đã kiểm tra cả hai ảnh chụp nhưng không ảnh nào hiển thị màn hình Setup checklist (`smoke-setup-2.png` chỉ thấy cửa sổ T3 Code ở foreground, `smoke-setup.png` hiện modal "What's new in 3.0"), nên verdict là `NOT_SETUP_SCREEN`.
Concerns/Blockers: UI eyeball cho `SetupView` mới coi như chưa hoàn tất; cần maintainer tự mở cửa sổ Setup lên foreground (hoặc chụp đúng window ID của Agent Duck) để hoàn thành bước kiểm chứng bằng mắt.
