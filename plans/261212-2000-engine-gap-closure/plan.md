# Đóng gap engine theo SWOT — cải thiện điểm yếu ta, học thế mạnh họ bằng evidence

Status: approved 2026-12-12 · Owner: controller (PM) · Phase 0 xong; Phase 1: evidence tài liệu Apple xong ([report](../reports/evidence-261212-2000-phase1-safari-facts.md)), thí nghiệm measured (1b) còn

Nguồn điều tra: ba report
[comparison-261212-1952](../reports/comparison-261212-1952-viaduct-3-0-0-vs-vibeduck-engine.md),
[comparison-261212-1954](../reports/comparison-261212-1954-viaduct-macos-handling-vs-engine.md),
[swot-261212-1959](../reports/swot-261212-1959-viaduct-vs-vibeduck-engine.md).
Mọi mục "học thế mạnh bên họ" đều hiểu là học **năng lực**, rồi tự viết từ nguồn
Apple — không phải port implementation (C3), kể cả với quyền ak-xia đã cho.

## Outcome

1. ADR-0005 có mục amendment ghi việc maintainer cho phép đối chiếu README đối
   thủ ngày 2026-12-12, kèm ranh giới vẫn còn nguyên.
2. Mỗi thế mạnh muốn học được biến thành bản ghi evidence độc lập (tài liệu
   Apple/WebKit, hoặc thí nghiệm trên extension thật tái lập được) **trước khi**
   có một dòng code engine.
3. Shim breadth: routing `storage.sync`, stub nhóm API không tồn tại trên Safari,
   backfill `chrome.i18n`, dựng lại `commands.getAll` — mỗi mục là bản ghi
   registry/ma trận + fixture; pass-rate trên corpus thật không giảm.
4. Staging drop dev cruft (`.map`, `.ts`, README, lockfile, store metadata)
   nhưng giữ nguyên mọi file mà `ReferencedPaths` thu thập.
5. Nút toolbar trên Safari 26: chỉ làm nếu Phase 1 xác nhận được fact từ nguồn
   độc lập; thiết kế là của ta, không theo hai đường của bên kia.
6. Analyzer trước convert hoàn thành theo đúng Giai đoạn F đã track
   ([architecture/migration.md](../../docs/architecture/migration.md) §8) —
   kế hoạch đó là owner của phần việc này, không duplicate ở đây.
7. Corpus: 5 ERROR rút về 0; ngân sách DMG (~25 MB) đo lại sau engine native.

## Constraints / non-goals

- C3 giữ nguyên phần cấm copy: không đọc source của đối thủ, không copy code,
  comment, cấu trúc file. **Delegater trong mọi wave không được mở repo đó** —
  mọi bằng chứng từ Apple/WebKit/extension thật. Điều này ghi vào brief của
  từng delegate.
- C2: shim là chuỗi JS trong source Swift (pattern `NativeMessagingShim`),
  không bundle runtime ngoài.
- C10: mọi degradation shim gây ra phải vào report với diffBytes đo thật.
- C11: mỗi phase đụng đầu ra convert phải có batch-test store mới trước khi
  chấm xong.
- Non-goal: mảng dev-tool (`--temp-load`, `--ci`, `--open-xcode`) — sản phẩm là
  app cho người dùng cuối và C1 đã tách Xcode khỏi đường convert.
- Non-goal: iOS (cổng quyết định D1, câu hỏi cuối plan), Firefox, notarization
  (wave riêng).
- Defer có chủ ý: `--min-safari` cấu hình được — chưa có nhu cầu người dùng
  nào ghi nhận; mở lại khi có evidence.

## Ánh xạ SWOT → phase

| Mục SWOT | Phase |
|---|---|
| Yếu: shim hẹp / Mạnh họ: shim breadth | 1, 2 |
| Yếu: chưa xử lý toolbar Safari 26 / Mạnh họ: hai đường revive | 1, 4 |
| Yếu: cruft vào appex / Mạnh họ: drop cruft giữ runtime asset | 3 |
| Yếu: analyzer chưa có / Mạnh họ: `--analyze --json` autoFixed+shimmed | 5 |
| Yếu: 5 ERROR corpus, DMG budget chưa đo | 6 |
| Mạnh họ: iOS | D1 (quyết định, chưa vào plan này) |
| Mạnh họ: dev ergonomics, multi-input URL | non-goal (có sẵn ở app: ExtensionDownload, ToolchainProbe) |

## Phases & file ownership

| Phase | Việc | Files | Cổng |
|---|---|---|---|
| 0. ADR amendment | Ghi nhận quyền đọc README đối thủ + ranh giới còn lại | `docs/adr/0005-license-path.md` | không — docs-only |
| 1. Evidence | Thí nghiệm + nguồn cho: Safari 26 `action.onClicked`/`commands.onCommand`; `storage.sync`; `identity`/`notifications`/`tabGroups`/`debugger`/`offscreen` trên Safari; `use_dynamic_url`; `background.type module` | `docs/specs/compatibility-model.md` (dòng mới + evidence + confidence), `Engine/Tests/Fixtures/` (chỉ để tái lập thí nghiệm) | không đổi output — không cần C11 |
| 2. Shim breadth | Shim mới theo pattern `NativeMessagingShim` (marker idempotent, IIFE ES5, defineProperty fallback, install cả `chrome` lẫn `browser`); bản ghi registry + fixture từng mục | `Engine/Sources/EngineCore/` (shim mới + wiring `TransformRunner`), `Engine/Sources/EngineQuirks/Registry.swift`, `docs/specs/`, `Engine/Tests/` | C11 batch-test |
| 3. Staging cruft | Drop cruft trừ whitelist `ReferencedPaths`; đo kích thước appex trước/sau trên corpus | `Engine/Sources/EngineCore/Plan.swift`, `Engine/Sources/EngineManifest/ReferencedPaths.swift` (chỉ đọc) | C11 batch-test |
| 4. Toolbar Safari 26 | Chỉ chạy nếu Phase 1 xác nhận fact; thiết kế riêng từ đầu, verify trên extension thật | `Engine/Sources/EngineCore/`, `EngineQuirks/`, `Engine/Tests/` | C11 batch-test |
| 5. Analyzer (Giai đoạn F) | Theo đúng §8 migration.md, gồm dọn nhánh prose + fixture cũ | files đã liệt kê trong migration.md §8 | theo kế hoạch F |
| 6. Corpus + DMG (song song) | Retry download cho STORE_DOWNLOAD_FAILED; điều tra no-result và PARSE_CHECK_FAILED; đo DMG | `scripts/batch-test.sh`, run mới, ghi số vào `docs/constraints.md` C2 | không đụng convert output |

Thứ tự: 0 → 1 → 2 → 3 → 4 (nếu fact đúng) → 5. Phase 6 chạy song song bất kỳ
lúc nào. Mỗi phase là một wave riêng qua team năm vai trò; Developer
(`deepseek-v4-1-flash-1017`), Tester (`zai-glm-5-3-flash`), QC
(`mistral-large-4-0`); Designer chỉ vào Phase 5 nếu report UI đổi hiển thị.

## Acceptance

- ADR-0005 có mục amendment; C3 trong `docs/constraints.md` nguyên văn.
- Mọi bản ghi quirk/ma trận mới có evidence độc lập, discoveredBy,
  confidence, fixture; test walk-registry xanh; không bản ghi nào trỏ "bên kia
  làm thế".
- Batch-test store mới sau Phase 2/3/4: pass-rate ≥ baseline 93% (76 ext),
  0 blocking, 0 seqGaps; mọi degradation vào report (C10).
- Phase 3: 0 file được `ReferencedPaths` tham chiếu bị mất; appex trung vị
  nhỏ hơn, số liệu ghi vào report wave.
- Corpus run mới: ERROR = 0; DMG đo được ghi vào C2 hoặc ngân sách được điều
  chỉnh có ghi lý do.

## Risk & rollback

- Fact Safari 26 sai → Phase 4 không chạy; chi phí mất chỉ là Phase 1 (đúng
  thiết kế evidence-first).
- Shim làm phình file → cọc budget sẵn có (`budgetBytes` + quy tắc 5%) chặn;
  parse check + idempotency là post-condition đã có test đi kèm.
- Vi phạm clean-room ngược chiều → mitigation: Phase 0 ghi amendment, brief
  delegate cấm mở repo đối thủ, review chéo mỗi wave.
- Batch-test store flaky (2/5 ERROR là lỗi tải) → Phase 6 sửa retry trước khi
  các phase sau lấy baseline mới.
- Rollback: mỗi phase một commit revert được; bản ghi registry revert sạch;
  batch-test trước/sau là bằng chứng không regression.

## Quyết định của maintainer (2026-12-12)

- D1 — iOS: **defer**, rút lại lựa chọn "vẫn ak-xia" ban đầu; mở lại khi có
  bằng chứng nhu cầu người dùng thật. Không có phase iOS trong plan này.
- D2 — **Duyệt nguyên bản**: thứ tự 0 → 1 → 2 → 3 → 4 (nếu fact đúng) → 5,
  Phase 6 song song; các non-goal giữ nguyên.
- D3 — Notarization: **sau khi các phase engine khép lại**, wave riêng, trước
  release kế tiếp.
