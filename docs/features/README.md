# Bản đồ feature

`Sources/Features/` có 21 thư mục, mỗi thư mục là một feature có UI hoặc hành vi riêng.
Bảng dưới liệt kê đủ 23 hàng: 21 feature theo thư mục, cộng `AgentChrome` — lớp trang trí
agent mode nằm trong `Main` và được đếm riêng vì nó điều khiển toàn bộ "vỏ" cửa sổ chính —
và `CommandPalette` đã lên kế hoạch cho bản 3.0 (chưa có thư mục nguồn; hàng đó ghi rõ
"đã lên kế hoạch"). Mỗi hàng trỏ tới một tài liệu chi tiết trong cùng thư mục này (tên
file kebab-case).

Nhóm theo luồng người dùng: **convert** (từ màn hình chính tới kết quả), **vòng đời**
(setup, intro, migration, keep-settings, store-button), **sức khoẻ-ký** (health, resign,
shortcuts và các thành phần dùng chung), **vỏ app** (giao diện chung, chế độ agent,
âm thanh, ngôn ngữ, about, cài đặt nâng cao).

## Luồng convert

| Feature (tài liệu) | Mô tả | Thư mục nguồn |
|---|---|---|
| [Main](main.md) | Màn hình chính: kéo thả, các thẻ trạng thái, PhaseStepper, dán link Chrome Web Store, hướng dẫn ad-hoc | `Sources/Features/Main/` |
| [BatchConvert](batch-convert.md) | Convert hàng loạt nhiều file qua ConversionQueue | `Sources/Features/BatchConvert/` |
| [ChromeImport](chrome-import.md) | Quét và nhập extension từ các trình duyệt Chromium (Chrome, Brave, Arc, Edge, Vivaldi, Opera…) | `Sources/Features/ChromeImport/` |
| [CompatibilityCheck](compatibility-check.md) | Kiểm tra tương thích trước khi convert và verdict từ log/report | `Sources/Features/CompatibilityCheck/` |
| [ExtensionDetail](extension-detail.md) | Sheet chi tiết extension đã convert, gỡ cài và hoàn tác gỡ | `Sources/Features/ExtensionDetail/` |
| [SafariAlternatives](safari-alternatives.md) | Gợi ý bản Safari chính thức khi extension đã có bản native | `Sources/Features/SafariAlternatives/` |

## Vòng đời

| Feature (tài liệu) | Mô tả | Thư mục nguồn |
|---|---|---|
| [Setup](setup.md) | Luồng thiết lập lần đầu: Xcode, tài khoản Apple, quyền đọc trình duyệt | `Sources/Features/Setup/` |
| [Intro](intro.md) | Quyết định Welcome hay What's New ở lần chạy đầu của bản build | `Sources/Features/Intro/` |
| [Migration](migration.md) | Di chuyển một lần từ bản cũ 1.4.0 sang bản mới: mang settings và lịch sử convert | `Sources/Features/Migration/` |
| [KeepSettings](keep-settings.md) | Mang dữ liệu cài đặt đã lưu của extension từ trình duyệt sang bản Safari | `Sources/Features/KeepSettings/` |
| [StoreButton](store-button.md) | Đăng ký lại extension của chính app với PlugInKit và mở Cài đặt Safari | `Sources/Features/StoreButton/` |

## Sức khoẻ-ký

| Feature (tài liệu) | Mô tả | Thư mục nguồn |
|---|---|---|
| [Health](health.md) | Theo dõi chứng chỉ ký hết hạn, health monitor và export chẩn đoán | `Sources/Features/Health/` |
| [Resign](resign.md) | Ký lại extension đã cài bằng Apple Development identity | `Sources/Features/Resign/` |
| [Shortcuts](shortcuts.md) | Các action cho app Shortcuts của macOS | `Sources/Features/Shortcuts/` |
| [Shared](shared.md) | Thành phần dùng chung giữa các feature: ConversionQueue, ChromiumBrowsers, status item… | `Sources/Features/Shared/` |

## Vỏ app

| Feature (tài liệu) | Mô tả | Thư mục nguồn |
|---|---|---|
| [AgentChrome](main.md) | Trang trí agent mode cho cửa sổ chính: lưới, route và tem (file nằm trong Main) | `Sources/Features/Main/AgentChrome.swift` |
| [AgentMode](agent-mode.md) | Hoạt cảnh bật/tắt Agent mode, âm thanh và Dock icon | `Sources/Features/AgentMode/` |
| [Animation](animation.md) | Chuyển động của crate trên route và các motion dùng chung | `Sources/Features/Animation/` |
| [CommandPalette](command-palette.md) | Command Palette ⌘K gom mọi tác vụ của app vào một ô tìm kiếm — **đã lên kế hoạch bản 3.0, chưa có code** (xem `plans/261125-2356-v30-workspace-command-palette/plan.md`) | `Sources/Features/CommandPalette/` (chưa tạo) |
| [Sound](sound.md) | Âm thanh giao diện đi kèm (Resources/Sounds) | `Sources/Features/Sound/` |
| [Language](language.md) | Ngôn ngữ giao diện của app (override AppleLanguages) | `Sources/Features/Language/` |
| [About](about.md) | Trang Settings → About và What's New | `Sources/Features/About/` |
| [Advanced](advanced.md) | Cờ nâng cao cho một lần convert, lưu ở UserDefaults `advanced.*` | `Sources/Features/Advanced/` |

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. Số thư mục feature đúng 21 (bảng có 23 hàng: 21 thư mục + AgentChrome tính riêng
#    trong Main + CommandPalette đã lên kế hoạch bản 3.0 chưa có code).
ls -d Sources/Features/*/ | wc -l                 # phải là 21

# 2. Mỗi hàng trong bảng (dòng bắt đầu bằng "| [") trỏ đúng một tài liệu kebab-case.
#    Hàng đã implement phải khớp một thư mục nguồn (riêng agent-chrome là file trong
#    Main); hàng "đã lên kế hoạch" phải chưa có thư mục nguồn và trỏ đúng plan 3.0.
grep -c '^| \[' docs/features/README.md            # phải là 23
python3 -I -c '
import re, os
lines = open("docs/features/README.md").read().splitlines()
rows = [(m.group(1), line) for line in lines
        for m in [re.match(r"^\| \[[^\]]+\]\(([a-z0-9-]+)\.md\)", line)] if m]
def camel(k): return "".join(w.capitalize() for w in k.split("-"))
src = {"agent-chrome": "Main"}   # AgentChrome là file trong Main, không phải thư mục riêng
planned = [k for k, line in rows if "đã lên kế hoạch" in line]
missing = [k for k, line in rows if "đã lên kế hoạch" not in line
           and not os.path.isdir("Sources/Features/" + src.get(k, camel(k)))]
stale = [k for k in planned if os.path.isdir("Sources/Features/" + camel(k))]
print("link thiếu thư mục nguồn:", missing or "không")          # kỳ vọng: không
print("feature đã lên kế hoạch:", planned)                       # kỳ vọng: ["command-palette"]
print("đã lên kế hoạch nhưng đã có code (phải lật trạng thái doc):", stale or "không")
print("số tài liệu được link:", len({k for k, _ in rows}))       # kỳ vọng: 22 (main.md được 2 hàng cùng trỏ)
print("plan 3.0 tồn tại:", os.path.isfile("plans/261125-2356-v30-workspace-command-palette/plan.md"))
'

# 3. Các tài liệu của riêng luồng convert đã tồn tại, cộng tài liệu feature đã lên
#    kế hoạch (CommandPalette, bản 3.0); tài liệu của các luồng khác đúng tên file
#    kebab-case như bảng trên.
ls docs/features/main.md docs/features/batch-convert.md docs/features/chrome-import.md \
   docs/features/compatibility-check.md docs/features/extension-detail.md docs/features/safari-alternatives.md \
   docs/features/command-palette.md

# 4. AgentChrome là file trong Main chứ không phải thư mục riêng.
ls Sources/Features/Main/AgentChrome.swift         # phải tồn tại
ls -d Sources/Features/AgentChrome 2>&1            # phải là "No such file or directory"
```

Nếu số ở lệnh 1 hoặc 2 đổi, hoặc một link trong bảng trỏ sai file, bản đồ này đã lệch
và phải sửa trước khi dùng nó để tìm tài liệu feature.
