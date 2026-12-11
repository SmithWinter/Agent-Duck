# Tăng tốc convert và giảm phụ thuộc Xcode — phân tích, quyết định: giữ nguyên

Ghi nhận ngày 2026-12-10, sau câu hỏi của maintainer: "Có cách nào để tăng tốc
convert và để người dùng không phụ thuộc quá nhiều vào Xcode không". Quyết định
cuối: **giữ nguyên hiện tại, chưa làm** — tài liệu này là backlog để lần sau
không phải điều tra lại từ đầu.

## Bằng chứng trong repo (điều tra 2026-12-10)

Stage packaging là nơi duy nhất gọi tool ngoài
([Packaging.swift:55-70](../../Sources/../Engine/Sources/EngineCore/Packaging.swift)),
theo thứ tự: `xcodebuild -version` → `security find-identity` →
`xcrun safari-web-extension-packager` (sinh Xcode project) → `XcodeProject.patch`
(sửa bundle id/version trong project sinh ra) → `xcodebuild -list` (đọc lại tên
scheme, vì tên non-ASCII có thể bị normalize khác) → `xcodebuild … build` —
**DerivedData mới tinh trong workspace temp mỗi run, tức cold build mỗi lần** —
→ `codesign` → install → register.

Thời gian một lần convert quan sát được 11–22 giây (stats.json và report user
2026-12-09). Phần native (giải nén, transform, emit) ~1–3 giây; phần còn lại là
3 lần gọi xcodebuild + packager.

Về chữ ký: warning `[signing] no signing identity for team …; signing team …
instead` đến từ `PackagingStage.signingIdentity` — máy không có identity cho
team đã chọn thì engine fallback sang identity hợp lệ đầu tiên, đúng hành vi.

## Ba lựa chọn đã phân tích

| | Nội dung | Tác động | Chạm ràng buộc C1? |
|---|---|---|---|
| C. Micro-opt | Bỏ `xcodebuild -list` khi tên ASCII khớp byte; DerivedData persistent theo app (build tăng dần khi convert lại) | Convert lại nhanh hơn (ước ~2×); lần đầu không đổi | Không |
| B. Fast-path update | Extension đã convert, bản mới chỉ đổi web resources: thay Resources trong appex đã cài + codesign inside-out + đăng ký lại, không build lại | Update ~2–4s thay vì 11–22s | Không (update path, không phải lần convert đầu) |
| A. Bỏ xcodebuild bằng template có sẵn | Binary của wrapper app/appex với web extension là stub tĩnh; build một lần phía dev, đóng vào Agent Duck Resources; convert = transform → lắp bundle → viết Info.plist → `.icns` bằng `sips`/`iconutil` → `codesign` → install → register | Convert ~1–3s; Xcode chỉ còn cần một lần ở setup để mint chứng chỉ (hoặc không cần nếu ad-hoc) | **Có** — [C1](../../docs/constraints.md) ghi "cần Xcode đầy đủ"; bỏ Xcode khi convert = viết lại ràng buộc |

Lý do C1 có thể viết lại nếu sau này chọn A: phần biên dịch thực chất là stub
tĩnh — bundle id, tên, icon, resources đều nằm ở Info.plist + file, không có gì
của extension nằm trong binary; `codesign`/`sips`/`iconutil`/`security` là của
macOS, không phải của Xcode; packager chỉ sinh project mà engine lập tức patch
lại. Rủi ro phải kiểm chứng trước khi đảo: Safari 27 chấp nhận appex
hand-assembled (chứng minh bằng `scripts/batch-test.sh` + health check máy
thật), các flow update/re-sign/keep-settings giữ nguyên hình dạng bundle, stub
phải universal (Intel chạy 15–26). Nếu làm: giữ đường xcodebuild làm fallback
sau feature flag, đảo mặc định khi batch-test xanh.

## Quyết định

Maintainer chọn **giữ nguyên, chưa làm** (2026-12-10). Không ADR, không code.
Điều kiện để lôi lại tài liệu này: complaint về tốc độ convert hoặc về bắt buộc
cài Xcode quay lại từ người dùng.

Không thay đổi nào trong phiên này liên quan đến tài liệu này.
