# 07 — Cấu trúc thư mục repo

```mermaid
flowchart TB
    ROOT["Vibeduck/"] --> SRC["Sources/ — App.swift + 4 tầng<br/>Features → Conversion → Core + Design"]
    ROOT --> ENG["Engine/ — vibeduck-engine<br/>(Swift package, 8 stage)"]
    ROOT --> EXT["Extension/ — Safari appex đi kèm<br/>(nút Add to Safari trên CWS)"]
    ROOT --> DOCS["docs/ — tài liệu kỹ thuật nội bộ"]
    ROOT --> UG["docs/user-guide/ — hướng dẫn người dùng cuối (VI)"]
    ROOT --> FEAT["docs/features/ — 22 tài liệu feature"]
    ROOT --> DOC["documentation/ — thư mục tổng hợp này<br/>+ 7 sơ đồ mermaid"]
    ROOT --> PLANS["plans/ — lịch sử quyết định<br/>(plan, review, report, journal)"]
    ROOT --> SCRIPTS["scripts/ — test.sh, release.sh,<br/>re-sign.sh, gen-copy.py, gen-sounds.py"]
    ROOT --> RES["Resources/ — Localization (copy/*.json,<br/>vi/en.lproj), engine binary, icon, sounds"]
    ROOT --> TESTS["Tests/ — XCTest (chạy bằng scripts/test.sh)"]
    ROOT --> DMG["dmg/ — hình nền + make-dmg.sh"]
    ROOT --> CFG["project.yml — cấu hình XcodeGen<br/>(nguồn sự thật của .xcodeproj)"]
    ROOT --> AG["AGENTS.md — quy ước làm việc"]
    ROOT --> CH["CHANGELOG*.md (4 bản) + appcast*.xml — lịch sử và feed cập nhật"]

    DOC --> DOCS
    DOC --> UG
    DOC --> FEAT
    DOC --> PLANS
```

## Quy tắc đặt file mới (tóm tắt từ AGENTS.md)

| Loại file mới | Đặt ở |
|---|---|
| Chạy tiến trình, đọc/ghi đĩa, validate, khoá | `Sources/Core/` |
| Pipeline convert, ký code, log | `Sources/Conversion/` |
| Token, component, copy, contrast | `Sources/Design/` |
| Một tính năng có UI riêng | `Sources/Features/<Tên>/` |
| Test | `Tests/`, một file cho một đơn vị |
| Tài liệu kỹ thuật hiện hành | `docs/` |
| Tổng hợp / sơ đồ cho người và agent | `documentation/` |
| Lịch sử quyết định | `plans/` |

Không thêm file mới ở gốc `Sources/`.

## Cách kiểm chứng sơ đồ này còn đúng

```bash
# 1. Các thư mục chính tồn tại.
ls -d Sources Engine Extension docs docs/user-guide docs/features documentation plans scripts Resources Tests dmg

# 2. Gốc Sources không có file mới lạ (chỉ các file legacy đã biết + 4 tầng).
ls Sources/*.swift | wc -l   # 21 file legacy/root theo AGENTS.md
ls -d Sources/Core Sources/Conversion Sources/Design Sources/Features

# 3. documentation/ có đủ 7 sơ đồ + README.
ls documentation/diagrams/*.md | wc -l   # 7
```
