# Tester — verify độc lập intro paged tour (be65fa8c + 4c62f123)

Date: 2026-12-13 18:26 ICT. Tester chạy lại toàn bộ lệnh độc lập, không tin số liệu
trong report Developer/Designer. Không sửa code, không push.

## Kết quả từng tiêu chí

1. **PASS — Tour 4 trang đúng bản đồ + 10 key cũ nguyên văn.**
   `IntroView.swift:31-41`: `items` = 3 `IntroItem` với symbol `1/2/3.circle.fill`,
   key `briefing.itemN.title/desc`; `pageCount = items.count + 1` = 4. `page`
   (`:150-163`): `currentPage == 0` → `IntroHeroPage(briefing.header.title,
   briefing.header.subtitle)` với `AgentStamp` khi `mode == .agent`
   (`IntroTourPages.swift:39-46`); ngược lại `IntroStepPage` vẽ pill
   `briefing.page.step` (`IntroTourPages.swift:101-107`) + badge `item.symbol`
   (`:110-116`) + `itemN.title/desc`. Diff copy.json của be65fa8c chỉ có 40 dòng
   `+`, 0 dòng `-` (đếm `grep -c '^-'` chỉ trả header `--- a/`), tức không key
   briefing cũ nào bị sửa. Repo có 14 key `briefing.*` = 10 cũ + 4 mới.

2. **PASS — Điều hướng đúng spec.**
   `backButton` (`:141-152`): `.opacity(0)` + `.disabled` +
   `.accessibilityHidden` khi `currentPage == 0`. `pageDots` (`:190-213`): mỗi
   chấm là `Button { goTo(index) }`, active `Capsule` fill `Theme.Colors.primary`
   rộng 22pt. `primaryAction` (`:154-170`): trang 1-3 là `Button(briefing.page.next)`
   mang `.keyboardShortcut(.defaultAction)`; trang 4 là `IntroCloseButton
   (briefing.action.cta, expands: false, action: dismiss)`. `goTo` (`:228-242`):
   `min(max(target, 0), pageCount - 1)` — bấm → ở trang 4 chỉ guard-return, không
   gọi dismiss. Esc: trang 1-3 qua `escapeTwin` (`.cancelAction`, opacity 0,
   accessibilityHidden, `:172-179`); trang 4 qua twin nội bộ của
   `IntroCloseButton` — Esc đóng ở mọi trang.

3. **PASS — Animation đúng brief.**
   `goTo` đặt `direction` **trước** `withAnimation(Theme.Motion.pick(Theme.Motion.gentle,
   reduceMotion:))` (`:234-238`). `pageTransition` (`:165-173`) trả
   `.asymmetric(insertion: .move(edge).combined(.opacity), removal: ...)` theo
   direction, Reduce Motion → `.opacity`. `.id(currentPage)` trên `page` (`:160`)
   khiến mỗi trang build mới và `pageShown` reset. Pulse/Drift chỉ được tăng khi
   `!reduceMotion` (`:239-241`); `markTilt` trả 0 khi reduceMotion (`:71-77`);
   active dot bouncy qua `.animation(Theme.Motion.bouncy, value: currentPage)`
   với reduceMotion → fade. Đã soát từng chỗ đọc `reduceMotion` trong 2 file
   (mark ×2, markTilt, backButton, primaryAction, pageDots, goTo, pageTransition,
   Staggered, IntroHeader, IntroItemCard, IntroCloseButton, IntroHeroPage,
   IntroStepPage ×2): mọi nhánh đều rút về `Theme.Motion.fade` hoặc bỏ
   move/scale/tilt/delay, không còn nhánh nào giữ chuyển động.

4. **PASS — WhatsNewView không đổi.**
   `git show be65fa8c --name-only` và `4c62f123 --name-only`: WhatsNewView.swift,
   IntroHeader/IntroItemCard/Staggered/IntroWindowChrome không nằm trong diff nào
   (IntroView.swift chứa các struct này nhưng `4c62f123` chỉ đụng 12 dòng layout
   của `IntroView.stage`). `IntroCloseButton` có `var expands: Bool = true`
   (`:297`); call site `WhatsNewView.swift:38-39` không truyền `expands` → giữ
   `maxWidth: .infinity` như cũ; IntroView truyền `expands: false` cho CTA footer.

5. **PASS — copy.json: đúng 4 key mới, đủ biến thể, %d khớp.**
   Diff key trước/sau (138 → 142): chỉ thêm `briefing.page.next/back/step/dot`.
   Mỗi key có 4 biến thể standard/agent × en/vi; cả 4 file
   `Copy.strings`/`CopyAgent.strings` (vi/en) đều chứa đủ 4 key (grep -c = 4 mỗi
   file). `%d`: step có 2 `%d` đúng thứ tự ở cả 4 biến thể ("Step %d of %d",
   "Phase %d of %d", "Bước %d/%d"); dot có 2 `%d` ở cả 4 ("Page %d of %d",
   "Trang %d trên %d"). `python3 -I scripts/gen-copy.py --check` →
   `ok copy tables match the JSON (566 keys)`.

6. **PASS — Fix layout 4c62f123 đúng audit mục 4.**
   Diff của 4c62f123: bỏ `mark` khỏi `body`, stage trở thành
   `ScrollView > VStack(spacing: 0) { Spacer(minLength: 0); VStack(spacing:
   Theme.Space.lg) { mark; page }; Spacer(minLength: 0) }` với
   `.frame(minHeight: geo.size.height)`; `mark` không mang `.id(currentPage)` và
   không có `.transition` nào; stage giữ `.clipped()` (`IntroView.swift:80-96`).
   Khối lệnh verify trong docs/features/intro.md chạy khớp toàn bộ số dòng
   (xem mục 7), bao gồm các tham chiếu layout mới.

7. **PASS — Toàn bộ lệnh "Cách kiểm chứng tài liệu này còn đúng" khớp.**
   Chạy lần lượt 7 nhóm lệnh trong docs/features/intro.md:
   `ls Sources/Features/Intro` → đúng 5 file; IntroDecision.swift → :33, :36,
   :46, :56, :70; IntroView.swift → :453, :461, :476; IntroRecords.swift → :5,
   :8, :20; IntroTourPages.swift → :12, :57; IntroView footer/dots/goTo → :133,
   :190, :228; copy.json `briefing.page.*` → :1102, :1112, :1122, :1132;
   App.swift → :695, :696, :699, :588, :589; test counts → 22 + 11;
   menubar.menu.briefing :892, briefing.header.title :1012,
   briefing.action.cta :1092, whatsnew.header.title :12, whatsnew.action.cta :82,
   circle.fill :32/:34/:36; gen-copy --check → 566 keys. Mọi con số khớp kỳ vọng
   in đậm trong doc.

8. **PASS — gen-copy --check và test.sh.**
   `python3 -I scripts/gen-copy.py --check` → exit 0, "ok copy tables match the
   JSON (566 keys)". `bash scripts/test.sh` → returncode 0, "all green": xcodegen
   generate OK; xcodebuild test **Executed 1066 tests, with 0 failures**
   (36.9s); các bước sau xanh: appcast writer, release dry run, re-sign refusal
   sweep, copy tables (566 keys), localization literals (108 String(localized:)
   literals / 373 vi keys; 431 copy() literals / 566 copy keys), batch test
   picker.

9. **PASS — Sạch artifact, commit message đúng chuẩn.**
   `git show` cả 2 commit: không chuỗi "Viaduct" (grep -i, case-insensitive).
   Scan ký tự > U+2100 bằng python: chỉ tìm thấy cặp ←/→ — là ký tự mũi tên bàn
   phím trong comment tài liệu ("←/→ lùi/tiến"), không phải emoji. Commit
   messages: "feat(intro): turn the welcome window into a four-page tour" và
   "fix(intro): center the mark with the page in the tour stage" — conventional,
   thể mệnh lệnh, không AI reference, không trailer lạ.

## Residual (không chấm FAIL)

- Kiểm render trực quan bằng mắt chưa thực hiện được trong phiên verify này
  (không chụp được screenshot của cửa sổ chạy thật). Phạm vi đã kiểm: toàn bộ
  logic layout/animation/điều hướng qua đọc code + diff + build + 1066 test xanh
  (trong đó có LocalizationParityTests). Developer đã chạy app build qua
  accessibility kiểm trang/dots/CTA; tôi không có bằng chứng hình ảnh bổ sung
  ngoài đó. Ai review lần cuối nên mở cửa sổ Welcome (Help → Hướng dẫn sử dụng)
  lướt 4 trang một lần bằng mắt.

## Verdict tổng

**PASS 9/9 tiêu chí.** Không có bất thường. Wave intro paged tour đạt điều kiện
verify của Tester.
