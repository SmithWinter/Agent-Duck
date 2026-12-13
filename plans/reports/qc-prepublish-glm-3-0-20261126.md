---
title: "Pre-publish QC 3.0 — GLM 5.3 (read-only) trên các fix DeepSeek 1983623/b6fddb4/23913c0"
status: final
created: 2026-11-26
auditor: GLM QC (read-only — không sửa code, không commit, không push)
executor-report: plans/reports/prepublish-deepseek-3-0-20261126.md
previous-qc: plans/reports/qc-phase2a-glm-20261126.md (F1–F6), plans/reports/qc-phase2b-glm-20261126.md (P1, N1–N6)
scope: git diff b44ae3b..23913c0 -- Sources/ Tests/ docs/ (3 commit executor), đọc tại HEAD 9222d5b
---

# Pre-publish QC 3.0 — verdict: SHIP

Audit read-only toàn bộ diff của executor (`1983623` palette fix, `b6fddb4` queue column
rule, `23913c0` docs) trên nền b44ae3b, đối chiếu report
[prepublish-deepseek-3-0-20261126.md](/Users/merlindumbledore/Projects/Vibeduck/plans/reports/prepublish-deepseek-3-0-20261126.md).
HEAD lúc audit là `9222d5b`; hai commit sau `23913c0` (`b6179f5`, `9222d5b`) chỉ thêm
file trong `plans/` — **code tại HEAD trùng byte code executor đã test**, nên mọi kiểm
chứng tại HEAD có giá trị cho cả ba commit fix.

## 1. Chấm từng fix

### D1 (1983623, palette chạy lệnh greyed từ bàn phím) — ĐẠT

- **Fix đúng chỗ.** Quy luật về data thuần trên registry:
  [CommandRegistry.swift:57](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/CommandRegistry.swift#L57)
  `runTarget(_:index:)` — chỉ trả lệnh khi `indices.contains` **và** `isEnabled()`;
  [CommandRegistry.swift:65](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/CommandRegistry.swift#L65)
  `movedSelection(_:from:step:)` — quét `1...count`, modulo hai chiều
  (`((start + offset * step) % count + count) % count`, step ±1 nguyên tố cùng count nên
  quét đủ mọi chỉ số đúng một lần), giữ nguyên index khi không còn hàng nào chạy được.
  View handler chỉ còn lời gọi mỏng
  ([CommandPalette.swift:113-120](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/CommandPalette/CommandPalette.swift#L113)).
- **Parity với click kiểm trực tiếp:** row render `.disabled(!enabled)`
  ([CommandPalette.swift:150](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/CommandPalette/CommandPalette.swift#L150))
  — Return giờ đồng ý với click trên cùng một điều kiện `isEnabled()` mà cả hai cùng đọc.
- **Pre-fix đúng như report mô tả:** diff cho thấy handler cũ
  `if filtered.indices.contains(selection) { run(filtered[selection]) }` không hề hỏi
  `isEnabled`, và `(selection ± 1 + count) % count` có thể đáp lên hàng greyed.
- **Test pin thật:** `testReturnOnlyRunsAnEnabledCommand` chặn đủ nhánh (hỏa, out-of-range
  hai chiều, list rỗng); `testArrowsStepOverDisabledCommands` pin nhảy qua và wrap cả hai
  đầu; `testArrowsKeepTheSelectionWhenNothingElseCanRun` pin hành vi "đứng yên". Cả ba
  fail chắc chắn trên handler cũ.
- **Không regression mới:** Esc path, `onChange(query) → selection = 0`, `onAppear` reset
  đều nguyên; `@Environment(\.dismiss)` bị xoá đã kiểm là thật sự không dùng nữa trong
  file. Calls `isEnabled()` từ local key monitor nằm trên main thread — không có vấn đề
  actor.

### D2 (1983623, search tiếng Việt không dấu) — ĐẠT

- **Fix đúng chỗ, hai phía cùng fold:**
  [CommandRegistry.swift:34-41](/Users/merlindumbledore/Projects/Vibeduck/Sources/Core/CommandRegistry.swift#L34)
  `.caseInsensitive, .diacriticInsensitive, .widthInsensitive` với locale `vi_VN`, cộng
  `đ → d` thủ công vì Unicode coi `đ` là chữ cái độc lập (hợp lý: `.folding` chỉ gập
  `Đ → đ`, không đụng được tới `đ`). Query và title qua cùng một `fold` nên so sánh
  đối xứng.
- **Test có negative control:** `testMatchIgnoresVietnameseAccentsAndCase` khớp `cai dat`
  / `DAT` / `nhat ky` / `lien ket`, chặn `cai xep` — không phải test luôn-xanh. Tôi đã
  chạy lại: pass trên máy này.
- **Không regression:** guard query rỗng vẫn match-all, đường `filter` không đổi; diff
  không đụng `Resources/` (stat xác nhận), bảng copy không đảo lộn.

### D3 (b6fddb4, panelTakesColumn — thu nửa còn dở của F1-2a/P1-2b) — ĐẠT

- **Predicate kiểm nhánh-cạnh-nhánh, neutral từng dòng.** View cũ:
  `guard isPanelVisible; if isRunning || needsXcode → true; phase == .idle &&
  inputPath.isEmpty && !storeDownloading`. Hàm pure mới
  ([ConversionQueue.swift:158-168](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/ConversionQueue.swift#L158)):
  `inputPicked: !inputPath.isEmpty` được truyền vào rồi phủ định trong rule
  (`!inputPicked ⇔ inputPath.isEmpty`) — **bảng chân lý trùng khớp ở mọi nhánh**, kể cả
  biên `needsXcode && phase != .failed`. View giờ là một-expression read
  ([UserModeView.swift:230-237](/Users/merlindumbledore/Projects/Vibeduck/Sources/UserModeView.swift#L230)).
- **Flow test đi qua đường thật, đúng chỗ mutation từng fail.**
  `testFinishedBatchKeepsTheColumnOnlyWhileTheFlowIsReset` chạy batch 2 mục thật qua
  `start()` → `runNext` → `finish()`, rồi assert đúng hai dòng executor đã quote trong
  mutation run — tôi đã mở file xác nhận `vm.phase == .idle` nằm ở dòng 503 và
  `columnTakesBatch` ở dòng 504 của
  [ConversionQueueFlowTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ConversionQueueFlowTests.swift#L503).
  Helper `columnTakesBatch` đọc đúng nguồn view đọc (`queue.isPanelVisible`, `vm.needsXcode`,
  `vm.phase`, `vm.options.inputPath`, `WebStoreDownloadState.shared.isDownloading` —
  và `storeDownload` của view chính là `@ObservedObject WebStoreDownloadState.shared`).
  Mutation của executor (đảo điều kiện reset trong `finish()`) sẽ fail đúng hai dòng đó
  trong khi test cũ queue-level giữ xanh — đúng bản mô tả blind spot; báo cáo là trung
  thực, không cần lặp lại mutation vì read-only.
- **Rule tests phủ đủ:** 5 test mới trong
  [ConversionQueuePanelTests.swift](/Users/merlindumbledore/Projects/Vibeduck/Tests/ConversionQueuePanelTests.swift)
  pin running, Xcode gate, batch xong, nhường chỗ cho single run (6 tổ hợp phase/picked/
  downloading), và never-without-batch (2 × mọi ConvertPhase).
- **Không regression:** public reading `isPanelVisible`/`showsWorkspaceGrid` giữ nguyên
  vị trí dòng (128/131/139/144 — docs anchor khớp grep); live-region
  `value: showsQueuePanel` không đổi ngữ nghĩa vì predicate tương đương.

### D4 (23913c0, docs anchors/counts) — ĐẠT

Tôi tự chạy từng khối verification trong docs bằng grep tại HEAD, **khớp tuyệt đối**:

| Khối kiểm | Docs claim | Kết quả grep |
|---|---|---|
| batch-convert.md block 2 | 67, 82, 231, 291, 346, 374, 404 | đúng từng số |
| batch-convert.md block 3 | 128, 131, 139, 144, 158 | đúng từng số |
| Bảng file ConversionQueue (16 anchor) | 6, 67, 79, 82, 128, 131, 139, 144, 158, 170, 176, 231, 269, 275, 282, 291, 307, 317, 346, 374, 404, 412, 475 | đúng từng số |
| UserModeView anchors | actionColumn 198, showsQueuePanel 230, handleDrop 727, startBatch 776 | đúng |
| keep-settings.md | App.swift:422, ConversionQueue.swift:392 | đúng |
| command-palette.md | `"palette\.'` count 5; gen-copy 477 keys | đúng; `ok ... (477 keys)` |
| shared.md :231-282, convert-extension :231 | start→discardParkedBatch nằm trong range | đúng |

Ghi chú riêng: 477 là con số đúng cho bảng hiện tại (What's New rewrite xóa 4 key);
plan.md vẫn ghi 481 — xem O6.

## 2. Ruling các OBJECTIONS

| # | Nội dung | Ruling | Căn cứ |
|---|---|---|---|
| O1 | Gate card trồi lại sau Close ở batch dừng Xcode gate | **Đúng là intended, không chặn ship** | Comment chủ đích tại `finish()` ([ConversionQueue.swift:455-459](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/ConversionQueue.swift#L455): "The Xcode gate has to stay on screen; anything else goes back to the empty card"); `dismiss()` chỉ xoá `items`/`stopReason`, và `cardContent` nhánh `.failed where vm.needsXcode` render gate card là hậu quả trực tiếp của chủ đích đó. PM ruling "intended" khớp code. UX polish còn mở nhưng không phải bug |
| O2 | Esc (`cancelAction` của nút Close) khi có sheet khác mở | **Info, chỉ kiểm tay được** | Hành vi sheet-key của SwiftUI phụ thuộc phiên bản macOS; đúng như carry-over F3-2a. Không thể kết luận từ code |
| O3 | ⌘K inert khi Feedback sheet đang mở (2 sibling `.sheet` + 1 trên `Color.clear`) | **Cấu trúc xác nhận, nhưng là info/by-hand** | Xác nhận [App.swift:647/650/654](/Users/merlindumbledore/Projects/Vibeduck/Sources/App.swift#L647): `.sheet(feedback)`, `.sheet(palette)` cùng host, `Color.clear.sheet(chromeImport)`. Một sheet mỗi lúc là hành vi SwiftUI phổ biến — khả năng ⌘K chết trong trạng thái đó là có thật; đưa vào checklist kiểm tay, không chặn ship |
| O4 | `titles()` đọc trong `row` → render O(n²) trên ~13 hàng | **Info, không chặn** | Xác nhận `titles` là computed property gọi `registry.commands` (rebuild mỗi access), `row` đọc `titles[command.id]` 2 lần. Vô hình ở quy mô hiện tại; đáng nhớ khi command bắt đầu làm việc thật trong `isEnabled` |
| O5 | `CommandRegistry`/`CommandPaletteState` dùng `private init()` trái quy ước singleton injectable của AGENTS.md | **Info — lệch quy ước có thật, đã được mitigation** | Đọc trực tiếp: cả hai đều `private init()`. AGENTS.md yêu cầu singleton *mới* có init injectable; hai singleton này sinh ở 3.0 nên lệch là thật. Bù lại toàn bộ hành vi cần test đều là static `nonisolated` thuần — testability không mất. Không chặn ship; nên điều chỉnh ở đợt dọn kế tiếp |
| O6 | Count key stale ở docs khác + plan.md | **Info, đúng như khai báo — việc chữa thuộc về PM lúc bump release** | Grep xác nhận: language.md:104, keep-settings.md:109, setup.md:94, migration.md:88, store-button.md:89 nói 473; intro.md:96 nói 477; plan.md:3 nói 481 keys/782 tests. Thực tế 477 keys/792 tests. Pre-existing, ngoài scope 3 commit; plan là stateful record nên executor không sửa là đúng |
| O7 | Geometry 760×600 hai mode × hai appearance | **Info, carry-over, chỉ tay được** | Không có gì trong 3 commit đụng geometry; rủi ro nguyên vẹn từ F5-2a/N6-2b |

Không objection nào ở mức chặn ship. O1—one issue từng chờ PM — đã khép bằng ruling
"intended" và code xác nhận ruling đó.

## 3. Kiểm chứng QC tự chạy (đọc-only)

`/Applications/Agent Duck.app` **không đang chạy** lúc audit (pgrep trống) nên chạy
xcodebuild là an toàn; argument testhost vẫn được truyền đúng yêu cầu của AGENTS.md.
Suite đã được executor chạy xanh (792 pass) và lần này QC **chạy lại được đầy đủ** —
không phải chấp nhận theo quote:

```
$ python3 -I scripts/gen-copy.py --check
ok copy tables match the JSON (477 keys)

$ xcodebuild test ... -only-testing:{CommandPalette,ConversionQueuePanel,ConversionQueueFlow}Tests
** TEST SUCCEEDED **  Executed 46 tests, with 0 failures (0 unexpected) in 3.224 s

$ xcodebuild test ... (full suite, tại HEAD 9222d5b)
** TEST SUCCEEDED **  Executed 792 tests, with 0 failures (0 unexpected) in 29.809 s
```

- 792 = 782 (b44ae3b) + 10 test mới (5 panel rule + 3 palette keyboard + 1 accent +
  1 column flow) — số học khớp report executor.
- Engine suite **không cần chạy lại**: diff của cả 3 commit không đụng file nào dưới
  `Engine/` (stat xác nhận), executor báo 279 pass không đổi là nhất quán với scope.
- Diff sạch quy ước: không xuất hiện tên đối thủ, không claim notarization
  (grep toàn diff: trống).
- QC không sửa code, không tạo file ngoài báo cáo này, không git add/commit/push.

## 4. Remaining risks (giao cho PM trước/khi publish)

1. **By-hand, phải làm trước publish:** (a) Esc có dismiss panel khi một sheet khác
   đang mở (O2/F3-2a); (b) ⌘K có sống khi Feedback sheet đang mở (O3); (c) geometry
   760×600 grid + panel, 2 mode × 2 appearance (O7/F5-2a/N6-2b).
2. **Doc refresh khi bump version:** plan.md status line (481 keys/782 tests → 477/792)
   và 5 doc cũ còn "473 keys" (O6) — việc của PM lúc viết changelog, không phải blocker.
3. **Nợ kỹ thuật nhỏ, không chặn:** `private init()` của hai singleton (O5), render
   O(n²) của palette (O4), `runningSubtitle` "Converting…" khi pill còn "Preparing…"
   và comment stale của `announceProgress` (N2/N3-2b).
4. O1 đã đóng bằng ruling intended; nếu sau này user vẫn phản ánh, cân nhắc "Close luôn
   reset flow" như cải thiện UX, không phải bug.

## 5. Verdict

**SHIP.** Cả ba fix đều đúng chỗ, không tạo regression nào mà tôi tìm thấy, test mới
pin đúng hành vi (D3 pin đúng chỗ mutation từng lọt), docs anchors khớp grep tuyệt đối,
và full app suite 792/0 fail được QC chạy lại trực tiếp tại HEAD. Không còn finding
nào mức chặn; các mục còn mở thuộc về by-hand checks và doc refresh vốn đã có trong kế hoạch
của PM.

---

Status: DONE
Summary: SHIP cho 3.0 pre-publish — D1/D2/D3 chấm đạt (predicate D3 tương đương view cũ ở mọi nhánh, flow test đi qua đường thật và khớp dòng mutation quote), D4 khớp grep tuyệt đối, O1 xác nhận intended bằng code, không objection nào chặn ship; QC tự chạy lại được (app không chạy): gen-copy 477 xanh, focused 46/0, full suite 792/0 tại HEAD.
Concerns/Blockers: Không blocker. Còn mở cho PM: 3 kiểm tay trước publish (Esc-routing, ⌘K dưới Feedback sheet, geometry min-size 2 mode × 2 appearance), refresh count key 473/481 → 477 và plan status (O6), cùng các nợ nhỏ O4/O5/N2/N3 đã ghi ở §4.
