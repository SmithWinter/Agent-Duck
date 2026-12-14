# Tester — wave 14 (v3.0.18): verify độc lập

- **Ngày:** 2026-12-14, chạy lúc ~14:36–15:40 (`Asia/Saigon`)
- **Phạm vi:** diff `95285122..d569cd4d` (6 commit: `e74668d3`, `8632e2b0`, `c2eca23c`, `8aedf384`, `bba9e310`, `d569cd4d`)
- **Trạng thái cây:** sạch, chỉ còn hai report untracked của Designer trong `plans/reports/` (không đụng).
- **Kết luận:** **Tất cả AC PASS** — wave 14 đủ điều kiện ship theo tiêu chí verify.

---

## AC1 — Cert dialog/banner khi thiếu Xcode: PASS

Bằng chứng trong nguồn:

- `checkXcode` injectable — [CertificateExpiryDialog.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/CertificateExpiryDialog.swift) (mặc định `ToolchainProbe.shared.installedXcodeApp()`), và `CertificateBanner` cũng nhận `checkXcode` injectable.
- `@State destination` + refresh qua `.task` và `.onReceive(didBecomeActiveNotification)` ở cả dialog lẫn banner; `guard !Task.isCancelled` trước khi ghi state.
- `destination == nil` → không vẽ gì (anti-flicker); `showsInstallGuidance(for:)` chỉ true khi `.installPage`.
- Dòng `cert.expiry.needs_xcode` chèn giữa hộp path và hàng nút, `Theme.Font.caption()` + `Theme.Colors.body`, có `.transition` theo reduceMotion.
- `CertificateBanner` dùng `Theme.Colors.body` cho dòng giải thích (không phải `mute`) — AA trên tint `NoticeBanner`.
- Không có `Announcer` nào trong cả hai file (grep 0 match).
- `CertificateExpiryStatusTests` pin `showsInstallGuidance` cho nil / `.installPage` / `.app` — **pass trong gate** (suite xanh, xem bảng test bên dưới).

## AC2 — FailedCard meta 3 nhánh: PASS

- [FailureMeta.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/FailureMeta.swift): `phase_exit` / `exit_only` / `phase_only` ghép 6 track phase (`extracting`, `reading`, `staging`, `packaging`, `building`, `installing`) khớp `ConvertPhase`.
- [MainCards.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Main/MainCards.swift): `DisclosureGroup` "Technical details" (`main.failed.technical_details`) mặc định đóng, không lồng `ScrollView` trong fold; nút Copy Error reset state sau 2 giây (`Task.sleep(2_000_000_000)`).
- `FailureMetaTests` **pass trong gate**.

## AC3 — Dữ liệu lỗi: PASS

- [NativeEngine.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/NativeEngine.swift): `logLine(_:stream:)` gắn `"[stderr] "` cho stderr, stdout giữ nguyên.
- [FailureTechnicalDetail.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/FailureTechnicalDetail.swift): tổng hợp raw/detail/stderr/dòng ✗, cap 20 dòng / 1.200 ký tự.
- [ConverterViewModel.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/ConverterViewModel.swift): `lastFailureExitCode @Published Int?` (nil khi timeout — `timedOut ? nil : Int(code)`), `failureTechnicalDetail`; dòng `"✗ Exit <code>."` được `appendLog` **trước** `publishLog()` trong `finishRun`; `failureSummary` giữ nguyên luồng user-facing.
- `FailureDetailTests` + `FailureTechnicalDetailTests` **pass trong gate**.

## AC4 — LogExcerpt + TerminalLogView: PASS

- [LogExcerpt.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/LogExcerpt.swift): `headerSummary`/`copyErrorText` tuỳ chọn (caller cũ `ConversionQueueView` logPopover vẫn dùng mặc định nil, không bị phá); sticky header nền `surface` phủ `accentRed` 0.10, icon `xmark.circle.fill`, `captionStrong` `accentRedText`, `lineLimit(1)`; `lineCount = 150` giữ tên hằng (doc neo [report-format.md:529](/Users/merlindumbledore/Projects/Vibeduck/docs/specs/report-format.md)); `LazyVStack` + `LogLineStyle.color(for:)` (`$` → primaryText; ✗/[stderr]/error:/fatal: → accentRedText; ⚠︎/warning → accentYellowText; còn lại body); viền hairline; `maxHeight: 180`; `textSelection(.enabled)`.
- [TerminalLogView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift): `lineRow` dùng chung helper `LogLineStyle.color(for:)`.
- `LogLineStyleTests` + `ContrastTests` **pass trong gate** (AA pin cho red strip).

## AC5 — cardPicks: PASS

- [UserModeView.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift): `cardPicks` trả false khi `showingFailureDetails || showsTechnicalDetail`; state fold reset trong `onReceive(vm.$phase.dropFirst())`.

## AC6 — Copy & gate: PASS

- `gen-copy --check`: `ok copy tables match the JSON (610 keys)`.
- `test-localization-literals.sh`: `ok` (456 copy() literal, 373 vi keys).
- Docs anchors: `ok docs anchors hold (635 anchors in 50 docs, 2 warning(s))` — 2 warning là neo lịch sử `EnginePin.swift`, tồn tại từ trước wave (file đã xoá trước base `95285122`).
- Full gate `bash scripts/test.sh`: **1198 tests, 0 failures**; `all green`.
- 4 bảng .strings (en/vi × `Copy`/`CopyAgent`) đều có đủ **13 key mới** (`cert.expiry.needs_xcode` + 12 `main.failed.*`), giá trị khớp bảng copy trong brief (đã kiểm từng biến thể).

## AC7 — C11 batch-test: PASS

- `bash scripts/batch-test.sh`: **10/10 PASS**, run dir `.build/batch-test/20261214-144026/`; 0 blocking, `seqGaps=0` toàn bộ.
- Bundle id output `com.agentduck.<slug>` — xác nhận qua bước verify của engine (`plutil -extract CFBundleIdentifier` từ Info.plist bundle đã build; ví dụ run ghi `com.agentduck.outdoor-photos-by-hipcamp` cho bản "Outdoor photos by Hipcamp"), đọc lại từ `CONVERSION_REPORT.json`.
- Note: engine xoá thư mục temp assemble sau khi xong, nên bằng chứng bundle id là log + report JSON do chính bước verify Info.plist ghi lại.

## Hai điểm Developer nhắc thêm

1. **Popover log cao hơn (180pt/150 dòng):** `ConversionQueueView.logPopover` dùng `LogExcerpt` với mặc định — nội dung chỉ cao theo số dòng thật của log; không vỡ layout, không cần sửa. Đọc nguồn `logPopover` + `LogExcerpt` body.
2. **Technical fold cho compatibility-verdict failures:** điều kiện hiện là `!vm.needsXcode` (không check compatibility) — đúng như brief mô tả (`!vm.needsXcode && failureTechnicalDetail != nil`). Verdict vẫn hiển thị meta ẩn nhưng fold kỹ thuật hữu ích để soi raw/detail; **giữ nguyên là hợp lý**.

## Status Protocol

Status: DONE
Summary: Wave 14 verify sạch — 7 AC đều PASS, full gate xanh (1198 tests, 0 failures), batch-test 10/10 PASS, không có hồi quy mới.
Concerns/Blockers: Không có blocker. Ghi chú nhỏ: 2 warning docs-anchors là lịch sử (không thuộc wave 14); `Batch-test STATS.md` tổng tích lũy vẫn còn 6 lỗi cũ từ run trước (không phải run này).
