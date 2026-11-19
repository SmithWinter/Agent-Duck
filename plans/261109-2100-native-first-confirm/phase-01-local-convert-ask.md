---
phase: 01
title: Ask-confirmation chọn bản chính chủ khi bấm Convert từ flow chính
priority: P2
status: complete
effort: 0.5d
---

# Phase 01: Local convert ask

## Context
Store-link flow đã hỏi (`OfficialVersionPrompt`). Flow chính — pick/drop file rồi bấm Convert — chỉ có banner thụ động. Phase này đưa câu hỏi 2 lựa chọn vào đúng khoảnh khắc hành động: lần bấm Convert đầu tiên cho một input.

## Requirements
1. Tạo một helper ở `OfficialVersionPrompt` (không đổi API cũ):
   ```swift
   /// Like checkBeforeStoreInstall, for an input the user picked locally. The
   /// ask happens once per picked input; answering or re-picking resets it.
   func checkBeforeLocalConvert(chromeId: String?, convert: @escaping () -> Void)
   ```
   - `chromeId == nil` hoặc lookup trống → gọi `convert()` ngay (không hiện sheet, không hiện cửa sổ — người dùng đã ở trong app).
   - Có alternative → dùng lại đúng cơ chế Question hiện có (sheet, deadline, `dropIfUnshown`). Lưu ý: khác store flow, **không** gọi `MainWindow.show()` (đã visible).
2. Gating once-per-pick, sống trong `OfficialVersionPrompt`:
   - Ghi nhớ Marker đã hỏi theo `chromeId` (+ nhớ inputPath do caller truyền vào nếu cần phân biệt pick lại cùng extension); API nhận thêm `identity: String` (inputPath hoặc storeId) để reset khi pick mới.
   - Cùng input bấm Convert lần 2 → không hỏi, convert thẳng.
3. callers:
   - `Sources/UserModeView.swift:356` (nút Convert): trước khi gọi `vm.userConvert()`, resolve chromeId async theo pattern của `OfficialVersionBanner` (`known storeId ?? ExtensionIdentity.chromeId(forSource: options.inputPath)`), rồi `checkBeforeLocalConvert`.
   - KHÔNG chạm: `ConversionQueue.swift:309`, `ConverterViewModel+Xcode.swift:128/150`, store-link path (`App.swift`, `WebStoreLinkInstall.swift`) — các đường internal này convert tiếp theo ý đã được xác nhận.
4. Copy: đọc lại `official.version.headline/description` trong 4 bảng (en/vi × standard/agent copy). Nếu description chỉ đúng cho ngữ cảnh "download từ store" thì thêm key `official.version.description_local` riêng; đủ 4 bảng, giữ chu kỳ key-check của repo (423 keys).
5. Busy-guard: khi `prompt.question != nil`, mọi entry pick/drop/store đã tự chặn (`canStartNewFlow` đã có điều kiện này) — xác nhận bằng test, không thêm code.

## Files
- `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift` (helper + gating)
- `Sources/UserModeView.swift` (nút Convert)
- `Resources/Localization/en.lproj/Copy.strings`, `vi.lproj/Copy.strings` và 2 bảng agent-mode tương ứng (chỉ khi thêm key mới)
- `Tests/OfficialVersionPromptTests.swift` (mới)

## Validation
- Test mới (XCTest, không cần UI):
  1. `chromeId` không có row → convert closure chạy ngay, question nil.
  2. Có row → question được set; closure chưa chạy; callback `questionPresented` giữ deadline.
  3. Once-per-pick: cùng identity hỏi lần 2 → convert ngay không hỏi; đổi identity → hỏi lại.
  4. `identity == nil` → luôn convert ngay (an toàn mặc định).
- Toàn suite xanh, zero warnings.
- Test tay Dev build: Dark Reader CRX → bấm Convert → sheet; chọn convert → chạy; bấm Convert lần nữa → không sheet.

## Risks và rollback
- Homepage button đổi từ sync-call sang async lookup → nếu lookup lỗi IO thì fallback convert ngay (không chặn bao giờ).
- Rollback: revert commit phase, banner-only quay về đúng trạng thái 2.0.2.
