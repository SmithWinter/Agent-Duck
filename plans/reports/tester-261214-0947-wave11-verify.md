# Tester — wave 11 verify: docs anchor sweep + anchor lint gate

- Ngày: 2026-12-14 09:47 (Asia/Saigon)
- Branch: `main`, HEAD `a0675058`, base trước wave `4fed4a4d`
- Phạm vi: verify độc lập bằng lệnh thật. KHÔNG sửa code, KHÔNG commit, KHÔNG push.
- Đối chiếu: `plans/reports/developer-261214-0925-wave11.md`

## Kết quả từng AC

### AC1 — neo thiếu dấu hai chấm: PASS

`grep -rn "\.swift[0-9]" docs/` → **0 kết quả, rc=1** (đúng kỳ vọng "phải rỗng").

### AC2 — mẫu neo độc lập: PASS (16 neo, trải 9 file)

Mỗi neo kiểm bằng `grep`/`sed` trên source hiện tại, cả (a) dấu hai chấm lẫn (b) nội dung dòng:

| Docs | Neo | Source kiểm | Khớp |
|---|---|---|---|
| adr/0003:21 | `ProcessSupervisor.swift:354` | `posix_spawn(&pid, exe.path, ...)` | ✓ |
| adr/0003:22 | `:339` | `posix_spawnattr_setpgroup(&attributes, 0)` | ✓ |
| adr/0003:24 | `:71` + `:475-479` | `killGrace = 5`; `killpg(pid, SIGTERM)` → sau `killGrace` → `killpg(pid, SIGKILL)` | ✓ |
| adr/0003:25 | `:76` | `eofGrace: TimeInterval = 2` | ✓ |
| shared.md:13,36,44,90 | `App.swift:253`, `:249`, `:256`, `:307,330` | `StatusItemController.shared.install()` / `MenuBarDiagnostics.start()` / `ActivationPolicy.start()` / hai guard `ExternalRequestDialog` | ✓ |
| chrome-import.md:13,28,38,40,41 | `ChromeImportView.swift:42`, `:272`, `:281`, `:297-320`, `:321` | `struct ChromeImportCommands` / `func status(_:)` / `footer` / `load()` async từ 297 / `start()` | ✓ |
| health.md:6-7,150-152 | `App.swift:264,268`, `:593-603` | hai `.shared.start()` ở 264/268 | ✓ |
| animation.md:23 | `AgentStamp` ở `Sources/Design/Components.swift:173` | `struct AgentStamp: View` đúng dòng 173; grep `AgentStamp` trong `AgentChrome.swift` → **không còn** (file 77 dòng) | ✓ |
| specs/compatibility-model.md:26 + engine-contract.md:27 | `CompatibilityCheck.swift:66-91` là `refusal(inLog:)` | đúng hàm `static func refusal(inLog lines:)` parse `blocking error(s)` + bullet; file **92 dòng** nên 99-124 vượt EOF — không còn di tích hàm đã xoá | ✓ |
| runbook/engine.md:225 + engine-subprocess.md:281 | `ProcessSupervisor.swift:71`, `:475` | cùng dòng đã kiểm ở ADR | ✓ |
| overview.md (bảng) | `ProcessRun.cancel` ở `ProcessSupervisor.swift:426-428` | `func cancel() { queue.async { stop(.cancelled) } }` | ✓ |
| setup.md:98 + cai-dat | `SetupFlow.swift:13`, `App.swift:202` | `enum Step` đúng :13; `if !TestHost.isRunning { LegacyMigration.run() }` đúng :202 | ✓ |

### AC3 — block kiểm chứng của các file bị đụng: PASS (với ghi chú môi trường)

Chạy từng fenced-bash block, ghi rc theo block:

| File | Block | rc | Đánh giá theo kỳ vọng riêng của block |
|---|---|---|---|
| features/setup.md | 1 (có xcodebuild) | 0 | **Chạy thật**: `Executed 24 tests, with 0 failures`, `TEST SUCCEEDED` |
| features/agent-mode.md | 1 (có xcodebuild) | 0 | **Chạy thật**: greps khớp (`:270`, landing 2.16 / crossfade 0.15 / suitDownEnd 1.90), `Executed 6 tests, with 0 failures`, `TEST SUCCEEDED` |
| features/shared.md | 1 | 0 | pass |
| features/health.md | 1 | 1 | **pass theo kỳ vọng**: rc=1 cuối là grep bước 7 "phải rỗng" (không-notarize) — grep rỗng trả 1 là đúng chủ đích; 16 file Health, các mốc dòng, số test 18/22/7/30/9/10/11 đều khớp |
| features/chrome-import.md | 1 | 0 | pass, thứ tự grep khớp comment |
| features/keep-settings.md | 1 | 0 | pass |
| features/safari-alternatives.md | 1 | 0 | pass |
| user-guide/cai-dat-va-lan-chay-dau.md | 1 | 0 | pass |
| architecture/overview.md | 1 | 0 | pass |
| architecture/engine-subprocess.md | 1,2,4 | 0 | pass (block 4 gồm codesign verify bundle ở /Applications, kỳ vọng allow-jit = 0) |
| architecture/engine-subprocess.md | 3 | 127 | **không phải block sống**: recipe minh hoạ cài thật (`/Users/me/Downloads/demo.zip`, đường dẫn tương đối), không có comment kỳ vọng — đúng như Developer mô tả nhóm block sống là 9 file |
| runbook/engine.md | 1,5,8,9,10,11 | 0 | block 9 claim "371 test, 0 fail, 3 skip" — **chạy thật `swift test --package-path Engine`: `Executed 371 tests, with 3 tests skipped and 0 failures`** — khớp 100% |
| runbook/engine.md | 2,3,4,6,7 | 1/127 | recipe chạy tay giả định `demo.zip` và host template đã stage cạnh engine (ENGINE_MISSING khi chưa `--packaging xcode`); là hướng dẫn thao tác, không phải khẳng định tài liệu — không tính FAIL, ghi ở Concerns |
| adr/0003 | 2,3 | 0 | pass |
| adr/0003 | 1,4,5 | 1/127 | block thủ tục release (tham chiếu `.release/<bản mới>/stage/`, lịch sử shell) — bản ghi ADR, không phải block sống |
| specs/compatibility-model.md, engine-contract.md (2,4,5), report-format.md | — | 0 | pass |

Hai block xcodebuild đại diện đã chạy thật (yêu cầu ≥2): agent-mode + setup, cả hai TEST SUCCEEDED với đúng số test mà docs nêu.

### AC4 — hai lệch đếm trong setup.md: PASS

- **Item 7 ConvertReadiness**: grep nguồn `Sources/Conversion/ConvertReadiness.swift` (175 dòng) ra đúng **7 dòng** `:69` `templateAppName`, `:73` `templateVersionKey`, `:76` `codesignPath`, `:84` `codesignReady:` dùng `codesignPath`, `:90` `static func check(`, `:104` dùng lại `templateAppName`, `:138` dùng lại `templateVersionKey` — khớp comment kỳ vọng của block, đúng thứ tự in ra.
- **Item 6 hasBrowsers**: `SetupFlow.swift:84` (`hasBrowsers: @escaping ... = { ChromeImport.hasBrowsers }`), `:99` (`self.browsersInstalled = hasBrowsers`), `ChromeImportView.swift:15` (`static var hasBrowsers: Bool { !BrowserProfiles.installed().isEmpty }`) — cả ba khớp comment; xác nhận item 6 vốn đã đúng như Developer báo, không bị sửa trong wave.

### AC5 — `scripts/check-docs-anchors`: PASS

- Chạy trực tiếp `./scripts/check-docs-anchors` (shebang python3, exec bit 755): **exit 0**, `ok docs anchors hold (637 anchors in 49 docs, 2 warning(s))` — đúng con số Developer claim; 2 cảnh báo là `EnginePin.swift` đã xoá, trỏ từ `docs/adr/` và `docs/specs/` (trường hợp được phép).
- Đọc script + `Tests/DocsAnchorLintTests.swift`: 6 test đều **thật sự dựng fixture xấu** trong thư mục tạm (có teardown) và assert script báo lỗi: neo mất colon (`Demo.swift42` → reject kèm `demo.md:1` + "no colon after '.swift'"), neo vượt EOF (`:12` trong file 3 dòng → "past the end of the file" + "has 3"), range có đuôi vượt EOF (`:2-9` trong file 5 dòng → reject), file xoá trong `docs/adr/` → chỉ warning exit 0, file xoá trong `docs/features/` → error exit 1. Test không fake.
- `scripts/test.sh`: `set -euo pipefail`, bước `docs anchors` chạy `python3 -I scripts/check-docs-anchors` ở bước riêng (ngay sau `localization literals`) — script thoát 1 sẽ làm cả gate đỏ.
- Chạy hẹp: `xcodebuild test -only-testing:VibeduckTests/DocsAnchorLintTests PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` → `Test Suite 'DocsAnchorLintTests' passed`, **`Executed 6 tests, with 0 failures`**, `TEST SUCCEEDED`.

### AC6 — full gate: PASS

`bash scripts/test.sh` → **`Executed 1129 tests, with 0 failures (0 unexpected)`, `all green`, GATE_RC=0** (log `/tmp/ac6-fullgate.out`; 9 bước đều ok: xcodegen, app tests, appcast writer, release dry run, re-sign refusal, copy tables 592 keys, localization literals, docs anchors, batch test picker). Đúng 1129 = 1123 cũ + 6 test mới.

### AC7 — commit: PASS

- `git log 4fed4a4d..HEAD`: đúng **3 commit** `cada638e` docs(anchors), `7d91e7af` test(docs), `a0675058` docs(reports) — subject mệnh lệnh, conventional, scope rõ.
- Không trailer AI (đã xem `%B` đầy đủ 3 commit).
- Chưa push: `main` là `[origin/main: ahead 54]`.
- Working tree sạch trước khi viết report này (report là file mới duy nhất của tôi).

## 4 chỗ cố ý không sửa (PM ruling) — xác nhận nguyên vẹn

- `docs/specs/report-format.md` block 5: câu "Ba lệnh trên phải trả về rỗng sau khi engine mới lên" còn ở :572 — nguyên vẹn.
- `docs/specs/compatibility-model.md`: số đo cũ còn (`du -h` "1,5M" :342, DMG "101.814.518 byte" :343) — nguyên vẹn.
- `docs/architecture/migration.md`: "265 test" còn ở :67, :203, :694 — nguyên vẹn (file không nằm trong diff của wave).
- `docs/features/shared.md` prose: "Đủ 14 file" còn ở :140 — nguyên vẹn.

Đúng như mô tả: không bị đụng, chờ PM ruling.

## Quan sát thêm (không chặn)

- Lần chạy đầu tôi gọi script bằng `bash scripts/check-docs-anchors` → rc=2 với output rác (Python chạy trong bash). Đó là lỗi gọi của tôi, không phải lỗi script; chạy đúng bằng `./scripts/check-docs-anchors` hoặc `python3 -I` là sạch. Ghi lại để ai verify sau đỡ lặp.
- runbook/engine.md block 2 khi chạy tay thật trên cây Debug sẽ dừng ở phase packaging bằng `ENGINE_MISSING` vì host template chưa stage cạnh engine — hành vi đúng contract, recipe đã ghi sẵn lối thoát (`--host-template <path>` hoặc `--packaging xcode`); không phải neo lệch, không phải hồi quy của wave 11 (wave không đụng đầu ra convert).

Status: DONE
Summary: Cả 7 AC verify bằng lệnh thật đều PASS — 0 neo thiếu colon, 16 neo mẫu khớp source (gồm AgentStamp tại Components.swift:173 và CompatibilityCheck:66-91), block kiểm chứng của các file sống đều pass theo kỳ vọng riêng, DocsAnchorLint 6/6 xanh, full gate 1129 test 0 failures all green, 3 commit sạch chưa push; 4 chỗ cố ý không sửa còn nguyên vẹn.
Concerns/Blockers: Không có blocker. Hai ghi chú nhỏ: block recipe chạy tay trong runbook/engine.md (2,3,4,6,7) và block thủ tục release trong ADR 0003 (1,4,5) không chạy được nguyên vẹn ngoài môi trường đã dựng — đúng bản chất recipe/bản ghi, nhưng nếu muốn gate tự kiểm được thì cần tách chúng khỏi dạng fenced-bash hoặc thêm guard; để PM cân nhắc (ngoài scope verify).
