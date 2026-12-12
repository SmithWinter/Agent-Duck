---
type: qc-ruling
date: 2026-12-12 20:08
plan: ../261212-1905-onboard-rework/plan.md
scope: git diff 9fef78b~1..256cabb (ranh giới code: 9fef78b, 2bbd337, 845dd42, 256cabb; docs: b5ec5b0, 2f155b2/ed2bb42/d8c1e6e)
role: QC read-only — không sửa file, không chạy test/build, chỉ đọc và grep
---

# QC Ruling — wave onboarding rework (Setup/ConvertReadiness)

Evidence đã đọc: plan, developer phase1/phase23, designer brief + audit, tester verify, plus code trực tiếp và log `.build/full-gate-final.log` (mtime 20:10 — chạy sau 256cabb, `all green`, 0 failure, GATE_EXIT_CODE=0), `.build/narrow-fix-f1f3.log` (37 test, 0 failure), `.build/tester-verify-narrow.log` (41/41 xanh trên 256cabb).

## 1. Chấm từng fix/change

| Commit | Nội dung | Đánh giá | Điểm |
|---|---|---|---|
| `9fef78b` feat(convert) ConvertReadiness + tests | `Sources/Conversion/ConvertReadiness.swift` mới, `Tests/ConvertReadinessTests.swift` 11 test | Đúng tầng (Conversion vì tham chiếu `NativeEngine`, chiều Conversion→Core hợp lệ). Singleton có `init(check:)` injectable đúng luật. `isReady` computed — không thể lệch field. Stamp chỉ kiểm tồn tại, không nhân đôi hằng version của engine. Đo một lần off-main, cache có lock, race an toàn vì bundle bất biến. Chẩn đoán đủ mịn (missing vs broken noApp/noInfoPlist/noStamp/noAppex). Test pin đủ nhánh + 1 test đọc thật bundle test host. Không regression: file mới, không đụng hành vi cũ. | 9/10 |
| `2bbd337` feat(setup) checklist mới | `SetupFlow.swift` + `SetupView.swift` + copy + `SetupFlowTests` 12 test | `Step` mới đúng AC1 (engine đầu, signing cuối, diskAccess có điều kiện). 8 dependency injectable với default live — test chạy được mà không đụng hệ thật. `refresh()`/`refreshNow()` chia đôi đúng để test await. Hành vi cũ giữ nguyên (fresh-only, finish+Intro 0.6s, TCC, heartbeat, welcome). Dòng engine 3 trạng thái đúng brief; signing progressive disclosure 4 chặng; ScrollView lưới an toàn. Copy: 14 key mới, 10 key chết xoá sạch, gen-copy 562 key xanh. Nhận xét nhỏ: `SetupView.swift` nay 841 dòng — hợp lý, chỗ tách tự nhiên đã được Developer ghi nhận nhưng ngoài scope. | 9/10 |
| `845dd42` fix(setup) — PM fix F1 | `engineHeader` mới, label chỉ thêm diagnosis khi `open && failed` | Fix đúng đúng finding F1: label trên Button ghi đè toàn bộ con bên trong, nên diagnosis (nằm trong button khi mở) bị VoiceOver nuốt. Fix nối `diagnosticKey + reassurance` vào label khi mở và lỗi — khớp đúng đề xuất của Designer. Không regression: khi xanh hoặc đang check, label giữ nguyên như cũ; khi thu gọn lỗi, value `"Cần cài lại"` vẫn đọc được và `announce()` đã nói diagnosis một lần khi kết quả về. | 10/10 |
| `256cabb` fix(setup) — PM fix F3 | Bọc ScrollView bằng GeometryReader, nội dung `.frame(minHeight: geo.size.height)` | Fix đúng nguyên nhân F3: ScrollView neo content ở đỉnh, làm welcome/màn ngắn treo mép trên. `frame` default alignment `.center` nên content ngắn vẫn được căn giữa dọc trong đủ chiều cao cửa sổ, và khi nội dung vượt thì minHeight không cản, cuộn vẫn hoạt động. Không đổi `minHeight: 600` của cửa sổ (đúng — không đụng footprint như PM lập luận ở F2). Không regression phát hiện được bằng đọc code. | 9/10 |
| `b5ec5b0`, `ed2bb42`, `d8c1e6e`, `2f155b2` docs | setup.md viết lại + 3 report | Docs khớp số liệu thật (Tester đã chạy lại từng lệnh trong checklist, AC8 PASS). Report trung thực về những gì không chạy được ở phase đầu. | 10/10 |

Không tìm thấy regression tiềm ẩn trong 4 commit code. Điểm trừ nhỏ duy nhất: F1 fix chỉ đọc diagnosis khi dòng **mở** — khi thu gọn, VoiceOver chỉ nghe "Cần cài lại" (đủ vì `announce()` đã thông báo lúc kết quả về, và mở dòng ra sẽ đọc đủ).

## 2. Ruling các phán quyết của PM

- **F2 (chấp nhận 2 trạng thái biên vượt 600pt) — HỢP LÝ, đồng ý.** Đối chiếu số đo của Designer audit: Engine Đỏ 606pt (Standard) / 631pt (Agent), Agent Signing B 603pt — vượt 3–31pt. Cơ chế bảo vệ đã có sẵn: `ScrollView` + `.scrollBounceBehavior(.basedOnSize)` nên thanh cuộn chỉ hiện đúng 2 trạng thái biên này, không bao giờ cắt nút. Đổi `minHeight: 640` sẽ đổi footprint cửa sổ cho toàn bộ người dùng chỉ để né một thanh cuộn nhẹ ở trạng thái lỗi — đánh đổi không xứng. Chấp nhận.
- **F4 (hoãn chuẩn hoá dấu thanh "Tùy chọn"/"tuỳ chọn") — HỢP LÝ, đồng ý.** Xác minh bằng grep: lệch dấu tồn tại từ trước wave giữa `copy-onboarding.json` ("Tùy") và `copy-settings.json` ("tuỳ") — không phải do wave này sinh ra. Gộp vào pass chuẩn hoá copy riêng là đúng, không nhét vào wave onboarding.
- **Tester fallback cho AC9 — ĐỦ để đóng wave, CHƯA ĐỦ để publish một mình.** AC9 gốc đòi setup GUI chạy thật trên máy chưa mở Xcode rồi convert thật qua app. Tester không mở được GUI (history không rỗng; bản `.dev` copy history sang nên cũng không rỗng — Tester không xoá dữ liệu thật, đúng phạm vi). Fallback: (a) smoke convert thật 1 extension từ Chrome Web Store (Extensity) PASS 3043ms, 0 blocking, đi đúng đường engine binary + host template mà app dùng, không Xcode; (b) `SetupFlowTests` pin toàn bộ hành vi flow kể cả máy không Chromium và flow kết thúc không cần signing; (c) code chứng minh không có đường nào trong onboarding gọi Xcode trừ khi người dùng bấm ở bước signing tuỳ chọn cuối. Kết hợp lại, khẳng định cốt lõi của AC9 — onboarding mới không cần Xcode và convert thật vẫn sống — đã có bằng chứng. Phần "mắt người thật nhìn setup mới" thì chưa, xem mục 4.

## 3. Rà quy ước AGENTS.md trên diff

| Quy ước | Kết quả | Bằng chứng |
|---|---|---|
| Bốn tầng một chiều, Core không tham chiếu Conversion/Features | ĐẠT | `grep` trong `Sources/Core/` không có `ConvertReadiness`/`SetupFlow`/`SetupView`; `ConvertReadiness` ở Conversion vì gọi `NativeEngine`, chiều Conversion→Core hợp lệ |
| Singleton mới có init injectable | ĐẠT | `ConvertReadiness.init(check:)`, `SetupFlow.init(...8 seam...)`; view nhận qua dependency, không đọc `.shared` trong body mới |
| Hai pipeline localization đồng bộ | ĐẠT | `gen-copy.py --check` lại bằng lệnh thật: `ok copy tables match the JSON (562 keys)`; 10 key chết không còn tham chiếu nào trong Sources/Tests/docs |
| Conventional commits, scope rõ | ĐẠT | 8 commit đều `feat/fix/docs(scope):` mệnh lệnh, mỗi commit một ý |
| Không plan ID/phase trong code comment, test name, commit message | ĐẠT | grep diff Sources/Tests không ra; plan ID chỉ xuất hiện trong file plans/ (đúng chỗ) |
| Clean-room: không `__viaduct`, `~/.viaduct`, tên đối thủ trong artifact ship | ĐẠT | grep toàn bộ diff (code + copy mới) không một kết quả |
| Không sửa tay `Vibeduck.xcodeproj`/`Info.plist` ngoài xcodegen | ĐẠT | diff pbxproj đúng 12 dòng = 3 file mới vào group + Sources phase, đúng output `xcodegen generate` (full gate chạy xcodegen step đầu và không báo staleness) |
| Không commit secret | ĐẠT | diff không đụng file credential nào |

Ghi chú ngoài ranh giới diff: working tree có `docs/adr/0005-license-path.md` bị sửa chưa commit (amendment clean-room của maintainer) và một số report so sánh đối thủ trong `plans/reports/` — không nằm trong `9fef78b~1..256cabb` nên không phải của wave này, nhưng nhắc lại ở mục 4 vì liên quan gate public.

## 4. Rủi ro còn lại

1. **UI setup mới chưa từng được nhìn bằng mắt** (mức trung bình, owner: maintainer ở gate pre-publish). Tester không mở được GUI vì history không rỗng; chiều cao F2 chỉ verify bằng số đo + code. Cần một lần chạy app trên profile/fresh install (ví dụ VM hoặc máy sạch) trước publish để xác nhận layout, centring sau fix F3, và 2 trạng thái biên F2.
2. **AC9 mới thoả ở mức code+test+smoke engine**, chưa có lần convert "qua app" sau khi setup GUI chạy xong. Smoke engine dùng đúng binary/template của app nên giá trị bằng chứng cao, nhưng nếu được thì một lần convert qua app sau setup trên máy sạch sẽ khép kín AC9 tuyệt đối.
3. **batch-test exit code = 1 do aggregate lịch sử** (5 run cũ lỗi trong `.build/batch-test`) — có từ trước wave, run mới 1/1 PASS; cần biết trước khi đọc exit code trong CI. Không phải nợ của wave.
4. **Trước khi repo public**: phải rà `plans/reports/` (có report so sánh tên đối thủ) và amendment ADR-0005 chưa commit — theo đúng luật trong AGENTS.md, không phải việc của wave này.

## 5. Verdict

**SHIP — đóng wave onboarding rework.** Toàn bộ AC 1–9 có bằng chứng PASS (Tester 9/9), 2 fix của PM (F1, F3) đúng và không regression, full gate xanh trên cây cuối 256cabb (0 failure, GATE_EXIT_CODE=0), quy ước AGENTS.md đạt cả 8 mục rà. Wave này không đụng đầu ra convert nên C11 không yêu cầu batch 10; smoke n=1 đã PASS.

Remaining risks chuyển tiếp: (1) và (2) ở mục 4 thuộc gate pre-publish của maintainer — một lần chạy app trên máy sạch/cài mới để nhìn UI và chạy một convert qua app; (3) note cho CI; (4) rà plans/reports trước khi public. Không có nợ test nào của wave còn mở (nợ 1–4 trong plan đã trả: 23 test hẹp thật, full gate, smoke thật; nợ 5 thoả vì cây đã có Xcode và pipeline reviewer đã chạy đủ Designer/Tester/QC).

Status: DONE_WITH_CONCERNS
Summary: SHIP đóng wave — 4 commit code chấm 9–10/10, 2 fix của PM giải đúng F1/F3 không regression, 8/8 quy ước AGENTS.md đạt, full gate xanh trên 256cabb; Tester fallback AC9 đủ ở mức code+test+smoke engine.
Concerns/Blockers: UI setup mới chưa được nhìn bằng mắt lần nào và chưa có convert qua app sau setup thật — giao lại gate pre-publish (máy sạch) để khép kín; batch-test exit 1 do lịch sử aggregate là pre-existing; rà plans/reports/ trước khi repo public.
