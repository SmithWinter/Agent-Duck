# ADR 0006 — Native messaging bridge: stub ngay (A), relay sau có điều kiện (B)

- Trạng thái: đã chốt. A **đã triển khai** (2026-11-28, xem R-11 trong [risk-register.md](../risk-register.md)); B là hướng có điều kiện, chưa được duyệt
- Ngày: 2026-11-25
- Liên quan: [0001](0001-native-engine.md), [0005](0005-license-path.md), R-11 trong [risk-register.md](../risk-register.md)

## Bối cảnh

`NativeMessagingCallTransform` (quirk `NATIVE_MESSAGING_CALL`) đổi mọi call site
`.connectNative(` / `.sendNativeMessage(` sang `chrome.runtime.__vibeduckConnectNative`
/ `__vibeduckSendNativeMessage`. Từ khi thay engine Node bằng engine Swift native
(commit `5a2a610`), không có runtime shim nào publish hai member này nữa, nên
extension đã convert mà gọi native messaging bị `TypeError` lúc chạy. QC đã xác
nhận đây là bug thật đang live (R-11).

Sự thật nền về Safari (đã kiểm chứng 2026-11-25):

- `browser.runtime.sendNativeMessage(<id bất kỳ không rỗng>, …)` trong Safari luôn
  được route về **app chứa extension** — kênh này dùng được và đã được chính app
  của Vibeduck dùng (`Extension/Resources/background.js`).
- Safari **không** cho extension nói chuyện trực tiếp với native host bên thứ ba
  (host của Chrome). Muốn dùng host bên thứ ba, chỉ có app chứa extension tự đọc
  manifest của Chrome (`~/Library/Application Support/Google/Chrome/NativeMessagingHosts/*.json`)
  rồi tự spawn binary host và relay — protocol công khai (4-byte length + JSON).
- `connectNative` (port dài) tồn tại ở Safari bản mới nhưng push từ app về
  extension bị hạn chế hơn nhiều so với request–reply.

## Quyết định

**A — làm ngay:** bơm một stub shim nhỏ vào extension đã convert (chỉ khi report
báo quirk `NATIVE_MESSAGING_CALL`). **Thực tế triển khai:** shim được inject
**per-file** bởi chính `NativeMessagingCallTransform.apply`, chứ không phải tại
cùng điểm injection với storage seed (`vibeduck-storage-seed.js`). Lí do: transform
này apply trên EVERY .js/.mjs trong extension (background worker, popup, options
page, content scripts), và gọi native messaging có thể xuất hiện ở bất kỳ context
nào. Shim được prepend ở **directive prologue end** (sau BOM, sau "use strict")
của từng file có ít nhất một call site được rewrite và chưa có marker.

Shim định nghĩa `__vibeduckConnectNative` / `__vibeduckSendNativeMessage` thành
stub: trả về Port giả whose `onDisconnect` fire bất đồng bộ, `postMessage` no-op,
`sendNativeMessage` gọi callback với `runtime.lastError` rõ nghĩa, và `console.warn`
một lần mỗi page. Đồng thời engine thêm entry `degraded` vào conversion report:
"extension dùng native messaging — Safari không hỗ trợ, các lời gọi sẽ bị bỏ qua".
Không còn TypeError; người dùng biết ngay lúc convert (đúng triết lý R-07: trung
thực thay vì lỗi im lặng).

Lưu ý: Mechanism khác với sketch ban đầu ("cùng điểm injection với storage seed")
nhưng vẫn thoả A: call site được redirect sang stub, stub được inject trước khi
code chạy, và report ghi degradation.

**B — sau này, có điều kiện:** chỉ triển khai relay thật khi số liệu từ A cho thấy
nhu cầu đủ lớn. B thay **thân shim** (cùng điểm injection, cùng tên member — call
site không đổi) bằng bản relay: gói message qua `sendNativeMessage` về app chứa
extension; app (do packager generate) nhận native message, đọc host manifest của
Chrome, spawn host binary và relay 2 chiều. B kèm bắt buộc: security review mô
hình tin cậy (`allowed_origins` lệch vì bundle ID mới sau convert), và viết
clean-room theo đặc tả công khai của Chrome (ADR 0005) — không tham khảo source
của engine cũ.

**Ngưỡng đề xuất để duyệt B:** trong một quý, ≥ 10% số lần convert có quirk
`NATIVE_MESSAGING_CALL`, hoặc có host phổ biến (ví dụ password manager) được
nhiều người dùng báo lỗi. Số liệu lấy từ entry `degraded` trong report + log
runtime của stub.

## Hệ quả

- A vá ngay bug TypeError đang live (R-11) mà không đẻ thêm host machinery —
  thứ sản phẩm đã chủ động gỡ từ `5a2a610`.
- A không khóa đường B: tên member và điểm inject giữ nguyên, nên B chỉ là
  thay thân shim + thêm handler ở template app của packager. Extension đã convert
  bản A nâng cấp bằng convert lại một click, hoặc app tự swap file shim trong
  bundle đã cài rồi ký lại bằng máy re-sign có sẵn.
- Telemetry cho quyết định B đến miễn phí từ A (report + console.warn).

## Phương án đã cân nhắc và loại

- **B ngay:** khả thi kỹ thuật trên Safari mới, nhưng là feature nhiều tuần, app
  không sandbox mà spawn binary bên thứ ba là bề mặt tấn công lớn cần security
  review riêng; trái với định hướng gỡ host/login item của sản phẩm. Loại ở thời
  điểm này, không loại vĩnh viễn.
- **C — bỏ rewrite, giữ call site gốc:** vẫn TypeError ở `chrome.runtime.connectNative`
  vì Safari không có API này cho host bên thứ ba; chỉ khác chỗ báo lỗi, kém trung
  thực hơn A. Loại.

## Cách kiểm chứng quyết định này còn đúng

```bash
# A đã triển khai (2026-11-28): shim được inject per-file
# - Shim source constant
ls Engine/Sources/EngineCore/NativeMessagingShim.swift
# - Transform inject shim
grep -n "NativeMessagingShim.source" Engine/Sources/EngineCore/Transforms.swift
# - Degradation được report
grep -n "NATIVE_MESSAGING_CALL_UNSUPPORTED" Engine/Sources/EngineCore/Transforms.swift
# - Shim marker và detail
grep -n "vibeduck-native-messaging-shim v1" Engine/Sources/EngineCore/NativeMessagingShim.swift
# Khi nào muốn rà soát ngưỡng B: đếm degradation trong report các lần convert thật
grep -c "NATIVE_MESSAGING_CALL_UNSUPPORTED" .build/reports/*.json 2>/dev/null || echo "chưa có run nào"
```

Nếu số liệu degradation cho thấy native messaging là nhu cầu lớn, mở lại mục B
của ADR này kèm security review trước khi triển khai.
