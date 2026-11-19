---
title: "Phase 8: Đưa hồ sơ quyết định vào git, viết AGENTS.md, sửa README"
status: done
priority: P1
effort: 0.5d
---

# Phase 8: Đưa hồ sơ quyết định vào git, viết AGENTS.md, sửa README

## Overview

Ba việc rẻ nhất trong toàn bộ plan, và chặn được nhiều finding P2 nhất.

1. **`plans/` bị gitignore và chưa từng được track.** `git ls-files plans` trả về **0 file**. Thư mục chứa 187 file / 19 MB / 6.132 dòng markdown: 7 plan, 28 report review, 2 journal, và `design-system.md` — chính là file mà `Sources/Design/Tokens.swift:3` gọi là nguồn của design token. Không có `design/` ở root repo.
2. **Không có `AGENTS.md`/`CLAUDE.md`/`ARCHITECTURE.md`/`CONTRIBUTING.md`.** Repo có 22.785 dòng Swift chia 4 tầng không được tài liệu hoá, 2 pipeline localization, 24 singleton, quy ước commit rất kỷ luật — nhưng không file nào ghi lại quy ước nào.
3. **README lệch thực tế.** Cây thư mục liệt kê `Sources/` chỉ có `App.swift`, `ConverterViewModel.swift`, `SettingsView.swift`, `Features/` — thiếu `Core/` (13 file), `Conversion/` (5), `Design/` (6), và **thiếu hoàn toàn `Tests/`** (65 file, 664 test, gần một nửa codebase). Dòng `scripts/ # release.sh, re-sign.sh` nhưng có 7 file. README gọi engine là "Vibeduck Engine" trong khi repo/CLI thật là `Viaduct-CLI`/`viaduct`, và chính README dòng 44 dùng `viaduct`.

## Key Insights

- **Đây là dự án bus factor 1.** Mọi lý do "vì sao `Theme.Space.section` là 96", "vì sao `ReportEndpoint` dùng Formspree", "vì sao `SafariAlternatives` cấm tự động dò row" đều nằm trong `plans/`. Một lần `rm -rf`, đổi máy, hoặc `git clone` sạch là mất toàn bộ.
- **Comment trong code đang dẫn đường tới file không tồn tại.** `Tokens.swift:3` dẫn `design/design-system.md`; `IntroView.swift:5` dẫn `design/mockups/briefing-*`. Cả hai chỉ tồn tại bên trong `plans/`.
- **`plans/` có 19 MB, phần lớn là artifact sinh tự động.** `plans/261108-2316-engine-flow/` không có `plan.md` — chỉ là bãi artifact 1 MB (`engine-run-flow.html` 905 KB, `candidate.json` 28 KB, 3 thư mục `review-*`). `plans/reports/agent-duck-portfolio.pdf` cũng là artifact. Loại hai thứ này là đủ để dung lượng về mức chấp nhận được.
- **Trạng thái trong `plans/` sai ở 3/7 plan.** `v170-ui-ux-redesign` ghi "Code: not started", `vibeduck-2-0-hardening` ghi `pending`, `user-serving-fixes` ghi `ready` — cả ba đã xong ở HEAD. Người đọc để biết "còn gì phải làm" sẽ làm lại việc đã xong.
- **README là tài liệu kiến trúc duy nhất của repo.** Không có `ARCHITECTURE.md`. Nên README phải đúng.
- **`AGENTS.md` là nơi rẻ nhất để chặn finding P2.** Quy tắc "file mới vào thư mục nào" và "singleton mới phải có init injectable" chỉ cần một câu, và chặn được phần lớn nợ cấu trúc đã ghi nhận.

## Requirements

**Chức năng**
- `plans/` được track trong git, trừ `plans/reports/agent-duck-portfolio.pdf` và `plans/261108-2316-engine-flow/`.
- `AGENTS.md` ở root, khoảng 60 dòng, nêu: bốn tầng và quy tắc phụ thuộc một chiều; file mới vào thư mục nào; hai pipeline localization và tiêu chí chọn; lệnh chạy test; quy ước commit; quy tắc singleton.
- README cây thư mục đủ bốn thư mục con của `Sources/` cộng `Tests/`; dòng `scripts/` liệt kê đúng; có mục "Chạy test"; tên engine thống nhất thành Viaduct.
- Trạng thái ba plan đã xong được cập nhật thành `complete` kèm ngày.
- Hai comment dẫn `design/…` được sửa cho trỏ đúng đường dẫn trong repo.

**Phi chức năng**
- Dung lượng `plans/` sau khi track dưới 5 MB.
- `AGENTS.md` không lặp lại nội dung README; nó chỉ chứa quy ước mà người mới không suy ra được từ code.

## Architecture

**`.gitignore`.** Bỏ dòng `plans/`, thêm:

```
# Plan artifacts that are generated output, not decisions
plans/reports/agent-duck-portfolio.pdf
plans/261108-2316-engine-flow/
```

**`AGENTS.md`** cấu trúc:

```markdown
# Agent Duck — quy ước làm việc

## Bốn tầng và chiều phụ thuộc

Features → Conversion → Core → (không phụ thuộc gì)

Không file nào trong Core/ hay Conversion/ được tham chiếu type của Features/.
Top-level Sources/*.swift chỉ còn App.swift và các view gốc.

## File mới vào đâu

| Loại | Thư mục |
|---|---|
| Chạy tiến trình, đọc/ghi đĩa, validate input | Sources/Core/ |
| Pipeline convert, ký code, log | Sources/Conversion/ |
| Token, component, copy | Sources/Design/ |
| Một tính năng có UI riêng | Sources/Features/<Tên>/ |

## Hai pipeline localization

- Chuỗi cần biến thể agent mode → Resources/Localization/copy/*.json, dùng copy()/T()
- Chuỗi chỉ một biến thể → String(localized:), Resources/Localization/<lang>.lproj/Localizable.strings
- Sau khi sửa copy/*.json: python3 -I scripts/gen-copy.py

## Chạy test

bash scripts/test.sh

## Commit

Conventional commits, thể mệnh lệnh, scope rõ, mỗi commit một ý.
Ví dụ: fix(history): stop losing records when a read fails

## Singleton

Singleton mới phải có init injectable, như ToolchainProbe.
View nhận qua @EnvironmentObject hoặc init, không đọc .shared trong body.
```

**README cây thư mục** thay bằng:

```
Vibeduck/
├── Sources/
│   ├── App.swift                 # Điểm vào app, thanh menu, migration từ bản cũ
│   ├── ConverterViewModel.swift  # Luồng convert, gọi Viaduct engine
│   ├── SettingsView.swift        # Settings: General, Extensions, Advanced, About
│   ├── Core/                     # Chạy tiến trình, đọc/ghi đĩa, validate input
│   ├── Conversion/               # Pipeline convert, ký code, log
│   ├── Design/                   # Token, component, copy
│   └── Features/                 # Health, Resign, ChromeImport, KeepSettings, …
├── Tests/                        # 664 test, chạy bằng scripts/test.sh
├── Extension/                    # Extension Safari đi kèm ("Add to Safari")
├── Resources/                    # Node đi kèm, icon thanh menu, bản dịch
├── dmg/                          # Hình nền và script đóng gói DMG
├── scripts/                      # release.sh, test.sh, re-sign.sh, pin-engine.sh, gen-copy.py, …
├── project.yml                   # Cấu hình XcodeGen
├── CHANGELOG.md · CHANGELOG.vi.md
└── appcast.xml                   # Feed cập nhật Sparkle
```

## Related Code Files

**Sửa**
- `.gitignore` — bỏ `plans/`, thêm hai mục loại trừ
- `README.md` — cây thư mục, dòng `scripts/`, mục "Chạy test", tên engine
- `Sources/Design/Tokens.swift:3` — sửa comment dẫn đường dẫn
- `Sources/Features/Intro/IntroView.swift:5` — sửa comment dẫn đường dẫn
- `plans/261106-2105-v170-ui-ux-redesign/plan.md` — status
- `plans/261107-1856-vibeduck-2-0-hardening/plan.md` — status
- `plans/261110-0908-user-serving-fixes/plan.md` — status

**Tạo**
- `AGENTS.md`

**Không sửa**
- `CHANGELOG*.md` — bốn file đã đồng bộ (cùng 8 phiên bản, cùng số bullet mỗi phiên bản), có test kiểm

## Implementation Steps

1. Sửa `.gitignore`: bỏ `plans/`, thêm hai mục loại trừ.
2. `git add plans/` và kiểm `git status --short plans | wc -l` — phải khoảng 180 file, không có `agent-duck-portfolio.pdf` hay `261108-2316-engine-flow/`.
3. Kiểm dung lượng: `du -sh plans` sau khi loại trừ phải dưới 5 MB. Nếu vẫn lớn, tìm file lớn nhất bằng `find plans -type f -size +500k` và quyết định từng file.
4. Commit riêng cho việc này, message: `docs(plans): track the decision record, not the generated artifacts`.
5. Viết `AGENTS.md` theo cấu trúc trên. Giữ dưới 70 dòng.
6. Sửa README: cây thư mục, dòng `scripts/`, mục "Chạy test" (dùng `bash scripts/test.sh` từ phase 02), và bốn chỗ gọi "Vibeduck Engine" thành "Viaduct engine (repo `SmithWinter/Viaduct-CLI`)".
7. Sửa hai comment dẫn `design/…` để trỏ `plans/261106-2105-v170-ui-ux-redesign/design/design-system.md` và `plans/261106-2105-v170-ui-ux-redesign/design/mockups/`.
8. Cập nhật `status:` của ba plan đã xong thành `complete`, kèm ngày hoàn thành. Với `261107-1856-vibeduck-2-0-hardening`, đọc từng phase file và đánh dấu phase nào thật sự xong — đừng đánh dấu cả loạt.
9. Chạy `ak plan reindex` để store cập nhật.
10. Kiểm chứng bằng cách clone repo ra `/tmp` và đọc README ở đó — cây thư mục phải khớp `ls`.

## Todo

- [x] Sửa `.gitignore`, bỏ `plans/`, thêm hai mục loại trừ
- [x] `git add plans/`, kiểm số file và dung lượng dưới 5 MB
- [x] Commit riêng cho việc track `plans/`
- [x] Viết `AGENTS.md` dưới 70 dòng
- [x] Sửa README: cây thư mục, `scripts/`, mục "Chạy test", tên engine
- [x] Sửa hai comment dẫn `design/…`
- [x] Cập nhật status ba plan đã xong
- [ ] `ak plan reindex`
- [x] Clone ra `/tmp`, đối chiếu README với `ls`

## Success Criteria

- `git ls-files plans | wc -l` lớn hơn 150.
- `du -sh plans` dưới 5 MB.
- `git ls-files | grep -c "agent-duck-portfolio.pdf\|261108-2316-engine-flow"` bằng 0.
- `AGENTS.md` tồn tại, dưới 70 dòng, nêu bốn tầng và quy tắc phụ thuộc một chiều.
- Cây thư mục trong README khớp `ls` trên một clone sạch.
- `grep -c "Vibeduck Engine" README.md` bằng 0.
- Không comment nào trong `Sources/` dẫn một đường dẫn không tồn tại.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| `plans/` chứa file lớn bất ngờ làm repo phình | Trung bình | Bước 3 kiểm bằng `find -size +500k`; loại trừ thêm nếu cần |
| `plans/` chứa thông tin nội bộ không nên public | Trung bình | Repo là private; nếu sau này public, rà lại `plans/reports/` trước |
| `AGENTS.md` dài quá và không ai đọc | Trung bình | Giới hạn 70 dòng; chỉ chứa quy ước không suy ra được từ code |
| Cập nhật status plan sai (đánh dấu xong việc chưa xong) | Trung bình | Đọc từng phase file trước khi đánh dấu; thà để `pending` còn hơn đánh dấu sai |
| Sửa comment dẫn đường dẫn làm vỡ test đọc source | Thấp | `LocalizationParityTests` đọc file nguồn; chạy test sau khi sửa |

## Security Considerations

`plans/` chứa 28 report review, trong đó có thể có đường dẫn tuyệt đối tới máy người viết và tên extension đã convert. Repo là private nên chấp nhận được. Nếu repo chuyển sang public, phải rà `plans/reports/` trước — ghi việc này vào `AGENTS.md`.

Không commit `sparkle-private-key.txt` (đã gitignore, đã kiểm chưa từng vào history).

## Next Steps

Phase 09 (test gaps) và phase 10 (refactor) đều được hưởng lợi từ `AGENTS.md`: người (hoặc agent) thực hiện chúng có quy tắc rõ để đặt file mới đúng chỗ.

## Kết quả đo được

**`plans/` vào git.** `git ls-files plans | wc -l` → **178** file. Loại ba thứ
sinh tự động: `plans/reports/agent-duck-portfolio.pdf`,
`plans/261108-2316-engine-flow/` (1 MB artifact, không có `plan.md`), và
`plans/261106-2105-v170-ui-ux-redesign/design/review.png` (7,9 MB, chỉ là ảnh
render của `review.html` đã được track).

**Dung lượng: 9,7 MB, không đạt mục tiêu 5 MB.** Phần còn lại là ~30 ảnh mockup
(~200 KB mỗi ảnh) trong `design/mockups/` — chính là thứ `IntroView.swift` và
`SetupView.swift` dẫn tới. Bỏ chúng thì mất lý do track `plans/`. Ghi nhận lệch
mục tiêu thay vì bỏ mockup.

**`AGENTS.md`**: 61 dòng, có bốn tầng và chiều phụ thuộc, bảng "file mới vào đâu",
hai pipeline localization, lệnh test, quy ước commit, quy tắc singleton, và mục
bảo mật (rà `plans/reports/` trước khi public).

**README.** `grep -c "Vibeduck Engine" README.md` → **0**. Cây thư mục có đủ
`Core/`, `Conversion/`, `Design/`, `Tests/`, `plans/`, `AGENTS.md`; dòng `scripts/`
liệt kê 5 script thật; số test 666 → 690 (nay 707); mục hardened runtime viết lại
thành "đã bật", notarize vẫn "chưa".

**Comment dẫn đường.** Không chỉ hai chỗ trong plan: `grep -rn "design/" Sources`
ra **năm** (`Tokens.swift`, `IntroView.swift`, `DuckMark.swift`, `DuckShapes.swift`,
`SetupView.swift`). Cả năm đã trỏ `plans/261106-2105-v170-ui-ux-redesign/design/…`.

**Trạng thái plan.** `261110-0908-user-serving-fixes` → `complete` (cả bốn phase
có test: `RemovalUndoTests`, `ExtensionListFilterTests`, `DiagnosticsExportTests`,
`ToolchainProbe`). `261106-2105-v170-ui-ux-redesign` → `complete`, code đã ship ở
1.7.0 (`Sources/Design/` đủ token, contrast, copy, component).

`261107-1856-vibeduck-2-0-hardening` **để nguyên `pending`**. Bảy trong chín phase
file vẫn ghi `pending`; báo cáo đánh giá nói plan này xong ở HEAD nhưng hồ sơ
trong repo không xác nhận điều đó, và phase này không đủ thông tin để đánh dấu
từng phase. Thà để `pending` còn hơn đánh dấu sai.

**Chưa làm.** `ak plan reindex` — không có lệnh `ak` trong môi trường này.
