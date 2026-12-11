# QC ruling — Phase 1 prebuilt host template (ADR-0007)

Ngày 2026-12-11, 22:45 +07:00. Audit read-only toàn bộ diff `c8d203f..HEAD` (7 commit)
trên branch `main`, checkout `/Users/merlindumbledore/Projects/Vibeduck`. Đọc:
[plan](../../plans/261211-2033-xcode-free-packaging/plan.md),
[ADR-0007](../../docs/adr/0007-template-packaging.md),
[constraints](../../docs/constraints.md),
báo cáo [Developer](./developer-261211-2036-template-phase1.md) và
[Tester](./tester-261211-2228-template-phase1-verify.md). Không sửa file, không chạy lệnh đổi trạng thái.

**Verdict: SHIP** (phase 1 đứng sau cờ, default vẫn `xcode`; đủ điều kiện mở phase 2).

## 1. Chấm từng commit

| Commit | Nội dung | Đúng scope | Bug chưa test đếm | Contract | Chấm |
|---|---|---|---|---|---|
| `ae1fbde` | `HostTemplate/` — project XcodeGen riêng đóng băng stub packager, deployment 15.0, universal, hardened, `VDTemplateVersion: 1` | Có | Không | Không đụng contract | PASS |
| `2b6a8f2` | `HostTemplate.swift` + rẽ nhánh `Packaging.swift` + cờ CLI `--packaging`/`--host-template` | Có | Không — grep xác nhận toàn bộ lời gọi `xcodebuild`/`xcrun` trong engine chỉ nằm ở nhánh `runXcode` (Packaging.swift:322,436,453,503); `runTemplate` và `HostTemplate.swift` không có | Additive: `PackagingOptions` thêm field có default, `Invocation` thêm 2 flag optional, default `.xcode` ở Runner.swift:128; error code (`engineMissing`, `packagerNoOutput`) đều là code có sẵn trong Contract.swift, exit code không đổi; cả hai route chung `finish()` nên artifact event/report y hệt nhau | PASS |
| `f14c082` | pre-build phase trong `project.yml` build + stage template vào `Resources/engine/host-template`, ký ad-hoc với runtime | Có | Không — `env -i` scrub đúng lý do, `ARCHS` đúng để universal | C8 giữ: chỉ `project.yml` bị sửa tay, diff `Vibeduck.xcodeproj` chỉ là phase mới do xcodegen sinh | PASS |
| `bc4d90b` | 13 test `HostTemplateTests` + 3 test `InvocationTests` + `ScriptedToolchain` | Có | Không — hai pin quan trọng (`testTemplateStageNeverBuildsOrPackages`, `testTemplateSessionRunsWithoutXcodebuild`) và pin ngược (`testXcodeStageStillBuildsWhenPackagingIsNotAsked`) đều đọc được và hợp lý | Không | PASS |
| `51ab850` | `batch-test.sh` nhận `--packaging`/`--host-template`, fix bug `export EXTRA_ARGS` | Có (fix bug thật: bash không export được array nên `--install`/`--packaging` từng bị rơi im lặng qua `xargs`) | Không — `EXTRA_ARGS` sau fix chỉ còn dùng để dựng mảng rồi truyền qua argv của `xargs` (dòng 857-859), không đổi hành vi khác của script | Mặc định không đổi: không truyền cờ thì engine tự quyết; `FROM_STORE=1` vẫn là mặc định (C11) | PASS |
| `71d17b4` | copy icon lớn nhất của manifest đè `Icon.png` của trang welcome | Có, nhỏ | Không — khớp hành vi đường xcodebuild; dùng `try?` nên thiếu icon không làm hỏng assembly | Không | PASS |
| `39eccbe` | thêm report Developer vào `plans/reports/` | Có | Không | Không | PASS |

## 2. Ràng buộc

- **C2**: template là stub Swift đã compile, không phải runtime thông dịch — đúng tinh thần C2 và có tiền lệ engine binary trong bundle (ADR-0007 đã nêu). PASS.
- **C3**: grep `viaduct` trên toàn bộ file mới (`HostTemplate/`, `HostTemplate.swift`, `batch-test.sh`, `project.yml`) trả rỗng. Template là stub của chính packager Apple sinh ra, không phải code đối thủ. PASS.
- **C8**: chỉ `project.yml` (cả app lẫn `HostTemplate/project.yml`) bị sửa tay; cả hai project sinh ra đều được commit cùng — đúng pattern hiện có. PASS.
- **C9**: không file nào trong `Sources/` bị đụng (`git diff --stat c8d203f..HEAD -- Sources/` rỗng); engine là package riêng. PASS.
- **C11**: Tester chạy `batch-test.sh -n 10 --packaging template` với nguồn mặc định store — run dir `.build/batch-test/20261211-223526/` còn trên đĩa, `summary.tsv` 10/10 PASS, meta ghi `via store`, tên extension là extension thật (Dualless, LeechBlock NG, BlockSite, Toby, Todoist, …), `durationMs` 269–7241 khớp báo cáo. PASS.

## 3. Ruling ba điểm Developer/Tester nêu

1. **AC2 chỉ có nghĩa ở binary release.** Tôi grep `#if DEBUG`/`#if RELEASE` trong `Engine/Sources/` — rỗng. Code không có nhánh phụ thuộc cấu hình; chênh lệch Debug/Release (55 s/86 s) là tối ưu của compiler, không phải hành vi đổi theo cấu hình. Tester chấm bằng release là đúng; không phải blocker.
2. **Fix argv `--install` của batch-test.** Bug thật có sẵn (export array), fix đúng và hẹp: cờ đi qua argv của `xargs` thay vì môi trường. Không đổi hành vi khác — kiểm bằng diff: chỉ `run_one` và lời gọi `xargs` đổi. Lưu ý hệ quả đúng như Developer nói: các run batch cũ từng ghi `--install` trên giấy nhưng không install thật, nên không dùng làm baseline cho AC6. PASS, không objection.
3. **keep-settings phần Safari UI không kiểm được từ CLI.** Không phải blocker: phần quan sát được (bundle id bất biến, container giữ nguyên, entitlements đủ 3 key sau update, `codesign --verify --strict` xanh, pluginkit record mới) đều PASS ở AC8. Phần UI của Safari là remaining risk, để phase 2 xác nhận khi đảo default bằng tay một lần trên máy thật.

## 4. Mâu thuẫn Developer ↔ Tester

Không có mâu thuẫn thật. Cảnh báo của Developer về `STATS.md` gộp mọi run (pre-existing, `write_stats` mode `run` quét cả `.build/batch-test/`) đã được Tester đọc đúng — chấm bằng `summary.tsv` của run riêng. Cả hai cùng nhất quán ở số liệu (template ~1,25–1,83 s vs xcode ~21,6–22,2 s trên cùng input release).

## 5. Deviation của Developer — ruling

- (a) Không nối app code (`Sources/`) với cờ mới ở phase 1: chấp nhận. AC 1–8 không cần, default chưa đổi; phase 2 đổi một dòng ở `nativeArguments()`. Đúng scope tối thiểu.
- (b) Stub tính appex id từ bundle id: cần thiết, nhỏ, đúng.
- (c) Ký plain (không `--options runtime`) ở nhánh template: xác nhận có parity — đường xcode cũ cũng ký plain (`git show c8d203f:…Packaging.swift` dòng 501/515); hardened runtime nằm trên artifact template từ lúc build (`ENABLE_HARDENED_RUNTIME: YES` trong `HostTemplate/project.yml`). PASS.
- (e) `CFBundleExecutable` giữ tên stub `HostTemplate`: hệ quả của AC5 (copy byte-for-byte); Safari đọc plist. Chấp nhận, ghi chú cosmetic cho phase 2.
- (f) Rẽ nhánh ở `Packaging.swift` thay vì `Pipeline.swift` như plan ghi: plan nhầm file, `Pipeline` chỉ gọi stage; sửa đúng chỗ. Chấp nhận.

## 6. Remaining risks (xếp theo mức)

1. **Trung bình — AC3 mới chỉ tới health check tức thời.** App `VDTest Alpha` đang để ở `/Applications` để theo dõi 24 h prune (check ~22:33 ngày 12/12, UUID `ECB22706-…`). Nếu record bị prune trong 24 h thì toàn bộ động cơ "template không sinh LS garbage" vẫn đúng, nhưng cần điều tra cơ chế prune chéo. Không chặn phase 2 vì route đang sau cờ.
2. **Thấp — keep-settings phần UI Safari** chưa kiểm được từ CLI (mục 3 ở trên). Phase 2 cần một lần xác nhận thủ công.
3. **Thấp — quirk pre-existing của batch-test**: `STATS.md` và exit code gộp mọi run cũ (mode `run`), không phải do wave này. Rủi ro đọc nhầm số tổng ở các wave sau; nên đọc `summary.tsv` của run riêng.
4. **Thấp — va chạm bundle id** `com.vibeduck.hosttemplate` nếu một extension slug đúng y id đó: assembly ghi đè trên bản copy, không chạm template gốc. Cosmetic.
5. **Rất thấp — tên executable bên trong app lắp ra là `HostTemplate`** (deviation e); không ảnh hưởng hành vi.

## 7. Kết luận

7/7 commit đúng scope, contract công khai (CLI, exit code, error code, report JSONL, `PackagingOptions`) được giữ nguyên hoặc mở rộng có default an toàn; C2/C3/C8/C9/C11 đều sạch, C11 có bằng chứng store thật 10/10 trên đĩa. 8/8 AC PASS độc lập. Phase 1 đủ điều kiện SHIP và mở phase 2 (đảo default + viết lại C1 + docs + Designer audit UI).

Status: DONE
Summary: SHIP — 7 commit đúng scope, contract giữ nguyên, C11 bằng batch 10/10 extension thật từ store, 8/8 AC PASS; remaining risk chính là theo dõi prune 24 h của AC3 và kiểm tra keep-settings UI ở phase 2.
Concerns/Blockers: không có blocker; app VDTest Alpha đang giữ ở /Applications để theo dõi 24 h (gỡ sau ~22:33 ngày 12/12/2026).
