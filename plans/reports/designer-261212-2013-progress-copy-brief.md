# Designer Copy Brief — Progress Track (5 Keys)

- **Ngày:** 2026-12-12
- **Vai trò:** Designer (read-only với code)
- **Phạm vi:** Cập nhật thuần copy cho 5 key trên progress track trong `Resources/Localization/copy/copy-main.json` theo flow host template (ADR-0007). Không đổi key name, không đụng key ngoài danh sách (giữ nguyên `progress.phase.checking.subtitle`), không đổi layout/motion/token.

## Bảng copy đề xuất

| Key | `standard.vi` | `standard.en` | `agent.vi` | `agent.en` |
|---|---|---|---|---|
| `progress.phase.checking.title` | `Đang kiểm tra máy…` | `Checking your Mac…` | `Đang kiểm tra xưởng…` | `Checking the workshop…` |
| `progress.phase.packaging.title` | `Đang chuẩn bị app Safari` | `Preparing the Safari app` | `Đang chuẩn bị giấy tờ Safari` | `Preparing Safari papers` |
| `progress.phase.packaging.subtitle` | `Đang thiết lập mẫu app và chữ ký` | `Setting up the app template and signing` | `Đang lấy mẫu thùng và con dấu` | `Grabbing the crate template and stamp` |
| `progress.phase.building.title` | `Đang lắp ráp và ký` | `Assembling and signing` | `Đang lắp thùng và đóng dấu` | `Assembling and stamping the crate` |
| `progress.phase.building.subtitle` | `Hoàn thiện app Safari — thường chỉ mất vài giây.` | `Putting the app together — usually just a few seconds.` | `Niêm phong thùng hàng — thường chỉ mất vài giây thôi.` | `Sealing the crate — usually just a few seconds.` |

## Lý do theo từng key

1. **`progress.phase.checking.title`**: Bỏ chữ "Xcode" khỏi đầu flow vì bước `.checking` đo toolchain + chứng chỉ ký (`ToolchainProbe`), đồng thời giữ đúng cặp chủ ngữ với `checking.subtitle` (`máy`/`your Mac` ở standard, `xưởng`/`the workshop` ở agent).
2. **`progress.phase.packaging.title`**: Bỏ "dự án"/"project" (route mặc định không tạo dự án), chuyển sang "chuẩn bị app Safari" đúng với việc resolve tên, bundle ID, template và identity ký; giữ nguyên bản `agent` ("giấy tờ Safari") vì vốn đã khớp ngữ nghĩa chuẩn bị hồ sơ/định danh trước khi lắp.
3. **`progress.phase.packaging.subtitle`**: Xoá hẳn "tạo dự án Xcode"/"Building the Xcode project" và gọi đúng thao tác lấy mẫu app/thùng + chọn chữ ký/con dấu (neo theo route mặc định, không mâu thuẫn với fallback `--packaging xcode`).
4. **`progress.phase.building.title`**: Thay "build" bằng "lắp ráp và ký" (`HostTemplate.assemble` + `codesign` inside-out) ở standard, và "lắp thùng và đóng dấu" ở agent để nối trực tiếp từ `mẫu thùng và con dấu` ở bước trước.
5. **`progress.phase.building.subtitle`**: Sửa kỳ vọng sai ("một hai phút") thành "thường chỉ mất vài giây" đúng với tốc độ thực tế của route template (~1–3s cả lượt), dùng từ "thường"/"usually" để vẫn trung thực nếu người dùng chạy cờ fallback `--packaging xcode`.

---

Status: DONE
Summary: Đã hoàn tất brief copy mới cho đủ 5 key `progress.phase.*` (đủ 4 biến thể `standard.vi`, `standard.en`, `agent.vi`, `agent.en` kèm lý do ngắn), khớp sự thật kỹ thuật của route host template và giữ đúng nhịp/giọng điệu hiện có của app.
Concerns/Blockers: Không có
