# QC Ruling — Wave 2: tour 4 trang cửa sổ Welcome (`be65fa8c` + `4c62f123`)

- **Ngày:** 2026-12-13 18:30 ICT
- **Vai trò:** QC — audit read-only tuyệt đối (không sửa file nguồn, không push)
- **Đầu vào đã đọc:** `git show` cả hai commit; 4 report của wave (designer-1803 brief, developer-1806, designer-1821 audit, tester-1826 verify); `Sources/Features/Intro/IntroView.swift` + `IntroTourPages.swift` + `WhatsNewView.swift` (trạng thái hiện tại); `Sources/Features/Animation/Motion.swift`; `Sources/Design/Components.swift` (Announcer); `Sources/Theme.swift` + `Sources/Design/Tokens.swift`; `Tests/ContrastTests.swift`; `Resources/Localization/copy/copy.json` + 4 bảng `.strings`; `docs/features/intro.md`; `docs/user-guide/`; `project.yml`; `Sources/App.swift`.
- **Lệnh check tự chạy:** `python3 -I scripts/gen-copy.py --check` → ok (566 keys); `bash scripts/test.sh` nguyên bộ → exit 0, **all green**, `Executed 1066 tests, with 0 failures` (37.7s), copy tables 566 keys khớp, localization literals ok.

---

## A. Pager — kiểm từng chỗ

| Điểm kiểm | Evidence | Kết quả |
|---|---|---|
| `goTo` clamp + guard + `direction` đặt trước `withAnimation` | `IntroView.swift:228-242`: `min(max(target,0),pageCount-1)`, `guard next != currentPage`, `direction = ...` rồi mới `withAnimation` | Đúng, đúng thứ tự brief đề phòng trượt ngược hướng |
| Hai nhánh Enter có đồng thời 2 `.defaultAction` không | Trang 1–3: chỉ nút Next mang `.defaultAction`, `escapeTwin` (`:172-179`) chỉ mang `.cancelAction`. Trang 4: chỉ `IntroCloseButton` (có `.defaultAction` + twin `.cancelAction` nội bộ `:354-381`), `escapeTwin` không được add ở nhánh này | Không trùng ở trạng thái ổn định. Xem residual R1 bên dưới |
| Esc twin trùng lấp không | Cùng cấu trúc if/else như trên — mỗi thời điểm ổn định chỉ một `.cancelAction` | Không trùng |
| Mũi tên ẩn ảnh hưởng layout/VoiceOver không | `arrowKeys` (`:207-219`) đặt trong `.background`, `.frame(width:0,height:0)` + `.opacity(0)` + `.accessibilityHidden(true)` — background không tham gia layout | Không ảnh hưởng |
| `.id(currentPage)` reset `pageShown` từng trang | `page` (`:150-163`) mang `.id(currentPage)`; mỗi trang là view mới nên `@State pageShown` về false và `onAppear` chạy lại stagger | Đúng |
| `markPulse`/`markDrift` tăng đơn điệu khi spam click | `Pulse`/`Drift` (`Motion.swift:20-36, 103-118`) dùng `sin(2π·phase)`, nghỉ tại identity ở mọi số nguyên; `+= 1` trong `withAnimation` đơn điệu, không cần timer/reset; thêm nữa còn gate `!reduceMotion` ở `:239-241` | Ổn |

## B. Memory / lifecycle

- `windowWillClose` vẫn `Self.shared = nil` (không đổi). `show()` (`:476-480`) tạo lại `IntroWindow()` → cửa sổ mới + `IntroView` mới → `@State currentPage = 0`. Mở lại từ menu (Help → "Hướng dẫn sử dụng…", `App.swift:588`) luôn bắt đầu từ trang hero. **Đúng như kỳ vọng.**

## C. Ruling các quyết định của Designer audit (1821) + FIX của PM (4c62f123)

- **FIX mục 4 (đưa mark vào khối căn giữa của stage):** diff `4c62f123` khớp đúng spec audit — `mark` nằm trong `VStack(spacing: Theme.Space.lg) { mark; page }` bên trong cặp `Spacer`, **ngoài** `page` nên không mang `.id(currentPage)` và không `.transition`, stage giữ `.clipped()`. Đối chiếu file hiện tại `:80-103` xác nhận. Không có gì để đảo lại.
- **ACCEPT #1 (mũi tên clamp thay vì `.disabled`):** hợp lý — nút ẩn bị disable có thể rớt `keyboardShortcut`; hành vi người dùng thấy y hệt (→ ở trang 4 là no-op nhờ guard, không đóng cửa sổ). Giữ.
- **ACCEPT #2 (mark giữ khung 88×88, thu bằng `scaleEffect(0.58)`):** tránh layout jump; giữ.
- **ACCEPT #3 (CTA cuối `expands: false`, natural width):** nhãn ở cả 4 biến thể đã đủ rộng so với nút Next (`minWidth: 112`); giữ.
- **`WhatsNewView` không đổi 1 pixel:** xác nhận — `IntroCloseButton` thêm `expands` với default `true`, call site `WhatsNewView.swift:38-39` không truyền → giữ `maxWidth: .infinity`; `IntroHeader`/`IntroItemCard`/`Staggered`/`IntroWindowChrome` vẫn nguyên trong file và không bị diff chạm logic.

## D. Copy

- Diff `copy.json` của `be65fa8c`: `+40/-0` (tự đếm `grep -c '^-[^-]'` = 0, cả 4 bảng `.strings` cũng 0 dòng xoá) → **10 key `briefing.*` cũ nguyên văn 100%**, khớp khẳng định của Tester.
- 4 key mới đủ 4 biến thể (standard/agent × en/vi) ở cả `copy.json` và 4 bảng `.strings`; `%d` đúng thứ tự: step `"Step %d of %d"` / `"Phase %d of %d"` / `"Bước %d/%d"`, dot `"Page %d of %d"` / `"Trang %d trên %d"`.
- Giọng agent nhất quán với persona đặc vụ của các key lân cận (`"Proceed"`, `"Xem tiếp"`, `"Vào việc thôi"` so với `briefing.action.cta` agent `"Vào việc thôi"`). `briefing.page.step` agent-vi dùng `"Bước %d/%d"` giống standard — trung tính, chấp nhận được, không phải lỗi.
- `gen-copy.py --check` tự chạy lại: `ok copy tables match the JSON (566 keys)`.

## E. Accessibility & contrast

- Chấm trang có `accessibilityLabel` từ `briefing.page.dot` với args `[index+1, pageCount]` + `.accessibilityAddTraits(.isSelected)` ở chấm hiện tại (`:190-213`); tiêu đề cả hai loại trang đều `.accessibilityAddTraits(.isHeader)` (`IntroTourPages.swift:27, :84`).
- `Announcer.say` (`:244-248`) chỉ chạy khi trang thực sự đổi (guard trong `goTo`), mỗi lần đúng một announcement `"Trang n trên 4. <tiêu đề>"` — không spam, đúng pattern đã dùng toàn app (`Components.swift:84-99`, priority high trên mainWindow).
- `Theme.Colors.ash.opacity(0.55)` viết cùng dòng với `.fill(` nên qua gate `ContrastTests.testLowContrastTokensAreNotUsedAsForeground` (`Tests/ContrastTests.swift:255-276`); bằng chứng thực thi: full suite xanh 1066/0 trong đó có ContrastTests.

## F. Docs

- `docs/features/intro.md` mục 2 mô tả đúng tour mới và đúng code hậu-fix ("DuckMark đứng trên thẻ trong cùng một khối được căn giữa… nằm ngoài khung lật trang"). Tôi đã tự kiểm mọi line ref in trong doc: `IntroView.swift` footer `:133`, pageDots `:190`, goTo `:228`, `recordLaunchLineage` `:453`, `showIfDue` `:461`, `show` `:476`, `IntroWindowChrome` `:405`, `host` `:418`, `clampedSize` `:431-435`, `Staggered` `:384-399`, `IntroWindow` `:441`, `contentSize` `:443`; `IntroTourPages.swift` `:5/:12/:41/:57/:101/:112`; `copy.json` `:892/:1012/:1092/:1102/:1112/:1122/:1132`; `App.swift` `:588/:589/:695/:696/:699` — tất cả khớp. Không phát hiện khẳng định sai.
- `docs/user-guide/` không trích chuỗi `briefing.page.*` nào (grep xác nhận; chỉ `docs/features/shared.md` nhắc `menubar.menu.briefing` — key cũ không đổi). Không bị ảnh hưởng.
- Clean-room: `git show` cả hai commit, grep `-i viaduct` = 0 cả hai. Commit message conventional, không AI reference.

## G. Residual risks

- **R1 (thấp):** trong ~150–300 ms cross-fade của `primaryAction` khi đổi nhánh (Next ↔ CloseButton ở trang 3↔4), cả hai view cùng tồn tại nên thoáng qua có 2 `.defaultAction`/2 `.cancelAction` trong hierarchy; bấm đúngrada Enter/Esc vào khoảnh khắc đó có thể chọn nhánh kia. Tự hết sau transition, không crash, không sai trạng thái — không chặn ship.
- **R2 (trung bình-thấp):** chưa có ai render trực quan bằng mắt cả 4 trang trong wave này (Developer mới kiểm bằng accessibility: trang/dots/CTA hoạt động; Tester không chụp được). Toán chiều cao trên giấy đều thoáng (cụm hero agent mode ≈ 280 pt, cụm thẻ bước ≈ 330 pt so với ~544 pt hữu dụng; cửa sổ thấp thì `clampedSize` + ScrollView cho mark và page cuộn cùng nhau, footer cố định không bị cắt). Khuyến nghị PM tự mở 1 lần bằng mắt trước khi publish — thực hành tốt, không phải gate.
- **R3 (thấp):** không có unit test cho logic view của tour (chỉ `IntroDecision`/`IntroRecords` có test) — chấp nhận được với SwiftUI pager, đã có build xanh + kiểm tay bằng AX.

## Kết luận các vai trước

Designer audit 3 ACCEPT + 1 FIX và Tester PASS 9/9 đều được QC xác minh lại bằng chứng độc lập (đọc code + tự chạy `gen-copy --check` + tự chạy nguyên bộ `scripts/test.sh` xanh 1066/0). Không phát hiện gì cả 4 vai bỏ sót có mức blocker.

**VERDICT: SHIP** — không kèm điều kiện chặn. Khuyến nghị (không bắt buộc): PM lướt bằng mắt 4 trang một lần ở cả hai mode trước khi publish.

Status: DONE
Summary: QC audit read-only wave 2 (be65fa8c + 4c62f123): pager, lifecycle, copy, a11y, docs đều khớp spec và bằng chứng; tự chạy lại test.sh xác nhận 1066/0 fail, gen-copy 566 key. Verdict SHIP, residual chỉ có 3 rủi ro thấp (transient double-shortcut, chưa eyeball tay, không unit test cho view).
Concerns/Blockers: Không có blocker. R1 transient double defaultAction trong cross-fade footer; R2 nên eyeball 4 trang bằng mắt một lần trước publish; R3 tour view không có unit test.
