# Documentation — điểm vào duy nhất cho toàn bộ tài liệu

Folder này là **bản tổng hợp** (aggregator): nó không lặp lại nội dung chi tiết mà
chỉ đúng ở một app Agent Duck (tên nội bộ Vibeduck), và trỏ tới đúng chỗ tài liệu chi
tiết đang sống. Cả người mới và agent đều bắt đầu từ đây.

Quan hệ giữa các thư mục tài liệu:

- `documentation/` (thư mục này): tổng hợp + sơ đồ mermaid minh hoạ kiến trúc và
  luồng chạy. Đọc khi cần hình dung tổng thể trong 5 phút.
- `docs/`: tài liệu kỹ thuật nội bộ — kiến trúc, hợp đồng engine, ADR, runbook, ràng
  buộc, rủi ro, hướng dẫn người dùng (`docs/user-guide/`), tài liệu từng feature
  (`docs/features/`). Mọi tài liệu ở đây đều kết thúc bằng mục kiểm chứng bằng lệnh
  chạy được.
- `plans/`: lịch sử quyết định theo thời gian (plan, review, report). Một quyết định
  đã chốt thì được chuyển thành ADR trong `docs/adr/`; `plans/` giữ lịch sử.
- `AGENTS.md` ở gốc repo: quy ước làm việc (bốn tầng, chỗ đặt file mới, cách chạy
  test, quy ước commit).

## Bản đồ tài liệu

| Bạn là ai / cần gì | Đọc |
|---|---|
| Người dùng cuối, mới cài app | [docs/user-guide/README.md](../docs/user-guide/README.md) |
| Agent hoặc người mới vào repo, cần tổng thể | [diagrams/01-kien-truc-tong-quan.md](diagrams/01-kien-truc-tong-quan.md) → [docs/architecture/overview.md](../docs/architecture/overview.md) |
| Hiểu một luồng convert từ A tới Z | [diagrams/02-luong-convert-end-to-end.md](diagrams/02-luong-convert-end-to-end.md) |
| Viết/sửa engine | [diagrams/03-engine-pipeline-8-stage.md](diagrams/03-engine-pipeline-8-stage.md) → [docs/architecture/pipeline.md](../docs/architecture/pipeline.md) → [docs/specs/engine-contract.md](../docs/specs/engine-contract.md) |
| Đụng vào hợp đồng app–engine (JSONL) | [diagrams/04-hop-dong-jsonl-v1.md](diagrams/04-hop-dong-jsonl-v1.md) → [docs/specs/engine-contract.md](../docs/specs/engine-contract.md) |
| Làm việc với một feature cụ thể | [docs/features/README.md](../docs/features/README.md) (bản đồ 22 feature) |
| Debug engine bằng tay | [docs/runbook/engine.md](../docs/runbook/engine.md) + [diagrams/04-hop-dong-jsonl-v1.md](diagrams/04-hop-dong-jsonl-v1.md) |
| Hiểu vòng đời extension trong app (health, ký lại, gỡ) | [diagrams/05-vong-doi-extension.md](diagrams/05-vong-doi-extension.md) |
| Build / test / phát hành | [diagrams/06-build-test-release.md](diagrams/06-build-test-release.md) + README gốc mục "Build từ source" và "Phát hành bản mới" |
| Hiểu cấu trúc thư mục repo | [diagrams/07-cau-truc-repo.md](diagrams/07-cau-truc-repo.md) |
| Hỏi "vì sao lại thế" | [docs/adr/](../docs/adr/) |
| Ràng buộc không được vi phạm / rủi ro đã biết | [docs/constraints.md](../docs/constraints.md), [docs/risk-register.md](../docs/risk-register.md) |

## Sơ đồ mermaid (đọc nhanh bằng 5 phút)

1. [01 — Kiến trúc tổng quan: bốn tầng + engine subprocess](diagrams/01-kien-truc-tong-quan.md)
2. [02 — Luồng convert end-to-end](diagrams/02-luong-convert-end-to-end.md)
3. [03 — Engine pipeline 8 stage](diagrams/03-engine-pipeline-8-stage.md)
4. [04 — Hợp đồng JSONL contract v1](diagrams/04-hop-dong-jsonl-v1.md)
5. [05 — Vòng đời extension trong app](diagrams/05-vong-doi-extension.md)
6. [06 — Build, test, release và CI](diagrams/06-build-test-release.md)
7. [07 — Cấu trúc thư mục repo](diagrams/07-cau-truc-repo.md)

## Quy ước chung của bộ tài liệu

- Tiếng Việt; thuật ngữ kỹ thuật giữ nguyên tiếng Anh (stage, transform, report,
  quirk, shim, pipeline...).
- Mỗi tài liệu chi tiết trong `docs/` kết thúc bằng mục kiểm chứng gồm các lệnh chạy
  được trong repo — tài liệu đúng vì lệnh còn xanh, không phải vì viết cẩn thận.
- Tham chiếu `File.swift:line` là một phần của khẳng định; khi code dịch chuyển, số
  dòng phải được cập nhật theo.
- Trạng thái thật được ghi rõ ("xong", "chưa", "code chết"), không trộn lẫn mô tả đích
  với hiện tại.

## Cách kiểm chứng tài liệu này còn đúng

```bash
# 1. Mọi link .md nội bộ trong documentation/ phải resolve (chạy từ gốc repo).
for f in documentation/README.md documentation/diagrams/*.md; do
  grep -oE '\]\(([^)]+\.md)\)' "$f" | sed 's/^](//;s/)$//' | while read -r l; do
    d=$(dirname "$f"); [ -e "$d/$l" ] || echo "GAY: $f -> $l"
  done
done
# kỳ vọng: không in ra dòng "GAY" nào

# 2. docs/user-guide và docs/features phải đủ file.
ls docs/user-guide/*.md | wc -l    # 6
ls docs/features/*.md | wc -l       # 22 (README + 21 feature; AgentChrome tính riêng trong Main)

# 3. Các sơ đồ phải có khối mermaid.
grep -l '```mermaid' documentation/diagrams/*.md | wc -l   # 7
```
