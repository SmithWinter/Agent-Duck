# Tester report — Verify độc lập Phase 2 "đảo default template + C1 + docs + UI"

**Tester:** kiểm thử độc lập (không sửa code)
**Ngày:** 2026-12-12 09:24 → 09:55 (Asia/Saigon)
**Phạm vi:** verify AC P1–P8 của Phase 2 trên cây `main` tại commit `b81e53e`
(fix UI của PM cho findings F1–F4 của Designer), repo
`/Users/merlindumbledore/Projects/Vibeduck`, checkout chung, KHÔNG push.
**Cách verify:** chỉ chạy lệnh đọc/kiểm thử và đọc code; không sửa file nào.

---

## Bảng kết quả từng tiêu chí

| # | Tiêu chí | Lệnh/bằng chứng chính | Kết quả |
|---|---|---|---|
| P1 | Không truyền `--packaging` → route template; `--packaging xcode` → route cũ | `swift test --package-path Engine --scratch-path Engine/.build-tester --filter 'HostTemplateTests\|PackagingTests'` → **49/49 pass** (gồm `testXcodeStageStillBuildsWhenAskedFor` ở `HostTemplateTests.swift:455`, `testPackagingModeIsOptional` ở `InvocationTests.swift:83`). Convert thật binary release: route template (`out2.jsonl`, exit 0, 12 sự kiện) và route xcode (`out3.jsonl`, exit 0) trên cùng `.crx` store `bgdpkilkheacbboffppjgceiplijhfpd.crx` (Dualless) — cả hai `ok:true` | **PASS** |
| P2 | Template thiếu → fail sớm, thông điệp nêu file + cả hai cách sửa, không fallback ngầm | Copy `vibeduck-engine` release ra `/tmp` **không có template cạnh nó**, chạy convert không cờ: exit 1, event lỗi duy nhất `{"type":"error","phase":"packaging","code":"ENGINE_MISSING",...,"fix":"REINSTALL_APP"}`, `detail` nêu đúng `HostTemplate.app` + cả hai cách sửa (`--host-template <path>`, `--packaging xcode`); toàn phiên chỉ 8 sự kiện, **không spawn `xcodebuild`** (đếm type `phase`/`transform` = 0 call build) | **PASS** |
| P3 | C1 viết lại đúng bảng ADR-0007 | Đối chiếu 4 mục Nội dung/Lý do/Bằng chứng/Dấu hiệu vi phạm của C1 (`docs/constraints.md:16-53`) với bảng ADR-0007 (`docs/adr/0007-template-packaging.md:75-82`): khớp câu chữ; 5 lệnh trong mục "Cách kiểm chứng" chạy ra đúng mô tả (4 grep đầu exit đúng kỳ vọng, `ls` template staged tồn tại) | **PASS** |
| P4 | Docs sweep `grep -rn "Xcode" docs/ README.md AGENTS.md` | 127 hit; rà từng hit: mọi chỗ còn lại đúng vai trò mới (Xcode = chứng chỉ tuỳ chọn / fallback `--packaging xcode`). Ngoại lệ ghi nhận: 2 chỗ trong `docs/architecture/migration.md:252` và `:762` vẫn nói "cần máy có Xcode" — là **journal lịch sử của đợt migration engine cũ** (bản ghi trạng thái, không phải docs sản phẩm), không đòi sửa trong đợt này | **PASS** (có chú thích) |
| P5 | Findings Designer đã sửa trong `b81e53e` | Đọc diff `git show b81e53e` + xác nhận trong code cuối: **F1** icon `wrench.and.screwdriver` màu `accentYellow`, không còn `xmark.seal.fill`, không còn tint đỏ nền thẻ khi `needsXcode` (`UserModeView.swift:357`), `lineLimit(nil)` cho guidance (`MainCards.swift:406`); **F2** `announce(.failed)` rẽ nhánh `vm.needsXcode` đọc `vm.xcodeHeadlineKey` (`UserModeView.swift:793`); **F3** nút `"I Installed It, Check Again"` / `"Tôi đã cài rồi, kiểm tra lại"` (`copy-main.json:212-220`), `progress.phase.checking.subtitle` = "Making sure your Mac is ready to convert" (agent mode: "workshop can pack the crate"), không còn nhắc "Xcode build"; **F4** một nửa (`checking.subtitle` sửa xong; còn `cardPicks` chưa tắt khi `needsXcode` — xem ghi chú cuối) | **PASS** (F4 một phần) |
| P6 | `python3 -I scripts/gen-copy.py --check` | `ok copy tables match the JSON (558 keys)`, exit 0 | **PASS** |
| P7 | Batch-test store random n=10, KHÔNG `--packaging`, KHÔNG `--ids`, KHÔNG `--local` | `BIN=<engine release> bash scripts/batch-test.sh -n 10` → run `.build/batch-test/20261212-093248/`, đọc `summary.tsv` **của chính run này**: **10/10 PASS** (Tab Manager by Workona 602 ms; Nature Of The World 575 ms; BlockSite 8 655 ms; Note Board 3 763 ms; ProTABS 548 ms; Toby 1 312 ms; New Tab Redirect 892 ms; Huntr 2 140 ms; Checker Plus for Gmail 1 329 ms; Monica 17 529 ms); tổng hợp `STATS.md`: 26/26 pass toàn bộ run (16 run cũ + 10 run mới), exit tổng = 0 | **PASS** |
| P8 | Full gate `bash scripts/test.sh` xanh trên cây cuối | **FAIL** — `set -euo pipefail` dừng ở bước 2/8 (`xcodebuild test`): 1 040 test, 1 failure `ContrastTests.testLowContrastTokensAreNotUsedAsForeground()` — `MainCards.swift:393` dùng `Theme.Colors.accentYellow` (token nền, dưới 4.5:1) làm `.foregroundStyle`; test yêu cầu biến thể `...Text`. Các bước 3–8 (appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals, batch test picker) **không chạy** do gate dừng sớm. `XcodeCertificateMessageTests` 7/7 và `LocalizationParityTests` 4/4 đều pass | **FAIL** |

---

## Finding phải xử lý trước khi ship (không phải việc của Tester)

**F-CONTRAST (blocker gate P8):** `Sources/Features/Main/MainCards.swift:393`

```swift
.foregroundStyle(vm.needsXcode ? Theme.Colors.accentYellow : Theme.Colors.accentRed)
```

Token `accentYellow` là token nền (dưới 4.5:1). `Tests/ContrastTests.swift:260` cấm
dùng `Theme.Colors.(ash|accentYellow)\b(?!Text)` làm màu chữ/icon. Sửa: đổi
`Theme.Colors.accentYellow` → `Theme.Colors.accentYellowText` (đúng như đề xuất
của Designer ở finding F1, và đúng pattern đã dùng ở `MainDashboard.swift:58`).
Đây là sửa 1 dòng, nằm trong phạm vi fix F1–F4 của PM — Tester không tự sửa.

## Ghi chú khác

- Đơn vị đo: `durationMs` của 10 extension lấy từ `summary.tsv` của run
  `20261212-093248` (KHÔNG phải tổng gộp `STATS.md`).
- Route xcode trên cây này vẫn sống: `testXcodeStageStillBuildsWhenAskedFor`
  (pin) + convert thật `--packaging xcode` exit 0 trên `.crx` Dualless.
- Máy test: macOS 27.3 arm64, Xcode sẵn, app `Agent Duck.app` tại
  `/Applications` — không đụng tới; `/Applications/VDTest Alpha.app` đang được
  giữ cho theo dõi 24h (cron 22:45 hôm nay tự xử) — không gỡ, không đụng.
- Dọn dẹp: không có app test tự tạo nào cần gỡ; temp `/tmp/tmp.Zmgh0ve6VG`
  (binary P2) đã xoá.

---

Status: DONE_WITH_CONCERNS
Summary: P1–P7 PASS với bằng chứng lệnh + số liệu trích trực tiếp từ output run; P8 FAIL vì fix F1 của PM (b81e53e) dùng token nền `accentYellow` thay vì `accentYellowText` làm màu icon trên thẻ chứng chỉ, bị `ContrastTests` chặn và làm full gate dừng ở bước 2/8.
Concerns/Blockers: 1 dòng cần PM sửa tại `MainCards.swift:393` (`accentYellow` → `accentYellowText`), sau đó chạy lại `scripts/test.sh` để gate 8 bước chạy trọn.
