# Tester verify — intro why-and-how (commit 73293d87)

Ngày: 2026-12-13 17:53–17:58 (Asia/Saigon). Vai trò: Tester, verify độc lập,
không sửa code. Mọi số liệu dưới đây do tôi tự chạy lại, không lấy từ report
Developer.

## Kết quả từng tiêu chí

1. **PASS — subtitle trả lời WHY ở cả 4 biến thể.** `jq '.["briefing.header.subtitle"]' Resources/Localization/copy/copy.json`: standard/en và vi nêu vấn đề "Most extensions only ship for Chrome, not Safari" / "Đa số extension chỉ có cho Chrome, không cài thẳng vào Safari" + giải pháp "converts them right on your Mac, settings intact—no coding needed" / "chuyển ngay trên máy, giữ nguyên cài đặt, không cần lập trình". Agent/en "Chromium City hoards extensions while Safari locks the gate... no coding needed", agent/vi "Extension hay toàn kẹt bên Chromium, Safari lại đóng cửa... chẳng cần biết lập trình" — vẫn nêu đúng cặp vấn đề/giải pháp theo giọng agent. Câu chung cũ "với Agent Duck Engine" không còn ở key briefing nào: `jq -r 'to_entries[] | select(.key|startswith("briefing")) | select(.value | tostring | test("Agent Duck Engine")) | .key'` → rỗng (chuỗi này chỉ còn ở main.subtitle, settings.advanced.engine.subtitle, settings.about.engine_credit).

2. **PASS — item1-3 là 3 bước HOW tuần tự.** item1.desc (standard/en): "Drop .crx, .zip, .xpi, or a folder... or import straight from Chrome, Brave, Arc, Edge, Vivaldi & Opera with settings intact" — đủ 2 nguồn input. item2.desc: "The built-in engine runs offline with nothing else to install... signs it with your Apple certificate, and installs it" — engine offline + ký chứng chỉ Apple + cài. item3.desc: "Switch the extension on in Safari → Settings → Extensions... alerts you 30 days before certificates expire" — bật trong Safari + báo trước 30 ngày. Cả 4 biến thể cùng cấu trúc (đã đọc trực tiếp block briefing trong copy.json).

3. **PASS — 3 thông tin cũ vẫn còn.** (a) `grep -c '\.crx, \.zip, \.xpi' copy.json` → 8 (4 biến thể item1.desc); (b) chuỗi 6 trình duyệt Chromium + settings có ở cả 4 biến thể item1.desc (trích trong tiêu chí 2); (c) "30 days before"/"before certificates expire" và "30 ngày" hiện đủ ở item3.desc 4 biến thể (grep đếm 2 + 2).

4. **PASS — đúng 7 key đổi, không thêm/mất key, 3 key giữ nguyên.** `git show 73293d87 --stat` → đúng 7 file như mô tả. So sánh key list trước/sau (jq keys | sort | comm): 138 = 138, added rỗng, removed rỗng. Danh sách key briefing thực sự đổi (jq diff) đúng 7: header.subtitle, item1-3.title, item1-3.desc — không key nào khác trong toàn bộ file đổi giá trị. `briefing.window.title`, `briefing.header.title`, `briefing.action.cta` so sánh bằng jq trước/sau → identical=true cả 3. Bảng .lproj đã regenerate khớp (spot check: vi.lproj/Copy.strings:11 chứa subtitle vi mới; gen-copy --check pass 562 key).

5. **PASS — IntroView.swift chỉ đổi 3 SF Symbol.** `git show 73293d87 -- Sources/Features/Intro/IntroView.swift` → diff duy nhất là 3 dòng symbol: shippingbox.fill→1.circle.fill, building.2.fill→2.circle.fill, shield.lefthalf.filled→3.circle.fill (6 dòng +/-). Không thay đổi nào khác trong file.

6. **PASS — gen-copy check + full test suite.** `python3 -I scripts/gen-copy.py --check` → "ok copy tables match the JSON (562 keys)". `bash scripts/test.sh` → exit 0, kết thúc "all green"; bước xcodebuild test: **TEST SUCCEEDED, Executed 1066 tests, with 0 failures**; các bước sau đều ok (appcast writer, release dry run, re-sign refusal sweep, copy tables, localization literals: 108 String(localized:) + 426 copy() literal đều có entry, batch test picker).

7. **PASS — mọi lệnh kiểm chứng trong docs/features/intro.md khớp kỳ vọng.** Chạy đủ mục 1–6 trong "Cách kiểm chứng tài liệu này còn đúng": ls đủ 4 file; các mốc dòng số khớp chính xác (IntroDecision.swift :33/:36/:46/:56/:70; IntroView.swift :243/:251; IntroRecords.swift :5/:8/:20; App.swift :695/:696/:699 và :588/:589; test count 22 + 11; copy.json :892/:1012, copy-whatsnew.json :12/:82; circle.fill ở IntroView.swift :19/:21/:23; gen-copy --check "ok ... 562 keys").

8. **PASS — sạch artifact.** `grep -ci viaduct` trên toàn bộ `git show 73293d87` → 0. Scan ký tự pictograph bằng Python regex trên toàn diff: chỉ tìm thấy `→` (U+2192) — mũi tên đường dẫn UI ("Safari → Settings → Extensions"), không phải emoji, và đã là quy ước có sẵn trong Copy.strings từ trước commit (13 chỗ ở bản trước). Commit message: `fix(intro): explain why and how in the usage guide window` — conventional commit, không AI reference.

## Verdict tổng

**PASS cả 8 tiêu chí.** Không có bất thường chặn ship.

## Residual risk (ghi chú, không chấm FAIL)

- **Chưa kiểm trực quan UI.** Tôi không build app và mở menu Help "Hướng dẫn sử dụng…" trong phiên này, nên chưa xác nhận bằng mắt rằng subtitle dài mới render không bị nén. Về lý thuyết an toàn: `CopyText` (Sources/Design/Copy.swift:58) là `Text(verbatim:)` thuần, không lineLimit và không frame cố định, nên subtitle dài tự wrap nhiều dòng; rủi ro còn lại là nếu một ancestor nào đó áp fixed height — tôi không thấy điểm nào như vậy trong IntroView, nhưng đây chỉ là đọc code, không phải kiểm render thật.
- Tiêu chí 1 ở agent mode diễn đạt vấn đề bằng ẩn dụ ("Chromium City", "kẹt bên Chromium") thay vì gọi thẳng "Chrome/Safari" như standard mode — tôi vẫn chấm PASS vì bản chất vấn đề (extension cho Chromium, Safari không cài trực tiếp) và giải pháp đều hiện rõ, nhưng PM có thể muốn rà một lần về mức độ tường minh.

Status: DONE_WITH_CONCERNS
Summary: Verify độc lập commit 73293d87 PASS đủ 8 tiêu chí (copy.json, IntroView, gen-copy, full suite 1066 test xanh, doc checks, sạch Viaduct/emoji/AI-ref). Chưa kiểm trực quan cửa sổ Welcome render thật; subtitle mới dài hơn bản cũ nhưng CopyText không lineLimit nên nguy cơ nén thấp.
Concerns/Blockers: Residual risk nêu trên — nên có một lần mở thủ công cửa sổ "Hướng dẫn sử dụng…" trước khi publish.
