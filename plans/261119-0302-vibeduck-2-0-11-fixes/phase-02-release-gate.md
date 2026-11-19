---
title: "Phase 2: Cổng phát hành — test gate, khoá EdDSA, build.sh"
status: done
priority: P1
effort: 1d
---

# Phase 2: Cổng phát hành — test gate, khoá EdDSA, build.sh

## Overview

Ba lỗ hổng trong quy trình phát hành, cùng một đặc điểm: mọi bước verify đều báo xanh trong khi thứ cần verify không được kiểm.

1. **Không có bước chạy test.** `scripts/release.sh` là driver 922 dòng tự động phát hành qua Sparkle auto-update tới toàn bộ người dùng đã cài. `preflight()` kiểm 12 thứ nhưng không kiểm code có đúng không. 664 test tồn tại và chỉ chạy khi có người nhớ gõ tay.
2. **Không đối chiếu khoá EdDSA với `SUPublicEDKey`.** `verify_appcast` chỉ `grep -qF "$SIG"` — xác nhận chuỗi chữ ký **có mặt trong feed**, không xác nhận nó hợp lệ với khoá công khai nhúng trong app. Một file khoá sai vẫn cho ra bản phát hành mà script báo "Released", trong khi mọi client từ chối.
3. **`build.sh` không `cd` vào `$ROOT`** trước `xcodegen generate`, nên `bash /path/to/build.sh` từ thư mục khác chết với "spec not found".

Phase này cũng tạo hai thứ mà phase 03, 07, 09 cần: `scripts/test.sh` và một shared scheme có `testTargets`.

## Key Insights

- `git ls-files Vibeduck.xcodeproj` chỉ có `project.pbxproj`, `contents.xcworkspacedata`, `Package.resolved` — **không có file `.xcscheme` nào**. Scheme `Vibeduck` mà `xcodebuild -list` in ra là do Xcode tự tạo trong bộ nhớ, phụ thuộc phiên bản Xcode và không đảm bảo chứa target `VibeduckTests`. Đây là điều kiện tiên quyết của mọi thứ còn lại trong phase.
- `scripts/release.sh:51-52` đã làm đúng `ROOT=...; cd "$ROOT"`. `build.sh:4` tính `ROOT` nhưng không dùng làm cwd — đây là bug sao chép thiếu một dòng.
- `sparkle-private-key.txt` là base64 của seed Ed25519 32 byte (45 byte trên đĩa). Khoá công khai suy được bằng CryptoKit, mà repo đã dùng CryptoKit ở `Sources/SigningAccount.swift:3` — nên không cần thêm dependency Python.
- `scripts/test-release-dry-run.sh` đã tồn tại và stub `git`/`gh`/`curl`/`hdiutil` để chứng minh dry-run không phát hành gì. Nó đã chạy xanh. Test gate mới phải chịu được chính cơ chế stub đó.
- `dry_run_skip` được gọi ở **mọi** hàm có side effect ngoài working tree. Test gate phải chạy **cả** khi `--dry-run`, vì dry-run là bước người ta chạy trước khi phát hành thật.

## Requirements

**Chức năng**
- `xcodebuild test` chạy trong `preflight()`, trước `build_app`, ở cả đường thật và `--dry-run`. Test đỏ thì `die` với 20 dòng lỗi cuối trong log.
- `preflight()` suy khoá công khai từ `sparkle-private-key.txt` và `die` nếu khác `SUPublicEDKey` trong `project.yml`, in cả hai giá trị.
- `scripts/test.sh` gói: `xcodebuild test` + `scripts/test-appcast-insert.sh` + `scripts/test-release-dry-run.sh` + `python3 -I scripts/gen-copy.py --check`. Exit khác 0 nếu bất kỳ bước nào đỏ.
- `build.sh` `cd "$ROOT"` ngay sau khi tính `ROOT`.
- Shared scheme `Vibeduck` được commit, có `testTargets: [VibeduckTests]`.

**Phi chức năng**
- Test gate không được làm `--dry-run` chậm quá 5 phút trên máy dev thường.
- Không thêm dependency mới vào `release.sh` ngoài công cụ đã có (`swift`, `python3`, `curl`, `gh`, `git`).

## Architecture

**Shared scheme.** Thêm vào `project.yml` dưới target `Vibeduck`:

```yaml
    scheme:
      testTargets:
        - VibeduckTests
      gatherCoverageData: true
```

rồi `xcodegen generate` và commit `Vibeduck.xcodeproj/xcshareddata/xcschemes/Vibeduck.xcscheme`. Kiểm bằng `xcodebuild -list` trên một clone sạch (hoặc sau `git stash` + `xcodegen generate`).

**Test gate.** Chèn vào `preflight()` sau bước kiểm `gen-copy.py --check` và trước `build_app`:

```bash
step "Tests"
xcodebuild test -project "$ROOT/Vibeduck.xcodeproj" -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath "$DD" \
  >"$REL/xcodebuild-test.log" 2>&1 \
  || { grep -E 'error:|failed|\*\* TEST' "$REL/xcodebuild-test.log" | tail -20 >&2; die "tests failed"; }
```

Dùng `$DD` đã có trong script để không tạo DerivedData thứ hai.

**EdDSA cross-check.** Chèn ngay sau bước kiểm mode của `$KEY_FILE`:

```bash
step "Signing key matches SUPublicEDKey"
derived="$(swift - "$KEY_FILE" <<'SWIFT'
import CryptoKit
import Foundation
let path = CommandLine.arguments[1]
let b64 = try String(contentsOfFile: path, encoding: .utf8)
    .trimmingCharacters(in: .whitespacesAndNewlines)
guard let seed = Data(base64Encoded: b64), seed.count == 32 else {
    FileHandle.standardError.write(Data("key is not a base64 Ed25519 seed\n".utf8)); exit(1)
}
let key = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
)" || die "could not derive the public key from $KEY_FILE"
declared="$(sed -nE 's/^[[:space:]]*SUPublicEDKey:[[:space:]]*"([^"]+)".*/\1/p' "$ROOT/project.yml" | head -1)"
[ -n "$declared" ] || die "SUPublicEDKey not found in project.yml"
[ "$derived" = "$declared" ] \
  || die "$KEY_FILE does not match SUPublicEDKey (derived $derived, declared $declared); every client would reject this release"
```

`swift -` chạy script từ stdin, không cần file tạm, và CryptoKit có sẵn trên macOS.

**`scripts/test.sh`.** Bốn bước, dừng ở bước đỏ đầu tiên, in tên bước đang chạy:

```bash
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
DD="${DD:-$ROOT/.build/test-dd}"
step() { printf '\n== %s\n' "$1"; }
step "xcodebuild test"
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath "$DD"
step "appcast writer"
bash scripts/test-appcast-insert.sh
step "release dry run"
bash scripts/test-release-dry-run.sh
step "copy tables"
python3 -I scripts/gen-copy.py --check
printf '\nall green\n'
```

## Related Code Files

**Sửa**
- `project.yml` — thêm `scheme:` dưới target `Vibeduck`
- `scripts/release.sh` — test gate trong `preflight()`, EdDSA cross-check trong `preflight()`
- `build.sh` — thêm `cd "$ROOT"` sau dòng 4
- `README.md` — thêm mục "Chạy test" (chỉ mục này; phần cây thư mục do phase 08 làm)

**Tạo**
- `Vibeduck.xcodeproj/xcshareddata/xcschemes/Vibeduck.xcscheme` — sinh bởi `xcodegen generate`, commit
- `scripts/test.sh` — chmod +x

**Không sửa**
- `scripts/test-appcast-insert.sh`, `scripts/test-release-dry-run.sh`, `scripts/gen-copy.py` — đã đúng, chỉ được gọi

## Implementation Steps

1. Thêm khối `scheme:` vào `project.yml` dưới target `Vibeduck`. Chạy `xcodegen generate`. Xác nhận file `.xcscheme` xuất hiện trong `Vibeduck.xcodeproj/xcshareddata/xcschemes/`.
2. Kiểm scheme thật sự chứa test target: `xcodebuild -list -project Vibeduck.xcodeproj` và `grep -c "VibeduckTests" Vibeduck.xcodeproj/xcshareddata/xcschemes/Vibeduck.xcscheme`. Nếu scheme không có `TestAction` trỏ tới `VibeduckTests`, sửa `project.yml` cho tới khi có.
3. Chạy `xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' -derivedDataPath /tmp/vd-scheme-check`. Ghi số test chạy được và số failure vào phase này. Đây là lần đầu tiên con số 664 được xác nhận bằng máy.
4. Tạo `scripts/test.sh` theo mẫu ở mục Architecture, `chmod +x`.
5. Chạy `bash scripts/test.sh`. Phải xanh. Nếu `test-release-dry-run.sh` đỏ vì nó stub `xcodebuild`, xử lý bằng cách cho nó stub luôn bước test — đọc script trước khi sửa.
6. Thêm test gate vào `preflight()` trong `release.sh`. Chạy `bash scripts/release.sh --dry-run` và xác nhận log có bước "Tests" và nó thật sự chạy `xcodebuild test`.
7. Cố tình làm một test đỏ (sửa một assertion, không commit), chạy `bash scripts/release.sh --dry-run`, xác nhận nó `die "tests failed"` và in 20 dòng lỗi cuối. Hoàn nguyên.
8. Thêm EdDSA cross-check vào `preflight()`. Chạy `bash scripts/release.sh --dry-run`, xác nhận nó in khoá suy được và khoá khai báo, và chúng bằng nhau.
9. Cố tình làm sai: copy `sparkle-private-key.txt` sang chỗ khác, sinh một seed Ed25519 mới, ghi vào file, chạy `--dry-run`, xác nhận nó `die` với thông báo nêu cả hai khoá. Hoàn nguyên file khoá từ bản copy.
10. Thêm `cd "$ROOT"` vào `build.sh` sau dòng 4. Kiểm bằng `cd /tmp && bash /Users/merlindumbledore/Projects/Vibeduck/build.sh` — phải chạy tới bước build, không chết với "spec not found".
11. Thêm mục "Chạy test" vào README với `bash scripts/test.sh` và lưu ý test cần macOS 14+ (test bundle link macOS 14, app chỉ cần 13.5).

## Todo

- [x] Thêm `scheme:` vào `project.yml`, sinh và commit `.xcscheme`
- [x] Xác nhận scheme chứa `VibeduckTests` bằng `grep` trên file `.xcscheme`
- [x] Chạy `xcodebuild test` một lần, ghi số test và số failure thật vào phase
- [x] Tạo `scripts/test.sh`, chạy xanh
- [x] Thêm test gate vào `preflight()`, chứng minh nó chặn được test đỏ
- [x] Thêm EdDSA cross-check vào `preflight()`, chứng minh nó chặn được khoá sai
- [x] Thêm `cd "$ROOT"` vào `build.sh`, kiểm từ thư mục khác
- [x] Thêm mục "Chạy test" vào README

## Success Criteria

- `git ls-files Vibeduck.xcodeproj | grep xcscheme` trả về đúng một file.
- `bash scripts/test.sh` xanh trên checkout sạch, và exit khác 0 khi một test đỏ.
- `bash scripts/release.sh --dry-run` chạy bước "Tests" và dừng nếu test đỏ.
- `bash scripts/release.sh --dry-run` dừng nếu `sparkle-private-key.txt` không khớp `SUPublicEDKey`, với thông báo nêu cả hai giá trị.
- `cd /tmp && bash <repo>/build.sh` không chết với "spec not found".
- Số test chạy được ghi trong phase này khớp với con số đếm tĩnh (664) hoặc giải thích được chênh lệch.

## Risk Assessment

| Rủi ro | Xác suất | Giảm thiểu |
|---|---|---|
| Scheme autocreated không chứa `VibeduckTests`, `xcodebuild test` chạy 0 test | Trung bình | Bước 2 kiểm bằng `grep` trên file `.xcscheme`, không tin `xcodebuild -list` |
| `test-release-dry-run.sh` đỏ vì nó stub `xcodebuild` | Trung bình | Đọc script trước; nếu cần, thêm stub cho bước test trong chính script đó |
| Test gate làm `--dry-run` chậm quá mức chấp nhận | Thấp | Dùng `$DD` chung; đo thời gian và ghi vào phase |
| `swift -` không khả dụng trong môi trường release | Thấp | Fallback sang `python3` với `cryptography` nếu có; ghi rõ trong comment |
| Test đỏ sẵn ở HEAD vì lý do không liên quan | Trung bình | Bước 3 phát hiện sớm; nếu có, sửa hoặc `XCTSkip` có lý do **trước** khi bật gate |

## Security Considerations

EdDSA cross-check là thay đổi bảo mật: nó chặn kiểu hỏng im lặng duy nhất có thể làm toàn bộ người dùng ngừng nhận cập nhật mà script vẫn báo thành công. Không có đường lùi vì người dùng đang chạy bản cũ và feed mới có chữ ký hỏng.

Không in nội dung `sparkle-private-key.txt` ra log hay ra terminal. Chỉ in khoá **công khai** suy được và khoá công khai khai báo.

## Kết quả đo được

- `xcodebuild test` trên scheme đã commit: **666 test, 0 failure**, `** TEST SUCCEEDED **`. Test chạy 24.5 giây; phần còn lại của lần đầu là build. Con số tĩnh 664 + 2 test mới của phase 01 = 666, khớp.
- `bash scripts/test-release-dry-run.sh` xanh sau khi thêm hai bước vào `preflight()`.
- Test gate chặn được test đỏ: sửa một assertion thành `20_001`, `release.sh --dry-run` exit 1 với `error: tests failed` và in đúng dòng `SafeUnzipTests.swift:340: error: ... XCTAssertEqual failed`.
- EdDSA cross-check chặn được khoá sai: thay `sparkle-private-key.txt` bằng seed ngẫu nhiên, `--dry-run` exit 1 với `derived +/UDjj3iH/P+e+Qu6pmop4tsQqVNDseQp/28Ua6/sHk=, declared SQv8RB3Y/icFrHvHnebAzyb4lpYibeMqXwIwz0OsjLs=`. Khoá thật khôi phục, sha256 khớp `80d7c25d...`.
- Khoá thật suy ra đúng `SUPublicEDKey` đang khai trong `project.yml`.
- `cd /tmp && xcodegen generate` → `No project spec found at /private/tmp/project.yml`; sau `cd "$ROOT"` thì sinh project bình thường.

## Next Steps

Phase 03 (CI), phase 07 (hardened runtime) và phase 09 (test gaps) đều cần `scripts/test.sh` và shared scheme từ phase này. Làm phase 02 trước ba phase đó.
