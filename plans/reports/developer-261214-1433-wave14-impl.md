# Developer — wave 14: certificate Xcode note + detailed failure log

- Ngày: 2026-12-14, 14:33 (Asia/Saigon)
- Work context: `/Users/merlindumbledore/Projects/Vibeduck`, branch `main`, base `95285122`
- Brief gốc: `plans/reports/designer-261214-1422-wave14-brief.md`
- Vai trò: Developer. Commit local, **không** push, không tag, không PR.

## Kết quả

Cả hai nhiệm vụ của wave 14 đã xong đúng brief. Full gate `bash scripts/test.sh` xanh:
**1198 test, 0 failure**, 610 key copy (`gen-copy --check`), localization literals `ok`,
docs anchors `ok (635 neo trong 50 docs, 2 warning lịch sử có từ trước)`, `all green`.
Cây sạch sau gate, chỉ còn hai report untracked của Designer (không đụng).

Commit local (conventional, không trailer):

```
c2eca23c feat(certificate): explain the App Store detour when Xcode is missing
8632e2b0 feat(failure-card): keep the failed run's exit code, phase and stderr
e74668d3 feat(copy): add the failure context and Xcode install lines
```

## FINDINGS

### Nhiệm vụ 1 — chứng chỉ biết máy thiếu Xcode

- `CertificateExpiryDialog` thêm `checkXcode` injectable (mặc định `ToolchainProbe.shared.installedXcodeApp()`),
  `@State destination` nil/`.app`/`.installPage`, `.task` + `onReceive(didBecomeActive)`,
  `guard !Task.isCancelled`, và `static func showsInstallGuidance(for:)` (pinned).
  Anti-flicker đúng brief: nil thì không vẽ gì, dòng `cert.expiry.needs_xcode` chỉ chèn vào
  giữa hộp path và hàng nút, `.transition` theo reduceMotion, `.animation(gentle, value: destination)`.
- `CertificateBanner`: cùng cơ chế destination, dòng giải thích nằm trong `VStack(spacing: xs)`
  dưới `Text description`, `Theme.Colors.body` (không phải mute) để giữ AA trên tint của
  `NoticeBanner`. Nút vẫn là `cert.expired.action.renew`; không gọi `Announcer.say` ở đâu.
- Key mới `cert.expiry.needs_xcode` (standard + agent, en/vi) nằm trong `copy-settings.json`.

### Nhiệm vụ 2 — dữ liệu lỗi (P0) và UI (P1)

- `NativeEngine.logLine(_:stream:)` là seam mới: stderr vào log mang tiền tố `"[stderr] "`,
  stdout giữ nguyên. Prefix cũng giữ stderr khỏi reader JSONL (line mở bằng `[`, không phải `{`).
  Không đổi transform/packaging/signing/install/register — chỉ đường log.
- `FailureTechnicalDetail` (Sources/Conversion) gom `failure.raw`, `failure.detail` và các dòng
  kỹ thuật của log (stderr, `✗`, `error:`/`fatal:`), dedupe, cap **20 dòng / 1.200 ký tự**,
  cắt thì kết thúc bằng `…`. `ConversionPipeline.failureText` **không đổi**: `failureSummary`
  vẫn là câu cho người dùng; phần kỹ thuật đi đường riêng nên không mất mà cũng không bị nhồi vào summary.
- `ConverterViewModel` thêm `@Published lastFailureExitCode` (nil khi timeout, lỗi pre-launch,
  store download fail) và `@Published failureTechnicalDetail`, reset ở `beginConversion`,
  `clearRunOutcome`, `resetUserFlow`. `finishRun` giờ `appendLog("✗ Exit <code>.")` **trước**
  `publishLog()` khi fail, nên log đã publish đã chứa dòng đó.
- `FailedCard`: dòng meta (caption, mute, monospacedDigit, lineLimit 1, truncate middle) với đúng
  ba nhánh `phase_exit` / `exit_only` / `phase_only` qua `FailureMeta`; `DisclosureGroup`
  "Technical details" đóng mặc định (state ở `UserModeView`, truyền binding), nội dung
  surfaceElevated + Radius.sm + hairline, mono + selectable, nút Copy Error đổi nhãn 2 giây.
  Không lồng ScrollView trong fold.
- `LogExcerpt`: `headerSummary` / `copyErrorText` tuỳ chọn (mặc định nil nên
  `ConversionQueueView.logPopover` không phải sửa), sticky strip nền `surface` phủ
  `accentRed` 10% + hairline, `lineCount` giữ tên và tăng 20 → **150**, render từng dòng bằng
  `LazyVStack` + `LogLineStyle`, `frame(maxHeight: 180)`, viền hairline.
- `LogLineStyle` (Features/Shared) là helper chung: `$` → `primaryText`,
  `✗`/`[stderr]`/`error:`/`fatal:` → `accentRedText`, `⚠︎`/`warning` → `accentYellowText`,
  còn lại `body`. `TerminalLogView.lineRow` dùng đúng helper này, `$` chuyển sang `primaryText`;
  cấu trúc `TerminalReveal` giữ nguyên.
- `UserModeView.cardPicks` trả false khi `showingFailureDetails || showsTechnicalDetail`, và
  state fold reset trong `onReceive(vm.$phase.dropFirst())` như các state khác.

## TESTS

- `LogLineStyleTests` (mới): phân nhóm đủ 4 nhóm + dòng thụt lề, và màu resolve đúng token
  (so sánh thành phần sRGB của `accentRedText`/`accentYellowText`/`primaryText`/`body`).
- `FailureTechnicalDetailTests` (mới): giữ raw + detail + stderr, không lặp, không lẫn dòng
  progress, cap 20 dòng/1.200 ký tự có `…`, nil khi không có gì kỹ thuật.
- `FailureMetaTests` (mới): ba nhánh meta, chỉ track phase có nhãn, copy có đủ ở cả hai mode,
  `errorReport` ghép/bỏ phần rỗng.
- `FailureDetailTests` (mới): engine giả fail → log có `[stderr] …`, `lastFailureExitCode == 65`,
  `lastReachedTrackPhase == .building`, technical detail chứa raw/detail/stderr,
  `failureSummary == failureText` và **không** chứa `error:`/`[stderr]`, log đã publish chứa
  `✗ Exit 65.`; timeout → exit code nil. Tách riêng: `NativeEngine.logLine` prefix stderr.
- `CertificateExpiryStatusTests`: pin `showsInstallGuidance` cho nil / `.installPage` / `.app`.
- `ContrastTests`: pin AA cho cặp `accentRedText` trên `accentRed@0.10` phủ `surface`
  (và 3:1 cho icon) ở cả hai scheme.
- Docs: cập nhật neo `docs/features/health.md`, `main.md`, `shared.md` (thêm file
  `LogLineStyle`, 15 → 16 file), `docs/specs/report-format.md` (`lineCount = 150`).

## OBJECTIONS

- Chưa chạy `scripts/batch-test.sh`: thay đổi không đụng transform/packaging/signing/install/register
  (chỉ thêm prefix ở callback log), nên C11 để Tester chạy ở bước verify như phân công.
- `LogExcerpt` giờ 150 dòng / cao 180pt, nên popover log của `ConversionQueueView` cũng cao hơn
  trước (140pt) dù không truyền tham số mới. Đúng brief, nhưng Tester nên xem mắt popover đó.
- Fold kỹ thuật hiện cả khi failure có verdict compatibility (điều kiện `!vm.needsXcode` như brief);
  dòng meta thì ẩn cho verdict. Nếu PM muốn ẩn cả fold trong case này thì là một guard nhỏ.
- Ghi chú lịch sử: bộ test chạy `finishUserPhase` có ghi stats vào thư mục Application Support
  của máy test (hành vi có sẵn từ trước, không phải do wave này).

Status: DONE
Summary: Wave 14 xong cả hai nhiệm vụ, 610 key copy, 1198 test xanh, docs anchors sạch; ba commit local chưa push.
Concerns/Blockers: Không có blocker; chỉ còn hai điểm Tester nên xem mắt (popover log cao hơn, fold kỹ thuật hiện cả với verdict).
