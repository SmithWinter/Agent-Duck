# QC ruling CUỐI — pre-publish toàn bộ diff v3.0.13-beta..HEAD (47 commit)

- Vai trò: QC (read-only audit — không sửa file, không commit, chỉ lệnh đọc + grep)
- Ngày: 2026-12-12, ~18:30 ICT · macOS 27.3 arm64 · branch `main`, HEAD `42584cd`
- Phạm vi: toàn bộ diff `v3.0.13-beta..HEAD` (47 commit, 112 file, +7466/−654), đối chiếu với các báo cáo wave con đã có
- Nguồn bằng chứng: [developer-261212-0951-prereview-deep.md](developer-261212-0951-prereview-deep.md), [developer-261212-1020-quirk-fix.md](developer-261212-1020-quirk-fix.md), [tester-261212-1800-prereview-verify.md](tester-261212-1800-prereview-verify.md), [tester-261212-0924-template-phase2-verify.md](tester-261212-0924-template-phase2-verify.md), [qc-261212-0939-template-phase2-ruling.md](qc-261212-0939-template-phase2-ruling.md), [qc-261211-2019-registration-ruling.md](qc-261211-2019-registration-ruling.md), [qc-261211-2244-template-phase1-ruling.md](qc-261211-2244-template-phase1-ruling.md), [docs/adr/0007-template-packaging.md](../../docs/adr/0007-template-packaging.md), [docs/constraints.md](../../docs/constraints.md), cùng `git diff`/`grep` trực tiếp trên cây HEAD.

---

## 1. Mỗi cụm fix có bằng chứng tái hiện + test pin chưa

| Cụm | Bằng chứng tái hiện | Test pin (QC đã grep xác nhận tồn tại trên HEAD) | Chấm |
|---|---|---|---|
| Wave registration (`65e1844`, `0c0547a`, `9cb6631`) | QC wave riêng đã ruling SHIP ([qc-261211-2019](qc-261211-2019-registration-ruling.md)); Tester reproduce live stale-UUID hole, `9cb6631` đóng cả code lẫn re-verify của PM | `InstallerTests.swift:463` `testAStaleRecordAtTheSamePathCannotConfirmTheRegistration`, `:372` read-back poll, `:392` daemon never confirms; `Tests/ExtensionResignerTests.swift:355` `testAFixDoesNotAcceptTheRecordTheLastSignLeftBehind` | ĐÚNG |
| ADR-0007 phase 1+2 (`74f3d87…dd35aa2`, `3edf02a`/`3a03539`) | Phase 1: Tester 8/8 + QC SHIP ([qc-261211-2244](qc-261211-2244-template-phase1-ruling.md)) + batch store 10/10. Phase 2: Tester P1–P7 PASS, P8 FAIL đúng 1 test contrast rồi PASS sau `3a03539` ([tester-261212-0924](tester-261212-0924-template-phase2-verify.md)); QC wave riêng SHIP ([qc-261212-0939](qc-261212-0939-template-phase2-ruling.md)) | `HostTemplateTests.swift:557` `testXcodeStageStillBuildsWhenAskedFor`, `InvocationTests.swift:83` `testPackagingModeIsOptional`; ContrastTests 14/0 sau `3a03539` | ĐÚNG |
| Deep-review 5 bug + 2 docs (`c5922ab`, `ac87e64`, `54a316f`, `99d0638`, `508d7ca`, `0afbdfa`, `ffe7bc5`) | Mỗi bug có mục "Tái hiện" với lệnh + output thật trong [developer-261212-0951](developer-261212-0951-prereview-deep.md) (F1 icon hỏng so sánh hai route, F2 race 3 lượt cùng giây, F3 test đỏ khi bỏ luật UUID, F5 manifest thiếu version, F6 template mất appex); Tester xác nhận tái hiện độc lập hết lỗi | Đã grep thấy đủ 5 pin: `HostTemplateTests.swift:314` (icon), `:472` (template thiếu appex), `RunnerTests.swift:245` (manifest message), `:304` (report folder riêng), `ExtensionResignerTests.swift:355` (stale record) | ĐÚNG |
| Quirk parse-check (`7bf1a78`) | 3 giả thuyết phân biệt bằng đo (DIAG output), bằng chứng run fail thật `.build/batch-test/20261212-105133`, e2e lại PASS trên đúng extension SFDC Police (`20261212-115648`) trong [developer-261212-1020](developer-261212-1020-quirk-fix.md) | 5 test mới `TransformTests.swift:803` (đã liệt kê trong report), fixture thật `Engine/Tests/Fixtures/modules/sfdc-police-salesforce-urls.js` | ĐÚNG |

Không có cụm nào thiếu bằng chứng hoặc thiếu test pin. Các fix đều đúng finding (đối chiếu nhanh: F1 route template không còn reject icon hỏng, F6 code giờ trả `ENGINE_MISSING` đúng như report, quirk fix đúng chỗ `ParseCheck.swift` neutralise `import.meta` bằng stand-in cùng độ dài).

## 2. Contract công khai qua 47 commit — có vỡ không

QC đã diff trực tiếp từng mặt contract giữa `v3.0.13-beta` và HEAD:

- **CLI flags:** chỉ THÊM `--packaging` và `--host-template`, cả hai optional (`Invocation.packaging: PackagingMode? = nil`); không xoá flag nào; mode lạ vẫn bị từ chối (`testUnknownPackagingModeIsAnError`); `--packaging xcode` parse vẫn đúng (`InvocationTests.swift:86`). Không vỡ.
- **Exit codes:** `ExitCode` không đổi (`ok = 0`, `engineError = 1`, cùng exit 2 cho contract-version và 130 cho interrupt — đã đọc trong `engine-contract.md` §exit). Không vỡ.
- **Error codes:** không thêm/bớt case nào của `ErrorCode`; chỉ đổi `defaultMessage` của `MANIFEST_INVALID` (từ câu sai sự thật sang câu trung tính) và map message theo đúng reason — đã cập nhật đúng trong `docs/specs/engine-contract.md` và `runbook/engine.md`. Hai nhánh template-thiếu-appex đổi `PACKAGER_NO_OUTPUT` → `ENGINE_MISSING` là sửa ngữ nghĩa đúng (route template không chạy xcodebuild nên hướng dẫn cũ trỏ vào chỗ trống), có test pin và docs khớp. Không vỡ contract, chỉ chính xác hơn.
- **Report JSONL schema:** `Event` enum trên wire y hệt base (`phase/issue/transform/artifact/result/error` — đối chiếu trực tiếp `git show v3.0.13-beta:…Contract.swift` vs HEAD). Thay đổi duy nhất là `reportPath` thêm suffix `-<id>` 6 hex để batch `-j>1` không đè report (F2), đã được mô tả đúng trong `docs/runbook/engine.md` (commit `42584cd`) và user-guide. `issues[]` đã có trong `report-format.md:119`. Additive, không vỡ.
- **PackagingOptions:** thêm field `packaging`/`hostTemplate` có default mới (`.template`/`nil`) — source-compatible; engine và app ship cùng bundle nên không có version skew.

Kết luận mục 2: **không có contract công khai nào bị vỡ.**

## 3. Hai quan điểm dễ mâu thuẫn

**(a) C1 mới "convert không cần Xcode" — còn chỗ nào nói ngược không.**
Grep toàn bộ `Sources/`, `Engine/Sources/`, `docs/`, `README.md`, `AGENTS.md`: mọi chỗ còn lại nhắc Xcode đều đúng vai trò mới (tạo chứng chỉ, setup, health, diagnostics, fallback `--packaging xcode`, journal lịch sử `migration.md:252,762` — ngoại lệ đã được Tester/QC wave phase 2 chấp nhận vì là bản ghi trạng thái cũ). Cụ thể: không còn `guard snapshot.xcode == .ready` trong `ConverterViewModel.swift`; `beginConversion` (`ConverterViewModel.swift:427-433`) ghi rõ "Xcode is recorded but never gated on"; 5 lệnh kiểm chứng C1 trong `constraints.md` chạy đúng (QC tự chạy lại 4 lệnh grep, đều ra kết quả như mô tả; `ls` template staged tồn tại). `docs/runbook/engine.md:198` ghi đúng `XCODE_NOT_READY` chỉ phát ở route `--packaging xcode`. **Không có mâu thuẫn.**

**(b) Route fallback `--packaging xcode` còn chạy được không.**
Có: test pin `testXcodeStageStillBuildsWhenAskedFor` (`HostTemplateTests.swift:557`) khẳng định stage `.xcode` vẫn gọi `xcodebuild build`; Tester phase 2 P1 đã convert thật bằng binary release với `--packaging xcode` trên `.crx` Dualless → exit 0; deep-review của Developer có bảng exit code/error code giữa hai route khớp nhau ở mọi ca manifest. **Route fallback sống và chạy được.**

## 4. Remaining risks cho bản phát hành (xếp theo mức)

1. **Medium — watch AC3-24h:** cron 22:45 tối nay kiểm tra appex của app `VDTest Alpha.app` (đang giữ ở `/Applications`) sống qua 24h không bị Launch Services prune. Đây là bằng chứng sống cuối cùng của route template; tại thời điểm ruling chưa có kết quả. Nếu prune xảy ra, đây là known-issue đã ghi nhận từ wave registration (layer-3 daemon prune), không phải regression mới — nhưng cần theo dõi.
2. **Medium-low — keep-settings trong Safari UI sau update:** mới có bằng chứng batch/engine; chưa kiểm tay trên Safari UI thật (plan ghi rõ "kiểm tay, không chặn"). Cần một lần dùng thật trước hoặc ngay sau publish.
3. **Low — `diffBytes: 0` hardcode** cho transform bị từ chối (`Pipeline.swift:280`, đã xác nhận): không sai kết quả nhưng làm chậm chẩn đoán (Developer note trong quirk report); ngoài scope các commit này.
4. **Low — top-level `await`** vẫn có thể bị parse-check false positive cùng kiểu với `import.meta`; đã ghi vào spec, chưa gặp file thật nào.
5. **Low — SwiftPM deprecation warning x86_64** (macOS 27.2): chỉ là warning, binary universal vẫn đúng (`lipo -archs` = `x86_64 arm64`, Tester đã xác nhận). Không chặn.
6. **Low — cardPicks trên thẻ chứng chỉ** mở picker khi click nền thẻ: accepted risk, ruling GIỮ từ phase 2 ([qc-261212-0939](qc-261212-0939-template-phase2-ruling.md) mục 2).
7. **Info — `plans/reports/` chứa đường dẫn tuyệt đối** (`/Users/merlindumbledore`, 36 file): đúng C7, chưa sao khi repo private; bắt buộc rà trước khi chuyển public.
8. **Info — số dòng trong docs có thể trôi** theo code (docs debt pre-existing, Developer cố tình không đổi quy ước trong diff này).

## 5. Verdict

**SHIP** cho việc publish bản kế tiếp trên diff này. Toàn bộ 4 cụm đều có bằng chứng tái hiện + test pin + verify độc lập; contract công khai không vỡ; C1 nhất quán toàn repo; route fallback `--packaging xcode` vẫn sống; C11 đạt chuẩn với batch store random n=10 **10/10 PASS bằng binary release trên cây cuối `42584cd`** (run `20261212-180400`), full gate 1042/0 và engine suite 368/0. Hai mục đang chờ kết quả ngoài tay QC (AC3-24h lúc 22:45 tối nay, keep-settings kiểm tay Safari UI) là điều kiện theo dõi sau publish, không phải blocker.

---

Status: DONE_WITH_CONCERNS
Summary: QC ruling cuối trên toàn bộ diff 47 commit: 4 cụm fix đều có bằng chứng tái hiện + test pin + verify độc lập, contract công khai (CLI/exit/error/JSONL/PackagingOptions) không vỡ, C1 "convert không cần Xcode" nhất quán toàn repo và route `--packaging xcode` vẫn chạy được (có pin + convert thật exit 0); C11 10/10 bằng binary release trên cây cuối. Verdict SHIP.
Concerns/Blockers: không có blocker; cần theo dõi watch AC3-24h (cron 22:45 tối nay, kết quả chưa có lúc ruling) và kiểm tay keep-settings trong Safari UI sau update — cả hai là mục medium/medium-low đã nêu ở mục 4.
