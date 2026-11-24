# Tài liệu kiến trúc

Bộ tài liệu này mô tả app Agent Duck đang xếp tầng thế nào, engine Viaduct đang
được thay bằng gì, và hợp đồng giữa hai bên. Phần lớn nó vẫn là **căn cứ để viết
engine mới**, không phải mô tả engine đã có: engine native mới đi hết được phần
đọc và sửa file, còn đóng gói, report và đường chạy thật của app thì chưa. Chỗ nào
đã có thì tài liệu sở tại ghi rõ, kèm lệnh kiểm — đừng suy trạng thái từ một câu
văn mô tả đích.

## Đọc theo thứ tự nào

| Nếu bạn là | Đọc |
|---|---|
| Người mới vào repo | [architecture/overview.md](architecture/overview.md) → [constraints.md](constraints.md) |
| Người viết engine | [architecture/pipeline.md](architecture/pipeline.md) → [specs/engine-contract.md](specs/engine-contract.md) → [specs/transform-contract.md](specs/transform-contract.md) |
| Người sửa phía app | [specs/engine-contract.md](specs/engine-contract.md) §8 → [architecture/migration.md](architecture/migration.md) §8 |
| Người đóng gói app | [architecture/engine-subprocess.md](architecture/engine-subprocess.md) → [architecture/migration.md](architecture/migration.md) §11 |
| Người đang debug engine | [runbook/engine.md](runbook/engine.md) |
| Người lập kế hoạch | [architecture/migration.md](architecture/migration.md) → [risk-register.md](risk-register.md) |
| Người hỏi "vì sao lại thế" | [adr/](adr/) |

## Bản đồ

### Kiến trúc

| Tài liệu | Nội dung |
|---|---|
| [architecture/overview.md](architecture/overview.md) | Bốn tầng hiện tại và chỗ engine chen vào, kiến trúc đích, ranh giới trách nhiệm app/engine, vì sao vẫn là subprocess, thành phần engine, license |
| [architecture/pipeline.md](architecture/pipeline.md) | Tám stage của engine, hợp đồng vào/ra từng stage, invariant sau mỗi stage, luồng dữ liệu từ Convert tới cài xong |
| [architecture/engine-subprocess.md](architecture/engine-subprocess.md) | Engine là helper binary: trong bundle có gì, bước build và hai lần ký, cách app tìm và gọi nó, luật PATH safety, sơ đồ một lần Convert |
| [architecture/migration.md](architecture/migration.md) | Bảy giai đoạn A–G, điều kiện thoát kiểm được bằng lệnh, hai engine cùng tồn tại, rollback theo từng cổng, cổng chất lượng trước khi cắt engine cũ |

### Hợp đồng (specs)

| Tài liệu | Nội dung |
|---|---|
| [specs/engine-contract.md](specs/engine-contract.md) | JSONL trên stdout, sáu loại event, enum phase, bảng error code, exit code, thoả thuận `--contract-version`, bảng ánh xạ từ code hiện tại |
| [specs/transform-contract.md](specs/transform-contract.md) | Transform là gì, ba post-condition bắt buộc, giới hạn của parse check, bảy nguồn sửa bất khả kháng, runtime-first |
| [specs/report-format.md](specs/report-format.md) | Report là sản phẩm chính: nội dung bắt buộc, schema JSON, dạng Markdown, quy tắc hiển thị trong app |
| [specs/compatibility-model.md](specs/compatibility-model.md) | Capability model, ma trận phiên bản Safari, định dạng bản ghi quirk, quy tắc confidence, vòng đời một quirk |

### Quyết định (ADR)

| Tài liệu | Quyết định |
|---|---|
| [adr/0001-native-engine.md](adr/0001-native-engine.md) | Thay engine Viaduct bằng engine native — năm vấn đề đo được, đánh đổi đã biết |
| [adr/0002-swift-over-rust.md](adr/0002-swift-over-rust.md) | Engine viết bằng Swift, không phải Rust |
| [adr/0003-subprocess-boundary.md](adr/0003-subprocess-boundary.md) | Engine là helper binary riêng, gọi qua subprocess, không chạy in-process |
| [adr/0004-jsc-for-validation.md](adr/0004-jsc-for-validation.md) | JavaScriptCore chỉ để validate, không để parse |
| [adr/0005-license-path.md](adr/0005-license-path.md) | Đường license: clean-room, quy trình và giới hạn |

### Tham chiếu

| Tài liệu | Nội dung |
|---|---|
| [runbook/engine.md](runbook/engine.md) | Chạy engine bằng tay, đọc JSONL, version negotiation, error code theo stage, cancel và thư mục tạm, sự cố thường gặp |
| [constraints.md](constraints.md) | Mười ràng buộc không thể thay đổi (C1–C10), mỗi cái có lý do, bằng chứng trong repo, dấu hiệu vi phạm |
| [risk-register.md](risk-register.md) | Mười rủi ro (R-01–R-10) với khả năng, tác động, cách giảm, dấu hiệu nhận biết sớm |

## Quy ước của bộ tài liệu này

**Mỗi tài liệu kết thúc bằng một mục kiểm chứng.** Với tài liệu kiến trúc và spec
là "Cách kiểm chứng tài liệu này còn đúng"; với ADR là "Cách kiểm chứng quyết định
này còn đúng". Đó là các lệnh chạy được trong repo, mỗi lệnh kiểm một khẳng định ở
trên. Tài liệu không được coi là đúng vì nó được viết cẩn thận; nó đúng vì các lệnh
đó còn xanh. Khi một lệnh đỏ, sửa tài liệu trước khi dùng nó làm căn cứ.

**Số dòng và đường dẫn là một phần của khẳng định.** `Sources/CLIRunner.swift:25-27`
không phải trang trí — nó là chỗ để người đọc kiểm lại. Khi code dịch, con số dịch
theo, và đó là tín hiệu tài liệu đã cũ.

**Tài liệu ở đây mô tả trạng thái đích trước, hiện tại sau.** Chỗ nào nói về hiện
tại thì ghi rõ "hôm nay" hoặc "trước migration", để người đọc không nhầm một mô tả
đích với một mô tả code đang có. Nếu một câu không rõ nó đang nói về cái nào thì
đó là lỗi của tài liệu.

**Tiếng Việt.** Thuật ngữ kỹ thuật giữ nguyên tiếng Anh khi bản dịch làm mất nghĩa
(`stage`, `transform`, `post-condition`, `quirk`, `shim`, `report`).

## Quan hệ với các thư mục khác

- `AGENTS.md` ở gốc repo là quy ước làm việc (bốn tầng, chỗ đặt file mới, cách
  chạy test, quy ước commit). Bộ tài liệu này không lặp lại những gì `AGENTS.md`
  đã chốt.
- `plans/` là hồ sơ quyết định theo thời gian: plan, review, design system. Một
  quyết định đã chốt thì chuyển thành ADR ở đây; `plans/` giữ lịch sử, `docs/` giữ
  trạng thái hiện hành.
- `Resources/engine/README.md` là tài liệu của engine cũ (Viaduct). Nó là **nguồn
  hành vi quan sát được**, không phải nguồn code — xem
  [adr/0005-license-path.md](adr/0005-license-path.md).
