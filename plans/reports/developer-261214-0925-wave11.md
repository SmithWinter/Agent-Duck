# Developer — wave 11: docs anchor sweep + lint gate

- Ngày: 2026-12-14 09:25 (Asia/Saigon)
- Branch: `main`, HEAD trước wave: `4fed4a4d`
- Scope: `docs/`, `scripts/`, `Tests/` — không đụng `Sources/`, không sửa report lịch sử trong `plans/`
- Commits (local, chưa push): `cada638e` docs sweep, `7d91e7af` tooling + test

## Kết quả

Ba phần của wave đều xong, gate xanh **1129 test, 0 failure** (`bash scripts/test.sh`
→ `all green`, log `.build/wave11-fullgate.log`). `grep -rn "\.swift[0-9]" docs/`
giờ ra **0 kết quả**. Script kiểm neo chạy sạch trên cây: **637 neo trong 49 docs,
2 cảnh báo** (đều là `EnginePin.swift` đã xoá, trỏ từ `docs/adr/` và `docs/specs/`
— đúng trường hợp được phép).

## Phần 1 — 28 neo thiếu dấu hai chấm, 27 dòng, 11 file

Danh sách cũ trong task đếm từ trước các wave, nên mọi số đều được verify lại bằng
grep/awk trên source hiện tại. **19 neo phải re-anchor vì số đã lệch**, 9 neo còn
trỏ đúng chỉ cần thêm dấu hai chấm.

| File | Sửa |
|---|---|
| `docs/adr/0003-subprocess-boundary.md` | `swift295`→`:354` (`posix_spawn`), `swift280`→`:339` (`posix_spawnattr_setpgroup`), `swift64-65`+`:413-416`→`:71`+`:475-479` (`killGrace`, `killpg` SIGTERM→SIGKILL), `swift70`→`:76` (`eofGrace`) |
| `docs/user-guide/cai-dat-va-lan-chay-dau.md` | `App.swift177`→`:202`, `LegacyMigration.swift:19`→`:24`; block: `sed -n '175p'`→`'202p'`, `sed -n '19,21p'`→`'24p'`, `sed -n '12,16p'`→`'13,21p'` + comment liệt kê đúng `Step` hiện tại (`engine, diskAccess, storeButton, signing`) |
| `docs/features/safari-alternatives.md` | `ChromeImportView.swift246`→`:246`, `swift313`→`:313` (cả hai trỏ đúng) |
| `docs/features/keep-settings.md` | `App.swift454`→`:454` (vẫn là chỗ đặt `pendingSettingsCarry`) |
| `docs/features/shared.md` | 7 neo: `:253` ×2, `:249`, `:256`, `:249-256`, `:307,330` — tất cả trỏ đúng |
| `docs/features/agent-mode.md` | `App.swift270`→`:270`; `AgentStamp` ở `AgentChrome.swift:80-99` → `Sources/Design/Components.swift:173` (file chỉ còn 77 dòng) |
| `docs/features/chrome-import.md` | 5 neo `:42`, `:272`, `:297-320`, `:281`, `:321` — đúng; block: comment thứ tự grep sửa lại theo thứ tự file (`:15, :23, :42, :59, :272, :281, :297, :321`) |
| `docs/features/health.md` | 4 neo `:264,268` ×2, `:593-603` ×2 — đúng; block: 15→**16** file health + thêm `TrashFailureBanner.swift` |
| `docs/runbook/engine.md` | `swift65`+`:409-417`→`:71`+`:475-479`; block: engine suite 265→**371** test (2 chỗ) |
| `docs/architecture/overview.md` | `ProcessSupervisor.swift361-380`→`:426-428` (`ProcessRun.cancel`); cùng câu sửa `ConversionPipeline.swift:144`→`:172` và `NativeEngine.swift:113-119`→`:139-144` sau khi verify |
| `docs/architecture/engine-subprocess.md` | `swift413`+`:65`+`:416`→`:475`+`:71`+`:478` |

ADR 0003: mọi khái niệm được trích vẫn còn trong `ProcessSupervisor.swift` (spawn,
process group, hai grace, stop), nên không có mục nào phải giữ nguyên vì target đã
biến mất. Không viết lại lịch sử — chỉ dạng thức neo và số dòng.

Một chỗ trong danh sách cũ không còn đúng chỗ nữa: `AgentStamp` đã chuyển khỏi
`AgentChrome.swift`, nên neo cũ vượt EOF (file 77 dòng, neo `80-99`). Đã trỏ sang
`Sources/Design/Components.swift:173` — nơi struct thực sự nằm.

## Phần 2 — hai lệch đếm trong `docs/features/setup.md`

- **Item 7 (ConvertReadiness) — có lệch, đã sửa.** Block ghi 5 giá trị
  (`:69, :73, :76, :84, :90`), grep thật ra 7 dòng: `:69` `templateAppName`, `:73`
  `templateVersionKey`, `:76` `codesignPath`, `:84` `codesignReady:` dùng
  `codesignPath`, `:90` `static func check(`, `:104` dùng lại `templateAppName`,
  `:138` dùng lại `templateVersionKey`. Comment kỳ vọng giờ liệt kê đủ 7 theo đúng
  thứ tự in ra.
- **Item 6 (hasBrowsers) — không có lệch, không sửa.** Tester AC10 ghi mục này
  không khớp, nhưng chạy lại đúng lệnh: `SetupFlow.swift:84`, `SetupFlow.swift:99`,
  `ChromeImportView.swift:15` — khớp 100% với comment `SetupFlow.swift:84, :99 và
  ChromeImportView.swift:15`. Comment này đã đúng từ commit `000259ad` và wave 10
  không đụng file này. Tôi ghi lại đây để PM đối chiếu với báo cáo tester thay vì
  sửa một comment vốn đã đúng.

Khi chạy lại block của các file bị đụng (theo AC2), bốn chỗ kỳ vọng khác cũng lệch
và đã sửa cùng lúc — đều là lệch số đếm, không đổi lập luận:

- `shared.md` item 7: `ExtensionRecoveryTests` 42→**44**.
- `health.md` item 1: 15→**16** file (thêm `TrashFailureBanner.swift`, file mới của wave 10).
- `agent-mode.md` item 5: `RevealMotionTests` 4→**6** test (đã chạy narrow test xác nhận `Executed 6 tests`).
- `overview.md` item 6 + prose: `ConversionPipelineTests` 4→**10**, `LegacyCLIRunnerTests` 4→**17**, `EngineEventTests` 10→**11**, suite engine 265→**371**; `Tests/ConversionPipelineTests.swift:17-60` → `:17-138`; mục "di tích" `scripts/pin-engine.sh` đổi từ "còn" thành "phải là No such file or directory" (script đã bị xoá).

## Phần 3 — `scripts/check-docs-anchors`

Python 3, cùng phong cách `scripts/gen-copy.py` (docstring mô tả hai lớp lỗi, `fail()`,
`--root` để test trỏ vào cây khác). Hai lớp kiểm:

1. Neo mất dấu hai chấm: `.swift` ngay trước một chữ số, báo `file:line` + đoạn văn.
2. Neo `path.swift:N` / `:N-M` resolve được vào `Sources/`, `Engine/` hoặc `Tests/`:
   file phải tồn tại và **mọi** số trong range phải nằm trong file (bắt cả trường hợp
   đầu range hợp lệ mà cuối range vượt EOF).

Quyết định thiết kế (KISS, ghi rõ theo yêu cầu):

- **File đã xoá**: cảnh báo (không fail) khi doc nằm trong `docs/adr/` hoặc
  `docs/specs/` — đó là bản ghi một cây code có thể đã đổi; **lỗi** ở mọi doc khác.
  Không dùng allowlist: luật theo thư mục, không phải danh sách tay.
- **Range vượt EOF**: luôn là lỗi, kể cả trong `docs/adr/` và `docs/specs/` — đúng lớp
  lỗi QC wave 8 từng bắt. Cả 5 neo thuộc lớp này trên cây đều đã được sửa.
- **`.../File.swift:12`**: bỏ qua. Đây là lối viết tắt "cùng thư mục với dòng trên",
  không resolve được nếu không đọc prose quanh nó — 2 neo trong `docs/specs/` dùng lối này.
- **Tên file trần** (`Lifecycle.swift:22`): resolve theo basename, rồi theo hậu tố
  `+<tên>` (khớp `ConverterViewModel+Lifecycle.swift`). Nhiều ứng viên thì chấp nhận
  nếu **một** ứng viên có range hợp lệ.
- Không phán nội dung dòng — drift trong cùng file là việc của block kiểm chứng của
  chính file đó.

Tích hợp gate: `scripts/test.sh` thêm bước `docs anchors` ngay sau
`localization literals`, gọi `python3 -I scripts/check-docs-anchors`.

Test `Tests/DocsAnchorLintTests` (6 case): cây thật pass; neo mất dấu hai chấm bị
reject kèm `file:1`; neo vượt EOF bị reject kèm "has 3"; range có đuôi vượt EOF bị
reject; file đã xoá trong `docs/adr/` chỉ cảnh báo (exit 0); file đã xoá trong
`docs/features/` là lỗi (exit 1). Fixture dựng trong thư mục tạm, tự dọn ở teardown.

Script mới **bắt thêm** 5 neo vượt EOF có sẵn mà không test nào đếm trước đó, đã sửa
trong cùng wave: `AgentStamp` (agent-mode) và bốn neo
`CompatibilityCheck.swift:99-124` / `:99-119` trong `docs/specs/compatibility-model.md`,
`engine-contract.md` (×2), `report-format.md` → `:66-91` (`refusal(inLog:)`).

## Bằng chứng

| AC | Kết quả |
|---|---|
| AC1 | `grep -rn "\.swift[0-9]" docs/` → 0 kết quả. Không có ADR nào phải giữ neo lỗi. |
| AC2 | Mọi neo sửa đều verify bằng grep/awk trên source hiện tại (bảng trên). Block của 8 file live bị đụng chạy lại khớp kỳ vọng, kể cả comment `# :N`: setup, shared, health, chrome-import, keep-settings, safari-alternatives, cai-dat, agent-mode (`Executed 6 tests`, `TEST SUCCEEDED`), overview (exit 0), engine-subprocess (exit 0). |
| AC3 | setup.md item 7 in ra đúng 7 dòng `69, 73, 76, 84, 90, 104, 138` khớp comment; item 6 khớp 84/99/15 (không cần sửa). |
| AC4 | Script chạy `ok docs anchors hold (637 anchors in 49 docs, 2 warning(s))`, exit 0; 6 test chứng minh bắt typo + out-of-range + range-đuôi + phân biệt lịch sử; `scripts/test.sh` gọi nó và gate xanh. |
| AC5 | `bash scripts/test.sh` → `Executed 1129 tests, with 0 failures`, 9 bước ok, `all green` (log `.build/wave11-fullgate.log`). 1123 test cũ + 6 test mới. |
| AC6 | 2 commit local, conventional, mệnh lệnh, không trailer AI; chưa push. Report này tại `plans/reports/`. |

## Quan sát còn lại (không sửa, ngoài scope wave)

Ba chỗ block/kỳ vọng lệch **không phải drift neo**, thuộc về việc thiết kế chưa làm
hoặc bản ghi có ngày, nên tôi để nguyên thay vì viết lại:

- `docs/specs/report-format.md` block 5 ghi "Ba lệnh trên phải trả về rỗng sau khi
  engine mới lên" — hôm nay vẫn ra `:65`, `:300`, `:86` vì nhánh parse-text prose
  vẫn còn trong code. Đây là mục tiêu migration chưa thực hiện, không phải neo sai.
- `docs/specs/compatibility-model.md` block 2 chú thích `du -h` "1,5M" và DMG
  "101.814.518 byte" — số đo tại thời điểm viết spec; engine hiện 3,1M và DMG đang
  có là 12.877.198 byte. Bản ghi lịch sử, không sửa.
- `docs/architecture/migration.md` vẫn ghi "265 test" engine suite. File này không
  bị wave đụng (không có neo thiếu dấu hai chấm), và là nhật ký migration có ngày;
  nếu muốn đồng bộ toàn bộ docs thì nên là một mục backlog riêng.
- `docs/features/shared.md` prose câu 1 ghi "Đủ 14 file" trong khi `ls` ra 15 và block
  của chính nó đã ghi kỳ vọng 15. Comment block đúng, chỉ câu prose lệch.

Status: DONE
Summary: 28 neo thiếu dấu hai chấm trên 27 dòng/11 file đã sửa (19 neo re-anchor theo source hiện tại), setup.md item 7 cập nhật đủ 7 giá trị, `scripts/check-docs-anchors` + bước gate + 6 test ra đời và bắt thêm 5 neo vượt EOF có sẵn; full suite 1129 test 0 failure, 2 commit local chưa push.
Concerns/Blockers: Không có blocker. Ba quan sát ở mục cuối (report-format checklist chưa thực thi, số đo trong compatibility-model, "265 test" trong migration.md, "14 file" trong prose shared.md) là tồn đọng trước wave, tôi cố ý không sửa để tránh viết lại bản ghi lịch sử — PM quyết có mở mục backlog riêng hay không.
