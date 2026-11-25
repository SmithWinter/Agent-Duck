# 05 — Vòng đời một extension trong app (health, ký lại, gỡ)

```mermaid
stateDiagram-v2
    [*] --> ChưaCài : app phát hiện extension nguồn<br/>(kéo thả, link CWS, quét trình duyệt)
    ChưaCài --> ĐangConvert : người dùng bấm convert / batch
    ĐangConvert --> ĐãCài : result {ok:true} từ engine
    ĐangConvert --> ThấtBại : error event (exit 1) + fix gợi ý
    ThấtBại --> ChưaCài : người dùng sửa theo gợi ý rồi thử lại
    ĐãCài --> CầnSửa : health monitor phát hiện:<br/>mất sandbox / ký ad-hoc /<br/>hỏng chữ ký / Safari quên / cert sắp hết hạn
    CầnSửa --> ĐangKýLại : bấm Fix All hoặc re-sign từng cái
    ĐangKýLại --> ĐãCài : ký lại bằng chứng chỉ Apple Development<br/>(ad-hoc nếu máy không có cert)
    ĐangKýLại --> CầnSửa : ký thất bại, giữ nguyên trạng thái cũ
    ĐãCài --> ĐãGỡ : gỡ trong app (ExtensionDetail)
    CầnSửa --> ĐãGỡ : gỡ trực tiếp từ banner health
    ĐãGỡ --> [*] : xoá .app đã cài + dữ liệu lưu trữ<br/>+ lịch sử + login item cũ
    ĐãCài --> ĐãGỡ : undo trong cửa sổ 15s vẫn tính là gỡ
```

## Luồng health check định kỳ

```mermaid
flowchart LR
    M["ExtensionHealthMonitor<br/>quét các extension đã cài"] --> H{"phát hiện vấn đề?"}
    H -->|không| OK["thanh menu bình thường"]
    H -->|có| BAD["chấm đỏ trên thanh menu<br/>+ thông báo + HealthBanner"]
    BAD --> FIX["người dùng bấm Fix All"]
    FIX --> R["ExtensionResigner ký lại toàn bộ<br/>giữ nguyên entitlements"]
    R --> OK
    CE["CertificateExpiryMonitor"] -->|"cert hết hạn trong 30 ngày"| CD["hộp thoại cảnh báo<br/>đề nghị ký lại toàn bộ sau khi gia hạn"]
```

## Đọc như thế nào

- Health check chạy trong app, không phải engine: `Sources/Features/Health/`.
- Re-sign giữ nguyên entitlements để Safari vẫn tải extension:
  `Sources/Features/Resign/ExtensionResigner.swift`.
- Gỡ sạch không để lại rác: xoá `.app`, bản lưu trữ, lịch sử convert và login item
  cũ — xem [docs/features/extension-detail.md](../../docs/features/extension-detail.md).
- Cửa sổ undo 15 giây (`UndoRemovalWindow`) — xem
  `Sources/Features/ExtensionDetail/UndoRemovalWindow.swift`.

Đọc chi tiết: [docs/features/health.md](../../docs/features/health.md),
[docs/features/resign.md](../../docs/features/resign.md),
[docs/user-guide/suc-khoe-ky-lai-go-cai.md](../../docs/user-guide/suc-khoe-ky-lai-go-cai.md).

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Các thành phần health/resign tồn tại đúng tên.
ls Sources/Features/Health/ExtensionHealthMonitor.swift Sources/Features/Health/CertificateExpiryMonitor.swift Sources/Features/Resign/ExtensionResigner.swift

# 2. Cửa sổ undo đúng 15 giây.
grep -n "15" Sources/Features/ExtensionDetail/UndoRemovalWindow.swift Sources/ConversionHistory.swift | grep -i "undo\|window\|second" | head -3

# 3. Re-sign giữ entitlements.
grep -n "entitlements" Sources/Features/Resign/ExtensionResigner.swift | head -3

# 4. Health banner và Fix All có thật.
grep -rn "Fix All\|fixAll" Sources/Features/Health/HealthBanner.swift Sources/Features/Shared/*.swift 2>/dev/null | head -3
```
