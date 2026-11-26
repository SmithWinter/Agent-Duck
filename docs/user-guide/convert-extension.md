# Chuyển extension sang Safari

Chương này mô tả mọi cách đưa một Chrome extension vào Agent Duck, điều gì xảy ra
trong một lượt chuyển đổi, và kết quả bạn nhận được ở đâu. Giao diện tham
chiếu là ngôn ngữ Tiếng Việt; tên nút ghi trong ngoặc kép là nguyên văn.

## 1. Các cách đưa extension vào

### 1.1 Kéo thả hoặc chọn tệp

Trên thẻ lớn giữa cửa sổ chính (**"Chọn hoặc kéo thả extension"**), bạn có thể:

- **Kéo thả** tệp `.crx`, `.zip`, `.xpi` hoặc **thư mục extension đã giải nén**
  (unpacked) vào cửa sổ (`Sources/UserModeView.swift:692`, kiểm tra ở
  `Sources/Features/Main/DropRejection.swift:28`).
- Bấm **"Chọn tệp…"** (hoặc menu **File → "Chuyển đổi extension…"**, phím tắt
  ⌘O) để chọn qua hộp thoại; hộp thoại cho phép **chọn nhiều mục cùng lúc**
  (`Sources/ConverterViewModel.swift:943`).
- **Dán (⌘V)** một liên kết Chrome Web Store khi không có ô nhập nào đang focus
  (`Sources/Features/Main/WebStoreLinkPaste.swift:11`).

Thả nhiều mục một lúc (hoặc chọn nhiều tệp) sẽ đưa tất cả vào **hàng đợi chuyển
đổi** (xem mục 4).

> **Có trong app (bản 3.0, Phase 1):** **Command Palette** mở bằng **⌘K** trong cửa sổ
> chính, gom mọi tác vụ (convert, nhập từ trình duyệt, dán link Web Store, ký lại tất cả,
> kiểm tra sức khoẻ, mở từng trang Cài đặt) vào một ô tìm kiếm. Xem tài liệu kỹ thuật ở
> `docs/features/command-palette.md`.

Nếu thả nhầm thứ không phải extension, thẻ sẽ báo lý do: **"Không thể chuyển
đổi mục này"** kèm một trong các giải thích: không phải extension Chrome
(`.crx`, `.zip`, `.xpi` hoặc thư mục đã giải nén), chỉ nhận liên kết Chrome Web
Store, hoặc không đọc được mục đó (`drop.rejected.*` trong
`Resources/Localization/copy/copy-main.json`).

### 1.2 Dán link Chrome Web Store

Bấm **"Dán liên kết Web Store…"** (hoặc **File → "Chuyển đổi từ liên kết Web
Store…"**), rồi dán vào sheet **"Chuyển đổi từ liên kết Web Store"**:

- link đầy đủ dạng `chromewebstore.google.com/detail/<tên>/<id>` (cũng nhận
  `chrome.google.com/webstore/detail/...`), hoặc
- chỉ riêng **mã ID 32 ký tự** của extension (khi dán ID trần qua ⌘V, app sẽ hỏi
  xác nhận **"Cài đặt extension %@ từ Chrome Web Store?"** trước khi tải).

Định dạng được kiểm ở `Sources/Features/Main/WebStoreLink.swift:33`. Link không
phải Chrome Web Store bị từ chối với thông báo trong sheet
(**"Đây không phải liên kết Chrome Web Store hoặc mã ID extension."**). App tải
`.crx` từ store về rồi chuyển như một tệp thường; nếu đang có lượt chuyển đổi
khác chạy, app báo **"Hãy đợi lượt chuyển đổi đang chạy xong trước."**

### 1.3 Nút "Add to Safari" trên Chrome Web Store

App đi kèm một Safari extension tên **Agent Duck Extension** — khi được bật
trong **Safari → Settings → Extensions** (ô bên cạnh "Agent Duck Extension"), mọi
trang extension trên Chrome Web Store (mở bằng Safari) sẽ có thêm nút
**"Add to Safari"**; bấm nút là app tải và chuyển extension đó, không cần tự
dán link. Trạng thái bật/tắt của extension này được app theo dõi và hiện trong
**Settings → Extensions → "Tích hợp Chrome Web Store"** (pill trạng thái, nút
**"Bật trong Safari"** hoặc **"Mở Chrome Web Store"**; `Sources/StoreButton.swift:43-63`).
Nếu nút "Add to Safari" biến mất, xem cách cài lại ở
[suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md) mục 5.

### 1.4 Nhập hàng loạt từ trình duyệt (Chrome, Brave, Arc, Edge, Vivaldi, Opera…)

Bấm **"Nhập từ trình duyệt…"** (hoặc ⌘⇧I). App quét mọi **profile** của các
trình duyệt nền Chromium đã cài: Chrome, Chrome Beta, Chrome Canary, Chromium,
Brave, Edge, Arc, Vivaldi, Opera
(`Sources/Features/Shared/ChromiumBrowsers.swift:5-40`). Mỗi extension hiện một
dòng với tên, icon và các nhãn: **"Đã có trong Safari"**, **"Đang tắt trong
%@"**, **"Nạp dạng thư mục"** (unpacked), **"Bản Safari"**, **"Có dữ liệu
cài đặt"** (`import.status.*`, `import.row.*`).

- Nếu macOS chặn đọc dữ liệu trình duyệt, app hiện thông báo
  **"macOS đang chặn Agent Duck truy cập %@"** và nút **"Mở Quyền riêng
  tư & Bảo mật"** — bật Full Disk Access rồi quay lại (`import.blocked.*`).
- Tích các extension muốn chuyển, rồi bấm **"Chuyển đổi mục đã chọn (%d)"**.
  Các mục được đưa vào cùng một hàng đợi ở mục 4. Extension nạp dạng thư mục
  được app sao chép ra thư mục tạm và loại bỏ phần `_metadata` của Chrome trước
  khi chuyển (`BrowserExtensionScanner.stage`,
  `Sources/Features/ChromeImport/BrowserExtensionScanner.swift:47-69`).

Lưu ý: extension cài từ **Edge hoặc Opera** có thể không có trên Chrome Web
Store (hai trình duyệt này dùng store riêng), nên không có nút "Add to Safari"
cho chúng; nhập từ trình duyệt vẫn hoạt động (`usesChromeWebStore`,
`ChromiumBrowsers.swift:46-48`).

## 2. Cài đặt (settings) của extension được mang theo

Nếu extension đó đã lưu dữ liệu trong trình duyệt (`chrome.storage.local` /
`chrome.storage.sync`), app đọc từ thư mục `Local Extension Settings` /
`Sync Extension Settings` của profile tương ứng và **mang theo** sang bản Safari
(`Sources/Features/KeepSettings/SettingsCarryOver.swift`). Giới hạn: bản chụp tối
da 5 MB — quá lớn thì không mang sang và thẻ kết quả cho biết
(**"Cài đặt đã lưu quá lớn nên không thể mang sang"**, giới hạn ở
`SettingsCarryOver.swift:19`). Nếu macOS không cho đọc trình duyệt, lượt chuyển
vẫn chạy nhưng không có settings, kèm ghi chú trong log.

## 3. Kiểm tra tương thích và gợi ý bản Safari chính thức

- Trước khi convert một tệp chọn tay, app từng có bước phân tích trước
  (pre-flight). **Trạng thái hiện tại:** engine native chưa có analyzer, nên bước
  này **hiện không chạy** (hàm trả về rỗng có chủ ý,
  `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:52-58`). Nếu
  extension có lỗi mà Safari không chấp nhận, lượt chuyển bị từ chối và app đọc
  lý do từ chính log của lượt chạy đó (dòng "blocking error(s)"), rồi hiện thẻ
  lỗi **"Extension này sẽ không hoạt động trong Safari"** kèm giải thích
  (`CompatibilityVerdict`, `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:19-33`,
  bản dịch ở `Resources/Localization/vi.lproj/Localizable.strings:136,280`).
- Nếu nhà phát triển **đã phát hành bản Safari chính thức** của cùng extension
  (bảng nội bộ kiểm chứng tay từng mã,
  `Sources/Features/SafariAlternatives/SafariAlternatives.swift:32`), app sẽ:
  - hiện banner trên thẻ extension đã chọn: **"%@ có bản Safari chính thức"**
    (bấm vào mở trang tải bản Safari), và
  - hỏi trước khi cài từ Web Store
    (`OfficialVersionPrompt.checkBeforeStoreInstall`,
    `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift:62`). Bạn
    vẫn có thể chọn chuyển bản Chrome nếu muốn.

## 4. Hàng đợi chuyển đổi (batch)

Khi đưa vào nhiều extension cùng lúc (thả nhiều file, chọn nhiều file, hoặc nhập
từ trình duyệt), cửa sổ chính **không mở sheet** nữa: hàng đợi hiện **ngay trong
cột hành động của cửa sổ** và chuyển **tuần tự từng cái**
(`ConversionQueue.start`, `Sources/Features/Shared/ConversionQueue.swift:210`),
vì mỗi lượt build chỉ chạy một tiến trình engine. Có hai bề mặt, tuỳ lô đang chạy
hay đã xong:

- **Đang chạy — lưới thẻ.** Mỗi extension là một thẻ trong lưới
  (`WorkspaceGrid`, `Sources/Features/Main/WorkspaceGrid.swift:11`), kèm tiêu đề
  "Đang chuyển đổi theo lô (%1$d/%2$d)", dòng phụ "Đang chuyển đổi %@…", thanh tiến
  độ của cả lô và nút **"Hủy hàng đợi"**. Trạng thái từng thẻ: đang chờ (kèm vị trí
  trong hàng đợi) / đang chuẩn bị / đang chuyển đổi (kèm bước đang chạy và phần
  trăm) / đã xong / lỗi (kèm lý do). Cửa sổ hẹp thì lưới tự co còn một cột thay vì
  cắt chữ.
- **Đã xong — panel kết quả.** Khi lô dừng, cột trở lại panel một hàng cho mỗi mục,
  báo một trong: **"Đã chuyển đổi xong tất cả extension"**, **"%d đã chuyển đổi,
  %d lỗi"**, **"Đã dừng"** (bạn bấm hủy), hoặc **"Cần có Xcode"** (hàng đợi tạm dừng
  vì thiếu Xcode — xem [hoi-dap-su-co.md](hoi-dap-su-co.md)). Mục lỗi ở lại đó kèm
  nút xem nhật ký và nút thử lại cả nhóm mục lỗi; **"Đóng"** dọn panel.

Trong một lượt chuyển đổi đơn lẻ, nút duy nhất là **"Hủy chuyển đổi"**; hủy sẽ
giết cả nhóm tiến trình của engine và không để lại app dở dang.

> **Có trong app (bản 3.0, Phase 2):** multi-drop workspace — lưới thẻ + panel inline
> thay cho sheet hàng đợi (plan
> `plans/261125-2356-v30-workspace-command-palette/plan.md`). Giới hạn có chủ ý: mỗi
> thời điểm chỉ nhận **một lô** — không thả thêm file khi hàng đợi đang chạy — và các
> mục vẫn chuyển **tuần tự từng cái**, chỉ phần hiển thị là inline. Khi chỉ thả một
> file thì giao diện giữ nguyên như trước (thẻ đơn + nút). Chi tiết kỹ thuật ở
> `docs/features/batch-convert.md`.

## 5. Kết quả sau khi convert

Khi xong, thẻ chính hiện **"Chuyển đổi hoàn tất"** và **"Mở Cài đặt Safari để
kích hoạt extension này."** kèm nút **"Mở Cài đặt Safari"**
(`Sources/Features/Main/MainCards.swift:83`). Cụ thể:

- App `.app` của extension được engine cài vào `/Applications`
  (mặc định của engine, `Engine/Sources/EngineCLI/Runner.swift:121`), rồi app mở
  app đó để bạn bật extension trong Safari (trừ hàng đợi, chỉ mở Cài đặt Safari
  một lần ở cuối).
- **Report** của lượt chuyển đổi — thứ engine đã sửa, cảnh báo, và đường dẫn
  app đã cài — được ghi vào
  `~/Library/Application Support/Vibeduck/reports/<yyyyMMdd-HHmmss>/`
  (file `CONVERSION_REPORT.json`, đường dẫn do engine tự tính,
  `Engine/Sources/EngineCLI/Runner.swift:171-189`).
- Extension vào **lịch sử**: xem ở **Settings → Extensions** (danh sách
  **"Extension đã chuyển đổi (%d)"**) và trong menu **"Extension đã chuyển đổi"**
  ở thanh menu (tối đa 8 mục mới nhất). Lịch sử và bản lưu trữ nguồn (source
  archive) nằm trong `~/Library/Application Support/Vibeduck`.
- Nếu lượt chuyển **ký ad-hoc** (máy không có chứng chỉ Apple Development), thẻ
  kết quả hiện **"Đã ký ad-hoc"** và lời nhắc mở **"Cách bật trong Safari"** —
  xem vì sao ở [suc-khoe-ky-lai-go-cai.md](suc-khoe-ky-lai-go-cai.md) mục 2.

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong thư mục gốc của repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
cd /Users/merlindumbledore/Projects/Vibeduck

# 1. Các cách đưa extension vào khớp với code nhận drop/pick/paste.
grep -n "private func handleDrop" Sources/UserModeView.swift          # 727
grep -n "func pickInput(allowBatch" Sources/ConverterViewModel.swift  # 943
grep -n "static func parse" Sources/Features/Main/WebStoreLink.swift  # 33
grep -n "enum WebStorePaste" Sources/Features/Main/WebStoreLinkPaste.swift

# 2. Danh sách trình duyệt quét được đúng như đã liệt kê.
sed -n '5,8p' Sources/Features/Shared/ChromiumBrowsers.swift   # case chrome, chromeBeta, chromeCanary, chromium, brave, edge, arc, vivaldi, opera

# 3. Hàng đợi chạy tuần tự và có đúng các dòng kết thúc đã trích dẫn.
grep -n "func start(_ newItems" Sources/Features/Shared/ConversionQueue.swift   # 210
grep -rho '"queue.finish.delivered"\|"queue.finish.partial"\|"queue.finish.stopped"\|"queue.finish.xcode"' Resources/Localization/copy/ | sort -u | wc -l   # kỳ vọng: 4

# 4. Giới hạn mang settings và đường dẫn report.
grep -n "maxSnapshotBytes = " Sources/Features/KeepSettings/SettingsCarryOver.swift   # 5 * 1024 * 1024
grep -n 'appendingPathComponent("reports"' Engine/Sources/EngineCLI/Runner.swift       # 188

# 5. Pre-flight compatibility hiện trả nil có chủ ý (trạng thái thật).
sed -n '52,58p' Sources/Features/CompatibilityCheck/CompatibilityCheck.swift

# 6. Chuỗi giao diện đã trích dẫn có trong bảng copy tiếng Việt.
for k in main.drop.idle.title main.browse.button main.webstore.button main.import.button \
         main.delivered.title main.delivered.subtitle main.converting.cancel \
         import.action.convert_count import.blocked.title webstore.sheet.title \
         official.banner.title settings.carry.too_large \
         queue.status.queued queue.status.converting queue.status.failed queue.position; do
  grep -rq "\"$k\"" Resources/Localization/copy/ || echo "THIẾU: $k"
done; echo "đã kiểm các key"
python3 -I scripts/gen-copy.py --check   # exit 0

# 7. Hàng đợi hiện inline trong cửa sổ chính (bản 3.0 Phase 2): không còn sheet,
#    lưới thẻ khi lô chạy, panel kết quả khi lô xong.
grep -c 'sheet(isPresented: $queue.isPresented)' Sources/App.swift      # 0
grep -n "struct WorkspaceGrid" Sources/Features/Main/WorkspaceGrid.swift # 11
grep -n "queue.showsWorkspaceGrid" Sources/UserModeView.swift            # 204
ls plans/261125-2356-v30-workspace-command-palette/plan.md docs/features/command-palette.md docs/features/batch-convert.md
```
