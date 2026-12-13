# QC ruling — vòng 2 rà soát tổng thể lần cuối (read-only tuyệt đối)

Vai trò: QC (read-only). Branch `main`, HEAD `ed3e98b`, timezone Asia/Saigon.
Phạm vi: 7 commit vòng 2 (`d36c1ad`, `46dbd06`, `45117b0`, `e656ced`, `0743998`,
`3392be3`, `ed3e98b`) trên nền `1b6d6f5`, cộng bằng chứng batch-test run
`.build/batch-test/20261213-162616/`. Method: đọc 3 report tiền nhiệm
([developer-261213-1603-round2.md](developer-261213-1603-round2.md),
[tester-261213-1625-round2-verify.md](tester-261213-1625-round2-verify.md),
[qc-261213-1557-fullreview-ruling.md](qc-261213-1557-fullreview-ruling.md)),
`git show` từng commit, grep/đọc trực tiếp trên cây, đọc lại 20 file `.exit`.
Không sửa file nào ngoài report này, không build, không push.

## 1. Chấm 5 commit Developer vòng 2

| Commit | Verdict | Evidence của QC |
|---|---|---|
| `d36c1ad` gate copy() | **PASS** | Đọc diff: pass 2 quét `copy(`/`T(`/`CopyText(` với lookbehind `(?<![\w.])` chặn `.copy(` và tên dài hơn (`copyStore(`), bỏ qua dòng comment (`//`, `/*`, `*`) và key nội suy có `\(`. Chạy lại gate trên cây thật: `scanned 426 copy() literals in 147 files; 562 copy keys` + `ok`, exit 0 — đúng con số trong report. Chứng minh đỏ-trước bằng fixture tạm đã xoá: chấp nhận được vì cơ chế tự chứng minh (exit 1 khi thiếu key) và không để lại fixture trong repo; không thấy false positive/negative rõ (call multiline là false-negative có thể chấp nhận, không gây báo sai). |
| `46dbd06` compatibility-model.md | **PASS** | `grep -rn "QuirkRegistryTests\|CapabilityMatrixTests\|ReportCompletenessTests" Tests/ Engine/Tests/` = **0 hit** cả ba. `Engine/Tests/EngineCLITests/QuirkFixtureTests.swift` tồn tại, 3 test, cả ba iterate `Quirks.all`. Line number mới khớp grep thật: `hasPrefix("✗")` ở `ConversionPipeline.swift:300`, `knownFailures` ở `:303` và `:327`; hai lệnh còn lại (`detect` ở `ConvertPhase.swift:65`, `isContentBlocker` ở `CompatibilityCheck.swift:12`) cũng khớp. |
| `45117b0` engine-contract.md | **PASS** | Đọc code thật: `Subprocess.installStopForwarding()` ở [Engine/Sources/EngineCore/Subprocess.swift:296](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Subprocess.swift), `exit(128 + sig)` ở :315, được gọi ở [EngineMain/main.swift:11](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineMain/main.swift). Exit 143 được pin thật ở [Tests/ExtensionUpdaterCancelTests.swift:63,176](/Users/merlindumbledore/Projects/Vibeduck/Tests/ExtensionUpdaterCancelTests.swift) (`XCTAssertEqual(engine.exitCodes, [143])` cả hai chỗ). `knownCodes` đúng 6 code ở [ConversionPipeline.swift:340-347](/Users/merlindumbledore/Projects/Vibeduck/Sources/Conversion/ConversionPipeline.swift) và chọn copy theo `code` (key theo lỗi), khớp §10.5 mới. `removeStaleWorkspaces` ở [Runner.swift:111,158](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCLI/Runner.swift) — workspace không dọn trên đường signal, đúng như doc viết lại. Line number `ProcessSupervisor.swift` mới (:475 `killpg`, :71 `killGrace`) khớp file thật ở `Sources/Core/`. |
| `e656ced` test markup escape | **PASS** | Test `testANameWithMarkupCannotOpenATagOnTheWelcomePage` tồn tại ở [HostTemplateTests.swift:450](/Users/merlindumbledore/Projects/Vibeduck/Engine/Tests/EngineCLITests/HostTemplateTests.swift). `resolveAppName` ở [Packaging.swift:807](/Users/merlindumbledore/Projects/Vibeduck/Engine/Sources/EngineCore/Packaging.swift) xoá `/ \ : \n \r` nên fixture không mang closing tag là đúng, và `/` không tới được escape — nhất quán với phân tích adversarial của Developer. |
| `0743998` report dev | **PASS** | Chỉ thêm đúng 1 file report, không đụng code. |

## 2. Chấm 2 commit PM

| Commit | Verdict | Evidence của QC |
|---|---|---|
| `3392be3` CHANGELOG 3.0.14-beta | **PASS** | 4 file (`CHANGELOG.md`, `CHANGELOG.vi.md`, `CHANGELOG.agent.md`, `CHANGELOG.agent.vi.md`) cùng một bộ **19 commit id** (18 mới + `54fe1e5` cũ), mỗi file 15 bullet + header `### Changed` = 16 insertions khớp `--stat`. Header `## 3.0.14-beta — 2026-12-09` giữ nguyên cả 4 file (chủ đích maintainer). Entry `54fe1e5` không bị đụng (0 dòng `-` trong diff chạm nó). Spot-check 7 commit khớp hành vi thật: `166db38` (read-back PlugInKit trước khi báo success — diff có comment "pluginkit -a only queues an add" + read-back), `23fe2c1` (đếm record theo UUID mới — `registeredRecords` đọc `UUID = `), `f0afdfa` (report folder riêng theo run), `24fb5c3` (checklist theo convert readiness trước), `3d7efce` (Xcode không còn gate), `9f2abaa` (template mặc định), `9e2d7a6` (chuỗi "converter khác", không nêu tên đối thủ). F4 của Developer đã được PM xử lý bằng chính commit này. |
| `ed3e98b` report tester | **PASS** | Chỉ thêm đúng 1 file report. |

## 3. Bằng chứng Tester vòng 2 — đọc lại độc lập

- 20 file `.exit` trong `.build/batch-test/20261213-162616/`: đọc trực tiếp cả 20, **đều = 0**.
- `STATS.md` dòng run `20261213-162616`: 20 picked / 20 passed; 20 dòng PASS chi tiết đều `exit=0, blocking=0, gaps=0`; `summary.tsv` = 20 PASS.
- Mọi `.jsonl` kết thúc `"type":"result","ok":true`. 1 hit từ `ERROR` trong file Raindrop.io là chuỗi `LAST_ERROR` bên trong diff của quirk shim, không phải event lỗi.
- Gate `copy()` chạy lại được và xanh (mục 1).

## 4. Quy ước

- Trailer AI trong unpushed (`origin/main..HEAD`), kiểm riêng: `git log --format=%B origin/main..HEAD | grep -ciE "mistral vibe|co-authored-by|generated by"` = **0**.
- Subject của cả 7 commit vòng 2 đều match `type(scope): subject` (grep ngược = 0).
- Không plan-ID/phase/wave trong message commit vòng 2 (grep = 0).
- Clean-room: `grep -ril viaduct Resources/ Engine/ HostTemplate/` = **0**. Trong `CHANGELOG.agent*.md` có 5 dòng "Viaduct" nhưng đều ở các section cũ (1.4.0 trở xuống), đã tồn tại ở `3392be3~1`, không do vòng 2 thêm, và **0** trong section `3.0.14-beta`.

## 5. Verdict

**SHIP** — đóng vòng 2 (chốt wave rà soát toàn bộ; không push, không release — publish là quyết định của maintainer). Cả 7 commit đều đúng claim trên diff thật, batch-test 20/20 exit 0 đọc lại từ file gốc, gate copy() tự chạy xanh, quy ước và clean-room đều thoả. Không có finding mới nào phát sinh ở vòng này.

### Remaining risks (cập nhật so với vòng 1)

Không có risk mới. Danh sách hợp nhất giữ nguyên từ [vòng 1](qc-261213-1557-fullreview-ruling.md) §5:

1. **O2** — giả định "add mới ⇒ UUID mới" của PlugInKit chưa được daemon thật xác nhận; recipe: `bash scripts/batch-test.sh --install -n 2 --ids <cùng một id>`.
2. GUI convert sau setup cần ~30 giây thao tác tay trên máy sạch.
3. Absolute paths trong `plans/` + `docs/` — dọn trước khi repo public.
4. Trailer AI trong history đã push (~342 commit ở origin) — quyết định maintainer.
5. 4 polish của Designer (pill wrap SetupView, StepBadge contrast, `UpdaterUserDriver.swift:123` thiếu `.withAppMode()`, dấu thanh "tuỳ chọn").
6. **O3** — re-sign vẫn add trước lsregister; health line có thể báo `.notRegistered` tạm thời.
7. Mới ghi nhận thêm (không chặn): asset chết `mark-*.pdf` / `menubar-*@1x.png` — dọn dẹp ngoài scope, chờ PM quyết.

---

Status: DONE
Summary: QC chấm 7/7 commit vòng 2 PASS trên diff thật (gate copy() chạy lại xanh 426/562, specs khớp code ở mọi line number và exit 143, CHANGELOG 4 file cùng bộ 19 id với entry cũ giữ nguyên văn và không tên đối thủ trong section mới), batch-test 20/20 exit 0 đọc lại từ file gốc, trailer AI unpushed = 0, clean-room giữ nguyên — verdict SHIP để đóng vòng 2, không có remaining risk mới.
Concerns/Blockers: không có blocker; O2 vẫn là risk thật duy nhất cần maintainer chủ động chạy recipe (giữ nguyên từ vòng 1).
