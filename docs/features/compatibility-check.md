# Kiểm tra tương thích trước khi convert (CompatibilityCheck)

Ý định của feature này: trước khi convert, nói cho người dùng biết extension có lỗi gì
mà Safari không chấp nhận (thiếu file, API không tồn tại…) để khỏi mất công build. App
hỏi qua `CompatibilityCheck.run`, và khi một phiên chạy kết thúc bằng lỗi thì đọc lại
verdict từ log qua `verdict(fromLog:)`. View hiển thị là `CompatibilityNotice` trên
`ReadyCard`.

Trạng thái thật hôm nay: **pre-flight check chưa chạy được trong bundle đã build** —
`run` trả `nil` có chủ ý, và nhánh đọc log prose của engine cũ là code chết. Chi tiết
ở mục Trạng thái hiện tại.

## Người dùng thấy gì

1. **Chọn một file** → `ConverterViewModel.selectInput` (`Sources/ConverterViewModel.swift:890`)
   mở một task gọi `CompatibilityCheck.run(path:)` (`:929`). Hôm nay task này luôn trả
   `nil`, nên `ReadyCard` không bao giờ hiện `CompatibilityNotice` từ pre-flight; thẻ vẫn
   hiện "Phiên bản %@" như cũ (`Sources/Features/Main/MainCards.swift:60-73`).
2. **Nếu một phiên convert kết thúc lỗi**, `finishUserPhase` đọc `CompatibilityCheck.verdict(fromLog: logLines)`
   (`Sources/ConverterViewModel.swift:825`); nếu có verdict thì `FailedCard` hiện title của
   verdict ("This extension won't work in Safari") thay vì headline chung. Trên đường chạy
   thật (engine native JSONL v1) log không chứa dòng refusal prose nên verdict này là
   `nil` — xem mục trạng thái.
3. **Trường hợp đặc biệt content-blocker:** trong `finishRun`, nếu phiên lỗi và toàn bộ
   lỗi blocking đều thuộc category `content-blocker` (`BlockingError.isContentBlocker`,
   `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:12`), app tự chạy lại với
   `--force` (`Sources/ConverterViewModel.swift:778`) vì extension đó vẫn cài được, chỉ
   phần chặn request không hoạt động.
4. **Khi có verdict** (hôm nay: chỉ qua đường log cũ hoặc report tương lai),
   `CompatibilityNotice` (`Sources/Features/CompatibilityCheck/CompatibilityNotice.swift:5`)
   hiện trên `ReadyCard` (`MainCards.swift:66`) một câu dễ hiểu bằng lời người dùng, không
   trích nguyên văn kỹ thuật của analyzer (verdict giữ `details` để soi trong report).

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift` | Model + ba đường hỏi: pre-flight, từ report, từ log | `BlockingError` `:4`, `isContentBlocker` `:12`, `CompatibilityVerdict` `:19`, `init?(blockingErrors:)` `:35`, `run(path:)` `:52`, `verdict(fromReport:)` `:59`, `verdict(fromLog:)` `:79`, `refusal(inLog:)` `:86` |
| `Sources/Features/CompatibilityCheck/CompatibilityNotice.swift` | View hiện verdict trên thẻ | struct `:5` |
| `Sources/ConverterViewModel.swift` | Ba chỗ gọi feature này | `run` ở `:929` (trong `selectInput`), `refusal(inLog:)` ở `:778` (nhánh `--force`), `verdict(fromLog:)` ở `:825` (trong `finishUserPhase`) |
| `Tests/CompatibilityRefusalTests.swift` | Test riêng cho `refusal(inLog:)` và `verdict(fromReport:)` | `verdict(fromReport:)` được test ở `:135-145` |

## Trạng thái hiện tại

| Thành phần | Trạng thái | Bằng chứng |
|---|---|---|
| `CompatibilityCheck.run(path:)` | **chưa** — còn trong code nhưng trả `nil` có chủ ý, vì engine cũ đã ra khỏi bundle và engine native chưa có analyzer | `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:52-54` (body là `nil` và comment giải thích); `docs/architecture/migration.md` §8 "Còn lại của F" |
| `CompatibilityNotice` trên `ReadyCard` | **chưa bao giờ hiện trong bundle đã build** — chỉ hiện khi có verdict, mà hôm nay `run` không bao giờ trả verdict | `Sources/Features/Main/MainCards.swift:66` chỉ render khi `vm.compatibility != nil` |
| `verdict(fromLog:)` / `refusal(inLog:)` | **code chết trên đường chạy thật** — parse prose của engine cũ (`"blocking error(s)"` ở `CompatibilityCheck.swift:89`, khối `ERROR (` và bullet `• [category]`), nhưng không còn engine nào phát prose; migration.md §9 luật 2 gọi đây là code chết, là việc phải xoá của Giai đoạn F/G | `docs/architecture/migration.md` §8 và §9; vẫn được gọi ở `Sources/ConverterViewModel.swift:778` và `:825` |
| `verdict(fromReport:)` | **chưa nối vào luồng thật** — decode mảng `issues` của report JSON (severity `error`, `autoFixed != true`, `:59-77`), shape report không đổi sau F nên sẵn sàng dùng, nhưng hôm nay không có caller nào trong `Sources/` (chỉ có test) | `grep -rn "verdict(fromReport" Sources` chỉ ra định nghĩa; test ở `Tests/CompatibilityRefusalTests.swift:135-145` |
| Nhánh `--force` cho content-blocker | **code chết trên đường thật** (phụ thuộc `refusal(inLog:)`), còn trong code | `Sources/ConverterViewModel.swift:776-783` |

Tóm lại: trong một bundle đã build, người dùng không bao giờ thấy pre-flight compatibility;
từ chối thật sự vẫn tới được người dùng qua event `issue`/`error` JSONL của engine native
và failure card (xem [main.md](main.md) mục "Lỗi").

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. run(path:) vẫn trả nil có chủ ý.
sed -n '52,54p' Sources/Features/CompatibilityCheck/CompatibilityCheck.swift   # phải ra: static func run… { nil }

# 2. Ba chỗ gọi CompatibilityCheck ở ConverterViewModel đúng như đã trích dẫn.
grep -n "CompatibilityCheck\.\(run\|refusal\|verdict\)" Sources/ConverterViewModel.swift   # phải ra :778, :825, :929

# 3. verdict(fromReport:) chưa có caller trong Sources (chỉ có test).
grep -rn "verdict(fromReport" Sources/ | grep -v "func verdict"   # phải rỗng
grep -n "verdict(fromReport" Tests/CompatibilityRefusalTests.swift  # có ở :135-145

# 4. Nhánh đọc prose vẫn còn (code chết), dò đúng chuỗi "blocking error(s)".
grep -n "blocking error(s)" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift   # :89

# 5. migration.md vẫn ghi nhận trạng thái này ở §8 và §9.
grep -n "trả \`nil\` \*\*có chủ ý\*\*\|code chết" docs/architecture/migration.md

# 6. CompatibilityNotice vẫn được render trên ReadyCard khi có verdict.
grep -n "CompatibilityNotice" Sources/Features/Main/MainCards.swift   # :66
```

Nếu `run` đã trả verdict thật (lệnh 1 đổi), hoặc `verdict(fromReport:)` đã có caller trong
`Sources/` (lệnh 3 có kết quả), tài liệu này đã cũ — cập nhật lại mục trạng thái.
