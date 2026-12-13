# Điều tra: pill "Not turned on in Safari" báo sai khi extension đang bật

Date: 2026-11-26. Yêu cầu: dừng publish 3.0.1, điều tra hiện tượng "đôi khi extension đang
bật trong Safari nhưng app lại báo không có" (xem ảnh đính kèm: hàng OpenArticle và
Close Duplicate Tabs hiện pill "Not turned on in Safari").

Kết luận ngắn: **bug vẫn còn, về mặt cơ chế.** Pill không đọc trạng thái bật/tắt của
Safari mà đọc đăng ký PlugInKit, và một sample duy nhất của `pluginkit -m -i` được coi là
sự thật cho tới 6 giờ tiếp theo.

## Chuỗi hiện象 trong code

1. Row trong Settings → Extensions lấy trạng thái từ `ExtensionHealthMonitor.issues`
   (`SettingsView.swift:645`, `UserModeView.swift:1115`).
2. `issues` do `ExtensionHealthMonitor.scan()` tính: duyệt history, gọi
   `ExtensionResigner.health(appPath:)` cho từng app (`ExtensionHealthMonitor.swift:84-104`).
3. `health` trả `.notRegistered` khi `isRegistered(appex)` false với mọi appex
   (`ExtensionResigner.swift:295-306`).
4. `isRegistered` (`ExtensionResigner.swift:322-330`) chạy `pluginkit -m -i <bundleID>`
   và coi **stdout rỗng = chưa đăng ký**. Tool lỗi / timeout / đọc không được id thì
   fail-open (coi là đã đăng ký), nhưng một lần chạy thành công mà in ra rỗng thì bị coi
   là "not registered" — không kiểm tra exit code, không retry, không đối chiếu path.
5. Pill `.notRegistered` hiện text `settings.extensions.status.unregistered` =
   "Not turned on in Safari" (`HealthBanner.swift:82`, `ExtensionDetailSheet.swift:188`),
   trong khi chuỗi `problem` của cùng trạng thái này lại là "Safari doesn't know about it —
   Fix to register it again" (`ExtensionHealthMonitor.swift:19`). Hai câu khác nhau cho
   cùng một trạng thái.
6. `apply()` thay nguyên `issues` bằng kết quả scan mới nhất; scan chỉ chạy: launch +20s,
   mỗi 6h, và sau một conversion/resign (`scanSoon`). Không có rescan khi user bật/tắt
   extension trong Safari hoặc khi tab Extensions được mở. Một sample xấu → pill sai
   tối đa 6 giờ.

## Bằng chứng thực trên máy (2026-11-26)

- `pluginkit -m -i <id không tồn tại>` → exit 0, stdout rỗng 0 byte. Vậy "exit 0 + rỗng"
  là tín hiệu duy nhất để kết luận notRegistered, và plugind có thể trả rỗng trong các
  cửa sổ rescan (sau boot, sau macOS update, sau `lsregister`/DB rebuild, plugind
  restart) dù Safari vẫn giữ extension ở trạng thái bật trong DB riêng của Safari.
- `pluginkit -m` trên máy liệt kê các extension đã convert (`com.viaduct.*.Extension`,
  `com.vibeduck.*.appex`...) **không có tiền tố `+`**; `+` là cờ "use" của pluginkit
  (vd `+ com.apple.shortcuts.Run-Workflow`). Safari không set cờ này cho web extension —
  trạng thái bật/tắt của Safari web extension nằm ở DB của Safari, tách biệt với đăng ký
  PlugInKit. Do đó "đăng ký PlugInKit" ≠ "đang bật trong Safari" theo cả hai chiều.
- `SFSafariExtensionManager` không dùng được cho appex: `Sources/StoreButton.swift:8`
  ghi rõ API này trả SFErrorNoExtensionFound kể cả khi Safari đang chạy extension — nên
  không thể đổi ngay sang API của Safari để đọc trạng thái bật.
- Báo cáo cũ `plans/reports/haiku-261106-1625-health-cert.md:32` đã ghi nhận chiều ngược
  lại: `pluginkit -m -i` match theo bundle id ở **mọi bản copy** — một bản stale ở chỗ
  khác cũng tính là "registered". Cùng một nguồn pluginkit, hai chiều false.

## Vì sao "đôi khi" (intermittent)

- pluginkit đọc DB của plugind; trong các cửa sổ plugind rescan (boot, update, sau khi
  app khác được đăng ký) một appex đã đăng ký có thể tạm thời không xuất hiện trong
  `pluginkit -m -i` trong khi Safari vẫn bật extension đó.
- Scan của app chỉ chạy ở launch+20s / mỗi 6h / sau conversion — nếu rơi đúng cửa sổ
  rescan thì pill sai và **dính** tới lần scan tiếp theo (tối đa 6h), không ai re-check.
- Aggregation theo AND trên mọi appex: một appex thừa trong `Contents/PlugIns` (bản cũ
  còn sót sau update) chưa đăng ký sẽ gắn cờ cả app.

## Đề xuất sửa (chưa làm — publish đang dừng)

1. `isRegistered`: coi là notRegistered chỉ khi exit status == 0 **và** stdout rỗng, và
   **retry 1 lần sau ~2s** — một sample rỗng đơn lẻ không đủ kết luận; đồng thời đối
   chiếu `Path =` trong `pluginkit -mAvvv -i` với đúng appex của app đang kiểm (tránh
   false "registered" từ bản stale).
2. Thêm rescan có debounce khi tab Extensions hiện ra / app become active (scan đã chạy
   off-main-thread nên rẻ), để pill tự hết sai khi pluginkit đã có dữ liệu lại.
3. Tách hai khái niệm ở UI: `.notRegistered` là "Safari chưa đăng ký" (Fix = `pluginkit -a`
   đúng như hiện tại), còn "bật/tắt trong Safari" là trạng thái khác — hoặc đổi text pill
   cho khớp với `problem` ("Safari doesn't know about it"), hoặc tính thêm trạng thái bật
   của Safari nếu có nguồn đọc được (heartbeat như StoreButton, không phải
   SFSafariExtensionManager).
4. Test: đơn vị cho `isRegistered` với exit≠0 + rỗng (phải fail-open), và retry path;
   test cho debounce rescan.

## Trạng thái pipeline

Publish 3.0.1 đang dừng theo yêu cầu. Delegate QC (zai-glm-5-3) đã bị huỷ bằng
`task_cancel`. Các commit của executor (406c74d, 73efc47, cc3503e, 0862712) vẫn đang ở
local trên main, chưa push.

## Resolution (2026-11-26, same day — fixed locally, publish still paused)

Root cause confirmed and patched in two commits-to-be:

1. `ExtensionResigner.isRegistered` (`Sources/Features/Resign/ExtensionResigner.swift:343`) — an empty `pluginkit -m -i` listing now only proves "not registered" when the exit code is 0 AND a second sample 2 s later is also empty (`isUnregisteredListing`, `:332`). Tool errors and non-zero exits still fail open, so a flaky pluginkit can never raise the pill; a transient rescan window (empty once, populated again 2 s later) no longer counts. Pinned by `testUnregisteredListingRequiresACleanEmptyAnswer` in `Tests/ExtensionResignerTests.swift`.
2. `ExtensionHealthMonitor.scan(confirming:)` (`Sources/Features/Health/ExtensionHealthMonitor.swift:90`) — a first-pass `.notRegistered` finding is held back from `apply` and confirmed by a second scan 5 s later (`confirmDelay`); only a confirmed finding reaches `issues`/banner/notification. A false pill from a single bad sample can no longer stick for up to six hours.

Not changed (deliberate): the pill text still says "Not turned on in Safari" for `.notRegistered` — the check is PlugInKit registration, not Safari's enabled state (Safari keeps that in its own DB, and `SFSafariExtensionManager` is unreliable for appex per `StoreButton.swift:8`). Splitting "registered" from "enabled in Safari" in the UI is a product call, listed above as proposal 3. The any-copy matching of `pluginkit -m -i` (stale copy elsewhere reads as registered) is also left as-is — the opposite direction, pre-documented in `haiku-261106-1625-health-cert.md:32`.

Docs anchors refreshed (`docs/features/health.md`, `docs/features/resign.md`, `docs/user-guide/suc-khoe-ky-lai-go-cai.md`); 3.0.1 changelog sections (all four files) gained the bullet. Gate re-run after the fix: see PM gate note below.
