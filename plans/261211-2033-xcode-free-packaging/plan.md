---
title: "Bỏ phụ thuộc Xcode khi convert — prebuilt host template (ADR-0007)"
status: PHASE 2 DONE (2026-12-12 09:42) — Developer 7 commit (9f2abaa…32dd5d2) + PM fix findings 1dddcd0, 8307966; Designer audit F1-F3 sửa, F4 cardPicks ruling GIỮ NGUYÊN (QC); Tester P1-P7 PASS + P8 PASS sau fix token contrast (ContrastTests 14/0), batch store n=10 default mới 10/10 (run 20261212-093248); full gate all green EXIT=0 trên cây 8307966; QC SHIP không blocker. Còn hẹn: watch AC3-24h (cron 22:45 ngày 12-12 tự xử, app "VDTest Alpha" giữ ở /Applications tới lúc đó); keep-settings trong Safari UI cần kiểm tay một lần khi dùng thật. Push / version bump chờ maintainer duyệt riêng.
created: 2026-12-11
---

Nguồn quyết định: ADR-0007
([docs/adr/0007-template-packaging.md](../../docs/adr/0007-template-packaging.md)),
nâng hạng từ backlog
[options-261210-1731](../reports/options-261210-1731-xcode-speed-dependence.md)
nhờ bằng chứng LS-garbage và stub bất biến từ wave registration 261210–261211.

## Outcome

Một lần convert không cần Xcode trên máy người dùng: wrapper app/appex được lắp
từ template dựng sẵn trong bundle, ký bằng `codesign`, đăng ký được với Safari.
Convert hạ từ 11–22s xuống ~1–3s và không còn rỉ Launch Services record rác
từ build tree. Đường xcodebuild giữ nguyên sau cờ làm fallback.

## Acceptance criteria

1. `vibeduck-engine <crx> --packaging template --install …` convert thành công
   một extension thật, không gọi `xcodebuild` hay packager (chứng minh bằng
   ScriptedToolchain: hai tool này không được hỏi tới trên nhánh template).
2. `stats.json` ghi `seconds` ≤ 5 cho lần convert template đầu tiên (đường
   native ~1–3s + install/register; hệ số an toàn cho máy chậm).
3. Appex assembled đăng ký được: health check `pluginkit -mAvvv -i <appex-id>`
   thấy record có UUID tươi sau convert, sống qua 24h không bị prune. GHI NHẬN
   2026-12-12: record tươi ECB22706… xác nhận lúc 22:33 ngày 11-12; app test
   "VDTest Alpha" bị xoá khỏi /Applications ngoài phiên làm việc lúc ~18:40 ngày
   12-12 (khoảng 20h sau khi cài, record pluginkit cũng không còn) — mốc 24h
   không đánh giá được nữa, cron theo dõi đã huỷ. Bằng chứng sống còn lại: ba
   lần xác nhận live qua pluginkit ở phase 1 + phase 2 (AC8) và batch store
   10/10; nếu cần mốc 24h đúng chuẩn, cài lại app test và theo dõi lại.
4. `bash scripts/batch-test.sh --packaging template` (hoặc tương đương): 10/10
   extension **thật lấy ngẫu nhiên từ Chrome Web Store** (nguồn mặc định của
   script, theo ràng buộc C11) ok trên đường template. Fixture tự chế không
   tính là bằng chứng.
5. Stub của hai lần convert khác nhau cùng Mach-O UUID với stub trong template —
   chứng minh là lắp, không phải build lại.
6. `lsregister -dump` trước/sau một lần convert template: không thêm record nào
   trỏ path ngoài `/Applications` (không garbage mới).
7. Flag off: hành vi `xcodebuild` mặc định không đổi — full suite
   `bash scripts/test.sh` xanh, không regression.
8. Đường update: convert lại một app đã cài (build bằng xcodebuild) qua nhánh
   template, cùng bundle id — re-sign, keep-settings, health check đều pass.

## Phases

### Phase 1 — Template + assembly sau cờ (chờ duyệt để bắt đầu)

**Files:**

- `project.yml` — target build host template (app + appex universal,
  hardened runtime, entitlements hiện trạng, ad-hoc ký lúc build), staged vào
  `Resources/engine/host-template/` cạnh engine binary; stamp version key
  (`VDTemplateVersion`) vào Info.plist để engine từ chối template không tương thích.
- `Engine/Sources/EngineCore/Packaging.swift` — thêm `PackagingOptions.packaging`
  (`template`/`xcode`) + `hostTemplate: URL?`; nhánh assemble: copy template,
  ghi hai Info.plist bằng đúng giá trị `resolveAppName`/`resolveBundleID`/patch
  tính hôm nay, copy staged extension vào appex `Resources`, tạo icns qua
  `sips`/`iconutil`, `codesign` inside-out.
- `Engine/Sources/EngineCore/Pipeline.swift` — stage 6 rẽ theo cờ.
- `Engine/Sources/EngineCLI/Invocation.swift`, `Runner.swift` — cờ
  `--packaging`, `--host-template`; mặc định tìm template cạnh binary khi
  chạy trong app bundle, test/batch-test override bằng cờ.
- `Engine/Tests/EngineCLITests/` — assembly tests + `ScriptedToolchain.swift`
  scripted answers cho `codesign`/`sips`/`iconutil` trên nhánh template.
- `scripts/batch-test.sh` — truyền cờ packaging (tham số, không đổi mặc định).

**Steps:** build template artifact → assembly stage + tests → CLI flag →
app truyền cờ (`Sources/CLIRunner.swift`) → batch-test 10 extension thật →
bằng chứng sống trên máy thật (health check + 24h prune watch) → report.

**Validation:** engine suite + app suite qua `bash scripts/test.sh`; AC 1–8.

**Risk:** Safari 27 từ chối appex hand-assembled — nếu xảy ra, giữ đường
xcodebuild làm mặc định, template thành bằng chứng âm bản ghi vào ADR-0007;
không mất gì vì flag off. Template lệch cấu trúc macOS mới — check version key
từ chối sớm, fallback xcodebuild.

**Rollback:** flag mặc định là `xcodebuild`; rollback = không dùng cờ. Template
artifact là phần thêm vào, không đụng đường hiện tại.

**Effort:** 2–3 waves (Developer → Tester → QC như thường; Phase 1 không đụng
UI nên bỏ Designer).

### Phase 2 — Đảo default + viết lại C1 + docs (chỉ chạy khi phase 1 xanh)

Được maintainer duyệt ngày 2026-12-11 22:55 ("cứ tiếp tục làm đi"), sau khi phase 1 xanh (Tester 8/8, QC SHIP).

**Acceptance criteria phase 2:**

1. Engine: không truyền `--packaging` → route template; `--packaging xcode` → route cũ chạy đúng, scripted test route xcode vẫn xanh (không phải code chết). Mapping mặc định hiện tại (`?? .xcode`) lật theo, test pin đi kèm.
2. Template thiếu/corrupt trên route mặc định: engine fail sớm với thông điệp rõ — tên file thiếu, cách sửa (`--host-template <path>` hoặc `--packaging xcode`), không phải lỗi mơ hồ muộn.
3. C1 viết lại đúng bảng trong ADR-0007: Nội dung/Lý do/Bằng chứng/Dấu hiệu vi phạm + lệnh trong mục "Cách kiểm chứng" đổi theo.
4. Docs: mọi chỗ "cần Xcode đầy đủ" (docs/features/setup.md, README.md, batch-convert.md, main.md, health.md, runbook batch-test — dòng `-j` "mỗi phiên spawn một xcodebuild") đổi thành: convert không cần Xcode; Xcode chỉ cần một lần tạo chứng chỉ cho ký paid; fallback `--packaging xcode`. Rà bằng grep tới khi mọi hit còn lại đều đúng.
5. MainCards: nhánh `needsXcode`/`xcodeHeadlineKey` đổi thông điệp đúng vai trò mới, theo token gốc của app; Designer audit diff UI này.
6. Localization hai pipeline đồng bộ cho chuỗi đổi (`python3 -I scripts/gen-copy.py`, LocalizationParityTests xanh).
7. C11: batch-test store random n=10 KHÔNG truyền `--packaging` (dùng default mới) 10/10 PASS.
8. Full gate xanh; route template đã xanh của phase 1 không đổi hành vi; watch AC3-24h không bị ảnh hưởng.

Kiểm tay (không chặn): keep-settings trong Safari UI sau update — ghi remaining risk cho maintainer.

**Files:** `docs/constraints.md` (C1 theo bảng trong ADR-0007),
`docs/features/setup.md`, user guide, `Sources/Features/Main/MainCards.swift`
(thông điệp "Xcode chỉ cần cho chứng chỉ"), engine default flag,
`project.yml` nếu cần.

**Validation:** full suite + batch-test mặc định mới + review docs; Designer
audit phần setup UI (đây là chỗ Phase 2 đụng giao diện).

**Rollback:** default trả về `xcodebuild` bằng một commit; C1 ghi lại dòng
"đã từng đảo, ngày …" nếu cần lui.

## Dependencies

- Sau wave registration (đã xong, commit `850f46e`): nhánh template tái dùng
  registration confirmation + stale-UUID logic — không được lặp lại bug đó.
- Không phụ thuộc tiến trình nào khác đang chạy.

## Phân công theo 5 vai trò (khi được duyệt)

- Developer (deepseek-v4-1-flash-1017, thinking high): phase 1 toàn bộ,
  commit local, không push.
- Tester (zai-glm-5-3-flash, thinking high): verify AC 1–8 độc lập, chạy
  batch-test, một lần convert sống + theo dõi 24h.
- QC (mistral-large-4-0, mode smart-approve): ruling SHIP/NO-SHIP trên diff.
- PM (controller): scope, tổng hợp, ship decision; Designer bỏ qua phase 1,
  tham gia phase 2.

## Câu hỏi mở

- Nhánh template ký ad-hoc khi máy không có identity paid — cần giữ đúng hành
  vi fallback identity hiện tại của `PackagingStage.signingIdentity`.
- Có nên để batch-test chạy song song hai đường (template + xcodebuild) làm
  regression chéo trong phase 1, hay chỉ cần flag off qua test suite? (Đề xuất:
  song song — rẻ, và cho bằng chứng so sánh trực tiếp.)
