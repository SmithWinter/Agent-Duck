# QC ruling — pre-publish 3.0.13-beta (261209-1514)

Vai trò: QC read-only (`mistral-large-4-0`, thinking medium). Phạm vi: `v3.0.12-beta..HEAD` (58 commit). QC tự đọc lại 3 report, toàn bộ 11 diff fix, source hiện tại của mọi site, `project.yml`, và tail gate log. Nguyên văn phán hồi của QC:

---

## 1. Chấm 11 fix commit

| Commit | Verdict |
|---|---|
| `124a9b4` claim checking alert before presenting | **OK** — diff khớp fix đề xuất của Developer: `checkAlert = alert` trước `presentSheet`, completion guard `checkAlert === alert`, `dismissCheckAlert` kết thúc cả sheet path lẫn modal path (`stopModal` + `orderOut`). 3 test pin. Giải F1 ship-blocker. |
| `498a1e9` clear update mark on decline | **OK** — `onDeclineFoundUpdate` wire từ `Updater` (chủ cờ) vào driver; fire trên `.skip`/`.dismiss`, không trên `.install`. Giải F5. 2 test. |
| `1e5fe44` one scroll region in FeedbackSheet | **OK** — đúng MỘT `ScrollView` còn lại; 2 inner scroller giờ là preview `.frame(height:) + .clipped()`. Giải F3. |
| `1df6f4c` keep the log cursor mounted | **OK** — Cursor render vô điều kiện với opacity/a11y hidden/`.id(shown.count)`. Giải F7. |
| `edaaf3f` pin the feed a fresh install resolves to | **OK** — thay tautology bằng `Updater.feedURL(...) == official` + guard `XCTAssertNotEqual(betaFeed, official)`. Giải F6. |
| `923be7f` docs point at live files | **OK** — bỏ row ExtensionGlyph, HistoryIcon đúng path, `recentItem :261` anchor đúng. Giải F4. |
| `836d3de` disabled primary neutral state | **OK** — hết `.opacity(0.4)` cả nút; disabled = untinted glass (26) / `surfaceElevated` + hairline (15–25) + label `ashText`. Giải Designer F1/Question 2. |
| `1def8b2` settings cards on solid surface | **OK** — `RaycastCard(padding: 0, glass: false)` + doc comment lý do AA. Option (b) của Question 1: card, test, spec cùng nói `surface`. Giải F2. |
| `9f8fb76` primaryText on primary tint | **OK** — cả 2 site verified. Giải Designer F3. |
| `0d3179d` update-log sheet on canvas | **OK** — `.background(Theme.Colors.canvas)` tại TerminalLogView.swift:198. Giải Designer F4. |
| `1b38d6c` keep the RM fade on welcome | **OK** — `scaleEffect(settled || reduceMotion ? 1 : 0.85)` + entrance qua `Theme.Motion.pick`; hết shortcut. Giải Designer F5. |

## 2. Ruling 5 objection của Developer — tất cả ACCEPT

1. No-window update path — chấp nhận resolution (`124a9b4` cause-aligned, invariant pin bằng test). Reproduce live menu-bar: post-tag manual check.
2. Contrast test đo trắng — chấp nhận Option (b): mạnh hơn sửa test sang `surfaceCard` vì còn bỏ regression AA thật trên 15–25.
3. Nested scrollers — chấp nhận.
4. pbxproj hand-edit (wave 3) — superseded: `project.yml:318` glob `Tests`; 2 commit mới chỉ đụng pbxproj với entry generated chuẩn; gate log mở đầu bằng `xcodegen` mới. Không drift.
5. Result alerts app-modal khi có window — chấp nhận là deferral có chủ đích, không phải blocker beta này; phải vào backlog wave 4 như một quyết định thiết kế có ý thức.

## 3. Ruling disposition của Designer — ACCEPT tất cả

3 SHOULD-FIX + 2 NICE-TO-HAVE áp dụng đúng; F6 defer đúng (không thêm `.font(.system)` nào trong range; đụng 16 file giờ là churn — wave 4).

## 4. Evidence gap (trạng thái mid-run) — CHẤP NHẬN cho tag

Cặp 1418 cover main window 2 mode, không che, Designer-verified, thay cặp 1405 bị che. Các trạng thái chưa chụp (log panel mid-download, DeliveredCard mở, Settings Light) được code-verify bởi 2 người đọc độc lập + test pin geometry. Tag beta tồn tại đúng để daily user xác nhận mid-run ngoài thực địa — post-tag manual capture là follow-up đúng, không phải NO-SHIP blocker.

## 5. Process note (Tester 2 lượt) — CHẤP NHẬN

Chuỗi bằng chứng thật, QC tự verify lại: lượt 1 báo 28/28 narrow; PM chạy gate trực tiếp (log 5112 dòng: `xcodegen` → `** TEST SUCCEEDED **` → 1037 tests, 0 failures → `all green`); lượt 2 verify 6 assertion còn lại, QC spot-check lại trong tree. Hai lượt, một bản ghi nhất quán.

## 6. Remaining risks (post-tag)

- F1 no-window path chưa có live reproduction — user chạy lại menu-bar check với app khác frontmost sau khi tag.
- `onScrollGeometryChange` vs `onChange(shown.count)` order-dependence trong log reveal: threshold 24pt hấp thụ 1 tick trên giấy nhưng chưa chạy.
- `RaycastTertiaryButtonStyle` (Theme.swift:391) vẫn `.opacity(0.4)` cả nút khi disable — nhẹ hơn primary nhiều, Designer không flag; wave 4.
- Result alerts app-modal (objection 5) + nợ font `.system` (F6) — wave 4.

## Verdict: **SHIP** cho tag `3.0.13-beta**

11/11 fix OK; 5 objection + mọi disposition chấp nhận kèm bằng chứng; gate xanh 1037 tests trên cây cuối; các mục mở đều là deferral có chủ đích và post-tag manual check — đúng cái beta tồn tại để lộ ra.

Status: DONE
Summary: Audited the full v3.0.12-beta..HEAD range read-only: all 11 pre-publish fix commits verified OK in diff and current source, all Developer objections and Designer dispositions accepted with evidence, gate log independently confirmed green (1037 tests, all green). Verdict SHIP for 3.0.13-beta.
Concerns/Blockers: None blocking. Post-tag manual checks: live no-window update-check reproduction, mid-run log-panel/DeliveredCard/Light-mode capture by the daily user; wave-4 backlog: app-modal result alerts, tertiary disabled opacity, .font(.system) debt.
