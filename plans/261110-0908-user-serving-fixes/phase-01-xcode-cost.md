---
phase: 01
title: Nói rõ giá và giá trị của Xcode trước khi người dùng trả giá
priority: P1
status: ready
effort: 0.25d
owner: subagent-deepseek
---

# Phase 01: Giá và giá trị của Xcode

## Context

Người dùng mới mở app thấy header *"Welcome to Vibeduck"* + *"Complete these quick steps to get your Mac ready for Safari extensions."*, rồi bước đầu tiên là *"Xcode Developer Tools — Building a Safari extension requires Apple's Xcode tools. Free on the App Store."*

Hai chỗ sai:

1. **Không nói app làm gì.** Header mô tả *quá trình chuẩn bị máy*, không mô tả *kết quả người dùng nhận được*.
2. **Không nói giá.** "Free" đúng về tiền, sai về thời gian và dung lượng. Xcode là ~10 GB và 30–60 phút. Người dùng bấm "Get Xcode", thấy vòng xoay, không biết chờ bao lâu, và bỏ.

Đây là chỗ rơi lớn nhất trong toàn bộ hành trình người dùng, và cách sửa rẻ nhất.

## Requirements

### 1. Sửa `Resources/Localization/copy/copy.json`

File này là nguồn. **Không sửa** `Resources/Localization/*.lproj/*.strings` — chúng bị `scripts/gen-copy.py` ghi đè.

Định dạng mỗi entry:

```json
"key.name": {
  "standard": { "en": "...", "vi": "..." },
  "agent":    { "en": "...", "vi": "..." }
}
```

**a. Viết lại `setup.header.subtitle`** — nói kết quả, không nói quá trình:

- standard.en: `Vibeduck turns Chrome extensions into Safari ones, signed with your own Apple ID.`
- standard.vi: `Vibeduck chuyển extension Chrome thành bản Safari, ký bằng Apple ID của bạn.`
- agent.en: `Agent D brings Chrome extensions across to Safari, stamped with your own Apple ID.`
- agent.vi: `Đặc vụ D đưa extension Chrome về Safari, đóng dấu bằng Apple ID của bạn.`

**b. Thêm key mới `setup.header.cost`** — cảnh báo giá, đặt ngay dưới subtitle:

- standard.en: `The first step downloads Xcode: about 10 GB, 30–60 minutes. Start it now and come back.`
- standard.vi: `Bước đầu tải Xcode: khoảng 10 GB, 30–60 phút. Cứ bắt đầu tải rồi quay lại.`
- agent.en: `First step is a 10 GB drop: Xcode, 30–60 minutes. Start the download and come back.`
- agent.vi: `Chặng đầu là cú thả 10 GB: Xcode, 30–60 phút. Bắt đầu tải rồi quay lại.`

**c. Viết lại `setup.step.xcode.desc`** — lặp lại con số ngay tại chỗ hành động:

- standard.en: `Apple's Xcode tools, required to build and sign Safari extensions. Free, about 10 GB, 30–60 minutes to download.`
- standard.vi: `Bộ công cụ Xcode của Apple, cần để build và ký extension Safari. Miễn phí, khoảng 10 GB, tải mất 30–60 phút.`
- agent.en: `Apple's Xcode tools — the only way to build and sign a Safari extension. Free, 10 GB, 30–60 minutes.`
- agent.vi: `Bộ Xcode của Apple — đường duy nhất để build và ký extension Safari. Miễn phí, 10 GB, 30–60 phút.`

Giữ nguyên mọi key khác trong file. Không đổi thứ tự key (script tự sort khi sinh).

### 2. Sửa `Sources/Features/Setup/SetupView.swift`

Trong `private var header` (khoảng dòng 86–106), thêm dòng cost ngay sau `CopyText("setup.header.subtitle")`:

```swift
CopyText("setup.header.cost")
    .font(Theme.Font.caption())
    .foregroundStyle(Theme.Colors.mute)
    .multilineTextAlignment(.center)
```

Không đổi gì khác trong file. Không đụng `card`, `row`, `actions`, `SetupWelcome`.

### 3. Sinh lại bảng copy

```bash
python3 -I scripts/gen-copy.py
python3 -I scripts/gen-copy.py --check
```

Kỳ vọng: exit 0. Số key tuyệt đối phụ thuộc các phase khác đang chạy song song, nên **không** đối chiếu con số — chỉ cần exit 0 và key mới có mặt (xem Validation).

## Files

- `Resources/Localization/copy/copy.json` (sửa 2 key, thêm 1 key)
- `Sources/Features/Setup/SetupView.swift` (thêm 1 dòng trong `header`)
- `Resources/Localization/{en,vi}.lproj/{Copy,CopyAgent}.strings` (sinh tự động — chỉ commit, không sửa tay)

## Validation

```bash
python3 -I scripts/gen-copy.py --check
xcodebuild -scheme Vibeduck -destination 'platform=macOS' test 2>&1 | tail -20
```

Điều kiện đạt (kiểm máy được):

1. `gen-copy.py --check` exit 0. Số key tuyệt đối phụ thuộc các phase chạy song song — không đối chiếu con số.
2. `grep -c "setup.header.cost" Resources/Localization/en.lproj/Copy.strings` → `1`; tương tự cho `vi.lproj/Copy.strings`, `en.lproj/CopyAgent.strings`, `vi.lproj/CopyAgent.strings`.
3. `grep "10 GB" Resources/Localization/en.lproj/Copy.strings` → có ít nhất 2 dòng (cost + xcode.desc).
4. Test suite xanh, zero warning.

Kiểm tay: `defaults delete com.smithwinter.vibeduck.dev setupDone` rồi mở Dev build → header hiện 3 dòng (title, giá trị, giá), bước Xcode hiện "about 10 GB, 30–60 minutes".

## Risks và rollback

- Rủi ro duy nhất: câu chữ. Nếu owner thấy giọng không hợp, sửa JSON rồi chạy lại `gen-copy.py` — không đụng code.
- Rollback: `git revert` commit này. Không phase nào phụ thuộc.
- **Không** tự thêm key khác ngoài 3 key trên. Nếu thấy cần, dừng và báo.
