---
title: "Native-first: hỏi xác nhận chọn giữa bản chính chủ và bản convert khi convert từ file"
description: "Mở rộng confirm đã có ở store-link flow sang flow convert từ file/drop/paste: nhấn Convert thì tra bảng SafariAlternatives trước, nếu có bản chính chủ thì hiện sheet 2 lựa chọn (mở trang chính chủ / vẫn convert), cùng quy trình bảo dưỡng bảng alternatives."
status: complete
priority: P2
effort: 1d
branch: feat/2-1
tags: [macos, swiftui, ux, safari-alternatives]
blockedBy: []
blocks: []
created: 2026-11-09
---

# Native-first confirm khi convert local

## Outcome
Một người pick/drop một extension có bản Safari chính chủ (đã có trong bảng curated) sẽ được **hỏi xác nhận chọn 1 trong 2** ngay khi bấm Convert: mở trang chính chủ, hoặc vẫn convert bản Chrome. Batch queue và store-link flow giữ nguyên hành vi hiện tại. Bảng alternatives có test tính toàn vẹn và quy trình bảo dưỡng.

## Bối cảnh và bằng chứng (scout 2026-11-09)
- Tính năng đã tồn tại một phần từ 2.0:
  - `OfficialVersionPrompt.checkBeforeStoreInstall(chromeId:convert:)` — hỏi trước khi cài từ store link (`Sources/App.swift:283`, `Sources/Features/Main/WebStoreLinkInstall.swift:76`), sheet `OfficialVersionSheet` 2 nút, có deadline 5s và `dropIfUnshown`.
  - `OfficialVersionBanner` trên ready card — không chặn, khi input là file local (`MainCards.swift:73`, đọc chromeId lazily qua `ExtensionIdentity.chromeId(forSource:)`).
  - `ConversionQueue` và `ChromeImportView` đã Abuse lookup cho batch/import view.
- Điểm còn thiếu (feature request): flow chính — bấm **Convert** trên input picked/dropped — không hỏi xác nhận; chỉ có banner thụ động.
- Identity local đã có sẵn: `ExtensionIdentity.chromeId(forSource:)` (`Sources/Features/Shared/ExtensionIdentity.swift:11`), sync, đọc manifest từ path.
- Convert button: `Sources/UserModeView.swift:356` gọi `vm.userConvert()`. Các đường internal khác cũng gọi `userConvert()` (queue `ConversionQueue.swift:309`, resume Xcode `ConverterViewModel+Xcode.swift:128,150`) — **không** để ask bên trong `userConvert()`, sẽ double-ask.

## Quyết định thiết kế
1. **Hỏi tại UI button một chỗ duy nhất** (`UserModeView.swift:356`), không nhét vào `userConvert()` — queue/store/Xcode-resume giữ nguyên, không hỏi lại.
2. **Tái dùng** `checkBeforeStoreInstall` + `OfficialVersionSheet` nguyên trạng (copy `official.version.*` đủ dùng cho cả ngữ cảnh local; nếu description nhắc "download" thì chỉnh key đó cho trung tính, đủ 2 tiếng × 2 mode).
3. **Once per pick:** mỗi inputPath chỉ hỏi một lần; pick lại input mới hoặc cùng input sau khi đã trả lời thì không hỏi nữa (trong session). Hỏi lại ở lần Convert tiếp theo sau khi đổi input.
4. **Tra cứu ngoài main actor** (giống banner: `Task.detached` utility), không block click.
5. **Chính sách anti-look-alike giữ nguyên:** chỉ bảng curated tay; KHÔNG auto iTunes Search API trong scope này.

## User decisions
- Owner (2026-11-09): ưu tiên làm trước ý tưởng "native-first + hỏi xác nhận 1 trong 2" so với iCloud sync (bị hoãn vô thời hạn, chờ bằng chứng multi-Mac).

## Phases
- `phase-01-local-convert-ask.md` — đưa confirm vào flow Convert chính.
- `phase-02-alternatives-upkeep.md` — test tính toàn vẹn bảng + quy trình replenish/prune.

## Validation tổng
- `xcodebuild test` xanh toàn suite (463 hiện có + test mới), build zero warnings.
- Test tay trên Dev build: pick một extension có row (1Password/Dark Reader), bấm Convert → sheet 2 lựa chọn; chọn "convert anyway" → convert y như cũ; đổi sang extension không có row → không có sheet.
- Store-link flow và batch không hỏi thêm (kiểm bằng IllegalArgumentException không có — bằng test hiện có + test tay 1 lần).

## Risks và rollback
- Giả định lớn nhất: việc chặn click một nhịp không gây phiền. Fail-first khi user convert lại thường xuyên — once-per-pick là chốt giảm phiền; nếu vẫn phiền, hạ thành banner-only (trạng thái 2.0 hiện tại) bằng revert phase-01, không dính limb nào khác.
- Mỗi phase một commit trên `feat/2-1`; `main` phát hành 2.0.2 không bị ảnh hưởng.
