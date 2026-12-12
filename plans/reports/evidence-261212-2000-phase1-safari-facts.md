# Evidence Phase 1 — các fact Safari cho plan engine-gap-closure

- Ngày: 2026-12-12
- Thuộc: [plan 261212-2000-engine-gap-closure](../261212-2000-engine-gap-closure/plan.md), Phase 1
- Nguồn đã dùng (fetch qua connector web search, 2026-12-12):
  developer.apple.com — "Assessing your Safari web extension's browser
  compatibility", "Safari 26.0 Release Notes", "Syncing Safari web extensions
  across devices and platforms", "Optimizing your web extension for Safari";
  developer.apple.com/forums — thread 710164, thread 726423.
  Bảng MDN không lấy được qua connector (client-rendered) — ghi rõ ở dưới.
- Trạng thái: phần "từ tài liệu Apple" đã chốt; phần thí nghiệm measured
  (extension thật trên Safari thật) chưa chạy — là Phase 1b.

## Fact đã chốt (confidence: inferred, nguồn Apple chính thức)

1. `chrome.storage.sync` — Safari: "Storage mechanism implemented, but
   syncing not supported" (trang Assessing). Hệ quả: **không cần shim
   routing** như bên kia làm — cơ chế đã có sẵn trên Safari, chỉ là không
   đồng bộ; extension gọi `storage.sync` vẫn chạy (dữ liệu giữ cục bộ).
   Việc phải làm là một dòng ma trận `degraded` + report nói rõ "không đồng
   bộ giữa các máy".
2. `chrome.identity` — "Not supported. Initiate an OAuth flow in a new tab"
   (Apple). Stub hợp lệ và có nguồn ngay: shim định nghĩa `chrome.identity`
   là object no-op để module eval không throw, kèm degradation trong report
   ("đăng nhập OAuth của extension không chạy; dùng flow trong tab").
3. `storage.session` — supported từ Safari 16.4 (Apple). Min version của ta
   là 16.4 → không làm gì.
4. `update_url` — "Not supported" (Apple), nhưng cùng trang nói "Safari
   ignores any unsupported manifest keys". Hệ quả: **không cần xoá key
   chỉ-Chrome**; giữ nguyên vô hại. Mục "xoá update_url/key/
   minimum_chrome_version" hạ xuống hygiene tùy chọn, không phải gap.
5. `permissions.webRequestBlocking` — "Not supported. Use
   permissions.webRequest instead for macOS only" (Apple). Khẳng định lại
   từ nguồn Apple cho dòng ta đã có trong `ManifestTransform`.
6. Nhóm caveat Apple xác nhận, đưa vào ma trận/report (không cần shim):
   `runtime.setUninstallURL`/`onUpdateURL`; `cookies.onChanged`;
   `webNavigation` (4 event + transition types); `scripting` (một số tham
   số, `registerContentScripts` 16.4+); `tabs` (`move`, `highlighted`,
   `detectLanguage` trả `und`...); `webRequest` (chỉ macOS, không blocking,
   không `BlockingResponse`, không `opt_extraInfoSpec`, HTTPHeaders.cookies);
   `windows.create`/`remove`/`update` (iOS); `contextMenus`/`menus` (iOS);
   `devtools` 16+; `externally_connectable` 15.4+ (không `ids`).
7. Safari 26.0 (release notes Apple, phần Web Extensions): **commands được
   đưa vào menubar trên macOS/iPadOS**, người dùng customize phím tắt trong
   Safari Settings; thêm web extensions trong WebDriver; các fix: DNR
   redirect sang extension resource, `runtime.MessageSender` origin bị
   lowercase, webRequest non-fatal error cho background non-persistent,
   `excludeMatches` bị bỏ qua, v.v.

## Fact bị phản bác hoặc chưa xác minh được

1. **"Safari 26 không dispatch `action.onClicked` và không fire
   `commands.onCommand`"** (claim trong README đối thủ): không tìm thấy nguồn
   Apple/WebKit nào xác nhận; release notes 26.0 cho thấy hướng ngược lại
   (commands được nâng cấp: menubar + customize). Kết luận Phase 1: **không
   đưa vào backlog** cho tới khi có thí nghiệm measured trên Safari 26 với
   extension thật. Phase 4 của plan giữ nguyên điều kiện, hiện nghiêng về
   "không làm".
2. **`background.type: "module"` gây popup fail im lặng"** (claim đối thủ):
   không có nguồn Apple; forum thread 710164 (2022, Safari 15.5,
   `importScripts` trong background) là user report cũ về vấn đề khác.
   Giữ hành vi hiện tại của `ManifestTransform` (giữ `type`).
3. **`use_dynamic_url` → URL 404** (claim đối thủ): forum thread 726423
   (2023) là user report thật — "You do not have permission to access the
   requested resource" khi iFrame load WAR script với `use_dynamic_url:
   true`; Safari 26.0 còn fix DNR redirect sang extension resource. Status:
   inferred (user report), cần thí nghiệm measured. Ứng viên cho Phase 3:
   thiết kế clear/whitelist có đánh dấu degraded.
4. **Stub 4 API `notifications`/`tabGroups`/`offscreen`/`debugger`**:
   trang Assessing của Apple không nhắc tới; bảng MDN không lấy được qua
   connector. Status: pending — đường kế tiếp là thí nghiệm measured trên
   Safari thật (API có tồn tại không, gọi có throw không), không phải suy
   đoán.

## Hệ quả cho plan

- **Phase 2 thu hẹp lại theo evidence**: chỉ `identity` stub là có nguồn
  Apple ngay; `storage.sync` chuyển thành dòng ma trận + report (không
  shim); 4 API stub chờ thí nghiệm measured; i18n backfill và
  `commands.getAll` rebuild chưa có nguồn nào nói Safari thiếu (chưa điều
  tra riêng — đưa vào Phase 1b cùng thí nghiệm).
- **Phase 1b (thí nghiệm measured)**: dựng extension probe thật (gọi đúng
  các API cần đo), convert bằng engine ta, cài vào Safari thật, quan sát.
  Cần thiết bị có Safari 26. Đây là việc của wave kế tiếp (Developer dựng
  probe, Tester đo độc lập), và là điều kiện để nâng các bản ghi `inferred`
  lên `measured` theo quy tắc confidence của compatibility-model.
- **Phase 3 không đổi**; use_dynamic_url vào Phase 3 như một mục có điều
  kiện.
- Ba "thế mạnh" của đối thủ đã không sống sót qua khâu evidence đầu tiên:
  storage.sync routing (Safari đã có cơ chế), xoá key chỉ-Chrome (Safari bỏ
  qua), Safari 26 giết commands (nguồn chính thống nói ngược). Đây là đúng
  thiết kế evidence-first của plan.

## Câu hỏi chưa giải quyết

- Có máy + Safari 26 (beta/stable) sẵn sàng cho thí nghiệm measured của
  Phase 1b không, và thí nghiệm chạy trên profile Safari của maintainer hay
  một profile test riêng?
- `commands.getAll` và i18n backfill: điều tra riêng trong Phase 1b — có
  nguồn nào nói Safari thiếu hai năng lực này không, hay chỉ là tiện ích
  dev-side của bên kia?
