# QC ruling — Phase 2 "đảo default template + viết lại C1 + docs + UI"

**Vai trò:** QC (read-only audit, không sửa file, không commit)
**Ngày:** 2026-12-12 09:39 (Asia/Saigon) · macOS 27.3 arm64 · branch `main`, checkout chung
**Phạm vi diff:** `5a2788b..HEAD` (11 commit: 9 code/docs của Developer + docs, 2 fix của PM `3edf02a`, `3a03539`)
**Nguồn bằng chứng:** plan [plans/261211-2033-xcode-free-packaging/plan.md](../../plans/261211-2033-xcode-free-packaging/plan.md), [docs/adr/0007-template-packaging.md](../../docs/adr/0007-template-packaging.md), báo cáo Developer/Designer/Tester trong `plans/reports/`, `git show` từng commit, đọc/grep trực tiếp code tại HEAD, và `summary.tsv` của batch run `20261212-093248`.

---

## 1. Chấm từng commit Developer phase 2 (P1–P8)

| AC | Kết quả QC | Bằng chứng đối chiếu của QC |
|---|---|---|
| P1 default = template, `--packaging xcode` vẫn sống | PASS | `Runner.swift:128` `?? .template`, `Packaging.swift:43` default `.template`, `--help` ghi `"template" (default)`. Route xcode không phải code chết: `testXcodeStageStillBuildsWhenAskedFor` (Tester chạy filter HostTemplateTests/PackagingTests 49/49) + convert thật `--packaging xcode` exit 0. `testPackagingModeIsOptional` (`InvocationTests.swift:83`) pin cờ là optional. |
| P2 fail sớm khi thiếu template | PASS | Đọc `Packaging.swift` nhánh thiếu template: `ENGINE_MISSING`, detail nêu `HostTemplate.app` + cả hai cách sửa (`--host-template`, `--packaging xcode`), không fallback ngầm. Tester convert thật không cờ trên binary không có template: exit 1, không spawn `xcodebuild`. |
| P3 C1 viết lại đúng bảng ADR-0007 | PASS | Đối chiếu trực tiếp `docs/constraints.md:16-53` với bảng ADR-0007: câu chữ khớp (Nội dung/Lý do/Bằng chứng/Dấu hiệu vi phạm). 5 lệnh kiểm chứng C1: 4 lệnh grep chạy được — QC tự chạy lại, cả 4 đúng như mô tả (`Runner.swift:128`, `Packaging.swift:43`, HostTemplate không có call site `xcodebuild\|xcrun` ngoài comment, không còn `guard snapshot.xcode == .ready`). Lệnh `ls` template staged là artifact build (gitignore), Tester đã xác nhận trên sản phẩm build. |
| P4 docs sweep | PASS | Tester rà 127 hit `grep -rn "Xcode" docs/ README.md AGENTS.md`. Ngoại lệ duy nhất `docs/architecture/migration.md:252,762` là journal lịch sử của đợt migration cũ — bản ghi trạng thái, không phải docs sản phẩm; chấp nhận không sửa (đúng ghi chú của Tester). |
| P5 UI: Xcode không chặn convert | PASS | `beginConversion` không còn guard; card chỉ mở từ `showXcodeForCertificate` (App.swift signing warning). Xem mục 2 chấm kỹ phần UI. |
| P6 localization hai pipeline đồng bộ | PASS | `gen-copy.py --check` 558 keys xanh (Tester P6 + Designer tự chạy). |
| P7 batch store n=10 default mới, C11 | PASS | QC đọc trực tiếp `.build/batch-test/20261212-093248/summary.tsv`: 10/10 PASS, không `--packaging`/`--ids`/`--local` (theo báo cáo Tester), duration 548 ms–17,5 s. C11 được tôn trọng: mẫu ngẫu nhiên từ store, không phải fixture. |
| P8 full gate xanh trên cây cuối | PASS (có điều kiện) | Tại `3edf02a` Tester FAIL đúng 1 test contrast (`MainCards.swift:393` dùng token nền `accentYellow`); `3a03539` đổi sang `accentYellowText` — Tester xác nhận ContrastTests 14/0 xanh lại. Full gate 8 bước trên cây cuối đang do PM chạy song song — xem remaining risks. |

**Phạm vi commit:** 9 commit đúng scope P1–P8, không lẫn scope phase 1. Các deviation Developer khai báo (đổi tên test file + `xcodegen generate` ở `b3c19cb`, xoá nhánh `needsXcode` khỏi queue/run-end vì hành vi không còn tồn tại, không tự chạy lại convert ở `clearCertificateCard()`) đều có lý do hợp lệ, có test pin thay thế.

## 2. Ruling hai fix của PM

### `3edf02a` — "the certificate card is guidance, not a failure" — ĐÚNG, không 引入 bug mới
- F1 (Designer SHOULD-FIX): icon đổi `xmark.seal.fill`/tam giác đỏ sang `wrench.and.screwdriver` màu warning, seal không còn stamp khi `needsXcode`, tint đỏ của card chỉ áp khi `phase == .failed && !vm.needsXcode` (drop bị từ chối vẫn giữ tint — đúng). Đọc kỹ `MainCards.swift:386-460` tại HEAD: không còn skin đỏ nào sót khi `needsXcode`; `lineLimit(nil)` cho guidance (F3 một phần); headline dùng `vm.xcodeHeadlineKey`.
- F2 (SHOULD-FIX): `announce(.failed)` tại `UserModeView.swift:791-796` rẽ nhánh `vm.needsXcode` đọc đúng headline của card — VoiceOver không còn đọc "Conversion Failed" khi chỉ là guidance. `xcodeHeadlineKey` chuyển từ private trong MainCards sang `internal` ở `ConverterViewModel+Xcode.swift` — không xoá nhầm caller nào (grep: dùng đúng 2 chỗ MainCards + UserModeView).
- F3: nút "I Installed It, Check Again" + `progress.phase.checking.subtitle` không còn nhắc Xcode build — đúng, cả hai mode standard/agent đồng bộ trong copy JSON lẫn 4 file .strings.
- Không phát hiện bug mới: `failureSummary` vẫn được set bởi `showXcodeForCertificate` nên summary của card có nội dung; `compactMap` trong announce xử lý nil an toàn.

### `3a03539` — `accentYellow` → `accentYellowText` — ĐÚNG, đúng 1 dòng
Khớp đúng đề xuất của Tester (F-CONTRAST) và pattern sẵn có ở `MainDashboard.swift:58`; là token text variant nên thoả `ContrastTests` (Tester: 14/0 xanh lại). Không đụng gì khác.

### Ruling: `cardPicks` trên thẻ chứng chỉ (F4, Designer NICE-TO-HAVE) — **GIỮ NGUYÊN (keep)**
Lập luận của PM hợp lý và được QC xác nhận bằng code: `cardPicks` (`UserModeView.swift:391`) chỉ bật khi `phase == .idle || .failed` và `canPickInput`; các nút thật của card (Open Xcode, các nút fix một chạm) nằm ở `cardBody` phía trên nút picker trong ZStack nên vẫn nhận được click. Click nền thẻ = mở picker chọn file mới là hành vi đã thành lập quán với thẻ failed thật (`reselect()` → `resetUserFlow()` + `pickInput()`), và guidance chứng chỉ có thể mở lại từ signing warning. Đây là NICE-TO-HAVE, không phải defect; đổi sang tắt `cardPicks` khi `needsXcode` sẽ tạo hai hành vi khác nhau cho cùng một trạng thái `.failed`. Ruling: giữ, ghi nhận là accepted risk mức thấp (xem mục 4).

## 3. C1 mới so với ADR-0007 — ĐÚNG BẢNG, ĐÚNG LỆNH
Nội dung C1 trong `docs/constraints.md` khớp nguyên văn với bảng "C1" của ADR-0007 (đề xuất: convert không cần Xcode, Xcode chỉ cần một lần cho chứng chỉ paid). Trạng thái ADR "đã chốt" + mục "Trạng thái triển khai" ghi đủ phase 1/phase 2. 5 lệnh kiểm chứng trong mục "Cách kiểm chứng" đã được QC đối chiếu lại bằng đọc/grep trên cây HEAD — 4/5 chạy được và đúng; lệnh `ls` là artifact build. Commit `9bec6e8` và `b2acf2f` chỉ làm chính xác câu chữ (tên `xcodebuild` trong HostTemplate.swift chỉ ở comment so sánh, không phải call site) — không phải nới lỏng kiểm chứng.

## 4. Contract công khai giữ nguyên + các ràng buộc khác
- **CLI:** `--packaging` vẫn optional (`Invocation.packaging: PackagingMode?`, `testPackagingModeIsOptional`); mode lạ vẫn bị từ chối tại argv (`testUnknownPackagingModeIsAnError`). Exit code của Runner không đổi (`.ok`/`.engineError`); `EmitTests.swift` không đụng trong phase 2 — report JSONL nguyên vẹn; `engine-contract.md` chỉ sửa 1 dòng mô tả `XCODE_NOT_READY` (chỉ route `--packaging xcode`, đúng thực tế mới).
- **PackagingOptions:** field mới `packaging`/`hostTemplate` có default mới (`.template`/`nil`) — source-compatible; engine và app ship cùng bundle nên không có version skew.
- **C2:** `Resources/bin` không tồn tại, không `allow-jit` — sạch.
- **C3 clean-room:** `git diff 5a2788b..HEAD` trên toàn bộ artifact ship (Sources/, Engine/, Resources/, scripts/, project.yml, HostTemplate/) không có "viaduct"; hit duy nhất trong diff là trong báo cáo Designer (plans/reports) và chuỗi migration cũ từ trước — không phải artifact ship.
- **C8:** `git status --porcelain Vibeduck.xcodeproj Info.plist` sạch; `b3c19cb` commit pbxproj do xcodegen sinh lại sau khi đổi tên file test — đúng quy trình.
- **C9:** không `import SwiftUI`/`ConverterViewModel` trong Core/Conversion — sạch.
- **C11:** xem P7 — batch store random n=10 run `20261212-093248` 10/10 PASS trên default mới.

## 5. Verdict

**SHIP** — toàn bộ diff phase 2 đạt P1–P8 theo bằng chứng Tester và đối chiếu lại của QC; hai fix của PM đúng finding và không 引入 bug mới; C1/ADR-0007 nhất quán; contract công khai giữ nguyên; C2/C3/C8/C9/C11 sạch.

## 6. Remaining risks (xếp theo mức)

1. **Gate dependency (medium, đang được PM chốt):** full `bash scripts/test.sh` trên cây cuối `3a03539` đang chạy song song. Bằng chứng Tester (ContrastTests 14/0 sau `3a03539`) cho thấy P8 xanh, nhưng QC không tự chạy gate — nếu gate đỏ ở bước nào khác, wave chưa xong.
2. **AC3 watch 24h (medium):** cron 22:45 hôm nay trên app `VDTest Alpha.app` kiểm tra appex sống qua 24h không bị prune. Đây là bằng chứng sống cuối cùng của route template; kết quả chưa có tại thời điểm ruling.
3. **Keep-settings trong Safari UI sau update (medium-low):** kiểm tay nằm ngoài phase 2 (theo kế hoạch), chưa được verify — lịch sử keep-settings khi re-sign app đã cài (AC P8 cũ) mới chỉ có bằng chứng batch/engine, chưa có báo cáo tay trên Safari UI.
4. **cardPicks trên thẻ chứng chỉ (low, accepted):** click nền thẻ guidance mở picker và reset flow — nhất quán với thẻ failed, có thể mở lại guidance; ruling GIỮ (mục 2).
5. **Tham chiếu dòng lệch trong docs kiến trúc (low, pre-existing):** `ConversionPipeline.finish` `:249`/`:161` so với thực tế `:282` — lệch từ trước phase 2, Developer cố tình không sửa trong diff này.
6. **Release DMG chưa build (low, đúng quy trình):** `scripts/release.sh` là bước ship của PM, không phải của wave này.

---

Status: DONE
Summary: QC audit read-only toàn bộ diff phase 2 (5a2788b..HEAD): P1-P8 đạt, hai fix của PM (3edf02a, 3a03539) đúng finding và không 引入 bug mới, ruling GIỮ cardPicks trên thẻ chứng chỉ; C1 khớp bảng ADR-0007 và 4/5 lệnh kiểm chứng tự chạy lại đúng; contract công khai giữ nguyên, C2/C3/C8/C9/C11 sạch. Verdict SHIP, với điều kiện full gate xanh trên cây cuối (PM đang chạy) và watch AC3-24h lúc 22:45 được ghi vào remaining risks.
Concerns/Blockers: không có blocker; hai mục đang chờ kết quả ngoài tay QC (full gate của PM, cron 22:45) đã nêu ở remaining risks.
