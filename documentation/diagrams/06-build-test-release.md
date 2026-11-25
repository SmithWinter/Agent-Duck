# 06 — Build, test, release và CI

```mermaid
flowchart TB
    subgraph Dev["build.sh — build local cho dev"]
        direction LR
        B1["xcodegen generate<br/>(project.yml -> .xcodeproj)"] --> B2["swift build Engine<br/>(vibeduck-engine universal)"]
        B2 --> B3["xcodebuild app Release<br/>arm64 + x86_64"]
        B3 --> B4["codesign --options runtime<br/>(hardened runtime)"]
        B4 --> B5["cài vào /Applications<br/>và mở app"]
    end

    subgraph Test["scripts/test.sh — 4 bước, dừng ở bước đỏ đầu tiên"]
        direction LR
        T1["1. XCTest của app<br/>(cần macOS 14+)"] --> T2["2. test bộ ghi appcast"]
        T2 --> T3["3. test release --dry-run<br/>không đăng gì"]
        T3 --> T4["4. kiểm tra bảng copy<br/>gen-copy.py --check"]
    end

    subgraph Rel["scripts/release.sh &lt;version&gt; — phát hành thật"]
        direction LR
        R1["preflight: chạy đủ test.sh"] --> R2["build + ký lại toàn bộ"]
        R2 --> R3["đóng gói DMG<br/>(nền @1x/@2x)"]
        R3 --> R4["ký Sparkle Ed25519<br/>+ cập nhật appcast.xml"]
        R4 --> R5["gh release vào Vibeduck-releases<br/>+ đồng bộ appcast + Gist cũ"]
        R5 --> R6["tải lại DMG và feed không đăng nhập<br/>để chắc chắn người dùng nhận được"]
    end

    CI["GitHub Actions .github/workflows/ci.yml<br/>chạy scripts/test.sh cho mọi push vào main và mọi PR<br/>(không cần secret: engine dựng từ Engine/ ngay trong checkout)"] -.->|"mỗi push/PR"| Test

    Dev -.->|"dev chạy tay"| Test
    Rel -->|"bắt buộc xanh"| Test
```

## Đọc như thế nào

- Chỉ sửa `project.yml`, không sửa `Vibeduck.xcodeproj` hay `Info.plist` — cả hai bị
  ghi đè mỗi lần `xcodegen generate`.
- Test đỏ thì không phát hành được: `release.sh` gọi `test.sh` trong `preflight()`
  ở cả đường thật lẫn `--dry-run`.
- App bật hardened runtime nhưng **chưa notarize** — notarize cần Apple Developer
  Program trả phí, chưa có trong code.
- `sparkle-private-key.txt` không bao giờ được commit.

Đọc chi tiết: README gốc mục "Build từ source", "Chạy test", "Phát hành bản mới";
[scripts/test.sh](../../scripts/test.sh), [scripts/release.sh](../../scripts/release.sh).

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Bốn bước test đúng như mô tả.
grep -n "step\|STEP\|echo" scripts/test.sh | head -12

# 2. Preflight của release.sh gọi test.sh.
grep -n "test.sh" scripts/release.sh | head -3

# 3. CI chạy đúng test.sh.
grep -n "scripts/test.sh" .github/workflows/ci.yml

# 4. Hardened runtime bật, notarize chưa có.
grep -n "ENABLE_HARDERED_RUNTIME\|ENABLE_HARDENED_RUNTIME" project.yml | head -2
grep -rn "notarytool" scripts/ project.yml 2>/dev/null || echo "chưa notarize: đúng"

# 5. Kh khoá Sparkle không bị track.
git check-ignore sparkle-private-key.txt && echo "đã gitignore"
```
