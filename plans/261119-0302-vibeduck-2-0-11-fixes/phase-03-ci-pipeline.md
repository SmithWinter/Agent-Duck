---
title: "Phase 3: CI tối thiểu trên GitHub Actions"
status: todo
priority: P1
effort: 0.5d
---

# Phase 3: CI tối thiểu trên GitHub Actions

## Overview

Repo không có CI: không `.github/`, không `.gitlab-ci.yml`, không `.circleci`, không `Jenkinsfile`, `.git/hooks/` chỉ có file `.sample`. Nghĩa là 664 test chỉ chạy khi có người nhớ gõ tay, và không có gì chặn một PR làm đỏ test.

Phase này dựng một workflow tối thiểu chạy đúng những gì `scripts/test.sh` chạy, trên `push` vào `main` và mọi PR.

## Key Insights

- **`fetch-engine.sh` cần repo private.** `Resources/bin/fetch-engine.sh:19` trỏ `SmithWinter/Viaduct-CLI` (private) và `:86-87` gọi `gh release download` cần auth. `project.yml:152-157` chạy script này ở **mọi** build. Nên CI cần một secret `VIADUCT_TOKEN` (fine-grained PAT, read-only, chỉ repo `Viaduct-CLI`) — `GITHUB_TOKEN` mặc định không đọc được repo khác.
- **`resolve_gh` chỉ tìm hai đường dẫn.** `fetch-engine.sh:54-63` chỉ thử `/opt/homebrew/bin/gh` và `/usr/local/bin/gh`. Trên runner GitHub, `gh` nằm ở `/usr/bin/gh` hoặc trong PATH — nên script sẽ chết. Đây là bug phải sửa trong phase này, không phải workaround trong workflow.
- **`make-dmg.sh` không chạy được trên runner headless.** `dmg/make-dmg.sh:71-106` dùng `osascript` điều khiển Finder, cần quyền Automation. Nhưng CI **không** cần đóng gói DMG — chỉ cần test. Nên workflow không gọi `make-dmg.sh`.
- **Test cần macOS 14+** (`project.yml:235` đặt deployment target 14.0 cho `VibeduckTests`, app chỉ cần 13.5). `macos-14` runner thoả.
- **`ProcessSupervisorTests` nhạy với tải máy.** Deadline 6–10 s cho `waitForGroupToEmpty` có thể không đủ trên runner 2 core chạy song song. Cần `-parallel-testing-enabled NO` hoặc tăng deadline.
- **`MenuBarDiagnosticsTests:164`** đã `XCTSkip` khi không có màn hình — runner headless sẽ skip, đúng như thiết kế.

## Requirements

**Chức năng**
- Workflow chạy trên `push` vào `main` và mọi `pull_request`.
- Các bước: checkout → cài `xcodegen` → `xcodegen generate` → `bash scripts/test.sh`.
- `fetch-engine.sh` tìm được `gh` trên runner (sửa `resolve_gh`).
- Workflow fail nếu bất kỳ bước nào fail.
- Cache `Resources/engine` và `Resources/bin/node` giữa các lần chạy để không tải lại 200 MB mỗi lần.

**Phi chức năng**
- Thời gian chạy mục tiêu dưới 20 phút.
- Không lưu secret vào log. `VIADUCT_TOKEN` chỉ xuất ra dưới dạng `GH_TOKEN` cho đúng bước cần.
- Không chạy `make-dmg.sh`, không chạy `release.sh` (cần credential và ghi ra ngoài).

## Architecture

`.github/workflows/ci.yml`:

```yaml
name: CI
on:
  push: { branches: [main] }
  pull_request:

jobs:
  test:
    runs-on: macos-14
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v4

      - name: Pin XcodeGen
        run: brew install xcodegen

      - name: Cache engine and node
        uses: actions/cache@v4
        with:
          path: |
            Resources/engine
            Resources/bin/node
          key: engine-${{ hashFiles('Sources/Core/EnginePin.swift', 'Resources/bin/fetch-node.sh') }}

      - name: Generate project
        run: xcodegen generate

      - name: Test
        env:
          GH_TOKEN: ${{ secrets.VIADUCT_TOKEN }}
        run: bash scripts/test.sh
```

Sửa `resolve_gh` trong `Resources/bin/fetch-engine.sh` để thử `command -v gh` **trước** hai đường dẫn hardcode:

```bash
resolve_gh() {
  if command -v gh >/dev/null 2>&1; then command -v gh; return 0; fi
  for candidate in /opt/homebrew/bin/gh /usr/local/bin/gh; do
    [ -x "$candidate" ] && { printf '%s\n' "$candidate"; return 0; }
  done
  return 1
}
```

Với `ProcessSupervisorTests`, thêm vào `scripts/test.sh` một biến để CI tắt parallel testing:

```bash
PARALLEL_FLAG=""
[ "${CI:-}" = "true" ] && PARALLEL_FLAG="-parallel-testing-enabled NO"
xcodebuild test ... $PARALLEL_FLAG
```

## Related Code Files

**Tạo**
- `.github/workflows/ci.yml`

**Sửa**
- `Resources/bin/fetch-engine.sh` — `resolve_gh` thử `command -v gh` trước
- `scripts/test.sh` — thêm `PARALLEL_FLAG` cho CI
- `README.md` — thêm badge CI và một dòng nói CI cần secret `VIADUCT_TOKEN`

**Không sửa**
- `dmg/make-dmg.sh` — CI không gọi nó
- `scripts/release.sh` — CI không chạy nó

## Implementation Steps

1. Sửa `resolve_gh` trong `fetch-engine.sh`. Kiểm bằng cách chạy `bash Resources/bin/fetch-engine.sh` với `PATH` không có `/opt/homebrew/bin` — phải tìm được `gh` qua `command -v`.
2. Thêm `PARALLEL_FLAG` vào `scripts/test.sh`.
3. Tạo `.github/workflows/ci.yml` theo mẫu trên.
4. Tạo secret `VIADUCT_TOKEN` trên GitHub: fine-grained PAT, read-only, chỉ repo `Viaduct-CLI`, scope `Contents: Read`. Ghi vào README rằng secret này là bắt buộc.
5. Push lên một nhánh thử và mở PR để chạy workflow lần đầu. Đọc log, xác nhận: `xcodegen generate` thành công, `fetch-engine.sh` tải được engine, `xcodebuild test` chạy đúng số test đã ghi ở phase 02.
6. Nếu `ProcessSupervisorTests` flaky trên runner, tăng deadline trong test lên 20 s (chi phí chỉ là thời gian chờ khi hỏng) và ghi lại trong phase này.
7. Xác nhận cache hoạt động: chạy workflow lần hai, bước "Cache engine and node" phải báo `cache hit`.
8. Thêm badge CI vào đầu README.

## Todo

- [ ] Sửa `resolve_gh` để thử `command -v gh` trước
- [ ] Thêm `PARALLEL_FLAG` cho CI vào `scripts/test.sh`
- [ ] Tạo `.github/workflows/ci.yml`
- [ ] Tạo secret `VIADUCT_TOKEN`, ghi vào README
- [ ] Chạy workflow lần đầu trên PR thử, đọc log
- [ ] Xử lý flaky `ProcessSupervisorTests` nếu có
- [ ] Xác nhận cache hit ở lần chạy thứ hai
- [ ] Thêm badge CI vào README

## Success Criteria

- Workflow xanh trên một PR thử, chạy đúng số test đã ghi ở phase 02.
- Workflow đỏ khi cố tình làm một test fail trên nhánh thử.
- Lần chạy thứ hai báo `cache hit` cho `Resources/engine` và `Resources/bin/node`.
- Thời gian chạy dưới 20 phút.
- Không có secret nào xuất hiện trong log (kiểm bằng cách tìm chuỗi token trong log đã tải về).
- `bash Resources/bin/fetch-engine.sh` thành công trên một `PATH` không có `/opt/homebrew/bin`.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| `VIADUCT_TOKEN` không được tạo, workflow đỏ ở bước fetch engine | Cao | Ghi rõ trong README và trong comment đầu workflow; thông báo lỗi của `fetch-engine.sh` phải nói "set VIADUCT_TOKEN" |
| `ProcessSupervisorTests` flaky trên runner 2 core | Trung bình | `-parallel-testing-enabled NO` + tăng deadline lên 20 s |
| Cache key không đổi khi engine đổi phiên bản | Thấp | Key băm `EnginePin.swift` và `fetch-node.sh` — đúng hai file quyết định phiên bản |
| Runner `macos-14` bị GitHub deprecate | Thấp | Ghi chú trong workflow rằng có thể nâng lên `macos-15`; test bundle cần macOS 14+ nên không xuống thấp hơn được |
| `xcodegen` bản mới sinh `project.pbxproj` khác bản commit | Trung bình | CI không kiểm `git status` sạch; nếu muốn, thêm bước `git diff --exit-code` **sau** khi ghim phiên bản xcodegen (việc ghim nằm ngoài phase này) |

## Security Considerations

`VIADUCT_TOKEN` là read-only, chỉ một repo. Không dùng PAT có quyền ghi. Không đặt token vào biến môi trường toàn workflow — chỉ ở bước cần nó, và dưới tên `GH_TOKEN` mà `gh` tự đọc.

Workflow chạy trên `pull_request` từ fork sẽ **không** có secret. Ghi rõ trong README rằng PR từ fork sẽ đỏ ở bước fetch engine; đó là hành vi đúng, không phải bug.

## Next Steps

Sau phase này, mọi PR đều phải xanh trước khi merge. Đây là điều kiện để phase 09 và phase 10 không làm đỏ `main` một cách âm thầm.
