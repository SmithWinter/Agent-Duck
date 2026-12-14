# Designer UI Brief — Wave 14 (v3.0.18: Certificate Xcode Note & Detailed Failure Log UI)

- **Ngày:** 2026-12-14 (`Asia/Saigon`)
- **Vai trò:** Designer (READ-ONLY với mã nguồn, không sửa code/copy/tests, không commit/push)
- **Phạm vi v3.0.18 (2 cải thiện):**
  1. Dialog chứng chỉ giải thích rõ khi máy chưa cài Xcode đầy đủ (đích mở App Store `.installPage`).
  2. Trình bày log và chi tiết lỗi conversion chi tiết hơn (phần UI/UX trên thẻ lỗi và log view; phần thu thập exit code / `stderr` / phase từ engine do Developer thực hiện).
- **Nguyên tắc thiết kế:** Chỉ dùng token có sẵn trong [Theme.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift) và [Tokens.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Tokens.swift), pattern component từ [Components.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Components.swift) và [FeedbackSheet.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift), giữ WCAG AA theo [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift), giữ Reduce Motion (`Theme.Motion.pick`) và VoiceOver, clean-room tuyệt đối.

---

## Nguồn đã đọc & đối chiếu thực tế

- **Vùng chứng chỉ & Xcode:**
  - [CertificateExpiryDialog.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift) — sheet cảnh báo (`openXcodeDestination(xcodeApp:)`, `openXcode()`, `sheetContent`, `Presentation`).
  - [HealthBanner.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift) — `NoticeBanner` (`:5-62`), `HealthBanner` (`:180-248`), `CertificateBanner` (`:253-315` dùng chung `CertificateExpiryDialog.openXcode()` và nhãn `cert.expired.action.renew`).
  - [SettingsView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L137-L148) — nơi gắn sheet `CertificateExpiryDialog` và [SettingsView.swift:282-285](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L282-L285) nơi hiện `CertificateBanner`.
  - [App.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift#L487-L545) — `SigningWarningAlert` tham chiếu cách kiểm tra `ToolchainProbe.shared.snapshot()` + `installedXcodeApp()`.
  - [ToolchainProbe.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ToolchainProbe.swift#L76-L88) & [CLIRunner.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/CLIRunner.swift#L254-L259) — `installedXcodeApp()` chạy off-main qua `ProcessSupervisor.offPool`.
  - [ConverterViewModel+Xcode.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Xcode.swift) — `xcodeMessage(for:)`, `openXcodeInstall()`, `applyXcodeFix` (`appendLog("✗ " + trimmed)` và gắn `"Xcode said: "` vào `failureSummary`).
  - [CertificateExpiryStatusTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/CertificateExpiryStatusTests.swift#L56-L63) — test cho `openXcodeDestination(xcodeApp:)`.
- **Vùng log & thẻ lỗi conversion:**
  - [ConverterViewModel.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift) — `logLines`, `failureSummary`, `lastReachedTrackPhase`, `finishRun(_:)` (`:870-892`), `finishUserPhase(code:failure:timedOut:)` (`:909-951`).
  - [ConverterViewModel+Logging.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel+Logging.swift) — `appendLog`, `publishLog`, `beginLogAttempt`, `copyLog`.
  - [ConversionPipeline.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift) — `FailureReason` (`:38-43`), `Exit` (`:63-77`), `receive` (`:184-278`), `failureText(for:)` (`:312-319` hiện bỏ qua `reason.detail` và `reason.raw` khi code có trong `knownCodes`).
  - [ConversionLog.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionLog.swift) & [LogRingBuffer.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/LogRingBuffer.swift) — ring buffer 5.000 dòng theo từng attempt (`$ attempt`).
  - [NativeEngine.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/NativeEngine.swift#L113-L131) & [ProcessSupervisor.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/ProcessSupervisor.swift#L107-L120) — `NativeEngine` bỏ qua tham số `stream` (`{ _, line in ... }`), gộp stdout/stderr vào cùng `onLine`.
  - [EngineEvent.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/EngineEvent.swift#L74-L80) — `Failure(code, message, detail, fix, blocking)`.
  - [UserModeView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L325-L653) — `dropCard` (`cardPicks` bọc nền `Button { reselect() }` ở `:337-346` và `:391-393`), `cardBody` (`ViewThatFits` + `ScrollView` ở `:404-416`), `ctaBlock` (`:512-653`).
  - [MainCards.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L378-L452) — `FailedCard(vm:showingDetails:)`, hiện chỉ có icon + tem đỏ + headline + summary (`.lineLimit(4)`) + `LogExcerpt`.
  - [PhaseStepper.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/PhaseStepper.swift#L19-L28) & [ConvertPhase.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConvertPhase.swift#L4-L32) — 6 phase trên track (`extracting`, `reading`, `staging`, `packaging`, `building`, `installing`).
  - [LogExcerpt.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/LogExcerpt.swift) — hiện chỉ lấy 20 dòng cuối (`lineCount = 20`), `maxHeight: 140`, chưa có header lỗi, chưa tô màu dòng, chưa có viền `hairline`.
  - [TerminalLogView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift) — `TerminalReveal` và `lineRow` (đã có mono, `textSelection(.enabled)`, viền `hairline`; hiện mới tô màu mỗi tiền tố `$`).
  - [ConversionQueueView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift#L166-L183) — `logPopover` cũng dùng `LogExcerpt(lines: LogExcerpt.tail(of: item.log))`.
  - [AdvancedConversionSettings.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Advanced/AdvancedConversionSettings.swift#L72-L80) — `DebugLog.isAvailable = false` (tắt cho native engine).
  - [DiagnosticsExport.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/DiagnosticsExport.swift) & [ReportExcerpt.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/ReportExcerpt.swift) — `ReportExcerpt` giữ head 5 + dòng tín hiệu lỗi + tail 40 (tối đa 300 dòng).
  - [FeedbackSheet.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift#L100-L116) — pattern `DisclosureGroup` chuẩn của app.
  - [ContrastTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L339-L470) — pin AA trên `NoticeBanner` (`ink`/`body` đạt, `mute` trượt) và cấm `ash`/`accentYellow` làm foreground.
  - [Copy.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Copy.swift) & các file JSON trong `Resources/Localization/copy/` (hiện **597 keys** qua `python3 -I scripts/gen-copy.py --check`).

---

## Nhiệm vụ 1 — Dialog chứng chỉ biết máy không có Xcode

### 1. Cách biết trạng thái Xcode lúc render & chống nhấp nháy

- **State trên `CertificateExpiryDialog`:**
  - Thêm thuộc tính kiểm tra có thể inject để viết unit test không chạm Spotlight thật:
    ```swift
    var checkXcode: () async -> URL? = { await ToolchainProbe.shared.installedXcodeApp() }
    ```
    *(Giữ giá trị mặc định để caller tại [SettingsView.swift:138](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift#L138) không bắt buộc sửa chữ ký nếu không cần.)*
  - Thêm `@State private var destination: Destination? = nil` (`nil` = đang tra / chưa biết, `.app(URL)` = có Xcode đầy đủ, `.installPage` = không có Xcode đầy đủ).
  - Bổ sung helper thuần để unit test:
    ```swift
    static func showsInstallGuidance(for destination: Destination?) -> Bool {
        destination == .installPage
    }
    ```
- **Kích hoạt & cập nhật:**
  - Dùng `.task { await refreshDestination() }` trên `sheetContent` (tự huỷ nếu user đóng sheet sớm, sạch hơn `onAppear { Task { ... } }`).
  - Lắng nghe `.onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await refreshDestination() } }` để nếu user bấm Renew → mở App Store → cài Xcode xong quay lại app khi dialog/Settings đang mở, dòng giải thích tự biến mất.
  - Hàm `refreshDestination()` gọi `let app = await checkXcode()`, bảo vệ `guard !Task.isCancelled else { return }`, rồi cập nhật `destination = Self.openXcodeDestination(xcodeApp: app)`.
- **Chống nhấp nháy (anti-flicker) khi `destination == nil`:**
  - **Không** hiện spinner, **không** hiện khung placeholder giữ chỗ, và **không** hiện dòng giải thích khi `destination == nil`. Mặc định coi như máy đã có Xcode cho tới khi `checkXcode()` trả về `nil` (`.installPage`).
  - Lý do: Phần lớn user từng tạo được Apple Development certificate đều đang có Xcode trên máy; khi `destination` từ `nil` → `.app(...)`, layout **đứng yên hoàn toàn 0pt dịch chuyển**. Chỉ trên máy chỉ có Command Line Tools / đã xoá Xcode (`destination == .installPage`), dòng giải thích mới chèn vào mượt bằng:
    ```swift
    .animation(Theme.Motion.pick(Theme.Motion.gentle, reduceMotion: reduceMotion), value: destination)
    ```
    và `.transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4)))`.
- **Nhãn nút CTA:** Giữ nguyên key `cert.expired.action.renew` (`"Renew"` / `"Gia hạn"`, agent: `"Renew the Certificate"` / `"Gia hạn chứng chỉ"`). Không đổi nhãn nút động khi `destination` phân giải xong để tránh chữ trên nút nhảy ngang sau khi sheet đã mở, đúng tinh thần mô tả: dòng giải thích nói rõ *tại sao* bấm nút Renew sẽ mở App Store để lấy Xcode.

### 2. Vị trí, bố cục & token trong `CertificateExpiryDialog`

Hiện tại `sheetContent` ([CertificateExpiryDialog.swift:64-121](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift#L64-L121)) gồm 4 khối trong `VStack(spacing: Theme.Space.lg)` (rộng `460`, padding `Theme.Space.xl`, nền `Theme.Colors.canvas`):
1. Badge icon `52×52`
2. `VStack(spacing: Theme.Space.sm)`: `shown.headline` + `shown.detail`
3. Hộp đường dẫn `cert.expiry.path` (`Theme.Font.mono()`, nền `Theme.Colors.surface`, viền `Theme.Colors.hairline`)
4. Hàng nút `Later` | `Renew`

**Thiết kế mới:**
- **Giữ nguyên** `shown.headline` và `shown.detail` (không thay thế `shown.detail`, vì ở trạng thái `.expired`, `detail` đang giải thích hậu quả Safari tắt extension ad-hoc khi thoát).
- **Chèn dòng giải thích mới thành phần tử riêng ngay bên dưới hộp đường dẫn `cert.expiry.path` và ngay phía trên hàng nút CTA** (gộp cùng hàng nút trong một `VStack(spacing: Theme.Space.md)` hoặc tách riêng trong `VStack(spacing: Theme.Space.lg)` ngoài — đặt trong `VStack(spacing: Theme.Space.md)` ngay trên `HStack` nút giúp khoảng cách từ dòng giải thích tới nút `Renew` gần hơn khoảng cách từ hộp path, tạo liên kết thị giác trực tiếp tới hành động `Renew` sắp thực hiện):
  ```swift
  if Self.showsInstallGuidance(for: destination) {
      Text(verbatim: copy("cert.expiry.needs_xcode", mode: mode))
          .font(Theme.Font.caption())
          .foregroundStyle(Theme.Colors.body)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4)))
  }
  ```
- **Tại sao chọn style này:**
  - Không thêm hộp viền thứ ba (tránh nặng nề cho sheet `460pt` vốn đã có tile icon + hộp mono + 2 nút).
  - Dùng `Theme.Font.caption()` (12pt, khớp mật độ phụ chú ở `DeliveredCard` và `CertificateBanner`) + `Theme.Colors.body` (độ tương phản trên `Theme.Colors.canvas` rất cao, khác hẳn `mute` của `detail` phía trên để người dùng không lướt qua).
  - Không chạm vào `VStack` của `headline + detail` đang có `.animation(..., value: shown.headline)` ở [CertificateExpiryDialog.swift:94](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift#L94).

### 3. Chuỗi copy mới (4 biến thể đầy đủ)

Đặt trong **`Resources/Localization/copy/copy-settings.json`** ngay sau `cert.expiry.path`:

| Key | Mode | English (`en`) | Tiếng Việt (`vi`) |
|---|---|---|---|
| `cert.expiry.needs_xcode` | `standard` | `"Renewing a certificate requires the full Xcode app. Renew opens Xcode on the App Store so you can install it first."` | `"Gia hạn chứng chỉ cần bản Xcode đầy đủ. Nhấn Gia hạn sẽ mở trang Xcode trên App Store để bạn cài đặt trước."` |
| `cert.expiry.needs_xcode` | `agent` | `"Renewing your papers needs the full Xcode crate on station. Hit Renew the Certificate and I'll open its App Store page so you can pull it in first."` | `"Gia hạn giấy tờ cần có đủ thùng Xcode tại trạm. Nhấn Gia hạn chứng chỉ để mình mở trang App Store lấy về trước nhé."` |

*(Độ dài tương đương `cert.expiry.description_expired` — chỉ ~2 dòng trong chiều rộng nội dung `412pt` của sheet.)*

### 4. Banner trong Settings (`CertificateBanner` ở `HealthBanner.swift`)

- **Có cần thêm dòng tương tự không?** **Có.**
  Lý do: Khi user bấm `Remind Me Later` (hoặc đang trong 24h snooze), sheet ẩn đi và nhường chỗ cho `CertificateBanner` ở đầu Settings → General ([HealthBanner.swift:282-314](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/HealthBanner.swift#L282-L314)). Nút của banner cũng có nhãn `cert.expired.action.renew` và gọi thẳng `CertificateExpiryDialog.openXcode()`. Nếu banner không nói gì, user bấm nút ở banner vẫn gặp đúng tình huống nhảy ra App Store không báo trước.
- **Cách trình bày trong `CertificateBanner`:**
  - Dùng lại cùng cơ chế `@State private var destination: CertificateExpiryDialog.Destination? = nil` + `.task` + `.onReceive(didBecomeActiveNotification)` (có thể truyền `checkXcode` mặc định vào `CertificateBanner` nếu cần test).
  - Trong nhánh `case .expiring` và `case .expired`, thêm ngay dưới `Text(verbatim: copy("cert.expiry.description*", mode: mode))` bên trong `VStack(alignment: .leading, spacing: Theme.Space.xs)` (bao lại các `Text` trong `detail`):
    ```swift
    if CertificateExpiryDialog.showsInstallGuidance(for: destination) {
        Text(verbatim: copy("cert.expiry.needs_xcode", mode: mode))
            .font(Theme.Font.caption())
            .foregroundStyle(Theme.Colors.body)
            .fixedSize(horizontal: false, vertical: true)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -4)))
    }
    ```
  - **Ràng buộc contrast bắt buộc (`ContrastTests`):** Bên trong `NoticeBanner` (`accentYellowText@0.12` hoặc `accentRed@0.12`), chữ chi tiết **bắt buộc dùng `Theme.Colors.body`** (tuyệt đối không dùng `Theme.Colors.mute` vì đã bị pin trượt WCAG AA ở [ContrastTests.swift:339-353](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift#L339-L353)).

### 5. Accessibility (`CertificateExpiryDialog` & `CertificateBanner`)

- **Không gọi `Announcer.say(...)`** cho dòng mới ở cả dialog lẫn banner:
  - `CertificateExpiryDialog` là `.sheet` modal; VoiceOver tự chuyển focus vào sheet khi mở và đọc tuần tự `headline` → `detail` → `path` → `needs_xcode` → buttons. Gọi `Announcer.say` khi lookup async xong (~100ms sau) sẽ cắt ngang VoiceOver đang đọc tiêu đề sheet.
  - `CertificateBanner` là banner tĩnh đầu trang Settings, không phát thông báo chen ngang.
- Không gắn `.accessibilityHidden` lên dòng mới; giữ `.fixedSize(horizontal: false, vertical: true)` để Dynamic Type / font lớn không cắt mất chữ.

---

## Nhiệm vụ 2 — Trình bày log lỗi conversion chi tiết

### 1. Hiện trạng đọc từ nguồn & khoảng trống cần lấp

1. **Thông tin bị rớt trước khi lên UI:**
   - [ConversionPipeline.swift:312-319](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift#L312-L319): khi `FailureReason` khớp `knownCodes` (ví dụ `BUILD_FAILED`, `PACKAGER_NO_OUTPUT`), `failureText(for:)` chỉ ghép `T(causeKey) + T(fixKey)` và **bỏ qua `reason.detail` lẫn `reason.raw`**.
   - [ConverterViewModel.swift:870-951](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift#L870-L951): `lastReachedTrackPhase` có lưu bước cuối đạt được, nhưng `exit.code` không được giữ thành `@Published` property để UI đọc (dòng `"✗ Exit \(exit.code)."` cũng chỉ được `appendLog` *sau* `publishLog()`).
   - [NativeEngine.swift:121](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/NativeEngine.swift#L121): `onLine: { _, line in ... }` hiện bỏ qua `stream` (`stdout` vs `stderr`).
2. **Thẻ lỗi (`FailedCard` ở [MainCards.swift:378-452](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L378-L452)):**
   - Hiện chỉ hiển thị: icon + tem đỏ + `headline` + `summary` (`Theme.Font.caption()`, `Theme.Colors.mute`, cắt cứng ở `.lineLimit(4)`), và khi bấm `Show Details` bên dưới mới hiện `LogExcerpt`.
   - **Thiếu:** (a) không nói rõ quá trình dừng ở **phase nào** và **exit code** bao nhiêu; (b) không có **khối chi tiết kỹ thuật** (`detail` của engine / dòng `error:` / `stderr` cuối) cho người dùng muốn tự chẩn đoán nhanh mà không phải cuộn log 5.000 dòng; (c) không có nút copy riêng cho đoạn lỗi.
3. **Khung xem log (`LogExcerpt` ở [LogExcerpt.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/LogExcerpt.swift) & `TerminalLogView` ở [TerminalLogView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift)):**
   - `LogExcerpt` hiện chỉ lấy `lineCount = 20` dòng cuối, render cả khối bằng một `Text` phẳng màu `Theme.Colors.body`, không có dòng tổng kết lỗi ở trên, không viền `hairline`, không tô màu phân biệt `✗`/`stderr`/`warning`/`$`.
   - `TerminalLogView.lineRow` mới tô màu tiền tố `$` (`Theme.Colors.primary`), chưa phân biệt dòng lỗi/cảnh báo.
4. **Ràng buộc tương tác cần tránh khi sửa:**
   - [UserModeView.swift:337-346, 391-393](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L337-L346): `cardPicks` đặt một `Button { reselect() }` phủ nền phía sau `FailedCard`. Nếu đặt control tương tác (`DisclosureGroup`, nút Copy) bên trong `FailedCard`, vùng nền ngoài control vẫn có thể kích hoạt `NSOpenPanel` nếu user click trượt 1–2pt.
   - [UserModeView.swift:404-416](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L404-L416): `cardBody` đã bọc `FailedCard` trong `ViewThatFits { cardContent; ScrollView { cardContent } }`. Do đó, **không đặt một `ScrollView` thứ hai** bên trong `DisclosureGroup` của `FailedCard` (tránh lỗi nested `ScrollView` nuốt cuộn giống ghi chú ở [FeedbackSheet.swift:79-81](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift#L79-L81) và [MainCards.swift:133-141](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L133-L141)).

---

### 2. Thiết kế phần trình bày cho Thẻ lỗi (`FailedCard`)

Đề xuất cấu trúc **3 tầng (Progressive Disclosure)** trong `FailedCard`, giữ chiều cao nghỉ `dropCardFloor` (`230pt` standard / `180pt` agent) gọn gàng như cũ và mở rộng tối đa tới `dropCardMaxHeight` (`520pt`):

```text
┌─────────────────────────────────────────────────────────┐
│                    [!]  (icon 28pt)         (tem đỏ)    │
│                Conversion Failed                        │
│        Stopped at Build & Sign · Exit 65      ← (1) MỚI │
│   Xcode could not build the extension. Open             │
│   the details to see Xcode's error, then try again.     │
│                                                         │
│  ▸ Technical details                          ← (2) MỚI │
│    (khi mở: hộp surfaceElevated + mono + [Copy Error])  │
│                                                         │
│  (khi bật Show Details ở ctaBlock:)                     │
│  ┌─ Stopped at Build & Sign · Exit 65 ── [Copy Error] ┐ │
│  │ $ vibeduck-engine …                                │ │
│  │ [stderr] error: No signing certificate…            │ │
│  └────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────┘
```

Chi tiết từng phần mới trên `FailedCard` (chỉ hiển thị khi **lỗi conversion thật**: `!vm.needsXcode && vm.compatibility == nil`):

1. **Dòng metadata ngữ cảnh dừng (ngay dưới `headline`, trên `summary`):**
   - Hiển thị nếu có ít nhất `vm.lastReachedTrackPhase != nil` hoặc `vm.lastFailureExitCode != nil` (thuộc tính Developer thêm từ `Exit.code`, nil khi timeout hoặc lỗi pre-launch chưa chạy process; nếu `timedOut` thì chỉ hiện phase nếu có).
   - Chuỗi dùng các key mới bên dưới:
     - Có cả phase và exit code: `main.failed.meta.phase_exit` (vd: `"Stopped at Build & Sign · Exit 65"`)
     - Chỉ có exit code (lỗi ở `.checking`/trước track): `main.failed.meta.exit_only` (vd: `"Exit 1"`)
     - Chỉ có phase (timeout hoặc sự cố không có exit code riêng): `main.failed.meta.phase_only` (vd: `"Stopped at Build & Sign"`)
   - Token: `Theme.Font.caption()`, `Theme.Colors.mute`, `.monospacedDigit()`, `.lineLimit(1)`, `.truncationMode(.middle)`, `.multilineTextAlignment(.center)`.
2. **Hộp `Technical details` thu gọn (ngay dưới `summary`, mặc định đóng `@State private var showsTechnicalDetail = false`):**
   - Điều kiện hiện: `!vm.needsXcode`, và `vm.failureTechnicalDetail` khác nil/rỗng (Developer tổng hợp từ `FailureReason.detail` / dòng `error:` hoặc đuôi `stderr` thực tế; `ConverterViewModel+Xcode` có thể điền phần detail `"Xcode said: …"` vào đây thay vì nhồi dài vào `summary` nếu phù hợp, hoặc giữ nguyên luồng Xcode).
   - Pattern: dùng **`DisclosureGroup(isExpanded: $showsTechnicalDetail)`** giống hệt [FeedbackSheet.swift:100-116](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift#L100-L116), animate với `Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion)`.
   - **Label của `DisclosureGroup`:** `CopyText("main.failed.technical_details")` (`Theme.Font.caption()`, `Theme.Colors.body`), căn trái toàn chiều rộng card.
   - **Nội dung khi mở:** Một container nền `Theme.Colors.surfaceElevated`, bo góc `Theme.Radius.sm`, viền `Theme.Colors.hairline` (`1pt`), padding `Theme.Space.sm`:
     - Hàng header nhỏ phía trên đoạn mono: `Spacer(minLength: 0)` + nút Copy riêng cho đoạn lỗi (`Button` nhãn `main.failed.copy_error` / `main.failed.copied_error`, icon `doc.on.doc` / `checkmark`, `.font(Theme.Font.caption())`, `.foregroundStyle(Theme.Colors.primaryText)`, `.buttonStyle(.plain)` + `.contentShape(Rectangle())`, reset state sau 2 giây).
     - Đoạn text kỹ thuật bên dưới: `Text(verbatim: detail)` dùng `Theme.Font.mono()`, `Theme.Colors.body`, `.textSelection(.enabled)`, `.frame(maxWidth: .infinity, alignment: .leading)`, `.multilineTextAlignment(.leading)`, `.fixedSize(horizontal: false, vertical: true)`.
     - **Không lồng `ScrollView` ở đây** để toàn bộ `FailedCard` cuộn tự nhiên qua `ViewThatFits` + `ScrollView` của `UserModeView.cardBody`. (Developer giới hạn độ dài chuỗi `failureTechnicalDetail` ở tầng model khoảng ~15–20 dòng / ~1.200 ký tự để giữ khối gọn, bản đầy đủ hơn vẫn nằm trong `LogExcerpt` và `Copy Log`.)
3. **Xử lý tương tác `cardPicks` trên `.failed` ([UserModeView.swift:391-393](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L391-L393)):**
   - Khi đang mở chi tiết trên thẻ lỗi (`showingFailureDetails || showsTechnicalDetail`), **tắt `cardPicks`** (`cardPicks` trả về `false`) để thao tác bôi đen text (`.textSelection(.enabled)`), click mở/đóng `DisclosureGroup`, hoặc click nút `Copy Error` không bao giờ bấm nhầm vào nền `reselect()` mở hộp thoại chọn file làm mất thẻ lỗi. Khi cả hai fold đang đóng, `cardPicks` vẫn giữ nguyên như hiện tại. (Nếu giữ `@State private var showsTechnicalDetail` ở `UserModeView` bên cạnh `showingFailureDetails` hoặc truyền binding vào `FailedCard`, `cardPicks` kiểm tra được cả hai và tự reset khi đổi `vm.phase` ở [UserModeView.swift:100-103](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L100-L103).)

---

### 3. Cấu trúc Log View khi lỗi (`LogExcerpt` & `TerminalLogView`)

#### A. Cấu trúc `LogExcerpt` ([Sources/Features/Shared/LogExcerpt.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/LogExcerpt.swift))

`LogExcerpt` hiện được dùng chung ở hai nơi: `FailedCard` ([MainCards.swift:408](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift#L408)) và `ConversionQueueView.logPopover` ([ConversionQueueView.swift:174](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/BatchConvert/ConversionQueueView.swift#L174)). Thiết kế thêm tham số tuỳ chọn có mặc định để không phá caller cũ:

```swift
struct LogExcerpt: View {
    let lines: [String]
    /// Dòng lỗi tổng cố định ở đầu hộp (vd: "Stopped at Build & Sign · Exit 65" hoặc tóm tắt lỗi).
    var headerSummary: String? = nil
    /// Nội dung copy riêng khi bấm nút Copy Error trên header; nil = ẩn nút.
    var copyErrorText: String? = nil
```

1. **Vị trí dòng lỗi tổng:**
   - Đặt làm **sticky header strip ở trên cùng của hộp log** (ngoài `ScrollView`, không bị cuộn mất khi user kéo xem dòng dưới).
   - Nền header: `Theme.Colors.surface` phủ `Theme.Colors.accentRed.opacity(0.10)` (tương tự cơ chế nền đục của `StatusPill` để đảm bảo tương phản >= 4.5:1 AA cả Light/Dark: `accentRedText` trên nền này đạt > 5.0:1). Ngăn cách với vùng log bên dưới bằng `Divider()` (`Theme.Colors.hairline`).
   - Nội dung header (`HStack(spacing: Theme.Space.sm)`, padding `.horizontal = Theme.Space.sm`, `.vertical = Theme.Space.xs`):
     - Trái: `Image(systemName: "xmark.circle.fill")` (`Theme.Colors.accentRedText`, 12pt) + `Text(verbatim: headerSummary)` (`Theme.Font.captionStrong()`, `Theme.Colors.accentRedText`, `.lineLimit(1)`, `.truncationMode(.tail)`).
     - Phải (nếu `copyErrorText != nil`): nút Copy riêng đoạn lỗi (`main.failed.copy_error` / `main.failed.copied_error`, `.font(Theme.Font.caption())`, `.foregroundStyle(Theme.Colors.primaryText)`, `.buttonStyle(.plain)`).
2. **Đoạn `stderr` & các dòng log bên dưới:**
   - **Giữ nguyên format mono** cho mọi dòng: `Theme.Font.mono()`, căn trái (`.frame(maxWidth: .infinity, alignment: .leading)`), `.multilineTextAlignment(.leading)`, `.textSelection(.enabled)`, `.fixedSize(horizontal: false, vertical: true)` để dòng dài tự xuống dòng theo mép hộp chứ không bị cắt cụt bên phải và giữ nguyên khoảng trắng đầu dòng (indentation) của compiler/xcodebuild stderr.
   - Render từng dòng bằng `LazyVStack(alignment: .leading, spacing: Theme.Space.xxs)` (thay vì gộp một `Text` duy nhất) để tô màu ngữ nghĩa chuẩn token (bảo toàn 100% luật `ContrastTests` — không dùng `ash`/`accentYellow` mà chỉ dùng `...Text`):
     - Tiền tố `"$ "` → `Theme.Colors.primaryText`
     - Tiền tố `"✗"` hoặc `"[stderr]"` hoặc dòng bắt đầu bằng `"error:"` / `"fatal:"` (không phân biệt hoa thường) → `Theme.Colors.accentRedText`
     - Tiền tố `"⚠︎"` hoặc `"warning"` (không phân biệt hoa thường) → `Theme.Colors.accentYellowText`
     - Các dòng còn lại → `Theme.Colors.body`
   - **Số dòng & chiều cao:**
     - Tăng `LogExcerpt.lineCount` (giữ nguyên tên hằng `lineCount` để không phá kiểm tra trong [report-format.md:579](/Users/merlindumbledore/Projects/Vibeduck/docs/specs/report-format.md#L579)) từ `20` lên `150` (hoặc chọn dòng bằng `ReportExcerpt.keyLines` trong model rồi truyền vào `LogExcerpt`, để lỗi ở giữa không bị rớt ngoài 20 dòng cuối).
     - Vùng `ScrollView` có `frame(maxHeight: 180)` (hoặc `160`), toàn hộp nền `Theme.Colors.surfaceElevated`, bo góc `Theme.Radius.sm`, **bổ sung viền** `RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous).strokeBorder(Theme.Colors.hairline, lineWidth: 1)` đồng nhất với `TerminalLogView` và `FeedbackSheet`.
   - **Lưu ý nested ScrollView trên `FailedCard`:** Khi `showingFailureDetails == true`, `LogExcerpt` tự có `ScrollView` riêng (`maxHeight: 180`). `UserModeView.cardBody` chỉ bật `ScrollView` ngoài khi tổng chiều cao vượt `dropCardMaxHeight` (`520pt`). Vì `FailedCard` thường chỉ cao ~`360–440pt` khi mở `LogExcerpt`, ở kích thước bình thường sẽ chỉ có duy nhất `ScrollView` của `LogExcerpt` hoạt động.

#### B. Đồng bộ `TerminalLogView` ([Sources/Features/Shared/TerminalLogView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift))

- Hiện `TerminalLogView.lineRow(_:)` (`:128-133`) mới tô màu `line.hasPrefix("$") ? Theme.Colors.primary : Theme.Colors.body`.
- Đề xuất dùng chung helper tô màu dòng (`LogLineStyle.color(for line: String) -> Color`) giữa `LogExcerpt` và `TerminalLogView`:
  - `"$"` → `Theme.Colors.primaryText` (thay cho `primary` để đồng bộ độ tương phản trên `surfaceElevated`)
  - `"✗"` / `"[stderr]"` / `"error:"` / `"fatal:"` → `Theme.Colors.accentRedText`
  - `"⚠︎"` / `"warning"` → `Theme.Colors.accentYellowText`
  - Mặc định → `Theme.Colors.body`
- Không đổi cấu trúc `TerminalReveal` (vẫn `window = 300`, `linesPerTick = 4`, `followsTheEnd`, Reduce Motion hiện ngay toàn bộ và cursor đứng yên).

#### C. Nút Copy riêng cho đoạn lỗi vs nút `Copy Log` hiện có

- **Nút mới (`Copy Error` / `Chép đoạn lỗi`):** Đặt trên header của hộp `Technical details` (trong `FailedCard`) và/hoặc header của `LogExcerpt`. Nội dung copy gồm: tên extension (nếu có) + dòng metadata (`Stopped at … · Exit …`) + `failureSummary` + `failureTechnicalDetail` (đã giữ nguyên định dạng mono/stderr, có thể tách thành helper thuần để unit test).
- **Nút hiện có (`Copy Log` / `Sao chép nhật ký` ở `UserModeView.ctaBlock` và `ConversionQueueView.logPopover`):** Giữ nguyên vị trí và chức năng copy toàn bộ `vm.logLines` của lần chạy.

---

### 4. Bảng copy mới đề xuất (4 biến thể đầy đủ)

Tất cả đặt trong **`Resources/Localization/copy/copy-main.json`** (không emoji, clean-room, đúng format specifier):

| Key (`copy-main.json`) | Mode | English (`en`) | Tiếng Việt (`vi`) | Ghi chú |
|---|---|---|---|---|
| `main.failed.meta.phase_exit` | `standard` | `"Stopped at %@ · Exit %d"` | `"Dừng ở bước %@ · Mã thoát %d"` | Args: `[phaseLabel, exitCode]` |
| `main.failed.meta.phase_exit` | `agent` | `"Stalled at %@ · Exit %d"` | `"Khựng ở chặng %@ · Mã thoát %d"` | Args: `[phaseLabel, exitCode]` |
| `main.failed.meta.exit_only` | `standard` | `"Exit %d"` | `"Mã thoát %d"` | Args: `[exitCode]` |
| `main.failed.meta.exit_only` | `agent` | `"Exit %d"` | `"Mã thoát %d"` | Args: `[exitCode]` |
| `main.failed.meta.phase_only` | `standard` | `"Stopped at %@"` | `"Dừng ở bước %@"` | Args: `[phaseLabel]` |
| `main.failed.meta.phase_only` | `agent` | `"Stalled at %@"` | `"Khựng ở chặng %@"` | Args: `[phaseLabel]` |
| `main.failed.phase.extracting` | `standard` | `"Extract"` | `"Giải nén"` | Khớp `ConvertPhase.extracting` |
| `main.failed.phase.extracting` | `agent` | `"Unpack"` | `"Mở kiện"` | |
| `main.failed.phase.reading` | `standard` | `"Read Manifest"` | `"Đọc manifest"` | Khớp `ConvertPhase.reading` |
| `main.failed.phase.reading` | `agent` | `"Shipping Manifest"` | `"Kiểm kê"` | |
| `main.failed.phase.staging` | `standard` | `"Adapt for Safari"` | `"Điều chỉnh Safari"` | Khớp `ConvertPhase.staging` |
| `main.failed.phase.staging` | `agent` | `"Repack"` | `"Đóng gói lại"` | |
| `main.failed.phase.packaging` | `standard` | `"Create Safari Project"` | `"Tạo dự án Safari"` | Khớp `ConvertPhase.packaging` |
| `main.failed.phase.packaging` | `agent` | `"Safari Papers"` | `"Giấy tờ Safari"` | |
| `main.failed.phase.building` | `standard` | `"Build & Sign"` | `"Build & ký"` | Khớp `ConvertPhase.building` |
| `main.failed.phase.building` | `agent` | `"Assemble & Stamp"` | `"Lắp thùng & đóng dấu"` | |
| `main.failed.phase.installing` | `standard` | `"Install into Safari"` | `"Cài vào Safari"` | Khớp `ConvertPhase.installing` |
| `main.failed.phase.installing` | `agent` | `"Safari Crossing"` | `"Vượt biên Safari"` | |
| `main.failed.technical_details` | `standard` | `"Technical details"` | `"Chi tiết kỹ thuật"` | Nhãn `DisclosureGroup` |
| `main.failed.technical_details` | `agent` | `"Technical details"` | `"Chi tiết kỹ thuật"` | Giữ rõ nghĩa khi xử lý lỗi |
| `main.failed.copy_error` | `standard` | `"Copy Error"` | `"Chép đoạn lỗi"` | Nút copy riêng đoạn lỗi |
| `main.failed.copy_error` | `agent` | `"Copy Error"` | `"Chép đoạn lỗi"` | |
| `main.failed.copied_error` | `standard` | `"Error Copied"` | `"Đã chép lỗi"` | Trạng thái 2s sau click |
| `main.failed.copied_error` | `agent` | `"Error Copied"` | `"Đã chép lỗi"` | |

*(Lưu ý: không tái sử dụng `progress.phase.*.title` hoặc `main.phases.*` vì chúng đều ở thì tiếp diễn `"Extracting…"` / `"Đang giải nén…"`, ghép sau `"Stopped at"` / `"Dừng ở bước"` sẽ sai ngữ pháp.)*

---

## Thứ tự ưu tiên triển khai & Kiểm chứng cho Developer / Tester

### Thứ tự ưu tiên đề xuất

1. **P0 — Dữ liệu lỗi từ pipeline/engine (nền cho Task 2):**
   - Bắn và giữ riêng `stderr` (gắn tiền tố `[stderr]` hoặc đánh dấu dòng) + giữ `lastFailureExitCode` + giữ `failureTechnicalDetail` (`FailureReason.detail` / `raw` / đuôi `stderr` không bị `knownCodes` nuốt mất) + đảm bảo `"✗ Exit <code>."` ghi vào log trước `publishLog()` khi thất bại.
2. **P0 — Nhiệm vụ 1 (`CertificateExpiryDialog` & `CertificateBanner`):**
   - Thêm `cert.expiry.needs_xcode` vào `copy-settings.json`.
   - Thêm `@State destination` + `.task` + `didBecomeActive` + anti-flicker + dòng giải thích vào `CertificateExpiryDialog.swift` và `CertificateBanner` trong `HealthBanner.swift`.
3. **P1 — Nhiệm vụ 2 (UI thẻ lỗi & log view):**
   - Thêm các key `main.failed.*` vào `copy-main.json`.
   - Cập nhật `FailedCard` (dòng metadata + `DisclosureGroup` `Technical details` + nút `Copy Error`) và guard `cardPicks` trong `UserModeView.swift`.
   - Nâng cấp `LogExcerpt` (sticky error header + nút `Copy Error` tuỳ chọn + tô màu dòng chuẩn token + viền `hairline` + tăng `lineCount`) và đồng bộ `LogLineStyle` cho `TerminalLogView.lineRow`.
4. **P2 — Đồng bộ copy, tests & docs:**
   - Chạy `python3 -I scripts/gen-copy.py` (tổng key từ **597** lên **610** keys) và `python3 -I scripts/gen-copy.py --check`.
   - Chạy `bash scripts/test-localization-literals.sh`.
   - Bổ sung unit test cho `CertificateExpiryDialog.showsInstallGuidance(for:)`, `FailedCard`/copy-error helper, `LogExcerpt` line color/tail, và kiểm tra `ContrastTests` nếu thêm cặp tint trên header `LogExcerpt` (`accentRed@0.10` phủ `surface` với `accentRedText`).
   - Cập nhật neo dòng tài liệu bị ảnh hưởng nếu cần: `docs/features/health.md`, `docs/features/main.md`, `docs/features/shared.md`, `docs/specs/report-format.md`.
   - Gate cuối: `bash scripts/test.sh` (và `bash scripts/batch-test.sh` nếu thay đổi đụng đầu ra conversion theo C11).
