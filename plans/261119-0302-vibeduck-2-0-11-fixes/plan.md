---
title: "Vibeduck 2.0.11 — Sửa các phát hiện từ đánh giá tổng thể"
description: "Mười phase đóng 1 lỗ P0, 15 lỗ P1 và các khoảng trống quy trình mà đánh giá 2026-11-19 tìm ra, xếp theo thứ tự rủi ro-giảm-dần."
status: ready
priority: P1
effort: 12d
branch: fix/2-0-11-eval-findings
tags: [bugfix, security, infra, tech-debt, macos, swiftui]
blockedBy: []
blocks: []
created: 2026-11-19
---

# Vibeduck 2.0.11 — Sửa các phát hiện từ đánh giá tổng thể

## Outcome

Đóng toàn bộ phát hiện của [đánh giá 2026-11-19](../reports/review-261119-0946-full-project-eval.md) theo thứ tự rủi ro giảm dần, chia thành ba đợt phát hành:

- **Đợt A (phase 01–03, ~2.5 ngày):** chặn lỗ P0 và dựng cổng kiểm soát trước lần phát hành tới. Sau đợt này, không bản phát hành nào ra được mà chưa qua 664 test, và một khoá ký sai không thể lọt qua dưới danh nghĩa "thành công".
- **Đợt B (phase 04–07, ~4.5 ngày):** sửa các lỗi P1 mà người dùng cảm nhận được — chẩn đoán sức khoẻ extension nói thật, form báo lỗi trung thực về dữ liệu gửi đi, năm lỗi hành vi nhỏ, và ba lớp phòng thủ tiến trình.
- **Đợt C (phase 08–10, ~5 ngày):** trả nợ cấu trúc — đưa hồ sơ quyết định vào git, viết `AGENTS.md`, phủ test cho bốn file logic chưa có test, và tách ba god object.

Mỗi phase tự đứng được: có danh sách file sở hữu riêng, tiêu chí nghiệm thu kiểm được bằng máy, và lệnh kiểm chứng cụ thể. Không phase nào phụ thuộc vào phase sau.

## Nguyên tắc thực thi

1. **Không phase nào sửa file của phase khác.** Danh sách file trong mỗi phase là danh sách đóng. Nếu cần chạm file ngoài danh sách, dừng và cập nhật plan trước.
2. **Test trước, sửa sau, ở mọi phase có logic.** Mỗi phase ghi rõ test nào phải đỏ trước khi sửa và xanh sau khi sửa.
3. **Không gộp phase.** Một phase một mối quan tâm. Nếu một phase không nghiệm thu được độc lập, nó được chia nhỏ chứ không được nới tiêu chí.
4. **Phase 02 phải xong trước phase 03, 07, 09.** Ba phase đó cần `scripts/test.sh` và shared scheme do phase 02 tạo.
5. **Thay đổi ở repo `Viaduct-CLI` là ngoại vi.** Phase 07 có một việc nằm ngoài repo này; nó được đánh dấu rõ và không chặn phần còn lại.

## Phases

| # | Phase | Đợt | Effort | Phụ thuộc | Status |
|---|-------|-----|--------|-----------|--------|
| 1 | [Chặn zip-bomb ở SafeUnzip](./phase-01-safeunzip-budget.md) | A | 1d | — | Pending |
| 2 | [Cổng phát hành: test gate, khoá EdDSA, build.sh](./phase-02-release-gate.md) | A | 1d | — | Pending |
| 3 | [CI tối thiểu trên GitHub Actions](./phase-03-ci-pipeline.md) | A | 0.5d | Phase 02 | Pending |
| 4 | [Chẩn đoán sức khoẻ extension nói thật](./phase-04-extension-health.md) | B | 1.5d | — | Pending |
| 5 | [Consent và redaction của form báo lỗi](./phase-05-report-consent.md) | B | 1d | — | Pending |
| 6 | [Năm lỗi hành vi và tương phản](./phase-06-small-behaviour.md) | B | 0.5d | — | Pending |
| 7 | [Khoá liên tiến trình, PATH engine, hardened runtime](./phase-07-process-lock.md) | B | 1.5d | Phase 02 | Pending |
| 8 | [Đưa hồ sơ quyết định vào git, viết AGENTS.md, sửa README](./phase-08-docs-and-plans.md) | C | 0.5d | — | Pending |
| 9 | [Phủ test cho bốn file logic chưa có test](./phase-09-test-gaps.md) | C | 1.5d | Phase 02 | Pending |
| 10 | [Tách ba god object](./phase-10-refactor-god-objects.md) | C | 3d | — | Pending |

## Success Criteria

- [ ] `bash scripts/test.sh` xanh, gồm 664 test hiện có cộng test mới của phase 01, 04, 05, 06, 09.
- [ ] `bash scripts/release.sh --dry-run` chạy `xcodebuild test` và dừng nếu test đỏ.
- [ ] `bash scripts/release.sh --dry-run` dừng nếu `sparkle-private-key.txt` không khớp `SUPublicEDKey` trong `project.yml`.
- [ ] Một archive có central directory khai báo sai kích thước bị `SafeUnzip.extract` từ chối **trước khi** ghi quá giới hạn.
- [ ] `ExtensionResigner.health` trả khác `.ok` cho một bundle bị sửa một byte sau khi ký.
- [ ] `ExtensionResigner.health` trả khác `.ok` cho một appex có `app-sandbox = false`.
- [ ] `FeedbackSheet` render đúng chuỗi `DiagnosticsExport.report(...)` sẽ được gửi, trước khi người dùng bấm Send.
- [ ] `LogRedactor.redact` thay hostname và path trong `file://` URL.
- [ ] `git ls-files plans | wc -l` lớn hơn 0.
- [ ] `AGENTS.md` tồn tại ở root và nêu bốn tầng cùng quy tắc phụ thuộc một chiều.
- [ ] `Tests/UpdatePolicyTests.swift` tồn tại và `dmg/update-policy-selfcheck.swift` đã bị xoá.
- [ ] `ConverterViewModel` dưới 400 dòng và `RunRecorder` có test riêng.

## Dependencies

- **Phase 02 → 03, 07, 09.** Cả ba cần `scripts/test.sh` và shared scheme.
- **Phase 07 có một việc ngoài repo:** engine phải gọi `/usr/bin/xcrun` và `/usr/bin/xcodebuild` tuyệt đối thay vì tên trần. Việc đó nằm ở `SmithWinter/Viaduct-CLI`. Phần trong repo này (bỏ `/opt/homebrew/bin` khỏi PATH) làm được ngay và tự nó đã đóng đường chèn shim phổ biến nhất.
- **Phase 10 không chặn phase nào** và có thể lùi sang 2.0.12 nếu đợt A/B trượt tiến độ.

## Ngoài phạm vi

Các phát hiện P2/P3 sau **không** nằm trong plan này, đã ghi nhận trong báo cáo đánh giá để xử lý sau:

- Gộp 5 button style còn 3, 3 text-field style còn 1, 35 chỗ hardcode `.font(.system(size:))`, xoá token chết.
- Dọn `Sources/Features/Shared/` (1.905 dòng, 4 nhóm trách nhiệm).
- Chuyển `CLIRunner`/`SigningAccount`/`ConversionRecord` vào `Sources/Core/`.
- Gộp `RecentConversions` và danh sách extension của Settings thành một component.
- Hai pipeline localization: ghi quy tắc chọn và thêm test phủ `String(localized:)`.
- `CapturePolicy` cho `ProcessSupervisor`, dọn orphan lúc launch, timeout mặc định cho `ConversionPipeline`.
- Giữ source cũ tới khi rebuild xong; bỏ `force: true` khỏi `ConversionRequest.rebuild`.
- Ghim phiên bản `xcodegen`; `make-dmg.sh` ghi ra ngoài repo root; chọn identity ký theo team thay vì `head -1`.
