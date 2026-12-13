---
title: "Phân biệt extension native (Safari gốc) với extension đã chuyển từ Chrome trong quét và ký lại — vá signing fail khi re-sign nhầm app native"
status: planned 2026-11-26 — sau khi 3.0.0 đã publish (v3.0.0, tag cfae8a2); đây là patch tiếp theo, PM quyết định version (dự kiến 3.0.1) sau khi QC SHIP
created: 2026-11-26
---

## Outcome (user requirement, nguyên văn)

> "Vẫn chưa phân biệt được extension nào là native và extension nào là được chuyển từ Chrome nên sẽ có trường hợp signing fail, và tính năng quét extension phải biết phân biệt được"

Nghĩa là:

1. **Quét extension** (`ExtensionRecovery.scan` các folder `~/Applications`, `/Applications` + `ExtensionHealthMonitor.scan` các record trong history) phải **phân loại được** từng app trên đĩa là `converted` (đã chuyển từ Chrome: bundle id có prefix `com.vibeduck.` hoặc `com.viaduct.` **và** có appex Safari web-extension) hay `native` (có appex Safari web-extension nhưng bundle id của nhà phát triển khác — vd app từ Mac App Store).
2. **Ký lại không được đụng vào app native**: hôm nay `resignBlocking` chỉ guard `Contents/PlugIns` tồn tại — một app native (App Store) cũng có PlugIns nên lọt qua, rồi `codesign --force --sign "Apple Development"` trên app của App Store sẽ fail (hoặc làm hỏng receipt). Phải throw `.notConverted` ngay từ đầu khi bundle id của host app không thuộc converted prefixes.
3. **Health scan không báo native là lỗi**: thêm `Health.native`, đọc kiểm tra đầu tiên trong `health(appPath:)` (trước cả đọc chữ ký — chữ ký Apple của app native không liên quan gì đến app mình). `.native` không vào `issues` (không banner, không chấm đỏ, không notification), nhưng row trong Settings hiển thị pill informational "Native"; `resignAllTargets`/`fixAllTargets` loại app native (đọc bundle id tại `installedPath`).

## Scout 2026-11-26 (bằng chứng từ code)

- `Sources/Features/Shared/ExtensionRecovery.swift`: `convertedBundleIDPrefixes = ["com.vibeduck.", "com.viaduct."]`; `read(appAt:)` chỉ nhận app có prefix + appex `com.apple.Safari.web-extension`. Native hiện bị bỏ qua im lặng — scan không "biết" nó là native, và nếu một record's `installedPath` bị thay bằng app native (user chép app App Store đè lên cùng tên), health scan vẫn chấm theo chữ ký và re-sign sẽ fail.
- `Sources/Features/Resign/ExtensionResigner.swift`: `Health` enum 6 case (`ok/adHoc/missingSandbox/invalidSignature/unsigned/notRegistered`); `resignBlocking` guard đầu chỉ là `Contents/PlugIns` (dòng ~92) → app native có PlugIns lọt qua. `ResignError.notConverted` đã tồn tại nhưng chỉ được throw khi thiếu PlugIns.
- `Sources/Features/Health/ExtensionHealthMonitor.swift`: `scan()` gom `health != .ok` vào `issues` → cần loại `.native`.
- `Sources/Features/Health/BulkActions.swift`: `resignAllTargets` chỉ check `fileExists(installedPath)` → cần thêm check origin; `fixAllTargets` dựa trên `issues` (sẽ tự loại native sau khi monitor sửa).
- `Sources/Features/Health/HealthBanner.swift`: `ExtensionHealthCopy` map health → pill key/symbol/tint/issueText — cần case `.native` (pill informational, key mới `settings.extensions.status.native`).
- Copy: bảng `Resources/Localization/copy/*.json` 477 keys, gen bằng `python3 -I scripts/gen-copy.py`, parity check trong test; thêm key mới cả en/vi rồi chạy gen-copy (477 → 479 hoặc theo số key thực).
- Tests sẵn có: `Tests/ExtensionRecoveryTests.swift` có `makeApp(named:version:in:bundleID:safariExtension:)` — tạo được cả app native (bundleID tùy chọn + safariExtension: true); `Tests/ExtensionResignerTests.swift`, `Tests/BulkResignRangeTests.swift`.
- Docs: `docs/features/health.md`, `docs/features/resign.md`, `docs/features/shared.md` (mục recovery) — cập nhật theo đúng quy ước bộ doc, kể cả số key.

## Phạm vi

### Làm

- **Phase 1 — classifier một chỗ**: trong `ExtensionRecovery` (hoặc enum mới ở `Sources/Features/Shared/`): `enum ExtensionOrigin { case converted, native }` + `static func origin(ofAppAt path: String) -> ExtensionOrigin?` (đọc `CFBundleIdentifier` + appex Safari; nil nếu không phải extension host nào). `convertedBundleIDPrefixes` giữ nguyên. `read(appAt:)` dùng lại classifier (converted + appex Safari). `scan` không đổi biologia — vẫn chỉ trả converted cho `adopt`, NHƯNG thêm một hàm public `classifyAll(folders:)` (hoặc `scan` trả thêm native vào một output riêng) để bên gọi (health/UI/log) phân biệt được native — đây là chỗ "quét biết phân biệt".
- **Phase 2 — Health.native**: `ExtensionResigner.Health` thêm `case native`; `health(appPath:)` check đầu: bundle id của host app không thuộc converted prefixes (và đọc được) → `.native`, không đọc chữ ký. `Health.problem` cho `.native` (chuỗi mới, ví dụ "Extension gốc của Safari — Agent Duck không quản lý"). `ExtensionHealthMonitor.apply` chỉ nhận issue khi `health != .ok && health != .native`. `ExtensionHealthCopy` (HealthBanner.swift) thêm pill/symbol/tint/text cho `.native` (màu mute/informational, symbol ví dụ `apple.logo` hoặc `safari` — kiểm tra SF Symbols macOS 13.5).
- **Phase 3 — chặn ký lại native**: `resignBlocking` guard sớm: nếu `origin(ofAppAt: appPath) == .native` (hoặc bundle id đọc được mà không thuộc converted prefixes) → throw `ResignError.notConverted(name)` TRƯỚC khi ditto/xattr/codesign. `BulkActions.resignAllTargets` lọc thêm `origin != .native`; `fixAllTargets` tự động sạch sau Phase 2 nhưng kiểm tra lại. Row native trong Settings/ExtensionDetailSheet: pill "Native", nút re-sign ẩn hoặc disabled với lý do rõ (không sign được app native).
- **Phase 4 — tests**: `ExtensionRecoveryTests` (classify native vs converted vs không phải extension; app có appex Safari nhưng bundle id `com.example.native` → native); test health trả `.native` cho app native (dùng fake app bundle trong temp dir — xem `ExtensionResignerTests` đã có sẵn helper gì); test `resignBlocking`/`resign` throw `.notConverted` với app native và KHÔNG đụng gì vào đĩa (staging dir không được tạo); test monitor không đưa `.native` vào issues; test `resignAllTargets` loại native. Suite phải xanh: `bash scripts/test.sh`.
- **Phase 5 — copy + docs**: thêm key `settings.extensions.status.native` (+ chuỗi problem cho native nếu cần) vào `Resources/Localization/copy/copy-settings.json` (en + vi), chạy `python3 -I scripts/gen-copy.py`, `--check` phải xanh; cập nhật `docs/features/health.md`, `docs/features/resign.md`, `docs/features/shared.md` (mục recovery/scan) và đếm key mới trong các verification block nếu có.

### Không làm

- Không adopt app native vào history (chỉ converted).
- Không đổi engine, không đổi luồng convert, không đổi `scripts/re-sign.sh` trừ khi cần đồng bộ guard (nếu đụng thì phải nói rõ trong report — script tay cũng nên từ chối native).
- Không publish trong đợt này; PM tự bump version (dự kiến 3.0.1) + release sau QC.
- Không đổi behavior với record cũ: app không đọc được bundle id → xử như converted (giữ nguyên health hiện tại), không được báo native bừa.

## Rủi ro / lưu ý

- `health(appPath:)` đọc thêm Info.plist của host app — đọc trong process, rẻ, nhưng phải ở off-main (đã thế).
- Đọc bundle id của app native có thể chậm nếu app lớn? `Bundle(path:).bundleIdentifier` đọc Info.plist — nhanh. Ưu tiên đọc trực tiếp `Contents/Info.plist` bằng NSDictionary như `ExtensionRecovery.read` để nhất quán.
- `.native` không phải lỗi: đừng để banner "needs attention" đếm nó, đừng notification, đừng chấm đỏ menu bar.
- Re-sign một app converted mà bundle id không prefix (trường hợp lạ) sẽ bị từ chối — đúng ý (chỉ ký app do mình/ engine làm ra).
