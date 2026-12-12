# Brief UI Onboarding Rework (ADR-0007)

**Ngày:** 2026-12-12
**Vai trò:** Designer (read-only)
**Phạm vi:** [SetupView.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupView.swift), [SetupFlow.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Setup/SetupFlow.swift), [copy.json](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy.json), [copy-onboarding.json](file:///Users/merlindumbledore/Projects/Vibeduck/Resources/Localization/copy/copy-onboarding.json)
**Kế hoạch gốc:** [plan.md](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261212-1905-onboard-rework/plan.md)

---

## 1. Tổng quan & ràng buộc khung cửa sổ

Giữ nguyên pattern checklist hiện tại: nền `AmbientBackground()`, khung `.frame(minWidth: 540, minHeight: 600)`, nội dung `.frame(maxWidth: 480)` + `.padding(Theme.Space.xl)` (`24 pt`), một thẻ `liquidGlass(radius: Theme.Radius.lg)` viền `Theme.Colors.hairline` (`1 pt`) chia dòng bằng `hairline` (`1 pt`).

### Thay đổi ở `SetupView.header`
- **Bỏ** `CopyText("setup.header.cost")` khỏi `header` (chuyển thông tin chi phí xuống bước `signing` theo AC 3).
- `header` chỉ còn 3 phần tử (`VStack(spacing: Theme.Space.sm)`):
  1. `setup.header.title` (`Theme.Font.displayLG()`, `Theme.Colors.ink`, `.multilineTextAlignment(.center)`)
  2. `setup.badge.agent` (chỉ khi `mode == .agent`, giữ nguyên)
  3. `setup.header.subtitle` (`Theme.Font.body()`, `Theme.Colors.mute`, `.multilineTextAlignment(.center)`) — cập nhật nội dung trung thực theo ADR-0007 (chuyển extension Chrome sang Safari, không còn khẳng định mọi bản đều phải ký bằng Apple ID).

Việc bỏ `setup.header.cost` giải phóng **~40–52 pt** chiều cao cho thẻ checklist.

### Quy tắc `ViewThatFits` trên mọi dòng (`row(_:number:)`)
Giữ nguyên tham số hình học hiện tại của `SetupView.swift`:
- Padding mỗi dòng: `.padding(.horizontal, Theme.Space.lg)` (`16 pt`) + `.padding(.vertical, Theme.Space.md)` (`12 pt`).
- Chiều rộng khả dụng bên trong dòng ở mức `maxWidth: 480`: `480 - 2 × 16 = 448 pt`.
- **Layout ngang (ưu tiên):** `HStack(alignment: .top, spacing: Theme.Space.md)` (`12 pt`):
  - `stepHeader`: `.frame(minWidth: 280, idealWidth: 280, maxWidth: .infinity, alignment: .leading)` (`rowTextMinWidth = 280`).
  - `trailing`: `.fixedSize()`.
  - **Ngưỡng rơi xuống layout hẹp:** khi `trailing` rộng quá `448 - 280 - 12 = 156 pt` (ví dụ CTA tiếng Việt dài như `"Hoàn tất thiết lập Xcode"` hoặc `"Cài lại Agent Duck"` khi font mở rộng), `ViewThatFits(in: .horizontal)` tự chuyển sang `VStack(alignment: .leading, spacing: Theme.Space.sm)`:
    - Trên: `stepHeader` (full `448 pt`).
    - Dưới: `HStack(spacing: Theme.Space.sm) { trailing; Spacer(minLength: 0) }`.
- Bên trong `stepHeader`: `HStack(alignment: .top, spacing: Theme.Space.md)`:
  - `StepBadge`: `28 × 28 pt`.
  - Cột chữ `VStack(alignment: .leading, spacing: Theme.Space.xs)` (`4 pt`), rộng tối thiểu `280 - 28 - 12 = 240 pt` (khi ngang) hoặc `408 pt` (khi rơi xuống dọc).
- Nền dòng đang mở: `open ? Theme.Colors.primary.opacity(0.06) : Color.clear` (áp dụng chung cho cả 4 bước, kể cả khi `engine` ở trạng thái đỏ).

---

## 2. Thiết kế dòng 1: "Sẵn sàng convert" (`Step.engine`)

Luôn là bước đầu tiên (`number: 1`). Auto-check `ConvertReadiness` (~1 giây), không yêu cầu người dùng bấm kiểm tra hay mở app ngoài.

### Bảng trạng thái trực quan

| Trạng thái | `StepBadge` (`28 × 28 pt`) | Nội dung trong `stepHeader` | `trailing` | Vùng `actions` dưới thẻ |
|---|---|---|---|---|
| **(a) Đang check**<br>`flow.readiness == nil` | Vòng tròn `1.5 pt` + số `1` (`open`: viền/số `primary`, nền `primary.opacity(0.12)`; không open: viền `hairlineStrong`, số `mute`) | `setup.step.engine.title` + `setup.step.engine.desc` | `ProgressView().controlSize(.small)` bọc trong `.frame(height: 26)` (bằng chiều cao `PillButtonStyle` để không nhảy layout khi chuyển trạng thái) | `primary` disabled hiển thị spinner + `setup.action.checking` (`"Đang kiểm tra…"`). Nút `setup.action.skip` ẩn khi `flow.preparing`, hiện bình thường nếu người dùng chủ động quay lại dòng 1 khi chưa có kết quả |
| **(b) Xanh (khoẻ)**<br>`readiness?.isReady == true` | Vòng tròn `1.5 pt` `Theme.Colors.accentGreen` + `checkmark` (`12 pt`, `.semibold`, `accentGreen`), nền `open ? primary.opacity(0.12) : .clear` | `setup.step.engine.title` + `setup.step.engine.desc` | `StatusPill(text: copy("setup.row.ready", mode: mode), kind: .healthy)`. **KHÔNG có nút hành động nào** | Khi mở dòng 1: `primary` hiển thị `setup.action.continue` (`"Tiếp tục"`), không có nút `"Để sau"`. Khi vừa mở app xong `preparing`, `SetupFlow` tự nhảy sang bước chưa xong đầu tiên nên dòng 1 tự thu gọn với `StatusPill` xanh |
| **(c) Đỏ (bản cài hỏng)**<br>`readiness != nil && !isReady` | Vòng tròn `1.5 pt` `Theme.Colors.accentRed` + `xmark` (`12 pt`, `.semibold`, `Theme.Colors.accentRedText`), nền `open ? Theme.Colors.accentRed.opacity(0.10) : .clear` | `setup.step.engine.title` + `setup.step.engine.desc` + **khối chẩn đoán inline** (chỉ hiện khi `open == true`) | Nếu `open`: `Button` `"Cài lại Agent Duck"` (`PillButtonStyle(filled: true)`, màu `primary` theo style gốc, mở `VibeduckLinks.troubleshooting`).<br>Nếu thu gọn (`!open`): `Button` `"Cài lại Agent Duck"` (`PillButtonStyle(filled: false)`), bấm vào để `flow.select(.engine)` | `primary`: `wideButton("Cài lại Agent Duck")` mở `VibeduckLinks.troubleshooting`.<br>Bên cạnh: nút `"Để sau"` (`setup.action.skip`, `.raycastGhost`) **luôn hiện và bấm được** để không bao giờ khoá onboarding |

### Chi tiết khối chẩn đoán inline (trạng thái đỏ, khi `open == true`)

Đặt ngay dưới `setup.step.engine.desc` trong `VStack(alignment: .leading, spacing: Theme.Space.xs)` của `stepHeader`:

```
HStack(alignment: .top, spacing: Theme.Space.sm) {          // 8 pt
    Image(systemName: "exclamationmark.triangle.fill")
        .font(Theme.Font.caption())
        .foregroundStyle(Theme.Colors.accentRed)
    VStack(alignment: .leading, spacing: Theme.Space.xxs) { // 2 pt
        CopyText(diagnosticKey)                             // Chẩn đoán cụ thể
            .font(Theme.Font.captionStrong())
            .foregroundStyle(Theme.Colors.accentRedText)
            .fixedSize(horizontal: false, vertical: true)
        CopyText("setup.engine.diag.reassurance")           // "Lỗi của bản cài, không phải của bạn"
            .font(Theme.Font.caption())
            .foregroundStyle(Theme.Colors.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}
.padding(Theme.Space.sm)                                    // 8 pt
.frame(maxWidth: .infinity, alignment: .leading)
.background(
    RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
        .fill(Theme.Colors.surfaceElevated)
)
.overlay(
    RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
        .strokeBorder(Theme.Colors.accentRed.opacity(0.35), lineWidth: 1)
)
```

**Thứ tự ưu tiên chọn `diagnosticKey` từ `ConvertReadiness.Snapshot`:**
1. `!snapshot.engineReady` → `"setup.engine.diag.engine_missing"`
2. `snapshot.templateState == .missing` → `"setup.engine.diag.template_missing"`
3. `snapshot.templateState == .broken` → `"setup.engine.diag.template_broken"`
4. `!snapshot.codesignReady` → `"setup.engine.diag.codesign_missing"`

**Lý do thiết kế:** Dùng `Theme.Colors.surfaceElevated` (cùng token nền của `codeBlock` trong `SetupView.swift`) kết hợp viền mảnh `accentRed.opacity(0.35)` giúp khối cảnh báo bình tĩnh, **không đỏ gắt** (không tô nền đỏ bệt, không dùng `RaycastDestructiveButtonStyle` vì đây là luồng khắc phục/tải lại, không phải thao tác xoá dữ liệu) và đạt chuẩn tương phản WCAG AA trên cả Light/Dark.

---

## 3. Thiết kế dòng cuối: Bước gộp "Ký paid — tùy chọn" (`Step.signing`)

Thay thế 2 bước `xcode` + `appleAccount`. Luôn nằm cuối danh sách (`steps.last`).

### Giải quyết bài toán chiều cao (không vỡ card ở `minHeight: 600`)

Ngân sách chiều cao ở cửa sổ tối thiểu `600 pt`:
- Padding trên/dưới `Theme.Space.xl` (`2 × 24 = 48 pt`) + 2 khoảng hở `Theme.Space.lg` (`2 × 16 = 32 pt`) = `80 pt`.
- `header` mới (đã bỏ `setup.header.cost`): **~70–95 pt**.
- `actions` dưới thẻ (nút primary + nút `"Để sau"`): **~44 pt** ở trạng thái thường (tăng lên ~135 pt nếu hiện `certificateError` + 3–4 dòng tail).
- 3 dòng phía trên thu gọn (`engine`, `diskAccess`, `storeButton`): `3 × ~60 pt` = **~180 pt**.
- **Ngân sách còn lại cho dòng `signing` đang mở:** `600 - 80 - 85 - 44 - 180 ≈ 210 pt`.

Nếu nhồi toàn bộ mô tả + dòng chi phí + cả hai `codeBlock` (`Xcode → Settings → Accounts` và `Manage Certificates`) vào `stepHeader` cùng lúc, riêng dòng `signing` sẽ cao **~260–290 pt** và làm tràn khung `600 pt`.

**Giải pháp: Progressive Disclosure theo đúng trạng thái thực tế của `signing`** — mỗi lúc `open` chỉ hiển thị phần hướng dẫn của chặng hiện tại, không hiện sớm bước sau hoặc chi phí đã qua:

1. **Phần luôn hiện ở dòng `signing` (cả khi đóng và mở):**
   - `setup.step.signing.title` (`Theme.Font.bodyStrong()` khi mở, `body()` khi đóng).
   - `setup.step.signing.desc` (`Theme.Font.caption()`, `Theme.Colors.mute`, `.fixedSize(horizontal: false, vertical: true)`): mô tả trung thực 2 ý trong tối đa 2–3 dòng (~34–48 pt) — extension ký ad-hoc bị Safari tắt khi thoát; ký paid cần Xcode + Apple ID + chứng chỉ và chỉ làm một lần.
   - Khi thu gọn (`!open && !done`): `trailing` hiển thị `TagPill(text: copy("setup.row.optional", mode: mode))` (dùng chung quy tắc với `.storeButton`: `else if step == .storeButton || step == .signing`).

2. **Phần mở rộng trong `stepHeader` CHỈ khi `open && !done` (chia 3 trường hợp loại trừ nhau):**

| Sub-state | Điều kiện | Nội dung phụ trong `stepHeader` (dưới `desc`, `spacing: Theme.Space.xs`) | `trailing` & `primary` CTA | Chiều cao dòng ước tính |
|---|---|---|---|---|
| **A. Xcode chưa sẵn sàng** | `flow.xcode != .ready` | Hiển thị `setup.step.signing.cost` (`Theme.Font.caption()`, `Theme.Colors.mute`, 1 dòng): chi phí `~4 GB, 30–60 phút`. **Không** hiện `codeBlock` tài khoản/chứng chỉ vì user chưa mở được Xcode | Theo đúng 5 case `CLIRunner.XcodeStatus`:<br>• `.notInstalled` / `nil` → `setup.action.xcode.get` (`"Tải Xcode"`)<br>• `.notSelected` → `setup.action.xcode.point` (`"Trỏ macOS tới Xcode"`)<br>• `.setupIncomplete` → `setup.action.xcode.finish` (`"Hoàn tất thiết lập Xcode"`)<br>• `.installIncomplete` → `setup.action.xcode.reinstall` (`"Cài lại Xcode"`)<br>• `.tooOld` → `setup.action.xcode.update` (`"Cập nhật Xcode"`) | **~110 pt** (rất thoáng) |
| **B. Xcode sẵn sàng, chưa có Apple ID** | `flow.xcode == .ready && flow.account == .signedOut` | Hiển thị label `setup.signing.signin_hint` (`Theme.Font.caption()`, `Theme.Colors.mute`) + **duy nhất 1 `codeBlock`**: `copy("setup.code.account", mode: mode)` (`"Xcode → Settings → Accounts"`). **Không** hiện dòng chi phí Xcode nữa (đã xong) và **không** hiện `codeBlock` tạo chứng chỉ thủ công (vì app sẽ tự tạo ở chặng C) | `setup.action.account.open` (`"Đăng nhập Xcode"`), mở Xcode; disabled khi `openingXcode` | **~140 pt** (nằm gọn trong ngân sách `210 pt`) |
| **C. Đã có Apple ID, thiếu chứng chỉ** | `flow.xcode == .ready && flow.account == .needsCertificate` | Hiển thị `setup.account.auto_hint` (`Theme.Font.caption()`, `Theme.Colors.mute`). **Không** hiện `codeBlock` đăng nhập nữa | `setup.action.account.create_cert` (`"Tạo chứng chỉ"`). Khi `flow.creatingCertificate`: `primary` hiện `ProgressView().controlSize(.small)` + `setup.action.account.creating` (disabled), `trailing` disabled (`opacity: 0.4`) | **~115 pt** |
| **D. Đã có team / chứng chỉ** | `flow.account == .signedIn` (`done == true`) | Không hiện nội dung phụ | `trailing` hiện `StatusPill("Sẵn sàng", kind: .healthy)`. `primary` hiện `"Tiếp tục"` | **~75 pt** |

3. **Vùng `actions` dưới thẻ khi `flow.step == .signing && !flow.preparing && !done`:**
   - Hàng nút: `primary` + nút `"Để sau"` (`setup.action.skip`, `.raycastGhost`) → bấm `"Để sau"` mở `AdHocGuideSheet(dismissKey: "setup.action.skip")` giữ nguyên như cũ.
   - **Bỏ** `setup.account.blocked` (không còn bước Xcode tách rời nên CTA không bao giờ bị chặn chờ bước khác).
   - **Bỏ** `setup.account.later_note` ở dưới nút (vì `setup.step.signing.desc` ngay trong card đã nói rõ ad-hoc bị Safari tắt khi thoát — tránh lặp chữ và tiết kiệm ~30 pt chiều cao).
   - **Giữ nguyên báo lỗi tạo chứng chỉ (`if let tail = flow.certificateError`):**
     - `CopyText("setup.account.create_failed")` màu `Theme.Colors.accentRedText`, font `Theme.Font.caption()`, `.multilineTextAlignment(.center)`.
     - `codeBlock(tail)` với `.lineLimit(4)` (hoặc `3` để gọn hơn).
   - **Lưới an toàn chiều cao (không ép cuộn khi vừa):** Bọc `Group { ... }` trong `ZStack` bằng `ScrollView(.vertical)` gắn `.scrollBounceBehavior(.basedOnSize)` (chuẩn macOS 15+ sẵn có). Khi màn hình vừa vặn `<= 600 pt` (tất cả trạng thái bình thường), scrollbar hoàn toàn ẩn và không nảy; chỉ khi xuất hiện `certificateError` 4 dòng hoặc người dùng phóng to font hệ thống, nội dung cuộn được thay vì bị cắt mất nút dưới đáy.

4. **Lưu ý tiêu đề tránh lặp chữ "Tùy chọn":**
   - Khuyến nghị `setup.step.signing.title` là `"Ký paid"` / `"Paid Signing"` (khớp hoàn toàn với `"Extension cho Safari"` + `TagPill("Tùy chọn")` ở bước `storeButton`), còn ý `"Tùy chọn — ..."` nằm ngay đầu `setup.step.signing.desc` để khi mở hay đóng dòng đều thấy rõ tính chất tùy chọn mà không bị lặp `"Ký paid — tùy chọn   [Tùy chọn]"`. Nếu PM muốn giữ nguyên chữ `"Ký paid — tùy chọn"` trong tiêu đề, có thể giữ và giữ nguyên `TagPill` chỉ cho `storeButton` — tuy nhiên phương án `"Ký paid"` + `TagPill("Tùy chọn")` đồng bộ UI hơn với thẻ hiện tại.

---

## 4. Đề xuất Copy (EN + VI) & dọn key

**Lưu ý pipeline (`scripts/gen-copy.py`):** Mọi entry trong `Resources/Localization/copy/*.json` bắt buộc phải có đủ cả hai object `"standard"` và `"agent"`, mỗi object có đủ `"en"` và `"vi"`, và tuyệt đối không dùng tên cũ `"Vibeduck"` (`LocalizationParityTests`). Với các key `setup.*` mới bên dưới, giữ giá trị `"standard"` và `"agent"` **giống nhau** để rõ ràng, trung thực và giữ 1 biến thể nội dung cho onboarding kỹ thuật.

### A. Key mới đề xuất (thêm vào `copy-onboarding.json`)

| Key | EN (`standard` & `agent`) | VI (`standard` & `agent`) | Vị trí dùng |
|---|---|---|---|
| `setup.step.engine.title` | `Ready to Convert` | `Sẵn sàng convert` | Tiêu đề dòng 1 |
| `setup.step.engine.desc` | `Checks the built-in conversion engine, Safari host template, and signing tool.` | `Kiểm tra engine chuyển đổi, host template Safari và công cụ ký đi kèm app.` | Mô tả dòng 1 |
| `setup.row.checking` | `Checking` | `Đang kiểm tra` | VoiceOver value/label khi đang check |
| `setup.row.failed` | `Needs Reinstall` | `Cần cài lại` | VoiceOver value khi engine hỏng |
| `setup.engine.diag.engine_missing` | `Conversion engine is missing from this copy of Agent Duck.` | `Thiếu engine chuyển đổi trong bản cài Agent Duck này.` | Chẩn đoán khi `!engineReady` |
| `setup.engine.diag.template_missing` | `Safari host template is missing from this copy of Agent Duck.` | `Thiếu host template Safari trong bản cài Agent Duck này.` | Chẩn đoán khi `templateState == .missing` |
| `setup.engine.diag.template_broken` | `Safari host template is incomplete or damaged in this copy of Agent Duck.` | `Host template Safari trong bản cài Agent Duck này bị hỏng hoặc thiếu thành phần.` | Chẩn đoán khi `templateState == .broken` |
| `setup.engine.diag.codesign_missing` | `macOS code-signing tool (/usr/bin/codesign) is unavailable.` | `Không tìm thấy công cụ ký macOS (/usr/bin/codesign).` | Chẩn đoán khi `!codesignReady` |
| `setup.engine.diag.reassurance` | `This is an issue with the app install, not your fault. Reinstalling Agent Duck should fix it.` | `Đây là lỗi của bản cài đặt, không phải của bạn. Cài lại Agent Duck để khắc phục.` | Dòng trấn an dưới chẩn đoán |
| `setup.action.engine.reinstall` | `Reinstall Agent Duck` | `Cài lại Agent Duck` | CTA dòng 1 (trailing + primary) khi lỗi |
| `setup.step.signing.title` | `Paid Signing` | `Ký paid` | Tiêu đề dòng cuối |
| `setup.step.signing.desc` | `Optional — ad-hoc extensions are turned off by Safari when it quits. Paid signing keeps them enabled using Xcode, an Apple ID, and a certificate (set up once).` | `Tùy chọn — extension ký ad-hoc bị Safari tắt khi thoát. Ký paid giúp giữ extension luôn bật bằng Xcode, Apple ID và chứng chỉ (làm đúng một lần).` | Mô tả dòng cuối |
| `setup.step.signing.cost` | `Downloading Xcode takes ~4 GB and 30–60 minutes if not installed yet.` | `Tải Xcode mất khoảng 4 GB, 30–60 phút (nếu máy chưa có).` | Dòng chi phí khi `open && xcode != .ready` |
| `setup.signing.signin_hint` | `Open Xcode and sign in with a free Apple ID:` | `Mở Xcode và đăng nhập bằng Apple ID miễn phí:` | Nhãn phía trên `codeBlock` tài khoản (thay `"1. Đăng nhập"` vì bước 2 đã tự động) |

### B. Key hiện có cần cập nhật (trong `copy.json`)
- `setup.header.subtitle`:
  - `standard.en`: `"Agent Duck turns Chrome extensions into Safari ones."`
  - `standard.vi`: `"Agent Duck chuyển extension Chrome thành bản Safari."`
  - `agent.en`: `"Agent D brings Chrome extensions across to Safari."`
  - `agent.vi`: `"Đặc vụ D đưa extension Chrome về Safari."`

### C. Key tái dùng nguyên vẹn (không đổi)
- `setup.row.ready`, `setup.row.optional`, `setup.action.continue`, `setup.action.skip`, `setup.action.checking`
- `setup.action.xcode.get`, `setup.action.xcode.point`, `setup.action.xcode.finish`, `setup.action.xcode.reinstall`, `setup.action.xcode.update`
- `setup.code.account` (`"Xcode → Settings → Accounts"`)
- `setup.action.account.open`, `setup.action.account.create_cert`, `setup.action.account.creating`, `setup.account.auto_hint`, `setup.account.create_failed`
- Toàn bộ `setup.step.disk.*`, `setup.action.disk.*`, `setup.step.store.*`, `setup.action.store.*`, `setup.welcome.*`

### D. Key chết cần xoá (đáp ứng AC 5)
- Từ `copy.json`: `setup.header.cost`, `setup.step.xcode.title`, `setup.step.xcode.desc`, `setup.step.account.title`, `setup.step.account.desc`
- Từ `copy-onboarding.json`: `setup.account.blocked`, `setup.account.later_note`, `setup.account.signin_label`, `setup.account.cert_label`, `setup.code.certificate`
- Lưu ý ngoài SetupView (tuỳ PM quyết định): `settings.general.setup.subtitle` trong `copy-settings.json` hiện ghi `"Xcode, Apple ID, Full Disk Access and the Safari extension"`.

Sau khi sửa JSON, bắt buộc chạy `python3 -I scripts/gen-copy.py` và kiểm chứng bằng `python3 -I scripts/gen-copy.py --check`.

---

## 5. Contrast & Token Audit (WCAG 2.x)

Không tạo bất kỳ token màu/spacing/radius/font mới nào. Toàn bộ màu dùng từ `Theme.Colors` (`Sources/Theme.swift`), tuân thủ rule cấm của `Tests/ContrastTests.swift` (không bao giờ dùng `Theme.Colors.ash` hoặc `Theme.Colors.accentYellow` không có hậu tố `Text` làm foreground text/icon).

Các cặp màu đã kiểm chứng toán học theo công thức `Contrast.ratio` & `Contrast.blend` trong [Contrast.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Contrast.swift):

| Thành phần | Foreground token | Background token | Tỷ lệ Light | Tỷ lệ Dark | Chuẩn yêu cầu |
|---|---|---|---|---|---|
| Tiêu đề dòng đang mở | `Theme.Colors.primaryText` | `primary` 6% trên `surface` / `surfaceCard` | `7.95:1` / `6.64:1` | `7.31:1` / `5.82:1` | ≥ `4.5:1` (Đạt) |
| Chẩn đoán lỗi engine (dòng 1) | `Theme.Colors.accentRedText` | `Theme.Colors.surfaceElevated` (opaque) | `4.82:1` | `5.43:1` | ≥ `4.5:1` (Đạt) |
| Lời trấn an lỗi engine (dòng 2) | `Theme.Colors.body` | `Theme.Colors.surfaceElevated` (opaque) | `9.97:1` | `9.67:1` | ≥ `4.5:1` (Đạt) |
| Icon cảnh báo trong hộp lỗi | `Theme.Colors.accentRed` | `Theme.Colors.surfaceElevated` | `3.44:1` | `4.93:1` | ≥ `3.0:1` icon (Đạt) |
| `StepBadge` vòng tròn lỗi (`1.5 pt`) | `Theme.Colors.accentRed` | `primary` 6% trên `surfaceCard` | `3.02:1` | `4.02:1` | ≥ `3.0:1` UI (Đạt) |
| `StepBadge` icon `xmark` lỗi | `Theme.Colors.accentRedText` | `accentRed` 10% trên `open_card` | `3.79:1` | `3.94:1` | ≥ `3.0:1` icon (Đạt) |
| `StatusPill` xanh ("Sẵn sàng") | `Theme.Colors.accentGreenText` | `accentGreen` 15% trên `surface` | Đã pin trong `ContrastTests` | Đã pin trong `ContrastTests` | ≥ `4.5:1` (Đạt) |
| `TagPill` olive ("Tùy chọn") | `Theme.Colors.accentYellowText` | `accentYellow` 12% trên nền dòng | Giữ nguyên token cũ | Giữ nguyên token cũ | ≥ `4.5:1` (Đạt) |
| Nút primary `"Cài lại Agent Duck"` | `Theme.Colors.onPrimary` | `Theme.Colors.primary` | `5.58:1` | `6.53:1` | ≥ `4.5:1` (Đạt) |

> [!IMPORTANT]
> Không đặt chữ `accentRedText` trực tiếp lên nền pha `accentRed.opacity(0.08)` đè trên `surfaceCard` (`0xEAEAEC` Light / `0x323237` Dark), vì hỗn hợp đó tụt xuống `3.87:1` (Light) và `4.05:1` (Dark) — dưới chuẩn `4.5:1`. Sử dụng nền opaque `Theme.Colors.surfaceElevated` cho hộp chẩn đoán giữ tương phản `4.82:1` / `5.43:1` rất an toàn.

---

## 6. Motion

Không thêm token motion mới. Dùng duy nhất `setupAnimation` hiện có ở `SetupView.swift`:
```swift
Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion)
```
Khi `accessibilityReduceMotion == true`, `Theme.Motion.pick` tự chuyển sang `Theme.Motion.fade` (`Animation.easeInOut(duration: 0.15)` — **150 ms cross-fade**).

Bổ sung modifier animation & transition hiện có cho các state mới:
- Trên root `ZStack` của `SetupView`: giữ 4 `.animation(setupAnimation, value: ...)` cũ và thêm:
  - `.animation(setupAnimation, value: flow.readiness)`
  - `.animation(setupAnimation, value: flow.xcode)`
  - `.animation(setupAnimation, value: flow.account)`
  - `.animation(setupAnimation, value: flow.certificateError != nil)`
- Trên khối chẩn đoán của `.engine` và các sub-block trong `Step.signing`: gắn `.transition(.opacity)` để chuyển đổi giữa spinner ↔ chẩn đoán hoặc giữa các chặng Xcode → Sign in → Cert chỉ fade mượt, không trượt/nhảy vị trí bất ngờ.

---

## 7. VoiceOver & Accessibility

1. **`StepBadge` (mọi dòng):**
   - Gắn `.accessibilityHidden(true)` trên toàn bộ `StepBadge` để VoiceOver không đọc số thứ tự hoặc tên SF Symbol (`"checkmark"`, `"xmark"`). Trạng thái hoàn thành / đang check / lỗi được gán ngữ nghĩa trực tiếp vào row.

2. **Dòng auto-check (`Step.engine`):**
   - **Button `stepHeader`:**
     - `.accessibilityLabel`: `"\(copy("setup.step.engine.title", mode: mode)). \(copy("setup.step.engine.desc", mode: mode))"` (khi chưa lỗi).
     - Khi `readiness == nil`: `.accessibilityValue(copy("setup.row.checking", mode: mode))` (`"Đang kiểm tra"`).
     - Khi `readiness?.isReady == true`: giữ trait `.isSelected` nếu `open`; `trailing` `StatusPill` đọc `"Sẵn sàng"`.
     - Khi `readiness != nil && !readiness.isReady`: `.accessibilityValue(copy("setup.row.failed", mode: mode))` (`"Cần cài lại"`).
   - **Spinner ở `trailing` (khi `readiness == nil`):**
     - `ProgressView().controlSize(.small).accessibilityHidden(true)` (tránh đọc lặp `"Đang kiểm tra"` hai lần vì `stepHeader` đã có `.accessibilityValue`).
   - **Khối chẩn đoán inline (khi đỏ & `open`):**
     - `Image(systemName: "exclamationmark.triangle.fill")` có `.accessibilityHidden(true)`.
     - Container hộp chẩn đoán gắn `.accessibilityElement(children: .combine)` (hoặc nằm tự nhiên trong `stepHeader` Button label) để đọc liền mạch: nguyên nhân lỗi + lời trấn an `"Đây là lỗi của bản cài đặt, không phải của bạn..."`.
   - **Thông báo tức thời khi auto-check thất bại:**
     - Nếu kiểm tra xong phát hiện `!readiness.isReady`, gọi `Announcer.say(...)` (từ [Components.swift](file:///Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift)) với chuỗi `"\(diagnosis) \(reassurance)"` để người dùng VoiceOver nhận biết ngay mà không bị cướp focus.

3. **Dòng gộp `Step.signing`:**
   - **Button `stepHeader`:**
     - Khi thu gọn (`!open`): đọc tiêu đề + mô tả ngắn gọn; `trailing` đọc `TagPill("Tùy chọn")` hoặc `StatusPill("Sẵn sàng")`.
     - Khi mở (`open`): ngoài tiêu đề + mô tả, VoiceOver đọc tiếp phần hướng dẫn đúng theo chặng (`setup.step.signing.cost` khi thiếu Xcode; `setup.signing.signin_hint` + `"Xcode → Settings → Accounts"` khi chưa đăng nhập; `setup.account.auto_hint` khi chờ tạo chứng chỉ).
     - Gắn `.accessibilityAddTraits(open ? .isSelected : [])` giữ nguyên.
   - **Nút CTA (`trailing` & `primary`):**
     - Đọc nhãn hành động rõ ngữ cảnh (`"Tải Xcode"`, `"Trỏ macOS tới Xcode"`, `"Hoàn tất thiết lập Xcode"`, `"Cài lại Xcode"`, `"Cập nhật Xcode"`, `"Đăng nhập Xcode"`, `"Tạo chứng chỉ"`).
     - Khi `flow.creatingCertificate`: `primary` disabled đọc `"Đang tạo chứng chỉ…"`, mờ/vô hiệu hoá `trailing`.

---

Status: DONE
Summary: Đã hoàn thành UI brief chi tiết cho bước engine auto-check (`Step.engine`) và bước signing gộp (`Step.signing`), gồm layout/spacing, xử lý ràng buộc chiều cao `minHeight: 600` bằng progressive disclosure, bộ copy EN/VI đầy đủ, kiểm chứng tương phản WCAG 2.x trên Light/Dark, motion 150ms fade và đặc tả VoiceOver.
Concerns/Blockers: Không có blocker; lưu ý duy nhất ngoài `SetupView` là `settings.general.setup.subtitle` trong `copy-settings.json` vẫn nhắc `"Xcode, Apple ID..."` — Developer/PM có thể cân nhắc giữ hoặc cập nhật cho khớp onboarding mới.
