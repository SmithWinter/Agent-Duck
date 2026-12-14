# Tester verify — pre-publish pipeline (lần 3)

- Thời điểm: 2026-12-14, Asia/Saigon (bắt đầu 10:54)
- HEAD: b176820c (branch main, đã push)
- Phạm vi: KHÔNG sửa code, KHÔNG commit, KHÔNG push. Chỉ chạy test + check đọc-only.

## Bảng trạng thái

| AC | Nội dung | Kết quả |
|---|---|---|
| AC1 | RemovalUndoTests narrow 30/30 (log cũ) | PASS |
| AC2 | Selected 58/58 (log cũ) | PASS |
| AC3 | Filter + LocalizationParity tests 17+4, 0 fail | PASS |
| AC4a | ChangelogBundleTests + ChangelogSourceTests | PASS |
| AC4b | Changelog greps 4 file có `^## 3.0.15` + gen-copy --check 593 | PASS |
| AC5a | scripts/test.sh full gate 1135 test, 0 fail | PASS |
| AC5b | Engine swift test 371 test, 3 skip, 0 fail | PASS |
| AC6 | Git hygiene: đã push, không trailer AI | PASS |
| AC7 | Version 3.0.15 khớp project.yml + pbxproj, không -beta | PASS |

## Chi tiết bằng chứng

### AC1 — RemovalUndoTests narrow 30/30

Tái dụng `.build/tester-narrow.log` (không chạy lại, theo lệnh):
- `Test Suite 'RemovalUndoTests' passed` — `Executed 30 tests, with 0 failures (0 unexpected)`.
- Cả hai test mồi của deep-review lần này có trong log: `testCommitLeavesTheAppAFreshInstallPutBack`, `testUndoDoesNotRestoreARecordAFreshInstallReplaced`.

### AC2 — Selected 58/58

Cùng log: `Executed 58 tests, with 0 failures (0 unexpected)`.

### AC3 — Filter + LocalizationParity (xcodebuild, 17+4)

`.build/tester2-filter.log`: `** TEST SUCCEEDED **` — `Executed 21 tests, with 0 failures (0 unexpected)` = 17 ExtensionListFilterTests + 4 LocalizationParityTests.
Lưu ý: lần chạy đầu 10:56 bị lỗi hạ tầng LaunchServices — "Could not launch VibeduckTests" (IDELaunchErrorDomain, code 20, 0 test chạy). Retry nguyên văn lần 1 → xanh. Đây là flake launch test host, không phải test fail.

### AC4a — Changelog tests (xcodebuild)

`.build/tester2-changelog.log`: `** TEST SUCCEEDED **` — `Executed 7 tests, with 0 failures (0 unexpected)` (ChangelogBundleTests + ChangelogSourceTests).
Lưu ý: lần chạy đầu cũng gặp đúng lỗi LaunchServices như AC3, đã retry nguyên văn → xanh.

### AC4b — Changelog greps

- `grep -n "^## 3.0.15"`: đủ 4/4 — CHANGELOG.md:5, CHANGELOG.vi.md:5, CHANGELOG.agent.md:5, CHANGELOG.agent.vi.md:5 (đều `## 3.0.15 — 2026-12-14`).
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (593 keys)`.

### AC5a — Full gate `scripts/test.sh`

`.build/tester2-fullgate.log`:
- `all green`, EXIT_CODE=0.
- `Executed 1135 tests, with 0 failures (0 unexpected)`.
- Copy tables + localization literals: 593 keys khớp.

### AC5b — Engine `swift test`

`.build/tester2-engine.log`:
- `Executed 371 tests, with 3 tests skipped and 0 failures (0 unexpected)`, EXIT_CODE=0.
- 3 test skip là corpus test cần dist engine cũ ("the old engine's dist is not present") — skip có chủ đích, đã ghi nhận trong log trước đó.

### AC6 — Git hygiene

- `git log --oneline origin/main..HEAD` → rỗng (mọi commit đã push).
- `git log --format="%s%n%b" -5 | grep -i "generated\|co-authored"` → rỗng (không trailer AI trong 5 commit gần nhất).

### AC7 — Version strings

- `grep -n "3.0.15" project.yml` → đúng 2 dòng: line 20 `MARKETING_VERSION: "3.0.15"`, line 21 `CURRENT_PROJECT_VERSION: "3.0.15"`.
- `grep -c "MARKETING_VERSION = 3.0.15;" Vibeduck.xcodeproj/project.pbxproj` → 3.
- `git grep "3.0.15-beta" HEAD` → rỗng (không còn chuỗi beta).

## Quan sát

- 2/4 lệnh xcodebuild cần retry một lần vì flake LaunchServices ("Could not launch VibeduckTests", code 20) xảy ra ngay sau khi full gate build xong. Không phải lỗi test, nhưng ai chạy gate tay cần biết pattern này: retry nguyên văn là đủ.
- Không có concern nào về mặt acceptance criteria.

Status: DONE
Summary: Cả 7 AC đều xanh — full gate 1135 test 0 fail, engine 371 test (3 skip có chủ đích) 0 fail, filter/changelog 28 test 0 fail, changelog + version strings + git hygiene khớp. Hai lần xcodebuild đầu cần retry vì flake LaunchServices của test host, không phải lỗi test.
Concerns/Blockers: không có.
