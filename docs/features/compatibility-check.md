# Kiểm tra tương thích trước khi convert (CompatibilityCheck)

Ý định của feature này: trước khi convert, nói cho người dùng biết extension có lỗi gì
mà Safari không chấp nhận (thiếu file, API không tồn tại…) để khỏi mất công build. App
hỏi qua `CompatibilityCheck.run`, và khi một phiên chạy kết thúc bằng lỗi thì đọc lại
verdict từ log qua `verdict(fromLog:)`. View hiển thị là `CompatibilityNotice` trên
`ReadyCard`. Đường đọc verdict từ report JSON (`verdict(fromReport:)`) đã bị xoá khỏi
code cùng các helper chết của nó; chỉ còn hai đường pre-flight và từ log.

Trạng thái thật hôm nay: **pre-flight check chưa chạy được trong bundle đã build** —
`run` trả `nil` có chủ ý, và nhánh đọc log prose của engine cũ là code chết. Chi tiết
ở mục Trạng thái hiện tại.

## Người dùng thấy gì

1. **Chọn một file** → `ConverterViewModel.selectInput` (`Sources/ConverterViewModel.swift:995`)
   mở một task gọi `CompatibilityCheck.run(path:)` (`:1082`). Hôm nay task này luôn trả
   `nil`, nên `ReadyCard` không bao giờ hiện `CompatibilityNotice` từ pre-flight; thẻ vẫn
   hiện "Phiên bản %@" như cũ (`Sources/Features/Main/MainCards.swift:149-156`).
2. **Nếu một phiên convert kết thúc lỗi**, `finishUserPhase` đọc `CompatibilityCheck.verdict(fromLog: logLines)`
   (`Sources/ConverterViewModel.swift:961`); nếu có verdict thì `FailedCard` hiện title của
   verdict ("This extension won't work in Safari") thay vì headline chung. Trên đường chạy
   thật (engine native JSONL v1) log không chứa dòng refusal prose nên verdict này là
   `nil` — xem mục trạng thái.
3. **Trường hợp đặc biệt content-blocker:** trong `finishRun`, nếu phiên lỗi và toàn bộ
   lỗi blocking đều thuộc category `content-blocker` (`BlockingError.isContentBlocker`,
   `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:12`), app tự chạy lại với
   `--force` (`Sources/ConverterViewModel.swift:911`) vì extension đó vẫn cài được, chỉ
   phần chặn request không hoạt động.
4. **Khi có verdict** (hôm nay: chỉ qua đường log cũ hoặc report tương lai),
   `CompatibilityNotice` (`Sources/Features/CompatibilityCheck/CompatibilityNotice.swift:5`)
   hiện trên `ReadyCard` (`MainCards.swift:149`) một câu dễ hiểu bằng lời người dùng, không
   trích nguyên văn kỹ thuật của analyzer (verdict giữ `details` để soi trong report).

## File chính

| File | Vai trò | Điểm vào quan trọng |
|---|---|---|
| `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift` | Model + hai đường hỏi: pre-flight và từ log | `BlockingError` `:4`, `isContentBlocker` `:12`, `CompatibilityVerdict` `:19`, `init?(blockingErrors:)` `:35`, `run(path:)` `:52`, `verdict(fromLog:)` `:59`, `refusal(inLog:)` `:66` |
| `Sources/Features/CompatibilityCheck/CompatibilityNotice.swift` | View hiện verdict trên thẻ | struct `:5` |
| `Sources/ConverterViewModel.swift` | Ba chỗ gọi feature này | `run` ở `:1082` (trong `selectInput`), `refusal(inLog:)` ở `:911` (nhánh `--force` trong `finishRun`), `verdict(fromLog:)` ở `:961` (trong `finishUserPhase`) |
| `Tests/CompatibilityRefusalTests.swift` | 9 test cho `refusal(inLog:)` và `verdict(fromLog:)` trên log prose của engine cũ | `testRefusalListsEachBlockingErrorWithItsCategory` ở `:10` |

## Trạng thái hiện tại

| Thành phần | Trạng thái | Bằng chứng |
|---|---|---|
| `CompatibilityCheck.run(path:)` | **chưa** — còn trong code nhưng trả `nil` có chủ ý, vì engine cũ đã ra khỏi bundle và engine native chưa có analyzer | `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift:52-54` (body là `nil` và comment giải thích); `docs/architecture/migration.md` §8 "Còn lại của F" |
| `CompatibilityNotice` trên `ReadyCard` | **chưa bao giờ hiện trong bundle đã build** — chỉ hiện khi có verdict, mà hôm nay `run` không bao giờ trả verdict | `Sources/Features/Main/MainCards.swift:149` chỉ render khi `vm.compatibility != nil` |
| `verdict(fromLog:)` / `refusal(inLog:)` | **code chết trên đường chạy thật** — parse prose của engine cũ (`"blocking error(s)"` ở `CompatibilityCheck.swift:69`, khối `ERROR (` và bullet `• [category]`), nhưng không còn engine nào phát prose; migration.md §9 luật 2 gọi đây là code chết, là việc phải xoá của Giai đoạn F/G | `docs/architecture/migration.md` §8 và §9; vẫn được gọi ở `Sources/ConverterViewModel.swift:911` và `:961` |
| Nhánh `--force` cho content-blocker | **code chết trên đường thật** (phụ thuộc `refusal(inLog:)`), còn trong code | `Sources/ConverterViewModel.swift:873-880` |

Tóm lại: trong một bundle đã build, người dùng không bao giờ thấy pre-flight compatibility;
từ chối thật sự vẫn tới được người dùng qua event `issue`/`error` JSONL của engine native
và failure card (xem [main.md](main.md) mục "Lỗi").

## Cách kiểm chứng tài liệu này còn đúng

Chạy trong repo, mỗi lệnh kiểm một khẳng định ở trên.

```bash
# 1. run(path:) vẫn trả nil có chủ ý.
sed -n '52,54p' Sources/Features/CompatibilityCheck/CompatibilityCheck.swift   # phải ra: static func run… { nil }

# 2. Ba chỗ gọi CompatibilityCheck ở ConverterViewModel đúng như đã trích dẫn.
grep -n "CompatibilityCheck\.\(run\|refusal\|verdict\)" Sources/ConverterViewModel.swift   # phải ra :911, :961, :1082

# 3. Đường verdict từ report đã xoá khỏi code (không còn định nghĩa lẫn test).
grep -rn "verdict(fromReport" Sources/ Tests/    # phải rỗng

# 4. Nhánh đọc prose vẫn còn (code chết), dò đúng chuỗi "blocking error(s)".
grep -n "blocking error(s)" Sources/Features/CompatibilityCheck/CompatibilityCheck.swift   # :69

# 5. migration.md vẫn ghi nhận trạng thái này ở §8 và §9.
grep -n "trả \`nil\` \*\*có chủ ý\*\*\|code chết" docs/architecture/migration.md

# 6. CompatibilityNotice vẫn được render trên ReadyCard khi có verdict.
grep -n "CompatibilityNotice" Sources/Features/Main/MainCards.swift   # :149, trong ReadyCard
```

Nếu `run` đã trả verdict thật (lệnh 1 đổi), hoặc lệnh 3 ra một định nghĩa `verdict(fromReport:)`
mới, tài liệu này đã cũ — cập nhật lại mục trạng thái.
